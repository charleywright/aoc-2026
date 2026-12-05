const std = @import("std");
const Timestamp = std.Io.Clock.Timestamp;

const input_data = @embedFile("input.txt");

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    const input_lines = try lines(alloc, input_data);
    var io = std.Io.Threaded.init(alloc, .{});

    var before = Timestamp.now(io.io(), .boot);
    var required_steps: usize = 0;
    for (input_lines) |input_line| {
        const solution = try find_shortest_pattern(alloc, input_line);
        defer alloc.free(solution);
        required_steps += solution.len;
    }
    var after = Timestamp.now(io.io(), .boot);
    var elapsed = before.durationTo(after);
    std.debug.print("needs {} steps, took {f}\n", .{ required_steps, elapsed.raw });

    const input_joined = try join_lines(alloc, input_lines);
    before = .now(io.io(), .boot);
    const joined_solution = try find_shortest_pattern(alloc, input_joined);
    after = .now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("needs {} steps, took {f}\n", .{ joined_solution.len, elapsed.raw });
}

fn lines(allocator: std.mem.Allocator, str: []const u8) ![]const []const u8 {
    var buffer = try std.ArrayList([]const u8).initCapacity(allocator, 16);
    errdefer buffer.deinit(allocator);
    var iter = std.mem.splitScalar(u8, str, '\n');
    try buffer.append(allocator, iter.first());
    while (iter.next()) |line| try buffer.append(allocator, line);
    return try buffer.toOwnedSlice(allocator);
}

fn join_lines(allocator: std.mem.Allocator, input: []const []const u8) ![]const u8 {
    var buffer = try std.ArrayList(u8).initCapacity(allocator, 16384);
    for (input) |input_line| {
        try buffer.appendSlice(allocator, input_line);
    }
    return buffer.toOwnedSlice(allocator);
}

const wildcard: u8 = '?';

fn find_shortest_pattern(allocator: std.mem.Allocator, input: []const u8) ![]const u8 {
    // Since we need the shortest pattern we need to check patterns from length 1 to input.len
    // ? is a wildcard. If while matching we need it to be a value it should be replaced with that value
    // we don't handle replacing wildcards in the final pattern with suitable values
    //
    // Examples:
    //
    // rgbrgbrgbr
    //  r -> fail
    //  rg -> fail
    //  rgb -> success
    //
    // ?rv
    //  ? -> r -> fail
    //  ?r -> vr -> success
    //
    // o??v???y
    //  o -> fail
    //  o? -> ov -> fail
    //  o?? -> fail
    //  o??v -> fail
    //  o??v? -> o?yv? -> success
    //
    // ??bg?v??
    //  ? -> b -> fail
    //  ?? -> bg -> fail
    //  ??b -> fail
    //  ??bg -> ?vbg -> success
    //
    // ??b?????
    //  ? -> b -> success
    //
    // ???
    //  ? -> success

    //std.debug.print("finding pattern for {s}\n", .{input});
    for (1..input.len + 1) |i| {
        const pattern = try allocator.alloc(u8, i);
        defer allocator.free(pattern); // We copy before returning
        @memcpy(pattern, input[0..i]);
        //std.debug.print("testing pattern {s}\n", .{pattern});

        var pattern_idx: usize = 0;
        var valid_match = true;
        for (input[i..]) |char| {
            const p_idx = pattern_idx;
            pattern_idx += 1;
            pattern_idx %= pattern.len;

            if (char == wildcard) continue;

            const pattern_char = pattern[p_idx];
            if (pattern_char == wildcard) {
                // Replace the wildcard with its first non-wildcard match
                pattern[p_idx] = char;
                continue;
            }

            if (pattern_char != char) {
                valid_match = false;
                break;
            }
        }

        if (valid_match) {
            const result = try allocator.alloc(u8, pattern.len);
            @memcpy(result, pattern);
            return result;
        }
    }

    return error.NotFound;
}

fn test_pattern(input: []const u8, pattern: []const u8) !void {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqualSlices;

    const solution = try find_shortest_pattern(alloc, input);
    defer alloc.free(solution);

    try eq(u8, solution, pattern);
}

test "patterns" {
    try test_pattern("rgbrgbrgbr", "rgb");
    try test_pattern("?rv", "vr");
    try test_pattern("o??v???y", "o?yv?");
    try test_pattern("??bg?v??", "?vbg");
    try test_pattern("??b?????", "b");
    try test_pattern("???", "?");
}
