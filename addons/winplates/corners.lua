-- The theme's Cursor Style Corners over the names: no arrow over the model (uihook leaves the game's
-- out), but corners round the line of your target, in Cursor Color, and of the character under the
-- subtarget cursor while one is being picked, in Subtarget Color, or red or yellow as the game colours
-- its arrow by range when uihook says which. Drawn into the name as everything of it is, so they keep
-- to it under Lens; without uihook the game's arrows still show, and the corners are drawn all the same.
--
--   corners.Begin(subtarget, now)   once a frame, before the names: whether any are drawn this frame
--   corners.Write(name, isSubtarget, left, top, right, bottom, scale)   round a name's line, between
--                                   the plugin's BeginName and EndName; scale, its letters' to the screen's
local bit = require('bit');
local nameplates = require('winxi.nameplates');
local cursor = require('winxi.cursor');
local healthbar = require('healthbar');
local corners = {};

local on = false;
local targetLight, subLight, dark = 0, 0, 0;
local DARK = 0.85; -- the dark under the light line, as solid at most

local function channel(value)
    return math.floor(math.max(0, math.min(1, tonumber(value) or 0)) * 255 + 0.5);
end
local function argb(color, alpha)
    return channel((color[4] or 1) * alpha) * 0x1000000 + channel(color[1]) * 0x10000 + channel(color[2]) * 0x100 + channel(color[3]);
end

function corners.Begin(subtarget, now)
    on = cursor.Style() == 'corners';
    if not on then return false; end
    local pulse = cursor.Pulse(now);
    targetLight = argb(cursor.Tint(false), pulse);
    local sub = cursor.Tint(true);
    if subtarget ~= nil and subtarget ~= 0 then
        local arrows = cursor.Arrows();
        if arrows ~= nil and arrows[2].live then sub = cursor.SubColor(arrows[2].color, sub); end
    end
    subLight = argb(sub, pulse);
    dark = channel(DARK * pulse) * 0x1000000;
    return true;
end

function corners.Write(name, isSubtarget, left, top, right, bottom, scale)
    if not on then return; end
    local light = isSubtarget and subLight
        or (bit.band(name.Flags, nameplates.Flag.Target) ~= 0 and targetLight) or nil;
    if light == nil then return; end
    local u, v = healthbar.WhitePixel();
    if u == nil then return; end
    local pad = math.max(2, math.floor(4 * scale + 0.5));
    local pieces = cursor.CornerPieces(left - pad, top - pad, right + pad, bottom + pad, scale);
    for index = 1, 16 do
        local p = pieces[index];
        nameplates.Quad(p[1], p[2], p[3], p[4], u, v, u, v, p[5] and light or dark, 0, false, nil, true);
    end
end

return corners;
