pub inline fn inb(port: u16) u8 {
    return asm volatile("in %[port], %[ret]"
        : [ret] "={al}" (-> u8)
        : [port] "{dx}" (port));
}

pub inline fn outb(value :u8, port: u16) void {
    asm volatile("out %[value], %[port]"
        :
        :[value]  "{al}" (value),
        [port] "{dx}" (port)
         );
}

pub inline fn relax() void {
    // function used to wait
    asm volatile ("rep nop");
}
