const std = @import("std");
const build_options = @import("build_options");
const serial = @import("kernel.zig").serial;

// Create a drain function for our kernel Log


var s: serial.Serial = undefined;
fn serialDrainer(_: *std.Io.Writer, data: []const []const u8, _: usize) LogError!usize {
    // We need to be careful with the u16 when printing long data
    var bytes: u16 = 0;
    for (data) |str| {
        bytes += @intCast(s.writeString(str));
    } 
    return bytes;
}

pub fn init(ser: serial.Serial) void {
    s  = ser;
}

var KernelWriter = std.Io.Writer{
    .vtable = &std.Io.Writer.VTable{ .drain = serialDrainer
},
    .buffer = &.{}
};

const LogError = std.Io.Writer.Error;
const LogLevel: std.log.Level = @enumFromInt(@intFromEnum(build_options.log_level));
const ColoredOutput: bool = build_options.colored_output;

// Create the main function that implement the Zig's log function
fn log(comptime level: std.log.Level, comptime scope: @TypeOf(.enum_literal), comptime fmt: []const u8, args: anytype) void {
    const scope_str = if (scope == .default) ": " else "(" ++ @tagName(scope) ++ "): ";
    if (@intFromEnum(LogLevel) < @intFromEnum(level)) return;
    const format = if (ColoredOutput)
        // For now, we will manually set the ANSI escape sequences, since we are testing with qEMU
        // we must double check if this is the best way to proceed
        // 
        "\x1b[0m[" 
            ++ switch (level) {
                .debug => "\x1b[36m",
                .info => "\x1b[34m",
                .warn => "\x1b[33m",
                .err => "\x1b[31m",
            } 
            ++ @tagName(level) 
            ++ "\x1b[0m] "
    else "[" ++ @tagName(level) ++ "] ";
    // This function has changed from version 15.
    KernelWriter.print(format ++ scope_str ++ fmt, args) catch unreachable;
    // std.Io.Writer.print(&KernelWriter, format ++ scope_str ++ fmt, args) catch unreachable;
}

pub const default_log_options = std.Options{
    .log_level =LogLevel,
    .logFn = log,
};
