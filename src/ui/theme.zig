const vaxis = @import("vaxis");

pub const Color = vaxis.Cell.Color;

pub const colors = struct {
    pub const log_event = Color{ .index = 245 };
    pub const message = Color{ .index = 15 };
    pub const ticket = Color{ .index = 141 };
    pub const warning = Color{ .index = 220 };
    pub const error_item = Color{ .index = 196 };

    pub const selected_bg = Color{ .index = 236 };
    pub const border = Color{ .index = 240 };
    pub const dim = Color{ .index = 242 };
    pub const header_bg = Color{ .index = 235 };
    pub const active_tab = Color{ .index = 75 };
};

pub const icons = struct {
    pub const log_event = "░";
    pub const message = "▶";
    pub const ticket = "◆";
    pub const warning = "⚠";
    pub const error_item = "✖";
};

pub fn styleForKind(kind: @import("../model/item.zig").ItemKind) vaxis.Style {
    return switch (kind) {
        .log_event => .{ .fg = colors.log_event },
        .message => .{ .fg = colors.message },
        .ticket => .{ .fg = colors.ticket },
        .warning => .{ .fg = colors.warning },
        .error_item => .{ .fg = colors.error_item },
    };
}

pub fn iconForKind(kind: @import("../model/item.zig").ItemKind) []const u8 {
    return switch (kind) {
        .log_event => icons.log_event,
        .message => icons.message,
        .ticket => icons.ticket,
        .warning => icons.warning,
        .error_item => icons.error_item,
    };
}
