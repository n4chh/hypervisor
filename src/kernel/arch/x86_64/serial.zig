
const kernel = @import("kernel");
// https://wiki.osdev.org/Serial_Ports
pub const Ports = enum(u16){
    com1 = 0x3F8,
    com2 = 0x2F8,
    com3 = 0x3E8,
    com4 = 0x2E8,
};

// DLAB - Divisor Latch Access Bit
const PortsOffsets = struct {
    // Receiver Buffer: DLAB = 0,R
    pub const rxr = 0;
    // Transmitter Buffer: DLAB = 0, W
    pub const txr = 0;
    // Interrupt Enable Register: DLAB = 0, R/W
    pub const ier = 1;
    // Divisor Latch Low bit: DLAB = 1, R/W
    pub const dll = 0;
    // Divisor Latch High bit: DLAB = 1, R/W
    pub const dlh = 1;
    // Interrupt Identification Register: DLAB = X, R
    pub const idr = 2;
    // FIFO Control Register: DLAB = X, W
    pub const fcr = 2;
    // Line Control Register: DLAB = X, R/W -- The most significant byte is DLAB
    pub const lcr = 3;
    // Modem Control Register: DLAB = X, R/W
    pub const mcr = 4;
    // Line Status Register: DLAB = X, R
    pub const lsr = 5;
    // Modem Status Register: DLAB = X, R
    pub const msr = 6;
    // Scratch Register: DLAB = X, R/W
    pub const sr = 7;

};

const am = @import("asm.zig");
// const kernel = @import("kernel");
const arch = kernel.arch;
const Serial = kernel.serial.Serial;

const CLOCK_TICKS_PER_SECOND = 115200;

pub fn initSerial(serial: *Serial,port: Ports, baud: u32) void {
    const p = @intFromEnum(port);
    // am.outb(0b00_000_0_00, p + PortsOffsets.lcr);
    // IMV this should be like that to set 8n1: 8 bits should be setting 11 lowbits of lcr
    am.outb(0b00_000_0_11, p + PortsOffsets.lcr);
    
    // Disable Interrupt and FIFO
    am.outb(0, p + PortsOffsets.ier);
    am.outb(0, p + PortsOffsets.fcr);

    const divisor =  CLOCK_TICKS_PER_SECOND / baud;
    const lcr = am.inb(p + PortsOffsets.lcr);
    // 1. Set DLAB
    am.outb(lcr | 0b1_000_0000, p + PortsOffsets.lcr);
    // 2. Set divisor least significant bit to DLAB least significant bit
    am.outb(@truncate(divisor & 0xff), p + PortsOffsets.dll);
    // 3. Set divisor most significant bit to DLAB most significant bit
    am.outb(@truncate((divisor>>8) & 0xff), p + PortsOffsets.dlh);
    // 4. Disable DLAB 
    // am.outb(lcr & 0b0111_1111, p + PortsOffsets.lcr);
    // After disabling, Zig guide sets everything, my judgement after reading https://wiki.osdev.org/Serial_Ports is we only need 
    // to set bytes 1 and 0 in order to use 8n1 (8 data bits no parity 1 stop bit)
    // We use lcr previous value which is: 0b0000_0011
    am.outb(lcr, p + PortsOffsets.lcr);
    serial._write_fn = switch (port) {
        .com1 => writeCOM1,
        .com2 => writeCOM2,
        .com3 => writeCOM3,
        .com4 => writeCOM4,
    };
}

fn writeCOM1(byte: u8) void {
    writeChar(byte, .com1);
}
fn writeCOM2(byte: u8) void {
    writeChar(byte, .com2);
}
fn writeCOM3(byte: u8) void {
    writeChar(byte, .com3);
}
fn writeCOM4(byte: u8) void {
    writeChar(byte, .com4);
}

pub fn writeChar(byte: u8, port: Ports) void {
    const p = @intFromEnum(port);
    // While Line Status Register Transmiter Holding register is not empty (lsr[5] bit is 0), we wait until we can send data
    while (am.inb(p + PortsOffsets.lsr & 0b0010_0000) == 0){
        am.relax();
    }

    am.outb(byte, p + PortsOffsets.txr);
}

pub fn readChar(port: Ports) u8 {
    // While Line Status Register Data Ready is not set (lsr[0] bit is 0), we wait until we can recieve data
    const p = @intFromEnum(port);
    while (am.inb(p + PortsOffsets.lsr & 0b0000_0001) == 0) {
        am.relax();
    }

    return am.inb(p + PortsOffsets.rxr);
}
