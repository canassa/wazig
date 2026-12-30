//! The debug info of a library and an object for macOS from the self-hosted backends. The linker
//! leaves debug info in the objects, and names them in the debug map of the program. `check.zig`
//! uses the map to look up functions, like a debugger. Nothing runs the program, so this also works
//! on other systems.

const std = @import("std");

pub fn build(b: *std.Build) void {
    const test_step = b.step("test", "Test it");
    b.default_step = test_step;

    const check = b.addExecutable(.{
        .name = "check",
        .root_module = b.createModule(.{ .root_source_file = b.path("check.zig"), .target = b.graph.host }),
    });
    for ([_]std.Target.Cpu.Arch{ .x86_64, .aarch64 }) |arch| {
        const target = b.resolveTargetQuery(.{ .cpu_arch = arch, .os_tag = .macos });
        const library = b.addLibrary(.{ .name = "library", .use_llvm = false, .root_module = module(b, target, "library") });
        const object = b.addObject(.{ .name = "object", .use_llvm = false, .root_module = module(b, target, "object") });

        const app = b.addExecutable(.{ .name = "app", .root_module = b.createModule(.{ .target = target, .link_libc = true }) });
        app.root_module.addCSourceFile(.{ .file = b.path("main.c") });
        app.root_module.linkLibrary(library);
        app.root_module.addObject(object);

        const run = b.addRunArtifact(check);
        run.addArg(@tagName(arch));
        run.addFileArg(app.getEmittedBin());
        run.addFileArg(object.getEmittedBin());
        run.expectExitCode(0);
        test_step.dependOn(&run.step);
    }
}

fn module(b: *std.Build, target: std.Build.ResolvedTarget, name: []const u8) *std.Build.Module {
    const result = b.createModule(.{ .root_source_file = b.path(b.fmt("{s}.zig", .{name})), .target = target });
    result.addCSourceFile(.{ .file = b.path(b.fmt("{s}.c", .{name})) });
    return result;
}
