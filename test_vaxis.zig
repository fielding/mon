const std = @import("std");
const vaxis = @import("vaxis");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    std.debug.print("Initializing TTY...\n", .{});

    var tty_buf: [1024]u8 = undefined;
    var tty = try vaxis.Tty.init(&tty_buf);
    defer tty.deinit();

    std.debug.print("TTY initialized, fd={}\n", .{tty.fd});

    const winsize = try vaxis.Tty.getWinsize(tty.fd);
    std.debug.print("Window size: {}x{}\n", .{ winsize.cols, winsize.rows });

    var vx = try vaxis.init(allocator, .{});
    defer vx.deinit(allocator, tty.writer());

    std.debug.print("Vaxis initialized\n", .{});

    try vx.resize(allocator, tty.writer(), winsize);
    std.debug.print("Resized\n", .{});

    try vx.enterAltScreen(tty.writer());
    std.debug.print("Entered alt screen\n", .{});

    const win = vx.window();
    std.debug.print("Got window: {}x{}\n", .{ win.width, win.height });

    win.clear();

    // Draw a simple box
    var col: u16 = 0;
    while (col < 20) : (col += 1) {
        win.writeCell(col, 0, .{ .char = .{ .grapheme = "#", .width = 1 } });
        win.writeCell(col, 5, .{ .char = .{ .grapheme = "#", .width = 1 } });
    }
    var row: u16 = 0;
    while (row < 6) : (row += 1) {
        win.writeCell(0, row, .{ .char = .{ .grapheme = "#", .width = 1 } });
        win.writeCell(19, row, .{ .char = .{ .grapheme = "#", .width = 1 } });
    }

    // Write some text
    const msg = "Press any key...";
    for (msg, 0..) |c, i| {
        win.writeCell(@intCast(2 + i), 2, .{ .char = .{ .grapheme = &[_]u8{c}, .width = 1 } });
    }

    try vx.render(tty.writer());
    std.debug.print("Rendered\n", .{});

    // Wait for a key
    std.Thread.sleep(3 * std.time.ns_per_s);
}
