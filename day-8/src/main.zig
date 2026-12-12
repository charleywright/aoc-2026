const std = @import("std");

const input_seed = "krtmwjgn";
const password_start: usize = 1268;
const password_length: usize = 16;

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    const pass = try get_password(alloc, input_seed, password_start, password_length);
    std.debug.print("final pass: {s}\n", .{pass});
}

fn get_password(alloc: std.mem.Allocator, seed: []const u8, start_offset: usize, length: usize) ![]const u8 {
    var password = try alloc.alloc(u8, seed.len);
    @memcpy(password, seed);
    var step_idx: usize = 1;
    while (password.len < start_offset + length) {
        const new_password = try step(alloc, step_idx, password);
        alloc.free(password);
        password = new_password;
        step_idx += 1;
    }
    defer alloc.free(password);
    const pass = try alloc.alloc(u8, length);
    @memcpy(pass, password[start_offset - 1 .. start_offset - 1 + length]);
    return pass;
}

fn step(alloc: std.mem.Allocator, n: usize, input: []const u8) ![]u8 {
    var output = try alloc.alloc(u8, input.len + n);
    @memcpy(output[0..input.len], input[0..]);
    for (0..n) |i| {
        const idx = n - 1;
        output[input.len + i] = input[idx + idx - i];
    }
    return output;
}

test "step" {
    const alloc = std.testing.allocator;
    const eq = std.testing.expectEqualSlices;

    const step_1 = try step(alloc, 1, "abcde");
    defer alloc.free(step_1);
    try eq(
        u8,
        "abcdea",
        step_1,
    );

    const step_2 = try step(alloc, 2, "abcdea");
    defer alloc.free(step_2);
    try eq(
        u8,
        "abcdeacb",
        step_2,
    );

    const step_3 = try step(alloc, 3, "abcdeacb");
    defer alloc.free(step_3);
    try eq(
        u8,
        "abcdeacbedc",
        step_3,
    );

    const step_4 = try step(alloc, 4, "abcdeacbedc");
    defer alloc.free(step_4);
    try eq(
        u8,
        "abcdeacbedccaed",
        step_4,
    );

    const step_5 = try step(alloc, 5, "abcdeacbedccaed");
    defer alloc.free(step_5);
    try eq(
        u8,
        "abcdeacbedccaedebcae",
        step_5,
    );

    const step_6 = try step(alloc, 6, "abcdeacbedccaedebcae");
    defer alloc.free(step_6);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebca",
        step_6,
    );

    const step_7 = try step(alloc, 7, "abcdeacbedccaedebcaecdebca");
    defer alloc.free(step_7);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebcaaccdebc",
        step_7,
    );

    const step_8 = try step(alloc, 8, "abcdeacbedccaedebcaecdebcaaccdebc");
    defer alloc.free(step_8);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebcaaccdebcdeaccdeb",
        step_8,
    );

    const step_9 = try step(alloc, 9, "abcdeacbedccaedebcaecdebcaaccdebcdeaccdeb");
    defer alloc.free(step_9);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccde",
        step_9,
    );

    const step_10 = try step(alloc, 10, "abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccde");
    defer alloc.free(step_10);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccdeacbedeaccd",
        step_10,
    );

    const step_11 = try step(alloc, 11, "abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccdeacbedeaccd");
    defer alloc.free(step_11);
    try eq(
        u8,
        "abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccdeacbedeaccdceacbedeacc",
        step_11,
    );
}

test "pass" {
    const alloc = std.testing.allocator;
    const pass = try get_password(alloc, "abcde", 60, 8);
    defer alloc.free(pass);
    try std.testing.expectEqualSlices(u8, "dceacbed", pass);
}
