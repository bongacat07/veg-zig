const std = @import("std");

const Slot = struct { key: [16]u8, value: [32]u8, hash: u64, value_len: u8, status: u8, probe_distance: u16, padding: [4]u8 };

const TABLE_SIZE: usize = 1 << 21;
const MASK: usize = TABLE_SIZE - 1;
const MAX_KEYS: usize = 1_000_000;
const EMPTY: u8 = 0x00;
const OCCUPIED: u8 = 0x01;

inline fn inline_hash(key: *const [16]u8) u64 {
    return std.hash.Wyhash.hash(123, key);
}

var Vegosh: [TABLE_SIZE]Slot align(64) = undefined;
var key_count: usize = 0;

fn init() void {
    key_count = 0;
    @memset(&Vegosh, std.mem.zeroes(Slot));
    std.debug.assert(@intFromPtr(&Vegosh) % 64 == 0);
}

comptime {
    std.debug.assert(@sizeOf(Slot) == 64);
}

pub fn main() void {
    std.debug.print("Hello World\n", .{});
}

fn insert(key: *const [16]u8, value: *const [32]u8, value_len: u8) i32 {
    if (key_count >= MAX_KEYS) {
        return -1;
    }
    const hash = inline_hash(key);
    var index = @as(usize, hash) & MASK;

    var v = [_]u8{0} ** 32;
    const n = @min(value_len, 32);
    @memcpy(v[0..n], value[0..n]);

    var incoming = Slot{
        .key = key.*,
        .value = v,
        .hash = hash,
        .value_len = value_len,
        .status = OCCUPIED,
        .probe_distance = 0,
        .padding = [_]u8{0} ** 4,
    };

    while (true) {
        var slot = &Vegosh[index];

        if (slot.status == EMPTY) {
            slot.* = incoming;
            key_count += 1;
            return 0;
        }

        if (slot.hash == incoming.hash and std.mem.eql(u8, &slot.key, &incoming.key)) {
            slot.value = incoming.value;
            slot.value_len = incoming.value_len;
            return 1;
        }

        if (incoming.probe_distance > slot.probe_distance) {
            std.mem.swap(Slot, slot, &incoming);
        }

        index = (index + 1) & MASK;
        incoming.probe_distance += 1;
    }
}

fn get(key: *const [16]u8, out_value: *[32]u8, out_value_len: *u8) i32 {
    const hash = inline_hash(key);
    var index = @as(usize, hash) & MASK;
    var current_probe_distance: u16 = 0;

    while (true) {
        const slot = &Vegosh[index];

        if (slot.status == EMPTY) {
            return -1;
        }

        if (slot.hash == hash and std.mem.eql(u8, &slot.key, key)) {
            out_value.* = slot.value;
            out_value_len.* = slot.value_len;
            return 0;
        }

        if (current_probe_distance > slot.probe_distance) {
            return -1;
        }

        index = (index + 1) & MASK;
        current_probe_distance += 1;
    }
}

fn size() usize {
    return key_count;
}

fn clear() void {
    key_count = 0;
    @memset(&Vegosh, std.mem.zeroes(Slot));
}

pub fn delete(key: *const [16]u8) i32 {
    const hash = inline_hash(key);
    var index = @as(usize, hash) & MASK;
    var dist: u16 = 0;

    while (true) {
        const slot = &Vegosh[index];

        if (slot.status == EMPTY) {
            return -1;
        }
        if (slot.hash == hash and std.mem.eql(u8, &slot.key, key)) {
            break;
        }
        if (slot.probe_distance < dist) {
            return -1;
        }

        index = (index + 1) & MASK;
        dist += 1;
    }

    while (true) {
        const next = (index + 1) & MASK;
        const next_slot = &Vegosh[next];

        if (next_slot.status == EMPTY or next_slot.probe_distance == 0) {
            Vegosh[index] = std.mem.zeroes(Slot);
            break;
        }

        Vegosh[index] = next_slot.*;
        Vegosh[index].probe_distance -= 1;

        index = next;
    }

    key_count -= 1;
    return 0;
}
