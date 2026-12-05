-- The lens plugin's warp, for anything placed over the world by the flat projection. lens draws the
-- game's world through a Panini or cylindrical projection and publishes what it is doing in a block
-- (LENS-WARP); an overlay that works out a screen point from the view and projection moves it to where
-- the warp shows that point with Point. Without lens, or with its warp off, points are left as they are.
--
-- The mapping mirrors plugins/lens/src/warp.h: SourceOf gives where a screen point reads the flat
-- picture, ScreenOf the reverse, each as fractions 0 to 1 across the picture and the screen.
local ffi = require('ffi')
local abi = require('winxi.abi')

ffi.cdef[[
    typedef struct {
        char Magic[16];
        uint32_t Version, Size, Frame, WarpedFrame, Mode;
        float Strength, TanH, TanV;
        uint32_t NameMask, NameMaskWidth, NameMaskHeight, NameMaskFrame;
        float FogEnd;
        uint32_t FogFrame;
        float PlayerLift;
        uint32_t LiftFrame;
        float ModelLift;
        uint32_t CameraViewFrame;
        float CameraBase[16], CameraView[16];
        uint32_t VisSlot, ObjectLevel, ObjectFrame, ObjectCalls, ObjectHidden;
    } lens_warp_t;
]]

local M = { Panini = 0, Cylindrical = 1 }

local sin, cos, tan, atan, acos, sqrt, abs = math.sin, math.cos, math.tan, math.atan, math.acos, math.sqrt, math.abs

function M.PaniniX(phi, d) return (d + 1) * sin(phi) / (d + cos(phi)) end

local function paniniInverse(px, py, d)
    local k = px * px / ((d + 1) * (d + 1))
    local disc = k * k * d * d - (k + 1) * (k * d * d - 1)
    local c = (-k * d + sqrt(disc > 0 and disc or 0)) / (k + 1)
    if c > 1 then c = 1 end
    if c < 1e-6 then c = 1e-6 end
    local phi = (px < 0 and -1 or 1) * acos(c)
    local s = (d + 1) / (d + c)
    return tan(phi), (py / s) / c
end

-- The azimuth of the cylindrical view's edge: phi / cos phi = tanH. Kept for the last tanH asked.
local edgeFor, edgeValue = nil, 0
function M.CylinderEdge(tanH)
    if tanH == edgeFor then return edgeValue end
    local lo, hi = 0, atan(tanH)
    for _ = 1, 60 do
        local mid = (lo + hi) / 2
        if mid / cos(mid) < tanH then lo = mid else hi = mid end
    end
    edgeFor, edgeValue = tanH, lo
    return lo
end

function M.SourceOf(s, t, tanH, tanV, mode, strength)
    if mode == M.Panini then
        local xEdge = M.PaniniX(atan(tanH), strength)
        local yEdge = xEdge * tanV / tanH
        local tx, ty = paniniInverse(xEdge * (2 * s - 1), yEdge * (2 * t - 1), strength)
        return 0.5 + 0.5 * tx / tanH, 0.5 + 0.5 * ty / tanV
    end
    local phiE = M.CylinderEdge(tanH)
    local phi, y = phiE * (2 * s - 1), phiE * tanV / tanH * (2 * t - 1)
    local tx, ty = tan(phi), y / cos(phi)
    return s + strength * (0.5 + 0.5 * tx / tanH - s), t + strength * (0.5 + 0.5 * ty / tanV - t)
end

function M.ScreenOf(s0, t0, tanH, tanV, mode, strength)
    if mode == M.Panini then
        local xEdge = M.PaniniX(atan(tanH), strength)
        local yEdge = xEdge * tanV / tanH
        local phi = atan((2 * s0 - 1) * tanH)
        local height = (2 * t0 - 1) * tanV * cos(phi)
        local scale = (strength + 1) / (strength + cos(phi))
        return 0.5 + 0.5 * scale * sin(phi) / xEdge, 0.5 + 0.5 * scale * height / yEdge
    end
    local s, t = s0, t0
    local h = 1e-5
    for _ = 1, 12 do
        local us, vs = M.SourceOf(s, t, tanH, tanV, mode, strength)
        local fu, fv = us - s0, vs - t0
        if abs(fu) < 1e-9 and abs(fv) < 1e-9 then break end
        local ua, va = M.SourceOf(s + h, t, tanH, tanV, mode, strength)
        local ub, vb = M.SourceOf(s, t + h, tanH, tanV, mode, strength)
        local a, b, c, d = (ua - us) / h, (ub - us) / h, (va - vs) / h, (vb - vs) / h
        local det = a * d - b * c
        if abs(det) < 1e-12 then break end
        s = s - (d * fu - b * fv) / det
        t = t - (a * fv - c * fu) / det
    end
    return s, t
end

-- The block, while lens is loaded; looked for again at most once a second, and again after a reload.
local MAGIC = '4C454E532D5741525000000000000000' -- "LENS-WARP" and zeros, all 16 bytes
local block, base, looked = nil, nil, -1
local function find()
    local ok, loaded = pcall(function () return AshitaCore:GetPluginManager():IsLoaded('lens') end)
    if not (ok and loaded) then block, base = nil, nil; return nil end
    local current = ashita.memory.get_base('lens.dll')
    if current ~= base then block, base, looked = nil, current, -1 end
    if not current or current == 0 then return nil end
    if block == nil then
        if os.clock() - looked < 1 then return nil end
        looked = os.clock()
        local address = ashita.memory.find('lens.dll', 0, MAGIC, 0, 0)
        if not address or address == 0 then return nil end
        local found = ffi.cast('lens_warp_t*', address)
        if not abi.Accepts(found, 'lens_warp_t', 1, 'NameMask') then return nil end
        block = found
    end
    return block
end

-- The warp as it is this frame: { mode, strength, tanH, tanV }, or nil when lens is not loaded or
-- did not warp the last frame or two. Ask once a frame and hand it to Point.
function M.Current()
    local b = find()
    if b == nil or b.WarpedFrame == 0 or b.Frame - b.WarpedFrame > 2 or b.TanH <= 0 or b.TanV <= 0 then return nil end
    return { mode = tonumber(b.Mode), strength = b.Strength, tanH = b.TanH, tanV = b.TanV }
end

-- Where the world's fog is full (yalms), as lens read it this frame or lately; nil without lens (0.96 or newer),
-- or where the world has no fog.
function M.Fog()
    local b = find()
    if b == nil or not abi.Has(b, 'lens_warp_t', 'FogFrame') or b.FogFrame == 0 or b.Frame - b.FogFrame > 30 or b.FogEnd <= 0 then return nil end
    return b.FogEnd
end

-- lens 1.46: zone objects hidden behind nearer scenery, asked by vis's range test (/vis occlude). vis hands lens the
-- address of a 4-byte slot in its own memory (which it never frees), with the magic 0x434F5356 in the 4 bytes before
-- it; lens writes the address of its LensObjectHidden there while it answers (/lens cullskip count or objects) and 0
-- otherwise. SetObjectSlot(address) offers the slot; it answers whether a lens new enough (1.46) is there to take it.
-- WithdrawObjectSlot(address) takes it back, only if the block still holds that very address.
function M.SetObjectSlot(address)
    local b = find()
    if b == nil or not abi.Has(b, 'lens_warp_t', 'VisSlot') or address == nil or address == 0 then return false end
    if b.VisSlot ~= address then b.VisSlot = address end
    return true
end
function M.WithdrawObjectSlot(address)
    local b = find()
    if b == nil or not abi.Has(b, 'lens_warp_t', 'VisSlot') or address == nil or address == 0 then return false end
    if b.VisSlot == address then b.VisSlot = 0 end
    return true
end
-- What lens is doing with the slot: { level = 0 not answering, 1 counting (answers 0), 2 answering; calls, hidden in
-- the last frame }, or nil without a lens new enough (1.46).
function M.ObjectCull()
    local b = find()
    if b == nil or not abi.Has(b, 'lens_warp_t', 'ObjectHidden') then return nil end
    local frame = b.Frame - b.ObjectFrame
    local live = b.ObjectFrame ~= 0 and frame <= 2
    return { level = tonumber(b.ObjectLevel), calls = live and tonumber(b.ObjectCalls) or 0, hidden = live and tonumber(b.ObjectHidden) or 0 }
end

-- Where the warp shows the point (x, y) of a width by height screen, by the flat projection. The
-- warp covers the whole screen, so any pixels across it serve: the back buffer's, imgui's or the
-- window's. Left as it is without a warp.
function M.Point(warp, x, y, width, height)
    if warp == nil or width <= 0 or height <= 0 then return x, y end
    local s, t = M.ScreenOf(x / width, y / height, warp.tanH, warp.tanV, warp.mode, warp.strength)
    return s * width, t * height
end

return M
