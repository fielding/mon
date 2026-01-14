const std = @import("std");

pub const ItemKind = enum {
    log_event,
    message,
    ticket,
    warning,
    error_item,
};

pub const Item = struct {
    kind: ItemKind,
    id: []const u8,
    timestamp: i64,
    summary: []const u8,

    source: ?[]const u8 = null,
    level: ?[]const u8 = null,

    from: ?[]const u8 = null,
    to: ?[]const u8 = null,
    subject: ?[]const u8 = null,
    body: ?[]const u8 = null,
    thread_id: ?[]const u8 = null,
    status: ?[]const u8 = null,

    title: ?[]const u8 = null,
    description: ?[]const u8 = null,
    priority: ?[]const u8 = null,
    assignee: ?[]const u8 = null,
    ticket_status: ?[]const u8 = null,

    data: ?[]const u8 = null,

    pub fn formatTime(self: Item, buf: []u8) []const u8 {
        if (self.timestamp > 10000000000000) {
            const t = self.timestamp;
            const seconds: u8 = @intCast(@mod(t, 100));
            const minutes: u8 = @intCast(@mod(@divFloor(t, 100), 100));
            const hours: u8 = @intCast(@mod(@divFloor(t, 10000), 100));
            return std.fmt.bufPrint(buf, "{d:0>2}:{d:0>2}:{d:0>2}", .{ hours, minutes, seconds }) catch "??:??:??";
        }

        if (self.timestamp <= 0) return "??:??:??";
        const secs: u64 = @intCast(@divFloor(self.timestamp, 1000));
        const epoch_secs = std.time.epoch.EpochSeconds{ .secs = secs };
        const day_secs = epoch_secs.getDaySeconds();
        const hours = day_secs.getHoursIntoDay();
        const minutes = day_secs.getMinutesIntoHour();
        const seconds = day_secs.getSecondsIntoMinute();

        return std.fmt.bufPrint(buf, "{d:0>2}:{d:0>2}:{d:0>2}", .{ hours, minutes, seconds }) catch "??:??:??";
    }

    pub fn deinit(self: *Item, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        allocator.free(self.summary);
        if (self.source) |s| allocator.free(s);
        if (self.level) |s| allocator.free(s);
        if (self.from) |s| allocator.free(s);
        if (self.to) |s| allocator.free(s);
        if (self.subject) |s| allocator.free(s);
        if (self.body) |s| allocator.free(s);
        if (self.thread_id) |s| allocator.free(s);
        if (self.status) |s| allocator.free(s);
        if (self.title) |s| allocator.free(s);
        if (self.description) |s| allocator.free(s);
        if (self.priority) |s| allocator.free(s);
        if (self.assignee) |s| allocator.free(s);
        if (self.ticket_status) |s| allocator.free(s);
        if (self.data) |s| allocator.free(s);
    }
};

pub const View = enum {
    all,
    events,
    messages,
    tasks,

    pub fn label(self: View) []const u8 {
        return switch (self) {
            .all => "All",
            .events => "Events",
            .messages => "Messages",
            .tasks => "Tasks",
        };
    }

    pub fn next(self: View) View {
        return switch (self) {
            .all => .events,
            .events => .messages,
            .messages => .tasks,
            .tasks => .all,
        };
    }

    pub fn matches(self: View, kind: ItemKind) bool {
        return switch (self) {
            .all => true,
            .events => kind == .log_event or kind == .warning or kind == .error_item,
            .messages => kind == .message,
            .tasks => kind == .ticket,
        };
    }
};
