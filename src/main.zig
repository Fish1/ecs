const std = @import("std");
const Io = std.Io;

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

const World = ecs.World(&.{
    Position,
    Velocity,
    Health,
});

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();

    var world: World = try .init(allocator);

    const player = world.entities.create();

    try world.add(player, Health{
        .current = 10,
        .max = 15,
    });
    try world.add(player, Position{
        .x = 10.0,
        .y = 10.0,
    });
    try world.add(player, Velocity{
        .x = 1.0,
        .y = 0.0,
    });

    while (true) {
        move_player(&world);
    }
}

fn move_player(world: *World) void {
    for (world.store(Velocity).entities.items) |entity| {
        if (world.get(Position, entity)) |position| {
            if (world.get(Velocity, entity)) |velocity| {
                position.x = position.x + velocity.x;
                position.y = position.y + velocity.y;
                std.debug.print("Entity = {}, x = {}, y = {}\n", .{ entity, position.x, position.y });
            }
        }
    }
}
