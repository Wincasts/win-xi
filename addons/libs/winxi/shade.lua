-- winxi.shade: a soft dark shade behind the window being drawn, fading to nothing at its edges.
--
-- For a window with no backdrop of its own, whose outlined words are written straight over the game
-- (an addon's Transparent): black behind the words, darkest over the window and gone a little way
-- outside it, with no edge to see, so the words read over snow or sand as over anything else. A
-- window asks for it with winxi.window's shade option; shade.Draw() is called inside the window, once
-- it has begun.
--
-- Drawn as winxi.shadow draws its soft edge: rounded rectangles one inside the next, a pixel or so
-- apart, each as faint as makes the whole fall away smoothly (slowly at the outside, slowly again where
-- it reaches its full strength). It fades with the window.
local imgui = require('imgui');
local clip = require('winxi.clip');

local shade = {};

shade.Opacity = 30;   -- percent, where none is given
shade.Reach = 10;     -- pixels the shade reaches outside the window, where none is given: close round what it holds
local INSIDE = 0.6;   -- it reaches its full strength this share of the reach inside the window's edge
local MAX_LAYERS = 40;

local color = { 0, 0, 0, 0 };
local topLeft, bottomRight = { 0, 0 }, { 0, 0 };
local clipMin, clipMax = { 0, 0 }, { 0, 0 };

-- How dark the shade is at t, from its outer edge (0) to where it is at full strength (1): 0 to 1
function shade.At(t)
    if t <= 0 then return 0; end
    if t >= 1 then return 1; end
    return t * t * (3 - 2 * t);
end

-- The rectangles for a shade opacity (0 to 1) dark, reach pixels outside a window w by h: a list of
-- { grow, alpha }, grow the pixels outside the window (below 0, inside it), from the outermost in.
-- Each lies over all of those before it, so its alpha is what brings the whole to shade.At there.
function shade.Layers(opacity, reach, w, h)
    local layers = {};
    opacity = math.max(0, math.min(1, tonumber(opacity) or 0));
    reach = math.max(0, tonumber(reach) or 0);
    if opacity <= 0 then return layers; end
    -- no further inside than a little under half the window, so the innermost is still a rectangle
    local inside = math.max(0, math.min(reach * INSIDE, math.min(w, h) / 2 - 1));
    local width = reach + inside;
    local count = math.max(1, math.min(MAX_LAYERS, math.floor(width + 0.5)));
    local through = 1; -- how much of what is behind still shows, under the rectangles so far
    for k = 1, count do
        local wanted = 1 - opacity * shade.At((k - 0.5) / count);
        local alpha = 1 - wanted / through;
        through = wanted;
        layers[#layers + 1] = { reach - (k - 1) * width / count, alpha };
    end
    -- the innermost brings it to the full strength
    layers[#layers][2] = 1 - (1 - opacity) / (through / (1 - layers[#layers][2]));
    return layers;
end

-- captured=true keeps the shade on this window's list, for a window that is captured whole (see
-- winxi.window's capture). opacity is percent, reach pixels; either may be left out.
function shade.Draw(captured, opacity, reach)
    opacity = (tonumber(opacity) or shade.Opacity) / 100;
    reach = tonumber(reach) or shade.Reach;
    if opacity <= 0 or (not captured and imgui.GetBackgroundDrawList == nil) then return; end
    local x, y = imgui.GetWindowPos();
    local w, h = imgui.GetWindowSize();
    local drawList = captured and imgui.GetWindowDrawList() or imgui.GetBackgroundDrawList();
    if captured then
        -- past the window's own clip, kept on the screen (winxi.clip)
        clipMin[1], clipMin[2], clipMax[1], clipMax[2] = x - reach, y - reach, x + w + reach, y + h + reach;
        if not clip.Push(drawList, clipMin, clipMax) then return; end
    end
    for _, layer in ipairs(shade.Layers(opacity, reach, w, h)) do
        local grow = layer[1];
        color[4] = layer[2]; -- worked out each time, as GetColorU32 takes in the window's fade
        topLeft[1], topLeft[2] = x - grow, y - grow;
        bottomRight[1], bottomRight[2] = x + w + grow, y + h + grow;
        drawList:AddRectFilled(topLeft, bottomRight, imgui.GetColorU32(color), math.max(2, grow + reach * 0.5));
    end
    if captured then drawList:PopClipRect(); end
end

return shade;
