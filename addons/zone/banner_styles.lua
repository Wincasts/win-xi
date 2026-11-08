-- The banner's styles other than Classic Text: Title Card, Pennant, Kanji Watermark, Letter Reveal,
-- Classic Window, Elemental Weather, Kind Frames, Nation Seal, Atlas Cartouche, Edge Toast, and the
-- cel styles that match lens's anime look: Side Card, Episode Title and Ink Brush; and
-- Discovery, drawn in place of the sub-zone style the first time an area is come to.
--
--   styles.ids, styles.labels      the styles there are, Classic Text first, and their names
--   styles.valid(id)               whether id is one of them
--   styles.draw(id, list, c)       draws style id on an imgui draw list from c (presentation.lua
--                                  fills it): the words, fonts, sizes, colours, fade and how long
--                                  the banner has been up, which the entrances follow
--   styles.vertical(chars)         whether Japanese words can be written top to bottom here
--   styles.weather_element(id)     the element of a weather id and 1 or 2 for single or double weather
--   styles.elements                each element's colour
--   styles.backdrop(list, x0, y0, x1, y1, soft, alpha)   a soft shadow round a box, fading out over soft
--   styles.crystal(list, x, y, w, h, angle, color, alpha, outline)   an element's crystal, for the location line
--
-- Each is drawn straight onto the draw list, under every imgui window, and fades with the banner as
-- a whole; its entrance plays over the first second or two. Text has winxi.text's dark edge.
local imgui = require('imgui');
local text = require('winxi.text');

local M = {};

M.ids = { 'classic', 'titlecard', 'pennant', 'kanji', 'reveal', 'window', 'element', 'kind', 'seal', 'atlas', 'toast',
    'sidecard', 'episode', 'brush' };
M.labels = { classic = 'Classic Text', titlecard = 'Title Card', pennant = 'Pennant', kanji = 'Kanji Watermark',
    reveal = 'Letter Reveal', window = 'Classic Window', element = 'Elemental Weather', kind = 'Kind Frames',
    seal = 'Nation Seal', atlas = 'Atlas Cartouche', toast = 'Edge Toast', sidecard = 'Side Card',
    episode = 'Episode Title', brush = 'Ink Brush' };

function M.valid(id)
    return M.labels[id] ~= nil;
end

local function clamp(t) return t < 0 and 0 or (t > 1 and 1 or t); end
local function out_cubic(t) t = 1 - clamp(t); return 1 - t * t * t; end
local function out_back(t)
    t = clamp(t) - 1;
    return 1 + 2.2 * t * t * t + 1.2 * t * t;
end
-- out_back the other way round: a little back first, then away, faster and faster.
local function in_back(t)
    t = clamp(t);
    return 2.2 * t * t * t - 1.2 * t * t;
end
-- How far out a style that slid in has gone again (c.leaving 0 to 1 over the fade out): gone by 70% of it.
local function away(c) return in_back((c.leaving or 0) / .7); end

-- Colours, packed for the draw list: c's colour at a fraction of the banner's fade.
local scratch, white = { 0, 0, 0, 0 }, { 1, 1, 1, 1 };
local function packed(color, alpha)
    scratch[1], scratch[2], scratch[3], scratch[4] = color[1], color[2], color[3], (color[4] or 1) * alpha;
    return imgui.GetColorU32(scratch);
end

-- Words as their characters (UTF-8), kept for the words last asked for.
local split_cache, split_count = {}, 0;
local function chars(words)
    local found = split_cache[words];
    if not found then
        found = {};
        for ch in words:gmatch('[%z\1-\127\194-\244][\128-\191]*') do found[#found + 1] = ch; end
        if split_count >= 64 then split_cache, split_count = {}, 0; end
        split_cache[words], split_count = found, split_count + 1;
    end
    return found;
end

-- Measurements, kept for each font and size: a frame that draws what the last one did measures
-- nothing, and pushes a font only to draw. A size's words are let go past 64, as the words change.
local default_font = {};
local function sized(cache, font, size)
    local by_font = cache[font or default_font];
    if not by_font then by_font = {}; cache[font or default_font] = by_font; end
    local by_size = by_font[size];
    if not by_size then by_size = { count = 0 }; by_font[size] = by_size; end
    return by_size;
end

-- How wide each character is in a font at a size: measured once.
local widths = setmetatable({}, { __mode = 'k' });
local function width_of(font, size, ch)
    local by_size = sized(widths, font, size);
    local w = by_size[ch];
    if not w then
        imgui.PushFont(font, size);
        w = imgui.CalcTextSize(ch);
        imgui.PopFont();
        by_size[ch] = w;
    end
    return w;
end

-- Words with room between every letter (tracking): their width, and drawing them from x.
local function tracked_width(font, size, letters, gap)
    local w = 0;
    for i = 1, #letters do w = w + width_of(font, size, letters[i]); end
    return w + gap * math.max(0, #letters - 1);
end
local function tracked(list, font, size, letters, gap, x, y, color, dark, edge)
    for i = 1, #letters do
        local ch = letters[i];
        if ch ~= ' ' then text.Packed(list, x, y, color, ch, edge, dark); end
        x = x + width_of(font, size, ch) + gap;
    end
end

-- Where a group of a width starts, for the banner's alignment at x.
local function left_of(c, width)
    if c.alignment == 'left' then return c.x; end
    if c.alignment == 'right' then return c.x - width; end
    return c.x - width / 2;
end

local p1, p2, p3, p4 = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 };
local function at(p, x, y) p[1], p[2] = x, y; return p; end

-- A line of words in a font: pushed, measured and drawn, at a fraction of the fade.
local function line(list, c, font, size, words, x, y, color, alpha)
    imgui.PushFont(font, size);
    if alpha > .01 then text.Packed(list, x, y, packed(color, alpha), words, c.edge, packed(c.outline, alpha)); end
    imgui.PopFont();
end
-- Words' width and height in a font at a size.
local measured = setmetatable({}, { __mode = 'k' });
local function measure(font, size, words)
    local by_size = sized(measured, font, size);
    local m = by_size[words];
    if not m then
        imgui.PushFont(font, size);
        local w, h = imgui.CalcTextSize(words);
        imgui.PopFont();
        if by_size.count >= 64 then
            by_size = { count = 0 };
            measured[font or default_font][size] = by_size;
        end
        m = { w, h };
        by_size[words], by_size.count = m, by_size.count + 1;
    end
    return m[1], m[2];
end

-- Backdrop: a soft dark shadow behind the words, so they stand out from a bright scene. It is
-- rounded rectangles laid one over another, each larger and rounder and as faint as needed for the
-- middle, where all of them lie, to come to the opacity asked for; outwards fewer lie, and it fades.
local LAYERS = 10;
local shade = { 0, 0, 0, 1 };
function M.backdrop(list, x0, y0, x1, y1, soft, alpha, color)
    if alpha <= .01 then return; end
    local each = 1 - (1 - math.min(alpha, .99)) ^ (1 / LAYERS);
    local layer = packed(color or shade, each);
    for k = 0, LAYERS - 1 do
        local e = soft * k / (LAYERS - 1);
        list:AddRectFilled(at(p1, x0 - e, y0 - e), at(p2, x1 + e, y1 + e), layer, e + 2);
    end
end

-- Where a style's words lay, as it drew them: the backdrop goes behind them on the next frame, kept
-- with the style and words it was for so that another popup's is never drawn.
local box = { x0 = 0, y0 = 0, x1 = 0, y1 = 0, set = false };
local function reach(x0, y0, x1, y1) box.x0, box.y0, box.x1, box.y1, box.set = x0, y0, x1, y1, true; end
local last = { set = false };
M.last_box = last;

-- Title Card: region in spaced capitals, two rules growing out from a diamond, the name settling from
-- wide spacing to its own, and the day and weather under it.
local function title_card(list, c)
    local S, D, age = c.title_size, c.detail_size, c.age;
    local upper = chars(c.upper:upper());
    local name = chars(c.title);
    local upper_gap = D * .5;
    local upper_w = #upper > 0 and tracked_width(c.detail_font, D, upper, upper_gap) or 0;
    local settle = out_cubic(age / 1.6);
    local name_gap = S * (.18 + .42 * (1 - settle));
    local final_w = tracked_width(c.title_font, S, name, S * .18);
    local name_w = tracked_width(c.title_font, S, name, name_gap);
    local width = math.max(final_w, upper_w) * 1.1;
    local cx = left_of(c, width) + width / 2;
    local y = c.y;
    local later = c.alpha * clamp((age - .6) / 1);

    if #upper > 0 then
        imgui.PushFont(c.detail_font, D);
        local color, dark = packed(c.detail_color, later), packed(c.outline, later);
        tracked(list, c.detail_font, D, upper, upper_gap, cx - upper_w / 2, y, color, dark, c.edge);
        imgui.PopFont();
        y = y + D * 1.5;
    end

    -- The rules: brightest at the diamond, fading to nothing at their ends.
    local r, grow = math.max(3, D * .32), out_cubic(age / 1.1);
    local half = math.max(final_w * .55, S * 4) * grow;
    local thick = math.max(1, math.floor(S / 30 + .5));
    local mid = y + r;
    local solid, clear = packed(c.detail_color, c.alpha), packed(c.detail_color, 0);
    local shade, shade_clear = packed(c.outline, c.alpha * .8), packed(c.outline, 0);
    if half > 1 then
        local inner = r * 2.2;
        for pass = 1, 2 do
            local off = pass == 1 and 1 or 0;
            local a, b = pass == 1 and shade or solid, pass == 1 and shade_clear or clear;
            list:AddRectFilledMultiColor(at(p1, cx - inner - half, mid - thick / 2 + off), at(p2, cx - inner, mid + thick / 2 + off), b, a, a, b);
            list:AddRectFilledMultiColor(at(p1, cx + inner, mid - thick / 2 + off), at(p2, cx + inner + half, mid + thick / 2 + off), a, b, b, a);
        end
    end
    local diamond = c.alpha * clamp(age / .5);
    for pass = 1, 2 do
        local off = pass == 1 and 1 or 0;
        list:AddQuad(at(p1, cx, mid - r + off), at(p2, cx + r, mid + off), at(p3, cx, mid + r + off), at(p4, cx - r, mid + off),
            pass == 1 and packed(c.outline, diamond) or packed(c.detail_color, diamond), thick);
    end
    y = mid + r + D * .5;

    local shown = c.alpha * clamp(age / .8);
    imgui.PushFont(c.title_font, S);
    tracked(list, c.title_font, S, name, name_gap, cx - name_w / 2, y, packed(c.title_color, shown), packed(c.outline, shown), c.edge);
    imgui.PopFont();
    local _, height = measure(c.title_font, S, c.title);
    y = y + height + D * .3;

    reach(cx - width / 2, c.y, cx + width / 2, y + (c.meta ~= '' and D * 1.2 or -D * .3));
    if c.meta ~= '' then
        local w = measure(c.detail_font, D, c.meta);
        line(list, c, c.detail_font, D, c.meta, cx - w / 2, y, c.detail_color, later);
    end
end

-- Pennant colours: the nation's, from its flag; slate and silver for a region without one.
local palettes = {
    sandoria = { base = { .50, .06, .09, 1 }, light = { .78, .12, .16, 1 }, trim = { .86, .72, .40, 1 } },
    bastok = { base = { .07, .09, .38, 1 }, light = { .17, .25, .66, 1 }, trim = { .84, .70, .36, 1 } },
    windurst = { base = { .10, .33, .05, 1 }, light = { .20, .55, .10, 1 }, trim = { .96, .80, .26, 1 } },
    jeuno = { base = { .34, .09, .09, 1 }, light = { .56, .20, .14, 1 }, trim = { .93, .78, .45, 1 } },
    ahturhgan = { base = { .05, .05, .05, 1 }, light = { .20, .20, .19, 1 }, trim = { .86, .68, .20, 1 } },
    none = { base = { .14, .17, .24, 1 }, light = { .27, .31, .42, 1 }, trim = { .76, .79, .85, 1 } },
};
M.palettes = palettes;

-- Pennant: a banner in the nation's colours drops from the top of the screen, the flag at its head
-- and the name in capitals down it; the region, name, day and weather beside it.
local function pennant(list, c)
    local S, D, age = c.title_size, c.detail_size, c.age;
    local W, L = c.pennant_width, c.pennant_length;
    local notch = W * .35;
    local colors = palettes[c.flag or 'none'] or palettes.none;
    local upper_letters = chars(c.upper:upper());
    local upper_gap = D * .3;
    local upper_w = #upper_letters > 0 and tracked_width(c.detail_font, D, upper_letters, upper_gap) or 0;
    local name_w = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local side_w = math.max(upper_w, name_w, meta_w);
    local gap = S * .5;
    local px = left_of(c, W + gap + side_w);
    local drop = out_back(age / 1.0);
    local top = -L * (1 - drop);
    local bottom = top + L - notch;
    local a = c.alpha;

    -- Shadow, cloth, the two tails, a sheen down the middle.
    list:AddRectFilled(at(p1, px + 5, top), at(p2, px + W + 5, bottom + 5), packed(c.outline, a * .35));
    local base, light = packed(colors.base, a), packed(colors.light, a);
    list:AddRectFilledMultiColor(at(p1, px, top), at(p2, px + W / 2, bottom), base, light, light, base);
    list:AddRectFilledMultiColor(at(p1, px + W / 2, top), at(p2, px + W, bottom), light, base, base, light);
    list:AddTriangleFilled(at(p1, px, bottom), at(p2, px + W / 2, bottom), at(p3, px, bottom + notch), base);
    list:AddTriangleFilled(at(p1, px + W / 2, bottom), at(p2, px + W, bottom), at(p3, px + W, bottom + notch), base);

    -- Trim: a line inside the edge, following the tails.
    local t = math.max(3, W * .07);
    local thick = math.max(1, W / 40);
    local trim = packed(colors.trim, a);
    local b1, b2 = bottom + notch - t * 2.4, bottom - t * 1.1;
    list:AddLine(at(p1, px + t, top), at(p2, px + t, b1), trim, thick);
    list:AddLine(at(p1, px + t, b1), at(p2, px + W / 2, b2), trim, thick);
    list:AddLine(at(p1, px + W / 2, b2), at(p2, px + W - t, b1), trim, thick);
    list:AddLine(at(p1, px + W - t, b1), at(p2, px + W - t, top), trim, thick);

    -- The flag at its head, framed in the trim; a crystal where the region has none.
    local cs = W * .62;
    local cx, cy = px + W / 2, top + W * .16;
    if c.flag_image then
        list:AddRectFilled(at(p1, cx - cs / 2 - thick * 2, cy - thick * 2), at(p2, cx + cs / 2 + thick * 2, cy + cs + thick * 2), trim);
        list:AddImage(c.flag_image.handle, at(p1, cx - cs / 2, cy), at(p2, cx + cs / 2, cy + cs), at(p3, 0, 0), at(p4, 1, 1), packed(white, a));
    else
        local r = cs * .32;
        local my = cy + cs / 2;
        list:AddQuadFilled(at(p1, cx, my - r * 1.3), at(p2, cx + r, my), at(p3, cx, my + r * 1.3), at(p4, cx - r, my), trim);
        list:AddQuad(at(p1, cx, my - r * 1.3), at(p2, cx + r, my), at(p3, cx, my + r * 1.3), at(p4, cx - r, my), packed(c.outline, a * .6), 1);
    end

    -- The name down it, one capital under another, as large as fits.
    local letters = chars(c.title:upper());
    local count = 0;
    for i = 1, #letters do count = count + (letters[i] == ' ' and .5 or 1); end
    local y0, y1 = cy + cs + W * .2, bottom - W * .1;
    local size = math.floor(math.min(c.pennant_letter, (y1 - y0) / math.max(1, count)));
    if size >= 8 then
        imgui.PushFont(c.title_font, size);
        local color, dark = packed(c.title_color, a), packed(c.outline, a);
        local y = y0;
        for i = 1, #letters do
            local ch = letters[i];
            if ch == ' ' then
                y = y + size * .5;
            else
                text.Packed(list, math.floor(cx - width_of(c.title_font, size, ch) / 2 + .5), math.floor(y + .5), color, ch, c.edge, dark);
                y = y + size;
            end
        end
        imgui.PopFont();
    end

    -- Beside it: region, name, day and weather, fading in once it has dropped.
    local sx, y = px + W + gap, c.y;
    local beside = a * clamp((age - .6) / .8);
    local slide = (1 - out_cubic((age - .6) / .8)) * -S * .4;
    if #upper_letters > 0 then
        imgui.PushFont(c.detail_font, D);
        tracked(list, c.detail_font, D, upper_letters, upper_gap, sx + slide, y, packed(c.detail_color, beside), packed(c.outline, beside), c.edge);
        imgui.PopFont();
        y = y + D * 1.4;
    end
    line(list, c, c.title_font, S, c.title, sx + slide, y, c.title_color, beside);
    y = y + S * 1.2;
    reach(sx, c.y, sx + side_w, y + (c.meta ~= '' and D * 1.2 or -S * .2));
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, sx + slide, y, c.detail_color, beside); end
end

-- Japanese written top to bottom. The font has no vertical forms and imgui cannot turn a glyph, so
-- what changes when Japanese is set vertically is done by hand: the long vowel mark ー is drawn as
-- its vertical stroke, and small kana move to the top right of their square. Names with Latin
-- letters, digits, brackets or a hyphen (the [S] zones, Abyssea - ..., 2716号採石場) would need
-- rotated forms, so they are written across instead.
local small = {};
for ch in ('ァィゥェォッャュョヮヵヶぁぃぅぇぉっゃゅょゎ'):gmatch('[\194-\244][\128-\191]*') do small[ch] = true; end
local LONG = 'ー';
function M.vertical(letters)
    for i = 1, #letters do
        local ch = letters[i];
        if #ch == 1 or ch:match('^\239\188') or ch:match('^\239\189') or ch == '〔' or ch == '〕' then return false; end
    end
    return #letters > 0;
end

-- The i-th line of the Kanji Watermark's words: how far it has faded in, and how far below its place.
local function rise(c, age, S, i)
    local t = (age - i * .25) / .9;
    return c.alpha * clamp(t), (1 - out_cubic(t)) * S * .4;
end

-- Kanji Watermark: the zone's Japanese name huge and faint behind the English, top to bottom beside it
-- or across behind it; above the English name the Japanese of the line over it.
local function kanji(list, c)
    local S, D, age = c.title_size, c.detail_size, c.age;
    local jf, K = c.kanji_font, c.kanji_size;
    local ja = (jf and c.zone_ja and c.zone_ja ~= '') and chars(c.zone_ja) or nil;
    local vertical = ja and c.kanji_vertical and M.vertical(ja);
    local upper = c.upper;
    local upper_font = c.detail_font;
    if jf and c.upper_ja and c.upper_ja ~= '' and upper ~= '' then
        upper, upper_font = c.upper_ja .. '  ·  ' .. upper, jf;
    end
    local upper_w = upper ~= '' and measure(upper_font, D, upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local block_w = math.max(upper_w, name_w, meta_w);

    local mark_w = 0;
    if ja and not vertical then mark_w = measure(jf, K, c.zone_ja); end
    local gap = S * .6;
    local group_w = vertical and (block_w + gap + K) or math.max(block_w, mark_w);
    local gx = left_of(c, group_w);
    local bx = vertical and gx or gx + (group_w - block_w) / 2;

    -- The watermark first, under the words.
    if ja then
        local shown = c.alpha * c.kanji_opacity * out_cubic(age / 2);
        local drift = -K * .25 * (1 - out_cubic(age / 2));
        local color = packed(c.title_color, shown);
        imgui.PushFont(jf, K);
        if vertical then
            local x0, y = bx + block_w + gap, c.y - K * .2 + drift;
            for i = 1, #ja do
                local ch = ja[i];
                if ch == LONG then
                    local w = math.max(1, K * .055);
                    list:AddRectFilled(at(p1, x0 + K / 2 - w / 2, y + K * .1), at(p2, x0 + K / 2 + w / 2, y + K * .9), color);
                else
                    local w = width_of(jf, K, ch);
                    local dx, dy = 0, 0;
                    if small[ch] then dx, dy = K * .13, -K * .13; end
                    at(p1, x0 + (K - w) / 2 + dx, y + dy);
                    list:AddText(p1, color, ch);
                end
                y = y + K;
            end
        else
            at(p1, gx + (group_w - mark_w) / 2, c.y - K * .3 + drift);
            list:AddText(p1, color, c.zone_ja);
        end
        imgui.PopFont();
    end

    -- The words, rising in one after another.
    local y = c.y;
    if upper ~= '' then
        local shown, off = rise(c, age, S, 0);
        line(list, c, upper_font, D, upper, bx, y + off, c.detail_color, shown);
        y = y + D * 1.5;
    end
    local shown, off = rise(c, age, S, 1);
    line(list, c, c.title_font, S, c.title, bx, y + off, c.title_color, shown);
    y = y + name_h + D * .3;
    reach(bx, c.y, bx + block_w, y + (c.meta ~= '' and D * 1.2 or -D * .3));
    if c.meta ~= '' then
        shown, off = rise(c, age, S, 2);
        line(list, c, c.detail_font, D, c.meta, bx, y + off, c.detail_color, shown);
    end
end

-- Letter Reveal: the name a letter at a time, each dropping in out of a blur (two faint copies
-- either side, closing on it, as imgui has no blur), then the region between two short rules.
local function reveal(list, c)
    local S, D, age = c.title_size, c.detail_size, c.age;
    local name = chars(c.title);
    local name_w = tracked_width(c.title_font, S, name, 0);
    local _, name_h = measure(c.title_font, S, c.title);
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local rule, rule_gap = D * 1.5, D * .6;
    local block = math.max(name_w, upper_w + (rule + rule_gap) * 2, meta_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;

    -- A settled letter is at the banner's own fade: its colours are worked out once for them all.
    local settled, settled_dark = packed(c.title_color, c.alpha), packed(c.outline, c.alpha);
    imgui.PushFont(c.title_font, S);
    local x = cx - name_w / 2;
    for i = 1, #name do
        local ch = name[i];
        if ch ~= ' ' then
            local t = (age - (i - 1) * .055) / .7;
            local settle = out_cubic(t);
            local dy = -S * .25 * (1 - settle);
            local shown = c.alpha * clamp(t);
            local blur = 1 - settle;
            if blur > .01 and shown > .01 then
                local ghost = packed(c.title_color, c.alpha * .35 * blur * clamp(t * 3));
                local spread = S * .06 * blur;
                text.Packed(list, x - spread, y + dy - S * .08 * blur, ghost, ch, 0);
                text.Packed(list, x + spread, y + dy - S * .08 * blur, ghost, ch, 0);
            end
            if t >= 1 then
                text.Packed(list, x, y, settled, ch, c.edge, settled_dark);
            elseif shown > .01 then
                text.Packed(list, x, y + dy, packed(c.title_color, shown), ch, c.edge, packed(c.outline, shown));
            end
        end
        x = x + width_of(c.title_font, S, ch);
    end
    imgui.PopFont();
    y = y + name_h + D * .4;

    local later = c.alpha * clamp((age - (#name - 1) * .055 - .5) / .8);
    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, c.detail_color, later);
        if later > .01 then
            local mid, thick = y + D * .6, math.max(1, D / 16);
            local color, dark = packed(c.detail_color, later * .7), packed(c.outline, later * .7);
            for side = -1, 1, 2 do
                local near = cx + side * (upper_w / 2 + rule_gap);
                local far = near + side * rule;
                list:AddLine(at(p1, near, mid + 1), at(p2, far, mid + 1), dark, thick);
                list:AddLine(at(p1, near, mid), at(p2, far, mid), color, thick);
            end
        end
        y = y + D * 1.4;
    end
    reach(cx - block / 2, c.y, cx + block / 2, y + (c.meta ~= '' and D * 1.2 or 0));
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, y, c.detail_color, later); end
end

-- Classic Window: the banner in the game's own blue menu window, silver edged, opening from a line,
-- with the menu's pointer beside the name.
local window_colors = { top = { .18, .24, .48, 1 }, bottom = { .06, .08, .20, 1 }, frame = { .66, .67, .75, 1 },
    inner = { .10, .12, .24, 1 }, shine = { 1, 1, 1, .16 }, pointer = { .91, .91, .95, 1 } };
local function classic_window(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local pad_x, pad_y = S * 1.1, D * .8;
    local w = math.max(upper_w, name_w, meta_w, S * 6) + pad_x * 2;
    local h = pad_y * 2 + name_h + (c.upper ~= '' and D * 1.4 or 0) + (c.meta ~= '' and D * 1.4 or 0);
    local x0 = left_of(c, w);
    local open = out_cubic(age / .35);
    local mid = c.y + h / 2;
    local top, bottom = mid - h * (.05 + .95 * open) / 2, mid + h * (.05 + .95 * open) / 2;
    -- The frame's corners are rounded; the body inside it, square, is set in far enough to stay within them.
    local R = math.max(3, S * .14);
    local b = math.max(2, math.floor(R * .35 + .5));
    list:AddRectFilled(at(p1, x0 + 3, top + 4), at(p2, x0 + w + 3, bottom + 4), packed(c.outline, a * .35), R);
    list:AddRectFilled(at(p1, x0, top), at(p2, x0 + w, bottom), packed(window_colors.frame, a), R);
    local high, low = packed(window_colors.top, a), packed(window_colors.bottom, a);
    list:AddRectFilledMultiColor(at(p1, x0 + b, top + b), at(p2, x0 + w - b, bottom - b), high, high, low, low);
    list:AddRect(at(p1, x0 + b, top + b), at(p2, x0 + w - b, bottom - b), packed(window_colors.inner, a), 0, 0, 1);
    list:AddLine(at(p1, x0 + b + R, top + b + 2), at(p2, x0 + w - b - R, top + b + 2), packed(window_colors.shine, a), 1);

    reach(x0, c.y, x0 + w, c.y + h);

    local shown = a * clamp((age - .25) / .25);
    if shown <= .01 then return; end
    local cx, y = x0 + w / 2, c.y + pad_y;
    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, c.detail_color, shown);
        y = y + D * 1.4;
    end
    line(list, c, c.title_font, S, c.title, cx - name_w / 2, y, c.title_color, shown);

    -- The pointer, its tip just short of the name, nodding towards it.
    local k = S * .55 / 17;
    local tip_x = cx - name_w / 2 - S * .2 - math.abs(math.sin(age * 4)) * S * .08;
    local tip_y = y + name_h / 2;
    local bx, by = tip_x - 17 * k, tip_y - 8 * k;
    local fill, dark = packed(window_colors.pointer, shown), packed(c.outline, shown);
    list:AddTriangleFilled(at(p1, tip_x, tip_y), at(p2, bx, by), at(p3, bx + 5 * k, tip_y), fill);
    list:AddTriangleFilled(at(p1, tip_x, tip_y), at(p2, bx + 5 * k, tip_y), at(p3, bx, by + 16 * k), fill);
    list:AddLine(at(p1, tip_x, tip_y), at(p2, bx, by), dark, 1);
    list:AddLine(at(p1, bx, by), at(p2, bx + 5 * k, tip_y), dark, 1);
    list:AddLine(at(p1, bx + 5 * k, tip_y), at(p2, bx, by + 16 * k), dark, 1);
    list:AddLine(at(p1, bx, by + 16 * k), at(p2, tip_x, tip_y), dark, 1);
    y = y + name_h + D * .4;

    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, y, c.detail_color, shown); end
end

-- The eight elements' colours, the weathers' elements in the order of their ids (4 Fire, 5 Fire x2,
-- 6 Water and so on to 19 Dark x2) and the days'.
local elements = {
    fire = { .93, .36, .25, 1 }, ice = { .56, .85, .96, 1 }, wind = { .40, .82, .50, 1 }, earth = { .82, .65, .30, 1 },
    thunder = { .71, .54, .96, 1 }, water = { .31, .58, .90, 1 }, light = { .96, .94, .86, 1 }, dark = { .55, .39, .72, 1 },
};
M.elements = elements;
local weather_order = { 'fire', 'water', 'earth', 'wind', 'ice', 'thunder', 'light', 'dark' };
local day_elements = { Firesday = 'fire', Earthsday = 'earth', Watersday = 'water', Windsday = 'wind', Iceday = 'ice',
    Lightningday = 'thunder', Lightsday = 'light', Darksday = 'dark' };
function M.weather_element(id)
    if type(id) ~= 'number' or id < 4 or id > 19 then return nil, 0; end
    return weather_order[math.floor((id - 4) / 2) + 1], id % 2 == 1 and 2 or 1;
end
-- 'Firesday 14:20' as 'Firesday' and ' 14:20', kept for the words last asked for.
local day_split = {};
local function day_parts(vana)
    if day_split.vana ~= vana then
        day_split.vana = vana;
        day_split.day, day_split.rest = nil, nil;
        if vana then day_split.day, day_split.rest = vana:match('^(%a+)(.*)$'); end
    end
    return day_split.day, day_split.rest;
end
local pale = { 0, 0, 0, 1 };
local function paler(color)
    for i = 1, 3 do pale[i] = color[i] + (1 - color[i]) * .6; end
    return pale;
end

-- A crystal: a diamond turned by an angle, its upper left face lighter, outlined.
local q = { { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } };
local function corner(p, x, y, dx, dy, cos, sin) p[1], p[2] = x + dx * cos - dy * sin, y + dx * sin + dy * cos; end
local function crystal(list, x, y, w, h, angle, color, alpha, outline)
    local cos, sin = math.cos(angle), math.sin(angle);
    corner(q[1], x, y, 0, -h, cos, sin); corner(q[2], x, y, w, 0, cos, sin);
    corner(q[3], x, y, 0, h, cos, sin); corner(q[4], x, y, -w, 0, cos, sin);
    list:AddQuadFilled(q[1], q[2], q[3], q[4], packed(color, alpha));
    list:AddTriangleFilled(q[1], q[4], at(p1, x, y), packed(paler(color), alpha));
    list:AddQuad(q[1], q[2], q[3], q[4], packed(outline, alpha * .8), 1);
end
M.crystal = crystal;

-- A band across, clear at its ends and of a colour in the middle: two gradients from the middle out.
local function band(list, cx, y, half, thick, color, alpha)
    local solid, clear = packed(color, alpha), packed(color, 0);
    list:AddRectFilledMultiColor(at(p1, cx - half, y - thick / 2), at(p2, cx, y + thick / 2), clear, solid, solid, clear);
    list:AddRectFilledMultiColor(at(p1, cx, y - thick / 2), at(p2, cx + half, y + thick / 2), solid, clear, clear, solid);
end

-- Elemental Weather: the name over a glowing band in the weather's element's colour (the day's when
-- the weather has none or is not shown), a crystal for single weather and two for double beside the
-- weather in capitals, and the day in its element's colour.
local function elemental(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local element, count = M.weather_element(c.weather_id);
    local day, rest = day_parts(c.vana);
    local tint = elements[element or (day and day_elements[day]) or ''] or c.detail_color;
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local weather = c.weather and chars(c.weather:upper()) or nil;
    local weather_gap = D * .2;
    local weather_w = weather and tracked_width(c.detail_font, D, weather, weather_gap) or 0;
    local gem = D * .45;
    local gems_w = element and (count * gem * 2 + (count - 1) * gem * .7) or 0;
    local row_w = gems_w + ((element and weather) and D * .6 or 0) + weather_w;
    local day_w = day and measure(c.detail_font, D, day) or 0;
    local rest_w = day and measure(c.detail_font, D, rest) or (c.vana and measure(c.detail_font, D, c.vana) or 0);
    local bar_w = math.max(name_w * 1.1, S * 6);
    local block = math.max(upper_w, name_w, bar_w, row_w, day_w + rest_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;

    local shown = a * clamp(age / .6);
    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, c.detail_color, shown);
        y = y + D * 1.4;
    end
    line(list, c, c.title_font, S, c.title, cx - name_w / 2, y, c.title_color, shown);
    y = y + name_h + D * .4;

    -- The band, growing from the middle, with a glow of wider faint bands round it and a pale heart.
    local half = bar_w / 2 * out_cubic(age / 1.2);
    local thick = math.max(2, math.floor(S * .06 + .5));
    if half > 1 then
        for k = 3, 1, -1 do band(list, cx, y + thick / 2, half * (1 + k * .04), thick + k * D * .3, tint, a * .1); end
        band(list, cx, y + thick / 2, half, thick, tint, a);
        band(list, cx, y + thick / 2, half * .45, math.max(1, thick / 2), paler(tint), a);
    end
    y = y + thick + D * .7;

    local later = a * clamp((age - .5) / .8);
    if element or weather then
        local x = cx - row_w / 2;
        local my = y + D * .6;
        if element then
            for j = 1, count do
                local t = (age - .2 - (j - 1) * .2) / .8;
                local grow = out_back(t);
                if grow > .01 then
                    crystal(list, x + gem, my, gem * grow, gem * 1.4 * grow, -2.36 * (1 - out_cubic(t)), elements[element], a * clamp(t * 2), c.outline);
                end
                x = x + gem * 2.7;
            end
            x = x - gem * .7 + (weather and D * .6 or 0);
        end
        if weather then
            imgui.PushFont(c.detail_font, D);
            tracked(list, c.detail_font, D, weather, weather_gap, x, y, packed(c.detail_color, later), packed(c.outline, later), c.edge);
            imgui.PopFont();
        end
        y = y + D * 1.5;
    end
    if day then
        local x = cx - (day_w + rest_w) / 2;
        line(list, c, c.detail_font, D, day, x, y, elements[day_elements[day]] or c.detail_color, later);
        if rest ~= '' then line(list, c, c.detail_font, D, rest, x + day_w, y, c.detail_color, later); end
    elseif c.vana then
        line(list, c, c.detail_font, D, c.vana, cx - rest_w / 2, y, c.detail_color, later);
    end
    reach(cx - block / 2, c.y, cx + block / 2, y + ((day or c.vana) and D * 1.2 or 0));
end

-- Kind Frames: a look for each kind of zone. A city's name on a framed plaque, open country's over a
-- horizon line, a dungeon's carved in stone and lit as by a torch, flickering in. A zone of no known
-- kind is open country.
local plaque_colors = { top = { .17, .20, .28, 1 }, bottom = { .10, .12, .18, 1 }, gold = { .79, .66, .37, 1 } };
local function plaque(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local pad_x, pad_y = S * .9, S * .25;
    local w, h = name_w + pad_x * 2, name_h + pad_y * 2;
    local block = math.max(w, upper_w, meta_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;
    local later = a * clamp((age - .3) / .5);

    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, c.detail_color, later);
        y = y + D * 1.5;
    end
    local half = w / 2 * out_cubic(age / .5);
    if half > 1 then
        local border = math.max(1, math.floor(S / 32 + .5));
        list:AddRectFilled(at(p1, cx - half + 4, y + 5), at(p2, cx + half + 4, y + h + 5), packed(c.outline, a * .4));
        list:AddRectFilled(at(p1, cx - half - 3, y - 3), at(p2, cx + half + 3, y + h + 3), packed(plaque_colors.bottom, a));
        local high, low = packed(plaque_colors.top, a), packed(plaque_colors.bottom, a);
        list:AddRectFilledMultiColor(at(p1, cx - half, y), at(p2, cx + half, y + h), high, high, low, low);
        local gold = packed(plaque_colors.gold, a);
        list:AddRect(at(p1, cx - half, y), at(p2, cx + half, y + h), gold, 0, 0, border);
        local inset = border + 2;
        if half > inset * 2 then
            list:AddRect(at(p1, cx - half + inset, y + inset), at(p2, cx + half - inset, y + h - inset), gold, 0, 0, 1);
        end
    end
    line(list, c, c.title_font, S, c.title, cx - name_w / 2, y + pad_y, c.title_color, later);
    y = y + h + D * .6;
    reach(cx - block / 2, c.y, cx + block / 2, y + (c.meta ~= '' and D * 1.2 or -D * .6));
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, y, c.detail_color, later); end
end

local function open_country(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local block = math.max(name_w * 1.2, upper_w, meta_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;
    local later = a * clamp((age - .5) / .8);

    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, c.detail_color, later);
        y = y + D * 1.4;
    end
    local shown, off = a * clamp(age / .9), (1 - out_cubic(age / .9)) * S * .3;
    line(list, c, c.title_font, S, c.title, cx - name_w / 2, y + off, c.title_color, shown);
    y = y + name_h + D * .3;
    local half = name_w * .6 * out_cubic(age / 1.2);
    if half > 1 then
        local thick = math.max(1, math.floor(S / 40 + .5));
        band(list, cx, y + 1, half, thick, c.outline, a * .8);
        band(list, cx, y, half, thick, c.title_color, a);
    end
    y = y + D * .6;
    reach(cx - block / 2, c.y, cx + block / 2, y + (c.meta ~= '' and D * 1.2 or -D * .6));
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, y, c.detail_color, later); end
end

-- The torchlight's flicker: how lit the carving is from each time on, in seconds.
local flicker = { { 0, 0 }, { .24, .6 }, { .34, .2 }, { .53, .9 }, { .72, .7 }, { .96, 1 } };
local function lit(age)
    local v = 0;
    for i = 1, #flicker do if age >= flicker[i][1] then v = flicker[i][2]; end end
    return v;
end
local stone_colors = { stone = { .72, .67, .57, 1 }, ember = { 1, .55, .16, 1 }, chip = { 1, .92, .75, 1 }, cut = { 0, 0, 0, 1 } };
local function carved(list, c)
    local S, D = c.title_size, c.detail_size;
    local a = c.alpha * lit(c.age);
    if a <= .01 then return; end
    local name = chars(c.title:upper());
    local gap = S * .14;
    local name_w = tracked_width(c.title_font, S, name, gap);
    local _, name_h = measure(c.title_font, S, c.title);
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local block = math.max(name_w, upper_w, meta_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;

    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, cx - upper_w / 2, y, stone_colors.stone, a * .85);
        y = y + D * 1.5;
    end
    -- The torch's glow round it, the cut's shadow above and its lit lip below, then the stone.
    local x = cx - name_w / 2;
    imgui.PushFont(c.title_font, S);
    local ember = packed(stone_colors.ember, a * .12);
    local spread = math.max(2, S / 20);
    tracked(list, c.title_font, S, name, gap, x - spread, y, ember, nil, 0);
    tracked(list, c.title_font, S, name, gap, x + spread, y, ember, nil, 0);
    tracked(list, c.title_font, S, name, gap, x, y - spread, ember, nil, 0);
    tracked(list, c.title_font, S, name, gap, x, y + spread, ember, nil, 0);
    tracked(list, c.title_font, S, name, gap, x, y - 1, packed(stone_colors.cut, a * .9), nil, 0);
    tracked(list, c.title_font, S, name, gap, x, y + 1, packed(stone_colors.chip, a * .25), nil, 0);
    tracked(list, c.title_font, S, name, gap, x, y, packed(stone_colors.stone, a), packed(c.outline, a * .6), c.edge);
    imgui.PopFont();
    y = y + name_h + D * .5;
    reach(cx - block / 2, c.y, cx + block / 2, y + (c.meta ~= '' and D * 1.2 or -D * .5));
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, y, stone_colors.stone, a * .85); end
end

local function kind_frames(list, c)
    if c.kind == 'city' then return plaque(list, c); end
    if c.kind == 'dungeon' then return carved(list, c); end
    return open_country(list, c);
end


-- Nation Seal: the nation's flag as a round wax seal that stamps down beside the name, overshooting a
-- little; the region in the seal's trim colour over the name, and the day and weather under it. A
-- region without a flag has a crystal on a plain seal.
local function seal(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local colors = palettes[c.flag or 'none'] or palettes.none;
    local upper = chars(c.upper:upper());
    local upper_gap = D * .35;
    local upper_w = #upper > 0 and tracked_width(c.detail_font, D, upper, upper_gap) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local text_w = math.max(upper_w, name_w, meta_w);
    local R = S * 1.1;
    local gap = S * .45;
    local gx = left_of(c, R * 2 + gap + text_w);
    local cx, cy = gx + R, c.y + R;

    -- The stamp: from large and faint to its own size, with a bounce.
    local t = age / .55;
    local r = R * (1 + 1.4 * (1 - out_back(t)));
    local shown = a * clamp(t / .5);
    if shown > .01 then
        list:AddCircleFilled(at(p1, cx + R * .06, cy + R * .1), r, packed(c.outline, shown * .45), 40);
        list:AddCircleFilled(at(p1, cx, cy), r, packed(colors.base, shown), 40);
        list:AddCircleFilled(at(p1, cx - r * .16, cy - r * .2), r * .62, packed(colors.light, shown * .55), 32);
        local thick = math.max(1, r * .05);
        list:AddCircle(at(p1, cx, cy), r * .86, packed(colors.trim, shown), 40, thick);
        list:AddCircle(at(p1, cx, cy), r - thick / 2, packed(c.outline, shown * .5), 40, 1);
        if c.flag_image then
            local half = r * .6;
            list:AddImageRounded(c.flag_image.handle, at(p1, cx - half, cy - half), at(p2, cx + half, cy + half),
                at(p3, 0, 0), at(p4, 1, 1), packed(white, shown), half);
        else
            crystal(list, cx, cy, r * .3, r * .45, 0, colors.trim, shown, c.outline);
        end
    end

    -- The words, sliding in from the seal once it has landed.
    local later = a * clamp((age - .35) / .8);
    local slide = -(1 - out_cubic((age - .35) / .8)) * S * .5;
    local tx = gx + R * 2 + gap + slide;
    local block_h = (#upper > 0 and D * 1.5 or 0) + name_h + (c.meta ~= '' and D * 1.3 or 0);
    local y = cy - block_h / 2;
    if #upper > 0 then
        imgui.PushFont(c.detail_font, D);
        tracked(list, c.detail_font, D, upper, upper_gap, tx, y, packed(colors.trim, later), packed(c.outline, later), c.edge);
        imgui.PopFont();
        y = y + D * 1.5;
    end
    line(list, c, c.title_font, S, c.title, tx, y, c.title_color, later);
    y = y + name_h + D * .1;
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, tx, y, c.detail_color, later); end
    reach(gx, math.min(c.y, cy - block_h / 2), gx + R * 2 + gap + text_w, math.max(c.y + R * 2, cy + block_h / 2));
end

-- Atlas Cartouche: the name on a parchment ribbon that unrolls from its middle, and beside it a round
-- inset of the zone's own map, the area come to drawn on it and where you stand. c.atlas (presentation
-- fills it) has the map's picture, the part of it shown and the area; without a map there is no inset.
local parchment = { light = { .94, .88, .75, 1 }, dark = { .86, .77, .59, 1 }, tail = { .80, .70, .50, 1 },
    edge = { .54, .42, .23, 1 }, ink = { .23, .16, .09, 1 }, gold = { .85, .72, .40, 1 }, you = { .12, .44, .82, 1 },
    rim = { .91, .84, .68, 1 } };
local function atlas(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local pad_x, pad_y = S * 1.1, D * .6;
    local rw = math.max(name_w, upper_w) + pad_x * 2;
    local rh = pad_y * 2 + name_h + (c.upper ~= '' and D * 1.3 or 0);
    local map = c.atlas;
    local inset = map and map.handle and math.max(rh * .75, S * 1.3) or 0;
    local gap = inset > 0 and S * .6 or 0;
    local group = math.max(rw, meta_w) + gap + inset * 2;
    local x0 = left_of(c, group);
    local cx, y = x0 + math.max(rw, meta_w) / 2, c.y;

    -- The ribbon: its tails behind it, then the parchment, edged above and below.
    local half = rw / 2 * out_cubic(age / .9);
    if half > 1 then
        local tail, drop = S * .9, rh * .2;
        local tail_color, shade = packed(parchment.tail, a), packed(c.outline, a * .35);
        -- Each tail notched at its end: three triangles round the notch's point.
        for side = -1, 1, 2 do
            local inner, outer = cx + side * (half - tail * .3), cx + side * (half + tail * .7);
            local top, low, notch = y + drop, y + rh + drop, outer - side * tail * .4;
            local mid = (top + low) / 2;
            list:AddTriangleFilled(at(p1, inner, top), at(p2, outer, top), at(p3, notch, mid), tail_color);
            list:AddTriangleFilled(at(p1, inner, top), at(p2, notch, mid), at(p3, inner, low), tail_color);
            list:AddTriangleFilled(at(p1, inner, low), at(p2, notch, mid), at(p3, outer, low), tail_color);
        end
        list:AddRectFilled(at(p1, cx - half + 4, y + 5), at(p2, cx + half + 4, y + rh + 5), shade);
        local light, dark = packed(parchment.light, a), packed(parchment.dark, a);
        list:AddRectFilledMultiColor(at(p1, cx - half, y), at(p2, cx + half, y + rh), light, light, dark, dark);
        local edge = packed(parchment.edge, a);
        local thick = math.max(2, math.floor(S / 22 + .5));
        list:AddRectFilled(at(p1, cx - half, y), at(p2, cx + half, y + thick), edge);
        list:AddRectFilled(at(p1, cx - half, y + rh - thick), at(p2, cx + half, y + rh), edge);
    end
    -- Ink on parchment: no dark edge round it.
    local ink = a * clamp((age - .3) / .5);
    local ty = y + pad_y;
    if ink > .01 then
        if c.upper ~= '' then
            imgui.PushFont(c.detail_font, D);
            text.Packed(list, cx - upper_w / 2, ty, packed(parchment.ink, ink * .8), c.upper, 0);
            imgui.PopFont();
            ty = ty + D * 1.3;
        end
        imgui.PushFont(c.title_font, S);
        text.Packed(list, cx - name_w / 2, ty, packed(parchment.ink, ink), c.title, 0);
        imgui.PopFont();
    end
    local below = y + rh + D * .6;
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, cx - meta_w / 2, below, c.detail_color, ink); end

    -- The inset: the map round, ringed; the area's outline on it and you a blue dot.
    if inset > 0 then
        local shown = a * clamp((age - .5) / .8);
        local ix, iy = x0 + math.max(rw, meta_w) + gap + inset, y + rh / 2;
        if shown > .01 then
            list:AddCircleFilled(at(p1, ix + 3, iy + 4), inset + 3, packed(c.outline, shown * .4), 48);
            list:AddImageRounded(map.handle, at(p1, ix - inset, iy - inset), at(p2, ix + inset, iy + inset),
                at(p3, map.u0, map.v0), at(p4, map.u1, map.v1), packed(white, shown), inset);
            -- A place on the map is (ox + mx * k, oy + my * k) on the screen.
            local k = inset * 2 / map.span;
            local ox, oy = ix - inset - map.left * k, iy - inset - map.top * k;
            local polygon = map.polygon;
            if polygon then
                local pulse = .75 + .25 * math.sin(age * 4);
                local gold, dark = packed(parchment.gold, shown * pulse), packed(c.outline, shown * .6);
                local r2 = (inset - 2) * (inset - 2);
                local previous = polygon[#polygon];
                for _, point in ipairs(polygon) do
                    -- Each edge in short pieces, those inside the circle drawn.
                    local x1, y1 = ox + previous[1] * k, oy + previous[2] * k;
                    local x2, y2 = ox + point[1] * k, oy + point[2] * k;
                    local steps = math.max(1, math.ceil(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 3));
                    for i = 0, steps - 1 do
                        local ax, ay = x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps;
                        local bx, by = x1 + (x2 - x1) * (i + 1) / steps, y1 + (y2 - y1) * (i + 1) / steps;
                        local mx, my = (ax + bx) / 2 - ix, (ay + by) / 2 - iy;
                        if mx * mx + my * my <= r2 then
                            list:AddLine(at(p1, ax, ay + 1), at(p2, bx, by + 1), dark, 3);
                            list:AddLine(at(p1, ax, ay), at(p2, bx, by), gold, 2);
                        end
                    end
                    previous = point;
                end
            end
            if map.px then
                local px, py = ox + map.px * k, oy + map.py * k;
                local dx, dy = px - ix, py - iy;
                if dx * dx + dy * dy <= (inset - 4) * (inset - 4) then
                    local dot = math.max(3, inset * .07);
                    list:AddCircleFilled(at(p1, px, py), dot + 1.5, packed(white, shown), 16);
                    list:AddCircleFilled(at(p1, px, py), dot, packed(parchment.you, shown), 16);
                end
            end
            local ring = math.max(2, inset * .06);
            list:AddCircle(at(p1, ix, iy), inset + ring / 2, packed(parchment.edge, shown), 48, ring);
            list:AddCircle(at(p1, ix, iy), inset + ring * 1.5, packed(parchment.rim, shown), 48, math.max(1, ring / 2));
        end
    end
    reach(x0, math.min(y, y + rh / 2 - inset), x0 + group, math.max(y + rh + (c.meta ~= '' and D * 1.8 or 0), y + rh / 2 + inset));
end

-- Edge Toast: a notched tag slides in from the edge of the screen (the right edge with the banner
-- aligned right, the left otherwise) at the banner's height: a pin, what happened in small capitals
-- and the name. Under it, fading, the place just left, when there is one.
local toast_colors = { body = { .05, .06, .09, 1 }, pin = { .62, .82, .65, 1 }, leaving = { .79, .64, .64, 1 } };
local function tag(list, c, x_edge, right, y, S, D, label, name, color, alpha, slide)
    local label_w = measure(c.detail_font, D, label);
    local name_w, name_h = measure(c.title_font, S, name);
    local pad = D * .7;
    local pin = S * .55;
    local notch = S * .7;
    local inner = math.max(label_w, name_w);
    local w = pad + pin + pad + inner + pad + notch;
    local h = pad * 1.2 + D * 1.1 + name_h;
    local dir = right and -1 or 1;
    local x0 = x_edge - dir * w * (1 - slide);
    local x1 = x0 + dir * w;
    local body = packed(toast_colors.body, alpha * .9);
    local fade = packed(toast_colors.body, alpha * .55);
    local body_end = x1 - dir * notch;
    list:AddRectFilledMultiColor(at(p1, math.min(x0, body_end), y), at(p2, math.max(x0, body_end), y + h),
        right and fade or body, right and body or fade, right and body or fade, right and fade or body);
    list:AddTriangleFilled(at(p1, body_end, y), at(p2, x1, y), at(p3, body_end, y + h), fade);
    -- The pin: a drop with a hole, in the label's colour.
    local px = x0 + dir * (pad + pin / 2);
    local py = y + h / 2 - pin * .15;
    local fill = packed(color, alpha);
    list:AddCircleFilled(at(p1, px, py), pin / 2, fill, 20);
    list:AddTriangleFilled(at(p1, px - pin * .42, py + pin * .2), at(p2, px + pin * .42, py + pin * .2), at(p3, px, py + pin * .85), fill);
    list:AddCircleFilled(at(p1, px, py), pin * .18, packed(toast_colors.body, alpha), 12);
    local tx = right and (x0 - pad - pin - pad - inner) or (x0 + pad + pin + pad);
    line(list, c, c.detail_font, D, label, tx, y + pad * .6, color, alpha);
    line(list, c, c.title_font, S, name, tx, y + pad * .6 + D * 1.1, c.title_color, alpha);
    return h, math.min(x0, x1), math.max(x0, x1);
end
local function toast(list, c)
    local S, D, age, a = c.title_size * .65, c.detail_size, c.age, c.alpha;
    local right = c.alignment == 'right';
    local edge = right and (c.screen_w or 0) or 0;
    local slide = out_cubic(age / .7) * (1 - away(c));
    local label = (c.toast_label or 'Entering'):upper();
    if c.upper ~= '' then label = label .. '  ·  ' .. c.upper:upper(); end
    local h, left, far = tag(list, c, edge, right, c.y, S, D, label, c.title, toast_colors.pin, a, slide);
    local bottom = c.y + h;
    if c.left and c.left ~= '' then
        local gone = a * .55 * (1 - clamp((age - 2) / 1.5));
        if gone > .01 then
            local h2, l2, f2 = tag(list, c, edge, right, bottom + D * .5, S * .85, D * .85, 'LEAVING', c.left, toast_colors.leaving, gone, 1 - away(c));
            bottom, left, far = bottom + D * .5 + h2, math.min(left, l2), math.max(far, f2);
        end
    end
    if c.meta ~= '' then
        local meta_w = measure(c.detail_font, D, c.meta);
        local mx = right and (edge - meta_w - D) or (edge + D);
        line(list, c, c.detail_font, D, c.meta, mx, bottom + D * .4, c.detail_color, a * slide);
        bottom = bottom + D * 1.6;
    end
    reach(left, c.y, far, bottom);
end

-- The cel styles (Side Card, Episode Title, Ink Brush) are drawn as lens's anime look draws the world:
-- flat colours in two tones with no gradient, a hard shadow in its blue-violet (lens's shadow hue), a
-- warm rim of light along the top (c.rim), and dark ink round the shapes. Their accent is c.accent
-- when Automatic Accent is off; otherwise the weather's element (unless c.weather_accent is false),
-- or the kind of zone's colour from c.kind_colors when the weather has none or is not shown.
local cel = { ink = { .06, .05, .10, 1 }, shade = { .21, .24, .47, 1 }, body = { .10, .12, .23, 1 },
    lit = { .16, .19, .34, 1 }, rim = { 1, .86, .60, 1 }, paper = { .99, .97, .92, 1 }, seal = { .86, .21, .15, 1 } };
local kind_accents = { city = { .99, .72, .30, 1 }, dungeon = { .66, .50, .98, 1 }, outdoors = { .42, .84, .56, 1 } };
M.kind_accents = kind_accents;
local function accent_of(c)
    if c.accent then return c.accent; end
    local element = c.weather_accent ~= false and M.weather_element(c.weather_id) or nil;
    local kinds = c.kind_colors or kind_accents;
    return elements[element or ''] or kinds[c.kind or ''] or kinds.outdoors or kind_accents.outdoors;
end
M.accent_of = accent_of;

-- A slab: four corners, filled, then inked round. x0 to x1 is the bottom edge; the top is set over by lean.
local function slab(list, x0, y0, x1, y1, lean, fill, ink, thick)
    at(p1, x0 + lean, y0); at(p2, x1 + lean, y0); at(p3, x1, y1); at(p4, x0, y1);
    list:AddQuadFilled(p1, p2, p3, p4, fill);
    if ink then list:AddQuad(p1, p2, p3, p4, ink, thick); end
end

-- Words with a hard cel shadow down and to the side, then the words with their edge over it.
local function cel_words(list, c, font, size, words, x, y, color, alpha, drop, shadow)
    if alpha <= .01 then return; end
    imgui.PushFont(font, size);
    local dark = packed(c.outline, alpha);
    text.Packed(list, x + drop, y + drop, packed(shadow or cel.shade, alpha), words, c.edge, dark);
    text.Packed(list, x, y, packed(color, alpha), words, c.edge, dark);
    imgui.PopFont();
end

-- The same pseudo-random numbers every time, for the speed lines and the brush's bristles.
local noise = {};
do
    local seed = 12345;
    for i = 1, 64 do seed = (seed * 1103515245 + 12345) % 2147483648; noise[i] = seed / 2147483648; end
end

-- Side Card: a slanted card snaps in from the edge of the screen (the right edge with the banner
-- aligned right, the left otherwise) at the banner's height, speed lines trailing it. On it, the zone
-- or region on a tag in the accent colour, the name with its cel shadow, and the day and weather; a
-- stripe of the accent down its slanted end and a second, apart from it, the way a title cuts in.
-- Distances in from the screen's edge (u) as x on the screen: mirrored for the right edge.
local side = { right = false, edge = 0 };
local function X(u, width) return side.right and (side.edge - u - (width or 0)) or (side.edge + u); end
-- The card from its far end (off the screen) to its slanted end at tip, moved in by du and down by dy.
local function side_slab(list, back, tip, lean, y0, y1, du, dy, color)
    local l0, l1 = X(back + du), X(tip + du - lean);
    slab(list, math.min(l0, l1), y0 + dy, math.max(l0, l1), y1 + dy, side.right and -lean or lean, color);
end
local function side_card(list, c)
    local S, D, age, a = math.floor(c.title_size * .8 + .5), c.detail_size, c.age, c.alpha;
    local right = c.alignment == 'right';
    local edge = right and (c.screen_w or 0) or 0;
    local accent = accent_of(c);
    local label = c.upper ~= '' and c.upper or (c.toast_label or 'Entering');
    local letters = chars(label:upper());
    local tag_gap = D * .18;
    local tag_w = tracked_width(c.detail_font, D, letters, tag_gap) + D * 1.2;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local pad, lean = S * .5, S * .55;
    local inner = math.max(tag_w + lean * .5, name_w, meta_w);
    local h = pad * .8 + D * 1.3 + D * .35 + name_h + (c.meta ~= '' and D * 1.4 or 0) + pad * .7;
    local stripe = S * .22;
    local w = pad * 2 + inner + lean + stripe;
    local y0, y1 = c.y, c.y + h;
    side.right, side.edge = right, edge;
    local leave = away(c);
    local snap = out_back(age / .55) * (1 - leave);
    local shift = -(w + lean + S) * (1 - snap);
    local tip = w + shift; -- the slanted end, at the top
    local back = -S;       -- the far end, off the screen, so the card's edge is the screen's
    local ink = packed(c.outline, a);
    local thick = math.max(2, math.floor(S / 16 + .5));

    -- The speed lines, above and below the card, trailing it: behind it towards the edge as it comes
    -- in, gone once it has landed; ahead of the edge as it goes back out.
    local leaving = c.leaving or 0;
    local going = leaving > 0 and leave > 0;
    local streak = going and (clamp(leave * 4) * (1 - clamp((leave - .6) / .4))) or (1 - clamp(age / .8));
    if streak > .01 then
        local color = packed(cel.paper, a * .75 * streak);
        local trail = going and -1 or 1;
        for i = 1, 6 do
            local above = i <= 3;
            local yy = above and (y0 - D * (.3 + (i - 1) * .45)) or (y1 + D * (.3 + (i - 4) * .45));
            local len = (w + lean) * (.25 + .5 * noise[i]) * streak;
            local from = tip - lean * (above and 0 or 1) - S * noise[i + 6] * trail;
            list:AddLine(at(p1, X(from), yy), at(p2, X(from - len * trail), yy), color, math.max(1, D / 12));
        end
    end

    -- The hard shadow, the card in two tones (lit above, shaded below: no blend between), the rim of
    -- light along its top, the accent stripe at its end and the ink round it.
    side_slab(list, back, tip, lean, y0, y1, S * .14, S * .14, packed(cel.shade, a * .9));
    side_slab(list, back, tip, lean, y0, y1, 0, 0, packed(cel.body, a * .94));
    local split = y0 + h * .55;
    local tip_split = tip - lean * (split - y0) / h;
    at(p1, X(back), y0); at(p2, X(tip), y0); at(p3, X(tip_split), split); at(p4, X(back), split);
    list:AddQuadFilled(p1, p2, p3, p4, packed(cel.lit, a * .94));
    local rim = math.max(1, math.floor(S / 24 + .5));
    at(p1, X(back), y0 + thick); at(p2, X(tip - lean * thick / h - thick), y0 + thick);
    at(p3, X(tip - lean * (thick + rim) / h - thick), y0 + thick + rim); at(p4, X(back), y0 + thick + rim);
    list:AddQuadFilled(p1, p2, p3, p4, packed(c.rim or cel.rim, a * .85));
    at(p1, X(tip - stripe), y0); at(p2, X(tip), y0); at(p3, X(tip - lean), y1); at(p4, X(tip - lean - stripe), y1);
    list:AddQuadFilled(p1, p2, p3, p4, packed(accent, a));
    at(p1, X(back), y0); at(p2, X(tip), y0); at(p3, X(tip - lean), y1); at(p4, X(back), y1);
    list:AddQuad(p1, p2, p3, p4, ink, thick);
    local cut = a * clamp((age - .35) / .2);
    if cut > .01 then
        local gap, slim = S * .18, S * .12;
        at(p1, X(tip + gap), y0); at(p2, X(tip + gap + slim), y0);
        at(p3, X(tip + gap + slim - lean), y1); at(p4, X(tip + gap - lean), y1);
        list:AddQuadFilled(p1, p2, p3, p4, packed(accent, cut));
        list:AddQuad(p1, p2, p3, p4, packed(c.outline, cut), math.max(1, thick - 1));
    end

    -- The words, on the card as it moves, once it is most of the way in.
    local shown = a * clamp((age - .2) / .3);
    local u = pad + shift;
    local y = y0 + pad * .8;
    if shown > .01 then
        local tag_h = D * 1.3;
        local tx = X(u, tag_w);
        local tag_lean = right and -D * .4 or D * .4;
        slab(list, tx, y, tx + tag_w, y + tag_h, tag_lean, packed(accent, shown), packed(c.outline, shown), math.max(1, thick - 1));
        imgui.PushFont(c.detail_font, D);
        tracked(list, c.detail_font, D, letters, tag_gap, tx + D * .6 + tag_lean / 2, y + D * .12, packed(cel.ink, shown), nil, 0);
        imgui.PopFont();
    end
    y = y + D * 1.3 + D * .35;
    cel_words(list, c, c.title_font, S, c.title, X(u, name_w), y, c.title_color, shown, math.max(2, S * .06));
    y = y + name_h;
    if c.meta ~= '' then line(list, c, c.detail_font, D, c.meta, X(u, meta_w), y + D * .1, c.detail_color, shown); end
    local s0, s1 = X(0), X(tip + S * .5);
    reach(math.max(0, math.min(s0, s1)), y0, math.max(s0, s1), y1);
end

-- A four-pointed glint: a long thin diamond each way, pale, with the accent at its heart.
local function glint(list, x, y, r, color, heart, alpha)
    local thin = r * .16;
    list:AddQuadFilled(at(p1, x, y - r), at(p2, x + thin, y), at(p3, x, y + r), at(p4, x - thin, y), packed(color, alpha));
    list:AddQuadFilled(at(p1, x - r, y), at(p2, x, y - thin), at(p3, x + r, y), at(p4, x, y + thin), packed(color, alpha));
    list:AddCircleFilled(at(p1, x, y), thin * 1.2, packed(heart, alpha), 12);
end

-- Episode Title: as an anime's episode title card. A slanted slash in the accent colour wipes across
-- behind the name, its shadow tone under it; the name slides in over it and stops, with its cel
-- shadow; a glint flashes at the slash's end; the region on a dark tag above, the day and weather under.
local function episode(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local upper = chars(c.upper:upper());
    local upper_gap = D * .3;
    local upper_w = #upper > 0 and tracked_width(c.detail_font, D, upper, upper_gap) + D * 1.4 or 0;
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local lean = S * .4;
    local band_w = name_w + S * 1.4;
    local block = math.max(band_w + lean, upper_w, meta_w);
    local x0 = left_of(c, block);
    local y = c.y;
    local thick = math.max(2, math.floor(S / 18 + .5));

    -- The region's tag, popping in once the slash is across.
    if #upper > 0 then
        local shown = a * clamp((age - .45) / .25);
        if shown > .01 then
            local pop = out_back((age - .45) / .35);
            local th = D * 1.35;
            local tx = x0 + S * .3;
            slab(list, tx, y + th * (1 - pop), tx + upper_w, y + th, D * .45, packed(cel.ink, shown * .92));
            local rim = packed(accent_of(c), shown);
            list:AddLine(at(p1, tx + D * .45, y + th * (1 - pop)), at(p2, tx + upper_w + D * .45, y + th * (1 - pop)), rim, math.max(1, D / 10));
            imgui.PushFont(c.detail_font, D);
            tracked(list, c.detail_font, D, upper, upper_gap, tx + D * .7, y + D * .15 + th * (1 - pop), packed(cel.paper, shown), nil, 0);
            imgui.PopFont();
        end
        y = y + D * 1.35 + D * .4;
    end

    -- The slash: from the left, its shadow tone first and offset, then the accent, inked, a rim of light on top.
    local accent = accent_of(c);
    local grow = out_cubic(age / .45);
    local bx = x0;
    local by0, by1 = y + name_h * .38, y + name_h * 1.05;
    local reach_x = bx + band_w * grow;
    if grow > .01 then
        local off = S * .12;
        slab(list, bx + off, by0 + off, reach_x + off, by1 + off, lean, packed(cel.shade, a * .95));
        slab(list, bx, by0, reach_x, by1, lean, packed(accent, a), packed(c.outline, a), thick);
        local rim = math.max(1, math.floor(S / 26 + .5));
        local k = lean * (thick + rim) / (by1 - by0);
        list:AddLine(at(p1, bx + lean - k + thick, by0 + thick + rim / 2), at(p2, reach_x + lean - k - thick, by0 + thick + rim / 2),
            packed(c.rim or cel.rim, a * .8), rim);
    end

    -- The name: slides in from the right and stops, a little past and back.
    local t = (age - .15) / .5;
    local shown = a * clamp(t / .6);
    local slide = (1 - out_back(t)) * S * 1.5;
    local nx = bx + S * .55 + slide;
    cel_words(list, c, c.title_font, S, c.title, nx, y, c.title_color, shown, math.max(2, S * .07), cel.ink);
    local bottom = by1 + S * .12;

    -- The glint at the slash's end.
    local g = (age - .55) / .7;
    if g > 0 and g < 1 then
        glint(list, bx + band_w + lean * .6, by0 + (by1 - by0) * .2, S * .5 * math.sin(g * math.pi), cel.paper, accent, a);
    end

    if c.meta ~= '' then
        local later = a * clamp((age - .7) / .5);
        line(list, c, c.detail_font, D, c.meta, bx + band_w - meta_w, bottom + D * .35, c.detail_color, later);
        bottom = bottom + D * 1.6;
    end
    reach(x0, c.y, x0 + block, bottom);
end

-- Ink Brush: a stroke of ink painted across from the left, its bristles ragged at the start, tapering
-- at the end; the name in pale letters over it; a red seal stamped at its end
-- with the kanji of the zone's Japanese name, the first two (森区 for Windurst Woods), or its first
-- character when it has none; the English name's first letter without a Japanese font.
local BRISTLES = 16;
-- The seal's characters: up to two kanji from the name (in UTF-8 a kanji's first byte is E4 to E9).
local seal_marks = {};
local function seal_of(ja)
    local found = seal_marks[ja];
    if not found then
        found = {};
        for _, ch in ipairs(chars(ja)) do
            local b = ch:byte(1);
            if #ch == 3 and b >= 0xE4 and b <= 0xE9 and #found < 2 then found[#found + 1] = ch; end
        end
        if #found == 0 then found[1] = chars(ja)[1]; end
        seal_marks[ja] = found;
    end
    return found;
end
local function brush(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local name_w, name_h = measure(c.title_font, S, c.title);
    local upper_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local meta_w = c.meta ~= '' and measure(c.detail_font, D, c.meta) or 0;
    local R = math.floor(S * 1.05 + .5);
    local stroke_w = name_w + S * 2.6;
    local block = math.max(stroke_w + R * .6, upper_w + S, meta_w + S);
    local x0 = left_of(c, block);
    local y = c.y;

    if c.upper ~= '' then
        line(list, c, c.detail_font, D, c.upper, x0 + S * .6, y, c.detail_color, a * clamp((age - .5) / .6));
        y = y + D * 1.4;
    end

    -- The stroke: its bristles one under another, each its own length and start, painted in time.
    local T = name_h * 1.25;
    local top = y + name_h / 2 - T / 2;
    local paint = out_cubic(age / .75);
    local each = T / BRISTLES;
    local solid, clear = packed(cel.ink, a * .86), packed(cel.ink, 0);
    for i = 1, BRISTLES do
        local edge_row = math.abs((i - .5) / BRISTLES - .5) * 2; -- 0 in the middle, 1 at the edges
        local start = x0 + S * .5 * noise[i] * (.4 + edge_row);
        local finish = x0 + stroke_w * (.92 + .08 * noise[i + 16]) - S * .6 * edge_row * edge_row;
        local stop = start + (finish - start) * paint;
        local tail = math.min(S * .6, (stop - start) * .4);
        local by0 = top + (i - 1) * each;
        local by1 = by0 + each + 1;
        if stop - start > 1 then
            if stop - tail > start then list:AddRectFilled(at(p1, start, by0), at(p2, stop - tail, by1), solid); end
            list:AddRectFilledMultiColor(at(p1, math.max(start, stop - tail), by0), at(p2, stop, by1), solid, clear, clear, solid);
        end
    end

    -- The name over it, in the paper's colour with the ink's edge, written as the brush passes.
    local shown = a * clamp((age - .25) / .5);
    if shown > .01 then
        imgui.PushFont(c.title_font, S);
        text.Packed(list, x0 + S * .9, y, packed(cel.paper, shown), c.title, c.edge, packed(c.outline, shown));
        imgui.PopFont();
    end

    -- The seal: stamped down at the stroke's end, from large to its own size.
    local st = (age - .7) / .35;
    if st > 0 then
        local r = R * (1 + .7 * (1 - out_back(st)));
        local stamp = a * clamp(st * 2);
        local sx, sy = x0 + stroke_w - R * .1, top - R * .25;
        local corner = r * .12;
        list:AddRectFilled(at(p1, sx + r * .06, sy + r * .08), at(p2, sx + r * 1.06, sy + r * 1.08), packed(c.outline, stamp * .45), corner);
        list:AddRectFilled(at(p1, sx, sy), at(p2, sx + r, sy + r), packed(cel.seal, stamp * .95), corner);
        local inset = math.max(2, r * .08);
        list:AddRect(at(p1, sx + inset, sy + inset), at(p2, sx + r - inset, sy + r - inset), packed(cel.paper, stamp * .9), corner * .6, 0, math.max(1, r / 22));
        local ja = (c.kanji_font and c.zone_ja and c.zone_ja ~= '') and seal_of(c.zone_ja) or nil;
        if ja and not M.vertical(ja) then ja = nil; end
        local mark = packed(cel.paper, stamp);
        if ja and #ja >= 2 and st >= 1 then
            local K = math.floor(r * .4 + .5);
            imgui.PushFont(c.kanji_font, K);
            for j = 1, 2 do
                local ch = ja[j];
                at(p1, sx + (r - width_of(c.kanji_font, K, ch)) / 2, sy + r * .1 + (j - 1) * K);
                list:AddText(p1, mark, ch);
            end
            imgui.PopFont();
        elseif st >= 1 then
            local ch = ja and ja[1] or chars(c.title)[1] or '';
            local font = ja and c.kanji_font or c.title_font;
            local K = math.floor(r * .62 + .5);
            imgui.PushFont(font, K);
            local _, kh = imgui.CalcTextSize(ch);
            at(p1, sx + (r - width_of(font, K, ch)) / 2, sy + (r - (kh or K)) / 2);
            list:AddText(p1, mark, ch);
            imgui.PopFont();
        end
    end
    local bottom = top + T + D * .4;
    if c.meta ~= '' then
        line(list, c, c.detail_font, D, c.meta, x0 + S * .9, bottom, c.detail_color, a * clamp((age - .8) / .5));
        bottom = bottom + D * 1.3;
    end
    reach(x0, math.min(c.y, top - R * .25), x0 + block, bottom);
end

-- Discovery: the first time an area is come to, a ring bursts behind it, NEW AREA DISCOVERED over
-- its name, and under them the zone with a pip for each of its areas, those found lit, the new one
-- pulsing. c.discovery is { count, total }; more areas than twenty, and the count alone is written.
local found_colors = { gold = { 1, .85, .54, 1 }, glow = { 1, .73, .29, 1 }, off = { 1, 1, 1, .2 } };
local DISCOVERED = chars('NEW AREA DISCOVERED');
local function discovery(list, c)
    local S, D, age, a = c.title_size, c.detail_size, c.age, c.alpha;
    local found = c.discovery or { count = 1, total = 1 };
    local label_gap = D * .45;
    local label_w = tracked_width(c.detail_font, D, DISCOVERED, label_gap);
    local name_w, name_h = measure(c.title_font, S, c.title);
    local tally = ('%d / %d'):format(found.count, found.total);
    local tally_w = measure(c.detail_font, D, tally);
    local zone_w = c.upper ~= '' and measure(c.detail_font, D, c.upper) or 0;
    local pip = D * .32;
    local pips = found.total <= 20 and found.total or 0;
    local pips_w = pips > 0 and (pips * pip * 2.6 - pip * .6) or 0;
    local row_w = zone_w + (zone_w > 0 and D or 0) + pips_w + (pips > 0 and D or 0) + tally_w;
    local block = math.max(label_w, name_w, row_w);
    local cx = left_of(c, block) + block / 2;
    local y = c.y;

    -- The ring: from small and bright to wide and gone.
    local t = clamp(age / 1.3);
    if t < 1 then
        local R = S * 2;
        local r = R * (.2 + 1.4 * out_cubic(t));
        local ring = a * (1 - t);
        local cy = y + D * 1.6 + name_h / 2;
        list:AddCircle(at(p1, cx, cy), r, packed(found_colors.glow, ring * .5), 48, math.max(2, S * .22 * (1 - t)));
        list:AddCircle(at(p1, cx, cy), r, packed(found_colors.gold, ring), 48, math.max(1, S * .06 * (1 - t) + 1));
    end
    local shown = a * clamp((age - .3) / .8);
    imgui.PushFont(c.detail_font, D);
    tracked(list, c.detail_font, D, DISCOVERED, label_gap, cx - label_w / 2, y, packed(found_colors.gold, shown), packed(c.outline, shown), c.edge);
    imgui.PopFont();
    y = y + D * 1.6;
    line(list, c, c.title_font, S, c.title, cx - name_w / 2, y, c.title_color, shown);
    y = y + name_h + D * .5;

    local later = a * clamp((age - .9) / .8);
    local x = cx - row_w / 2;
    if zone_w > 0 then
        line(list, c, c.detail_font, D, c.upper, x, y, c.detail_color, later);
        x = x + zone_w + D;
    end
    if pips > 0 then
        local my = y + D * .6;
        for i = 1, pips do
            local lit = i <= found.count;
            local size = pip;
            if i == found.count then size = pip * (1 + .8 * math.max(0, math.sin(clamp((age - 1.4) / 1.5) * math.pi * 3))); end
            local color = lit and found_colors.gold or found_colors.off;
            local px = x + pip + (i - 1) * pip * 2.6;
            list:AddQuadFilled(at(p1, px, my - size), at(p2, px + size, my), at(p3, px, my + size), at(p4, px - size, my), packed(color, later));
            if lit then list:AddQuad(at(p1, px, my - size), at(p2, px + size, my), at(p3, px, my + size), at(p4, px - size, my), packed(c.outline, later * .7), 1); end
        end
        x = x + pips_w + D;
    end
    line(list, c, c.detail_font, D, tally, x, y, c.detail_color, later);
    y = y + D * 1.4;
    reach(cx - block / 2, c.y, cx + block / 2, y);
end

local draws = { titlecard = title_card, pennant = pennant, kanji = kanji,
    reveal = reveal, window = classic_window, element = elemental, kind = kind_frames,
    seal = seal, atlas = atlas, toast = toast, sidecard = side_card, episode = episode, brush = brush,
    discovery = discovery };

function M.draw(id, list, c)
    local draw = draws[id];
    if not draw then return false; end
    if c.backdrop and last.set and last.id == id and last.title == c.title and last.upper == c.upper and last.meta == c.meta then
        local D = c.detail_size;
        M.backdrop(list, last.x0 - D, last.y0 - D * .5, last.x1 + D, last.y1 + D * .5, c.backdrop_soft, c.alpha * c.backdrop_opacity);
    end
    box.set = false;
    draw(list, c);
    last.set = box.set;
    if box.set then
        last.x0, last.y0, last.x1, last.y1 = box.x0, box.y0, box.x1, box.y1;
        last.id, last.title, last.upper, last.meta = id, c.title, c.upper, c.meta;
    end
    return true;
end

return M;
