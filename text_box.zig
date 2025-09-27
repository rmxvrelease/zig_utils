const std = @import("std");
const utils = @import("text_utils");
const vector_mod = @import("vector");
const vec = vector_mod.vec;

const Allocator = std.mem.Allocator;

pub const Direction = enum { Right, Up, Left, Down };

pub const Pos = struct {
    x: usize,
    y: usize,
};

// it is a box... for text... you put text in...
pub const TextBox = struct {
    lines: vec(vec(u32)),
    cursor: Pos,
    alloc: Allocator,

    pub fn new(alloc: ?Allocator) !@This() {
        const allocator = alloc orelse std.heap.page_allocator;
        var lines = try vec(vec(u32)).with_capacity(50, allocator);
        try lines.push(try vec(u32).with_capacity(256, allocator));
        const cursor = Pos{ .x = 0, .y = 0 };
        return .{
            .lines = lines,
            .cursor = cursor,
            .alloc = allocator,
        };
    }

    pub fn from_slice(slice: []const u32, alloc: ?Allocator) !@This() {
        const allocator = alloc orelse std.heap.page_allocator;
        var lines = try vec(vec(u32)).with_capacity(slice.len * 2, allocator);
        try lines.push(try vec(u32).with_capacity(256, allocator));
        var cursor = Pos{ .x = 0, .y = 0 };

        for (slice) |ch| {
            if (ch == '\n') {
                try lines.push(try vec(u32).with_capacity(256, allocator));
                cursor.y += 1;
                cursor.x = 0;
                continue;
            }
            try lines.mut_at(cursor.y).push(ch);
            cursor.x += 1;
        }

        return .{
            .lines = lines,
            .cursor = cursor,
            .alloc = allocator,
        };
    }

    pub fn move_cursor(self: *@This(), dir: Direction) !void {
        switch (dir) {
            .Right => return self.move_right(),
            .Up => return self.move_up(),
            .Left => return self.move_left(),
            .Down => return self.move_down(),
        }
    }

    pub fn move_right(self: *@This()) !void {
        self.cursor.x = utils.min(usize, self.cursor.x + 1, self.lines.at(self.cursor.y).len);
    }

    pub fn move_up(self: *@This()) !void {
        if (self.cursor.y == 0) return;
        self.cursor.y = self.cursor.y - 1;
        self.cursor.x = utils.min(usize, self.cursor.x, self.lines.at(self.cursor.y).len);
    }

    pub fn move_left(self: *@This()) !void {
        if (self.cursor.x == 0) return;
        self.cursor.x -= 1;
    }
    pub fn move_down(self: *@This()) !void {
        self.cursor.y = utils.min(usize, self.cursor.y + 1, self.lines.len - 1);
        self.cursor.x = utils.min(usize, self.cursor.x, self.lines.at(self.cursor.y).len);
    }

    // puts one character at the specified position and walks the cursor one position forward
    pub fn put_ch(self: *@This(), ch: u32) !void {
        if (ch == '\n') {
            const new_line_pos = self.cursor.y + 1;
            const curr_line = self.lines.mut_at(self.cursor.y);
            const new_line = try self.add_line(new_line_pos);
            try new_line.set(curr_line.slice(self.cursor.x, null));
            curr_line.resize(self.cursor.x);
            self.cursor.y = new_line_pos;
            self.cursor.x = 0;
            return;
        }

        try self.lines.mut_at(self.cursor.y).put(ch, self.cursor.x);
        self.cursor.x += 1;
    }

    // puts one character at the specified position without moving the cursor position
    pub fn add_ch(self: *@This(), ch: u32) !void {
        if (ch == '\n') {
            const new_line_pos = self.cursor.y + 1;
            var curr_line: vec(u32) = try self.lines.mut_at(self.cursor.y);
            var new_line = try self.add_line(new_line_pos);
            try new_line.set(curr_line.slice(self.cursor.x, null));
            try curr_line.resize(self.cursor.x);
            return;
        }

        try self.lines.mut_at(self.cursor.y).put(ch, self.cursor.x);
    }

    // removes one character at the specified position without moving the cursor position
    pub inline fn del_ch(self: *@This()) !void {
        try self.lines.mut_at(self.cursor.y).pop(self.cursor.x);
    }

    pub fn back_del(self: *@This()) !void {
        if (self.cursor.x == 0) {
            if (self.cursor.y <= 0) {
                return;
            }
            var prev_line = self.lines.mut_at(self.cursor.y - 1);
            var curr_line = try self.lines.pop(self.cursor.y);
            try prev_line.append(curr_line.all());
            curr_line.free();
            self.cursor.y -= 1;
            self.cursor.x = prev_line.len - 1;
            return;
        }

        self.cursor.x -= 1;
        _ = try self.lines.mut_at(self.cursor.y).pop(self.cursor.x);
    }

    /// write the specified text "slice" whithout moving the cursor
    pub fn insert(self: *@This(), slice: []const u32) !void {
        var new_text = try @This().from_slice(slice, self.alloc);

        const line_tail = self.lines.at(self.cursor.y).slice(self.cursor.x, null);
        try new_text.lines.mut_at(new_text.lines.len - 1).append(line_tail);

        self.lines.mut_at(self.cursor.y).resize(self.cursor.x);
        try self.lines.mut_at(self.cursor.y).append(new_text.lines.at(0).all());

        if (new_text.lines.len <= 1) {
            return;
        }

        for (new_text.lines.slice(1, null), (self.cursor.y + 1)..) |ln, y| {
            var n_ln = try self.add_line(y);
            try n_ln.set(ln.all());
        }
    }

    /// write the specified text "slice" moving the cursor to the end of the new edition.
    pub fn write(self: *@This(), slice: []const u32) !void {
        var new_text = try @This().from_slice(slice, self.alloc);
        const end_x = new_text.cursor.x;

        const line_tail = self.lines.at(self.cursor.y).slice(self.cursor.x, null);
        try new_text.lines.mut_at(new_text.lines.len - 1).append(line_tail);

        self.lines.mut_at(self.cursor.y).resize(self.cursor.x);
        try self.lines.mut_at(self.cursor.y).append(new_text.lines.at(0).all());

        if (new_text.lines.len <= 1) {
            self.cursor.x += slice.len;
            return;
        }

        for (new_text.lines.slice(1, null), (self.cursor.y + 1)..) |ln, y| {
            var n_ln = try self.add_line(y);
            try n_ln.set(ln.all());
        }

        self.cursor.y += new_text.lines.len - 1;
        self.cursor.x = end_x;
    }

    // adds a line in the given position without moving the cursor
    pub fn add_line(self: *@This(), line_n: usize) !*vec(u32) {
        try self.lines.put(try vec(u32).with_capacity(256, self.alloc), line_n);
        return self.lines.mut_at(line_n);
    }

    // returns all lines separated by a \n
    pub fn all(self: *const @This()) !vec(u32) {
        var res = try vec(u32).with_capacity(1024, self.alloc);
        for (self.lines.all()) |line| {
            try res.append(line.all());
            try res.push('\n');
        }
        _ = try res.pop(res.len - 1);
        return res;
    }

    pub fn all_bytes(self: *const @This()) !vec(u8) {
        var res = try vec(u8).with_capacity(1024, self.alloc);
        var tmp = [1]u8{0} ** 4;
        for (self.lines.all()) |line| {
            for (line.all()) |ch| {
                const ch_bytes = try utils.utf32_utf8(ch, &tmp);
                try res.append(ch_bytes);
            }
            try res.push('\n');
        }
        _ = try res.pop(res.len - 1);
        return res;
    }

    /// return the bytes from all lines joined by a delimiter.
    pub fn all_bytes_delimiter(self: *const @This(), delimiter: []u8) !vec(u8) {
        var res = try vec(u8).with_capacity(1024, self.alloc);
        var tmp = [1]u8{0} ** 4;
        for (self.lines.all()) |line| {
            for (line.all()) |ch| {
                const ch_bytes = try utils.utf32_utf8(ch, &tmp);
                try res.append(ch_bytes);
            }
            try res.append(delimiter);
        }
        _ = try res.pop(res.len - 1);
        return res;
    }

    pub fn free(self: *@This()) void {
        for (self.lines.mut_all()) |*i| {
            i.free();
        }
    }
};

// Tests for the vec type.
test "TextBox_from_slice" {
    var runes = try utils.utf8_utf32_array("eu gosto de batata", std.heap.page_allocator);
    var box = try TextBox.from_slice(runes.all(), null);

    const all_runes = try box.all();
    const all_bytes = try utils.utf32_utf8_array(all_runes.all(), box.alloc);

    try std.testing.expect(std.mem.eql(u8, all_bytes.all(), "eu gosto de batata\n"));
}

test "TextBox_back_del" {
    var runes = try utils.utf8_utf32_array("eu gosto de batataa", std.heap.page_allocator);

    var box = try TextBox.from_slice(runes.all(), null);
    try box.back_del();

    const all_runes = try box.all();
    const all_bytes = try utils.utf32_utf8_array(all_runes.all(), box.alloc);

    try std.testing.expect(std.mem.eql(u8, all_bytes.all(), "eu gosto de batata\n"));
}
