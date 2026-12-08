const std = @import("std");
const bootloader = @import("bootloader");
const kernel = @import("kernel");
const arch = kernel.arch;
const klog = kernel.log;
const log = std.log.scoped(.kernel);
const serial = @import("kernel").serial;

pub const std_options = klog.default_log_options;
pub const std_options_debug_io: std.Io = std.Io.failing;


// UEFI calling convetion is the same as Windows (x86_64_win, specifically win64 uses fastcall
// that passes first argumetns to registers), 
//
// Setting calling convention to naked means that functions have no prolog and epilog.
// This means this functinos will be uncallable from regular zig code.
//
// This is really usefull for us to load this function from our bootloader
// using it as a trampoling to then load our kernel. As we want to completly replace the stack
// with our kernel. We will switch to our kernel stack from this function.
//
// Ref: https://ziglang.org/documentation/master/std/#std.builtin.CallingConvention

//
// TODO: we need to set up TSS and configure IDT and GDT to switch to a new stack when a PageFault occurs
// 
// TODO: We need to creaete a _start symbol and use that to fetch variables we place in the bootloader to
// avoid calling convention issues 
//
extern const __stackguard_lower: [*]const u8;
export fn kernelEntry() callconv(.naked) noreturn {
    asm volatile (
        \\ movq %[new_stack], %%rsp
        \\ call kernelTrampoline
        :
        // TODO: search why the guide uses the - 0x10
        : [new_stack] "r" (@intFromPtr(&__stackguard_lower)),
    );
    while (true)
        // As a reminder: volatile keyword is the same as in C.
        // "volatile" specifies the compiler that memory can be modified asynchronously
        // by something outside the program (e.g.  hardware devices, interrupt). 
        // That way we ensure code executed is exactly the same we wrote and avoid 
        // compiler to add optimizations to our code.
        //
        // From official docs: https://ziglang.org/documentation/master/#volatile
        // "Loads and stores in a volatile variable, are guaranteed to all happen
        // and in the same order as in source code"
        asm volatile ("hlt");
}

export fn kernelTrampoline(boot_info: bootloader.BootInfo) callconv(.winapi) noreturn {
    kernelMain(boot_info) catch {
        @panic("exiting...");
    };
    unreachable;
}

fn kernelMain(boot_info: bootloader.BootInfo) !void {
    try validateBootInfo(boot_info);
    
    const s = serial.init();
    klog.init(s);
    const str = "[*] Hello World, here kernel! :]\n";
    log.info(str,.{});
    // s.writeString(str);
    while (true) asm volatile("hlt");
}

fn validateBootInfo(boot_info: bootloader.BootInfo) !void {
    if (boot_info.magic != bootloader.magic) return error.InvalidMagic;
}
