const std = @import("std");

pub fn build(b: *std.Build) void {
    const exe = b.addExecutable(.{
        .name = "day_4",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .optimize = .fast,
            .target = b.standardTargetOptions(.{}),
        }),
    });
    b.installArtifact(exe);
}
