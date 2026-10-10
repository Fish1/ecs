const std = @import("std");
const components = @import("components.zig");
const events = @import("events.zig");

pub fn ComponentStore(comptime T: type) type {
    return struct {
        const Self = @This();

        data: std.ArrayList(T),
        entities: std.ArrayList(Entity),
        entity_to_index: std.AutoHashMap(Entity, usize),
        allocator: std.mem.Allocator,

        pub fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .data = try std.ArrayList(T).initCapacity(allocator, 64),
                .entities = try std.ArrayList(Entity).initCapacity(allocator, 64),
                .entity_to_index = std.AutoHashMap(Entity, usize).init(allocator),
                .allocator = allocator,
            };
        }

        pub fn deinit(self: *@This()) void {
            self.data.deinit(self.allocator);
            self.entities.deinit(self.allocator);
            self.entity_to_index.deinit();
        }

        pub fn add(self: *@This(), entity: Entity, component: T) !void {
            try self.data.append(self.allocator, component);
            try self.entities.append(self.allocator, entity);
            const index: usize = @intCast(self.data.items.len);
            try self.entity_to_index.put(entity, index);
        }

        pub fn remove(self: *@This(), entity: Entity) void {
            const index = self.entity_to_index.get(entity) orelse return;
            const last_index = self.entities.items.len - 1;

            _ = self.entities.swapRemove(index);
            _ = self.data.swapRemove(index);
            _ = self.entity_to_index.remove(entity);

            if (index != last_index) {
                self.entity_to_index.put(self.entities.items[index], index) catch unreachable;
            }
        }

        pub fn get(self: *@This(), entity: Entity) ?*T {
            const index = self.entity_to_index.get(entity) orelse return null;
            return &self.data.items[index];
        }
    };
}

pub const Entity = usize;
pub const INVALID_ENTITY: Entity = std.math.maxInt(usize);

pub const EntityManager = struct {
    next_id: Entity = 0,
    free_list: std.ArrayList(Entity),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) !@This() {
        return .{
            .free_list = try std.ArrayList(Entity).initCapacity(allocator, 64),
            .allocator = allocator,
        };
    }

    pub fn create(self: *@This()) Entity {
        if (self.free_list.items.len > 0) {
            return self.free_list.pop() orelse unreachable;
        }

        defer self.next_id = self.next_id + 1;
        return self.next_id;
    }

    pub fn destroy(self: *@This(), entity: Entity) !void {
        try self.free_list.append(self.allocator, entity);
    }
};

pub const World = struct {
    allocator: std.mem.Allocator,
    entities: EntityManager,
    components: struct {
        positions: ComponentStore(components.Position),
        velocities: ComponentStore(components.Velocity),
        healths: ComponentStore(components.Health),
    },
    events: struct {
        collisions: std.ArrayList(events.Collision),
        deaths: std.ArrayList(events.Death),
    },

    pub fn init(allocator: std.mem.Allocator) !@This() {
        var components_init: @TypeOf(@as(World, undefined).components) = undefined;
        components_init.healths = try .init(allocator);
        components_init.positions = try .init(allocator);
        components_init.velocities = try .init(allocator);

        var events_init: @TypeOf(@as(World, undefined).events) = undefined;
        events_init.deaths = try .initCapacity(allocator, 64);
        events_init.collisions = try .initCapacity(allocator, 64);

        return .{
            .allocator = allocator,
            .entities = try EntityManager.init(allocator),
            .components = components_init,
            .events = events_init,
        };
    }
};
