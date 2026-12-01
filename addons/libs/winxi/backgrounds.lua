-- winxi.backgrounds: the theme's window background, drawn in place of a window's own flat one.
--
--   backgrounds.For(options)   before Begin: what the window's background is to be, or nil for imgui's
--                              own flat one ('plain', a settings window, a widget (which has none), or a
--                              tile that will not load).
--                              Where it is not nil the window's own background is pushed clear
--                              (winxi.style does this), so that this is the only one.
--   backgrounds.Draw(chosen, color)
--                              inside the window, before its content: the background, in color (the
--                              window's background colour, alpha and all)
--
-- Only for a window of the game kind (winxi.window's kinds): a settings window keeps the plain one.
--
-- 'gradient' is the colour, lighter at the top and darker at the bottom; 'ffxi' is that, with a fine
-- dark line on every other row, after the look of the game's own windows: the lines are a tile of
-- their own (lines.png, a dark row and a clear row down it), laid over the gradient, in place of a
-- rectangle for every other row of the window, which was a few hundred a window. 'bands' (Wide Lines)
-- is the gradient with broader soft bands over it, a tile too (bands.png, six rows to a band, of which
-- the first 126 rows are drawn before it starts again). 'slate' is a gentler gradient. The rest are
-- greyscale tiles of libs\winxi\assets\backgrounds, near white, tinted the background colour: the first
-- four (grain, marble, weave, brushed) 128 pixels and flat, the Window Types' five (steel, hide,
-- depths, paper, caustics) 256 pixels and lit from the top as the gradients are, the colour times top
-- at the window's first row falling evenly to bottom at its last (looks, below). The light is in the
-- colour of the corners of each tile drawn (imgui's PrimVtx), so it is the colour alone that changes:
-- the background's alpha is the same all the way down, and nothing behind the window is darkened. Every
-- tile is drawn at its own size, side by side, so that it is never stretched, and every background
-- fades with the window.
--
-- Under border art with rounded corners (winxi.borders.Rounding: the Window Types' frames) the
-- background keeps inside the art's outer curve: its first and last rows within the radius are drawn
-- one by one, each as wide as the curve allows, the rest at once. Square corners cost nothing more.
local ffi = require('ffi');
local d3d = require('d3d8');
local imgui = require('imgui');
local theme = require('winxi.theme');
local borders = require('winxi.borders');

local backgrounds = {};

-- Each style but 'plain', as it is drawn:
--   tile         the pixels of its tile, an image of the style's name (none: the colour alone)
--   top, bottom  lit from the top: how much brighter the colour is at the window's first row and its last
--                (none: as it is)
--   overlay      a tile of black rows laid over it, of overlaySize pixels, overlayRows of them drawn
--                before it starts again
local looks = {
    gradient = { top = 1.45, bottom = 0.75 },
    ffxi = { top = 1.45, bottom = 0.75, overlay = 'lines', overlaySize = 128, overlayRows = 128 },
    bands = { top = 1.45, bottom = 0.75, overlay = 'bands', overlaySize = 128, overlayRows = 126 },
    slate = { top = 1.22, bottom = 0.78 },
    grain = { tile = 128 }, marble = { tile = 128 }, weave = { tile = 128 }, brushed = { tile = 128 },
    steel = { tile = 256, top = 1.18, bottom = 0.78 },
    hide = { tile = 256, top = 1.15, bottom = 0.78 },
    depths = { tile = 256, top = 1.15, bottom = 0.72 },
    paper = { tile = 256, top = 1.08, bottom = 0.84 },
    caustics = { tile = 256, top = 1.12, bottom = 0.70 },
};

local folder = nil;
local kept = {};    -- the textures themselves, held so that they are not let go

-- Where the art is: assets\backgrounds beside this file, in libs\winxi or in the copy of winxi an addon
-- released on its own carries in its folder. If this file's place is not known: the addon's own
-- copy's, if it has one, or libs\winxi's.
function backgrounds.Folder()
    local info = debug.getinfo(1, 'S');
    local here = info and info.source and info.source:match('^@(.*[\\/])');
    if here then return here .. 'assets\\backgrounds\\'; end
    local own = type(addon) == 'table' and type(addon.path) == 'string' and (addon.path .. 'winxi\\assets\\backgrounds\\');
    if own and ashita and ashita.fs and ashita.fs.exists(own) then return own; end
    return ('%s\\addons\\libs\\winxi\\assets\\backgrounds\\'):format(AshitaCore:GetInstallPath());
end

-- Loads one of the tiles: a handle imgui can draw, or false. A field, so the checks can stand in for it.
function backgrounds.Load(style)
    folder = folder or backgrounds.Folder();
    local device = d3d.get_device();
    if device == nil then
        return false;
    end
    local pointer = ffi.new('IDirect3DTexture8*[1]');
    if ffi.C.D3DXCreateTextureFromFileA(device, folder .. style .. '.png', pointer) ~= ffi.C.S_OK then
        return false;
    end
    local texture = d3d.gc_safe_release(ffi.cast('IDirect3DTexture8*', pointer[0]));
    kept[#kept + 1] = texture;
    return tonumber(ffi.cast('uint32_t', texture));
end

local chosen = {}; -- style -> { style, look, texture, overlay, overlayTried }, made once each

-- The overlays are tiles as well. Where one will not load (no device yet, or no file) the lines of
-- 'ffxi' are drawn row by row as before ('bands' is its gradient alone), and the tile is tried for
-- again now and then.
local overlayRetry = 2; -- seconds between one try for it and the next

function backgrounds.For(options)
    if options ~= nil and (options.kind == 'settings' or options.kind == 'widget') then
        return nil;
    end
    local style = theme.Get().BackgroundStyle;
    local look = looks[style];
    if look == nil then
        return nil;
    end
    local entry = chosen[style];
    if entry == nil then
        local texture = nil;
        if look.tile then
            texture = backgrounds.Load(style) or false;
        end
        entry = texture ~= false and { style = style, look = look, texture = texture } or false;
        chosen[style] = entry;
    end
    if entry and look.overlay and entry.overlay == nil then
        local now = os.clock();
        if entry.overlayTried == nil or now - entry.overlayTried >= overlayRetry then
            entry.overlayTried = now;
            entry.overlay = backgrounds.Load(look.overlay) or nil;
        end
    end
    return entry or nil;
end

local topLeft, bottomRight = { 0, 0 }, { 0, 0 };
local uvA, uvB = { 0, 0 }, { 0, 0 };
local corner, texel = { 0, 0 }, { 0, 0 };
local shaded, line = { 0, 0, 0, 0 }, { 0, 0, 0, 0.14 };
local lineTint = { 1, 1, 1, 1 }; -- an overlay tile as it is, at the colour's alpha

-- What the background being drawn is drawn from, set by Draw: the window's top and height (what the
-- light is reckoned from), the colour, the light, and the colours packed once for the whole window
local windowX, windowY, windowHeight = 0, 0, 1;
local base = nil;
local lightTop, lightBottom = 1, 1;
local flatTint, overlayTint, linePacked = 0, 0, 0;

-- color, its brightness changed by amount and its alpha kept, into into
local function Shade(into, color, amount)
    for channel = 1, 3 do
        into[channel] = math.min(1, color[channel] * amount);
    end
    into[4] = color[4];
    return into;
end

-- The colour as lit at the screen's row y, packed (GetColorU32 takes in the window's Alpha, and so a
-- fading window's fade)
local function LitAt(y)
    local f = (y - windowY) / windowHeight;
    if f < 0 then f = 0; elseif f > 1 then f = 1; end
    return imgui.GetColorU32(Shade(shaded, base, lightTop * (1 - f) + lightBottom * f));
end

-- A corner of a tile, its colour its own
local function Vertex(list, x, y, u, v, color)
    corner[1], corner[2], texel[1], texel[2] = x, y, u, v;
    list:PrimVtx(corner, texel, color);
end

-- A tile over part of the window, from x0, y0 to x1, y1: side by side at its own size, lined up with the
-- window's corner, the last column and row cut to what is left. cellW by cellH of the image (size pixels
-- square) is drawn before it starts again. tint, packed; or nil for a lit tile, each row of tiles in the
-- colours of its top and bottom (LitAt), drawn corner by corner where the draw list can.
local function Tiles(list, texture, tint, x0, y0, x1, y1, cellW, cellH, size)
    local pushed = false;
    local top = y0;
    while top < y1 do
        local v = (top - windowY) % cellH;
        local h = math.min(cellH - v, y1 - top);
        local upper, lower = tint, nil;
        local corners = false;
        if tint == nil then
            if h > 1 and list.PrimVtx ~= nil then
                upper, lower, corners = LitAt(top), LitAt(top + h), true;
                if not pushed then
                    list:PushTexture(texture);
                    pushed = true;
                end
            else
                -- a row of a pixel (the rows round a rounded corner), or no PrimVtx: one colour, its middle's
                upper = LitAt(top + h / 2);
            end
        end
        local left = x0;
        while left < x1 do
            local u = (left - windowX) % cellW;
            local w = math.min(cellW - u, x1 - left);
            if corners then
                local u0, v0, u1, v1 = u / size, v / size, (u + w) / size, (v + h) / size;
                local right, bottom = left + w, top + h;
                list:PrimReserve(6, 6);
                Vertex(list, left, top, u0, v0, upper);
                Vertex(list, right, top, u1, v0, upper);
                Vertex(list, right, bottom, u1, v1, lower);
                Vertex(list, left, top, u0, v0, upper);
                Vertex(list, right, bottom, u1, v1, lower);
                Vertex(list, left, bottom, u0, v1, lower);
            else
                topLeft[1], topLeft[2], bottomRight[1], bottomRight[2] = left, top, left + w, top + h;
                uvA[1], uvA[2], uvB[1], uvB[2] = u / size, v / size, (u + w) / size, (v + h) / size;
                list:AddImage(texture, topLeft, bottomRight, uvA, uvB, upper);
            end
            left = left + w;
        end
        top = top + h;
    end
    if pushed then
        list:PopTexture();
    end
end

-- The background over part of the window, from x0, y0 to x1, y1
local function Fill(list, entry, x0, y0, x1, y1)
    local look = entry.look;
    if entry.texture then
        Tiles(list, entry.texture, look.top == nil and flatTint or nil, x0, y0, x1, y1, look.tile, look.tile, look.tile);
        return;
    end

    topLeft[1], topLeft[2], bottomRight[1], bottomRight[2] = x0, y0, x1, y1;
    if y1 - y0 <= 1 then
        list:AddRectFilled(topLeft, bottomRight, LitAt((y0 + y1) / 2));
    else
        local upper, lower = LitAt(y0), LitAt(y1);
        list:AddRectFilledMultiColor(topLeft, bottomRight, upper, upper, lower, lower);
    end
    if entry.overlay then
        -- the tile's dark rows are black at their strength already: drawn as they are, at the
        -- colour's alpha, so that they fade with it
        Tiles(list, entry.overlay, overlayTint, x0, y0, x1, y1, look.overlaySize, look.overlayRows, look.overlaySize);
    elseif entry.style == 'ffxi' then
        for row = y0 + (y0 - windowY) % 2, y1 - 1, 2 do
            topLeft[2], bottomRight[2] = row, row + 1;
            list:AddRectFilled(topLeft, bottomRight, linePacked);
        end
    end
end

-- How far in each of the first rows of a rounded corner starts, for each radius: as far as the curve
-- of that radius is at the row's middle, to the nearest pixel, down to the first row that is whole
local cuts = {};

local function Cut(radius)
    local cut = cuts[radius];
    if cut == nil then
        cut = {};
        for row = 0, radius - 1 do
            local dy = radius - row - 0.5;
            local inset = math.floor(radius - math.sqrt(radius * radius - dy * dy) + 0.5);
            if inset <= 0 then break; end
            cut[#cut + 1] = inset;
        end
        cuts[radius] = cut;
    end
    return cut;
end

-- rect optionally draws an attachment on the current window's list without changing its layout.
function backgrounds.Draw(entry, color, rect)
    if entry == nil or color == nil or color[4] <= 0 then
        return;
    end
    local x, y, width, height;
    if rect then x, y, width, height = rect.left, rect.top, rect.width, rect.height;
    else x, y = imgui.GetWindowPos(); width, height = imgui.GetWindowSize(); end
    if width <= 0 or height <= 0 then
        return;
    end
    local list = imgui.GetWindowDrawList();
    local look = entry.look;
    windowX, windowY, windowHeight, base = x, y, height, color;
    lightTop, lightBottom = look.top or 1, look.bottom or 1;
    if entry.texture and look.top == nil then
        flatTint = imgui.GetColorU32(color);
    end
    if entry.overlay then
        lineTint[4] = color[4];
        overlayTint = imgui.GetColorU32(lineTint);
    elseif entry.style == 'ffxi' then
        line[4] = 0.14 * color[4];
        linePacked = imgui.GetColorU32(line);
    end

    local radius = borders.Rounding();
    local cut = radius > 0 and Cut(radius) or nil;
    local rows = cut and #cut or 0;
    if rows == 0 or height <= 2 * rows or width <= 2 * cut[1] then
        Fill(list, entry, x, y, x + width, y + height);
    else
        Fill(list, entry, x, y + rows, x + width, y + height - rows);
        for row = 1, rows do
            local inset = cut[row];
            Fill(list, entry, x + inset, y + row - 1, x + width - inset, y + row);
            Fill(list, entry, x + inset, y + height - row, x + width - inset, y + height - row + 1);
        end
    end
    base = nil; -- the window's colour is not held past its drawing
end

return backgrounds;
