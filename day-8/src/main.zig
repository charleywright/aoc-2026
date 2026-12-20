const std = @import("std");
const TS = std.Io.Timestamp;

const input_seed = "krtmwjgn";
const password_start: usize = 1268;
const password_length: usize = 16;

pub fn main() !void {
    const alloc = std.heap.smp_allocator;
    var io = std.Io.Threaded.init(alloc, .{});

    var before = TS.now(io.io(), .boot);
    const pass = try get_password(alloc, input_seed, password_start, password_length);
    defer alloc.free(pass);
    var after = TS.now(io.io(), .boot);
    var elapsed = before.durationTo(after);
    std.debug.print("final pass: {s} in {f}\n", .{ pass, elapsed });

    before = TS.now(io.io(), .boot);
    const pass2 = try get_password2(alloc, input_seed, password_start + 100000000000000, password_length);
    defer alloc.free(pass2);
    after = TS.now(io.io(), .boot);
    elapsed = before.durationTo(after);
    std.debug.print("final pass2: {s} in {f}\n", .{ pass2, elapsed });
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

fn get_password2(alloc: std.mem.Allocator, seed: []const u8, start_offset: usize, length: usize) ![]const u8 {
    const password = try alloc.alloc(u8, length);

    for (0..length) |i| {
        password[i] = get_seed_char(seed, start_offset + i - 1);
    }

    return password;
}

fn get_seed_char(seed: []const u8, idx: usize) u8 {
    var seed_idx = idx;
    while (seed_idx >= seed.len) {
        // We need to find the step that contains seed_idx and its index within that step
        const step_containing = get_step_containing(seed.len, seed_idx);
        // std.debug.print("{} within step={} at={}\n", .{ seed_idx, step_containing.step_idx, step_containing.char_idx });

        // Then we find which character index would've been placed there
        const char_idx = (step_containing.step_idx - step_containing.char_idx) - 1;
        // std.debug.print("next idx: {}\n", .{char_idx});

        // Then we repeat until the step is 0, meaning the index is within the seed
        seed_idx = step_containing.step_idx - 1 + char_idx;
    }
    return seed[seed_idx];
}

const StepChar = struct {
    step_idx: usize,
    char_idx: usize,
};

fn get_step_containing(seed_len: usize, idx: usize) StepChar {
    if (idx < seed_len) {
        return .{ .step_idx = 0, .char_idx = idx };
    }
    var step_idx: usize = 1;
    var step_start = seed_len;
    while (true) {
        const step_end = step_start + step_idx;
        if (idx < step_end) {
            const char_idx = idx - step_start;
            return .{ .step_idx = step_idx, .char_idx = char_idx };
        }
        step_start += step_idx;
        step_idx += 1;
    }
}

test "part2 get step" {
    const eq = std.testing.expectEqualDeep;
    const seed: []const u8 = "abcde";

    // Step 1
    // abcde
    // ^    v
    // abcdea
    try eq(StepChar{ .step_idx = 1, .char_idx = 0 }, get_step_containing(seed.len, 5));

    // Step 8:
    // abcdeacbedccaedebcaecdebcaaccdebc
    //            ^                         v
    // abcdeacbedccaedebcaecdebcaaccdebcdeaccdeb
    try eq(StepChar{ .step_idx = 8, .char_idx = 4 }, get_step_containing(seed.len, 37));
}

test "part2 get char" {
    const eq = std.testing.expectEqual;
    const seed: []const u8 = "abcde";

    // Step 1
    // abcde
    // ^    v
    // abcdea
    try eq('a', get_seed_char(seed, 5));

    // Step 8:
    // abcdeacbedccaedebcaecdebcaaccdebc
    //            ^                         v
    // abcdeacbedccaedebcaecdebcaaccdebcdeaccdeb
    try eq('c', get_seed_char(seed, 37));

    // Step 11:
    // abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccdeacbedeaccd
    //           ^^^^^^^^^^^                                       vvvvvvvvvvv
    // abcdeacbedccaedebcaecdebcaaccdebcdeaccdebbedeaccdeacbedeaccdceacbedeacc
    const step_11_start = 60;
    const step_11 = "ceacbedeacc";
    for (0..step_11.len) |i| {
        try eq(step_11[i], get_seed_char(seed, step_11_start + i));
    }
}

test "part2 get password" {
    const eq = std.testing.expectEqualSlices;
    const alloc = std.testing.allocator;

    const pw = try get_password2(alloc, "abcde", 60, 8);
    defer alloc.free(pw);
    try eq(u8, "dceacbed", pw);

    const pw2 = try get_password2(alloc, "krtmwjgn", 1268, 16);
    defer alloc.free(pw2);
    try eq(u8, "ngtrwmtgjwmkktrw", pw2);

    const pw3 = try get_password2(alloc, "abcde", 100000000000060, 8);
    defer alloc.free(pw3);
    try eq(u8, "edebcaac", pw3);
}
