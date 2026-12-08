const arch = @import("kernel").arch;


pub const Serial = struct { 
    const Self = @This();
    const WriteFn = *const fn (u8) void;
    const ReadFn = *const fn () ?u8;

    _write_fn: WriteFn = undefined,
    _read_fn: ReadFn = undefined,
    pub fn write(self: Self, b: u8) void {
        self._write_fn(b);
    }
    pub fn writeString(self: Self, str: [] const u8) usize {
        for (str) |b| {
            self._write_fn(b);
        }
        return str.len;
    }
};

pub fn init() Serial {
    var serial = Serial{};
    const baud = 115200;
    arch.serial.initSerial(&serial, .com1, baud);
    return serial;
}

