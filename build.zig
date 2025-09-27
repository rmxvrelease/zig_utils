const std = @import("std");

pub fn build(b: *std.Build) void {
    const vector_mod = b.addModule("vector", .{ .root_source_file = b.path("vector.zig"), .target = b.graph.host });
    const math_utils_mod = b.addModule("math_utils", .{ .root_source_file = b.path("maths.zig"), .target = b.graph.host });
    const text_box_mod = b.addModule("text_box", .{ .root_source_file = b.path("text_box.zig"), .target = b.graph.host });
    const text_utils_mod = b.addModule("text_utils", .{ .root_source_file = b.path("text_utils.zig"), .target = b.graph.host });

    const math_utils_lib = b.addStaticLibrary(.{ .name = "math_utils_lib", .root_module = math_utils_mod });
    const vector_lib = b.addStaticLibrary(.{ .name = "vector_lib", .root_module = vector_mod });
    const text_box_lib = b.addStaticLibrary(.{ .name = "text_box_lib", .root_module = text_box_mod });
    const text_utils_lib = b.addStaticLibrary(.{ .name = "text_utils_lib", .root_module = text_utils_mod });

    b.installArtifact(math_utils_lib);
    b.installArtifact(vector_lib);
    b.installArtifact(text_box_lib);
    b.installArtifact(text_utils_lib);
}
