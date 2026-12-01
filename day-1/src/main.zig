const std = @import("std");
const Io = std.Io;
const Dir = Io.Dir;

const SupplyValue = struct {
    id: u16,
    count: u16,
};

pub fn main() !void {
    const allocator = std.heap.smp_allocator;
    var threaded_io = Io.Threaded.init(allocator, .{});
    const io = threaded_io.io();
    const cwd = Dir.cwd();
    const file = try cwd.openFile(io, "stage1.txt", .{});
    var file_data: [1024]u8 = undefined;
    var file_reader = file.reader(io, &file_data);

    var counts: [1000]u16 = @splat(0);

    while (true) {
        var reader = &file_reader.interface;
        const line = reader.takeDelimiter('\n') catch {
            break;
        } orelse break;
        const value = try std.fmt.parseInt(u16, line, 10);
        counts[value] += 1;
    }

    var highest: [3]SupplyValue = @splat(.{ .id = 0, .count = 0 });
    for (counts, 0..) |count, id| {
        if (count > highest[2].count) {
            highest[0] = highest[1];
            highest[1] = highest[2];
            highest[2] = .{ .count = count, .id = @intCast(id) };
        } else if (count > highest[1].count) {
            highest[0] = highest[1];
            highest[1] = .{ .count = count, .id = @intCast(id) };
        } else if (count > highest[0].count) {
            highest[0] = .{ .count = count, .id = @intCast(id) };
        }
    }

    std.debug.print("highest[2]: count={} id={}\n", .{ highest[2].count, highest[2].id });
    std.debug.print("highest[1]: count={} id={}\n", .{ highest[1].count, highest[1].id });
    std.debug.print("highest[0]: count={} id={}\n", .{ highest[0].count, highest[0].id });
    const id_sum = @as(usize, highest[2].id) * @as(usize, highest[1].id) * @as(usize, highest[0].id);
    std.debug.print("ID sum: {}\n", .{id_sum});
}
