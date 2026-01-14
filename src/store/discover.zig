const std = @import("std");

fn dirExists(path: []const u8) bool {
    var dir = std.fs.openDirAbsolute(path, .{}) catch return false;
    dir.close();
    return true;
}

pub fn findStoreDir(allocator: std.mem.Allocator, dir_name: []const u8, env_var: []const u8) ?[]const u8 {
    if (std.process.getEnvVarOwned(allocator, env_var)) |env| {
        if (std.fs.path.isAbsolute(env)) {
            if (dirExists(env)) return env;
            allocator.free(env);
            return null;
        }
        const cwd = std.fs.cwd().realpathAlloc(allocator, ".") catch {
            allocator.free(env);
            return null;
        };
        defer allocator.free(cwd);
        const full_path = std.fs.path.join(allocator, &.{ cwd, env }) catch {
            allocator.free(env);
            return null;
        };
        allocator.free(env);
        if (dirExists(full_path)) return full_path;
        allocator.free(full_path);
        return null;
    } else |_| {}

    const cwd = std.fs.cwd().realpathAlloc(allocator, ".") catch return null;
    defer allocator.free(cwd);

    var current: []const u8 = cwd;
    while (true) {
        const candidate = std.fs.path.join(allocator, &.{ current, dir_name }) catch return null;
        if (dirExists(candidate)) return candidate;
        allocator.free(candidate);

        const parent = std.fs.path.dirname(current) orelse break;
        if (std.mem.eql(u8, parent, current)) break;
        current = parent;
    }

    return null;
}

pub fn findLogStore(allocator: std.mem.Allocator) ?[]const u8 {
    return findStoreDir(allocator, ".vent", "VENT_STORE");
}

pub fn findBoxStore(allocator: std.mem.Allocator) ?[]const u8 {
    return findStoreDir(allocator, ".box", "BOX_STORE");
}

pub fn findTixStore(allocator: std.mem.Allocator) ?[]const u8 {
    return findStoreDir(allocator, ".tix", "TIX_STORE");
}

pub const Stores = struct {
    log_path: ?[]const u8,
    box_path: ?[]const u8,
    tix_path: ?[]const u8,

    pub fn discover(allocator: std.mem.Allocator) Stores {
        return .{
            .log_path = findLogStore(allocator),
            .box_path = findBoxStore(allocator),
            .tix_path = findTixStore(allocator),
        };
    }

    pub fn deinit(self: *Stores, allocator: std.mem.Allocator) void {
        if (self.log_path) |p| allocator.free(p);
        if (self.box_path) |p| allocator.free(p);
        if (self.tix_path) |p| allocator.free(p);
    }

    pub fn hasAny(self: *const Stores) bool {
        return self.log_path != null or self.box_path != null or self.tix_path != null;
    }
};
