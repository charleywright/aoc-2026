const std = @import("std");
const Timestamp = std.Io.Timestamp;

const input_data = @embedFile("input.txt");

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    const input_lines = try lines(alloc, input_data);
    const input_grid = try parse_points(input_lines);
    std.debug.print("got grid with {} points\n", .{input_grid.point_count});

    const before = Timestamp.now(io.io(), .boot);
    const input_corners = find_corners(&input_grid);
    const input_center = try find_center(alloc, &input_grid, input_corners);
    const after = Timestamp.now(io.io(), .boot);
    const elapsed = before.durationTo(after);
    std.debug.print("found corners: {any} with center {} in {f}\n", .{ input_corners, input_center, elapsed });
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

        const id = try std.fmt.parseInt(u16, id_str, 10);
        var connections_iter = std.mem.splitScalar(u8, connections_str, ',');
        const p = g.getPointMut(id);
        while (connections_iter.next()) |connection_part| {
            const connection_id = try std.fmt.parseInt(u16, connection_part, 10);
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

test "parsing" {}
