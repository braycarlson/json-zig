const std = @import("std");
const lacuna = @import("lacuna");

const assert = std.debug.assert;

const Context = struct {
    builder: *std.Build,
    extension: *const lacuna.Extension,
    json: *std.Build.Module,
    steps: Steps,
    target: std.Build.ResolvedTarget,
};

const Interpreter = struct {
    command: []const []const u8,
    version: lacuna.Version,
};

const Steps = struct {
    test_all: *std.Build.Step,
};

const dependency_options: struct {} = .{};
const free_threaded_interpreters = interpreters(&lacuna.free_threaded_default, "t");

const platforms = platforms: {
    var result: [lacuna.platforms.len]lacuna.Platform = undefined;
    var count: usize = 0;

    for (lacuna.platforms) |platform| {
        switch (platform.query.cpu_arch.?) {
            .aarch64, .x86_64 => {
                result[count] = platform;
                count += 1;
            },
            else => {},
        }
    }

    const selected = result[0..count].*;

    break :platforms selected;
};

const python = [_][]const u8{
    "uv",
    "run",
    "--no-project",
    "--python",
    "/usr/bin/python3",
    "--with",
    "pytest",
    "python",
};

const versioned_interpreters = interpreters(&lacuna.versioned_all, "+gil");

comptime {
    assert(platforms.len > 0);
    assert(platforms.len < lacuna.platforms.len);
    assert(versioned_interpreters.len == lacuna.versioned_all.len);
}

pub fn build(builder: *std.Build) void {
    assert(builder.graph.host.result.ptrBitWidth() == 64);
    assert(python.len > 0);

    const json = builder.createModule(.{
        .root_source_file = builder.dependency("json", dependency_options).path("src/json.zig"),
        .omit_frame_pointer = true,
    });

    const target = builder.standardTargetOptions(.{ .whitelist = null, .default_target = .{} });

    const module = builder.createModule(.{
        .root_source_file = builder.path("src/json_zig.zig"),
        .imports = &.{.{ .name = "json", .module = json }},
        .omit_frame_pointer = true,
    });

    const extension = lacuna.add_extension(builder, .{
        .abi3t = false,
        .dispatch = true,
        .free_threaded = &lacuna.free_threaded_default,
        .module = module,
        .name = "json_zig",
        .optimize = builder.standardOptimizeOption(.{ .preferred_optimize_mode = null }),
        .package = .{
            .license = .{
                .expression = "MIT",
                .files = &.{.{ .name = "LICENSE", .path = builder.path("../LICENSE") }},
            },
            .name = "json-zig",
            .summary = "Parse JSON with json-zig",
            .version = "0.1.0",
        },
        .platforms = &platforms,
        .release_optimize = .fast,
        .strip = false,
        .target = target,
        .versioned = &lacuna.versioned_all,
    });

    const context = Context{
        .builder = builder,
        .extension = &extension,
        .json = json,
        .steps = steps_declare(builder),
        .target = target,
    };

    add_python_tests(&context);
    add_unit_tests(&context);

    builder.getInstallStep().dependOn(extension.develop);
}

fn steps_declare(builder: *std.Build) Steps {
    assert(builder.graph.host.result.ptrBitWidth() == 64);

    const result = Steps{
        .test_all = builder.step("test", "Run the unit tests and every build's pytest suite"),
    };

    assert(result.test_all != builder.getInstallStep());

    return result;
}

fn interpreters(
    comptime versions: []const lacuna.Version,
    comptime suffix: []const u8,
) [versions.len]Interpreter {
    comptime assert(versions.len > 0);
    comptime assert(suffix.len > 0);

    var result: [versions.len]Interpreter = undefined;

    for (versions, &result) |version, *interpreter| {
        const name = std.fmt.comptimePrint("{d}.{d}{s}", .{ version.major, version.minor, suffix });

        interpreter.* = .{
            .command = &.{
                "uv",
                "run",
                "--no-project",
                "--python",
                name,
                "--with",
                "pytest",
                "python",
            },
            .version = version,
        };
    }

    return result;
}

fn unit_tests(context: *const Context) *std.Build.Step.Compile {
    assert(context.json.owner.graph == context.builder.graph);
    assert(context.target.result.ptrBitWidth() == 64);

    const dependency = context.builder.dependency("lacuna", dependency_options);

    return context.builder.addTest(.{
        .name = "unit_tests",
        .root_module = context.builder.createModule(.{
            .root_source_file = context.builder.path("src/unit_tests.zig"),
            .imports = &.{
                .{ .name = "json", .module = context.json },
                .{ .name = "lacuna", .module = dependency.module("lacuna") },
            },
            .target = context.target,
            .optimize = .debug,
        }),
        .use_llvm = true,
    });
}

fn add_python_test(context: *const Context, options: lacuna.PythonTestOptions) void {
    assert(context.steps.test_all != context.builder.getInstallStep());
    assert(options.python.len > 0);

    const run = lacuna.add_python_test(context.builder, context.extension, options);

    context.steps.test_all.dependOn(&run.step);
}

fn add_python_tests(context: *const Context) void {
    assert(context.extension.versioned.len == versioned_interpreters.len);
    assert(context.extension.free_threaded.len == free_threaded_interpreters.len);

    const script = context.builder.path("tests/test_json_zig.py");

    add_python_test(context, .{ .python = &python, .script = script });

    for (versioned_interpreters) |interpreter| {
        add_python_test(context, .{
            .python = interpreter.command,
            .script = script,
            .versioned = interpreter.version,
        });
    }

    for (free_threaded_interpreters) |interpreter| {
        add_python_test(context, .{
            .free_threaded = interpreter.version,
            .python = interpreter.command,
            .script = script,
        });
    }
}

fn add_unit_tests(context: *const Context) void {
    assert(context.steps.test_all != context.builder.getInstallStep());
    assert(context.target.result.ptrBitWidth() == 64);

    const run = context.builder.addRunArtifact(unit_tests(context));

    context.steps.test_all.dependOn(&run.step);
}
