const std = @import("std");
const ecs = @import("ecs");

const Position = struct {
    x: f32,
    y: f32,
};

const Velocity = struct {
    x: f32,
    y: f32,
};

const Health = struct {
    current: i32,
    max: i32,
};

const Collision = struct {};
const Death = struct {};

const World = ecs.World(&.{
    Position,
    Velocity,
    Health,
}, &.{
    Collision,
    Death,
}, 3);

fn move_player(world: *World) !void {
    const entities = try world.entitiesWith(&.{ Velocity, Position }, 0);

    for (entities) |entity| {
        const position = world.get(Position, entity) orelse continue;
        const velocity = world.get(Velocity, entity) orelse continue;
        position.x = position.x + velocity.x;
        position.y = position.y + velocity.y;
    }
}

test "basic" {
    const allocator = std.testing.allocator;

    var world: World = .init(allocator);
    defer world.deinit();

    const player = world.createEntity();

    try world.set(player, Health{
        .current = 10,
        .max = 15,
    });
    try world.set(player, Position{
        .x = 10.0,
        .y = 10.0,
    });
    try world.set(player, Velocity{
        .x = 1.0,
        .y = 0.0,
    });

    const player2 = world.createEntity();
    try world.set(player2, Position{
        .x = 20,
        .y = 0,
    });

    for (0..10) |_| {
        try move_player(&world);
        world.resetEvents();
    }

    const e = try world.entitiesWith(&.{Position}, 0);
    for (e) |entity| {
        const position = world.get(Position, entity) orelse continue;
        try std.testing.expect(position.x == 20);
    }
}

pub fn main(init: std.process.Init) void {
    var world: World = .init(init.arena.allocator());
    defer world.deinit();
    world.resetEvents();
}
