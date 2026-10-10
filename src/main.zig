const std = @import("std");
const Io = std.Io;

const ecs = @import("ecs");

pub fn main(_: std.process.Init) !void {
    const allocator = std.heap.page_allocator;

    var world = try ecs.World.init(allocator);

    const player = world.entities.create();
    try world.components.healths.add(player, .{
        .current = 10,
        .max = 15,
    });
    try world.components.positions.add(player, .{
        .x = 10.0,
        .y = 10.0,
    });
    try world.components.velocities.add(player, .{
        .x = 1.0,
        .y = 0.0,
    });

    while (true) {
        move_player(&world);
    }
}

fn move_player(world: *ecs.World) void {
    for (world.components.velocities.entities.items) |entity| {
        std.debug.print("entity = {}\n", .{entity});

        if (world.components.positions.get(entity)) |position| {
            if (world.components.velocities.get(entity)) |velocity| {
                position.x = position.x + velocity.x;
                position.y = position.y + velocity.y;
            }
        }
    }
}
