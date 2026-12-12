const std = @import("std");

pub fn build(b: *std.Build) !void {
    const exe = b.addExecutable(.{ .name = "day_8", .root_module = b.createModule(.{
        .target = b.standardTargetOptions(.{}),
        .root_source_file = b.path("src/main.zig"),
        .optimize = .fast,
    }) });
    b.installArtifact(exe);
}
