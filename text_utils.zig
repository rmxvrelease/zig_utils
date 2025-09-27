const std = @import("std");
const dt_structs = @import("vector");
const vec = dt_structs.vec;

const Allocator = std.mem.Allocator;

pub const UnicodeError = error{ CodePointTooBig, UnexpectedPrefix, ContinuationNotFound, TooShortUtf8 };

pub const ScapeCode = enum {
    ArrowRight,
    ArrowUp,
    ArrowLeft,
    ArrowDown,
    Unknown,
};

pub fn decode_scape_sequence(str: []u8) ScapeCode {
    if (str[0] != 27) {
        return ScapeCode.Unknown;
    }

    var cur_pos = 1;
    switch (str[1]) {
        '[' => {
            scp: switch (str[1]) {
                ('D') => {
                    return .ArrowLeft;
                },
                '1'...'9' => {
                    cur_pos += 1;
                    continue :scp str[cur_pos];
                },
                else => {
                    return .Unknown;
                },
            }
        },
        else => {
            return .Unknown;
        },
    }
}

/// converts a utf 32 grapheme to the utf8 version
pub fn utf32_utf8(grapheme: u32, buf: []u8) UnicodeError![]u8 {
    if (grapheme <= 0x007f) {
        buf[0] = @truncate(grapheme);
        return buf[0..1];
    }

    if (grapheme <= 0x07ff) {
        buf[1] = @truncate((grapheme & 0b111111) | 0b10000000);
        buf[0] = @truncate((grapheme >> 6) | 0b11000000);
        return buf[0..2];
    }

    if (grapheme <= 0xffff) {
        buf[2] = @truncate((grapheme & 0b111111) | 0b10000000);
        buf[1] = @truncate(((grapheme >> 6) & 0b111111) | 0b10000000);
        buf[0] = @truncate((grapheme >> 12) | 0b1110000);
        return buf[0..3];
    }

    if (grapheme <= 0x10ffff) {
        buf[3] = @truncate((grapheme & 0b111111) | 0b10000000);
        buf[2] = @truncate(((grapheme >> 6) & 0b111111) | 0b10000000);
        buf[1] = @truncate(((grapheme >> 12) & 0b111111) | 0b10000000);
        buf[0] = @truncate((grapheme >> 18) | 0b11110000);
        return buf[0..4];
    }

    return UnicodeError.CodePointTooBig;
}

// converts a utf8 byte sequence into a utf32 code point
pub fn utf8_utf32(buf: []const u8) UnicodeError!u32 {
    var res: u32 = 0;

    if ((buf[0] & 0b10000000) == 0) {
        return @as(u32, buf[0]);
    }

    var n_followups: u8 = undefined;

    if ((buf[0] & 0b11100000) == 0b11000000) {
        n_followups = 1;
        res += buf[0] & 0b00011111;
    } else if ((buf[0] & 0b11110000) == 0b11100000) {
        n_followups = 2;
        res += buf[0] & 0b00001111;
    } else if ((buf[0] & 0b11111000) == 0b11110000) {
        n_followups = 3;
        res += buf[0] & 0b00000111;
    } else {
        return UnicodeError.UnexpectedPrefix;
    }

    if (buf.len < n_followups + 1) {
        return UnicodeError.TooShortUtf8;
    }

    res = res << @truncate(n_followups * 6);

    for (1..(n_followups + 1)) |i| {
        const byte = buf[i];
        if ((byte & 0b11000000) != 0b10000000) {
            return UnicodeError.ContinuationNotFound;
        }
        res += @as(u32, (byte & 0b00111111)) << @truncate(6 * (n_followups - i));
    }

    return res;
}

/// given the first byte of a utf8 code point byte sequence, returns the number of followup bytes expected.
pub inline fn n_ut8_followups(first_utf8_byte: u8) UnicodeError!u8 {
    if ((first_utf8_byte & 0b10000000) == 0) {
        return 0;
    }
    if ((first_utf8_byte & 0b11100000) == 0b11000000) {
        return 1;
    }
    if ((first_utf8_byte & 0b11110000) == 0b11100000) {
        return 2;
    }
    if ((first_utf8_byte & 0b11111000) == 0b11110000) {
        return 3;
    }
    return UnicodeError.UnexpectedPrefix;
}

/// given the first byte of a utf8 code point byte sequence, returns the number of followup bytes expected.
pub inline fn ut8_byte_size(first_utf8_byte: u8) UnicodeError!u8 {
    if ((first_utf8_byte & 0b10000000) == 0) {
        return 1;
    }
    if ((first_utf8_byte & 0b11100000) == 0b11000000) {
        return 2;
    }
    if ((first_utf8_byte & 0b11110000) == 0b11100000) {
        return 3;
    }
    if ((first_utf8_byte & 0b11111000) == 0b11110000) {
        return 4;
    }
    return UnicodeError.UnexpectedPrefix;
}

// returns all the code points in a given utf8 array in utf32 format
pub fn utf8_utf32_array(utf8_array: []const u8, alloc: Allocator) !dt_structs.vec(u32) {
    var buf = try dt_structs.vec(u32).with_capacity(utf8_array.len, alloc);
    var pos: usize = 0;
    while (pos < utf8_array.len) {
        const byte_size = try ut8_byte_size(utf8_array[pos]);
        const rune = try utf8_utf32(utf8_array[pos..(pos + byte_size)]);
        try buf.push(rune);
        pos += byte_size;
    }
    return buf;
}

pub fn utf32_utf8_array(utf32_array: []const u32, alloc: Allocator) !dt_structs.vec(u8) {
    var buf = try dt_structs.vec(u8).with_capacity(utf32_array.len * 4, alloc);
    var ch_buf = [1]u8{0} ** 4;

    for (utf32_array) |ch| {
        try buf.append(try utf32_utf8(ch, &ch_buf));
    }

    return buf;
}

test "Utf32_to_Utf8" {
    var buf = [1]u8{0} ** 4;

    const emoji: u32 = '😆';

    const expected: []const u8 = "😆";
    const got = try utf32_utf8(emoji, &buf);

    try std.testing.expect(std.mem.eql(u8, expected, got));
}

test "Utf8_to_Utf32" {
    const emoji = "😆";

    const expected: u32 = '😆';
    const got = try utf8_utf32(emoji);

    try std.testing.expect(expected == got);
}

test "Utf8_to_Utf32_array" {
    const string = "e ç 😆";

    const expected = [_]u32{ 'e', ' ', 'ç', ' ', '😆' };
    var got = try utf8_utf32_array(string, std.heap.page_allocator);

    try std.testing.expect(std.mem.eql(u32, &expected, got.slice(0, got.len)));
    got.free();
}
