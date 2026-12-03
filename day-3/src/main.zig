const std = @import("std");

const input = @embedFile("input.txt");

pub fn main() !void {
    var allocator = std.heap.smp_allocator;
    const input_lines = try lines(allocator, input);
    defer allocator.free(input_lines);
    const square_count = try count_squares(input_lines);
    std.debug.print("squares: {}\n", .{square_count});
}

fn lines(allocator: std.mem.Allocator, str: []const u8) ![]const []const u8 {
    var buffer = try std.ArrayList([]const u8).initCapacity(allocator, 16);
    errdefer buffer.deinit(allocator);
    var iter = std.mem.splitScalar(u8, str, '\n');
    try buffer.append(allocator, iter.first());
    while (iter.next()) |line| try buffer.append(allocator, line);
    return try buffer.toOwnedSlice(allocator);
}

const tree = '#';

fn count_squares(map: []const []const u8) !usize {
    // We only consider squares with sides of equal length, not rectangles
    // By iterating left to right and top to bottom we never consider squares behind or above us
    // We assume each line is the same length, so we don't have to bounds check the X coordinate

    var square_count: usize = 0;

    for (map, 0..) |line, line_idx| {
        for (line, 0..) |char, char_idx| {
            if (char != tree) continue;

            // We found a tree, now scan forward within the line for any more trees in the line
            const remaining_line = line[char_idx + 1 ..];
            for (remaining_line, (char_idx + 1)..) |char2, char2_idx| {
                if (char2 != tree) continue;

                // We found a second tree, calculate the size of the square
                const square_size = char2_idx - char_idx;

                // Now we need to check the bottom two corners:
                //  - (char_idx, line_idx + square_size)
                //  - (char2_idx, line_idx + square_size)

                // Is the bottom line in range
                const bottom_line_idx = line_idx + square_size;
                if (bottom_line_idx >= map.len) continue;
                const bottom_line = map[bottom_line_idx];

                if (bottom_line[char_idx] == tree and bottom_line[char2_idx] == tree) {
                    square_count += 1;
                }
            }
        }
    }

    return square_count;
}

test "squares" {
    const expectEqual = std.testing.expectEqual;
    const allocator = std.testing.allocator;

    const map1 =
        \\#...#
        \\.....
        \\.....
        \\.....
        \\#...#
    ;
    const lines1 = try lines(allocator, map1);
    try expectEqual(try count_squares(lines1), 1);
    allocator.free(lines1);

    const map2 =
        \\.#..#
        \\.....
        \\.....
        \\.#..#
        \\.....
    ;
    const lines2 = try lines(allocator, map2);
    try expectEqual(try count_squares(lines2), 1);
    allocator.free(lines2);

    const map3 =
        \\.....
        \\.....
        \\.##..
        \\.##..
        \\.....
    ;
    const lines3 = try lines(allocator, map3);
    try expectEqual(try count_squares(lines3), 1);
    allocator.free(lines3);

    const map4 =
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    ;
    const lines4 = try lines(allocator, map4);
    try expectEqual(try count_squares(lines4), 1);
    allocator.free(lines4);

    const map5 =
        \\#..#
        \\.##.
        \\.##.
        \\#..#
    ;
    const lines5 = try lines(allocator, map5);
    try expectEqual(try count_squares(lines5), 2);
    allocator.free(lines5);

    const map6 =
        \\#...#
        \\.....
        \\..#.#
        \\.....
        \\#.#.#
    ;
    const lines6 = try lines(allocator, map6);
    try expectEqual(try count_squares(lines6), 2);
    allocator.free(lines6);

    const map7 =
        \\#...#..
        \\.......
        \\..#...#
        \\.......
        \\#...#..
        \\.......
        \\..#...#
    ;
    const lines7 = try lines(allocator, map7);
    try expectEqual(try count_squares(lines7), 2);
    allocator.free(lines7);

    const map8 =
        \\.##..
        \\.##.#
        \\.....
        \\#.##.
        \\..##.
    ;
    const lines8 = try lines(allocator, map8);
    try expectEqual(try count_squares(lines8), 2);
    allocator.free(lines8);

    const map9 =
        \\#.#.#
        \\.....
        \\#.#.#
        \\.....
        \\#.#.#
    ;
    const lines9 = try lines(allocator, map9);
    try expectEqual(try count_squares(lines9), 5);
    allocator.free(lines9);

    const map10 =
        \\#####
        \\#####
        \\#####
        \\#####
        \\#####
    ;
    const lines10 = try lines(allocator, map10);
    try expectEqual(try count_squares(lines10), 30);
    allocator.free(lines10);
}
