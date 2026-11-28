-- The uihook buff module, by way of the block it keeps in its DLL: it draws the anchored bar where, and
-- when, the game draws its own row of status icons, in their place, so that the menus the game opens
-- over them are drawn over the bar too. See plugins/uihook/README.md.
--
--   hook.Block()          the plugin's block, or nil while it is not loaded, or not one this reads,
--                         or has not taken the game's drawing of its icons
--   hook.Problem()        a sentence for the settings while there is no block, or nil
--   hook.Drawn(block)     whether the game drew its icons, with the bar in their place, last frame
--   hook.Origin(block)    where it put the first of them, in imgui's pixels: x, y, or nil before it has
--   hook.Scale(block)     how many of the game's pixels there are to one of imgui's: x, y
--   hook.CursorStatus(block)  the status the game's cursor is on, for the buff selector, or nil
--   hook.Follows(block)   whether the plugin publishes the game's list and takes a request for its
--                         cursor (uihook 1.77): an older one's block is read all the same, without
--   hook.List(block)      the game's list as the plugin last placed it: how many, and the block's
--                         ListStatuses (from 0), in the game's order; 0 with an older plugin
--   hook.WantCursor(block, slot, status)   asks for the game's cursor to be put on that slot of its
--                         list, if its status is still that one, the next time the icons are placed
--
-- Every frame the bar is to take the game's icons' place, whether there is anything in it or not:
--   hook.Begin(block)     starts the bar afresh
--   hook.Texture(address) the slot for a Direct3D texture's address (or winxi.fonts.TextureMark,
--                         for imgui's font texture, which the plugin reads itself), or nil when the
--                         slots are full
--   hook.Quad(x0, y0, x1, y1, u0, v0, u1, v1, color, slot)   a rectangle of it, in the game's pixels
--                         from where the game puts its first icon; color as 0xAARRGGBB; slot
--                         hook.Solid for one of its colour alone
--   hook.Finish()         hands it over
--   hook.Holds(block)     whether the block still has the bar handed over last (not if the plugin
--                         has been loaded again since)
--   hook.Keep(block)      hands over again the bar handed over last, as it was, in place of
--                         Begin to Finish: for a frame in which nothing of it has changed
-- A frame without one gives the game its own icons back, a frame or two later.
local ffi = require('ffi');
local abi = require('winxi.abi');
local imgui = require('imgui');

ffi.cdef[[
    typedef struct {
        float    X0, Y0, X1, Y1;
        float    U0, V0, U1, V1;
        uint32_t Color;
        uint32_t Texture;
    } buffhook_quad_t;

    typedef struct {
        char     Magic[16];
        uint32_t Version;
        uint32_t Size;
        uint32_t Hooked;
        uint32_t Frame;
        uint32_t DrawnFrame;
        float    OriginX, OriginY;
        float    Width, Height;
        int32_t  Cursor;
        uint32_t CursorStatus;
        uint32_t FontTexture;
        uint32_t SubmitFrame;
        uint32_t Sequence;
        uint32_t Count;
        uint32_t Textures[48];
        buffhook_quad_t Quads[1024];
        uint32_t ListCount;
        uint16_t ListStatuses[32];
        int32_t  WantCursor;
        uint32_t WantStatus;
        uint32_t WantSequence;
    } buffhook_t;
]]

local hook = {};

hook.Plugin = 'uihook';

local MAGIC = '42554646484F4F4B2D53484152454400'; -- "BUFFHOOK-SHARED" and its 0
local VERSION = 4;
local TEXTURES, QUADS = 48, 1024;
local DRAW_FRAMES = 2;
local NO_STATUS = 0xFFFF;

hook.Solid = 0xFFFFFFFF;
local LOOK_EVERY = 1; -- seconds between looks for the block while it is not found

local block = nil;
local base = nil;  -- the plugin DLL's base when block was found: loaded again elsewhere, it is gone
local why = 'unloaded';
local lookedAt = -LOOK_EVERY;

local problems = {
    unloaded = 'Load the uihook plugin (/load uihook) for the anchored bar to go under the menus that open over it, as the game\'s icons do. Without it the bar is drawn over everything.',
    old      = 'The native UI plugin loaded is not one this addon reads: install the plugin that came with it.',
    mismatch = 'The native UI plugin loaded is older or newer than this addon: install the plugin that came with it.',
    unhooked = 'The native UI plugin did not recognise this client\'s status icons: the anchored bar is drawn over everything.',
};

-- The block lives in the plugin's DLL, so it is let go of the moment the plugin is no longer loaded.
local function Find()
    if not AshitaCore:GetPluginManager():IsLoaded(hook.Plugin) then
        block, lookedAt = nil, -LOOK_EVERY;
        why = 'unloaded';
        return nil;
    end
    -- unloaded and loaded again between two looks, at another address: what was found is gone
    local current = ashita.memory.get_base and ashita.memory.get_base(hook.Plugin .. '.dll') or nil;
    if current ~= base then block, base, lookedAt = nil, current, -LOOK_EVERY; end
    if ashita.memory.get_base and (current == nil or current == 0) then
        why = 'unloaded';
        return nil;
    end
    if block ~= nil then
        return block;
    end
    local now = os.clock();
    if now - lookedAt < LOOK_EVERY then
        return nil;
    end
    lookedAt = now;

    local found = ashita.memory.find(hook.Plugin .. '.dll', 0, MAGIC, 0, 0);
    if found == nil or found == 0 then
        why = 'old';
        return nil;
    end
    local candidate = ffi.cast('buffhook_t*', found);
    if not abi.Accepts(candidate, 'buffhook_t', VERSION, 'ListCount') then
        why = 'mismatch';
        return nil;
    end
    block, why = candidate, nil;
    return block;
end

function hook.Block()
    local found = Find();
    if found ~= nil and found.Hooked == 0 then
        why = 'unhooked';
        return nil;
    end
    return found;
end

function hook.Problem()
    if hook.Block() ~= nil then
        return nil;
    end
    return problems[why];
end

function hook.Drawn(found)
    return found.DrawnFrame ~= 0 and found.Frame - found.DrawnFrame <= DRAW_FRAMES;
end

function hook.Scale(found)
    local display = imgui.GetIO().DisplaySize;
    local w, h = display.x or display[1], display.y or display[2];
    if found.Width <= 0 or found.Height <= 0 or not w or not h or w <= 0 or h <= 0 then
        return 1, 1;
    end
    return found.Width / w, found.Height / h;
end

function hook.CursorStatus(found)
    local status = found.CursorStatus;
    if not hook.Drawn(found) or status == NO_STATUS then
        return nil;
    end
    return status;
end

local followsBlock, follows = nil, false; -- the block last asked about, and the answer

function hook.Follows(found)
    if found ~= followsBlock then
        followsBlock, follows = found, abi.Has(found, 'buffhook_t', 'WantSequence');
    end
    return follows;
end

function hook.List(found)
    if not hook.Follows(found) then
        return 0, nil;
    end
    return math.min(found.ListCount, 32), found.ListStatuses;
end

function hook.WantCursor(found, slot, status)
    if not hook.Follows(found) then
        return;
    end
    found.WantCursor, found.WantStatus = slot, status;
    found.WantSequence = found.WantSequence + 1;
end

function hook.Origin(found)
    if found.DrawnFrame == 0 then
        return nil;
    end
    local sx, sy = hook.Scale(found);
    return found.OriginX / sx, found.OriginY / sy;
end

-- The bar being written: the textures it uses so far, by address, and how many quads; and how many
-- textures the last bar handed over had, whose slots are emptied if this one has fewer
local writing = nil;
local slots = {};
local slotCount, count, lastSlotCount = 0, 0, TEXTURES;
local written = nil; -- the Sequence of the bar handed over last

function hook.Begin(found)
    writing = found;
    for address in pairs(slots) do slots[address] = nil; end
    slotCount, count = 0, 0;
end

function hook.Texture(address)
    if writing == nil or address == nil or address == 0 then
        return nil;
    end
    local slot = slots[address];
    if slot == nil then
        if slotCount >= TEXTURES then
            return nil;
        end
        slot = slotCount;
        slots[address], slotCount = slot, slotCount + 1;
    end
    return slot;
end

function hook.Quad(x0, y0, x1, y1, u0, v0, u1, v1, color, slot)
    if writing == nil or slot == nil or count >= QUADS then
        return;
    end
    local quad = writing.Quads[count];
    quad.X0, quad.Y0, quad.X1, quad.Y1 = x0, y0, x1, y1;
    quad.U0, quad.V0, quad.U1, quad.V1 = u0, v0, u1, v1;
    quad.Color, quad.Texture = color, slot;
    count = count + 1;
end

function hook.Holds(found)
    return written ~= nil and found.Sequence == written;
end

function hook.Keep(found)
    writing = nil;
    found.SubmitFrame = found.Frame;
end

function hook.Finish()
    if writing == nil then
        return;
    end
    for address, slot in pairs(slots) do
        writing.Textures[slot] = address;
    end
    for slot = slotCount, lastSlotCount - 1 do
        writing.Textures[slot] = 0;
    end
    lastSlotCount = slotCount;
    writing.Count = count;
    writing.Sequence = writing.Sequence + 1;
    written = writing.Sequence;
    writing.SubmitFrame = writing.Frame;
    writing = nil;
end

return hook;
