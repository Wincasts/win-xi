-- fork: a soft black backdrop behind the window, as tcrossbar's fork has behind the crossbar.
--
-- Black at Backdrop Opacity in the middle of the window, fading smoothly to nothing towards its edge:
-- one round gradient made once into a small texture and stretched over the window with one image on
-- imgui's background list, so it is an ellipse the window's shape, with no edge to see. Backdrop Size is
-- how far it reaches, in parts of the window and a little room round it (a row of timers is a line high:
-- without the room its words would lie in the faint part).
local backdrop = {};

local SIZE = 128; -- the texture's width and height

local made = nil; -- the texture as imgui takes it, or false where it could not be made
local kept = nil; -- the texture itself, held so that it is not let go
local tint = { 1, 1, 1, 1 };
local topLeft, bottomRight, uvA, uvB = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 1, 1 };

-- How dark the backdrop is at r, the distance from the middle (0) to the edge (1): 1 to 0
function backdrop.At(r)
    if r >= 1 then return 0; end
    local t = 1 - r;
    return t * t * (3 - 2 * t); -- smoothstep, so neither the middle nor the edge shows a crease
end

-- Makes the texture: a handle imgui can draw, or false. A field, so the checks can stand in for it.
function backdrop.Make()
    local d3d8 = require('d3d8');
    local ffi = require('ffi');
    local device = d3d8.get_device();
    if device == nil then return false; end
    local result, texture = device:CreateTexture(SIZE, SIZE, 1, 0, ffi.C.D3DFMT_A8R8G8B8, ffi.C.D3DPOOL_MANAGED);
    if result ~= ffi.C.S_OK or texture == nil then return false; end
    texture = d3d8.gc_safe_release(texture);
    local locked = ffi.new('D3DLOCKED_RECT[1]');
    if texture.lpVtbl.LockRect(texture, 0, locked, nil, 0) ~= ffi.C.S_OK then return false; end
    local pitch = locked[0].Pitch;
    local half = SIZE / 2;
    for y = 0, SIZE - 1 do
        local row = ffi.cast('uint32_t*', ffi.cast('uint8_t*', locked[0].pBits) + y * pitch);
        local dy = (y + 0.5 - half) / half;
        for x = 0, SIZE - 1 do
            local dx = (x + 0.5 - half) / half;
            row[x] = math.floor(backdrop.At(math.sqrt(dx * dx + dy * dy)) * 255 + 0.5) * 0x1000000; -- black
        end
    end
    texture.lpVtbl.UnlockRect(texture, 0);
    kept = texture;
    return tonumber(ffi.cast('uint32_t', texture));
end

-- Whether there is a backdrop to draw: false where the texture could not be made
function backdrop.Ready()
    if made == nil then
        local built, result = pcall(backdrop.Make);
        made = built and result or false;
    end
    return made ~= false;
end

-- Lets the texture go, to be made again when next wanted
function backdrop.Forget()
    made, kept = nil, nil;
end

-- Where the backdrop for a window width by height at x, y lies: its left, top, right and bottom. size
-- is percent (50 to 300), room the pixels allowed round the window before it.
function backdrop.Rect(x, y, width, height, size, room)
    local reach = math.max(50, math.min(300, tonumber(size) or 130)) / 100;
    room = math.max(0, tonumber(room) or 0);
    local w, h = (width + 2 * room) * reach, (height + 2 * room) * reach;
    local left, top = x + (width - w) / 2, y + (height - h) / 2;
    return left, top, left + w, top + h;
end

-- Draws it on list behind a window: opacity percent dark in the middle. It fades with the window, as
-- imgui's GetColorU32 takes in the window's alpha.
function backdrop.Draw(list, imgui, x, y, width, height, opacity, size, room)
    local alpha = math.max(0, math.min(100, tonumber(opacity) or 50)) / 100;
    if alpha <= 0 or list == nil or not backdrop.Ready() then return false; end
    topLeft[1], topLeft[2], bottomRight[1], bottomRight[2] = backdrop.Rect(x, y, width, height, size, room);
    tint[4] = alpha;
    list:AddImage(made, topLeft, bottomRight, uvA, uvB, imgui.GetColorU32(tint));
    return true;
end

return backdrop;
