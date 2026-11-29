const std = @import("std");
// const components = @import("components.zig");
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
            try self.entity_to_index.put(entity, index - 1);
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

fn ComponentsTuple(comptime ComponentTypes: []const type) type {
    comptime var types: [ComponentTypes.len]type = undefined;

    for (ComponentTypes, 0..) |ComponentType, index| {
        types[index] = ComponentStore(ComponentType);
    }

    return @Tuple(&types);
}

fn EventsTuple(comptime EventTypes: []const type) type {
    comptime var types: [EventTypes.len]type = undefined;

    for (EventTypes, 0..) |EventType, index| {
        types[index] = std.ArrayList(EventType);
    }

    return @Tuple(&types);
}

pub fn World(comptime ComponentTypes: []const type) type {
    const Components = ComponentsTuple(ComponentTypes);

    return struct {
        allocator: std.mem.Allocator,
        entities: EntityManager,
        components: Components,
        events: struct {
            collisions: std.ArrayList(events.Collision),
            deaths: std.ArrayList(events.Death),
        },

        fn componentIndex(comptime T: type) usize {
            inline for (ComponentTypes, 0..) |Registered, index| {
                if (Registered == T) {
                    return index;
                }
            }
            @compileError("Component type " ++ @typeName(T) ++ " is not registered in this world");
        }

        pub fn init(allocator: std.mem.Allocator) !@This() {
            return .{
                .allocator = allocator,
                .entities = try EntityManager.init(allocator),
                .components = try initComponents(allocator),
                .events = .{
                    .deaths = try .initCapacity(allocator, 64),
                    .collisions = try .initCapacity(allocator, 64),
                },
            };
        }

        fn initComponents(allocator: std.mem.Allocator) !Components {
            var result: Components = undefined;
            if (comptime ComponentTypes.len == 0) {
                return result;
            }

            var initializedCount: usize = 0;
            inline for (0..ComponentTypes.len) |index| {
                result[index] = try ComponentStore(ComponentTypes[index]).init(allocator);
                initializedCount = initializedCount + 1;
            }
            return result;
        }

        pub fn store(self: *@This(), comptime T: type) *ComponentStore(T) {
            return &self.components[comptime componentIndex(T)];
        }

        pub fn add(self: *@This(), entity: Entity, component: anytype) !void {
            return self.store(@TypeOf(component)).add(entity, component);
        }

        pub fn get(self: *@This(), comptime T: type, entity: Entity) ?*T {
            return self.store(T).get(entity);
        }

        pub fn remove(self: *@This(), comptime T: type, entity: Entity) void {
            self.store(T).remove(entity);
        }
    };
}
