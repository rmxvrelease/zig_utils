const std = @import("std");
const math_utils = @import("maths_utils");
const Allocator = std.mem.Allocator;

pub const VecErr = error{
    PutErr,
    InsertErr,
    PopErr,
    DeleteErr,
    DeleteRangeErr,
};

pub fn vec(comptime T: type) type {
    return struct {
        buf: [*]T,
        len: usize,
        cap: usize,
        alloc: Allocator,

        /// Creates an empty vector with capacity for holding "cap" elements.
        pub fn with_capacity(cap: usize, alloc: ?Allocator) !@This() {
            const allocator = alloc orelse std.heap.page_allocator;
            const buf = try allocator.alloc(T, cap);
            const len: usize = 0;
            return .{ .buf = buf.ptr, .len = len, .cap = cap, .alloc = allocator };
        }

        /// Creates a vector that holds the same elements as the src array.
        /// OBS: Copy the elemnts.
        /// OBS: Allocate double the memory necessary for holding the provided array.
        pub fn from_slice(src: []const T, alloc: ?Allocator) !@This() {
            const allocator = alloc orelse std.heap.page_allocator;
            const buf = try allocator.alloc(T, src.len * 2);
            const cap = src.len * 2;
            const len = src.len;
            std.mem.copyForwards(T, buf[0..len], src);
            return .{ .buf = buf.ptr, .len = len, .cap = cap, .alloc = allocator };
        }

        /// Returns another vector containing the same elements of self.
        /// OBS: Copy the elements
        pub fn clone(self: *const @This()) !@This() {
            const new_buf = try self.alloc.alloc(T, self.cap);
            const cap = self.cap;
            const len = self.len;

            std.mem.copyForwards(T, new_buf, self.buf[0..len]);

            return .{ .buf = new_buf.ptr, .len = len, .cap = cap, .alloc = self.alloc };
        }

        /// Returns a constant slice from index s (inclusive) to index e (exclusive)
        pub inline fn slice(self: *const @This(), s: ?usize, e: ?usize) []const T {
            const end = e orelse self.len;
            const start = s orelse 0;
            return self.buf[start..end];
        }

        /// Returns a mutable slice from index s (inclusive) to index e (exclusive)
        pub inline fn mut_slice(self: *const @This(), s: ?usize, e: ?usize) []T {
            const end = e orelse self.len;
            const start = s orelse 0;
            return self.buf[start..end];
        }

        /// Make the vector content equal to the src.
        /// OBS: Allocates if needed
        pub fn set(self: *@This(), src: []const T) !void {
            if (src.len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], src.len * 2);
                self.cap = src.len * 2;
            }

            std.mem.copyForwards(T, self.buf[0..src.len], src);
            self.len = src.len;
        }

        /// Resizes the vector lenght.
        /// OBS: Does not allocate memory to hold larger lenghts
        pub inline fn resize(self: *@This(), new_len: usize) void {
            self.len = new_len;
        }

        // Resizes the vector lenght.
        // OBS: Allocates memory if needed for holding more elements than current capacity
        pub inline fn resize_safe(self: *@This(), new_len: usize) !void {
            if (new_len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], new_len * 2);
                self.cap = new_len * 2;
            }
            self.len = new_len;
        }

        // appends the elemnts present of src to self
        pub fn append(self: *@This(), src: []const T) !void {
            const new_len = self.len + src.len;

            if (new_len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], new_len * 2);
                self.cap = new_len * 2;
            }

            std.mem.copyForwards(T, self.buf[self.len..new_len], src);
            self.len = new_len;
        }

        /// insert the slice elemnts at the given position.
        /// OBS: O(n) operation
        pub fn insert(self: *@This(), src: []const T, pos: usize) !void {
            const new_len = self.len + src.len;

            if (pos > self.len) {
                return VecErr.InsertErr;
            }

            std.debug.print("\n{d} {d}\n", .{ new_len, self.cap });
            if (new_len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], new_len * 2);
                self.cap = new_len * 2;
            }

            std.mem.copyBackwards(T, self.buf[pos + src.len .. new_len], self.buf[pos..self.len]);
            std.mem.copyForwards(T, self.buf[pos .. pos + src.len], src);
            self.len = new_len;
        }

        /// Inserts a elemnt at the given posion
        pub fn put(self: *@This(), src: T, pos: usize) !void {
            const new_len = self.len + 1;

            if (pos > self.len) {
                return VecErr.PutErr;
            }

            if (new_len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], new_len * 2);
                self.cap = new_len * 2;
            }

            std.mem.copyBackwards(T, self.buf[pos + 1 .. new_len], self.buf[pos..self.len]);
            self.buf[pos] = src;
            self.len = new_len;
        }

        /// Removes a element at a given position
        pub fn pop(self: *@This(), pos: usize) !T {
            if (pos >= self.len) {
                return VecErr.PopErr;
            }
            const deleted_v = self.buf[pos];

            const new_len = self.len - 1;

            std.mem.copyForwards(T, self.buf[pos..new_len], self.buf[pos + 1 .. self.len]);

            self.len = new_len;

            return deleted_v;
        }

        /// Deletes n bytes from the a given position (includes the initial position)
        pub fn delete(self: *@This(), from: usize, n: usize) !void {
            if (from >= self.len) {
                return VecErr.DeleteErr;
            }

            const new_len = self.len - n;
            const del_end_pos = math_utils.min(usize, self.len, from + n);

            std.mem.copyForwards(T, self.buf[from..new_len], self.buf[del_end_pos..self.len]);
            self.len = new_len;
        }

        /// Deletes all elements in the given range
        /// OBS: inclusive in the lower bound and exclusive in the upper bound.
        pub fn delete_range(self: *@This(), from: usize, to: usize) !void {
            if ((from > to) or (to > self.len) or (from >= self.len)) {
                return VecErr.DeleteRangeErr;
            }

            if (from == to) {
                return;
            }

            const new_len = self.len - (to - from);

            std.mem.copyForwards(T, self.buf[from..new_len], self.buf[to..self.len]);

            self.len = new_len;
        }

        /// Adds a element to the end of the vector
        pub fn push(self: *@This(), v: T) !void {
            const new_len = self.len + 1;

            if (new_len >= self.cap) {
                _ = try self.alloc.realloc(self.buf[0..self.cap], new_len * 2);
                self.cap = new_len * 2;
            }

            self.buf[self.len] = v;
            self.len += 1;
        }

        pub inline fn all(self: *const @This()) []const T {
            return self.buf[0..self.len];
        }

        pub inline fn mut_all(self: *@This()) []T {
            return self.buf[0..self.len];
        }

        pub inline fn val_at(self: *const @This(), pos: usize) T {
            return self.buf[pos];
        }

        pub inline fn at(self: *const @This(), pos: usize) *const T {
            return &self.buf[pos];
        }

        pub inline fn mut_at(self: *const @This(), pos: usize) *T {
            return &self.buf[pos];
        }

        pub inline fn free(self: *@This()) void {
            self.alloc.free(self.buf[0..self.cap]);
        }
    };
}

// Tests for the vec type.
test "vec_insert" {
    const array = [_]u8{ 0, 1, 2, 3, 4, 5, 6 };
    const inseption = [_]u8{ 111, 112, 113 };

    var vector = try vec(u8).from_slice(&array, null);
    try vector.insert(&inseption, 0);

    const got = vector.all();
    const expect = [_]u8{ 111, 112, 113, 0, 1, 2, 3, 4, 5, 6 };

    try std.testing.expect(std.mem.eql(u8, got, &expect));
}

test "vec_push" {
    var vector = try vec(u8).from_slice("eu gosto de batat", null);
    try vector.push('a');

    const got = vector.all();
    const expect = "eu gosto de batata";

    try std.testing.expect(std.mem.eql(u8, got, expect));
}

test "vec_put" {
    var vector = try vec(u8).from_slice("btata", null);
    try vector.put('a', 1);

    const got = vector.all();
    const expect = "batata";

    try std.testing.expect(std.mem.eql(u8, got, expect));
}

test "vec_pop" {
    var vector = try vec(u8).from_slice("baatata", null);
    const deleted_v = try vector.pop(1);

    const got = vector.all();
    const expected_str = "batata";
    const expected_poped_value = 'a';

    try std.testing.expect(std.mem.eql(u8, got, expected_str));
    try std.testing.expect(deleted_v == expected_poped_value);
}

test "vec_val_at" {
    const vector = try vec(u8).from_slice("string", null);

    const got = vector.val_at(1);
    const expect: u8 = 't';

    try std.testing.expect(got == expect);
}

test "vec_delete" {
    var vector = try vec(u8).from_slice("eu nao gosto de batata", null);
    try vector.delete(3, 4);

    const got = vector.all();
    const expect = "eu gosto de batata";

    try std.testing.expect(std.mem.eql(u8, got, expect));
}

test "vec_delete_range" {
    var vector = try vec(u8).from_slice("eu nao gosto de batata", null);

    try vector.delete_range(3, 7);
    const got = vector.all();

    const expect = "eu gosto de batata";

    try std.testing.expect(std.mem.eql(u8, got, expect));
}
