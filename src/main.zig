const std = @import("std");
const vaxis = @import("vaxis");

const App = @import("app.zig");
const theme = @import("ui/theme.zig");

const Event = union(enum) {
    key_press: vaxis.Key,
    winsize: vaxis.Winsize,
    focus_in,
    focus_out,
};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var args = try std.process.argsWithAllocator(allocator);
    defer args.deinit();

    _ = args.skip();

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            printHelp();
            return;
        }
    }

    var app_state = App.init(allocator);
    defer app_state.deinit();

    var tty_buf: [1024]u8 = undefined;
    var tty = vaxis.Tty.init(&tty_buf) catch {
        std.debug.print("error: mon requires an interactive terminal\n", .{});
        std.debug.print("hint: run mon directly in a terminal, not from a script or pipe\n", .{});
        std.process.exit(1);
    };
    defer tty.deinit();

    var vx = try vaxis.init(allocator, .{});
    defer vx.deinit(allocator, tty.writer());

    var loop: vaxis.Loop(Event) = .{ .tty = &tty, .vaxis = &vx };
    try loop.init();
    try loop.start();
    defer loop.stop();

    const winsize = try vaxis.Tty.getWinsize(tty.fd);
    try vx.resize(allocator, tty.writer(), winsize);

    try vx.enterAltScreen(tty.writer());
    defer vx.exitAltScreen(tty.writer()) catch {};

    try vx.setTitle(tty.writer(), "mon - Orchestration Monitor");

    var frame: u32 = 0;
    while (true) {
        frame +%= 1;

        var needs_refresh = false;
        while (loop.tryEvent()) |event| {
            switch (event) {
                .key_press => |key| {
                    if (key.matches('q', .{}) or key.matches('c', .{ .ctrl = true })) {
                        return;
                    }
                    app_state.handleKey(key);
                    needs_refresh = true;
                },
                .winsize => |ws| {
                    try vx.resize(allocator, tty.writer(), ws);
                    needs_refresh = true;
                },
                else => {},
            }
        }

        if (app_state.checkForUpdates(frame)) {
            needs_refresh = true;
        }

        if (needs_refresh) {
            vx.queueRefresh();
        }

        const win = vx.window();
        win.clear();
        app_state.render(win);
        try vx.render(tty.writer());

        std.Thread.sleep(16 * std.time.ns_per_ms);
    }
}

fn printHelp() void {
    const help_text =
        \\mon - Orchestration Monitor
        \\
        \\A TUI for humans to monitor multi-agent orchestration in real-time.
        \\Provides a unified view across log events, box messages, and tix tickets.
        \\
        \\USAGE:
        \\    mon                         Start TUI in current directory
        \\    mon /path/to/session        Monitor specific session
        \\    mon --replay <path>         Replay historical session
        \\
        \\KEYBINDINGS:
        \\    j/Down      Move selection down
        \\    k/Up        Move selection up
        \\    g           Jump to top
        \\    G           Jump to bottom
        \\    Tab         Cycle views (All -> Events -> Messages -> Tasks)
        \\    f           Toggle follow mode
        \\    q           Quit
        \\
        \\OPTIONS:
        \\    -h, --help  Show this help message
        \\
    ;
    std.debug.print("{s}", .{help_text});
}
