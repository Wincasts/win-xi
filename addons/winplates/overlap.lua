-- Overlapping Names: where two names would be drawn on the same pixels, the nearer stays and the other
-- is lifted onto a line of its own above it, or dimmed where there is no room (Separate Overlapping Names,
-- Dim Covered Names: off to begin with). And Keep Target Name Clear (overlapTargetFront, on to begin with):
-- with those two on, the sub target and the target count as nearest of all; with both off, only the names
-- over the sub target's or the target's are lifted clear of them, and every other is left where it is.
--
--   overlap.Defaults(options), overlap.Settle(options)   its settings, as readability.lua's
--   overlap.Begin(options, hook, frame, now, scale, subtarget)   each frame, before the names are drawn:
--                     places the names that were drawn last frame, by the rectangle each took then
--                     (scale is what nameplates.BeginDrawing gave; subtarget the sub target's index or 0).
--                     Nothing at all while the three switches are off and every name is back in its place,
--                     nor under Keep Target Name Clear alone in a frame with no target or sub target drawn
--   overlap.Lift(index)       how far up the name is moved now, in the picture's pixels, eased; 0 off
--   overlap.Opacity(index)    what the name's opacity is multiplied by now, eased; 1 off
--   overlap.Record(index, serverId, frame)   after the name's EndName: the rectangle round its quads
--   overlap.Place(entries, count, limit, dim, gap, hold)   the placing itself, apart for the checks
--   overlap.Clear(entry, n, x0s, y0s, x1s, y1s, gap, hold)   Keep Target Name Clear's, one name, apart too
--   overlap.Ease(state, dt)   a state's lift and opacity moved toward where they were placed
--   overlap.Draw(options)     the Overlapping Names section, in the Behaviour tab (behaviour.lua)
--   overlap.DrawTarget(options)   the Keep Target Name Clear row, first in Target And Subtarget there
--   overlap.Diagnostics(), overlap.Reset()
--
-- A name's rectangle is measured as its quads are given (nameplates.Measure), in the picture's pixels
-- from its anchor, before any lift: so it does not move as the name moves. The anchors are placed in the
-- same pixels: nameplates.Screen's imgui pixels times the drawing's scale, x as y, as BeginDrawing's
-- horizontal fit leaves a name's layout. The plugin writes depth only where a name is at least half
-- solid, so a dimmed name (Covered Opacity, under 50%) never hides another.
local bit = require('bit');
local plates = require('winxi.nameplates');
local invisible = require('invisible');
local overlap = {};

local specs = {
    { 'overlapSeparate', false }, { 'overlapMaxLines', 3, 1, 6 },
    { 'overlapDim', false }, { 'overlapDimOpacity', 30, 10, 45 },
    { 'overlapTargetFront', true },
};
function overlap.Defaults(options)
    for _, spec in ipairs(specs) do options[spec[1]] = T{ spec[2] }; end
end
local function finite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge; end
function overlap.Settle(options)
    for _, spec in ipairs(specs) do
        local value = options[spec[1]];
        if type(value) ~= 'table' or type(value[1]) ~= type(spec[2]) or (spec[3] and not finite(value[1])) then
            value = T{ spec[2] }; options[spec[1]] = value;
        end
        if spec[3] then value[1] = math.max(spec[3], math.min(spec[4], math.floor(value[1]))); end
    end
end

local GAP = 2;          -- screen pixels between a lifted name's foot and the top of the one under it,
                        -- more by Text Outline's thickness, which is drawn outside the quads measured
local HOLD = 6;         -- screen pixels a lower line must be clear by before a lifted name goes back to it
local COLUMN = 96;      -- picture pixels: the width of the columns names are sorted into to be compared
local COLUMNS = 64;     -- columns kept; a name past the last is counted in the last
local SETTLE = 0.045;   -- seconds: the ease's time, about a third of its whole, which is done in some 130 ms
local OMEGA = 2 / SETTLE;
local DEPTH_HOLD, DEPTH_PART = 0.4, 0.02; -- yalms, and a part of the depth: how much further one name must
                                          -- be before it gives way to another it was ahead of

-- One kept for each entity's name, by index, and reused: where it was placed and where it is drawn now
local states = {};
local function stateOf(index)
    local state = states[index];
    if state == nil then
        state = { line = 0, covered = false, lift = 0, liftV = 0, liftWant = 0, fade = 1, fadeV = 0, fadeWant = 1,
            seen = -1, boxFrame = -1, boxId = -1, x0 = 0, y0 = 0, x1 = 0, y1 = 0 };
        states[index] = state;
    end
    return state;
end

local active, frameNow, lastNow = false, -1, nil;
local lifted, dimmed = 0, 0;
-- what Begin did last: 'all' (Separate or Dim), 'target' (Keep Target Name Clear alone), 'settle' (all
-- off, names still easing back), 'idle' (Keep Target Name Clear with no target or subtarget drawn)
local mode = 'idle';
local kept = 0;   -- the names Keep Target Name Clear alone placed last (count is Place's list)
local moving = 0; -- names lifted or faded after last frame's ease, or still easing back

-- The names placed this frame, in the order they were placed, kept from one frame to the next; and the
-- ones new this frame, to go after them
local entries, count, fresh = {}, 0, {};

-- The names already placed this frame: their rectangles, and by column the ones each column holds
local ox0, oy0, ox1, oy1, placed = {}, {}, {}, {}, 0;
local columns, filled = {}, {};
for c = 0, COLUMNS - 1 do columns[c], filled[c] = {}, 0; end

local function columnOf(x)
    local c = math.floor(x / COLUMN);
    return c < 0 and 0 or (c >= COLUMNS and COLUMNS - 1 or c);
end

local function before(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank; end
    if a.state.depthKey ~= b.state.depthKey then return a.state.depthKey < b.state.depthKey; end
    return a.index < b.index;
end

-- entries[1..count]: each { index, rank (0 the sub target, 1 the target, 2 any other), depth, the
-- rectangle at its own place x0, y0, x1, y1 (y down), state }. Nearest first, each is put on the lowest
-- line from its own place up where it overlaps none put before it, lifted over the names in its way,
-- a line at a time, up to limit lines (0: none); with none free it is covered, stays at its own place,
-- and is dimmed where dim is. A lifted name goes back down only to a line clear by hold; a covered one
-- comes back only to a line clear by hold. A covered name that is dimmed is in no one's way.
function overlap.Place(list, n, limit, dim, gap, hold)
    for i = 1, n do
        local e = list[i];
        local state = e.state;
        local key = state.depthKey;
        if key == nil or math.abs(e.depth - key) > DEPTH_HOLD + DEPTH_PART * e.depth then
            state.depthKey = e.depth;
        end
    end
    -- an insertion sort: the list comes in last frame's order, nearly sorted already, and this is then
    -- next to nothing (table.sort calls the comparison from C, every time). Every tie is named, so the
    -- order is the same each frame
    for i = 2, n do
        local e = list[i];
        local j = i - 1;
        while j >= 1 and before(e, list[j]) do
            list[j + 1] = list[j];
            j = j - 1;
        end
        list[j + 1] = e;
    end

    placed = 0;
    for c = 0, COLUMNS - 1 do filled[c] = 0; end
    for i = 1, n do
        local e = list[i];
        local state = e.state;
        local was = state.covered and math.huge or state.line;
        local x0, y0, x1, y1 = e.x0, e.y0, e.x1, e.y1;
        local c0, c1 = columnOf(x0 - hold), columnOf(x1 + hold);
        local line, lift, covered = 0, 0, false;
        while true do
            local pad = line < was and hold or 0;
            local top, foot = y0 - lift, y1 - lift;
            local need = nil;
            for c = c0, c1 do
                local column = columns[c];
                for k = 1, filled[c] do
                    local o = column[k];
                    if x0 < ox1[o] + pad and ox0[o] < x1 + pad and top < oy1[o] + pad and oy0[o] < foot + pad then
                        local want = y1 - oy0[o] + gap;
                        if need == nil or want > need then need = want; end
                    end
                end
            end
            if need == nil then break; end
            line = line + 1;
            if line > limit then covered = true; break; end
            if need > lift then lift = need; end
        end
        if covered then lift = 0; end
        state.line, state.covered = covered and limit + 1 or line, covered;
        state.liftWant = lift;
        state.fadeWant = (covered and dim) or 1;
        if not (covered and dim) then
            placed = placed + 1;
            ox0[placed], oy0[placed], ox1[placed], oy1[placed] = x0, y0 - lift, x1, y1 - lift;
            for c = columnOf(x0), columnOf(x1) do
                filled[c] = filled[c] + 1;
                columns[c][filled[c]] = placed;
            end
        end
    end
end

-- Keep Target Name Clear by itself (overlapTargetFront, with Separate and Dim off): one name against
-- the boxes of the sub target and the target alone, fx0..fy1[1..n], as they are placed. Where it
-- overlaps one it is lifted clear of it, its foot gap above the box's top, and tried again, at most
-- once for each box; a name already lifted goes back down only where its own place is clear by hold.
-- Never covered, never dimmed, and in no other name's way: names not touching the two are left alone.
function overlap.Clear(e, n, fx0, fy0, fx1, fy1, gap, hold)
    local state = e.state;
    local was = state.line;
    local x0, y0, x1, y1 = e.x0, e.y0, e.x1, e.y1;
    local line, lift = 0, 0;
    while line <= n do
        local pad = line < was and hold or 0;
        local top, foot = y0 - lift, y1 - lift;
        local need = nil;
        for f = 1, n do
            if x0 < fx1[f] + pad and fx0[f] < x1 + pad and top < fy1[f] + pad and fy0[f] < foot + pad then
                local want = y1 - fy0[f] + gap;
                if need == nil or want > need then need = want; end
            end
        end
        if need == nil then break; end
        line = line + 1;
        if need > lift then lift = need; end
    end
    state.line, state.covered, state.liftWant, state.fadeWant = line, false, lift, 1;
end

-- A critically damped spring toward the target: no overshoot, starting and ending gently, the same
-- at any frame rate (the step is exact for a target that holds still through it)
local function spring(x, v, target, dt, near)
    local d = x - target;
    local e = math.exp(-OMEGA * dt);
    local t = (v + OMEGA * d) * dt;
    x, v = target + (d + t) * e, (v - OMEGA * t) * e;
    if math.abs(x - target) < near and math.abs(v) < near * OMEGA then return target, 0; end
    return x, v;
end

function overlap.Ease(state, dt)
    if state.lift ~= state.liftWant or state.liftV ~= 0 then
        state.lift, state.liftV = spring(state.lift, state.liftV, state.liftWant, dt, 0.1);
    end
    if state.fade ~= state.fadeWant or state.fadeV ~= 0 then
        state.fade, state.fadeV = spring(state.fade, state.fadeV, state.fadeWant, dt, 0.002);
        state.fade = math.max(0, math.min(1, state.fade));
    end
end

function overlap.Reset()
    states, active, frameNow, lastNow, lifted, dimmed, count, moving, mode = {}, false, -1, nil, 0, 0, 0, 0, 'idle';
    for i = 1, #entries do entries[i] = nil; end
    plates.Measure(false);
end

local imgui = nil;
local WANTED, ON_SCREEN, TARGET = plates.Flag.Wanted, plates.Flag.OnScreen, plates.Flag.Target;

-- Whether a listed name has a box from last frame to be placed by
local function placeable(name, state, frame)
    return state ~= nil and state.boxFrame == frame - 1 and state.boxId == name.ServerId
        and bit.band(name.Flags, WANTED) ~= 0 and bit.band(name.Flags, ON_SCREEN) ~= 0
        and not invisible.Is(name.ServerId);
end

-- The sub target's and the target's boxes, as Keep Target Name Clear places them
local fx0, fy0, fx1, fy1, fronts = {}, {}, {}, {}, {};

-- Keep Target Name Clear by itself, or (n = 0) every name easing back once all three switches are off or
-- the target and sub target are gone: the two boxes placed, the sub target's first, then every other
-- drawn name against them alone
local function keepClear(hook, frame, dt, kx, ky, n, gap, hold)
    lifted, dimmed, moving, kept = 0, 0, 0, 0;
    for f = 1, n do
        local name, state = fronts[f], states[fronts[f].EntityIndex];
        local x, y = name.ScreenX * kx, name.ScreenY * ky;
        local e = state.entry;
        if e == nil then e = { index = name.EntityIndex, state = state }; state.entry = e; end
        e.x0, e.y0, e.x1, e.y1 = x + state.x0, y + state.y0, x + state.x1, y + state.y1;
        if state.seen ~= frame - 1 then
            state.line, state.lift, state.liftV, state.fade, state.fadeV = 0, 0, 0, 1, 0;
        end
        overlap.Clear(e, f - 1, fx0, fy0, fx1, fy1, gap, hold);
        fx0[f], fy0[f], fx1[f], fy1[f] = e.x0, e.y0 - state.liftWant, e.x1, e.y1 - state.liftWant;
        state.frontFrame = frame;
    end
    for i = 0, hook.Count - 1 do
        local name = hook.Names[i];
        local state = states[name.EntityIndex];
        if placeable(name, state, frame) then
            if state.seen ~= frame - 1 then
                state.line, state.lift, state.liftV, state.fade, state.fadeV = 0, 0, 0, 1, 0;
            end
            if state.frontFrame ~= frame then
                local e = state.entry;
                if e == nil then e = { index = name.EntityIndex, state = state }; state.entry = e; end
                local x, y = name.ScreenX * kx, name.ScreenY * ky;
                e.x0, e.y0, e.x1, e.y1 = x + state.x0, y + state.y0, x + state.x1, y + state.y1;
                overlap.Clear(e, n, fx0, fy0, fx1, fy1, gap, hold);
            end
            overlap.Ease(state, dt);
            state.seen = frame;
            kept = kept + 1;
            if state.liftWant > 0 then lifted = lifted + 1; end
            -- lifted, or still easing: kept up to date until it is back where it stands
            if state.lift ~= 0 or state.liftV ~= 0 or state.fade ~= 1 or state.fadeV ~= 0 then
                moving = moving + 1;
            end
        end
    end
end

function overlap.Begin(options, hook, frame, now, scale, subtarget)
    local separate = options.overlapSeparate ~= nil and options.overlapSeparate[1] == true;
    local dim = options.overlapDim ~= nil and options.overlapDim[1] == true;
    local front = options.overlapTargetFront ~= nil and options.overlapTargetFront[1] == true;
    -- all off: names lifted or faded ease back first, and only then is nothing measured
    if not (separate or dim or front) and (not active or moving == 0) then
        if active then
            active, lifted, dimmed, mode = false, 0, 0, 'idle';
            plates.Measure(false);
        end
        return;
    end
    if not active then plates.Measure(true); end
    active, frameNow = true, frame;
    local dt = lastNow ~= nil and math.max(0, math.min(0.1, now - lastNow)) or 0;
    lastNow = now;
    if hook.Width <= 0 or hook.Height <= 0 then return; end

    local n = 0;
    if not (separate or dim) then
        -- Keep Target Name Clear alone: the sub target and the target among the drawn names, if any
        if front then
            local sub, target = nil, nil;
            for i = 0, hook.Count - 1 do
                local name = hook.Names[i];
                if (subtarget ~= 0 and name.EntityIndex == subtarget) or bit.band(name.Flags, TARGET) ~= 0 then
                    if placeable(name, states[name.EntityIndex], frame) then
                        if subtarget ~= 0 and name.EntityIndex == subtarget then sub = name; else target = target or name; end
                    end
                end
            end
            if sub ~= nil then n = n + 1; fronts[n] = sub; end
            if target ~= nil then n = n + 1; fronts[n] = target; end
        end
        -- nothing at all with neither drawn and nothing easing back
        if n == 0 and moving == 0 then
            lifted, dimmed, mode = 0, 0, 'idle';
            return;
        end
    end

    imgui = imgui or require('imgui');
    local display = imgui.GetIO().DisplaySize;
    local kx, ky = display.x / hook.Width * scale, display.y / hook.Height * scale;
    local gap = (GAP + 2 * math.max(0, math.min(3, tonumber(options.outline and options.outline[1]) or 0))) * scale;
    if not (separate or dim) then
        mode = n > 0 and 'target' or 'settle';
        keepClear(hook, frame, dt, kx, ky, n, gap, HOLD * scale);
        return;
    end
    mode = 'all';
    local news = 0;
    for i = 0, hook.Count - 1 do
        local name = hook.Names[i];
        local index = name.EntityIndex;
        local state = states[index];
        if placeable(name, state, frame) then
            -- each state has its entry, made once
            local e = state.entry;
            if e == nil then e = { index = index, state = state }; state.entry = e; end
            local x, y = name.ScreenX * kx, name.ScreenY * ky;
            e.depth = name.Depth;
            e.rank = (front and subtarget ~= 0 and index == subtarget) and 0
                or ((front and bit.band(name.Flags, TARGET) ~= 0) and 1 or 2);
            e.x0, e.y0, e.x1, e.y1 = x + state.x0, y + state.y0, x + state.x1, y + state.y1;
            state.listed = frame;
            -- not drawn last frame: drawn where it stands, unlifted, and eased from there
            if state.seen ~= frame - 1 then
                state.line, state.covered, state.lift, state.liftV, state.fade, state.fadeV = 0, false, 0, 0, 1, 0;
            end
            -- not in last frame's list (new, or placed by Keep Target Name Clear alone): after it
            if state.placed ~= frame - 1 then
                news = news + 1;
                fresh[news] = e;
            end
        end
    end
    -- last frame's, less those gone, then the new
    local n = 0;
    for i = 1, count do
        local e = entries[i];
        if e.state.listed == frame and e.state.placed == frame - 1 then
            n = n + 1;
            entries[n] = e;
        end
    end
    for i = 1, news do
        n = n + 1;
        entries[n], fresh[i] = fresh[i], nil;
    end
    for i = n + 1, count do entries[i] = nil; end
    count = n;
    overlap.Place(entries, n, separate and options.overlapMaxLines[1] or 0,
        dim and options.overlapDimOpacity[1] / 100 or false, gap, HOLD * scale);
    lifted, dimmed, moving = 0, 0, 0;
    for i = 1, n do
        local state = entries[i].state;
        overlap.Ease(state, dt);
        state.seen, state.placed = frame, frame;
        if state.liftWant > 0 then lifted = lifted + 1; end
        if state.fadeWant < 1 then dimmed = dimmed + 1; end
        if state.lift ~= 0 or state.liftV ~= 0 or state.fade ~= 1 or state.fadeV ~= 0 then moving = moving + 1; end
    end
end

function overlap.Lift(index)
    if not active then return 0; end
    local state = states[index];
    if state == nil or state.seen ~= frameNow then return 0; end
    return math.floor(state.lift + 0.5);
end

function overlap.Opacity(index)
    if not active then return 1; end
    local state = states[index];
    if state == nil or state.seen ~= frameNow then return 1; end
    return state.fade;
end

function overlap.Record(index, serverId, frame)
    if not active then return; end
    local x0, y0, x1, y1 = plates.Bounds();
    if x0 == nil then return; end
    local state = stateOf(index);
    state.x0, state.y0, state.x1, state.y1 = x0, y0, x1, y1;
    state.boxFrame, state.boxId = frame, serverId;
end

function overlap.Diagnostics()
    if not active then return 'off'; end
    if mode == 'idle' then return 'keeping the target clear: no target drawn'; end
    if mode == 'target' then return ('keeping the target clear: %d names placed; %d lifted'):format(kept, lifted); end
    if mode == 'settle' then return ('%d names easing back'):format(moving); end
    return ('%d names placed; %d lifted, %d dimmed'):format(count, lifted, dimmed);
end

-- Overlapping Names, in the Behaviour tab (behaviour.lua)
local linesSpec, dimSpec = { format = '%d' }, { format = '%d%%' };
function overlap.Draw(options)
    local controls = require('controls');
    if controls.Section('Overlapping Names') then
        controls.Checkbox('Separate Overlapping Names', '##name.overlapSeparate', options.overlapSeparate,
            'Lifts a name that would overlap a nearer one onto its own line above it.');
        linesSpec.parent = options.overlapSeparate;
        controls.Slider('Most Lines', '##name.overlapMaxLines', options.overlapMaxLines, 1, 6, '%d',
            'How many lines above its own place a name may be lifted.', linesSpec);
        controls.Checkbox('Dim Covered Names', '##name.overlapDim', options.overlapDim,
            'Fades a name that still overlaps a nearer one, so the nearer one can be read.');
        dimSpec.parent = options.overlapDim;
        controls.Slider('Covered Opacity', '##name.overlapDimOpacity', options.overlapDimOpacity, 10, 45, '%d%%',
            'How solid a faded name is.', dimSpec);
    end
end

-- Keep Target Name Clear, the first row of Target And Subtarget in the Behaviour tab
function overlap.DrawTarget(options)
    require('controls').Checkbox('Keep Target Name Clear', '##name.overlapTargetFront', options.overlapTargetFront,
        'Lifts other names off your target\'s and subtarget\'s names so they can be read.');
end

return overlap;
