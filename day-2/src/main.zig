const std = @import("std");

const input_file = @embedFile("input.txt");

pub fn main() !void {
    const allocator = std.heap.smp_allocator;
    const input_moves = try parse_colors(allocator, input_file);

    var bot = robot.init();
    for (input_moves) |move| {
        bot.advanceTo(move);
    }
    std.debug.print("bot took {} moves\n", .{bot.distance});

    const sorted_input = try sort_colors(allocator, input_moves);
    var bot2 = robot.init();
    for (sorted_input) |move| {
        bot2.advanceTo(move);
    }
    std.debug.print("bot took {} moves\n", .{bot2.distance});
}

const color = enum {
    red,
    orange,
    yellow,
    green,
    blue,
    violet,

    pub fn from_char(c: u8) !color {
        return switch (c) {
            'r' => color.red,
            'o' => color.orange,
            'y' => color.yellow,
            'g' => color.green,
            'b' => color.blue,
            'v' => color.violet,
            else => error.Unknown,
        };
    }
};

const robot = struct {
    current: color,
    distance: usize,

    pub fn init() robot {
        return .{ .current = .red, .distance = 0 };
    }

    pub fn step(self: *robot) void {
        const next = switch (self.current) {
            color.red => color.orange,
            color.orange => color.yellow,
            color.yellow => color.green,
            color.green => color.blue,
            color.blue => color.violet,
            color.violet => color.red,
        };
        self.current = next;
        self.distance += 1;
    }

    pub fn advanceTo(self: *robot, next: color) void {
        self.step();
        while (self.current != next) {
            self.step();
        }
    }
};

fn parse_colors(allocator: std.mem.Allocator, input: []const u8) ![]color {
    var list = try std.ArrayList(color).initCapacity(allocator, 1024);
    errdefer list.deinit(allocator);
    for (input) |char| {
        const value = try color.from_char(char);
        try list.append(allocator, value);
    }
    return list.toOwnedSlice(allocator);
}

const seen_colors = struct {
    red: bool,
    orange: bool,
    yellow: bool,
    green: bool,
    blue: bool,
    violet: bool,

    fn either(self: seen_colors, other: seen_colors) seen_colors {
        return .{
            .red = self.red or other.red,
            .orange = self.orange or other.orange,
            .yellow = self.yellow or other.yellow,
            .green = self.green or other.green,
            .blue = self.blue or other.blue,
            .violet = self.violet or other.violet,
        };
    }

    fn mark(self: *seen_colors, c: color) void {
        switch (c) {
            .red => self.red = true,
            .orange => self.orange = true,
            .yellow => self.yellow = true,
            .green => self.green = true,
            .blue => self.blue = true,
            .violet => self.violet = true,
        }
    }

    fn seen(self: seen_colors, c: color) bool {
        return switch (c) {
            .red => self.red,
            .orange => self.orange,
            .yellow => self.yellow,
            .green => self.green,
            .blue => self.blue,
            .violet => self.violet,
        };
    }

    fn seen_all(self: seen_colors) bool {
        return self.red and self.orange and self.yellow and self.green and self.blue and self.violet;
    }
};

fn largest_distance(starting: color, prohibit: seen_colors, colors: []const color) ?color {
    var allowed = seen_colors{
        .red = false,
        .orange = false,
        .yellow = false,
        .green = false,
        .blue = false,
        .violet = false,
    };
    for (colors) |c| {
        switch (c) {
            .red => allowed.red = !prohibit.red,
            .orange => allowed.orange = !prohibit.orange,
            .yellow => allowed.yellow = !prohibit.yellow,
            .green => allowed.green = !prohibit.green,
            .blue => allowed.blue = !prohibit.blue,
            .violet => allowed.violet = !prohibit.violet,
        }
        if (allowed.either(prohibit).seen_all()) break;
    }
    switch (starting) {
        .red => {
            if (allowed.red) return .red;
            if (allowed.violet) return .violet;
            if (allowed.blue) return .blue;
            if (allowed.green) return .green;
            if (allowed.yellow) return .yellow;
            if (allowed.orange) return .orange;
        },
        .orange => {
            if (allowed.orange) return .orange;
            if (allowed.red) return .red;
            if (allowed.violet) return .violet;
            if (allowed.blue) return .blue;
            if (allowed.green) return .green;
            if (allowed.yellow) return .yellow;
        },
        .yellow => {
            if (allowed.yellow) return .yellow;
            if (allowed.orange) return .orange;
            if (allowed.red) return .red;
            if (allowed.violet) return .violet;
            if (allowed.blue) return .blue;
            if (allowed.green) return .green;
        },
        .green => {
            if (allowed.green) return .green;
            if (allowed.yellow) return .yellow;
            if (allowed.orange) return .orange;
            if (allowed.red) return .red;
            if (allowed.violet) return .violet;
            if (allowed.blue) return .blue;
        },
        .blue => {
            if (allowed.blue) return .blue;
            if (allowed.green) return .green;
            if (allowed.yellow) return .yellow;
            if (allowed.orange) return .orange;
            if (allowed.red) return .red;
            if (allowed.violet) return .violet;
        },
        .violet => {
            if (allowed.violet) return .violet;
            if (allowed.blue) return .blue;
            if (allowed.green) return .green;
            if (allowed.yellow) return .yellow;
            if (allowed.orange) return .orange;
            if (allowed.red) return .red;
        },
    }
    return null;
}

fn sort_colors(allocator: std.mem.Allocator, colors: []const color) ![]color {
    var list = try std.ArrayList(color).initCapacity(allocator, colors.len);
    errdefer list.deinit(allocator);

    var seen = seen_colors{
        .red = false,
        .orange = false,
        .yellow = false,
        .green = false,
        .blue = false,
        .violet = false,
    };
    var current = color.red;
    for (colors) |c| {
        if (seen.seen(c)) continue;

        const next_best = largest_distance(current, seen, colors) orelse {
            break;
        };
        current = next_best;
        seen.mark(next_best);

        for (colors) |r| {
            if (r == next_best) try list.append(allocator, next_best);
        }
    }
    return list.toOwnedSlice(allocator);
}
