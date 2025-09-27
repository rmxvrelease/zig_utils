pub fn max(comptime T: anytype, a: T, b: T) T {
    if (a > b) {
        return a;
    }

    return b;
}

pub fn min(comptime T: type, a: T, b: T) T {
    if (a < b) {
        return a;
    }
    return b;
}
