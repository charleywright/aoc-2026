const std = @import("std");
const Timestamp = std.Io.Clock.Timestamp;

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    const input = "[*8] [8] [oct] [/2] [*9] [1->9] [0->9] [bksp] [2]";
    const input_buttons = try parse_buttons(alloc, input);

    var before = Timestamp.now(io.io(), .boot);
    const input_sum = try button_combos_sum(alloc, input_buttons);
    var after = Timestamp.now(io.io(), .boot);
    var elapsed = before.durationTo(after);
    std.debug.print("sum: {} in {f}\n", .{ input_sum, elapsed.raw });

    before = .now(io.io(), .boot);
    const input_sum2 = try button_combos_sum2(alloc, input_buttons);
    after = .now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("sum2 {} in {f}\n", .{ input_sum2, elapsed.raw });
}

const button_type = enum {
    append,
    multiply,
    divide,
    replace,
    oct,
    backspace,
};

const button = union(button_type) {
    append: u8,
    multiply: u8,
    divide: u8,
    replace: replace_button,
    oct: void,
    backspace: void,

    fn press(self: button, other: usize) usize {
        return switch (self) {
            button.append => |value| other * 10 + @as(usize, value),
            button.multiply => |value| other * @as(usize, value),
            button.divide => |value| other / @as(usize, value),
            button.replace => |replace| replace_char(other, replace.from, replace.to),
            button.oct => dec_oct_roundtrip(other),
            button.backspace => other / 10,
        };
    }
};

const replace_button = struct {
    from: u8,
    to: u8,
};

fn parse_buttons(alloc: std.mem.Allocator, input: []const u8) ![]const button {
    var buttons = try std.ArrayList(button).initCapacity(alloc, 8);
    var iter = std.mem.splitScalar(u8, input, ' ');
    try buttons.append(alloc, try parse_button(iter.first()));
    while (iter.next()) |input_part| try buttons.append(alloc, try parse_button(input_part));
    return buttons.toOwnedSlice(alloc);
}

fn parse_button(input: []const u8) !button {
    if (input.len == 0 or input[0] != '[' or input[input.len - 1] != ']') return error.Invalid;
    const inner = input[1 .. input.len - 1];

    if (std.mem.eql(u8, inner, "oct")) return .{ .oct = @as(void, undefined) };
    if (std.mem.eql(u8, inner, "bksp")) return .{ .backspace = @as(void, undefined) };

    if (inner[0] == '*') {
        const value = try std.fmt.parseInt(u8, inner[1..], 10);
        return .{ .multiply = value };
    }

    if (inner[0] == '/') {
        const value = try std.fmt.parseInt(u8, inner[1..], 10);
        return .{ .divide = value };
    }

    var split_iter = std.mem.splitSequence(u8, inner, "->");
    const from_input = split_iter.first();
    if (split_iter.next()) |to_input| {
        const from = try std.fmt.parseInt(u8, from_input, 10);
        const to = try std.fmt.parseInt(u8, to_input, 10);
        return .{ .replace = .{ .from = from, .to = to } };
    }

    const value = try std.fmt.parseInt(u8, inner, 10);
    return .{ .append = value };
}

fn replace_char(value: usize, from: u8, to: u8) usize {
    var v = value;
    var result = value;
    var part_idx: usize = 0;

    if (value == 0 and from == 0) return @as(usize, to);
    while (v > 0) {
        const part = v % 10;
        if (part == from) {
            const multiplier = std.math.pow(usize, 10, part_idx);
            result = result - (part * multiplier) + (@as(usize, to) * multiplier);
        }

        part_idx += 1;
        v /= 10;
    }

    return result;
}

fn dec_oct_roundtrip(value: usize) usize {
    var v = value;
    var result: usize = 0;
    var part_idx: usize = 0;
    while (v > 0) {
        const part = v % 8;
        result += std.math.pow(usize, 10, part_idx) * part;
        part_idx += 1;
        v /= 8;
    }
    return result;
}

fn button_combos_sum(alloc: std.mem.Allocator, buttons: []const button) !usize {
    var seen_sums = try std.ArrayList(usize).initCapacity(alloc, 1024);
    defer seen_sums.deinit(alloc);
    var final_sum: usize = 0;

    for (buttons) |b1| {
        for (buttons) |b2| {
            const sum2 = b2.press(b1.press(0));
            for (buttons) |b3| {
                const sum3 = b3.press(sum2);
                var seen = false;
                for (seen_sums.items) |seen_val| {
                    if (seen_val == sum3) {
                        seen = true;
                        break;
                    }
                }
                if (!seen) {
                    try seen_sums.append(alloc, sum3);
                    final_sum += sum3;
                }
            }
        }
    }

    return final_sum;
}

fn button_combos_sum2(alloc: std.mem.Allocator, buttons: []const button) !usize {
    var seen_sums = try std.ArrayList(usize).initCapacity(alloc, 16384);
    defer seen_sums.deinit(alloc);
    return try button_combos_sum2_step(alloc, &seen_sums, buttons, 0);
}

fn button_combos_sum2_step(alloc: std.mem.Allocator, seen_sums: *std.ArrayList(usize), buttons: []const button, initial: usize) !usize {
    var total_sum: usize = 0;
    for (buttons) |btn| {
        const sum = btn.press(initial);
        if (sum >= 10_000) continue;

        var seen = false;
        for (seen_sums.items) |seen_val| {
            if (seen_val == sum) {
                seen = true;
                break;
            }
        }
        if (seen) continue;
        try seen_sums.append(alloc, sum);
        total_sum += sum;
        total_sum += try button_combos_sum2_step(alloc, seen_sums, buttons, sum);
    }
    return total_sum;
}

test "parser" {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqualDeep;

    const buttons = try parse_buttons(alloc, "[9] [*9] [/2] [1->9] [oct] [bksp]");
    defer alloc.free(buttons);
    try eq(buttons[0], button{ .append = 9 });
    try eq(buttons[1], button{ .multiply = 9 });
    try eq(buttons[2], button{ .divide = 2 });
    try eq(buttons[3], button{ .replace = .{ .from = 1, .to = 9 } });
    try eq(buttons[4], button{ .oct = @as(void, undefined) });
    try eq(buttons[5], button{ .backspace = @as(void, undefined) });
}

test "sum" {
    const alloc = std.testing.allocator;
    const buttons = try parse_buttons(alloc, "[9] [*9] [/2] [1->9] [oct] [bksp]");
    defer alloc.free(buttons);
    const sum = try button_combos_sum(alloc, buttons);
    try std.testing.expectEqual(sum, 4268);
}

test "replace char" {
    const eq = std.testing.expectEqual;

    try eq(808, replace_char(101, 1, 8));
    try eq(8, replace_char(0, 0, 8));
}

test "dec octal roundtrip" {
    const eq = std.testing.expectEqual;

    try eq(173, dec_oct_roundtrip(123));
    try eq(255, dec_oct_roundtrip(173));
}
