-- winxi.layers: drawing into the world through the namehook plugin (1.46 and newer), anchored to an entity or
-- to a point of the world, each drawing placed and hidden as a name is (as deep in the picture as its point,
-- behind what is in front of it unless drawn over everything, at its own shape under lens's warp). Up to four
-- addons each take a layer; layers are drawn by their order, lowest first.
--
--   local owner = nameplates.OwnerOf(addon.name)
--   layer = layer or layers.Take(owner, order)          -- nil and why where none is free or the plugin is older
--   local scale = layer and layers.Begin(layer, owner)  -- each frame: nil once the layer is no longer the addon's
--   if scale then
--       layers.SetTexture(0, texture)                    -- 0 to 31
--       if layers.AtEntity(index, serverId, 0, 0.5, 0, alpha, edge, edgeColor) then   -- offset in the world
--           layers.Quad(x0, y0, x1, y1, u0, v0, u1, v1, color, slot, ...)  -- as nameplates.Quad, in pixels
--           layers.End()                                                     -- of the game's picture, by scale
--       end
--       if layers.AtWorld(x, y, z, alpha, edge, edgeColor, over) then ... layers.End() end
--   else layer = nil end
--   layers.Release(layer, owner)                         -- on unload
--
-- A triangle strip in the world (namehook 1.57): beside its drawings, a layer can have one strip of points of the
-- world, drawn after its drawings at points of the world, through the camera names are placed with, so it is
-- drawn where the world is under this frame's camera, cut where it passes behind it, and bent with the world by
-- lens's warp. Strips are joined by repeated vertices (the last of one, then the first of the next, twice).
--
--   if layers.Strips(layer) then                         -- the plugin has it: nil and why where not
--       layers.StripBegin(slot)                          -- after layers.Begin: the texture slot, 0 to 31
--       layers.StripVertex(x, y, z, color, u, v)         -- one vertex: a point of the world, 0xAARRGGBB, in the texture
--       layers.StripVertices(floats, count)              -- count at once, from floats laid out as namehook_strip_vertex_t
--                                                        -- (x, y, z, the colour's uint32 in the fourth's place, u, v)
--       layers.StripEnd(flags)                           -- layers.STRIP_DEPTH_TEST (hidden behind what is in front of
--   end                                                  -- it), layers.STRIP_ADD_SMOOTH (the vertex colour toward white
--                                                        -- where the texture is light; else the two multiplied)
-- Each Begin empties the strip; one not ended is not drawn. A vertex past the strip's room (namehook's 8192, less
-- what a join needs) is left out and false is said. StripVertices joins what it is given to the strip before.
--
-- Brought toward the camera (namehook 1.58): AtEntity's and AtWorld's last argument, toward (yalms, to 25.5 in
-- tenths; nil or 0 for none), has the plugin bring the drawing's point that far toward the eye along the line of
-- sight, by no more than half the way, as it places it with the frame's own camera: the drawing stays where it is
-- in the picture and is only nearer in depth (in front of the body it is over, say). An older plugin ignores it.
--
--   if layers.Toward() then layers.AtEntity(index, serverId, 0, drop, 0, alpha, edge, edgeColor, false, 2) end
--
-- A layer not begun again within half a second lapses, and the plugin frees it. Quads are laid out as
-- nameplates.BeginDrawing(hook, true) lays out names: uniform in the picture's height, their X put right for
-- a picture of another shape than the screen.
local ffi = require('ffi');
local abi = require('winxi.abi');
local nameplates = require('winxi.nameplates');

ffi.cdef[[
    typedef struct {
        uint32_t Flags;
        uint32_t EntityIndex;
        uint32_t ServerId;
        float    X, Y, Z;
        namehook_drawing_t Drawing;
    } namehook_layer_drawing_t;

    typedef struct {
        uint32_t Frame;
        uint32_t QuadCount;
        uint32_t QuadsMax;
        uint32_t Reserved;
        uint32_t Textures[32];
        uint32_t Count;
        uint32_t DrawingsMax;
        namehook_layer_drawing_t Drawings[512];
        namehook_quad_t Quads[8192];
    } namehook_layer_draw_t;

    typedef struct {
        uint32_t Owner;
        uint32_t ClaimFrame;
        uint32_t Order;
        uint32_t Draw;
        uint32_t Reserved[4];
    } namehook_layer_slot_t;

    typedef struct {
        char     Magic[16];
        uint32_t Version;
        uint32_t Size;
        uint32_t SlotSize;
        uint32_t SlotsMax;
        uint32_t Reserved[4];
        namehook_layer_slot_t Slots[4];
        uint32_t Strips[4];   // namehook 1.57: read only where Size reaches it
    } namehook_layers_t;

    typedef struct {
        float    X, Y, Z;
        uint32_t Color;
        float    U, V;
    } namehook_strip_vertex_t;

    typedef struct {
        uint32_t Frame;
        uint32_t Count;
        uint32_t VerticesMax;
        uint32_t Flags;
        uint32_t Texture;
        uint32_t Reserved[3];
        namehook_strip_vertex_t Vertices[8192];
    } namehook_layer_strips_t;
]];

local layers = {};

local MAGIC = '4E414D45484F4F4B4C41594552530000'; -- "NAMEHOOKLAYERS" and the two 0s after it
local LOOK_EVERY = 1;
local AT_ENTITY, AT_WORLD, DRAW_OVER = 1, 2, 4;
local TOWARD_STEP, TOWARD_MOST = 256, 255; -- LAYER_TOWARD: flags' bits 8 to 15, tenths of a yalm (namehook 1.58)
local FEATURE_TOWARD = 256;                -- FEATURE_LAYER_TOWARD in namehook's capabilities
local DRAWINGS_MAX, QUADS_MAX, QUADS_PER_DRAWING, TEXTURES = 512, 8192, 256, 32;
local STRIP_VERTICES = 8192;
layers.STRIP_DEPTH_TEST, layers.STRIP_ADD_SMOOTH = 1, 2;

local block, blockGeneration, lookedAt = nil, nil, -LOOK_EVERY;
local draw, drawing, horizontalFit, quadLimit = nil, nil, 1, 0;
-- the strip of the layer begun: its block, the room it has and how many are in it (not written to Count until
-- StripEnd), and whether it was begun this frame; its vertices seen as floats and as uint32s (the colours), kept
-- while the block is at the same address, and the same of the floats last given to StripVertices
local strips, stripLimit, stripUsed, stripOpen = nil, 0, 0, false;
local stripsAt, stripsBlock, stripF, stripU = 0, nil, nil, nil;
local sourceF, sourceU = nil, nil;
local blockStrips = false; -- the block found has Strips (namehook 1.57)
local stripsList = nil;     -- and its Strips, the reference kept (reading the field makes one each time)
-- each slot of the block found, and the drawing block last begun, kept so a frame makes nothing
local slotRefs, drawAt, drawPointer, drawTextures = {}, 0, nil, nil;

local function Find()
    local names = nameplates.Hook();
    if (names == nil) then block, lookedAt = nil, -LOOK_EVERY; return nil, 'The namehook plugin is not loaded: /load namehook'; end
    local generation = nameplates.Generation();
    if (block ~= nil and blockGeneration ~= generation) then block, lookedAt = nil, -LOOK_EVERY; end
    if (block == nil) then
        local now = os.clock();
        if (now - lookedAt < LOOK_EVERY) then return nil, 'Looking for namehook\'s layers.'; end
        lookedAt = now;
        local found = ashita.memory.find(nameplates.Plugin .. '.dll', 0, MAGIC, 0, 0);
        if (found == nil or found == 0) then return nil, 'Drawing into the world needs namehook 1.46 or newer.'; end
        local candidate = ffi.cast('namehook_layers_t*', found);
        if (not abi.Accepts(candidate, 'namehook_layers_t', 1, 'Strips') or candidate.SlotSize ~= ffi.sizeof('namehook_layer_slot_t')) then
            return nil, 'namehook keeps its layers another way than this addon reads: one of the two is older than the other.';
        end
        block, blockGeneration = candidate, generation;
        blockStrips = abi.Has(candidate, 'namehook_layers_t', 'Strips');
        stripsList = blockStrips and candidate.Strips or nil;
        stripsAt, stripsBlock, stripF, stripU = 0, nil, nil, nil;
        slotRefs, drawAt, drawPointer, drawTextures = {}, 0, nil, nil;
    end
    return block, names;
end

local function SlotOf(layer)
    local b, names = Find();
    if (b == nil or layer == nil or layer < 1 or layer > math.min(b.SlotsMax, 4)) then return nil; end
    local s = slotRefs[layer];
    if (s == nil) then s = b.Slots[layer - 1]; slotRefs[layer] = s; end
    return s, names, b;
end

-- The layer's strip block, or nil where the plugin is older than 1.57 (the views of the last kept)
local function StripsOf(b, layer)
    if (b == nil or not blockStrips) then return nil; end
    local at = stripsList[layer - 1];
    if (at == 0) then return nil; end
    if (at ~= stripsAt) then
        stripsAt, stripsBlock = at, ffi.cast('namehook_layer_strips_t*', at);
        stripF = ffi.cast('float*', stripsBlock.Vertices);
        stripU = ffi.cast('uint32_t*', stripF);
    end
    return stripsBlock;
end

-- Whether the plugin gives the layer (or, with none, any layer) a strip in the world: true, or nil and why not
function layers.Strips(layer)
    local b, why = Find();
    if (b == nil) then return nil, why; end
    if (StripsOf(b, (layer ~= nil and layer >= 1 and layer <= math.min(b.SlotsMax, 4)) and layer or 1) == nil) then
        return nil, 'Drawing lines into the world needs namehook 1.57 or newer.';
    end
    return true;
end

-- Takes a free layer for owner (or the one it holds already), drawn at order among the others (lower first):
-- the layer's number, or nil and why not
function layers.Take(owner, order)
    local b, why = Find();
    if (b == nil) then return nil, why; end
    local names = nameplates.Hook();
    local free = nil;
    for i = 0, math.min(b.SlotsMax, 4) - 1 do
        if (b.Slots[i].Owner == owner) then return i + 1; end
        if (free == nil and b.Slots[i].Owner == 0) then free = i; end
    end
    if (free == nil) then return nil, 'Every one of namehook\'s layers is taken by another addon.'; end
    local s = b.Slots[free];
    s.Order, s.ClaimFrame = order or 0, names.Frame;
    s.Owner = owner; -- last: the layer is the addon's once the rest is in place
    return free + 1;
end

-- Renews the layer and begins this frame's drawings: the scale from the screen's pixels to the picture's, or
-- nil where the layer is no longer the owner's
local imgui = nil;
function layers.Begin(layer, owner, order)
    draw, drawing, horizontalFit = nil, nil, 1;
    strips, stripLimit, stripUsed, stripOpen = nil, 0, 0, false;
    local s, names, b = SlotOf(layer);
    if (s == nil or s.Owner ~= owner or s.Draw == 0) then return nil; end
    s.ClaimFrame = names.Frame;
    if (order ~= nil) then s.Order = order; end
    if (s.Draw ~= drawAt) then
        drawAt, drawPointer = s.Draw, ffi.cast('namehook_layer_draw_t*', s.Draw);
        drawTextures = drawPointer.Textures;
    end
    draw = drawPointer;
    draw.Frame = names.Frame;
    draw.Count = 0;
    draw.QuadCount = 0;
    draw.Reserved = 0;
    strips = StripsOf(b, layer);
    if (strips ~= nil) then
        strips.Count = 0;
        stripLimit = math.min(strips.VerticesMax, STRIP_VERTICES);
    end
    quadLimit = math.min(draw.QuadsMax, QUADS_MAX);
    imgui = imgui or require('imgui');
    local display = imgui.GetIO().DisplaySize;
    local width = display.x > 0 and display.x or names.Width;
    local height = display.y > 0 and display.y or names.Height;
    if (names.TargetWidth > 0 and names.TargetHeight > 0 and width > 0 and height > 0) then
        local scaleX, scaleY = names.TargetWidth / width, names.TargetHeight / height;
        horizontalFit = scaleX / scaleY;
        draw.Reserved = math.max(1, math.min(0xFFFFFFFF, math.floor(horizontalFit * 65536 + 0.5)));
        return scaleY;
    end
    return 1;
end

-- slot 0 to 31: a Direct3D texture's address, or winxi.fonts.TextureMark for imgui's font texture
function layers.SetTexture(slot, texture)
    if (draw == nil or slot < 0 or slot >= TEXTURES) then return false; end
    drawTextures[slot] = texture or 0;
    return true;
end

-- Whether the plugin brings a drawing toward the camera (AtEntity's and AtWorld's toward): true, or nil and why not
function layers.Toward()
    local b, why = Find();
    if (b == nil) then return nil, why; end
    if (not nameplates.Supports(FEATURE_TOWARD)) then
        return nil, 'Bringing drawings toward the camera needs namehook 1.58 or newer.';
    end
    return true;
end

local function Start(flags, entityIndex, serverId, x, y, z, alpha, edge, edgeColor, over, toward)
    drawing = nil;
    if (draw == nil or draw.Count >= math.min(draw.DrawingsMax, DRAWINGS_MAX) or draw.QuadCount >= quadLimit) then return false; end
    local d = draw.Drawings[draw.Count];
    local tenths = (toward ~= nil and toward > 0) and math.min(TOWARD_MOST, math.floor(toward * 10 + 0.5)) or 0;
    d.Flags = flags + (over and DRAW_OVER or 0) + tenths * TOWARD_STEP;
    d.EntityIndex, d.ServerId = entityIndex, serverId;
    d.X, d.Y, d.Z = x or 0, y or 0, z or 0;
    d.Drawing.Frame = draw.Frame;
    d.Drawing.First = draw.QuadCount;
    d.Drawing.Count = 0;
    d.Drawing.Alpha = alpha or 1;
    d.Drawing.Edge = edge or 0;
    d.Drawing.EdgeColor = edgeColor or 0;
    drawing = d.Drawing;
    draw.Count = draw.Count + 1;
    return true;
end

-- A drawing at an entity's name point, offset by (dx, dy, dz) in the world: drawn while serverId is still the
-- entity at that index; brought toward yalms toward the camera (layers.Toward), where given
function layers.AtEntity(entityIndex, serverId, dx, dy, dz, alpha, edge, edgeColor, over, toward)
    return Start(AT_ENTITY, entityIndex, serverId, dx, dy, dz, alpha, edge, edgeColor, over, toward);
end

-- A drawing at a point of the world; brought toward yalms toward the camera (layers.Toward), where given
function layers.AtWorld(x, y, z, alpha, edge, edgeColor, over, toward)
    return Start(AT_WORLD, 0, 0, x, y, z, alpha, edge, edgeColor, over, toward);
end

function layers.Quad(x0, y0, x1, y1, u0, v0, u1, v1, color, slot, edged, edgeOpacity, softRect, tightEdge, edgeRadius, doubled)
    if (drawing == nil or drawing.Count >= QUADS_PER_DRAWING or drawing.First + drawing.Count >= quadLimit) then return false; end
    nameplates.FillQuad(draw.Quads[drawing.First + drawing.Count], horizontalFit,
        x0, y0, x1, y1, u0, v0, u1, v1, color, slot, edged, edgeOpacity, softRect, tightEdge, edgeRadius, doubled);
    drawing.Count = drawing.Count + 1;
    return true;
end

function layers.End()
    if (drawing ~= nil) then
        draw.QuadCount = drawing.First + drawing.Count;
        drawing = nil;
    end
end

-- The strip: begun after layers.Begin, from texture slot 0 to 31; false where the layer has none
function layers.StripBegin(slot)
    stripOpen, stripUsed = false, 0;
    if (strips == nil or draw == nil or (slot or 0) < 0 or (slot or 0) >= TEXTURES) then return false; end
    strips.Texture = slot or 0;
    strips.Count = 0;
    stripOpen = true;
    return true;
end

function layers.StripVertex(x, y, z, color, u, v)
    if (not stripOpen or stripUsed >= stripLimit) then return false; end
    local o = stripUsed * 6;
    stripF[o], stripF[o + 1], stripF[o + 2] = x, y, z;
    stripU[o + 3] = color;
    stripF[o + 4], stripF[o + 5] = u, v;
    stripUsed = stripUsed + 1;
    return true;
end

-- One vertex of the source (as floats and as uint32s) to the strip's vertex at
local function CopyVertex(fromF, fromU, from, at)
    local o, i = at * 6, from * 6;
    stripF[o], stripF[o + 1], stripF[o + 2] = fromF[i], fromF[i + 1], fromF[i + 2];
    stripU[o + 3] = fromU[i + 3];          -- a colour can be a float's NaN: copied as bits
    stripF[o + 4], stripF[o + 5] = fromF[i + 4], fromF[i + 5];
end

-- count vertices from floats (24 bytes each, as namehook_strip_vertex_t), joined to the strip so far by the
-- last vertex and the first of these repeated; all or none: false, and nothing added, where they do not fit
function layers.StripVertices(floats, count)
    if (not stripOpen or count <= 0) then return count == 0; end
    local join = stripUsed > 0 and 2 or 0;
    if (stripUsed + join + count > stripLimit) then return false; end
    if (floats ~= sourceF) then sourceF, sourceU = floats, ffi.cast('uint32_t*', floats); end
    if (join > 0) then
        CopyVertex(stripF, stripU, stripUsed - 1, stripUsed);
        CopyVertex(sourceF, sourceU, 0, stripUsed + 1);
    end
    local at = stripUsed + join;
    for i = 0, count - 1 do CopyVertex(sourceF, sourceU, i, at + i); end
    stripUsed = at + count;
    return true;
end

-- The strip ended and made this frame's, drawn with flags (layers.STRIP_*)
function layers.StripEnd(flags)
    if (not stripOpen) then return false; end
    stripOpen = false;
    strips.Flags = flags or 0;
    strips.Count = stripUsed >= 3 and stripUsed or 0;
    strips.Frame = draw.Frame;
    return true;
end

-- Gives the layer back, its drawings cleared, where it is still the owner's
function layers.Release(layer, owner)
    draw, drawing, quadLimit = nil, nil, 0;
    strips, stripLimit, stripUsed, stripOpen = nil, 0, 0, false;
    local s, names, b = SlotOf(layer);
    if (s == nil or s.Owner ~= owner) then return; end
    local own = StripsOf(b, layer);
    if (own ~= nil) then own.Count = 0; end
    if (s.Draw ~= 0) then
        local target = ffi.cast('namehook_layer_draw_t*', s.Draw);
        target.Count, target.QuadCount = 0, 0;
        ffi.fill(target.Textures, ffi.sizeof(target.Textures));
        target.Frame = names.Frame - 9;
    end
    s.Owner = 0;
end

return layers;
