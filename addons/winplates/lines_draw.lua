-- Target Lines' drawing: where each end of a line is in the world, the arc between them, and the arc
-- made into a soft band, handed to a backend to draw: into the world's picture through namehook's layers
-- (lines_layer.lua, where the plugin has them and its camera is this frame's), else over the finished frame
-- (lines_d3d.lua, the device). lines.lua requires this only at the first frame with a line to show.
--
--   draw.Begin(options)   once a frame, before the first line: whether lines can be drawn this frame
--                         (a backend open, and the camera read). Takes this frame's look from the options
--                         (Curve, Arrow Size, Body Height, the anchor settings, Hide Behind Objects, Fade
--                         Into Fog) and the zone's fog from the device
--   draw.Line(from, to, color, alpha, reach, lean)
--                         a line from one entity index to another: color its ARGB (the alpha byte not
--                         used), alpha 0 to 1, reach the share of it drawn from its start (an arrow sits
--                         on its tip, pointing the way it runs), lean 0 to 1 how much of the
--                         sideways lean it takes (none where left out: the arc stands upright). Nothing
--                         where either end is not loaded
--   draw.Finish()         the arrows over every band, the rest handed on, and the device put back
--   draw.Idle()           a frame with nothing to draw: the world's backend lets its layer go, so no line
--                         of a frame before stays drawn there (nothing while the screen's was used)
--   draw.Arc(ax, ay, az, bx, by, bz, rgb, alpha, reach, lean)
--                         the same from two world points (x, height, z; less height is higher), for the
--                         checks and for anything that has its own ends
--   draw.Anchor(index)    where a line to or from this entity attaches this frame (x, height, z), or nil
--   draw.backend          the screen's backend, what the strips are handed to when the world's cannot
--                         take them: Open, Camera, Size, Submit and Close, and Fog where it can read the
--                         device's (see lines_d3d.lua)
--   draw.Fog()            whether this frame's lines take fog, and its start, end and colour
--   draw.world            the world's backend, tried first each frame (lines_layer.lua: the same calls,
--                         and World true); nil for none. Either may be set to another before a Begin
--   draw.Vertices()       the vertex array, how many are in it and the floats a vertex (for the checks)
--   draw.World()          whether this frame's lines are in the world (for the checks)
--
-- The anchors (spec: the actor's memory). The actor's position is its feet; its skeleton's bones are
-- offsets from it. The body anchor is bone 2's x and z, Body Height of the way up from the feet to bone 2; the
-- nameplate anchor is the name's bone (or bone 2) raised by the name's height and by Anchor Height,
-- each end then pulled toward the other by Anchor Gap, at most a tenth of the way. An entity whose
-- skeleton cannot be read is taken as two yalms from feet to bone 2.
--
-- The arc. A quadratic curve from A to B whose control point is above the middle of AB by twice the
-- rise wanted (the curve reaches half its control point's height): the arc stands upright. Only a line
-- whose two ends have lines to each other leans (lean, from lines.lua): its control point goes a little
-- to the right of AB, seen from A, so the line from B to A leans the other way and the two do not lie
-- on top of each other. The rise is 0.16 of the distance, eased toward 4 yalms for far pairs (1.1 yalms at 10, 1.8 at 20), times
-- Curve. As the projection is linear, the curve's clip coordinates are the same curve of A's, C's and
-- B's: three points are transformed a line, and every sample is a blend of them.
--
-- Sampling and clipping. Thirteen samples over the part drawn (0 to reach) find where the arc is in
-- front of the camera and within the screen with a margin (a quarter of it again each side, so a soft
-- end cut there is off the screen); each stretch inside, its ends found by halving, is sampled again
-- at one point per 10 pixels or so (2 to 48 segments). No point behind the camera is ever divided by
-- its w. Both ends off the same side of the screen, or both before or beyond the depth range: nothing.
-- Each sample is moved by Lens's warp (winxi.lens) after it is projected. Depth is clip z / w, which
-- the device tests against the game's own depth with Hide Behind Objects.
--
-- The band. Two vertices a sample, 5 pixels either side of the curve along its normal on the screen,
-- across the picture's band (glow.png's right half: a white core, the colour, clear at the edges); the
-- vertex alpha falls to nothing over the last 10 pixels (less on a short line) at each end of each
-- stretch, the tip of one drawing in among them. The arrow is a square of the picture's left half, 28
-- pixels at 100% Arrow Size, on the tip where that is on the screen, turned the way the line runs there, its
-- point on the line's end. Every band and then every
-- arrow go into one strip, joined by repeated vertices, so a frame is one draw call (one more per 4096
-- vertices).
--
-- In the world. With the world's backend the same samples are kept as points of the world (blends of A,
-- C and B as they are, before the camera), and each band vertex is a point of the world: the sample moved
-- either side across the curve, along the direction square to both the curve and the line from the eye
-- to it, by the world's length that is 5 pixels there (found by projecting a small step that way: a far
-- line is as wide on the screen as a near one). The end fades and the number of samples are found on the
-- screen as before, from the samples projected (without Lens's warp: in the world, the picture is bent
-- after, lines and all). The arrow is a square along the curve and across it, Arrow Size's pixels across at
-- its depth.
--
-- Fog (Fade Into Fog). The device's fog colour and range, as the game last set them, are read each frame; with
-- a range to believe, each vertex's colour goes toward the fog's and three quarters of its solidness goes, by
-- its depth from the fog's start to its end. See ReadFog and Tint. The
-- eye is where the view and projection put a point at no depth and the screen's middle (x, y and w of
-- the clip all 0). Direct3D clips what passes behind the camera; the samples stay those in front.
--
-- Cost: each entity's anchor read once a frame (about 20 memory reads, cached by frame number); a
-- line's three points transformed, 13 blends, and a few dozen samples written. Nothing is made a frame:
-- the vertex, sample and anchor arrays are made as this loads (the orbs' grows if ever more are wanted
-- at once than it holds).
local ffi = require('ffi');

local draw = {};
draw.backend = require('lines_d3d');
draw.world = require('lines_layer');

local hasLens, lens = pcall(require, 'winxi.lens');
if (not hasLens) then lens = nil; end

local sqrt, floor, min, max, abs = math.sqrt, math.floor, math.min, math.max, math.abs;

-- The look
local BAND_HALF = 5.0              -- pixels either side of the curve
local END_FADE = 10.0              -- pixels over which each end fades in
local ARROW_PIXELS = 28            -- the arrow's cell at 100% (the arrow itself is about six tenths of it)
local ARROW_UNDER = 0.45           -- the share of the arrow's cell, back from its point, the band fades out under
local ARROW_TIP = 0.62             -- where the arrow's point is in its cell, from the middle toward the front
local FOG_FADE = 0.75              -- how much of a line's solidness full fog takes
local FOG_LEAST, FOG_MOST = 20, 20000 -- a fog end outside these is not believed
local FOG_GUESS = 0.4              -- with only the fog's end known (Lens's), its start as a share of it
local PIXELS_PER_SEGMENT = 10
local SEGMENTS_MIN, SEGMENTS_MAX = 2, 48;
local RISE, RISE_EASE = 0.16, 25   -- the rise: RISE x distance / (1 + distance / RISE_EASE)
local LEAN = 0.35                  -- the sideways lean at its most, a share of the rise
-- Clipping
local COARSE = 12                  -- segments of the first look along the arc
local GUARD = 1.25                 -- how far past the screen's edge (a share of the half screen) is kept
local NEAR_W = 1e-3
local HALVINGS = 8
-- The picture (glow.png, 128 x 64): the arrow in the left half (pointing right), the band across the right
local BAND_U0, BAND_U1, BAND_V = 64.5 / 128, 127.5 / 128, 0.5;
local ORB_U0, ORB_U1, ORB_V0, ORB_V1 = 0.5 / 128, 63.5 / 128, 0.5 / 64, 63.5 / 64;
-- The vertices: on the screen 7 floats each (x, y, depth, 1/w, colour, u, v), in the world 6 (x, y, z, colour,
-- u, v, as namehook's strip vertex); the colour's as a uint32 seen through the same memory
local SCREEN_STRIDE, WORLD_STRIDE = 7, 6;
local stride, colourAt = SCREEN_STRIDE, 4;
local CAPACITY = 4096;
local vertices = ffi.new('float[?]', CAPACITY * SCREEN_STRIDE);
local colours = ffi.cast('uint32_t*', vertices);
local used = 0;
local joinNext = false;            -- the next vertex written is written twice (the strip's join)

-- One stretch's samples: screen x, y, depth, 1/w, and the distance along it; in the world, the point too
local SAMPLES = SEGMENTS_MAX + 1;
local sx, sy, sz, sr, sd = ffi.new('double[?]', SAMPLES), ffi.new('double[?]', SAMPLES), ffi.new('double[?]', SAMPLES),
    ffi.new('double[?]', SAMPLES), ffi.new('double[?]', SAMPLES);
local wx, wy, wz = ffi.new('double[?]', SAMPLES), ffi.new('double[?]', SAMPLES), ffi.new('double[?]', SAMPLES);
local STEP = 0.01;                 -- the step projected to find a world length's pixels, a share of the depth
-- The first look's: the parameter, whether inside, and the screen point where inside
local ct, cin, cx, cy = ffi.new('double[?]', COARSE + 1), ffi.new('uint8_t[?]', COARSE + 1),
    ffi.new('double[?]', COARSE + 1), ffi.new('double[?]', COARSE + 1);

-- The arrows this frame, 9 numbers each: x, y, depth, 1/w, size, colour, and the way it points on the screen
-- (x, y, and a spare); in the world: x, y, z, 0, half its side in the world, colour, and the way it points there
local ORB = 9;
local orbCapacity, orbCount = 64, 0;
local orbs = ffi.new('double[?]', orbCapacity * ORB);

-- The anchors: stamp is the frame they were read in (its negative where not loaded)
local ENTITIES = 0x900;
local stamp = ffi.new('int32_t[?]', ENTITIES);
local anchorX, anchorY, anchorZ = ffi.new('double[?]', ENTITIES), ffi.new('double[?]', ENTITIES), ffi.new('double[?]', ENTITIES);

-- This frame
local vp = ffi.new('double[16]');
local frame = 0;
local width, height = 0, 0;
local warp = nil;
local entity = nil;
local curve, orbSize, nameplate, raise, inset, occlude = 1, ARROW_PIXELS * 0.8, false, 0, 0.5, false;
local fogOn, fogStart, fogScale, fogR, fogG, fogB = false, 0, 0, 0, 0, 0;
local bodyHeight = 0.7;
local open = false;
local active = nil;                -- this frame's backend
local world = false;               -- and whether it takes points of the world
local worldUsed = false;           -- the world's backend drew a frame since it was last let go
local eyeX, eyeY, eyeZ = 0, 0, 0;  -- the camera's place, in the world

-- The curve's clip coordinates: A's, C's and B's, blended; and in the world, their points
local a1, a2, a3, a4, c1, c2, c3, c4, b1, b2, b3, b4 = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0;
local pa = ffi.new('double[9]');   -- A's, C's and B's x, height and z

local function BlendWorld(t)
    local s = 1 - t;
    local wa, wc, wb = s * s, 2 * s * t, t * t;
    return wa * pa[0] + wc * pa[3] + wb * pa[6], wa * pa[1] + wc * pa[4] + wb * pa[7], wa * pa[2] + wc * pa[5] + wb * pa[8];
end

local function Blend(t)
    local s = 1 - t;
    local wa, wc, wb = s * s, 2 * s * t, t * t;
    return wa * a1 + wc * c1 + wb * b1, wa * a2 + wc * c2 + wb * b2, wa * a3 + wc * c3 + wb * b3, wa * a4 + wc * c4 + wb * b4;
end

local function Inside(x, y, z, w)
    if (w <= NEAR_W or z < 0 or z > w) then return false; end
    local g = GUARD * w;
    return x >= -g and x <= g and y >= -g and y <= g;
end

local function InsideAt(t)
    return Inside(Blend(t));
end

-- A point in front of the camera to the screen, Lens's warp included (none in the world: warp is nil)
local function Screen(x, y, z, w)
    local px, py = (x / w + 1) * 0.5 * width, (1 - y / w) * 0.5 * height;
    if (warp ~= nil) then px, py = lens.Point(warp, px, py, width, height); end
    return px, py, z / w, 1 / w;
end

local function Flush()
    if (used > 0) then
        active.Submit(vertices, used, occlude);
        used = 0;
    end
    joinNext = false;
end

local function Put(x, y, z, rhw, colour, u, v)
    local o = used * SCREEN_STRIDE;
    vertices[o], vertices[o + 1], vertices[o + 2], vertices[o + 3] = x, y, z, rhw;
    colours[o + 4] = colour;
    vertices[o + 5], vertices[o + 6] = u, v;
    used = used + 1;
    if (joinNext) then
        joinNext = false;
        Put(x, y, z, rhw, colour, u, v);
    end
end

-- A vertex in the world
local function PutWorld(x, y, z, colour, u, v)
    local o = used * WORLD_STRIDE;
    vertices[o], vertices[o + 1], vertices[o + 2] = x, y, z;
    colours[o + 3] = colour;
    vertices[o + 4], vertices[o + 5] = u, v;
    used = used + 1;
    if (joinNext) then
        joinNext = false;
        PutWorld(x, y, z, colour, u, v);
    end
end

-- Room for a strip of count vertices, and its join to the strip before (the last vertex again, and
-- the strip's first twice, making empty triangles between them)
local function Strip(count)
    if (used + count + 2 > CAPACITY) then Flush(); end
    if (used > 0) then
        local from, to = (used - 1) * stride, used * stride;
        for i = 0, stride - 1 do
            if (i == colourAt) then colours[to + i] = colours[from + i]; else vertices[to + i] = vertices[from + i]; end
        end
        used = used + 1;
        joinNext = true;
    end
end

-- The world's length that is pixels on the screen at the world point (x, y, z), across along the unit
-- direction (dx, dy, dz): a step of STEP of its depth that way projected, against the point's own place on
-- the screen (px, py; w its depth). nil where the step does not show (behind the camera, or no length)
local function WorldPixels(x, y, z, w, px, py, dx, dy, dz, pixels)
    local step = STEP * w;
    local qx, qy, qz = x + dx * step, y + dy * step, z + dz * step;
    local m = vp;
    local cw = qx * m[3] + qy * m[7] + qz * m[11] + m[15];
    if (cw <= NEAR_W) then return nil; end
    local ex = (((qx * m[0] + qy * m[4] + qz * m[8] + m[12]) / cw + 1) * 0.5 * width) - px;
    local ey = ((1 - (qx * m[1] + qy * m[5] + qz * m[9] + m[13]) / cw) * 0.5 * height) - py;
    local across = sqrt(ex * ex + ey * ey);
    if (across < 1e-9) then return nil; end
    return pixels * step / across;
end

local function Smooth(v)
    if (v >= 1) then return 1; end
    if (v <= 0) then return 0; end
    return v * v * (3 - 2 * v);
end

-- A vertex's colour: the line's, as solid as alpha, at depth yalms from the camera. With Fade Into Fog and the
-- zone's fog known, from the fog's start to its end the colour goes to the fog's and FOG_FADE of the solidness goes
local function Tint(rgb, alpha, depth)
    if (fogOn) then
        local f = (depth - fogStart) * fogScale;
        if (f > 0) then
            if (f > 1) then f = 1; end
            local r, g, b = floor(rgb / 65536), floor(rgb / 256) % 256, rgb % 256;
            rgb = floor(r + (fogR - r) * f + 0.5) * 65536 + floor(g + (fogG - g) * f + 0.5) * 256 + floor(b + (fogB - b) * f + 0.5);
            alpha = alpha * (1 - FOG_FADE * f);
        end
    end
    return floor(alpha * 255 + 0.5) * 0x1000000 + rgb;
end

-- The band along the samples 0 to last, in the world
local function BandWorld(last, rgb, alpha, total, fade, tip)
    local nx, ny, nz, half = 1, 0, 0, nil;
    for i = 0, last do
        local before, after = i > 0 and i - 1 or 0, i < last and i + 1 or last;
        local tx, ty, tz = wx[after] - wx[before], wy[after] - wy[before], wz[after] - wz[before];
        local x, y, z = wx[i], wy[i], wz[i];
        local vx, vy, vz = x - eyeX, y - eyeY, z - eyeZ;
        -- across: square to the curve and to the line of sight
        local cx_, cy_, cz_ = ty * vz - tz * vy, tz * vx - tx * vz, tx * vy - ty * vx;
        local length = sqrt(cx_ * cx_ + cy_ * cy_ + cz_ * cz_);
        if (length > 1e-12) then nx, ny, nz = cx_ / length, cy_ / length, cz_ / length; end
        half = WorldPixels(x, y, z, 1 / sr[i], sx[i], sy[i], nx, ny, nz, BAND_HALF) or half or 0;
        local d = sd[i];
        local colour = Tint(rgb, alpha * Smooth(min(d / fade, (total - d) / tip)), 1 / sr[i]);
        local ox, oy, oz = nx * half, ny * half, nz * half;
        PutWorld(x + ox, y + oy, z + oz, colour, BAND_U0, BAND_V);
        PutWorld(x - ox, y - oy, z - oz, colour, BAND_U1, BAND_V);
    end
end

-- The band along the samples 0 to last
local function Band(last, rgb, alpha)
    if (last < 1) then return; end
    sd[0] = 0;
    for i = 1, last do
        local dx, dy = sx[i] - sx[i - 1], sy[i] - sy[i - 1];
        sd[i] = sd[i - 1] + sqrt(dx * dx + dy * dy);
    end
    local total = sd[last];
    if (total < 1) then return; end
    local fade = min(END_FADE, total * 0.34);
    -- the far end is under the arrow: it fades from the arrow's back to its point, however big the arrow
    local tip = min(max(END_FADE, orbSize * ARROW_UNDER), total * 0.5);
    Strip((last + 1) * 2);
    if (world) then
        BandWorld(last, rgb, alpha, total, fade, tip);
        return;
    end
    local nx, ny = 0, -1;
    for i = 0, last do
        local before, after = i > 0 and i - 1 or 0, i < last and i + 1 or last;
        local tx, ty = sx[after] - sx[before], sy[after] - sy[before];
        local length = sqrt(tx * tx + ty * ty);
        if (length > 1e-6) then nx, ny = -ty / length, tx / length; end
        local d = sd[i];
        local colour = Tint(rgb, alpha * Smooth(min(d / fade, (total - d) / tip)), 1 / sr[i]);
        local ox, oy = nx * BAND_HALF, ny * BAND_HALF;
        Put(sx[i] + ox, sy[i] + oy, sz[i], sr[i], colour, BAND_U0, BAND_V);
        Put(sx[i] - ox, sy[i] - oy, sz[i], sr[i], colour, BAND_U1, BAND_V);
    end
end

-- One stretch of the arc, t0 to t1, sampled about length pixels long
local function Stretch(t0, t1, length, rgb, alpha)
    local segments = max(SEGMENTS_MIN, min(SEGMENTS_MAX, floor(length / PIXELS_PER_SEGMENT + 0.999)));
    local last = -1;
    for k = 0, segments do
        local t = t0 + (t1 - t0) * k / segments;
        local x, y, z, w = Blend(t);
        if (w <= NEAR_W) then
            -- (only at a stretch's very end, from rounding) the band so far is kept
            Band(last, rgb, alpha);
            last = -1;
        else
            last = last + 1;
            sx[last], sy[last], sz[last], sr[last] = Screen(x, y, z, w);
            if (world) then wx[last], wy[last], wz[last] = BlendWorld(t); end
        end
    end
    Band(last, rgb, alpha);
end

-- Where the arc goes from outside to inside, between tOut and tIn
local function Edge(tOut, tIn)
    for _ = 1, HALVINGS do
        local m = (tOut + tIn) * 0.5;
        if (InsideAt(m)) then tIn = m; else tOut = m; end
    end
    return tIn;
end

local function Orb(x, y, z, rhw, colour, size, dx, dy, dz)
    if (orbCount == orbCapacity) then
        local bigger = ffi.new('double[?]', orbCapacity * 2 * ORB);
        ffi.copy(bigger, orbs, orbCapacity * ORB * ffi.sizeof('double'));
        orbs, orbCapacity = bigger, orbCapacity * 2;
    end
    local o = orbCount * ORB;
    orbs[o], orbs[o + 1], orbs[o + 2], orbs[o + 3], orbs[o + 4], orbs[o + 5] = x, y, z, rhw, size, colour;
    orbs[o + 6], orbs[o + 7], orbs[o + 8] = dx, dy, dz;
    orbCount = orbCount + 1;
end

local function Transform(x, y, z)
    local m = vp;
    return x * m[0] + y * m[4] + z * m[8] + m[12], x * m[1] + y * m[5] + z * m[9] + m[13],
        x * m[2] + y * m[6] + z * m[10] + m[14], x * m[3] + y * m[7] + z * m[11] + m[15];
end

function draw.Arc(ax, ay, az, bx, by, bz, rgb, alpha, reach, lean)
    if (not open) then return; end
    local dx, dy, dz = bx - ax, by - ay, bz - az;
    local distance = sqrt(dx * dx + dy * dy + dz * dz);
    if (distance < 1e-3) then return; end
    local lift = 2 * RISE * distance / (1 + distance / RISE_EASE) * curve;
    local across = sqrt(dx * dx + dz * dz);
    local sideX, sideZ = 1, 0;
    if (across > 1e-4) then sideX, sideZ = dz / across, -dx / across; end
    lean = lift * LEAN * (lean or 0);
    a1, a2, a3, a4 = Transform(ax, ay, az);
    b1, b2, b3, b4 = Transform(bx, by, bz);
    pa[0], pa[1], pa[2], pa[6], pa[7], pa[8] = ax, ay, az, bx, by, bz;
    -- both ends off the same side: nothing (left, right, below and above only where both are in front)
    if ((a3 < 0 and b3 < 0) or (a3 > a4 and b3 > b4)) then return; end
    if (a4 > 0 and b4 > 0 and ((a1 < -a4 and b1 < -b4) or (a1 > a4 and b1 > b4) or (a2 < -a4 and b2 < -b4) or (a2 > a4 and b2 > b4))) then
        return;
    end
    pa[3], pa[4], pa[5] = (ax + bx) * 0.5 + sideX * lean, (ay + by) * 0.5 - lift, (az + bz) * 0.5 + sideZ * lean;
    c1, c2, c3, c4 = Transform(pa[3], pa[4], pa[5]);

    if (reach > 1) then reach = 1; end
    if (reach <= 0) then return; end
    -- the first look: which samples are inside, and their screen points
    for i = 0, COARSE do
        local t = reach * i / COARSE;
        local x, y, z, w = Blend(t);
        ct[i] = t;
        if (Inside(x, y, z, w)) then
            cin[i] = 1;
            cx[i], cy[i] = Screen(x, y, z, w);
        else
            cin[i] = 0;
        end
    end
    -- each stretch inside, its ends found more closely
    local i = 0;
    while (i <= COARSE) do
        if (cin[i] == 1) then
            local j = i;
            while (j < COARSE and cin[j + 1] == 1) do j = j + 1; end
            local t0 = i == 0 and 0 or Edge(ct[i - 1], ct[i]);
            local t1 = j == COARSE and reach or Edge(ct[j + 1], ct[j]);
            local length = 0;
            for k = i + 1, j do
                local ex, ey = cx[k] - cx[k - 1], cy[k] - cy[k - 1];
                length = length + sqrt(ex * ex + ey * ey);
            end
            -- the pieces found past the first look's samples, as long again for each share of the step
            local step = reach / COARSE;
            length = length + (length / max(1, j - i)) * ((ct[i] - t0) + (t1 - ct[j])) / step;
            if (t1 > t0) then Stretch(t0, t1, max(length, PIXELS_PER_SEGMENT), rgb, alpha); end
            i = j + 1;
        else
            i = i + 1;
        end
    end
    -- the arrow on the tip, pointing the way the line runs there, where the tip is on the screen
    local x, y, z, w = Blend(reach);
    if (w > NEAR_W and z >= 0 and z <= w and x >= -w and x <= w and y >= -w and y <= w) then
        local px, py, pz, rhw = Screen(x, y, z, w);
        local colour = Tint(rgb, alpha, w);
        if (world) then
            -- the way the curve runs at the tip, and its half side in the world, measured across both that and
            -- the line of sight (level where the two are one)
            local ox, oy, oz = BlendWorld(reach);
            local s = 1 - reach;
            local tx, ty, tz = s * (pa[3] - pa[0]) + reach * (pa[6] - pa[3]), s * (pa[4] - pa[1]) + reach * (pa[7] - pa[4]),
                s * (pa[5] - pa[2]) + reach * (pa[8] - pa[5]);
            local length = sqrt(tx * tx + ty * ty + tz * tz);
            if (length > 1e-9) then
                tx, ty, tz = tx / length, ty / length, tz / length;
                local vx, vy, vz = ox - eyeX, oy - eyeY, oz - eyeZ;
                local rx, ry, rz = ty * vz - tz * vy, tz * vx - tx * vz, tx * vy - ty * vx;
                length = sqrt(rx * rx + ry * ry + rz * rz);
                if (length < 1e-9) then
                    rx, ry, rz = -vz, 0, vx;
                    length = sqrt(rx * rx + rz * rz);
                    if (length < 1e-9) then rx, rz, length = 1, 0, 1; end
                end
                local half = WorldPixels(ox, oy, oz, w, px, py, rx / length, ry / length, rz / length, orbSize * 0.5);
                if (half ~= nil) then Orb(ox, oy, oz, 0, colour, half, tx, ty, tz); end
            end
        else
            -- the way it runs on the screen: from a point a little back along it, Lens's warp and all
            local dx, dy = 1, 0;
            local bx_, by_, bz_, bw = Blend(reach * 0.97);
            if (bw > NEAR_W) then
                local qx, qy = Screen(bx_, by_, bz_, bw);
                local length = sqrt((px - qx) * (px - qx) + (py - qy) * (py - qy));
                if (length > 1e-6) then dx, dy = (px - qx) / length, (py - qy) / length; end
            end
            Orb(px, py, pz, rhw, colour, orbSize, dx, dy, 0);
        end
    end
end

-- The bone's offset from the actor (x, height, z), or nil where the skeleton cannot be read
local function Bone(actor, bone)
    local read32 = ashita.memory.read_uint32;
    local base = read32(actor + 0x6B8);
    if (base == nil or base == 0) then return nil; end
    local holder = read32(base + 0x0C);
    if (holder == nil or holder == 0) then return nil; end
    local skeleton = read32(holder);
    if (skeleton == nil or skeleton == 0) then return nil; end
    local bones = ashita.memory.read_uint16(skeleton + 0x32);
    if (bones == nil or bone >= bones) then return nil; end
    local entry = skeleton + 0x30 + 0x04 + 0x1E * bones + 4 + bone * 0x1A;
    local read = ashita.memory.read_float;
    local x, y, z = read(entry + 0x0E), read(entry + 0x12), read(entry + 0x16);
    -- not a number, or far from any body: not trusted
    if (x == nil or y == nil or z == nil or x ~= x or y ~= y or z ~= z or abs(x) > 50 or abs(y) > 50 or abs(z) > 50) then
        return nil;
    end
    return x, y, z;
end

local function Read(index)
    local actor = entity:GetActorPointer(index);
    if (actor == nil or actor == 0) then return false; end
    local read = ashita.memory.read_float;
    local fx, fy, fz = read(actor + 0x678), read(actor + 0x67C), read(actor + 0x680);
    if (fx == nil or fy == nil or fz == nil or fx ~= fx or fy ~= fy or fz ~= fz) then return false; end
    local x, y, z;
    if (nameplate) then
        local bone = ashita.memory.read_uint8(actor + 0x8A7) or 2;
        if (bone > 63) then bone = 2; end
        local ox, oy, oz = Bone(actor, bone);
        if (ox == nil and bone ~= 2) then ox, oy, oz = Bone(actor, 2); end
        local nameHeight = read(actor + 0x8C0) or 0;
        if (nameHeight ~= nameHeight or abs(nameHeight) > 50) then nameHeight = 0; end
        if (ox == nil) then ox, oy, oz = 0, -2, 0; end
        x, z = fx + ox, fz + oz;
        y = fy + oy + nameHeight;
        -- up: from the feet toward the name's bone
        y = y + (oy < 0 and -1 or 1) * raise;
    else
        local ox, oy, oz = Bone(actor, 2);
        if (ox == nil) then ox, oy, oz = 0, -2, 0; end
        x, z = fx + ox, fz + oz;
        y = fy + oy * bodyHeight;
    end
    anchorX[index], anchorY[index], anchorZ[index] = x, y, z;
    return true;
end

function draw.Anchor(index)
    if (index == nil or index < 0 or index >= ENTITIES or entity == nil) then return nil; end
    local seen = stamp[index];
    if (seen == -frame) then return nil; end
    if (seen ~= frame) then
        if (not Read(index)) then stamp[index] = -frame; return nil; end
        stamp[index] = frame;
    end
    return anchorX[index], anchorY[index], anchorZ[index];
end

local toldBroken = false;

-- The eye: the point the camera puts at the middle of the screen at no depth (clip x, y and w all 0), by
-- Cramer's rule; false where there is none (no perspective)
local function Eye()
    local m = vp;
    local a11, a12, a13, r1 = m[0], m[4], m[8], -m[12];
    local a21, a22, a23, r2 = m[1], m[5], m[9], -m[13];
    local a31, a32, a33, r3 = m[3], m[7], m[11], -m[15];
    local det = a11 * (a22 * a33 - a23 * a32) - a12 * (a21 * a33 - a23 * a31) + a13 * (a21 * a32 - a22 * a31);
    if (abs(det) < 1e-12) then return false; end
    eyeX = (r1 * (a22 * a33 - a23 * a32) - a12 * (r2 * a33 - a23 * r3) + a13 * (r2 * a32 - a22 * r3)) / det;
    eyeY = (a11 * (r2 * a33 - a23 * r3) - r1 * (a21 * a33 - a23 * a31) + a13 * (a21 * r3 - r2 * a31)) / det;
    eyeZ = (a11 * (a22 * r3 - r2 * a32) - a12 * (a21 * r3 - r2 * a31) + r1 * (a21 * a32 - a22 * a31)) / det;
    return true;
end

-- This frame's backend: the world's where it opens and its camera is had, else the screen's; nil for none
local function Choose()
    local w = draw.world;
    if (w ~= nil and w.Open()) then
        if (w.Camera(vp) and Eye()) then
            worldUsed = true;
            return w, true;
        end
        worldUsed = true; -- opened, its layer begun: let go below
    end
    if (worldUsed and w ~= nil) then
        worldUsed = false;
        w.Idle();
    end
    local backend = draw.backend;
    if (not backend.Open()) then
        -- a backend that gave up (no picture, no device types) says so once: else nothing is seen and nothing said
        if (not toldBroken and backend.State ~= nil and select(2, backend.State())) then
            toldBroken = true;
            print('[winplates] Target Lines cannot draw: assets\\lines\\glow.png or the device could not be made ready.');
        end
        return nil;
    end
    if (not backend.Camera(vp)) then return nil; end
    return backend, false;
end

function draw.Idle()
    if (worldUsed and draw.world ~= nil) then
        worldUsed = false;
        draw.world.Idle();
    end
end

-- The zone's fog for this frame's lines: the device's fog colour and range as the game last set them (the screen
-- backend reads them), the range believed only where it is one (in yalms, the end past the start and within
-- FOG_LEAST to FOG_MOST); else the end Lens read from the world's shaders, the start guessed; else none
local function ReadFog(wanted)
    fogOn = false;
    if (not wanted) then return; end
    local read = draw.backend ~= nil and draw.backend.Fog or nil;
    if (read == nil) then return; end
    local colour, from, to = read();
    if (colour == nil) then return; end
    if (not (from == from and to == to and from >= 0 and to > from and to >= FOG_LEAST and to <= FOG_MOST)) then
        to = (lens ~= nil and lens.Fog ~= nil) and lens.Fog() or nil;
        if (to == nil or not (to >= FOG_LEAST and to <= FOG_MOST)) then return; end
        from = to * FOG_GUESS;
    end
    fogStart, fogScale = from, 1 / (to - from);
    fogR, fogG, fogB = floor(colour / 65536) % 256, floor(colour / 256) % 256, colour % 256;
    fogOn = true;
end

-- For the checks and the diagnostics: whether this frame's lines take fog, its start and end and its colour
function draw.Fog()
    if (not fogOn) then return false; end
    return true, fogStart, fogStart + 1 / fogScale, fogR * 65536 + fogG * 256 + fogB;
end

function draw.Begin(options)
    open = false;
    local backend, inWorld = Choose();
    if (backend == nil) then return false; end
    active, world = backend, inWorld;
    stride, colourAt = world and WORLD_STRIDE or SCREEN_STRIDE, world and 3 or 4;
    width, height = backend.Size();
    warp = (not world and lens ~= nil) and lens.Current() or nil;
    frame = frame + 1;
    if (frame > 0x3FFFFFFF) then
        frame = 1;
        ffi.fill(stamp, ENTITIES * ffi.sizeof('int32_t'));
    end
    entity = AshitaCore:GetMemoryManager():GetEntity();
    curve = options.targetLinesCurve[1] / 100;
    orbSize = ARROW_PIXELS * options.targetLinesOrbScale[1] / 100;
    ReadFog(options.targetLinesFog == nil or options.targetLinesFog[1] ~= false);
    bodyHeight = options.targetLinesBodyHeight[1] / 100;
    nameplate = options.targetLinesNameplateAnchor[1] == true;
    raise = options.targetLinesNameplateRaise[1] / 10;
    inset = options.targetLinesNameplateInset[1] / 10;
    occlude = options.targetLinesOcclude[1] == true;
    used, orbCount, joinNext = 0, 0, false;
    open = true;
    return true;
end

function draw.Line(from, to, color, alpha, reach, lean)
    if (not open) then return; end
    local ax, ay, az = draw.Anchor(from);
    if (ax == nil) then return; end
    local bx, by, bz = draw.Anchor(to);
    if (bx == nil) then return; end
    if (nameplate) then
        local dx, dy, dz = bx - ax, by - ay, bz - az;
        local length = sqrt(dx * dx + dy * dy + dz * dz);
        if (length > 1e-6) then
            local pull = min(inset, length * 0.1) / length;
            ax, ay, az, bx, by, bz = ax + dx * pull, ay + dy * pull, az + dz * pull, bx - dx * pull, by - dy * pull, bz - dz * pull;
        end
    end
    draw.Arc(ax, ay, az, bx, by, bz, color % 0x1000000, alpha, reach, lean);
end

-- An arrow in the world: a square spanned by the way it points and by across (square to that and to the line of
-- sight, level where the two are one), half its side out from its middle each way, its point on the line's end
local function ArrowWorld(x, y, z, half, colour, tx, ty, tz)
    local vx, vy, vz = x - eyeX, y - eyeY, z - eyeZ;
    local rx, ry, rz = ty * vz - tz * vy, tz * vx - tx * vz, tx * vy - ty * vx;
    local length = sqrt(rx * rx + ry * ry + rz * rz);
    if (length < 1e-9) then
        rx, ry, rz = -vz, 0, vx;
        length = sqrt(rx * rx + rz * rz);
        if (length < 1e-9) then rx, rz, length = 1, 0, 1; end
    end
    rx, ry, rz = rx / length * half, ry / length * half, rz / length * half;
    tx, ty, tz = tx * half, ty * half, tz * half;
    x, y, z = x - tx * ARROW_TIP, y - ty * ARROW_TIP, z - tz * ARROW_TIP;
    Strip(4);
    PutWorld(x - tx - rx, y - ty - ry, z - tz - rz, colour, ORB_U0, ORB_V0);
    PutWorld(x + tx - rx, y + ty - ry, z + tz - rz, colour, ORB_U1, ORB_V0);
    PutWorld(x - tx + rx, y - ty + ry, z - tz + rz, colour, ORB_U0, ORB_V1);
    PutWorld(x + tx + rx, y + ty + ry, z + tz + rz, colour, ORB_U1, ORB_V1);
end

function draw.Finish()
    if (not open) then return; end
    open = false;
    for i = 0, orbCount - 1 do
        local o = i * ORB;
        local x, y, z, rhw, colour = orbs[o], orbs[o + 1], orbs[o + 2], orbs[o + 3], orbs[o + 5];
        if (world) then
            ArrowWorld(x, y, z, orbs[o + 4], colour, orbs[o + 6], orbs[o + 7], orbs[o + 8]);
        else
            local half = orbs[o + 4] * 0.5;
            local dx, dy = orbs[o + 6] * half, orbs[o + 7] * half;
            x, y = x - dx * ARROW_TIP, y - dy * ARROW_TIP;
            Strip(4);
            Put(x - dx + dy, y - dy - dx, z, rhw, colour, ORB_U0, ORB_V0);
            Put(x + dx + dy, y + dy - dx, z, rhw, colour, ORB_U1, ORB_V0);
            Put(x - dx - dy, y - dy + dx, z, rhw, colour, ORB_U0, ORB_V1);
            Put(x + dx - dy, y + dy + dx, z, rhw, colour, ORB_U1, ORB_V1);
        end
    end
    Flush();
    active.Close();
end

function draw.Vertices()
    return vertices, used, stride;
end

function draw.World()
    return world;
end

-- For the checks: the strip's vertex i (on the screen x, y, z, 1/w, colour, u, v; in the world x, y, z, 0,
-- colour, u, v)
function draw.Vertex(i)
    local o = i * stride;
    if (world) then
        return vertices[o], vertices[o + 1], vertices[o + 2], 0, colours[o + 3], vertices[o + 4], vertices[o + 5];
    end
    return vertices[o], vertices[o + 1], vertices[o + 2], vertices[o + 3], colours[o + 4], vertices[o + 5], vertices[o + 6];
end

return draw;
