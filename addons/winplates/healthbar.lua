-- HP and cast bars share the active text atlas's white pixel: no extra texture slot or asset. A
-- Rounded or Slanted Bar Shape draws its ends from the last cell of the signs' sheet (special.lua's
-- slot, assets/make_special_sheet.py), and is drawn Square while that sheet is not loaded.
--
--   healthbar.Begin(white, now, edgeOpacity, options, sheet) each frame: optional {u,v} from the
--                          active text atlas; otherwise the font's white pixel is looked for afresh;
--                          the bars' outline at edgeOpacity (Text Outline Opacity, nil as it is); the
--                          bars' looks read from options (nil: as 1.93 drew them); sheet, whether the
--                          signs' sheet is loaded for the ends of a Rounded or Slanted bar
--   healthbar.WantsSheet(options) whether the bars need the signs' sheet this frame
--   healthbar.ConfigureOutline(options, size, scale, fit, name, dark) for each name: Bar Outline's
--                          thickness, fading with the name as Text Outline's does; name, for Target
--                          Emphasis (the player's target's bars larger, in a white frame); dark, the
--                          colour of the name's edge as BeginName is given it (black without)
--   healthbar.Bar(left, right, under, scale, fraction, color, width, height, backdrop, trail)
--                         shared HP/cast geometry; returns the foot or unchanged under. trail, the
--                         part a Damage Trail still shows, 0 to 1, or nil
--   healthbar.Write(name, entities, left, right, under, scale, color, width, height, full, set, fit, opacity)
--                         the bar under a name, between the plugin's BeginName and EndName; returns
--                         the foot of it, or under where there is none. set, fit and opacity are the
--                         name's letters, for HP Percent
--   healthbar.SetLabels(measure, write) the letters' measure (set, words, fit -> width, low, high)
--                         and writer (set, words, pen, top, fit, opacity), given once by custom.lua
--   healthbar.Preview     { false }: while true and its checkbox is being drawn (PreviewVisible),
--                         every name that can have a bar has one, going down and up again
--   healthbar.previewing  whether this frame is showing the preview
--   healthbar.Shadings, Shapes, Percents, Fits   the dropdowns' choices
local imgui = require('imgui');
local bit = require('bit');
local nameplates = require('winxi.nameplates');
local outline = require('outline');
local special = require('special');
local healthbar = {};

healthbar.Shadings = {
    { key = 'none', label = 'None' }, { key = 'soft', label = 'Soft' }, { key = 'strong', label = 'Strong' },
};
healthbar.Shapes = {
    { key = 'square', label = 'Square' }, { key = 'rounded', label = 'Rounded' }, { key = 'slanted', label = 'Slanted' },
};
healthbar.Percents = {
    { key = 'none', label = 'None' }, { key = 'beside', label = 'Beside' }, { key = 'inside', label = 'Inside' },
};
-- Fit To (1.95): Off, Bar Width under the whole line; Name, as wide as the name and its letter; Whole
-- Line, as wide as everything its line writes
healthbar.Fits = {
    { key = 'off', label = 'Off' }, { key = 'name', label = 'Name' }, { key = 'line', label = 'Whole Line' },
};

-- Session-only, never part of saved settings: as castbar.Preview
healthbar.Preview = { false };
healthbar.previewing = false;
local previewUntil, previewStart, frameNow = 0, nil, 0;
local PREVIEW_PERIOD = 6; -- seconds for a bar to empty and fill again

function healthbar.PreviewVisible(now)
    if healthbar.Preview[1] then
        previewStart = previewStart or now;
        previewUntil = now + 0.25; -- renew only while this control is being drawn
    else previewUntil, previewStart = 0, nil; end
end

-- Where the white pixel is in the font's texture, asked of imgui once a frame and for the first bar;
-- and again if imgui's function for it is another (a test's stand-in)
local whiteU, whiteV, whiteOf = nil, nil, nil;
local activeWhite, activeEdge, activeRadius, activeWeight, activeDark = nil, nil, 0, 1, 0xFF000000;

-- The looks, read from the settings each frame (Begin); as 1.93 drew them until then
local SQUARE, ROUNDED, SLANTED = 0, 1, 2;
local SLANT = 0.4452; -- tan(24 degrees): how far a Slanted bar's top leans to the right, for its height
local FRAME, BACKDROP, CAST_BACKDROP = 0xFF101010, 0xFF483030, 0xFF203048;
local look = {
    shape = SQUARE, bands = nil, frame = FRAME, backdrop = BACKDROP, castBackdrop = CAST_BACKDROP,
    emphasis = false, targetScale = 1.25, trail = false, percent = 'none', textScale = 0.75, castHeight = 1,
};
local activeTarget = false; -- the name being drawn is the player's target (Target Emphasis)
-- The shadow under a name's edge, as the plugin draws it (NameGeometry.h): this far under the halo's
-- foot, this much of the edge's opacity
local SHADOW_DROP, SHADOW_OPACITY = 0.75, 0.35;

-- Fill Shading: bands of the fill from its top, each { from, to, how much lighter (or darker, below 0) }
local BANDS = {
    soft = { { 0, 1 / 3, 0.22 }, { 1 / 3, 2 / 3, 0 }, { 2 / 3, 1, -0.22 } },
    strong = { { 0, 0.25, 0.42 }, { 0.25, 0.5, 0.16 }, { 0.5, 0.75, 0 }, { 0.75, 1, -0.38 } },
};
local TRAIL_TINT = 0.55;     -- how pale a Damage Trail is: this much of the way to white
local TRAIL_HOLD, TRAIL_DRAIN = 0.4, 0.6; -- seconds it holds, then takes to drain
local TRAIL_MAX = 256;       -- entities remembered at once, as the cast records
healthbar.TrailHold, healthbar.TrailDrain, healthbar.TrailMax = TRAIL_HOLD, TRAIL_DRAIN, TRAIL_MAX;

-- The ends' places in the last cell of the signs' sheet (make_special_sheet.py's SHAPES): for each
-- copy its height, Rounded's two halves of a disc and Slanted's two ends, each u0, u1, v0, v1, half
-- a texel in from every side so that no neighbour is sampled; and a texel solid all through, for the
-- bar's middle
local SHEET_W, SHEET_H = 256, 128;
local CELL_X, CELL_Y = 192, 64;
local function region(x, y, w, h, u0inset, u1inset)
    return { (CELL_X + x + u0inset) / SHEET_W, (CELL_X + x + w - u1inset) / SHEET_W,
        (CELL_Y + y + 0.5) / SHEET_H, (CELL_Y + y + h - 0.5) / SHEET_H };
end
local function copy(x, y, size)
    local slant = math.floor(size * SLANT + 0.5);
    return { size = size,
        [ROUNDED] = { region(x, y, size / 2, size, 0.5, 0), region(x + size / 2, y, size / 2, size, 0, 0.5) },
        [SLANTED] = { region(x + size + 1, y, slant, size, 0.5, 0.5), region(x + size + slant + 2, y, slant, size, 0.5, 0.5) } };
end
local COPIES = { copy(34, 34, 8), copy(1, 34, 16), copy(1, 0, 32) };
local SOLID_U, SOLID_V = (CELL_X + 1 + 16.5) / SHEET_W, (CELL_Y + 16.5) / SHEET_H;
healthbar.Sheet = { Copies = COPIES, SolidU = SOLID_U, SolidV = SOLID_V, Slant = SLANT };

-- Damage Trail: by server id, { index, hp, top, at, seen }; bounded, the least lately seen let go
local trails, trailCount = {}, 0;
local spare = nil; -- a record let go of, to be used again

local labelMeasure, labelWrite = nil, nil;
function healthbar.SetLabels(measure, write) labelMeasure, labelWrite = measure, write; end

-- "0%" to "100%", made once
local PERCENT = {};
for i = 0, 100 do PERCENT[i] = i .. '%'; end

local function channel(value)
    value = tonumber(value) or 0;
    if value ~= value then value = 0; end
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5);
end
local function argb(color, fallback)
    if type(color) ~= 'table' then return fallback; end
    return channel(color[4]) * 0x1000000 + channel(color[1]) * 0x10000 + channel(color[2]) * 0x100 + channel(color[3]);
end
-- lighter (amount above 0, toward white) or darker (below 0); the alpha kept
local function tint(color, amount)
    local a = math.floor(color / 0x1000000);
    local r, g, b = math.floor(color / 0x10000) % 256, math.floor(color / 0x100) % 256, color % 256;
    if amount > 0 then
        r, g, b = r + (255 - r) * amount, g + (255 - g) * amount, b + (255 - b) * amount;
    else
        r, g, b = r * (1 + amount), g * (1 + amount), b * (1 + amount);
    end
    return a * 0x1000000 + math.floor(r + 0.5) * 0x10000 + math.floor(g + 0.5) * 0x100 + math.floor(b + 0.5);
end
healthbar.Tint = tint;

local function forgetTrails()
    if trailCount > 0 then trails, trailCount = {}, 0; end
end
healthbar.ForgetTrails = forgetTrails;

-- whether the bars need the signs' sheet this frame: a Rounded or Slanted one is to be drawn
function healthbar.WantsSheet(options)
    local shape = options.barShape and options.barShape[1];
    return (shape == 'rounded' or shape == 'slanted')
        and ((options.showHealthBar and options.showHealthBar[1]) or (options.showCastBar and options.showCastBar[1])) or false;
end

function healthbar.Begin(white, now, edgeOpacity, options, sheet)
    activeWhite, activeEdge = white, edgeOpacity;
    whiteU, whiteV = nil, nil;
    frameNow = now or 0;
    local was = healthbar.previewing;
    healthbar.previewing = healthbar.Preview[1] and previewStart ~= nil and frameNow <= previewUntil or false;
    if was ~= healthbar.previewing then forgetTrails(); end -- the preview's HP is no real loss
    activeTarget = false;
    if options == nil then return; end
    local shape = options.barShape and options.barShape[1];
    look.shape = sheet and (shape == 'rounded' and ROUNDED or shape == 'slanted' and SLANTED) or SQUARE;
    look.bands = BANDS[options.barShading and options.barShading[1]];
    look.frame = argb(options.barFrameColor, FRAME);
    look.backdrop = argb(options.barBackdropColor, BACKDROP);
    look.castBackdrop = argb(options.castBackdropColor, CAST_BACKDROP);
    look.emphasis = options.barTargetEmphasis ~= nil and options.barTargetEmphasis[1] == true;
    look.targetScale = (tonumber(options.barTargetScale and options.barTargetScale[1]) or 125) / 100;
    local trail = options.healthBarTrail ~= nil and options.healthBarTrail[1] == true;
    if look.trail and not trail then forgetTrails(); end
    look.trail = trail;
    look.percent = options.healthBarPercent and options.healthBarPercent[1] or 'none';
    look.textScale = (tonumber(options.castTimerScale and options.castTimerScale[1]) or 75) / 100;
    look.castHeight = (tonumber(options.castBarHeight and options.castBarHeight[1]) or 100) / 100;
end

-- The cast bar's own: its backdrop and its height, a part of the health bar's
function healthbar.CastBackdrop() return look.castBackdrop; end
function healthbar.CastHeight(height) return (height or 6) * look.castHeight; end

-- As icons.ConfigureOutline: whole render-target pixels, no thicker than the letters allow, fading
-- with a distant name unless Solid Far Outlines is on
function healthbar.ConfigureOutline(options, size, scale, fit, name, dark)
    activeDark = dark or 0xFF000000;
    local width = math.max(0, math.min(3, options.barOutline and options.barOutline[1] or 1));
    activeRadius, activeWeight = outline.Of(width, size, scale, fit, options.outlineSolidFar ~= nil and options.outlineSolidFar[1] == true);
    activeTarget = look.emphasis and name ~= nil and bit.band(name.Flags, nameplates.Flag.Target) ~= 0 or false;
end

-- The preview's HP for a name: down from full to empty and back, each name a little apart from the
-- next; with Damage Trail on, down in four blows, so that the trail can be seen
local function previewHP(index)
    local at = ((frameNow - (previewStart or frameNow)) + (index or 0) * 0.37) % PREVIEW_PERIOD / PREVIEW_PERIOD;
    if look.trail and at < 0.5 then
        return 100 - 25 * math.floor(at * 8);
    end
    return math.floor((at < 0.5 and 1 - at * 2 or (at - 0.5) * 2) * 100 + 0.5);
end

local function whitePixel()
    if activeWhite then return activeWhite.u, activeWhite.v; end
    local binding = imgui.GetFontTexUvWhitePixel or false;
    if (whiteU ~= nil and whiteOf == binding) then return whiteU, whiteV; end
    whiteOf = binding;
    local u, v;
    if (imgui.GetFontTexUvWhitePixel ~= nil) then
        u, v = imgui.GetFontTexUvWhitePixel();
        if (u ~= nil and type(u) ~= 'number') then u, v = u.x, u.y; end
    else
        local font = imgui.GetFont();
        local white = font and font.ContainerAtlas and font.ContainerAtlas.TexUvWhitePixel;
        if (white ~= nil) then u, v = white.x, white.y; end
    end
    if (type(u) ~= 'number' or type(v) ~= 'number') then return nil; end
    whiteU, whiteV = u, v;
    return u, v;
end

-- The white pixel of the font's texture (the plugin's slot 0), for a solid quad: u, v, or nil
healthbar.WhitePixel = whitePixel;

-- One piece of a shaped bar, px0 to px1 across, with its texture u0 to u1 across it: the part of it
-- between a and b drawn, its texture cut to match
local function piece(px0, px1, a, b, y0, y1, u0, u1, v0, v1, color)
    local x0, x1 = px0 > a and px0 or a, px1 < b and px1 or b;
    if x1 <= x0 or y1 <= y0 then return; end
    local span = px1 - px0;
    nameplates.Quad(x0, y0, x1, y1, u0 + (u1 - u0) * (x0 - px0) / span, v0, u0 + (u1 - u0) * (x1 - px0) / span, v1,
        color, special.Slot, false, nil, true);
end

-- A Rounded or Slanted shape filling x0 to x1 and top to bottom: rows y0 to y1 of it, between a and
-- b across. Its two ends come from the sheet's copy nearest its height, its middle from a solid texel.
-- Each piece is a soft rectangle, its edges smooth however Lens turns the bar. A soft edge is half
-- there where two pieces meet, so the middle goes a pixel under each end, where the end is solid: no
-- seam. Not where the colour is well see-through, which would show the pixel twice.
local function shape(x0, x1, top, bottom, y0, y1, a, b, color)
    local height = bottom - top;
    if height <= 0 then return; end
    local ends = COPIES[height <= 11 and 1 or (height <= 22 and 2 or 3)][look.shape];
    local cap = look.shape == ROUNDED and height * 0.5 or height * SLANT;
    if cap * 2 > x1 - x0 then cap = (x1 - x0) * 0.5; end
    local f0, f1 = (y0 - top) / height, (y1 - top) / height;
    local left, right = ends[1], ends[2];
    piece(x0, x0 + cap, a, b, y0, y1, left[1], left[2],
        left[3] + (left[4] - left[3]) * f0, left[3] + (left[4] - left[3]) * f1, color);
    if x1 - cap > x0 + cap then
        local under = color >= 0xC0000000 and 1 or 0;
        piece(x0 + cap - under, x1 - cap + under, a, b, y0, y1, SOLID_U, SOLID_U, SOLID_V, SOLID_V, color);
    end
    piece(x1 - cap, x1, a, b, y0, y1, right[1], right[2],
        right[3] + (right[4] - right[3]) * f0, right[3] + (right[4] - right[3]) * f1, color);
end

-- The fill, from ix0 to its end, in Fill Shading's bands (or one, without): Square as soft rectangles
-- (their rows on whole pixels, so no seam between them), a shape's as its pieces
local function fill(ix0, ix1, iy0, iy1, finish, color, u, v)
    local bands = look.bands;
    if look.shape == SQUARE then
        if bands == nil then
            nameplates.Quad(ix0, iy0, finish, iy1, u, v, u, v, color, 0, false, nil, true);
            return;
        end
        local rows = iy1 - iy0;
        for i = 1, #bands do
            local band = bands[i];
            local y0, y1 = iy0 + math.floor(band[1] * rows + 0.5), iy0 + math.floor(band[2] * rows + 0.5);
            if y1 > y0 then
                -- a pixel under the band below, which is drawn after it: no seam where Lens turns the bar
                if i < #bands and y1 < iy1 then y1 = y1 + 1; end
                nameplates.Quad(ix0, y0, finish, y1, u, v, u, v, band[3] == 0 and color or tint(color, band[3]), 0, false, nil, true);
            end
        end
        return;
    end
    if bands == nil then
        shape(ix0, ix1, iy0, iy1, iy0, iy1, ix0, finish, color);
        return;
    end
    local rows = iy1 - iy0;
    for i = 1, #bands do
        local band = bands[i];
        local y0, y1 = iy0 + math.floor(band[1] * rows + 0.5), iy0 + math.floor(band[2] * rows + 0.5);
        if y1 > y0 then
            if i < #bands and y1 < iy1 then y1 = y1 + 1; end
            shape(ix0, ix1, iy0, iy1, y0, y1, ix0, finish, band[3] == 0 and color or tint(color, band[3]));
        end
    end
end

-- The last bar's place, for the HP Percent beside or in it (and the tests): x, y, width, height
healthbar.last = { x = 0, y = 0, w = 0, h = 0 };

-- Shared HP/cast geometry and white pixel, with identical origins and dimensions. minHeight, when
-- given, the least it is tall (HP Percent Inside's letters)
local function bar(left, right, under, scale, fraction, color, width, height, backdrop, trail, minHeight)
    local frameColor = look.frame;
    if activeTarget then
        scale = scale * look.targetScale;
        frameColor = 0xFFFFFF + math.floor(frameColor / 0x1000000) * 0x1000000; -- white, as solid as Frame Colour
    end
    local border = math.max(1, math.floor(scale + 0.5));
    width = math.max(3 * border, math.floor((width or 60) * scale + 0.5));
    local x = math.floor((left + right - width) * 0.5);
    local y = math.floor(under + math.max(1, math.floor(2 * scale + 0.5)) + 0.5);
    local h = math.max(3 * border, math.floor((height or 6) * scale + 0.5));
    if minHeight ~= nil and h < minHeight then h = minHeight; end
    local u, v = whitePixel();
    if (u == nil) then return under; end
    local last = healthbar.last;
    last.x, last.y, last.w, last.h = x, y, width, h;
    -- The plugin feathers these edges in final render-target pixels, AFTER Lens
    -- correction. Keep the fill endpoint fractional for accurate low HP coverage.
    -- Bar Outline (its own radius, so it holds with Text Outline None; at Text Outline Opacity) is the
    -- bar's shape again in the name's dark, larger by the radius all round, under the frame, with the
    -- shadow a name's edge has under that: soft rectangles as every other layer is. An edged quad's
    -- halo is hard copies of it, and a hard edge shows steps wherever Lens turns the bar.
    local radius = activeRadius;
    local edgeOpacity = activeWeight < 1 and (activeEdge or 1) * activeWeight or activeEdge;
    backdrop = backdrop or look.backdrop;
    color = color or 0xFFFFFFFF;
    local halo, shadow = nil, nil;
    if radius > 0 then
        local solid = math.floor(activeDark / 0x1000000) / 255 * math.floor(frameColor / 0x1000000) / 255 * (edgeOpacity or 1);
        local ink = activeDark % 0x1000000;
        -- the halo was copies over one another: as solid as two of them
        local over = math.floor((1 - (1 - solid) * (1 - solid)) * 255 + 0.5);
        local below = math.floor(solid * SHADOW_OPACITY * 255 + 0.5);
        if over > 0 then halo = ink + over * 0x1000000; end
        if below > 0 then shadow = ink + below * 0x1000000; end
    end
    local ix0, iy0, ix1, iy1;
    if look.shape == SQUARE then
        if shadow ~= nil then
            nameplates.Quad(x, y + radius + SHADOW_DROP, x + width, y + h + radius + SHADOW_DROP, u, v, u, v, shadow, 0, false, nil, true);
        end
        if halo ~= nil then
            nameplates.Quad(x - radius, y - radius, x + width + radius, y + h + radius, u, v, u, v, halo, 0, false, nil, true);
        end
        nameplates.Quad(x, y, x + width, y + h, u, v, u, v, frameColor, 0, false, nil, true);
        nameplates.Quad(x + border, y + border, x + width - border, y + h - border,
            u, v, u, v, backdrop, 0, false, nil, true);
        ix0, iy0, ix1, iy1 = x + border, y + border, x + width - border, y + h - border;
    else
        if shadow ~= nil then
            local drop = radius + SHADOW_DROP;
            shape(x, x + width, y + drop, y + h + drop, y + drop, y + h + drop, -math.huge, math.huge, shadow);
        end
        if halo ~= nil then
            -- out by the radius all round: a Slanted bar's sides parallel to the frame's
            local out = look.shape == SLANTED and radius * (1 + SLANT) or radius;
            shape(x - out, x + width + out, y - radius, y + h + radius, y - radius, y + h + radius, -math.huge, math.huge, halo);
        end
        shape(x, x + width, y, y + h, y, y + h, -math.huge, math.huge, frameColor);
        -- inside the frame by the border all round: a Slanted bar's sides are parallel to the frame's
        local inset = look.shape == SLANTED and border * (1 + SLANT) or border;
        ix0, iy0, ix1, iy1 = x + inset, y + border, x + width - inset, y + h - border;
        shape(ix0, ix1, iy0, iy1, iy0, iy1, -math.huge, math.huge, backdrop);
    end
    local finish = x + border + (width - 2 * border) * math.min(1, fraction);
    if look.shape ~= SQUARE then finish = ix0 + (ix1 - ix0) * math.min(1, fraction); end
    -- Damage Trail: what was lost lately, pale, behind the fill's end
    if trail ~= nil and trail > fraction then
        local pale = tint(color, TRAIL_TINT);
        local trailEnd = ix0 + (ix1 - ix0) * math.min(1, trail);
        if look.shape == SQUARE then
            nameplates.Quad(fraction > 0 and math.max(ix0, finish - 1) or ix0, iy0, trailEnd, iy1, u, v, u, v, pale, 0, false, nil, true);
        else
            shape(ix0, ix1, iy0, iy1, iy0, iy1, fraction > 0 and math.max(ix0, finish - 1) or ix0, trailEnd, pale);
        end
    end
    if (fraction > 0) then
        fill(ix0, ix1, iy0, iy1, finish, color, u, v);
    end
    return y + h;
end

function healthbar.Bar(left, right, under, scale, fraction, color, width, height, backdrop, trail)
    return bar(left, right, under, scale, fraction, color, width, height, backdrop, trail, nil);
end

-- Damage Trail: where the trail of this name's bar is, in HP (above hp while it shows), by its record.
-- A new one, or one whose entity index is another's now, starts with no trail; HP rising ends it.
local function trailOf(name, hp)
    local id = name.ServerId;
    local known = trails[id];
    if known == nil then
        -- only as a new one is first seen, and only once TRAIL_MAX are kept: never every frame
        if trailCount >= TRAIL_MAX then
            local oldest, when = nil, nil;
            for key, entry in pairs(trails) do
                if when == nil or entry.seen < when then oldest, when = key, entry.seen; end
            end
            spare = trails[oldest];
            trails[oldest] = nil;
            trailCount = trailCount - 1;
        end
        trailCount = trailCount + 1;
        known = spare or {};
        spare = nil;
        known.index = nil;
        trails[id] = known;
    end
    if known.index ~= name.EntityIndex then
        known.index, known.hp, known.top, known.at = name.EntityIndex, hp, hp, frameNow;
    end
    known.seen = frameNow;
    -- where it shows now, before this frame's HP is taken in
    local shown = known.top;
    local since = frameNow - known.at;
    if since >= TRAIL_HOLD + TRAIL_DRAIN then
        shown = known.hp;
    elseif since > TRAIL_HOLD then
        shown = known.top - (known.top - known.hp) * (since - TRAIL_HOLD) / TRAIL_DRAIN;
    end
    if hp < known.hp then
        known.top, known.at = math.max(shown, known.hp), frameNow; -- a blow: hold from where it is
        shown = known.top;
    elseif hp > known.hp then
        known.top, known.at = hp, frameNow; -- healed: no trail
        shown = hp;
    end
    known.hp = hp;
    return shown > hp and shown or nil;
end
healthbar.TrailCount = function() return trailCount; end

-- Full HP remains hidden normally. While casting, keep the enabled HP row above
-- the cast row even at 100%, so damage does not move the cast bar up/down. The preview shows it
-- whatever the HP.
function healthbar.Write(name, entities, left, right, under, scale, color, width, height, full, set, fit, opacity)
    if (name.ServerId == 0 or entities == nil or entities.GetServerId == nil or entities.GetHPPercent == nil
            or entities:GetServerId(name.EntityIndex) ~= name.ServerId) then return under; end
    local hp = healthbar.previewing and previewHP(name.EntityIndex) or entities:GetHPPercent(name.EntityIndex);
    if type(hp)~='number' or hp~=hp or hp<0 or hp>100 then return under; end
    local trail = look.trail and trailOf(name, hp) or nil;
    if (hp==100 and not full and not healthbar.previewing) then return under; end
    local percent = look.percent;
    if percent == 'none' or set == nil or labelMeasure == nil then
        return bar(left,right,under,scale,hp/100,color,width,height,nil,trail and trail/100,nil);
    end
    -- HP Percent: in the names' letters as large as the cast's timer, outlined as they are
    local words = PERCENT[math.floor(hp + 0.5)];
    local textFit = (fit or 1) * look.textScale * (activeTarget and look.targetScale or 1);
    local textWidth, low, high = labelMeasure(set, words, textFit);
    local textHeight = math.ceil(high - low);
    local minHeight = nil;
    if percent == 'inside' then
        -- the bar grows to hold the letters, a pixel above and below them, inside its border
        local s = scale * (activeTarget and look.targetScale or 1);
        minHeight = textHeight + 2 * math.max(1, math.floor(s + 0.5)) + 2;
    end
    local foot = bar(left,right,under,scale,hp/100,color,width,height,nil,trail and trail/100,minHeight);
    if foot == under then return under; end
    local last = healthbar.last;
    local middle = last.y + last.h * 0.5;
    local top = math.floor(middle - (low + high) * 0.5 + 0.5);
    if percent == 'inside' then
        labelWrite(set, words, math.floor(last.x + (last.w - textWidth) * 0.5 + 0.5), top, textFit, opacity);
        return foot;
    end
    labelWrite(set, words, last.x + last.w + math.max(1, math.floor(2 * scale + 0.5)), top, textFit, opacity);
    return math.max(foot, math.ceil(top + high));
end

return healthbar;
