const std = @import("std");
const Timestamp = std.Io.Timestamp;

const input_data = @embedFile("input.txt");

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    const input_lines = try lines(alloc, input_data);
    defer alloc.free(input_lines);
    const input_grid = try parse_points(input_lines);
    std.debug.print("got grid with {} points\n", .{input_grid.point_count});

    var before = Timestamp.now(io.io(), .boot);
    const input_corners = find_corners(&input_grid);
    const input_center = try find_center(alloc, &input_grid, input_corners);
    var after = Timestamp.now(io.io(), .boot);
    var elapsed = before.durationTo(after);
    std.debug.print("found corners: {any} with center {} in {f}\n", .{ input_corners, input_center, elapsed });

    before = Timestamp.now(io.io(), .boot);
    var processed_grid = try process_grid(alloc, &input_grid, input_corners[0]);
    defer processed_grid.deinit(alloc);
    after = Timestamp.now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("processed {}x{} grid in {f}\n", .{ processed_grid.width(), processed_grid.height(), elapsed });
    print_grid(&processed_grid);

    before = Timestamp.now(io.io(), .boot);
    const constraints: [3]Constraint = .{
        .{ .id = 0, .x = 47, .y = 30 },
        .{ .id = 1, .x = 29, .y = 59 },
        .{ .id = 2, .x = 56, .y = 35 },
    };
    const slide = try solve(alloc, &processed_grid, &constraints);
    const coords = processed_grid.findId(2025).?;
    const target_x = @as(isize, @intCast(coords[0])) + slide[0];
    const target_y = @as(isize, @intCast(coords[1])) + slide[1];
    after = Timestamp.now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("solved: {},{} using slide {any} in {f}\n", .{ target_x, target_y, slide, elapsed });
    print_grid(&processed_grid);
}

fn lines(alloc: std.mem.Allocator, data: []const u8) ![]const []const u8 {
    var rows = try std.ArrayList([]const u8).initCapacity(alloc, 2000);
    var iter = std.mem.splitScalar(u8, data, '\n');
    try rows.append(alloc, iter.first());
    while (iter.next()) |row| try rows.append(alloc, row);
    return try rows.toOwnedSlice(alloc);
}

fn parse_points(point_lines: []const []const u8) !Grid {
    var g = Grid{ .points = undefined, .point_count = 0 };
    @memset(std.mem.sliceAsBytes(g.points[0..]), 0);

    for (point_lines) |line| {
        const id_end = std.mem.indexOf(u8, line, "-").?;
        const id_str = line[0..id_end];
        const connections_str = line[id_end + 1 ..];

        const id = try std.fmt.parseInt(u16, id_str, 10) - 1;
        var connections_iter = std.mem.splitScalar(u8, connections_str, ',');
        const p = g.getPointMut(id);
        while (connections_iter.next()) |connection_part| {
            const connection_id = try std.fmt.parseInt(u16, connection_part, 10) - 1;
            p.addConnection(connection_id);
            g.getPointMut(connection_id).addConnection(id);
        }
    }

    return g;
}

// Find the corners of a grid, with the result being adjacently ordered
// Note that this is multiple times slower than find_corners2 :/
fn find_corners(g: *const Grid) [4]u16 {
    var corners: [4]u16 = .{ 0, 0, 0, 0 };
    var current_corner: usize = 0;

    for (g.getPoints()) |p| {
        if (!p.isCorner()) continue;

        corners[current_corner] = p.id;
        current_corner += 1;
        //std.debug.print("starting with corner {}\n", .{p.id});

        // Once we have the first corner, we can traverse along each edge to find the other corners
        var current_id = p.id;
        var next_edge_id = p.connections[0];
        while (current_corner < 4) {
            //std.debug.print("checking edge {}, curr={}\n", .{ next_edge_id, current_id });

            // Find which of the edge's connections are another edge or corner
            for (g.getPoint(next_edge_id).getConnections()) |edge_connection| {
                const connected_point = g.getPoint(edge_connection);

                if (connected_point.isEdge() and connected_point.id != next_edge_id and connected_point.id != current_id) {
                    // An edge is guaranteed to only have at most two edge connections
                    // Since we know its not the edge we found it from, it must be the next one
                    // An edge can't be connected to two edges and a corner
                    current_id = next_edge_id;
                    next_edge_id = connected_point.id;
                    break;
                }

                if (connected_point.isCorner() and connected_point.id != next_edge_id and connected_point.id != current_id) {
                    //std.debug.print("found corner {} using {} curr {}\n", .{ connected_point.id, next_edge_id, current_id });
                    corners[current_corner] = connected_point.id;
                    current_corner += 1;

                    if (connected_point.connections[0] == next_edge_id or connected_point.connections[0] == current_id) {
                        next_edge_id = connected_point.connections[1];
                    } else {
                        next_edge_id = connected_point.connections[0];
                    }
                    current_id = connected_point.id;

                    break;
                }
            }
        }

        break;
    }

    return corners;
}

fn find_corners2(g: *const Grid) [4]u16 {
    var corners: [4]u16 = .{ 0, 0, 0, 0 };
    var current_corner: usize = 0;

    for (g.getPoints()) |point| {
        if (!point.isCorner()) continue;
        corners[current_corner] = point.id;
        current_corner += 1;
        if (current_corner >= 4) break;
    }

    return corners;
}

fn find_center(alloc: std.mem.Allocator, g: *const Grid, corners: [4]u16) !u16 {
    var start_points_buffer: [4]u16 = undefined;
    var start_points = std.ArrayListUnmanaged(u16).initBuffer(&start_points_buffer);
    start_points.appendSliceAssumeCapacity(&corners);
    var barriers: [2]u16 = .{ 0, 0 };
    var next_point: u16 = 0;
    var seen_points = try std.ArrayList(u16).initCapacity(alloc, 128);

    while (start_points.pop()) |start_point| {
        const start = g.getPoint(start_point);
        if (!start.isCorner()) return error.InvalidStart;
        @memcpy(barriers[0..], start.getConnections()[0..]);
        next_point = start_point;
        //std.debug.print("starting point {} with barriers {any}\n", .{ start_point, barriers });

        // Walk in a diagonal to the opposite corner
        diag: while (true) {
            // Find the next point the barriers have in common that isn't the currently processing point
            outer: for (g.getPoint(barriers[0]).getConnections()) |barrier0_connection| {
                if (barrier0_connection == next_point) continue;
                for (g.getPoint(barriers[1]).getConnections()) |barrier1_connection| {
                    if (barrier0_connection != barrier1_connection) continue;
                    next_point = barrier0_connection;
                    break :outer;
                }
            }
            //std.debug.print("new next point: {}\n", .{next_point});

            // Is the new next point a corner?
            if (g.getPoint(next_point).isCorner()) {
                if (std.mem.findScalar(u16, start_points.items, next_point)) |corner_idx| {
                    _ = start_points.swapRemove(corner_idx);
                }
                break :diag;
            }

            // Has the point been seen before? If so its the center
            if (std.mem.findScalar(u16, seen_points.items, next_point)) |_| {
                return next_point;
            }
            try seen_points.append(alloc, next_point);

            // Not a corner and not seen before, must be a new cross. Find the new barriers
            const next = g.getPoint(next_point);
            if (!next.isCross()) return error.InvalidNext;
            var new_barriers: [2]u16 = .{ 0, 0 };
            var new_barrier_idx: usize = 0;
            for (next.getConnections()) |next_connection| {
                if (next_connection == barriers[0] or next_connection == barriers[1]) continue;
                new_barriers[new_barrier_idx] = next_connection;
                new_barrier_idx += 1;
            }
            barriers = new_barriers;
            //std.debug.print("new barriers: {any}\n", .{barriers});
        }
    }

    return error.MissingCenter;
}

const Point = struct {
    id: u16,
    connections: [4]u16,
    connection_count: u4,

    fn getConnections(self: *const Point) []const u16 {
        return self.connections[0..self.connection_count];
    }

    fn addConnection(self: *Point, id: u16) void {
        for (self.connections[0..self.connection_count]) |connection| {
            if (connection == id) return;
        }
        self.connections[self.connection_count] = id;
        self.connection_count += 1;
    }

    fn isCorner(self: *const Point) bool {
        return self.connection_count == 2;
    }

    fn isEdge(self: *const Point) bool {
        return self.connection_count == 3;
    }

    fn isCross(self: *const Point) bool {
        return self.connection_count == 4;
    }
};

const Grid = struct {
    points: [2048]Point,
    point_count: u16,

    fn getPoints(self: *const Grid) []const Point {
        return self.points[0..self.point_count];
    }

    fn getPoint(self: *const Grid, id: u16) *const Point {
        return &self.points[id];
    }

    fn getPointMut(self: *Grid, id: u16) *Point {
        const p = &self.points[id];
        if (p.id != id) {
            p.id = id;
            self.point_count += 1;
        }
        return p;
    }
};

fn process_grid(alloc: std.mem.Allocator, g: *const Grid, top_left: u16) !ProcessedGrid {
    var points = try std.ArrayList([]ProcessedPoint).initCapacity(alloc, 50);
    var current_row = try std.ArrayList(ProcessedPoint).initCapacity(alloc, 50);

    const tl_point = g.getPoint(top_left);
    if (!tl_point.isCorner()) return error.InvalidCorner;
    const tl = ProcessedPoint{ .id = top_left, .up = -1, .left = -1, .down = @intCast(tl_point.connections[0]), .right = @intCast(tl_point.connections[1]) };
    try current_row.append(alloc, tl);
    //std.debug.print("top left {any}\n", .{tl});

    // Append all top edges
    var prev_point = tl_point;
    var current_point = g.getPoint(@intCast(tl.right));
    if (!current_point.isEdge()) return error.InvalidEdges; // Corner must be connected to two edges
    while (current_point.isEdge()) {
        // Since the current point is an edge, it will have:
        // - 1 or 2 edge connections
        // - 0 or 1 corner connections
        // - 1 cross connection
        // We can therefore determine left (prev edge), right (edge/corner), down (cross)

        var new_point = ProcessedPoint{ .id = current_point.id, .up = -1, .left = @intCast(prev_point.id), .down = -1, .right = -1 };
        var next_point = current_point;
        for (current_point.getConnections()) |connection| {
            const connected = g.getPoint(connection);
            if (connected.isCross()) {
                new_point.down = @intCast(connection);
            } else if (connected.isEdge() and connection != prev_point.id) {
                new_point.right = @intCast(connection);
                next_point = connected;
            } else if (connected.isCorner() and connection != prev_point.id) {
                new_point.right = @intCast(connection);
                next_point = connected;
            }
        }
        prev_point = current_point;
        current_point = next_point;
        try current_row.append(alloc, new_point);
        //std.debug.print("top {any}\n", .{new_point});
    }

    // Append top right corner
    var tr = ProcessedPoint{ .id = current_point.id, .up = -1, .left = @intCast(prev_point.id), .down = -1, .right = -1 };
    for (current_point.getConnections()) |connection| {
        if (connection == prev_point.id) continue;
        tr.down = @intCast(connection);
        break;
    }
    try current_row.append(alloc, tr);
    try points.append(alloc, try current_row.toOwnedSlice(alloc));
    //std.debug.print("top right {any}\n", .{tr});

    // Process each row of crosses. They start and end with an edge
    current_point = g.getPoint(@intCast(tl.down));
    prev_point = current_point;
    if (!current_point.isEdge()) return error.InvalidEdge;
    while (!current_point.isCorner()) {
        if (current_point.isEdge()) {
            // Is it the first (leftmost) edge
            if (current_row.items.len == 0) {
                var left_edge = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };

                const up_id = points.items[points.items.len - 1][0].id;
                left_edge.up = @intCast(up_id);

                // The ID of the point to the right can be found from the point above it
                const right_id = points.items[points.items.len - 1][1].down;
                left_edge.right = @intCast(right_id);

                // The point below is the connection that isn't above or to the right
                for (current_point.getConnections()) |connection| {
                    if (connection == up_id or connection == @as(u16, @intCast(right_id))) continue;
                    left_edge.down = @intCast(connection);
                    break;
                }

                try current_row.append(alloc, left_edge);
                prev_point = current_point;
                current_point = g.getPoint(@intCast(left_edge.right));
                //std.debug.print("left {any}\n", .{left_edge});
            } else {
                // Rightmost edge
                var right_edge = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };

                const prev_row = &points.items[points.items.len - 1];
                const up_id = prev_row.*[prev_row.len - 1].id;
                right_edge.up = @intCast(up_id);

                const left_id = prev_point.id;
                right_edge.left = @intCast(left_id);

                // The point below is the connection that isn't above or to the left
                for (current_point.getConnections()) |connection| {
                    if (connection == up_id or connection == left_id) continue;
                    right_edge.down = @intCast(connection);
                    break;
                }

                try current_row.append(alloc, right_edge);
                current_point = g.getPoint(@intCast(current_row.items[0].down));
                prev_point = current_point;
                try points.append(alloc, try current_row.toOwnedSlice(alloc));
                //std.debug.print("right {any}\n", .{right_edge});
            }
        } else {
            // Cross
            var cross = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };

            const left_id = prev_point.id;
            cross.left = @intCast(left_id);

            const prev_row = &points.items[points.items.len - 1];
            const up_id = prev_row.*[current_row.items.len].id;
            cross.up = @intCast(up_id);

            const right_id = prev_row.*[current_row.items.len + 1].down;
            cross.right = right_id;

            // Down is whatever connection is not up, left or right
            for (current_point.getConnections()) |connection| {
                if (connection == up_id or connection == left_id or connection == @as(u16, @intCast(right_id))) continue;
                cross.down = @intCast(connection);
                break;
            }

            try current_row.append(alloc, cross);
            prev_point = current_point;
            current_point = g.getPoint(@intCast(cross.right));
            //std.debug.print("cross {any}\n", .{cross});
        }
    }

    // Process the bottom left corner
    var bl = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };
    const bl_up_id = points.items[points.items.len - 1][0].id;
    bl.up = @intCast(bl_up_id);
    for (current_point.getConnections()) |connection| {
        if (connection == bl_up_id) continue;
        bl.right = @intCast(connection);
        break;
    }
    try current_row.append(alloc, bl);
    //std.debug.print("bottom left {any}\n", .{bl});

    // Process the bottom edge
    prev_point = current_point;
    current_point = g.getPoint(@intCast(bl.right));
    while (!current_point.isCorner()) {
        var edge = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };

        const left_id = prev_point.id;
        edge.left = @intCast(left_id);

        const up_id = points.items[points.items.len - 1][current_row.items.len].id;
        edge.up = @intCast(up_id);

        for (current_point.getConnections()) |connection| {
            if (connection == left_id or connection == up_id) continue;
            edge.right = @intCast(connection);
            prev_point = current_point;
            current_point = g.getPoint(connection);
            break;
        }

        try current_row.append(alloc, edge);
        //std.debug.print("bottom {any}\n", .{edge});
    }

    // Process the bottom right corner
    var br = ProcessedPoint{ .id = current_point.id, .up = -1, .left = -1, .down = -1, .right = -1 };
    br.left = @intCast(prev_point.id);
    br.up = @intCast(points.items[points.items.len - 1][current_row.items.len].id);
    try current_row.append(alloc, br);
    try points.append(alloc, try current_row.toOwnedSlice(alloc));
    //std.debug.print("bottom right {any}\n", .{br});

    return ProcessedGrid{ .points = try points.toOwnedSlice(alloc) };
}

const ProcessedGrid = struct {
    points: [][]ProcessedPoint,

    fn width(self: *const ProcessedGrid) usize {
        return self.points[0].len;
    }

    fn height(self: *const ProcessedGrid) usize {
        return self.points.len;
    }

    fn getId(self: *const ProcessedGrid, x: u16, y: u16) *const ProcessedPoint {
        return &self.points[y][x];
    }

    fn findId(self: *const ProcessedGrid, id: u16) ?[2]usize {
        for (self.points, 0..) |line, y| {
            for (line, 0..) |point, x| {
                if (point.id != id) continue;
                return .{ x, y };
            }
        }
        return null;
    }

    fn deinit(self: *const ProcessedGrid, alloc: std.mem.Allocator) void {
        for (self.points) |row| {
            alloc.free(row);
        }
        alloc.free(self.points);
    }
};

const ProcessedPoint = struct {
    id: u16,
    up: i16,
    left: i16,
    down: i16,
    right: i16,
};

fn rotate(alloc: std.mem.Allocator, grid: *ProcessedGrid) !void {
    for (grid.points) |*line| {
        for (line.*) |*point| {
            const up = point.up;
            point.up = point.left;
            point.left = point.down;
            point.down = point.right;
            point.right = up;
        }
    }

    var points = try std.ArrayList([]ProcessedPoint).initCapacity(alloc, grid.width());
    for (0..grid.width()) |point_idx| {
        var new_row = try std.ArrayList(ProcessedPoint).initCapacity(alloc, grid.height());
        for (0..grid.height()) |i| {
            const row_idx = grid.height() - 1 - i;
            try new_row.append(alloc, grid.points[row_idx][point_idx]);
        }
        try points.append(alloc, try new_row.toOwnedSlice(alloc));
    }
    grid.deinit(alloc);
    grid.points = try points.toOwnedSlice(alloc);
}

fn horizontal_flip(grid: *ProcessedGrid) void {
    for (grid.points) |*line| {
        for (line.*) |*point| {
            const left = point.left;
            point.left = point.right;
            point.right = left;
        }
        std.mem.reverse(ProcessedPoint, line.*);
    }
}

fn vertical_flip(grid: *ProcessedGrid) void {
    for (grid.points) |*line| {
        for (line.*) |*point| {
            const up = point.up;
            point.up = point.down;
            point.down = up;
        }
    }
    std.mem.reverse([]ProcessedPoint, grid.points);
}

const Constraint = struct {
    id: u16,
    x: usize,
    y: usize,
};

fn solve(alloc: std.mem.Allocator, grid: *ProcessedGrid, constraints: []const Constraint) ![2]isize {
    for (0..2) |i| {
        if (checkConstraints(grid, constraints)) |slide| {
            return slide;
        }
        horizontal_flip(grid);
        if (checkConstraints(grid, constraints)) |slide| {
            return slide;
        }
        vertical_flip(grid);
        if (checkConstraints(grid, constraints)) |slide| {
            return slide;
        }
        horizontal_flip(grid);
        if (checkConstraints(grid, constraints)) |slide| {
            return slide;
        }

        if (i == 0) {
            try rotate(alloc, grid);
        }
    }
    return error.NotFound;
}

fn checkConstraints(grid: *ProcessedGrid, constraints: []const Constraint) ?[2]isize {
    var slide_x: isize = 0;
    var slide_y: isize = 0;
    for (constraints) |constraint| {
        const coords = grid.findId(constraint.id).?;
        const new_slide_x = @as(isize, @intCast(constraint.x)) - @as(isize, @intCast(coords[0]));
        const new_slide_y = @as(isize, @intCast(constraint.y)) - @as(isize, @intCast(coords[1]));
        if (slide_x == 0 and slide_y == 0) {
            slide_x = new_slide_x;
            slide_y = new_slide_y;
        } else {
            if (slide_x != new_slide_x or slide_y != new_slide_y) {
                return null;
            }
        }
    }
    return .{ slide_x, slide_y };
}

fn print_grid(grid: *const ProcessedGrid) void {
    for (grid.points) |line| {
        for (line) |point| {
            std.debug.print("{d:^7} ", .{point.id});
        }
        std.debug.print("\n", .{});
    }
}

test "parsing" {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqual;
    const testing_data =
        \\7-8
        \\6-9,8
        \\1-4,6
        \\5-7,6,2
        \\9-2,4
        \\3-1
        \\8-3
    ;
    const input_lines = try lines(alloc, testing_data);
    defer alloc.free(input_lines);
    const input_points = try parse_points(input_lines);
    std.debug.print("points:\n", .{});
    for (input_points.getPoints(), 0..) |point, i| {
        std.debug.print("point[{}] {any}\n", .{ i, point });
    }
    const corners = find_corners2(&input_points);
    std.debug.print("corners: {any}\n", .{corners});
    std.debug.print("processing...\n", .{});
    var input_grid = try process_grid(alloc, &input_points, corners[0]);
    defer input_grid.deinit(alloc);
    std.debug.print("found input grid {}x{}\n", .{ input_grid.points[0].len, input_grid.points.len });
    print_grid(&input_grid);
    const constraints: [3]Constraint = .{
        .{ .id = 0, .x = 11, .y = 20 },
        .{ .id = 1, .x = 10, .y = 22 },
        .{ .id = 2, .x = 12, .y = 20 },
    };
    const slide = try solve(alloc, &input_grid, &constraints);
    std.debug.print("slide: {any}\n", .{slide});
    print_grid(&input_grid);
    const position = input_grid.findId(6).?;
    try eq(12, @as(isize, @intCast(position[0])) + slide[0]);
    try eq(22, @as(isize, @intCast(position[1])) + slide[1]);
}
