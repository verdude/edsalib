const std = @import("std");
const c = @cImport({
    @cInclude("SDL2/SDL.h");
});

fn setDrawColor(renderer: *c.SDL_Renderer, r: u8, g: u8, b: u8, a: u8) void {
    _ = c.SDL_SetRenderDrawColor(renderer, r, g, b, a);
}

fn fillRect(renderer: *c.SDL_Renderer, rect: c.SDL_Rect) void {
    _ = c.SDL_RenderFillRect(renderer, &rect);
}

fn drawRect(renderer: *c.SDL_Renderer, rect: c.SDL_Rect) void {
    _ = c.SDL_RenderDrawRect(renderer, &rect);
}

const DigitFont = struct {
    // 3x5 pixel digits, rows hold 3-bit masks (LSB on the right)
    pub const width: i32 = 3;
    pub const height: i32 = 5;
    pub const rows: [10][height]u8 = .{
        // 0
        .{ 0b111, 0b101, 0b101, 0b101, 0b111 },
        // 1
        .{ 0b010, 0b110, 0b010, 0b010, 0b111 },
        // 2
        .{ 0b111, 0b001, 0b111, 0b100, 0b111 },
        // 3
        .{ 0b111, 0b001, 0b111, 0b001, 0b111 },
        // 4
        .{ 0b101, 0b101, 0b111, 0b001, 0b001 },
        // 5
        .{ 0b111, 0b100, 0b111, 0b001, 0b111 },
        // 6
        .{ 0b111, 0b100, 0b111, 0b101, 0b111 },
        // 7
        .{ 0b111, 0b001, 0b001, 0b001, 0b001 },
        // 8
        .{ 0b111, 0b101, 0b111, 0b101, 0b111 },
        // 9
        .{ 0b111, 0b101, 0b111, 0b001, 0b111 },
    };
};

fn drawDigit(renderer: *c.SDL_Renderer, x: i32, y: i32, scale: i32, digit: u8) void {
    if (digit > 9) return;
    var row: i32 = 0;
    while (row < DigitFont.height) : (row += 1) {
        const mask = DigitFont.rows[digit][@as(usize, @intCast(row))];
        var col: i32 = 0;
        while (col < DigitFont.width) : (col += 1) {
            const bit_index: u3 = @intCast(DigitFont.width - 1 - col);
            const on: bool = ((mask >> bit_index) & 1) == 1;
            if (on) {
                const rect = c.SDL_Rect{ .x = x + col * scale, .y = y + row * scale, .w = scale, .h = scale };
                fillRect(renderer, rect);
            }
        }
    }
}

fn drawNumber(renderer: *c.SDL_Renderer, value: u32, center_x: i32, center_y: i32, max_w: i32, max_h: i32) void {
    // Convert number to string (reversed)
    var buf: [16]u8 = undefined;
    var len: usize = 0;
    var n = value;
    if (n == 0) {
        buf[0] = '0';
        len = 1;
    } else {
        while (n > 0 and len < buf.len) : (n /= 10) {
            const d: u8 = @intCast(n % 10);
            buf[len] = '0' + d;
            len += 1;
        }
    }
    // Determine scale to fit in max_w x max_h
    const glyph_w = DigitFont.width;
    const glyph_h = DigitFont.height;
    const glyph_spacing = 1; // 1 px gap between digits (before scaling)
    const len_i32: i32 = @intCast(len);
    const total_glyphs_w = len_i32 * glyph_w + (len_i32 - 1) * glyph_spacing;
    const scale_w: i32 = if (total_glyphs_w > 0) @max(1, @divTrunc(max_w, total_glyphs_w)) else 1;
    const scale_h: i32 = @max(1, @divTrunc(max_h, glyph_h));
    var scale: i32 = scale_w;
    if (scale_h < scale) scale = scale_h;
    if (scale < 1) scale = 1;

    const render_w = total_glyphs_w * scale;
    const render_h = glyph_h * scale;
    var start_x: i32 = center_x - @divTrunc(render_w, 2);
    const start_y: i32 = center_y - @divTrunc(render_h, 2);

    // Draw digits in correct order
    var i: isize = @as(isize, @intCast(len)) - 1;
    while (i >= 0) : (i -= 1) {
        const ch = buf[@intCast(i)];
        const d: u8 = ch - '0';
        drawDigit(renderer, start_x, start_y, scale, d);
        start_x += (glyph_w + glyph_spacing) * scale;
    }
}

fn pointInRect(x: i32, y: i32, r: c.SDL_Rect) bool {
    return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h;
}

pub fn main() !void {
    if (c.SDL_Init(c.SDL_INIT_VIDEO) != 0) return error.SDLInitFailed;
    defer c.SDL_Quit();

    const window = c.SDL_CreateWindow(
        "Counting",
        c.SDL_WINDOWPOS_CENTERED,
        c.SDL_WINDOWPOS_CENTERED,
        640,
        480,
        c.SDL_WINDOW_SHOWN,
    );
    if (window == null) return error.SDLWindowFailed;
    defer c.SDL_DestroyWindow(window);

    const renderer = c.SDL_CreateRenderer(window, -1, c.SDL_RENDERER_ACCELERATED | c.SDL_RENDERER_PRESENTVSYNC);
    if (renderer == null) return error.SDLRendererFailed;
    defer c.SDL_DestroyRenderer(renderer);

    const win: *c.SDL_Window = window.?;
    const ren: *c.SDL_Renderer = renderer.?;

    var running = true;
    var counters: [4]u32 = .{ 0, 0, 0, 0 };

    while (running) {
        var event: c.SDL_Event = undefined;
        while (c.SDL_PollEvent(&event) != 0) {
            switch (event.type) {
                c.SDL_QUIT => running = false,
                c.SDL_KEYDOWN => {
                    if (event.key.keysym.sym == c.SDLK_ESCAPE) running = false;
                },
                c.SDL_MOUSEBUTTONDOWN => {
                    if (event.button.button == c.SDL_BUTTON_LEFT) {
                        var win_w: c_int = 0;
                        var win_h: c_int = 0;
                        c.SDL_GetWindowSize(win, &win_w, &win_h);

                        const margin: c_int = 20;
                        const spacing: c_int = 20;
                        const cell_w: c_int = @divTrunc(win_w - margin * 2 - spacing, 2);
                        const cell_h: c_int = @divTrunc(win_h - margin * 2 - spacing, 2);
                        const r0 = c.SDL_Rect{ .x = margin, .y = margin, .w = cell_w, .h = cell_h };
                        const r1 = c.SDL_Rect{ .x = margin + cell_w + spacing, .y = margin, .w = cell_w, .h = cell_h };
                        const r2 = c.SDL_Rect{ .x = margin, .y = margin + cell_h + spacing, .w = cell_w, .h = cell_h };
                        const r3 = c.SDL_Rect{ .x = margin + cell_w + spacing, .y = margin + cell_h + spacing, .w = cell_w, .h = cell_h };

                        const mx: i32 = event.button.x;
                        const my: i32 = event.button.y;
                        if (pointInRect(mx, my, r0)) {
                            counters[0] += 1;
                        } else if (pointInRect(mx, my, r1)) {
                            counters[1] += 1;
                        } else if (pointInRect(mx, my, r2)) {
                            counters[2] += 1;
                        } else if (pointInRect(mx, my, r3)) {
                            counters[3] += 1;
                        }
                    } else if (event.button.button == c.SDL_BUTTON_RIGHT) {
                        var win_w: c_int = 0;
                        var win_h: c_int = 0;
                        c.SDL_GetWindowSize(win, &win_w, &win_h);

                        const margin: c_int = 20;
                        const spacing: c_int = 20;
                        const cell_w: c_int = @divTrunc(win_w - margin * 2 - spacing, 2);
                        const cell_h: c_int = @divTrunc(win_h - margin * 2 - spacing, 2);
                        const r0 = c.SDL_Rect{ .x = margin, .y = margin, .w = cell_w, .h = cell_h };
                        const r1 = c.SDL_Rect{ .x = margin + cell_w + spacing, .y = margin, .w = cell_w, .h = cell_h };
                        const r2 = c.SDL_Rect{ .x = margin, .y = margin + cell_h + spacing, .w = cell_w, .h = cell_h };
                        const r3 = c.SDL_Rect{ .x = margin + cell_w + spacing, .y = margin + cell_h + spacing, .w = cell_w, .h = cell_h };

                        const mx: i32 = event.button.x;
                        const my: i32 = event.button.y;
                        if (pointInRect(mx, my, r0)) {
                            if (counters[0] > 0) counters[0] -= 1;
                        } else if (pointInRect(mx, my, r1)) {
                            if (counters[1] > 0) counters[1] -= 1;
                        } else if (pointInRect(mx, my, r2)) {
                            if (counters[2] > 0) counters[2] -= 1;
                        } else if (pointInRect(mx, my, r3)) {
                            if (counters[3] > 0) counters[3] -= 1;
                        }
                    }
                },
                else => {},
            }
        }

        // Render
        setDrawColor(ren, 0x22, 0x22, 0x28, 0xFF);
        _ = c.SDL_RenderClear(ren);

        var win_w2: c_int = 0;
        var win_h2: c_int = 0;
        c.SDL_GetWindowSize(win, &win_w2, &win_h2);
        const margin2: c_int = 20;
        const spacing2: c_int = 20;
        const cw: c_int = @divTrunc(win_w2 - margin2 * 2 - spacing2, 2);
        const ch: c_int = @divTrunc(win_h2 - margin2 * 2 - spacing2, 2);
        const buttons = [_]c.SDL_Rect{
            .{ .x = margin2, .y = margin2, .w = cw, .h = ch },
            .{ .x = margin2 + cw + spacing2, .y = margin2, .w = cw, .h = ch },
            .{ .x = margin2, .y = margin2 + ch + spacing2, .w = cw, .h = ch },
            .{ .x = margin2 + cw + spacing2, .y = margin2 + ch + spacing2, .w = cw, .h = ch },
        };

        // Draw buttons
        var bi: usize = 0;
        while (bi < buttons.len) : (bi += 1) {
            const r = buttons[bi];
            // Fill
            const shade: u8 = switch (bi) {
                0 => 0xE8,
                1 => 0xD8,
                2 => 0xC8,
                else => 0xB8,
            };
            setDrawColor(ren, shade, shade, shade, 0xFF);
            fillRect(ren, r);
            // Border
            setDrawColor(ren, 0x20, 0x20, 0x20, 0xFF);
            drawRect(ren, r);

            // Text (count), centered
            setDrawColor(ren, 0x00, 0x00, 0x00, 0xFF);
            const cx: i32 = r.x + @divTrunc(r.w, 2);
            const cy: i32 = r.y + @divTrunc(r.h, 2);
            // Leave padding inside button for text
            const pad_w: i32 = @max(4, @divTrunc(r.w, 10));
            const pad_h: i32 = @max(4, @divTrunc(r.h, 10));
            drawNumber(ren, counters[bi], cx, cy, r.w - pad_w * 2, r.h - pad_h * 2);
        }

        c.SDL_RenderPresent(ren);
    }
}
