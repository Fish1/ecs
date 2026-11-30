const std = @import("std");

pub const Entity = usize;
// pub const INVALID_ENTITY: Entity = std.math.maxInt(usize);

pub fn ComponentStore(comptime T: type) type {
    return struct {
        allocator: std.mem.Allocator,
        data: std.ArrayList(T),
        entities: std.ArrayList(Entity),
        entity_to_index: std.AutoHashMap(Entity, usize),

        pub fn init(allocator: std.mem.Allocator) @This() {
            return .{
                .allocator = allocator,
                .data = .empty,
                .entities = .empty,
                .entity_to_index = .init(allocator),
            };
        }

        pub fn deinit(self: *@This()) void {
            self.data.deinit(self.allocator);
            self.entities.deinit(self.allocator);
            self.entity_to_index.deinit();
        }

        pub fn set(self: *@This(), entity: Entity, component: T) !void {
            if (self.entity_to_index.get(entity)) |index| {
                try self.data.replaceRange(self.allocator, index, 1, &.{component});
                return;
            }
            const index: usize = self.data.items.len;
            try self.data.append(self.allocator, component);
            try self.entities.append(self.allocator, entity);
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

pub const EntityManager = struct {
    next_id: Entity = 0,
    freeList: std.ArrayList(Entity),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) @This() {
        return .{
            .freeList = .empty,
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *@This()) void {
        self.freeList.deinit(self.allocator);
    }

    pub fn create(self: *@This()) Entity {
        if (self.freeList.items.len > 0) {
            return self.freeList.pop() orelse unreachable;
        }

        defer self.next_id = self.next_id + 1;
        return self.next_id;
    }

    pub fn destroy(self: *@This(), entity: Entity) !void {
        try self.freeList.append(self.allocator, entity);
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

pub fn World(comptime ComponentTypes: []const type, comptime EventTypes: []const type, scratchPads: usize) type {
    const Components = ComponentsTuple(ComponentTypes);
    const Events = EventsTuple(EventTypes);

    return struct {
        allocator: std.mem.Allocator,
        entityManager: EntityManager,
        components: Components,
        events: Events,
        searchBuffer: std.AutoHashMap(Entity, usize),
        scratchPads: [scratchPads]std.ArrayList(Entity),

        fn componentIndex(comptime T: type) usize {
            inline for (ComponentTypes, 0..) |Registered, index| {
                if (Registered == T) {
                    return index;
                }
            }
            @compileError("Component type " ++ @typeName(T) ++ " is not registered in this world");
        }

        pub fn init(allocator: std.mem.Allocator) @This() {
            var result: @This() = .{
                .allocator = allocator,
                .entityManager = .init(allocator),
                .components = initComponents(allocator),
                .events = initEvents(),
                .searchBuffer = .init(allocator),
                .scratchPads = undefined,
            };
            inline for (0..scratchPads) |index| {
                result.scratchPads[index] = .empty;
            }
            return result;
        }

        pub fn deinit(self: *@This()) void {
            self.searchBuffer.deinit();
            self.entityManager.deinit();
            inline for (0..ComponentTypes.len) |index| {
                self.components[index].deinit();
            }
            inline for (0..EventTypes.len) |index| {
                self.events[index].deinit(self.allocator);
            }
            inline for (0..scratchPads) |index| {
                self.scratchPads[index].deinit(self.allocator);
            }
        }

        fn initComponents(allocator: std.mem.Allocator) Components {
            var result: Components = undefined;
            inline for (0..ComponentTypes.len) |index| {
                result[index] = ComponentStore(ComponentTypes[index]).init(allocator);
            }
            return result;
        }

        fn initEvents() Events {
            var result: Events = undefined;
            inline for (0..EventTypes.len) |index| {
                result[index] = std.ArrayList(EventTypes[index]).empty;
            }
            return result;
        }

        fn store(self: *@This(), comptime T: type) *ComponentStore(T) {
            return &self.components[comptime componentIndex(T)];
        }

        /// Searches for entities that have all the listed components.
        pub fn entitiesWith(self: *@This(), comptime ComponentsToSearch: []const type, scratchPad: usize) ![]const Entity {
            if (scratchPad >= scratchPads) return error.InvalidScratchPad;
            if (ComponentsToSearch.len > @bitSizeOf(usize)) return error.TooManyComponents;
            if (ComponentsToSearch.len == 0) return error.InvalidQuery;
            self.searchBuffer.clearRetainingCapacity();
            inline for (ComponentsToSearch, 0..ComponentsToSearch.len) |Component, index| {
                const mask: usize = @as(usize, 1) << @intCast(index);
                const entities = self.components[comptime componentIndex(Component)].entities.items;

                if (index == 0) {
                    try self.searchBuffer.ensureUnusedCapacity(@intCast(entities.len));
                    for (entities) |entity| {
                        self.searchBuffer.putAssumeCapacity(entity, mask);
                    }
                } else {
                    for (entities) |entity| {
                        if (self.searchBuffer.getPtr(entity)) |entryMask| {
                            entryMask.* |= mask;
                        }
                    }
                }
            }

            const expectedMask: usize = if (ComponentsToSearch.len == @bitSizeOf(usize))
                std.math.maxInt(usize)
            else
                (@as(usize, 1) << @intCast(ComponentsToSearch.len)) - 1;
            var iter = self.searchBuffer.iterator();
            self.scratchPads[scratchPad].clearRetainingCapacity();
            while (iter.next()) |entry| {
                if (entry.value_ptr.* == expectedMask) {
                    try self.scratchPads[scratchPad].append(self.allocator, entry.key_ptr.*);
                }
            }

            return self.scratchPads[scratchPad].items;
        }

        pub fn set(self: *@This(), entity: Entity, component: anytype) !void {
            return self.store(@TypeOf(component)).set(entity, component);
        }

        pub fn get(self: *@This(), comptime T: type, entity: Entity) ?*T {
            return self.store(T).get(entity);
        }

        pub fn remove(self: *@This(), comptime T: type, entity: Entity) void {
            self.store(T).remove(entity);
        }

        pub fn createEntity(self: *@This()) Entity {
            return self.entityManager.create();
        }

        pub fn resetEvents(self: *@This()) void {
            inline for (0..EventTypes.len) |index| {
                self.events[index].clearRetainingCapacity();
            }
        }
    };
}
