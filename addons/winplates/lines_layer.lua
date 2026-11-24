-- Target Lines' backend in the world: the lines handed to namehook (1.57 and newer) as a strip of one of its
-- layers (winxi.layers), which the plugin draws into the game's own picture of the world as the game draws its
-- names: under the game's menus and chat and under every imgui window, bent with the world by Lens's warp, and
-- hidden by what is in front with Hide Behind Objects. lines_draw tries this first each frame and draws over the
-- finished frame (lines_d3d.lua) on any frame it will not open. The same calls as lines_d3d.lua's:
--
--   backend.World         true: the strips handed to Submit are points of the world (x, y, z, colour, u, v)
--   backend.Open()        whether the lines go into the world this frame: namehook's camera is this frame's
--                         (winxi.camera: not with the game's names switched off, when the plugin readies
--                         none), the picture is loaded (lines_d3d's), the plugin has strips, and a layer is
--                         this addon's (taken the first time, at order 20, under the damage numbers'). The
--                         layer is begun, its strip emptied
--   backend.Camera(m)     m (16 doubles) set to namehook's view times projection, row vectors, as the plugin
--                         places names with this frame
--   backend.Size()        the screen's width and height in pixels (lines_d3d's: the device's viewport)
--   backend.Submit(vertices, count, occlude)
--                         count vertices (24 bytes each) joined to the strip; those past its room left out
--   backend.Close()       the strip ended: the glow's colour toward white where the picture is light
--                         (ADDSMOOTH, as lines_d3d draws it), tested against the world's depth with occlude.
--                         The plugin draws it from the next frame it draws names, under that frame's camera
--   backend.Idle()        the layer let go (its strip emptied), for a frame drawn without it or with
--                         nothing to draw, and on unload; taken again when next wanted
--
-- Cost: a frame with lines, namehook's camera found (cached), the layer renewed and its strip written: each
-- vertex copied once into the plugin's memory. Nothing is made a frame.
local layers = require('winxi.layers');
local camera = require('winxi.camera');
local nameplates = require('winxi.nameplates');
local screen = require('lines_d3d');

local backend = { World = true };

local ORDER = 20;                  -- windamage's numbers are at 30: the lines under them
local OWNER = nameplates.OwnerOf('winplates.lines');
local layer = nil;                 -- the layer this addon holds, or nil
local cam = nil;                   -- this frame's camera
local begun = false;               -- the strip begun this frame
local occlude = false;
local texture = 0;                 -- the picture's address, once loaded

function backend.Open()
    begun, occlude = false, false;
    cam = camera.Get();
    if (cam == nil) then return false; end
    if (not screen.Open()) then return false; end
    if (texture == 0) then texture = screen.TextureAddress(); end
    if (texture == 0) then return false; end
    if (layer == nil) then
        if (not layers.Strips()) then return false; end
        layer = layers.Take(OWNER, ORDER);
        if (layer == nil) then return false; end
    end
    if (layers.Begin(layer, OWNER) == nil) then
        layer = nil; -- no longer this addon's (lapsed, or namehook loaded again): taken again next frame
        return false;
    end
    layers.SetTexture(0, texture);
    begun = layers.StripBegin(0);
    return begun;
end

local seen, matrix = nil, nil;    -- the camera block last read, and its ViewProjection (kept: a frame makes nothing)

function backend.Camera(m)
    if (cam == nil) then return false; end
    if (cam ~= seen) then seen, matrix = cam, cam.ViewProjection; end
    for i = 0, 15 do m[i] = matrix[i]; end
    return true;
end

function backend.Size()
    return screen.Size();
end

function backend.Submit(vertices, count, hide)
    if (not begun or count < 3) then return; end
    occlude = hide == true;
    layers.StripVertices(vertices, count);
end

function backend.Close()
    if (not begun) then return; end
    begun = false;
    layers.StripEnd(layers.STRIP_ADD_SMOOTH + (occlude and layers.STRIP_DEPTH_TEST or 0));
end

function backend.Idle()
    begun = false;
    if (layer ~= nil) then
        layers.Release(layer, OWNER);
        layer = nil;
    end
end

-- For the checks: the layer held, or nil
function backend.Layer()
    return layer;
end

return backend;
