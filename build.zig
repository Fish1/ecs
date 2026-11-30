const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const test_mod = b.createModule(.{
        .root_source_file = b.path("test/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "ecs", .module = mod },
        },
    });

    const test_mod_tests = b.addTest(.{
        .root_module = test_mod,
    });

    const run_test_mod_tests = b.addRunArtifact(test_mod_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_test_mod_tests.step);

    const check_mod = b.createModule(.{
        .root_source_file = b.path("test/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{
                .name = "ecs",
                .module = mod,
            },
        },
    });
    const check_exe = b.addExecutable(.{
        .name = "check",
        .root_module = check_mod,
    });
    const check_step = b.step("check", "Check the exe build");
    check_step.dependOn(&check_exe.step);
}
