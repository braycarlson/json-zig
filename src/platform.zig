const std = @import("std");
const builtin = @import("builtin");

const assert = std.debug.assert;

pub const features: Features = .of(&builtin.target.cpu, builtin.zig_backend);

pub const Features = struct {
    avx2: bool,
    intrinsics: bool,
    pclmul: bool,
    ssse3: bool,
    vectors: bool,
    wasm: bool,
    x86_64: bool,

    fn of(
        comptime processor: *const std.Target.Cpu,
        comptime backend: std.lang.CompilerBackend,
    ) Features {
        const x86_64 = processor.arch == .x86_64;

        const result: Features = .{
            .avx2 = x86_64 and processor.has(.x86, .avx2),
            .intrinsics = x86_64 and backend == .stage2_llvm,
            .pclmul = x86_64 and processor.has(.x86, .pclmul),
            .ssse3 = x86_64 and processor.has(.x86, .ssse3),
            .vectors = std.simd.suggestVectorLengthForCpu(u8, processor.*) != null,
            .wasm = processor.arch.isWasm(),
            .x86_64 = x86_64,
        };

        if (result.avx2) assert(result.ssse3);
        if (result.avx2) assert(result.vectors);

        return result;
    }
};

const testing = std.testing;

fn test_features(
    comptime model: *const std.Target.Cpu.Model,
    comptime arch: std.Target.Cpu.Arch,
    comptime backend: std.lang.CompilerBackend,
) Features {
    comptime assert(model.name.len > 0);
    comptime assert(arch.isX86() or backend == .stage2_llvm);

    return comptime .of(&model.toCpu(arch), backend);
}

test "the features of an x86_64 processor follow from its model" {
    const baseline = test_features(&std.Target.x86.cpu.x86_64, .x86_64, .stage2_llvm);
    const middle = test_features(&std.Target.x86.cpu.x86_64_v2, .x86_64, .stage2_llvm);
    const recent = test_features(&std.Target.x86.cpu.haswell, .x86_64, .stage2_llvm);

    for ([_]Features{ baseline, middle, recent }) |entry| {
        try testing.expect(entry.intrinsics);
        try testing.expect(entry.vectors);
        try testing.expect(entry.x86_64);
        try testing.expect(!entry.wasm);
    }

    try testing.expect(!baseline.ssse3);
    try testing.expect(middle.ssse3);
    try testing.expect(!middle.avx2);
    try testing.expect(!middle.pclmul);
    try testing.expect(recent.avx2);
    try testing.expect(recent.pclmul);
}

test "only the LLVM backend compiles the x86_64 intrinsics" {
    const complete = test_features(&std.Target.x86.cpu.haswell, .x86_64, .stage2_llvm);
    const partial = test_features(&std.Target.x86.cpu.haswell, .x86_64, .stage2_x86_64);

    try testing.expect(complete.intrinsics);
    try testing.expect(!partial.intrinsics);
    try testing.expect(partial.avx2);
}

test "a processor of another architecture has no x86_64 feature" {
    const arm = test_features(&std.Target.aarch64.cpu.generic, .aarch64, .stage2_llvm);
    const wasm = test_features(&std.Target.wasm.cpu.lime1, .wasm32, .stage2_llvm);

    for ([_]Features{ arm, wasm }) |entry| {
        try testing.expect(!entry.avx2);
        try testing.expect(!entry.intrinsics);
        try testing.expect(!entry.pclmul);
        try testing.expect(!entry.ssse3);
        try testing.expect(!entry.x86_64);
    }

    try testing.expect(arm.vectors);
    try testing.expect(!arm.wasm);
    try testing.expect(!wasm.vectors);
    try testing.expect(wasm.wasm);
}
