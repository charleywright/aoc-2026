const std = @import("std");
const TS = std.Io.Timestamp;

const input_data = @embedFile("input.txt");

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    var board = try Board.parse(alloc, input_data);
    defer board.deinit();
    const before = TS.now(io.io(), .boot);
    board.solve();
    const after = TS.now(io.io(), .boot);
    const elapsed = before.durationTo(after);
    const cost = board.totalPrintCost();
    std.debug.print("solved cost: {} in {f}\n", .{ cost, elapsed });
}

const Board = struct {
    alloc: std.mem.Allocator,
    grid: [][]BoardCell,

    fn positionFactor(x: usize, y: usize) usize {
        return (y + 1) + (x * 1000);
    }

    pub fn parse(alloc: std.mem.Allocator, data: []const u8) !Board {
        var grid = try std.ArrayList([]BoardCell).initCapacity(alloc, 16);
        var iter = std.mem.splitScalar(u8, data, '\n');
        try grid.append(alloc, try Board.parseRow(alloc, iter.first()));
        while (iter.next()) |row| {
            try grid.append(alloc, try Board.parseRow(alloc, row));
        }
        return .{ .alloc = alloc, .grid = try grid.toOwnedSlice(alloc) };
    }

    fn parseRow(alloc: std.mem.Allocator, row: []const u8) ![]BoardCell {
        var buffer = try std.ArrayList(BoardCell).initCapacity(alloc, 16);
        for (row) |c| {
            try buffer.append(alloc, try BoardCell.parse(c));
        }
        return try buffer.toOwnedSlice(alloc);
    }

    pub fn deinit(self: *const Board) void {
        for (self.grid) |row| {
            self.alloc.free(row);
        }
        self.alloc.free(self.grid);
    }

    pub fn getCell(self: *const Board, x: usize, y: usize) *const BoardCell {
        return &self.grid[y][x];
    }

    pub fn getCellMut(self: *Board, x: usize, y: usize) *BoardCell {
        return &self.grid[y][x];
    }

    pub fn solve(self: *Board) void {
        while (true) {
            var cells_changed: usize = 0;

            for (self.grid, 0..) |row, y| {
                for (row, 0..) |*cell, x| {
                    if (!cell.isDamaged()) {
                        continue;
                    }

                    // For all 4 directions we need to know if we need to connect there and if we can connect there
                    var should_connect_up = false;
                    var can_connect_up = false;
                    if (y > 0) {
                        const up_cell = self.grid[y - 1][x];
                        should_connect_up = up_cell.hasDown();
                        can_connect_up = up_cell.hasDown() or up_cell.isDamaged();
                    }
                    var should_connect_down = false;
                    var can_connect_down = false;
                    if (y < self.grid.len - 1) {
                        const down_cell = self.grid[y + 1][x];
                        should_connect_down = down_cell.hasUp();
                        can_connect_down = down_cell.hasUp() or down_cell.isDamaged();
                    }
                    var should_connect_left = false;
                    var can_connect_left = false;
                    if (x > 0) {
                        const left_cell = self.grid[y][x - 1];
                        should_connect_left = left_cell.hasRight();
                        can_connect_left = left_cell.hasRight() or left_cell.isDamaged();
                    }
                    var should_connect_right = false;
                    var can_connect_right = false;
                    if (x < row.len - 1) {
                        const right_cell = self.grid[y][x + 1];
                        should_connect_right = right_cell.hasLeft();
                        can_connect_right = right_cell.hasLeft() or right_cell.isDamaged();
                    }

                    if ((should_connect_up and should_connect_down and !should_connect_left and !should_connect_right) or
                        (can_connect_up and can_connect_down and !can_connect_left and !can_connect_right))
                    {
                        self.grid[y][x] = .vertical_trace;
                        cells_changed += 1;
                        continue;
                    }

                    if ((should_connect_left and should_connect_right and !should_connect_up and !should_connect_down) or
                        (can_connect_left and can_connect_right and !can_connect_up and !can_connect_down))
                    {
                        self.grid[y][x] = .horizontal_trace;
                        cells_changed += 1;
                        continue;
                    }

                    if ((should_connect_down and should_connect_right and !should_connect_up and !should_connect_left) or
                        (can_connect_down and can_connect_right and !can_connect_up and !can_connect_left))
                    {
                        self.grid[y][x] = .down_right;
                        cells_changed += 1;
                        continue;
                    }

                    if ((should_connect_down and should_connect_left and !should_connect_up and !should_connect_right) or
                        (can_connect_down and can_connect_left and !can_connect_up and !can_connect_right))
                    {
                        self.grid[y][x] = .down_left;
                        cells_changed += 1;
                        continue;
                    }

                    if ((should_connect_up and should_connect_right and !should_connect_down and !should_connect_left) or
                        (can_connect_up and can_connect_right and !can_connect_down and !can_connect_left))
                    {
                        self.grid[y][x] = .up_right;
                        cells_changed += 1;
                        continue;
                    }

                    if ((should_connect_up and should_connect_left and !should_connect_down and !should_connect_right) or
                        (can_connect_up and can_connect_left and !can_connect_down and !can_connect_right))
                    {
                        self.grid[y][x] = .up_left;
                        cells_changed += 1;
                        continue;
                    }
                }
            }

            if (cells_changed == 0) {
                break;
            }
        }
    }

    pub fn totalPrintCost(self: *const Board) usize {
        var total_cost: usize = 0;
        for (self.grid, 0..) |row, y| {
            for (row, 0..) |cell, x| {
                const pf = Board.positionFactor(x, y);
                const pt = cell.printTime();
                total_cost += (pf * pt);
            }
        }
        return total_cost;
    }

    pub fn dump(self: *const Board) ![]const u8 {
        var buffer = try std.ArrayList(u8).initCapacity(self.alloc, 256);
        for (self.grid) |row| {
            for (row) |cell| {
                try buffer.append(self.alloc, cell.asChar());
            }
            try buffer.append(self.alloc, '\n');
        }
        _ = buffer.pop();
        return try buffer.toOwnedSlice(self.alloc);
    }
};

const BoardCell = enum {
    obstruction,
    damaged,
    vertical_trace,
    horizontal_trace,
    down_right,
    down_left,
    up_right,
    up_left,

    pub fn parse(byte: u8) !BoardCell {
        return switch (byte) {
            '#' => .obstruction,
            '.' => .damaged,
            '|' => .vertical_trace,
            '-' => .horizontal_trace,
            'F' => .down_right,
            '7' => .down_left,
            'L' => .up_right,
            'J' => .up_left,
            else => return error.InvalidChar,
        };
    }

    pub fn asChar(self: BoardCell) u8 {
        return switch (self) {
            .obstruction => '#',
            .damaged => '.',
            .vertical_trace => '|',
            .horizontal_trace => '-',
            .down_right => 'F',
            .down_left => '7',
            .up_right => 'L',
            .up_left => 'J',
        };
    }

    pub fn printTime(self: BoardCell) usize {
        return switch (self) {
            .obstruction => 0,
            .damaged => 0,
            .vertical_trace => 2,
            .horizontal_trace => 3,
            .down_right => 5,
            .down_left => 7,
            .up_right => 11,
            .up_left => 13,
        };
    }

    pub fn isDamaged(self: BoardCell) bool {
        return self == .damaged;
    }

    pub fn hasUp(self: BoardCell) bool {
        return switch (self) {
            .up_right, .up_left, .vertical_trace => true,
            else => false,
        };
    }

    pub fn hasRight(self: BoardCell) bool {
        return switch (self) {
            .down_right, .up_right, .horizontal_trace => true,
            else => false,
        };
    }

    pub fn hasDown(self: BoardCell) bool {
        return switch (self) {
            .down_right, .down_left, .vertical_trace => true,
            else => false,
        };
    }

    pub fn hasLeft(self: BoardCell) bool {
        return switch (self) {
            .down_left, .up_left, .horizontal_trace => true,
            else => false,
        };
    }
};

test "parsing" {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqual;
    const eqSlice = std.testing.expectEqualSlices;

    const data =
        \\F-7
        \\|#|
        \\L-J
    ;
    const board = try Board.parse(alloc, data);
    defer board.deinit();

    try eq(5, board.getCell(0, 0).printTime());
    try eq(3, board.getCell(1, 0).printTime());
    try eq(7, board.getCell(2, 0).printTime());
    try eq(2, board.getCell(0, 1).printTime());
    try eq(0, board.getCell(1, 1).printTime());
    try eq(2, board.getCell(2, 1).printTime());
    try eq(11, board.getCell(0, 2).printTime());
    try eq(3, board.getCell(1, 2).printTime());
    try eq(13, board.getCell(2, 2).printTime());

    try eq(50104, board.totalPrintCost());

    const dump = try board.dump();
    defer alloc.free(dump);
    try eqSlice(u8, data, dump);
}

test "position factor" {
    const eq = std.testing.expectEqual;

    try eq(1, Board.positionFactor(0, 0));
    try eq(2026, Board.positionFactor(2, 25));
}

fn testSolve(alloc: std.mem.Allocator, data: []const u8) !usize {
    var board = try Board.parse(alloc, data);
    defer board.deinit();

    var dump = try board.dump();
    // std.debug.print("{s}\n", .{dump});
    alloc.free(dump);

    // std.debug.print("solving...\n", .{});
    board.solve();
    // std.debug.print("solved\n", .{});

    dump = try board.dump();
    defer alloc.free(dump);
    // std.debug.print("{s}\n", .{dump});
    const cost = board.totalPrintCost();
    // std.debug.print("print cost: {}\n", .{cost});
    return cost;
}
test "solving" {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqual;

    const data =
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    ;
    const cost = try testSolve(alloc, data);
    try eq(290521, cost);

    const data2 =
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    ;
    const cost2 = try testSolve(alloc, data2);
    try eq(1853455, cost2);
}
