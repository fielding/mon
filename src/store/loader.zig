const std = @import("std");
const Item = @import("../model/item.zig").Item;
const ItemKind = @import("../model/item.zig").ItemKind;

fn parseTimestampString(ts: []const u8) i64 {
    if (ts.len < 19) return 0;

    const year = std.fmt.parseInt(i64, ts[0..4], 10) catch return 0;
    const month = std.fmt.parseInt(i64, ts[5..7], 10) catch return 0;
    const day = std.fmt.parseInt(i64, ts[8..10], 10) catch return 0;
    const hour = std.fmt.parseInt(i64, ts[11..13], 10) catch return 0;
    const minute = std.fmt.parseInt(i64, ts[14..16], 10) catch return 0;
    const second = std.fmt.parseInt(i64, ts[17..19], 10) catch return 0;

    return year * 10000000000 + month * 100000000 + day * 1000000 +
        hour * 10000 + minute * 100 + second;
}

fn getTimestamp(val: std.json.Value) i64 {
    return switch (val) {
        .integer => |i| i,
        .string => |s| parseTimestampString(s),
        else => 0,
    };
}

fn getString(val: std.json.Value) ?[]const u8 {
    return switch (val) {
        .string => |s| s,
        else => null,
    };
}

fn readFileLines(allocator: std.mem.Allocator, path: []const u8) ![][]const u8 {
    const file = try std.fs.openFileAbsolute(path, .{});
    defer file.close();

    const content = try file.readToEndAlloc(allocator, 10 * 1024 * 1024);
    defer allocator.free(content);

    var lines: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (lines.items) |line| allocator.free(line);
        lines.deinit(allocator);
    }

    var iter = std.mem.splitScalar(u8, content, '\n');
    while (iter.next()) |line| {
        if (line.len == 0) continue;
        try lines.append(allocator, try allocator.dupe(u8, line));
    }

    return lines.toOwnedSlice(allocator);
}

pub fn loadLogEvents(allocator: std.mem.Allocator, log_path: []const u8, items: *std.ArrayList(Item)) !void {
    const events_path = try std.fs.path.join(allocator, &.{ log_path, "events.jsonl" });
    defer allocator.free(events_path);

    const lines = readFileLines(allocator, events_path) catch return;
    defer {
        for (lines) |line| allocator.free(line);
        allocator.free(lines);
    }

    for (lines) |line| {
        const parsed = std.json.parseFromSlice(std.json.Value, allocator, line, .{}) catch continue;
        defer parsed.deinit();

        const obj = parsed.value.object;

        const id_val = obj.get("id") orelse continue;
        const id_str = getString(id_val) orelse continue;
        const message_val = obj.get("message") orelse continue;
        const message_str = getString(message_val) orelse continue;
        const created_at = obj.get("created_at") orelse continue;

        const level_str = if (obj.get("level")) |l| getString(l) orelse "info" else "info";
        const kind: ItemKind = if (std.mem.eql(u8, level_str, "warn") or std.mem.eql(u8, level_str, "warning"))
            .warning
        else if (std.mem.eql(u8, level_str, "error"))
            .error_item
        else
            .log_event;

        var item = Item{
            .kind = kind,
            .id = try allocator.dupe(u8, id_str),
            .timestamp = getTimestamp(created_at),
            .summary = try allocator.dupe(u8, message_str),
        };

        if (obj.get("source")) |s| {
            if (getString(s)) |str| {
                item.source = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("level")) |l| {
            if (getString(l)) |str| {
                item.level = try allocator.dupe(u8, str);
            }
        }

        try items.append(allocator, item);
    }
}

pub fn loadBoxMessages(allocator: std.mem.Allocator, box_path: []const u8, items: *std.ArrayList(Item)) !void {
    const messages_path = try std.fs.path.join(allocator, &.{ box_path, "messages.jsonl" });
    defer allocator.free(messages_path);

    const lines = readFileLines(allocator, messages_path) catch return;
    defer {
        for (lines) |line| allocator.free(line);
        allocator.free(lines);
    }

    for (lines) |line| {
        const parsed = std.json.parseFromSlice(std.json.Value, allocator, line, .{}) catch continue;
        defer parsed.deinit();

        const obj = parsed.value.object;

        const id_val = obj.get("id") orelse continue;
        const id_str = getString(id_val) orelse continue;
        const subject_val = obj.get("subject") orelse continue;
        const subject_str = getString(subject_val) orelse continue;
        const created_at = obj.get("created_at") orelse continue;

        var item = Item{
            .kind = .message,
            .id = try allocator.dupe(u8, id_str),
            .timestamp = getTimestamp(created_at),
            .summary = try allocator.dupe(u8, subject_str),
        };

        if (obj.get("from")) |f| {
            if (getString(f)) |str| {
                item.from = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("to")) |t| {
            if (getString(t)) |str| {
                item.to = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("subject")) |s| {
            if (getString(s)) |str| {
                item.subject = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("body")) |b| {
            if (getString(b)) |str| {
                item.body = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("status")) |s| {
            if (getString(s)) |str| {
                item.status = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("thread_id")) |t| {
            if (getString(t)) |str| {
                item.thread_id = try allocator.dupe(u8, str);
            }
        }

        try items.append(allocator, item);
    }
}

pub fn loadTixIssues(allocator: std.mem.Allocator, tix_path: []const u8, items: *std.ArrayList(Item)) !void {
    const issues_path = try std.fs.path.join(allocator, &.{ tix_path, "issues.jsonl" });
    defer allocator.free(issues_path);

    const lines = readFileLines(allocator, issues_path) catch return;
    defer {
        for (lines) |line| allocator.free(line);
        allocator.free(lines);
    }

    for (lines) |line| {
        const parsed = std.json.parseFromSlice(std.json.Value, allocator, line, .{}) catch continue;
        defer parsed.deinit();

        const obj = parsed.value.object;

        if (obj.get("type")) |type_val| {
            if (getString(type_val)) |type_str| {
                if (!std.mem.eql(u8, type_str, "issue")) continue;
            }
        }

        const id_val = obj.get("id") orelse continue;
        const id_str = getString(id_val) orelse continue;
        const title_val = obj.get("title") orelse continue;
        const title_str = getString(title_val) orelse continue;
        const created_at = obj.get("created_at") orelse continue;

        var item = Item{
            .kind = .ticket,
            .id = try allocator.dupe(u8, id_str),
            .timestamp = getTimestamp(created_at),
            .summary = try allocator.dupe(u8, title_str),
        };

        item.title = try allocator.dupe(u8, title_str);

        if (obj.get("body")) |d| {
            if (getString(d)) |str| {
                item.description = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("status")) |s| {
            if (getString(s)) |str| {
                item.ticket_status = try allocator.dupe(u8, str);
            }
        }
        if (obj.get("priority")) |p| {
            switch (p) {
                .integer => |i| {
                    var buf: [16]u8 = undefined;
                    const pri_str = std.fmt.bufPrint(&buf, "{d}", .{i}) catch "2";
                    item.priority = try allocator.dupe(u8, pri_str);
                },
                .string => |s| {
                    item.priority = try allocator.dupe(u8, s);
                },
                else => {},
            }
        }
        if (obj.get("assignee")) |a| {
            if (getString(a)) |str| {
                item.assignee = try allocator.dupe(u8, str);
            }
        }

        try items.append(allocator, item);
    }
}

pub fn loadAllItems(allocator: std.mem.Allocator, log_path: ?[]const u8, box_path: ?[]const u8, tix_path: ?[]const u8, items: *std.ArrayList(Item)) !void {
    if (log_path) |path| {
        loadLogEvents(allocator, path, items) catch {};
    }
    if (box_path) |path| {
        loadBoxMessages(allocator, path, items) catch {};
    }
    if (tix_path) |path| {
        loadTixIssues(allocator, path, items) catch {};
    }

    std.mem.sort(Item, items.items, {}, struct {
        fn lessThan(_: void, a: Item, b: Item) bool {
            return a.timestamp < b.timestamp;
        }
    }.lessThan);
}
