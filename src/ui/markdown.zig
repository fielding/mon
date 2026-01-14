const std = @import("std");
const vaxis = @import("vaxis");

const theme = @import("theme.zig");

pub const Segment = vaxis.Cell.Segment;

pub const Style = struct {
    pub const normal: vaxis.Style = .{ .fg = theme.colors.message };
    pub const bold: vaxis.Style = .{ .fg = theme.colors.message, .bold = true };
    pub const italic: vaxis.Style = .{ .fg = theme.colors.message, .italic = true };
    pub const bold_italic: vaxis.Style = .{ .fg = theme.colors.message, .bold = true, .italic = true };
    pub const code: vaxis.Style = .{ .fg = theme.colors.active_tab, .bg = theme.colors.selected_bg };
    pub const header1: vaxis.Style = .{ .fg = theme.colors.active_tab, .bold = true };
    pub const header2: vaxis.Style = .{ .fg = theme.colors.message, .bold = true };
    pub const header3: vaxis.Style = .{ .fg = theme.colors.dim, .bold = true };
    pub const list_marker: vaxis.Style = .{ .fg = theme.colors.active_tab };
    pub const keyword_error: vaxis.Style = .{ .fg = theme.colors.error_item, .bold = true };
    pub const keyword_warning: vaxis.Style = .{ .fg = theme.colors.warning, .bold = true };
    pub const keyword_todo: vaxis.Style = .{ .fg = theme.colors.ticket, .bold = true };
    pub const mention: vaxis.Style = .{ .fg = theme.colors.active_tab };
};

pub fn render(win: vaxis.Window, text: []const u8, start_row: u16) u16 {
    return renderWithOffset(win, text, start_row, 0);
}

pub fn renderWithOffset(win: vaxis.Window, text: []const u8, start_row: u16, skip_rows: u16) u16 {
    var virtual_row: u16 = 0;
    var actual_row = start_row;
    var lines = std.mem.splitScalar(u8, text, '\n');

    while (lines.next()) |line| {
        if (actual_row >= win.height) break;

        const line_rows = calculateLineRows(win.width, line);

        if (virtual_row + line_rows > skip_rows) {
            const skip_in_line = if (virtual_row < skip_rows) skip_rows - virtual_row else 0;
            actual_row = renderLineWithOffset(win, line, actual_row, skip_in_line);
        }

        virtual_row += line_rows;
    }

    return actual_row;
}

fn calculateLineRows(width: u16, line: []const u8) u16 {
    if (line.len == 0) return 1;
    if (width == 0) return 1;
    return @max(1, @as(u16, @intCast((line.len + width - 1) / width)));
}

fn renderLineWithOffset(win: vaxis.Window, line: []const u8, row: u16, skip_rows: u16) u16 {
    _ = skip_rows;
    return renderLine(win, line, row);
}

fn renderLine(win: vaxis.Window, line: []const u8, row: u16) u16 {
    if (line.len == 0) {
        return row + 1;
    }

    if (std.mem.startsWith(u8, line, "### ")) {
        _ = win.printSegment(.{ .text = line[4..], .style = Style.header3 }, .{ .row_offset = row, .col_offset = 0 });
        return row + 1;
    }
    if (std.mem.startsWith(u8, line, "## ")) {
        _ = win.printSegment(.{ .text = line[3..], .style = Style.header2 }, .{ .row_offset = row, .col_offset = 0 });
        return row + 1;
    }
    if (std.mem.startsWith(u8, line, "# ")) {
        _ = win.printSegment(.{ .text = line[2..], .style = Style.header1 }, .{ .row_offset = row, .col_offset = 0 });
        return row + 1;
    }

    const trimmed = std.mem.trimLeft(u8, line, " ");
    const indent = line.len - trimmed.len;

    if (trimmed.len > 2 and (trimmed[0] == '-' or trimmed[0] == '*' or trimmed[0] == '+') and trimmed[1] == ' ') {
        var col: u16 = @intCast(indent);
        _ = win.printSegment(.{ .text = "• ", .style = Style.list_marker }, .{ .row_offset = row, .col_offset = col });
        col += 2;
        return renderInlineFormatted(win, trimmed[2..], row, col);
    }

    if (trimmed.len > 2) {
        var num_end: usize = 0;
        while (num_end < trimmed.len and trimmed[num_end] >= '0' and trimmed[num_end] <= '9') : (num_end += 1) {}
        if (num_end > 0 and num_end < trimmed.len and trimmed[num_end] == '.' and num_end + 1 < trimmed.len and trimmed[num_end + 1] == ' ') {
            var col: u16 = @intCast(indent);
            _ = win.printSegment(.{ .text = trimmed[0 .. num_end + 1], .style = Style.list_marker }, .{ .row_offset = row, .col_offset = col });
            col += @intCast(num_end + 2);
            return renderInlineFormatted(win, trimmed[num_end + 2 ..], row, col);
        }
    }

    return renderInlineFormatted(win, line, row, 0);
}

fn renderInlineFormatted(win: vaxis.Window, text: []const u8, start_row: u16, start_col: u16) u16 {
    var col = start_col;
    var row = start_row;
    var i: usize = 0;

    while (i < text.len) {
        if (row >= win.height) {
            return row;
        }

        if (col >= win.width) {
            row += 1;
            col = 0;
            continue;
        }

        const remaining_width = win.width - col;
        var matched = false;

        if (text[i] == '`') {
            if (findClosing(text, i + 1, '`')) |end| {
                const code_text = text[i + 1 .. end];
                const print_len = @min(code_text.len, remaining_width);
                _ = win.printSegment(.{ .text = code_text[0..print_len], .style = Style.code }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(print_len);
                i = end + 1;
                matched = true;
            }
        }

        if (!matched and i + 1 < text.len and text[i] == '*' and text[i + 1] == '*') {
            if (findDoubleClosing(text, i + 2, '*')) |end| {
                const bold_text = text[i + 2 .. end];
                const print_len = @min(bold_text.len, remaining_width);
                _ = win.printSegment(.{ .text = bold_text[0..print_len], .style = Style.bold }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(print_len);
                i = end + 2;
                matched = true;
            }
        }

        if (!matched and text[i] == '*' and i + 1 < text.len and text[i + 1] != '*') {
            if (findClosing(text, i + 1, '*')) |end| {
                const italic_text = text[i + 1 .. end];
                const print_len = @min(italic_text.len, remaining_width);
                _ = win.printSegment(.{ .text = italic_text[0..print_len], .style = Style.italic }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(print_len);
                i = end + 1;
                matched = true;
            }
        }

        if (!matched) {
            if (checkKeyword(text, i, "ERROR")) |len| {
                _ = win.printSegment(.{ .text = "ERROR", .style = Style.keyword_error }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(len);
                i += len;
                matched = true;
            } else if (checkKeyword(text, i, "WARNING")) |len| {
                _ = win.printSegment(.{ .text = "WARNING", .style = Style.keyword_warning }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(len);
                i += len;
                matched = true;
            } else if (checkKeyword(text, i, "WARN")) |len| {
                _ = win.printSegment(.{ .text = "WARN", .style = Style.keyword_warning }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(len);
                i += len;
                matched = true;
            } else if (checkKeyword(text, i, "TODO")) |len| {
                _ = win.printSegment(.{ .text = "TODO", .style = Style.keyword_todo }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(len);
                i += len;
                matched = true;
            } else if (checkKeyword(text, i, "FIXME")) |len| {
                _ = win.printSegment(.{ .text = "FIXME", .style = Style.keyword_todo }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(len);
                i += len;
                matched = true;
            }
        }

        if (!matched and text[i] == '@') {
            const mention_end = findMentionEnd(text, i + 1);
            if (mention_end > i + 1) {
                const mention = text[i..mention_end];
                const print_len = @min(mention.len, remaining_width);
                _ = win.printSegment(.{ .text = mention[0..print_len], .style = Style.mention }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(print_len);
                i = mention_end;
                matched = true;
            }
        }

        if (!matched) {
            const start = i;
            var chars_to_print: usize = 0;
            while (i < text.len and chars_to_print < remaining_width) {
                const c = text[i];
                if (c == '`' or c == '*' or c == '@') break;
                if ((c == 'E' or c == 'W' or c == 'T' or c == 'F') and
                    (checkKeyword(text, i, "ERROR") != null or
                    checkKeyword(text, i, "WARNING") != null or
                    checkKeyword(text, i, "WARN") != null or
                    checkKeyword(text, i, "TODO") != null or
                    checkKeyword(text, i, "FIXME") != null))
                {
                    break;
                }
                i += 1;
                chars_to_print += 1;
            }

            if (i == start) {
                i += 1;
                chars_to_print = 1;
            }

            const segment = text[start..i];
            if (segment.len > 0) {
                const print_len = @min(segment.len, remaining_width);
                _ = win.printSegment(.{ .text = segment[0..print_len], .style = Style.normal }, .{ .row_offset = row, .col_offset = col });
                col += @intCast(print_len);
            }
        }
    }

    return row + 1;
}

fn findClosing(text: []const u8, start: usize, char: u8) ?usize {
    var i = start;
    while (i < text.len) : (i += 1) {
        if (text[i] == char) {
            return i;
        }
    }
    return null;
}

fn findDoubleClosing(text: []const u8, start: usize, char: u8) ?usize {
    var i = start;
    while (i + 1 < text.len) : (i += 1) {
        if (text[i] == char and text[i + 1] == char) {
            return i;
        }
    }
    return null;
}

fn checkKeyword(text: []const u8, pos: usize, keyword: []const u8) ?usize {
    if (pos + keyword.len > text.len) return null;

    if (pos > 0 and std.ascii.isAlphabetic(text[pos - 1])) return null;

    if (!std.mem.eql(u8, text[pos .. pos + keyword.len], keyword)) return null;

    if (pos + keyword.len < text.len and std.ascii.isAlphabetic(text[pos + keyword.len])) return null;

    return keyword.len;
}

fn findMentionEnd(text: []const u8, start: usize) usize {
    var i = start;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (!std.ascii.isAlphanumeric(c) and c != '_' and c != '-') {
            break;
        }
    }
    return i;
}

fn findNextSpecial(text: []const u8, start: usize) usize {
    var i = start;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (c == '`' or c == '*' or c == '@') {
            return i;
        }
        if (c == 'E' or c == 'W' or c == 'T' or c == 'F') {
            if (checkKeyword(text, i, "ERROR") != null or
                checkKeyword(text, i, "WARNING") != null or
                checkKeyword(text, i, "WARN") != null or
                checkKeyword(text, i, "TODO") != null or
                checkKeyword(text, i, "FIXME") != null)
            {
                return i;
            }
        }
    }
    return text.len;
}
