const std = @import("std");
const TS = std.Io.Timestamp;

const input_data = @embedFile("input.txt");

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    var before = TS.now(io.io(), .boot);
    const operations = try parse_operations(alloc, input_data);
    defer alloc.free(operations);
    var after = TS.now(io.io(), .boot);
    var elapsed = before.durationTo(after);
    std.debug.print("parsed {} operations in {f}\n", .{ operations.len, elapsed });

    before = TS.now(io.io(), .boot);
    const shovel = try resolve(operations, shovel_name);
    after = TS.now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("found shovel {any} in {f}\n", .{ shovel, elapsed });
}

fn parse_operations(alloc: std.mem.Allocator, input: []const u8) ![]Operation {
    var operations = try std.ArrayList(Operation).initCapacity(alloc, 16);
    var iter = std.mem.splitScalar(u8, input, '\n');
    try operations.append(alloc, try Operation.parse(iter.first()));
    while (iter.next()) |line| try operations.append(alloc, try Operation.parse(line));
    return try operations.toOwnedSlice(alloc);
}

const Name = struct {
    buffer: [6]u8,
    len: u3,

    pub fn new(name: []const u8) Name {
        var ret = Name{ .buffer = undefined, .len = 0 };
        @memset(ret.buffer[0..], 0);
        var len = name.len;
        if (len > 6) len = 6;
        ret.len = @intCast(len);
        @memcpy(ret.buffer[0..len], name[0..len]);
        return ret;
    }

    fn getName(self: *const Name) []const u8 {
        return self.buffer[0..self.len];
    }
};

const Operation = struct {
    name: Name,
    bounds: OperationBounds,

    pub fn parse(line: []const u8) !Operation {
        var iter = std.mem.splitScalar(u8, line, ' ');
        const name = Name.new(iter.first());
        _ = iter.next().?; // "is"
        const next = iter.next().?;

        if (std.mem.eql(u8, next, "at")) {
            const coord = iter.next().?;
            iter = std.mem.splitScalar(u8, coord, ',');
            const x = try std.fmt.parseInt(usize, iter.first(), 10);
            const y = try std.fmt.parseInt(usize, iter.next().?, 10);
            return .{ .name = name, .bounds = .{ .exact = .{ .x = x, .y = y } } };
        } else if (std.mem.eql(u8, next, "between")) {
            const first = Name.new(iter.next().?);
            _ = iter.next().?; // "and"
            const second = Name.new(iter.next().?);
            return .{ .name = name, .bounds = .{ .between = .{ .first = first, .second = second } } };
        } else if (next[0] == '+' or next[0] == '-') {
            const coord = next;
            _ = iter.next().?; // "from"
            const from = Name.new(iter.next().?);
            iter = std.mem.splitScalar(u8, coord, ',');
            const x = try std.fmt.parseInt(isize, iter.first(), 10);
            const y = try std.fmt.parseInt(isize, iter.next().?, 10);
            return .{ .name = name, .bounds = .{ .offset = .{ .x_offset = x, .y_offset = y, .from = from } } };
        } else {
            return error.InvalidBound;
        }
    }
};

const OperationBounds = union(enum) {
    exact: struct { x: usize, y: usize },
    offset: struct { x_offset: isize, y_offset: isize, from: Name },
    between: struct { first: Name, second: Name },
};

fn resolve(operations: []const Operation, name: []const u8) ![2]usize {
    for (operations) |operation| {
        if (!std.mem.eql(u8, name, operation.name.getName())) continue;

        switch (operation.bounds) {
            .exact => |coords| return .{ coords.x, coords.y },
            .offset => |offset| {
                const from = try resolve(operations, offset.from.getName());
                const x = @as(isize, @intCast(from[0])) + offset.x_offset;
                const y = @as(isize, @intCast(from[1])) + offset.y_offset;
                return .{ @as(usize, @intCast(x)), @as(usize, @intCast(y)) };
            },
            .between => |between| {
                const first = try resolve(operations, between.first.getName());
                const second = try resolve(operations, between.second.getName());
                const x = (first[0] + second[0]) / 2;
                const y = (first[1] + second[1]) / 2;
                return .{ x, y };
            },
        }
    }
    return error.NotFound;
}

const shovel_name = "SHOVEL";

test "parsing" {
    const alloc = std.testing.allocator;
    const input =
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    ;
    const operations = try parse_operations(alloc, input);
    defer alloc.free(operations);
    std.debug.print("parsed {} operations\n", .{operations.len});
    const shovel = try resolve(operations, shovel_name);
    std.debug.print("found shovel {any}\n", .{shovel});
}
