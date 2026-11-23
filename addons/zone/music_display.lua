-- The music popup in Corner Chip and Liner Notes, and the music line: drawn apart from the banner.
--
-- Corner Chip: a small dark card with a thin gold edge, a gold disc with a note at its left, the
-- song's title over its composer and release. It slides in from the nearer edge of the screen,
-- holds and fades.
-- Liner Notes: no card. NOW PLAYING in small spaced capitals, a thin rule drawn across, the title,
-- the composer and the release and year, the lines fading in one after another, as a film's credits.
-- The music line: always on, as the location line is. A dark pill, five small gold bars that move,
-- the title and its composer and year; as the song changes the words cross over.
--
-- The popup is placed by its corner nearest the edge of the screen (d.musicPosition): on the right
-- half of the screen that is its right edge, and Liner Notes lines up on the right; on the lower half
-- its bottom edge. While the settings are open and Lock Popup is off it can be dragged.
local imgui = require('imgui');
local bit = require('bit');
local style = require('winxi.style');
local window = require('winxi.window');
local text = require('winxi.text');
local layout = require('banner_layout');
local organize = require('winxi.organize');

local M = { place_line = true };
-- The windows' names, for organizing (wxi's Organize) as well
M.POPUP_WINDOW, M.LINE_WINDOW = '##zone_music_popup', '##zone_music_line';
local tracked = { 0, 0 }; -- where organize notes the popup's drag window: its place is still the corner

-- The mockups' colours: the card and pill, the gold, the dim second line.
local colors = { card = { .055, .07, .094, .86 }, pill = { .055, .07, .094, .8 }, border = { .79, .66, .38, 1 },
    disc = { .79, .66, .38, 1 }, glyph = { .078, .094, .122, 1 }, bars = { .89, .76, .48, 1 },
    dim = { .78, .76, .70, 1 }, liner = { .95, .86, .64, 1 } };

local function clamp(t) return t < 0 and 0 or (t > 1 and 1 or t); end
local function out_cubic(t) t = 1 - clamp(t); return 1 - t * t * t; end
local function round(n) return math.floor(n + .5); end

local scratch = { 0, 0, 0, 0 };
local function packed(color, alpha)
    scratch[1], scratch[2], scratch[3], scratch[4] = color[1], color[2], color[3], (color[4] or 1) * alpha;
    return imgui.GetColorU32(scratch);
end
local p1, p2, p3 = { 0, 0 }, { 0, 0 }, { 0, 0 };
local function at(p, x, y) p[1], p[2] = x, y; return p; end

-- Words' width and height in a font at a size, measured once; a size's words are let go past 64.
local default_font = {};
local measured = setmetatable({}, { __mode = 'k' });
local function measure(font, size, words)
    local by_font = measured[font or default_font];
    if not by_font then by_font = {}; measured[font or default_font] = by_font; end
    local by_size = by_font[size];
    if not by_size or by_size.count >= 64 then by_size = { count = 0 }; by_font[size] = by_size; end
    local m = by_size[words];
    if not m then
        imgui.PushFont(font, size);
        local w, h = imgui.CalcTextSize(words);
        imgui.PopFont();
        m = { w, h };
        by_size[words], by_size.count = m, by_size.count + 1;
    end
    return m[1], m[2];
end

-- Outlined words in a font at a size, at a fraction of the fade.
local function words_at(list, c, font, size, words, x, y, color, alpha)
    if alpha <= .01 or words == '' then return; end
    imgui.PushFont(font, size);
    text.Packed(list, x, y, packed(color, alpha), words, c.edge, packed(c.outline, alpha));
    imgui.PopFont();
end

-- Each song's other lines, made once for each: 'Composer  ·  Year' for the music line and
-- 'Release  ·  Year' for Liner Notes.
local lines_of = setmetatable({}, { __mode = 'k' });
local function joined(a, b) return (a and b) and (a .. '  ·  ' .. b) or (a or b or ''); end
local function song_lines(song)
    local l = lines_of[song];
    if not l then
        local year = song.year and tostring(song.year) or nil;
        l = { line = joined(song.composer, year), release = joined(song.release, year), composer = song.composer or '' };
        lines_of[song] = l;
    end
    return l;
end

-- NOW PLAYING, a letter at a time with room between them.
local LABEL = { 'N', 'O', 'W', ' ', 'P', 'L', 'A', 'Y', 'I', 'N', 'G' };
local function label_width(font, size, gap)
    local w = 0;
    for i = 1, #LABEL do w = w + measure(font, size, LABEL[i]); end
    return w + gap * (#LABEL - 1);
end
local function label_at(list, c, font, size, gap, x, y, color, alpha)
    if alpha <= .01 then return; end
    imgui.PushFont(font, size);
    local fill, dark = packed(color, alpha), packed(c.outline, alpha);
    for i = 1, #LABEL do
        local ch = LABEL[i];
        if ch ~= ' ' then text.Packed(list, x, y, fill, ch, c.edge, dark); end
        x = x + measure(font, size, ch) + gap;
    end
    imgui.PopFont();
end

-- The note on the chip's disc: two heads, their stems and the beam joining them, in a 24 unit square.
local function note(list, cx, cy, s, color)
    local u = s / 24;
    local x0, y0 = cx - 12 * u, cy - 12 * u;
    local thick = math.max(1, 2.4 * u);
    list:AddLine(at(p1, x0 + 9 * u, y0 + 18 * u), at(p2, x0 + 9 * u, y0 + 5 * u), color, thick);
    list:AddLine(at(p1, x0 + 9 * u, y0 + 5 * u), at(p2, x0 + 20 * u, y0 + 3 * u), color, thick * 1.3);
    list:AddLine(at(p1, x0 + 20 * u, y0 + 3 * u), at(p2, x0 + 20 * u, y0 + 16 * u), color, thick);
    list:AddCircleFilled(at(p1, x0 + 6 * u, y0 + 18 * u), 3.4 * u, color, 12);
    list:AddCircleFilled(at(p1, x0 + 17 * u, y0 + 16 * u), 3.4 * u, color, 12);
end

-- The popup's measurements, worked out again only when the song, the style, the size or a font changes.
local box = { w = 0, h = 0 };
local function chip_box(c, song)
    local k = c.size / 16;
    local ts, ds = round(17 * k), round(12 * k);
    local tw, th = measure(c.title_font, ts, song.title);
    local dw, dh = 0, 0;
    if song.details ~= '' then dw, dh = measure(c.font, ds, song.details); end
    local disc = 34 * k;
    local block = th + (dh > 0 and (2 * k + dh) or 0);
    box.k, box.ts, box.ds, box.tw, box.th, box.dw, box.dh, box.disc, box.block = k, ts, ds, tw, th, dw, dh, disc, block;
    box.w = 12 * k + disc + 12 * k + math.max(tw, dw) + 16 * k + c.edge * 2;
    box.h = 10 * k * 2 + math.max(disc, block + c.edge * 2);
end
local function liner_box(c, song)
    local k = c.size / 16;
    local l = song_lines(song);
    local ls, ts, cs, rs = round(11 * k), round(34 * k), round(18 * k), round(12 * k);
    local gap = 3 * k;
    local lw, lh = label_width(c.font, ls, gap), select(2, measure(c.font, ls, 'N'));
    local tw, th = measure(c.title_font, ts, song.title);
    local cw, ch = 0, 0;
    if l.composer ~= '' then cw, ch = measure(c.font, cs, l.composer); end
    local rw, rh = 0, 0;
    if l.release ~= '' then rw, rh = measure(c.font, rs, l.release); end
    local space = 4 * k;
    box.k, box.ls, box.ts, box.cs, box.rs, box.gap = k, ls, ts, cs, rs, gap;
    box.lw, box.lh, box.tw, box.th, box.cw, box.ch, box.rw, box.rh = lw, lh, tw, th, cw, ch, rw, rh;
    box.space = space;
    box.w = math.max(lw, tw, cw, rw) + c.edge * 2;
    box.h = lh + space + 1 + space + th + (ch > 0 and (space + ch) or 0) + (rh > 0 and (space + rh) or 0) + c.edge * 2;
end
local made = {};
local function measure_box(c, song)
    if made.song ~= song or made.style ~= c.style or made.size ~= c.size or made.font ~= c.font
        or made.title_font ~= c.title_font or made.edge ~= c.edge then
        made.song, made.style, made.size, made.font, made.title_font, made.edge = song, c.style, c.size, c.font, c.title_font, c.edge;
        if c.style == 'liner' then liner_box(c, song); else chip_box(c, song); end
    end
end

local function chip(list, c, song, x0, y0, right, age, alpha)
    local b, k = box, box.k;
    -- In from the nearer edge, whole, then held.
    local slide = out_cubic(age / .6);
    local from = right and c.screen_w or -b.w;
    local x = from + (x0 - from) * slide;
    local x1, y1 = x + b.w, y0 + b.h;
    list:AddRectFilled(at(p1, x, y0), at(p2, x1, y1), packed(colors.card, alpha), 6 * k);
    list:AddRect(at(p1, x, y0), at(p2, x1, y1), packed(colors.border, alpha), 6 * k, 0, 1);
    local r = b.disc / 2;
    local cx, cy = x + 12 * k + r, y0 + b.h / 2;
    list:AddCircleFilled(at(p1, cx, cy), r, packed(colors.disc, alpha), 24);
    note(list, cx, cy, 18 * k, packed(colors.glyph, alpha));
    local tx = cx + r + 12 * k + c.edge;
    local ty = y0 + (b.h - b.block) / 2;
    words_at(list, c, c.title_font, b.ts, song.title, tx, ty, c.text_color, alpha);
    if b.dh > 0 then words_at(list, c, c.font, b.ds, song.details, tx, ty + b.th + 2 * k, colors.dim, alpha); end
end

-- One line after another: each fades in over .5 s, a quarter second after the one before.
local function step(alpha, age, i) return alpha * out_cubic((age - .25 * i) / .5); end
local function liner(list, c, song, x0, y0, right, age, alpha)
    local b = box;
    local l = song_lines(song);
    local x1 = x0 + b.w - c.edge;
    x0 = x0 + c.edge;
    local y = y0 + c.edge;
    label_at(list, c, c.font, b.ls, b.gap, right and (x1 - b.lw) or x0, y, colors.liner, step(alpha, age, 0));
    y = y + b.lh + b.space;
    -- The rule draws across from the side the lines line up on.
    local drawn = (b.w - c.edge * 2) * out_cubic((age - .15) / .7);
    if drawn > .5 and alpha > .01 then
        local outline = packed(c.outline, alpha * .6);
        local from, to = right and (x1 - drawn) or x0, right and x1 or (x0 + drawn);
        list:AddRectFilled(at(p1, from - 1, y - 1), at(p2, to + 1, y + 2), outline);
        list:AddRectFilled(at(p1, from, y), at(p2, to, y + 1), packed(colors.liner, alpha));
    end
    y = y + 1 + b.space;
    words_at(list, c, c.title_font, b.ts, song.title, right and (x1 - b.tw) or x0, y + 4 * b.k * (1 - out_cubic((age - .5) / .5)), c.text_color, step(alpha, age, 2));
    y = y + b.th;
    if b.ch > 0 then
        y = y + b.space;
        words_at(list, c, c.font, b.cs, l.composer, right and (x1 - b.cw) or x0, y, c.text_color, step(alpha, age, 3));
        y = y + b.ch;
    end
    if b.rh > 0 then
        y = y + b.space;
        words_at(list, c, c.font, b.rs, l.release, right and (x1 - b.rw) or x0, y, c.text_color, step(alpha, age, 4));
    end
end

-- The window that lets the popup be dragged while the settings are open: as big as the popup at rest,
-- with nothing in it. Held by the mouse it is let move, and where it is taken back as the corner.
local drag = { open = { true }, grabbed = false, moved = false, w = 0, h = 0 };
local drag_options = { alpha = 1, background = { 0, 0, 0, 0 }, padding = 0, shadow = false };
local room, at_pos = { 0, 0 }, { 0, 0 };
local function drag_body()
    organize.Label(M.POPUP_WINDOW);
    room[1], room[2] = drag.w, drag.h;
    imgui.Dummy(room);
    organize.Track(M.POPUP_WINDOW, tracked);
    drag.grabbed = imgui.IsMouseDown(0) and (drag.grabbed or imgui.IsWindowHovered()) and true or false;
    if drag.grabbed then
        local wx, wy = imgui.GetWindowPos();
        local right = wx + drag.w / 2 > drag.screen_w / 2;
        local bottom = wy + drag.h / 2 > drag.screen_h / 2;
        local position = drag.position;
        local x, y = round(right and wx + drag.w or wx), round(bottom and wy + drag.h or wy);
        if position[1] ~= x or position[2] ~= y then position[1], position[2], drag.moved = x, y, true; end
    end
end

-- Whether the popup was dragged since last asked: its place is to be saved.
function M.take_moved()
    local moved = drag.moved;
    drag.moved = false;
    return moved;
end

-- c: the context presentation.lua fills (d, style, size, fonts, colours, edge, screen), popup: the
-- one popup's song and timing, now, preview: kept up while configuring.
function M.popup(c, popup, now, preview)
    local d = c.d;
    local up = popup.started_at ~= nil and popup.visible_until > now;
    if not up and not (preview and c.song) then drag.grabbed = false; return false; end
    local song = up and popup.song or c.song;
    -- A preview is shown as the popup ends; one up plays as it plays.
    local age = up and (now - popup.started_at) or 1000;
    local alpha = up and layout.alpha(popup.started_at, now, popup.timing) or 1;
    if preview and up and age > popup.timing.hold[1] then alpha = 1; end
    measure_box(c, song);
    local position = d.musicPosition;
    local right, bottom = position[1] > c.screen_w / 2, position[2] > c.screen_h / 2;
    local x0, y0 = right and (position[1] - box.w) or position[1], bottom and (position[2] - box.h) or position[2];
    -- dragged while the settings are open and Lock Popup is off, or while organizing
    if (c.configuring and not d.musicLocked[1]) or c.organizing then
        drag.w, drag.h, drag.position, drag.screen_w, drag.screen_h = box.w, box.h, position, c.screen_w, c.screen_h;
        if not drag.grabbed then
            at_pos[1], at_pos[2] = x0, y0;
            imgui.SetNextWindowPos(at_pos, ImGuiCond_Always);
        end
        local flags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoBackground,
            ImGuiWindowFlags_NoFocusOnAppearing);
        window.Plain(M.POPUP_WINDOW, drag.open, flags, drag_body, drag_options);
    else
        drag.grabbed = false;
    end
    if alpha <= .01 then return false; end
    local list = imgui.GetBackgroundDrawList();
    if c.style == 'liner' then liner(list, c, song, x0, y0, right, age, alpha); else chip(list, c, song, x0, y0, right, age, alpha); end
    return true;
end

-- The music line. The song it names now and the one before it, with when it changed: the words
-- cross over for .5 s.
local line = { song = nil, before = nil, since = -10, open = { true } };
local line_options = { alpha = 1, background = { 0, 0, 0, 0 }, padding = 0, shadow = false };
local SPEEDS = { 5.1, 7.3, 4.2, 6.6, 8.0 };
local PHASES = { 0, 1.7, 3.1, .6, 2.4 };
local function line_words_width(c, song, size, small)
    local tw = measure(c.font, size, song.title);
    local words = song_lines(song).line;
    local dw = words ~= '' and (size * .6 + measure(c.font, small, words)) or 0;
    return tw + dw;
end
local function line_words(list, c, song, x, y, size, small, alpha, rise)
    local tw, th = measure(c.font, size, song.title);
    y = y + rise;
    words_at(list, c, c.font, size, song.title, x, y, c.text_color, alpha);
    local words = song_lines(song).line;
    if words ~= '' then
        local _, dh = measure(c.font, small, words);
        words_at(list, c, c.font, small, words, x + tw + size * .6, y + (th - dh) / 2, colors.dim, alpha);
    end
end
local function line_body()
    organize.Label(M.LINE_WINDOW);
    local c = line.c;
    local d, now = c.d, c.now;
    local list = imgui.GetWindowDrawList();
    local x, y = imgui.GetCursorScreenPos();
    local size = d.musicLineSize[1];
    local small = round(size * .92);
    local k = size / 13;
    local t = clamp((now - line.since) / .5);
    local eased = out_cubic(t);
    local w_now = line_words_width(c, line.song, size, small);
    local w_words = w_now;
    if line.before and t < 1 then
        local w_before = line_words_width(c, line.before, size, small);
        w_words = w_before + (w_now - w_before) * eased;
    end
    local _, th = measure(c.font, size, line.song.title);
    local pad_x, pad_y = 12 * k, 5 * k;
    local bars_w, bars_h = 5 * 3 * k + 4 * 2 * k, 14 * k;
    local inner_h = math.max(th, bars_h) + c.edge * 2;
    local w = pad_x * 2 + bars_w + 10 * k + w_words + c.edge * 2;
    local h = pad_y * 2 + inner_h;
    list:AddRectFilled(at(p1, x, y), at(p2, x + w, y + h), packed(colors.pill, 1), h / 2);
    -- Five bars, rising and falling with the clock.
    local gold = packed(colors.bars, 1);
    local base = y + pad_y + (inner_h + bars_h) / 2;
    local bx = x + pad_x;
    for i = 1, 5 do
        local swing = .5 + .3 * math.sin(now * SPEEDS[i] + PHASES[i]) + .2 * math.sin(now * SPEEDS[6 - i] * .7 + i);
        local bh = bars_h * (.25 + .75 * clamp(swing));
        list:AddRectFilled(at(p1, bx, base - bh), at(p2, bx + 3 * k, base), gold);
        bx = bx + 5 * k;
    end
    local tx, ty = x + pad_x + bars_w + 10 * k + c.edge, y + pad_y + (inner_h - th) / 2;
    if line.before and t < 1 then
        line_words(list, c, line.before, tx, ty, size, small, 1 - eased, -size * .5 * eased);
    end
    line_words(list, c, line.song, tx, ty, size, small, (line.before and t < 1) and eased or 1, (line.before and t < 1) and size * .5 * (1 - eased) or 0);
    room[1], room[2] = w, h;
    imgui.Dummy(room);
    if c.organizing then
        -- where it is, kept as a drag keeps it, and noted for organizing
        organize.Track(M.LINE_WINDOW, d.musicLinePosition);
        d.musicLinePosition[1], d.musicLinePosition[2] = round(d.musicLinePosition[1]), round(d.musicLinePosition[2]);
    elseif not d.musicLineLocked[1] then
        -- Where it has been dragged to is kept, and saved with the other settings.
        local wx, wy = imgui.GetWindowPos();
        d.musicLinePosition[1], d.musicLinePosition[2] = round(wx), round(wy);
    end
end
local function line_window()
    imgui.PushFont(nil, line.c.d.musicLineSize[1]);
    local ok, err = pcall(line_body);
    imgui.PopFont();
    if not ok then error(err, 0); end
end

-- song: the song playing (a music.describe table), or nil: no line.
function M.line(c, song, now)
    local d = c.d;
    if not d.musicLine[1] or song == nil then return false; end
    if song ~= line.song then
        line.before, line.song, line.since = line.song, song, line.song and now or -10;
    end
    local locked = d.musicLineLocked[1] and not c.organizing;
    local flags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoBackground,
        ImGuiWindowFlags_NoFocusOnAppearing);
    line_options.locked, line_options.clickThrough = locked, locked;
    if c.organizing and not M.place_line then
        organize.Place(M.LINE_WINDOW, d.musicLinePosition);
    else
        imgui.SetNextWindowPos(d.musicLinePosition, (locked or M.place_line) and ImGuiCond_Always or ImGuiCond_FirstUseEver);
    end
    M.place_line = false;
    c.now = now;
    line.c = c;
    return window.Plain(M.LINE_WINDOW, line.open, flags, line_window, line_options);
end

return M;
