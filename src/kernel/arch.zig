// This file will act as an API to interact with various implementations
// of the platforms.
const builtin = @import("builtin");


const x86_64 = @import("arch/x86_64/arch.zig");

// Ipmlementation of memory for different cpu architectures.
pub const impl = switch (builtin.target.cpu.arch) {
    .x86_64 => x86_64,
    else => @compileError("Unsupported platform."),
};

