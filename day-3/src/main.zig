const std = @import("std");
const Timestamp = std.Io.Clock.Timestamp;

const input = @embedFile("input.txt");

pub fn main() !void {
    var allocator = std.heap.smp_allocator;
    const input_lines = try lines(allocator, input);
    defer allocator.free(input_lines);

    var io = std.Io.Threaded.init(allocator, .{});
    var before = Timestamp.now(io.io(), .boot);
    const square_count1 = count_squares1(input_lines);
    var after = Timestamp.now(io.io(), .boot);
    std.debug.print("squares: {} took {f}\n", .{ square_count1, before.durationTo(after).raw });

    before = .now(io.io(), .boot);
    const square_count2 = count_squares2(input_lines);
    after = .now(io.io(), .boot);
    std.debug.print("squares2: {} took {f}\n", .{ square_count2, before.durationTo(after).raw });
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

fn count_squares1(map: []const []const u8) usize {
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

const pos2 = struct { x: usize, y: usize };
const square = struct { tl: pos2, br: pos2 };

fn count_squares2(map: []const []const u8) usize {
    // We only consider squares with sides of equal length, not rectangles
    // Sides are 2d displacements, e.g. (1, 2)
    // We assume all lines in the map are the same length to avoid bounds checks
    //
    // .#...
    // ....#
    // .....
    // #....
    // ...#.
    //
    // In this square the top side is (3, 1) so we can calulate the other corners:
    //   (-1, 3), (2, 4)
    //
    // Since we iterate from top left to bottom right we don't need to look left or up.
    //
    // In this example the top tree is the first corner we match, then we find the leftmost one.
    // That gives an edge (vector) of (-4, 2). We can then calculate the others: (2, 4), (-2, 6)
    // ....#..
    // .......
    // #......
    // .......
    // ......#
    // .......
    // ..#....
    //
    // We always find the vector between the topmost point and either the top left or top right.
    // If we have the top left, we need to rotate the vector 90° counter-clockwise.
    // If we have the top right, we need to rotate the vector 90° clockwise.
    // Rotate clockwise: (x,y) -> (-y, x)
    // Rotate counter-clockwise: (x,y) -> (y, -x)
    // The last point is then the sum of the two vectors
    //
    // One last example, offsets are relative to the upper left corner:
    //    0 1 2 3 4 5 6
    //  0 . . # . . . .
    //  1 . . . . # . .
    //  2 . # . . . . #
    //  3 . . . # . . .
    //  4 # . . . . # .
    //  5 . . # . . . .
    //  6 . . . . # . .
    //
    // (2, 0): (2, 1), (-1, 2), (1, 3)  clockwise
    // (2, 0): (4, 2), (-2, 4), (2, 6)  clockwise
    // (4, 1): (2, 1), (-1, 2), (1, 3)  clockwise
    // (4, 1): (-3, 1), (1, 3), (-2, 4) 'clockwise
    // (1, 2): (2, 1), (-1, 2), (1, 3)  clockwise
    // (3, 3): (2, 1), (-1, 2), (1, 3)  clockwise

    var square_count: usize = 0;
    var seen_squares: [16]square = undefined;
    var seen_buffer = std.ArrayList(square).initBuffer(&seen_squares);

    for (map, 0..) |line, line_idx| {
        for (line, 0..) |char, char_idx| {
            if (char != tree) continue;
            // std.debug.print("matched ({},{})\n", .{ char_idx, line_idx });

            // We found a tree, now look forward for another tree
            seen_buffer.clearRetainingCapacity();
            for (map[line_idx..], line_idx..) |line2, line2_idx| {
                for (line2, 0..) |char2, char2_idx| {
                    // Skip chars in the current line we've already iterated
                    if (line2_idx <= line_idx and char2_idx <= char_idx) continue;

                    // We need another tree
                    if (char2 != tree) continue;
                    // std.debug.print("match2: ({},{})\n", .{ char2_idx, line2_idx });

                    // Calculate the vector between the first and second tree
                    const dx = @as(isize, @intCast(char2_idx)) - @as(isize, @intCast(char_idx));
                    const dy = @as(isize, @intCast(line2_idx)) - @as(isize, @intCast(line_idx));
                    // std.debug.print("v1 ({},{})\n", .{ dx, dy });

                    // Calculate & check the third tree, using the clockwise/anti-clockwise rule
                    const dx2 = if (dx <= 0) dy else -dy;
                    const dy2 = if (dx <= 0) -dx else dx;
                    // std.debug.print("v2 ({},{})\n", .{ dx2, dy2 });
                    if (dx2 < 0 and @abs(dx2) > char_idx) continue;
                    const char3_idx: usize = @intCast(@as(isize, @intCast(char_idx)) + dx2);
                    if (dy2 < 0 and @abs(dy2) > line_idx) continue;
                    const line3_idx: usize = @intCast(@as(isize, @intCast(line_idx)) + dy2);
                    // std.debug.print("p2 ({},{})\n", .{ char3_idx, line3_idx });
                    if (char3_idx >= line.len or line3_idx >= map.len) continue;
                    if (map[line3_idx][char3_idx] != tree) continue;

                    // Calculate & check the fourth tree using the sum of vectors
                    const dx3 = dx + dx2;
                    const dy3 = dy + dy2;
                    // std.debug.print("v3 ({},{})\n", .{ dx3, dy3 });
                    if (dx3 < 0 and @abs(dx3) > char_idx) continue;
                    const char4_idx: usize = @intCast(@as(isize, @intCast(char_idx)) + dx3);
                    if (dy3 < 0 and @abs(dy3) > line_idx) continue;
                    const line4_idx: usize = @intCast(@as(isize, @intCast(line_idx)) + dy3);
                    // std.debug.print("p3 ({},{})\n", .{ char4_idx, line4_idx });
                    if (char4_idx >= line.len or line4_idx >= map.len) continue;
                    if (map[line4_idx][char4_idx] != tree) continue;

                    const tl = pos2{ .x = char_idx, .y = line_idx };
                    const br = pos2{ .x = char4_idx, .y = line4_idx };
                    const sq = square{ .tl = tl, .br = br };
                    var seen = false;
                    for (seen_buffer.items) |s| if (std.meta.eql(s, sq)) {
                        seen = true;
                        break;
                    };
                    if (seen) continue;
                    seen_buffer.appendAssumeCapacity(sq);

                    // std.debug.print("counting match\n", .{});
                    square_count += 1;
                }
            }
        }
    }

    return square_count;
}

test "squares part1" {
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
    try expectEqual(try count_squares1(lines1), 1);
    allocator.free(lines1);

    const map2 =
        \\.#..#
        \\.....
        \\.....
        \\.#..#
        \\.....
    ;
    const lines2 = try lines(allocator, map2);
    try expectEqual(try count_squares1(lines2), 1);
    allocator.free(lines2);

    const map3 =
        \\.....
        \\.....
        \\.##..
        \\.##..
        \\.....
    ;
    const lines3 = try lines(allocator, map3);
    try expectEqual(try count_squares1(lines3), 1);
    allocator.free(lines3);

    const map4 =
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    ;
    const lines4 = try lines(allocator, map4);
    try expectEqual(try count_squares1(lines4), 1);
    allocator.free(lines4);

    const map5 =
        \\#..#
        \\.##.
        \\.##.
        \\#..#
    ;
    const lines5 = try lines(allocator, map5);
    try expectEqual(try count_squares1(lines5), 2);
    allocator.free(lines5);

    const map6 =
        \\#...#
        \\.....
        \\..#.#
        \\.....
        \\#.#.#
    ;
    const lines6 = try lines(allocator, map6);
    try expectEqual(try count_squares1(lines6), 2);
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
    try expectEqual(try count_squares1(lines7), 2);
    allocator.free(lines7);

    const map8 =
        \\.##..
        \\.##.#
        \\.....
        \\#.##.
        \\..##.
    ;
    const lines8 = try lines(allocator, map8);
    try expectEqual(try count_squares1(lines8), 2);
    allocator.free(lines8);

    const map9 =
        \\#.#.#
        \\.....
        \\#.#.#
        \\.....
        \\#.#.#
    ;
    const lines9 = try lines(allocator, map9);
    try expectEqual(try count_squares1(lines9), 5);
    allocator.free(lines9);

    const map10 =
        \\#####
        \\#####
        \\#####
        \\#####
        \\#####
    ;
    const lines10 = try lines(allocator, map10);
    try expectEqual(try count_squares1(lines10), 30);
    allocator.free(lines10);
}

test "squares part2" {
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
    try expectEqual(try count_squares2(lines1), 1);
    allocator.free(lines1);

    const map2 =
        \\.#...
        \\....#
        \\.....
        \\#....
        \\...#.
    ;
    const lines2 = try lines(allocator, map2);
    try expectEqual(try count_squares2(lines2), 1);
    allocator.free(lines2);

    const map3 =
        \\..#..
        \\.....
        \\#...#
        \\.....
        \\..#..
    ;
    const lines3 = try lines(allocator, map3);
    try expectEqual(try count_squares2(lines3), 1);
    allocator.free(lines3);

    const map4 =
        \\....#..
        \\.......
        \\#......
        \\.......
        \\......#
        \\.......
        \\..#....
    ;
    const lines4 = try lines(allocator, map4);
    try expectEqual(try count_squares2(lines4), 1);
    allocator.free(lines4);

    const map5 =
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
    ;
    const lines5 = try lines(allocator, map5);
    try expectEqual(try count_squares2(lines5), 6);
    allocator.free(lines5);

    const map6 =
        \\..#....
        \\....#..
        \\.#....#
        \\...#...
        \\#....#.
        \\..#....
        \\....#..
    ;
    const lines6 = try lines(allocator, map6);
    try expectEqual(try count_squares2(lines6), 6);
    allocator.free(lines6);

    const map7 =
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    ;
    const lines7 = try lines(allocator, map7);
    try expectEqual(try count_squares2(lines7), 5);
    allocator.free(lines7);

    const map8 =
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
    ;
    const lines8 = try lines(allocator, map8);
    try expectEqual(try count_squares2(lines8), 196);
    allocator.free(lines8);
}
