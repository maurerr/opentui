//! 64-bit atomics that also build on 32-bit targets (armv7), where Zig only has atomics up to 32 bits.
//! 64-bit targets use the builtins unchanged; 32-bit targets serialise through one global spinlock.
const std = @import("std");

const AtomicOrder = std.builtin.AtomicOrder;
const AtomicRmwOp = std.builtin.AtomicRmwOp;

pub const native = @sizeOf(usize) >= 8;

var lock: std.atomic.Value(u32) = .init(0);

fn acquire() void {
    while (lock.cmpxchgWeak(0, 1, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
}

fn release() void {
    lock.store(0, .release);
}

pub inline fn load(comptime T: type, ptr: *const T, comptime order: AtomicOrder) T {
    if (comptime native) return @atomicLoad(T, ptr, order);
    acquire();
    defer release();
    return ptr.*;
}

pub inline fn store(comptime T: type, ptr: *T, value: T, comptime order: AtomicOrder) void {
    if (comptime native) return @atomicStore(T, ptr, value, order);
    acquire();
    defer release();
    ptr.* = value;
}

pub inline fn rmw(comptime T: type, ptr: *T, comptime op: AtomicRmwOp, operand: T, comptime order: AtomicOrder) T {
    if (comptime native) return @atomicRmw(T, ptr, op, operand, order);
    acquire();
    defer release();
    const old = ptr.*;
    ptr.* = switch (op) {
        .Xchg => operand,
        .Add => old +% operand,
        .Sub => old -% operand,
        .And => old & operand,
        .Nand => ~(old & operand),
        .Or => old | operand,
        .Xor => old ^ operand,
        .Max => @max(old, operand),
        .Min => @min(old, operand),
    };
    return old;
}

pub fn Value(comptime T: type) type {
    if (native) return std.atomic.Value(T);
    return struct {
        raw: T,

        const Self = @This();

        pub fn init(value: T) Self {
            return .{ .raw = value };
        }

        pub fn load(self: *const Self, comptime order: AtomicOrder) T {
            return @This().loadRaw(&self.raw, order);
        }

        fn loadRaw(ptr: *const T, comptime order: AtomicOrder) T {
            return load_(T, ptr, order);
        }

        pub fn store(self: *Self, value: T, comptime order: AtomicOrder) void {
            store_(T, &self.raw, value, order);
        }

        pub fn swap(self: *Self, operand: T, comptime order: AtomicOrder) T {
            return rmw(T, &self.raw, .Xchg, operand, order);
        }

        pub fn fetchAdd(self: *Self, operand: T, comptime order: AtomicOrder) T {
            return rmw(T, &self.raw, .Add, operand, order);
        }

        pub fn fetchSub(self: *Self, operand: T, comptime order: AtomicOrder) T {
            return rmw(T, &self.raw, .Sub, operand, order);
        }

        pub fn cmpxchgStrong(self: *Self, expected: T, new: T, comptime success: AtomicOrder, comptime fail: AtomicOrder) ?T {
            _ = success;
            _ = fail;
            acquire();
            defer release();
            const old = self.raw;
            if (old != expected) return old;
            self.raw = new;
            return null;
        }

        pub fn cmpxchgWeak(self: *Self, expected: T, new: T, comptime success: AtomicOrder, comptime fail: AtomicOrder) ?T {
            return self.cmpxchgStrong(expected, new, success, fail);
        }
    };
}

const load_ = load;
const store_ = store;
