const std = @import("std");
const vaxis = @import("vaxis");

const Item = @import("model/item.zig").Item;
const ItemKind = @import("model/item.zig").ItemKind;
const View = @import("model/item.zig").View;
const theme = @import("ui/theme.zig");
const markdown = @import("ui/markdown.zig");
const discover = @import("store/discover.zig");
const loader = @import("store/loader.zig");

const App = @This();

allocator: std.mem.Allocator,
items: std.ArrayList(Item),
selected: usize = 0,
current_view: View = .all,
follow_mode: bool = true,
detail_scroll: u16 = 0,
detail_max_scroll: u16 = 0,

stores: discover.Stores,

filtered_indices: std.ArrayList(usize),

last_check_frame: u32 = 0,
last_log_mtime: i128 = 0,
last_box_mtime: i128 = 0,
last_tix_mtime: i128 = 0,

pub fn init(allocator: std.mem.Allocator) App {
    var app = App{
        .allocator = allocator,
        .items = .empty,
        .filtered_indices = .empty,
        .stores = discover.Stores.discover(allocator),
    };

    if (app.stores.hasAny()) {
        loader.loadAllItems(
            allocator,
            app.stores.log_path,
            app.stores.box_path,
            app.stores.tix_path,
            &app.items,
        ) catch {};
    }

    if (app.items.items.len == 0) {
        app.addSampleData() catch {};
    }

    app.updateFilter() catch {};
    return app;
}

pub fn deinit(self: *App) void {
    for (self.items.items) |*item| {
        item.deinit(self.allocator);
    }
    self.items.deinit(self.allocator);
    self.filtered_indices.deinit(self.allocator);
    self.stores.deinit(self.allocator);
}

pub fn checkForUpdates(self: *App, frame: u32) bool {
    if (frame - self.last_check_frame < 30) return false;
    self.last_check_frame = frame;

    var changed = false;

    if (self.stores.log_path) |path| {
        const mtime = getFileMtime(path, "events.jsonl");
        if (mtime != self.last_log_mtime) {
            self.last_log_mtime = mtime;
            changed = true;
        }
    }
    if (self.stores.box_path) |path| {
        const mtime = getFileMtime(path, "messages.jsonl");
        if (mtime != self.last_box_mtime) {
            self.last_box_mtime = mtime;
            changed = true;
        }
    }
    if (self.stores.tix_path) |path| {
        const mtime = getFileMtime(path, "issues.jsonl");
        if (mtime != self.last_tix_mtime) {
            self.last_tix_mtime = mtime;
            changed = true;
        }
    }

    if (changed) {
        self.reload();
    }

    return changed;
}

fn getFileMtime(dir_path: []const u8, filename: []const u8) i128 {
    const full_path = std.fs.path.join(std.heap.page_allocator, &.{ dir_path, filename }) catch return 0;
    defer std.heap.page_allocator.free(full_path);

    const file = std.fs.openFileAbsolute(full_path, .{}) catch return 0;
    defer file.close();

    const stat = file.stat() catch return 0;
    return stat.mtime;
}

fn reload(self: *App) void {
    const old_selected_id: ?[]const u8 = if (self.getSelectedItem()) |item|
        self.allocator.dupe(u8, item.id) catch null
    else
        null;
    defer if (old_selected_id) |id| self.allocator.free(id);

    for (self.items.items) |*item| {
        item.deinit(self.allocator);
    }
    self.items.clearRetainingCapacity();

    loader.loadAllItems(
        self.allocator,
        self.stores.log_path,
        self.stores.box_path,
        self.stores.tix_path,
        &self.items,
    ) catch {};

    self.updateFilter() catch {};

    if (old_selected_id) |id| {
        for (self.filtered_indices.items, 0..) |idx, i| {
            if (std.mem.eql(u8, self.items.items[idx].id, id)) {
                self.selected = i;
                return;
            }
        }
    }

    if (self.follow_mode and self.filtered_indices.items.len > 0) {
        self.selected = self.filtered_indices.items.len - 1;
        self.detail_scroll = 0;
    }
}

fn addSampleData(self: *App) !void {
    const base_time: i64 = 1705320000000;

    try self.items.append(self.allocator, .{
        .kind = .log_event,
        .id = try self.allocator.dupe(u8, "evt_001"),
        .timestamp = base_time,
        .summary = try self.allocator.dupe(u8, "agents launched"),
        .source = try self.allocator.dupe(u8, "orchestrator"),
        .level = try self.allocator.dupe(u8, "info"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_001"),
        .timestamp = base_time + 78000,
        .summary = try self.allocator.dupe(u8, "INITIAL_REVIEW: Found 3 potential issues"),
        .from = try self.allocator.dupe(u8, "opus"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "INITIAL_REVIEW"),
        .body = try self.allocator.dupe(u8, "Found 3 potential issues in auth.ts:\n1. Missing null check on line 45\n2. Possible SQL injection on line 78\n3. Hardcoded secret on line 102"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_002"),
        .timestamp = base_time + 90000,
        .summary = try self.allocator.dupe(u8, "INITIAL_REVIEW: Code looks clean"),
        .from = try self.allocator.dupe(u8, "gpt"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "INITIAL_REVIEW"),
    });

    try self.items.append(self.allocator, .{
        .kind = .log_event,
        .id = try self.allocator.dupe(u8, "evt_002"),
        .timestamp = base_time + 91000,
        .summary = try self.allocator.dupe(u8, "phase transition: review -> discussion"),
        .source = try self.allocator.dupe(u8, "orchestrator"),
        .level = try self.allocator.dupe(u8, "info"),
        .data = try self.allocator.dupe(u8, "{\"from\": \"review\", \"to\": \"discussion\"}"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_003"),
        .timestamp = base_time + 117000,
        .summary = try self.allocator.dupe(u8, "DISCUSSION_READY"),
        .from = try self.allocator.dupe(u8, "orch"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "DISCUSSION_READY"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_004"),
        .timestamp = base_time + 150000,
        .summary = try self.allocator.dupe(u8, "CHALLENGE: @gpt did you check auth.ts?"),
        .from = try self.allocator.dupe(u8, "opus"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "CHALLENGE"),
        .body = try self.allocator.dupe(u8, "@gpt did you check auth.ts? I found several issues there that concern me."),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_005"),
        .timestamp = base_time + 166000,
        .summary = try self.allocator.dupe(u8, "VERIFIED: Good catch, missed that"),
        .from = try self.allocator.dupe(u8, "gpt"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "VERIFIED"),
    });

    try self.items.append(self.allocator, .{
        .kind = .warning,
        .id = try self.allocator.dupe(u8, "evt_003"),
        .timestamp = base_time + 195000,
        .summary = try self.allocator.dupe(u8, "agent stuck: gemini idle 120s"),
        .source = try self.allocator.dupe(u8, "monitor"),
        .level = try self.allocator.dupe(u8, "warn"),
        .data = try self.allocator.dupe(u8, "{\"agent\": \"gemini\", \"idle_seconds\": 120, \"action\": \"nudge\"}"),
    });

    try self.items.append(self.allocator, .{
        .kind = .log_event,
        .id = try self.allocator.dupe(u8, "evt_004"),
        .timestamp = base_time + 225000,
        .summary = try self.allocator.dupe(u8, "sending nudge to gemini"),
        .source = try self.allocator.dupe(u8, "orchestrator"),
        .level = try self.allocator.dupe(u8, "info"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_006"),
        .timestamp = base_time + 240000,
        .summary = try self.allocator.dupe(u8, "INITIAL_REVIEW: Sorry, found 1 issue"),
        .from = try self.allocator.dupe(u8, "gemini"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "INITIAL_REVIEW"),
    });

    try self.items.append(self.allocator, .{
        .kind = .ticket,
        .id = try self.allocator.dupe(u8, "iss_001"),
        .timestamp = base_time + 250000,
        .summary = try self.allocator.dupe(u8, "Fix auth.ts null check"),
        .title = try self.allocator.dupe(u8, "Fix auth.ts null check"),
        .description = try self.allocator.dupe(u8, "Add null check on line 45 of auth.ts"),
        .priority = try self.allocator.dupe(u8, "high"),
        .ticket_status = try self.allocator.dupe(u8, "todo"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_007"),
        .timestamp = base_time + 285000,
        .summary = try self.allocator.dupe(u8, "CALL_FOR_VERDICTS"),
        .from = try self.allocator.dupe(u8, "orch"),
        .to = try self.allocator.dupe(u8, "reviewers"),
        .subject = try self.allocator.dupe(u8, "CALL_FOR_VERDICTS"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_008"),
        .timestamp = base_time + 315000,
        .summary = try self.allocator.dupe(u8, "VERDICT:MERGE"),
        .from = try self.allocator.dupe(u8, "opus"),
        .to = try self.allocator.dupe(u8, "orch"),
        .subject = try self.allocator.dupe(u8, "VERDICT"),
        .body = try self.allocator.dupe(u8, "MERGE - issues are minor and can be addressed in follow-up"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_009"),
        .timestamp = base_time + 330000,
        .summary = try self.allocator.dupe(u8, "VERDICT:MERGE"),
        .from = try self.allocator.dupe(u8, "gpt"),
        .to = try self.allocator.dupe(u8, "orch"),
        .subject = try self.allocator.dupe(u8, "VERDICT"),
    });

    try self.items.append(self.allocator, .{
        .kind = .message,
        .id = try self.allocator.dupe(u8, "msg_010"),
        .timestamp = base_time + 345000,
        .summary = try self.allocator.dupe(u8, "VERDICT:MERGE"),
        .from = try self.allocator.dupe(u8, "gemini"),
        .to = try self.allocator.dupe(u8, "orch"),
        .subject = try self.allocator.dupe(u8, "VERDICT"),
    });

    try self.items.append(self.allocator, .{
        .kind = .log_event,
        .id = try self.allocator.dupe(u8, "evt_005"),
        .timestamp = base_time + 346000,
        .summary = try self.allocator.dupe(u8, "consensus reached: MERGE (3/3)"),
        .source = try self.allocator.dupe(u8, "orchestrator"),
        .level = try self.allocator.dupe(u8, "info"),
        .data = try self.allocator.dupe(u8, "{\"verdict\": \"MERGE\", \"votes\": 3, \"total\": 3}"),
    });
}

fn updateFilter(self: *App) !void {
    self.filtered_indices.clearRetainingCapacity();
    for (self.items.items, 0..) |item, i| {
        if (self.current_view.matches(item.kind)) {
            try self.filtered_indices.append(self.allocator, i);
        }
    }
    if (self.filtered_indices.items.len > 0) {
        self.selected = @min(self.selected, self.filtered_indices.items.len - 1);
    } else {
        self.selected = 0;
    }
}

pub fn getSelectedItem(self: *const App) ?*const Item {
    if (self.filtered_indices.items.len == 0) return null;
    const idx = self.filtered_indices.items[self.selected];
    return &self.items.items[idx];
}

pub fn filteredCount(self: *const App) usize {
    return self.filtered_indices.items.len;
}

pub fn getFilteredItem(self: *const App, idx: usize) ?*const Item {
    if (idx >= self.filtered_indices.items.len) return null;
    const real_idx = self.filtered_indices.items[idx];
    return &self.items.items[real_idx];
}

pub fn countByKind(self: *const App, kind: ItemKind) usize {
    var count: usize = 0;
    for (self.items.items) |item| {
        if (item.kind == kind) count += 1;
    }
    return count;
}

pub fn countTicketsByStatus(self: *const App, status: []const u8) usize {
    var count: usize = 0;
    for (self.items.items) |item| {
        if (item.kind == .ticket) {
            if (item.ticket_status) |s| {
                if (std.mem.eql(u8, s, status)) count += 1;
            }
        }
    }
    return count;
}

pub fn handleKey(self: *App, key: vaxis.Key) void {
    if (key.matches('j', .{}) or key.matches(vaxis.Key.down, .{})) {
        if (self.selected < self.filtered_indices.items.len -| 1) {
            self.selected += 1;
            self.detail_scroll = 0;
        }
        return;
    }
    if (key.matches('k', .{}) or key.matches(vaxis.Key.up, .{})) {
        if (self.selected > 0) {
            self.selected -= 1;
            self.detail_scroll = 0;
        }
        return;
    }

    if (key.matches('g', .{})) {
        self.selected = 0;
        self.detail_scroll = 0;
        return;
    }
    if (key.matches('G', .{})) {
        if (self.filtered_indices.items.len > 0) {
            self.selected = self.filtered_indices.items.len - 1;
            self.detail_scroll = 0;
        }
        return;
    }

    if (key.matches('[', .{}) or key.matches(vaxis.Key.page_up, .{})) {
        self.detail_scroll -|= 5;
        return;
    }
    if (key.matches(']', .{}) or key.matches(vaxis.Key.page_down, .{})) {
        self.detail_scroll = @min(self.detail_scroll + 5, self.detail_max_scroll);
        return;
    }

    if (key.matches(vaxis.Key.tab, .{})) {
        self.current_view = self.current_view.next();
        self.updateFilter() catch {};
        self.detail_scroll = 0;
        return;
    }

    if (key.matches('f', .{})) {
        self.follow_mode = !self.follow_mode;
        return;
    }
}

pub fn render(self: *App, win: vaxis.Window) void {
    const width = win.width;
    const height = win.height;

    self.drawBorder(win, width, height);

    self.drawHeader(win, width);

    self.drawHorizontalLine(win, 2, width);

    self.drawHorizontalLine(win, height -| 3, width);

    self.drawFooter(win, width, height);

    const content_top: u16 = 3;
    const content_bottom: u16 = height -| 3;
    const content_height = if (content_bottom > content_top) content_bottom - content_top else 1;

    const split_col = width * 2 / 5;
    self.drawVerticalLine(win, split_col, content_top, content_height);

    const list_width = split_col -| 1;
    const detail_width = width -| split_col -| 2;

    var list_win = win.child(.{
        .x_off = 1,
        .y_off = content_top,
        .width = list_width,
        .height = content_height,
    });

    var detail_win = win.child(.{
        .x_off = split_col + 1,
        .y_off = content_top,
        .width = detail_width,
        .height = content_height,
    });

    list_win.clear();
    detail_win.clear();

    self.drawList(list_win, 0, 0, list_width, content_height);
    self.drawDetail(detail_win, 0, 0, detail_width, content_height);
}

fn drawBorder(self: *App, win: vaxis.Window, width: u16, height: u16) void {
    _ = self;
    const style = vaxis.Style{ .fg = theme.colors.border };
    const right = width -| 1;
    const bottom = height -| 1;

    win.writeCell(0, 0, .{ .char = .{ .grapheme = "╭", .width = 1 }, .style = style });
    win.writeCell(right, 0, .{ .char = .{ .grapheme = "╮", .width = 1 }, .style = style });
    win.writeCell(0, bottom, .{ .char = .{ .grapheme = "╰", .width = 1 }, .style = style });
    win.writeCell(right, bottom, .{ .char = .{ .grapheme = "╯", .width = 1 }, .style = style });

    var col: u16 = 1;
    while (col < right) : (col += 1) {
        win.writeCell(col, 0, .{ .char = .{ .grapheme = "─", .width = 1 }, .style = style });
        win.writeCell(col, bottom, .{ .char = .{ .grapheme = "─", .width = 1 }, .style = style });
    }

    var row: u16 = 1;
    while (row < bottom) : (row += 1) {
        win.writeCell(0, row, .{ .char = .{ .grapheme = "│", .width = 1 }, .style = style });
        win.writeCell(right, row, .{ .char = .{ .grapheme = "│", .width = 1 }, .style = style });
    }

    _ = win.printSegment(.{ .text = " mon ", .style = .{ .fg = theme.colors.active_tab, .bold = true } }, .{ .row_offset = 0, .col_offset = 2 });
}

fn drawHeader(self: *App, win: vaxis.Window, width: u16) void {
    var col: u16 = 2;

    const views = [_]View{ .all, .events, .messages, .tasks };
    for (views) |view| {
        const is_active = view == self.current_view;
        const label = view.label();
        const style: vaxis.Style = if (is_active)
            .{ .fg = theme.colors.active_tab, .bold = true }
        else
            .{ .fg = theme.colors.dim };

        _ = win.printSegment(.{ .text = "[", .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = 1, .col_offset = col });
        col += 1;
        _ = win.printSegment(.{ .text = label, .style = style }, .{ .row_offset = 1, .col_offset = col });
        col += @intCast(label.len);
        _ = win.printSegment(.{ .text = "]", .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = 1, .col_offset = col });
        col += 2;
    }

    if (self.follow_mode) {
        const follow_text = "[follow]";
        const fcol = width -| @as(u16, @intCast(follow_text.len)) -| 2;
        _ = win.printSegment(.{ .text = follow_text, .style = .{ .fg = theme.colors.active_tab } }, .{ .row_offset = 1, .col_offset = fcol });
    }
}

fn drawFooter(self: *App, win: vaxis.Window, width: u16, height: u16) void {
    const row = height -| 2;
    const dim_style = vaxis.Style{ .fg = theme.colors.dim };

    const todo = self.countTicketsByStatus("todo");
    const doing = self.countTicketsByStatus("doing");
    const done = self.countTicketsByStatus("done");
    const events = self.countByKind(.log_event) + self.countByKind(.warning) + self.countByKind(.error_item);
    const msgs = self.countByKind(.message);

    var col: u16 = 2;
    col = win.printSegment(.{ .text = "Tasks: ", .style = dim_style }, .{ .row_offset = row, .col_offset = col }).col;
    col = printNumber(win, row, col, todo, dim_style);
    col = win.printSegment(.{ .text = " todo, ", .style = dim_style }, .{ .row_offset = row, .col_offset = col }).col;
    col = printNumber(win, row, col, doing, dim_style);
    col = win.printSegment(.{ .text = " doing, ", .style = dim_style }, .{ .row_offset = row, .col_offset = col }).col;
    col = printNumber(win, row, col, done, dim_style);
    _ = win.printSegment(.{ .text = " done", .style = dim_style }, .{ .row_offset = row, .col_offset = col });

    const events_digits = countDigits(events);
    const msgs_digits = countDigits(msgs);
    const right_text_len: u16 = 8 + events_digits + 2 + 6 + msgs_digits + 1;
    var rcol = width -| right_text_len -| 1;

    rcol = win.printSegment(.{ .text = "Events: ", .style = dim_style }, .{ .row_offset = row, .col_offset = rcol }).col;
    rcol = printNumber(win, row, rcol, events, dim_style);
    rcol = win.printSegment(.{ .text = "  Msgs: ", .style = dim_style }, .{ .row_offset = row, .col_offset = rcol }).col;
    _ = printNumber(win, row, rcol, msgs, dim_style);
}

fn countDigits(n: usize) u16 {
    if (n == 0) return 1;
    var count: u16 = 0;
    var num = n;
    while (num > 0) : (num /= 10) count += 1;
    return count;
}

fn renderTime(win: vaxis.Window, row: u16, start_col: u16, timestamp: i64) u16 {
    const dim_style = vaxis.Style{ .fg = theme.colors.dim };
    const digits = "0123456789";
    var col = start_col;

    var hours: u8 = 0;
    var minutes: u8 = 0;
    var seconds: u8 = 0;

    if (timestamp > 10000000000000) {
        const t = timestamp;
        seconds = @intCast(@mod(t, 100));
        minutes = @intCast(@mod(@divFloor(t, 100), 100));
        hours = @intCast(@mod(@divFloor(t, 10000), 100));
    } else if (timestamp > 0) {
        const secs: u64 = @intCast(@divFloor(timestamp, 1000));
        const epoch_secs = std.time.epoch.EpochSeconds{ .secs = secs };
        const day_secs = epoch_secs.getDaySeconds();
        hours = day_secs.getHoursIntoDay();
        minutes = day_secs.getMinutesIntoHour();
        seconds = day_secs.getSecondsIntoMinute();
    } else {
        _ = win.printSegment(.{ .text = "??:??:??", .style = dim_style }, .{ .row_offset = row, .col_offset = col });
        return col + 8;
    }

    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[hours / 10 .. hours / 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[hours % 10 .. hours % 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = ":", .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[minutes / 10 .. minutes / 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[minutes % 10 .. minutes % 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = ":", .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[seconds / 10 .. seconds / 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;
    win.writeCell(col, row, .{ .char = .{ .grapheme = digits[seconds % 10 .. seconds % 10 + 1], .width = 1 }, .style = dim_style });
    col += 1;

    return col;
}

fn printNumber(win: vaxis.Window, row: u16, col: u16, num: usize, style: vaxis.Style) u16 {
    const digits = "0123456789";
    if (num == 0) {
        _ = win.printSegment(.{ .text = "0", .style = style }, .{ .row_offset = row, .col_offset = col });
        return col + 1;
    }
    var n = num;
    var len: u16 = 0;
    var temp = num;
    while (temp > 0) : (temp /= 10) len += 1;

    var c = col + len;
    while (n > 0) : (n /= 10) {
        c -= 1;
        const digit = @as(u8, @intCast(n % 10));
        win.writeCell(c, row, .{ .char = .{ .grapheme = digits[digit .. digit + 1], .width = 1 }, .style = style });
    }
    return col + len;
}

fn drawHorizontalLine(self: *App, win: vaxis.Window, row: u16, width: u16) void {
    _ = self;
    const style = vaxis.Style{ .fg = theme.colors.border };

    win.writeCell(0, row, .{ .char = .{ .grapheme = "├", .width = 1 }, .style = style });

    var col: u16 = 1;
    while (col < width -| 1) : (col += 1) {
        win.writeCell(col, row, .{ .char = .{ .grapheme = "─", .width = 1 }, .style = style });
    }

    win.writeCell(width -| 1, row, .{ .char = .{ .grapheme = "┤", .width = 1 }, .style = style });
}

fn drawVerticalLine(self: *App, win: vaxis.Window, col: u16, start_row: u16, height: u16) void {
    _ = self;
    const style = vaxis.Style{ .fg = theme.colors.border };

    win.writeCell(col, start_row -| 1, .{ .char = .{ .grapheme = "┬", .width = 1 }, .style = style });

    var row: u16 = start_row;
    while (row < start_row + height) : (row += 1) {
        win.writeCell(col, row, .{ .char = .{ .grapheme = "│", .width = 1 }, .style = style });
    }

    win.writeCell(col, start_row + height, .{ .char = .{ .grapheme = "┴", .width = 1 }, .style = style });
}

fn drawList(self: *App, win: vaxis.Window, start_col: u16, start_row: u16, width: u16, height: u16) void {
    const count = self.filteredCount();
    if (count == 0) {
        const msg = "No items";
        const col = start_col + (width -| @as(u16, @intCast(msg.len))) / 2;
        const row = start_row + height / 2;
        _ = win.printSegment(.{ .text = msg, .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = row, .col_offset = col });
        return;
    }

    const visible_height: usize = @intCast(height);
    var scroll_offset: usize = 0;
    if (count > visible_height) {
        if (self.selected > visible_height / 2) {
            scroll_offset = self.selected - visible_height / 2;
            if (scroll_offset + visible_height > count) {
                scroll_offset = count - visible_height;
            }
        }
    }

    var row: u16 = start_row;
    var idx: usize = scroll_offset;
    while (row < start_row + height and idx < count) : ({
        row += 1;
        idx += 1;
    }) {
        const item = self.getFilteredItem(idx) orelse continue;
        const is_selected = idx == self.selected;

        var col = start_col;

        if (is_selected) {
            _ = win.printSegment(.{ .text = ">", .style = .{ .fg = theme.colors.active_tab, .bold = true } }, .{ .row_offset = row, .col_offset = col });
        }
        col += 2;

        const icon = theme.iconForKind(item.kind);
        _ = win.printSegment(.{ .text = icon, .style = theme.styleForKind(item.kind) }, .{ .row_offset = row, .col_offset = col });
        col += 2;

        col = renderTime(win, row, col, item.timestamp);
        col += 1;

        const summary_style: vaxis.Style = if (is_selected)
            .{ .fg = theme.colors.message, .bold = true }
        else
            theme.styleForKind(item.kind);
        _ = win.printSegment(.{ .text = item.summary, .style = summary_style }, .{ .row_offset = row, .col_offset = col });
    }
}

fn drawDetail(self: *App, win: vaxis.Window, start_col: u16, start_row: u16, width: u16, height: u16) void {
    const item = self.getSelectedItem() orelse {
        const msg = "Select an item";
        const col = start_col + (width -| @as(u16, @intCast(msg.len))) / 2;
        const row = start_row + height / 2;
        _ = win.printSegment(.{ .text = msg, .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = row, .col_offset = col });
        return;
    };

    var vrow: i32 = @intCast(start_row);
    const scroll: i32 = @intCast(self.detail_scroll);

    const type_label = switch (item.kind) {
        .log_event => "LOG EVENT",
        .message => "MESSAGE",
        .ticket => "TICKET",
        .warning => "WARNING",
        .error_item => "ERROR",
    };

    const visible_start: i32 = @intCast(start_row);
    const visible_end: i32 = @intCast(start_row + height);

    if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
        writeText(win, start_col, @intCast(vrow - scroll), width, type_label, .{ .fg = theme.colors.active_tab, .bold = true });
    }
    vrow += 1;

    if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
        writeText(win, start_col, @intCast(vrow - scroll), width, "─────────────────────────────────", .{ .fg = theme.colors.border });
    }
    vrow += 2;

    switch (item.kind) {
        .log_event, .warning, .error_item => {
            if (item.source) |source| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Source:", source);
                }
                vrow += 1;
            }
            if (item.level) |level| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Level:", level);
                }
                vrow += 1;
            }
        },
        .message => {
            if (item.from) |from| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "From:", from);
                }
                vrow += 1;
            }
            if (item.to) |to| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "To:", to);
                }
                vrow += 1;
            }
            if (item.subject) |subj| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Subject:", subj);
                }
                vrow += 1;
            }
        },
        .ticket => {
            if (item.priority) |pri| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Priority:", pri);
                }
                vrow += 1;
            }
            if (item.ticket_status) |status| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Status:", status);
                }
                vrow += 1;
            }
            if (item.assignee) |assignee| {
                if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
                    writeField(win, start_col, @intCast(vrow - scroll), width, "Assignee:", assignee);
                }
                vrow += 1;
            }
        },
    }

    if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
        const actual_row: u16 = @intCast(vrow - scroll);
        const col = win.printSegment(.{ .text = "Time: ", .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = actual_row, .col_offset = start_col }).col;
        _ = renderTime(win, actual_row, col, item.timestamp);
    }
    vrow += 2;

    if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
        writeField(win, start_col, @intCast(vrow - scroll), width, "ID:", item.id);
    }
    vrow += 2;

    if (item.body) |body| {
        if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
            writeText(win, start_col, @intCast(vrow - scroll), width, "Body:", .{ .fg = theme.colors.dim });
        }
        vrow += 1;
        const body_rows: i32 = @intCast(estimateWrappedRows(body, width));
        if (vrow - scroll < visible_end) {
            const body_start: u16 = if (vrow - scroll >= visible_start) @intCast(vrow - scroll) else start_row;
            const remaining = height -| (body_start - start_row);
            _ = writeWrappedTextWithOffset(win, start_col, body_start, width, remaining, body, if (vrow - scroll < visible_start) @intCast(visible_start - (vrow - scroll)) else 0);
        }
        vrow += body_rows;
    } else if (item.description) |desc| {
        if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
            writeText(win, start_col, @intCast(vrow - scroll), width, "Description:", .{ .fg = theme.colors.dim });
        }
        vrow += 1;
        const desc_rows: i32 = @intCast(estimateWrappedRows(desc, width));
        if (vrow - scroll < visible_end) {
            const desc_start: u16 = if (vrow - scroll >= visible_start) @intCast(vrow - scroll) else start_row;
            const remaining = height -| (desc_start - start_row);
            _ = writeWrappedTextWithOffset(win, start_col, desc_start, width, remaining, desc, if (vrow - scroll < visible_start) @intCast(visible_start - (vrow - scroll)) else 0);
        }
        vrow += desc_rows;
    }

    if (item.data) |data| {
        vrow += 1;
        if (vrow - scroll >= visible_start and vrow - scroll < visible_end) {
            writeText(win, start_col, @intCast(vrow - scroll), width, "Data:", .{ .fg = theme.colors.dim });
        }
        vrow += 1;
        const data_rows: i32 = @intCast(estimateWrappedRows(data, width));
        if (vrow - scroll < visible_end) {
            const data_start: u16 = if (vrow - scroll >= visible_start) @intCast(vrow - scroll) else start_row;
            const remaining = height -| (data_start - start_row);
            _ = writeWrappedTextWithOffset(win, start_col, data_start, width, remaining, data, if (vrow - scroll < visible_start) @intCast(visible_start - (vrow - scroll)) else 0);
        }
        vrow += data_rows;
    }

    const total_content: i32 = vrow - @as(i32, @intCast(start_row));
    const visible: i32 = @intCast(height);
    self.detail_max_scroll = if (total_content > visible) @intCast(total_content - visible) else 0;

    if (self.detail_scroll > self.detail_max_scroll) {
        self.detail_scroll = self.detail_max_scroll;
    }
}

fn estimateWrappedRows(text: []const u8, width: u16) u16 {
    if (text.len == 0 or width == 0) return 1;

    var rows: u16 = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (line.len == 0) {
            rows += 1;
        } else {
            rows += @max(1, @as(u16, @intCast((line.len + width - 1) / width)));
        }
    }
    return @max(1, rows);
}

fn writeText(win: vaxis.Window, col: u16, row: u16, max_width: u16, text: []const u8, style: vaxis.Style) void {
    _ = max_width;
    _ = win.printSegment(.{ .text = text, .style = style }, .{ .row_offset = row, .col_offset = col });
}

fn writeField(win: vaxis.Window, col: u16, row: u16, max_width: u16, label: []const u8, value: []const u8) void {
    _ = max_width;
    const label_result = win.printSegment(.{ .text = label, .style = .{ .fg = theme.colors.dim } }, .{ .row_offset = row, .col_offset = col });
    _ = win.printSegment(.{ .text = value, .style = .{ .fg = theme.colors.message } }, .{ .row_offset = row, .col_offset = label_result.col + 1 });
}

fn writeWrappedText(win: vaxis.Window, start_col: u16, start_row: u16, width: u16, max_rows: u16, text: []const u8) u16 {
    return writeWrappedTextWithOffset(win, start_col, start_row, width, max_rows, text, 0);
}

fn writeWrappedTextWithOffset(win: vaxis.Window, start_col: u16, start_row: u16, width: u16, max_rows: u16, text: []const u8, skip_rows: u16) u16 {
    const text_win = win.child(.{
        .x_off = start_col,
        .y_off = start_row,
        .width = width -| start_col,
        .height = max_rows,
    });

    return markdown.renderWithOffset(text_win, text, 0, skip_rows) + start_row;
}
