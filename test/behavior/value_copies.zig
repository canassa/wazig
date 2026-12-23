/// A part of a value is passed on in other registers while the whole value stays in use.
fn LivePart(comptime T: type, comptime F: type, comptime get: fn (T) callconv(.@"inline") F) type {
    return struct {
        noinline fn make(value: *const T) T {
            return value.*;
        }
        noinline fn take(a: F, b: F, c: F) [3]F {
            return .{ a, b, c };
        }
        noinline fn put(dst: *T, value: T) void {
            dst.* = value;
        }

        noinline fn fromReturn(src: *const T, dst: *T) [3]F {
            const value = make(src);
            const parts = take(get(value), get(value), get(value));
            put(dst, value);
            return parts;
        }
        noinline fn fromParam(value: T, dst: *T) [3]F {
            const parts = take(get(value), get(value), get(value));
            put(dst, value);
            return parts;
        }
        noinline fn fromMemory(src: *const T, dst: *T) [3]F {
            const value = src.*;
            put(dst, value);
            const parts = take(get(value), get(value), get(value));
            put(dst, value);
            return parts;
        }
        noinline fn inBranch(src: *const T, dst: *T, first: bool) [3]F {
            const value = make(src);
            const parts = if (first) take(get(value), get(value), get(value)) else other: {
                put(dst, value);
                break :other @as([3]F, @splat(get(value)));
            };
            put(dst, value);
            return parts;
        }

        fn check(value: T) !void {
            const expected: [3]F = @splat(get(value));
            for (0..5) |which| {
                var copy: T = undefined;
                const parts = switch (which) {
                    0 => fromReturn(&value, &copy),
                    1 => fromParam(value, &copy),
                    2 => fromMemory(&value, &copy),
                    3 => inBranch(&value, &copy, true),
                    4 => inBranch(&value, &copy, false),
                    else => unreachable,
                };
                try std.testing.expectEqualDeep(expected, parts);
                try std.testing.expectEqualDeep(value, copy);
            }
        }
    };
}

fn checkLivePayload(comptime T: type, value: T) !void {
    const Err = error{ First, Second };
    const Union = union(enum) { value: T, byte: u8, none };
    const get = struct {
        inline fn some(opt: ?T) T {
            return opt.?;
        }
        inline fn ok(err: Err!T) T {
            return err catch unreachable;
        }
        inline fn active(un: Union) T {
            return un.value;
        }
    };
    try LivePart(?T, T, get.some).check(value);
    try LivePart(Err!T, T, get.ok).check(value);
    try LivePart(Union, T, get.active).check(.{ .value = value });
}

fn checkLiveFields(value: anytype) !void {
    const T = @TypeOf(value);
    inline for (@typeInfo(T).@"struct".field_names) |name| {
        const F = @FieldType(T, name);
        try LivePart(T, F, struct {
            inline fn get(whole: T) F {
                return @field(whole, name);
            }
        }.get).check(value);
    }
    try checkLivePayload(T, value);
}

test "payloads of tagged values that stay in use" {
    if (builtin.zig_backend == .stage2_spirv) return error.SkipZigTest;

    try checkLivePayload(f16, -1.5);
    try checkLivePayload(f32, -1.5);
    try checkLivePayload(f64, -1.5);
    try checkLivePayload(f80, -1.5);
    try checkLivePayload(f128, -1.5);
    try checkLivePayload(?f128, -1.5);
    try checkLivePayload(struct { a: f128, b: f64 }, .{ .a = -1.5, .b = 2 });
    try checkLivePayload(u32, 0xfffffffe);
    try checkLivePayload([1]f32, .{-1.5});
    try checkLivePayload([2]f16, .{ 1, -2 });
    try checkLivePayload([3]f16, .{ 1, -2, 3 });
    try checkLivePayload([6]f16, .{ 1, -2, 3, -4, 5, -6 });
    try checkLivePayload([2]f32, .{ 1, -2 });
    try checkLivePayload([3]f32, .{ 1, -2, 3 });
    try checkLivePayload([4]f32, .{ 1, -2, 3, -4 });
    try checkLivePayload(@Vector(2, f32), .{ 1, -2 });
    try checkLivePayload(@Vector(4, f32), .{ 1, -2, 3, -4 });
}

test "fields of structs and tuples that stay in use" {
    if (builtin.zig_backend == .stage2_spirv) return error.SkipZigTest;

    try checkLiveFields(@as(Vec3, .{ .x = 1, .y = -2, .z = 3 }));
    try checkLiveFields(@as(struct { x: f16, y: f16 }, .{ .x = 1, .y = -2 }));
    try checkLiveFields(@as(struct { x: f32, y: f32 }, .{ .x = 1, .y = -2 }));
    try checkLiveFields(@as(struct { a: u32, b: f32 }, .{ .a = 1, .b = -2 }));
    try checkLiveFields(@as(struct { a: f16, b: u8 }, .{ .a = -1, .b = 200 }));
    try checkLiveFields(@as(struct { a: f16, b: u16, c: f32 }, .{ .a = -1, .b = 200, .c = 3 }));
    try checkLiveFields(@as(struct { a: i8, b: i16, c: f32, d: f64 }, .{ .a = -1, .b = -2, .c = 3, .d = -4 }));
    try checkLiveFields(@as(struct { a: [2]f16, b: u32 }, .{ .a = .{ 1, -2 }, .b = 3 }));
    try checkLiveFields(@as(struct { a: ?f32, b: f32 }, .{ .a = -1, .b = 2 }));
    try checkLiveFields(@as(struct { a: Vec3, b: struct { f32, u8 } }, .{ .a = .{ .x = 1, .y = 2, .z = 3 }, .b = .{ 4, 5 } }));
    try checkLiveFields(@as(extern struct { x: f32, y: f32 }, .{ .x = 1, .y = -2 }));
    try checkLiveFields(@as(extern struct { a: u8, b: f32, c: f16, d: u8 }, .{ .a = 1, .b = -2, .c = 3, .d = 4 }));
    try checkLiveFields(@as(extern struct { a: u8, b: f32 align(1), c: u8 }, .{ .a = 1, .b = -2, .c = 3 }));
    try checkLiveFields(@as(struct { f32, f32 }, .{ 1, -2 }));
    try checkLiveFields(@as(struct { u8, f32 }, .{ 1, -2 }));
    try checkLiveFields(@as(struct { u8, f16, f32, f32 }, .{ 1, -2, 3, -4 }));
}
