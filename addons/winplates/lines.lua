-- Target Lines: a curved line from each fighter to whoever it acts on, drawn into the world through
-- namehook's layers where it has them, else over the finished frame, with or without Custom Nameplates.
-- This file is the settings, the tab and each frame's choice of what to draw; lines_track.lua follows who
-- acts on whom, lines_draw.lua makes each line's band, and lines_layer.lua hands it to namehook or
-- lines_d3d.lua to the device.
--
--   lines.Defaults(defaults)   every Target Lines setting's default put into winplates' defaults
--   lines.Settle(options)      each setting made good (a wrong kind or NaN back to its default, numbers
--                              floored and kept in range, an unknown filter All), and every line dropped,
--                              as for another character's settings
--   lines.Set(options, on)     Target Lines on or off (/winplates lines)
--   lines.HandlePacket(e, options)  every packet in: the actions (0x028), defeats (0x029) and the pet's
--                              sync (0x068) handed to the tracker; a zone in (0x00A) drops every line
--   lines.Frame(options)       from winplates' present handler, before the plugin is asked for: the
--                              tracker's frame, then each line that shows (its alpha, the Party or
--                              Alliance filter, Quiet Mode), the test line and the link lines drawn
--   lines.Link(index, target, rgb, from, hop)  from custom.lua's names loop, for each monster that has
--                              the link sign this frame: its entity index, the target's and the RGB its
--                              name is drawn in (an ARGB taken; the alpha byte not used); and for each
--                              monster of a chain (Link Chains, links.Chain), the monster it would link
--                              off (from) and its hop, 2 or more. Link Lines' only input
--   lines.DrawSettings(options, save)  the Target Lines tab; each change saved at once
--   lines.TestLine             Show Test Line's box ({ false }), not saved
--   lines.Reset()              every line and record dropped
--   lines.Unload()             namehook's layer let go, as the addon unloads
--
-- Cost: while off (Link Lines with no line either), a few table reads a frame and one a packet; nothing
-- tracked, the drawing modules not loaded, no Direct3D object and no sound voice made. While on with no line, the tracker's frame only.
-- With lines, each line's alpha and the filters are decided before anything is read for it, so a hidden
-- line costs nothing more; lines_draw is loaded at the first line to show, and its device objects
-- made at its first frame. Nothing is made a frame here: the colours are kept in one table.
--
-- Link Lines: a faint line from the player's target to each monster that has come to have Link
-- Warning's sign, in its name's colour, drawn in, held and faded, and again every LINK_EVERY seconds while
-- it qualifies. They need only Link Warning, Link Lines and the names loop (Enable winplates and namehook), not
-- Target Lines; its Filters, Quiet Mode and sound do not apply to them, its look (Opacity, Curve, Arrow Size,
-- Body Height, the anchors, Hide Behind Objects) does. The names loop runs after lines.Frame in the
-- present handler, so what it reports in one frame is drawn from the next: each report is stamped with the
-- frame lines.Frame last began, and a monster qualifies still while its last report is of the frame before.
-- Kept in tables keyed by entity index, a field each, whose keys are let go when a monster's line has gone
-- and it qualifies no more: nothing is made a frame once a monster has been seen.
--
-- Link Chains: a monster that would link off one that would itself link has a line from that one, each
-- hop CHAIN_FADE as solid as the hop before, beginning CHAIN_DELAY after its parent's line began, each
-- time that one's begins (so a chain ripples out from the target and keeps in step); cut, quickly faded,
-- when its parent's is. Its run is its target and its parent: another of either is another run.
--
-- A join: a monster whose reports stop and that the game shows fighting within JOIN_WAIT of that (its
-- status, as the link check's idle test reads it), and that is not the player's own target, has joined:
-- its line flashes from the monster it linked off (the target, or its chain's parent), drawn at full
-- length at once at Target Lines' Opacity, held FLASH_HOLD and faded over FLASH_FADE, whether or not a
-- line was showing; then it is let go. One that stops qualifying while idle (walked off, turned away, the
-- target changed) has the quick fade. No sound.
local bit      = require('bit');
local controls = require('controls');
local widgets  = require('winxi.widgets');
local track    = require('lines_track');

local lines = {};


-- What can be set, each with its default. A setting changed by a control is a table
-- of one; a colour is red, green, blue and an unused alpha, from 0 to 1.
local settings = {
    targetLines              = function () return T{ false }; end, -- off: the targetlines addon may be loaded too
    targetLinesFilter        = function () return T{ 'All' }; end,  -- 'All', 'Alliance' or 'Party'
    targetLinesQuietMode     = function () return T{ false }; end,  -- only the lines to or from you, your pet and your target
    targetLinesMobBrief      = function () return T{ false }; end,  -- shown as Persistent Enemy Targets, its opposite
    targetLinesMobThreat     = function () return T{ true }; end,   -- Enmity Mode
    targetLinesPetLine       = function () return T{ true }; end,   -- Show Pet Enmity
    targetLinesAggroSound    = function () return T{ true }; end,   -- Enmity Alert Sound
    targetLinesTransparency  = function () return T{ 20 }; end,     -- shown as Opacity, 100 less this
    targetLinesCurve         = function () return T{ 100 }; end,    -- percent of the usual bow
    targetLinesOrbScale      = function () return T{ 80 }; end,     -- shown as Arrow Size: percent of the arrow's usual size
    targetLinesFog           = function () return T{ true }; end,   -- Fade Into Fog
    targetLinesBodyHeight    = function () return T{ 70 }; end,     -- percent of the way from the feet to bone 2
    targetLinesNameplateAnchor = function () return T{ false }; end,
    targetLinesNameplateRaise  = function () return T{ 0 }; end,    -- tenths of a yalm above the name; below 0, under it
    targetLinesNameplateInset  = function () return T{ 5 }; end,    -- tenths of a yalm short of each name
    targetLinesOcclude       = function () return T{ false }; end,  -- Hide Behind Objects
    targetLinesPlayerColor   = function () return T{ 0, 0.533, 1, 1 }; end,
    targetLinesEnemyColor    = function () return T{ 1, 0.067, 0.2, 1 }; end,
    targetLinesFriendlyColor = function () return T{ 0, 1, 0.4, 1 }; end,
    targetLinesPetColor      = function () return T{ 0.98, 0.502, 0.447, 1 }; end, -- salmon
    targetLinesOtherColor    = function () return T{ 1, 0.533, 0, 1 }; end,
    linkLines                = function () return T{ true }; end,   -- Link Lines: shown in Enemy Names, after Link Warning
    linkChains               = function () return T{ true }; end,   -- Link Chains: after Link Lines
};

local FILTERS = { { key = 'All', label = 'All' }, { key = 'Alliance', label = 'Alliance' }, { key = 'Party', label = 'Party' } };
local MOST_TRANSPARENCY = 90; -- 100 would make the lines invisible
local CURVE_MIN, CURVE_MAX = 10, 300;
local ORB_MIN, ORB_MAX = 25, 300;
local BODY_MIN, BODY_MAX = 0, 150;
local RAISE_MIN, RAISE_MAX = -30, 30;
local INSET_MIN, INSET_MAX = 0, 50;

-- What Settle makes good: the setting, the kind of value it holds, and for a number its bounds
local settled = {
    { 'targetLines', 'boolean' }, { 'targetLinesFilter', 'string' }, { 'targetLinesQuietMode', 'boolean' },
    { 'targetLinesMobBrief', 'boolean' }, { 'targetLinesMobThreat', 'boolean' }, { 'targetLinesPetLine', 'boolean' },
    { 'targetLinesAggroSound', 'boolean' }, { 'targetLinesTransparency', 'number', 0, MOST_TRANSPARENCY },
    { 'targetLinesCurve', 'number', CURVE_MIN, CURVE_MAX }, { 'targetLinesOrbScale', 'number', ORB_MIN, ORB_MAX },
    { 'targetLinesBodyHeight', 'number', BODY_MIN, BODY_MAX },
    { 'targetLinesNameplateAnchor', 'boolean' }, { 'targetLinesNameplateRaise', 'number', RAISE_MIN, RAISE_MAX },
    { 'targetLinesNameplateInset', 'number', INSET_MIN, INSET_MAX }, { 'targetLinesOcclude', 'boolean' },
    { 'targetLinesFog', 'boolean' },
    { 'targetLinesPlayerColor', 'color' }, { 'targetLinesEnemyColor', 'color' }, { 'targetLinesFriendlyColor', 'color' },
    { 'targetLinesPetColor', 'color' }, { 'targetLinesOtherColor', 'color' }, { 'linkLines', 'boolean' },
    { 'linkChains', 'boolean' },
};

-- The kinds of line, in the order their colours are listed and the tracker numbers them (track.PLAYER
-- is 1, and so on): its setting, its row and the colour used where the setting has none
local lineTypes = {
    { key = 'player', setting = 'targetLinesPlayerColor', label = 'Player', id = '##name.targetLines.color.player',
      sentence = 'A player\'s line to the enemy it acts on.', fallback = 0xFF0088FF },
    { key = 'enemy', setting = 'targetLinesEnemyColor', label = 'Enemy', id = '##name.targetLines.color.enemy',
      sentence = 'An enemy\'s line to the player it acts on.', fallback = 0xFFFF1133 },
    { key = 'friendly', setting = 'targetLinesFriendlyColor', label = 'Friendly', id = '##name.targetLines.color.friendly',
      sentence = 'A player\'s line to another player it helps.', fallback = 0xFF00FF66 },
    { key = 'pet', setting = 'targetLinesPetColor', label = 'Pet', id = '##name.targetLines.color.pet',
      sentence = 'Your pet\'s line to what it is attacking.', fallback = 0xFFFA8072 },
    { key = 'other', setting = 'targetLinesOtherColor', label = 'Other', id = '##name.targetLines.color.other',
      sentence = 'An enemy\'s line to another enemy it acts on.', fallback = 0xFFFF8800 },
};

function lines.Defaults(defaults)
    for key, make in pairs(settings) do
        defaults[key] = make();
    end
    return defaults;
end


function lines.Settle(options)
    for _, spec in ipairs(settled) do
        local key, kind = spec[1], spec[2];
        local value = options[key];
        if (kind == 'color') then
            local good = type(value) == 'table';
            for i = 1, 4 do
                local channel = good and value[i];
                good = good and type(channel) == 'number' and channel == channel and channel >= 0 and channel <= 1;
            end
            if (not good) then options[key] = settings[key](); end
        elseif (type(value) ~= 'table' or type(value[1]) ~= kind or value[1] ~= value[1]) then
            options[key] = settings[key]();
        elseif (kind == 'number') then
            value[1] = math.max(spec[3], math.min(spec[4], math.floor(value[1])));
        end
    end
    local filter = options.targetLinesFilter[1];
    if (filter ~= 'All' and filter ~= 'Alliance' and filter ~= 'Party') then
        options.targetLinesFilter[1] = 'All';
    end
    lines.Reset();
end

lines.TestLine = { false };

local on = false;            -- Target Lines on at the last frame
local testFrom = nil;        -- when the test line began drawing in
local drawer = nil;          -- lines_draw this frame (required at the first line shown, then found loaded)
local colours = { 0, 0, 0, 0, 0 }; -- each class's ARGB this frame
local TEST_EVERY = 3;

-- Link Lines' look: how solid at most (times Opacity), and in seconds how long one draws in, holds at
-- full length, fades out, and fades when its monster stops qualifying (or the target changes) before that;
-- and how long from one line's beginning to the next's, while its monster goes on qualifying
local LINK_ALPHA = 0.8;
local LINK_EVERY = 4;
local LINK_DRAW_IN, LINK_HOLD, LINK_FADE, LINK_CUT = 0.5, 1.5, 0.5, 0.25;
-- Link Chains: each hop past the first this much as solid as the one before, beginning this long after it
local CHAIN_FADE = 0.65;
local CHAIN_DELAY = 0.25;
-- A monster that joins the fight: its line flashes, at full Opacity and full length at once, held and
-- faded, in seconds; and how long after its reports stop it may still be found fighting to count as joined
local FLASH_HOLD, FLASH_FADE = 0.3, 0.7;
local JOIN_WAIT = 0.3;
local ENGAGED = 1;           -- GetStatus: fighting

local linkOn = false;        -- Link Warning and Link Lines on at the last frame: reports are taken
local linkChained = false;   -- and Link Chains: a chain's reports are taken
local linkFrame = 0;         -- frames lines.Frame has begun: a report is stamped with it
local linkSeen = {};         -- index -> the frame of its last report
local linkRun = {};          -- index -> the target it has qualified for since it began to
local linkParent = {};       -- index -> the monster it links off in this run (the target, for the first hop)
local linkHop = {};          -- index -> its hop in this run (1: the link sign)
local linkFresh = {};        -- index -> true while this run has not had its line
local linkRgb = {};          -- index -> its name's RGB, as last reported
local linkFrom = {};         -- index -> what its line is drawn from, while one shows
local linkFor = {};          -- index -> the target its line was begun for
local linkLineHop = {};      -- index -> the hop its line was begun at
local linkStart = {};        -- index -> when its line began (or begins, a chain's waiting its delay), while one shows
local linkCut = {};          -- index -> when its line began its quick fade
local linkCutAlpha = {};     -- index -> the line's alpha then
local linkNext = {};         -- index -> when this run's next line begins, once one has run its course; in a
                             -- chain, when the parent's line it last followed began
local linkAlpha, linkReach = {}, {}; -- index -> this frame's alpha and reach
local linkGone = {};         -- index -> when its reports stopped, while it may yet be found to have joined
local linkFlash = {};        -- index -> when its join's flash began

local function DropLink(index)
    linkSeen[index], linkRun[index], linkFresh[index], linkRgb[index] = nil, nil, nil, nil;
    linkFrom[index], linkStart[index], linkCut[index], linkCutAlpha[index] = nil, nil, nil, nil;
    linkAlpha[index], linkReach[index], linkNext[index] = nil, nil, nil;
    linkParent[index], linkHop[index], linkFor[index], linkLineHop[index] = nil, nil, nil, nil;
    linkGone[index], linkFlash[index] = nil, nil;
end

local function DropLinks()
    for index in pairs(linkSeen) do DropLink(index); end
    for index in pairs(linkStart) do DropLink(index); end
end

function lines.Reset()
    track.Reset();
    on, testFrom = false, nil;
    DropLinks();
end

function lines.Link(index, target, rgb, from, hop)
    if (not linkOn or type(index) ~= 'number' or type(target) ~= 'number' or target == 0 or index == target) then return; end
    from, hop = from or target, hop or 1;
    if (type(from) ~= 'number' or type(hop) ~= 'number' or from == 0 or from == index or (hop > 1 and not linkChained)) then return; end
    local seen = linkSeen[index];
    if ((seen ~= linkFrame and seen ~= linkFrame - 1) or linkRun[index] ~= target or linkParent[index] ~= from or linkHop[index] ~= hop) then
        linkRun[index], linkParent[index], linkHop[index], linkFresh[index], linkNext[index] = target, from, hop, true, nil;
    end
    linkSeen[index] = linkFrame;
    linkRgb[index] = (type(rgb) == 'number' and rgb == rgb) and rgb % 0x1000000 or 0xFFFFFF;
end

-- Whether the monster at this index has joined the fight: the game shows it fighting (its status, the
-- same the link check's idle test reads), and it is not the player's own target (one attacked itself)
local function Joined(index)
    local memory = AshitaCore:GetMemoryManager();
    if (memory:GetEntity():GetStatus(index) ~= ENGAGED) then return false; end
    local targets = memory:GetTarget();
    return (targets:GetTargetIndex(targets:GetIsSubTargetActive()) or 0) ~= index;
end

-- Each Link Line's state for this frame, as the reports of the frame before have it: a line begun for a
-- run that has not had one (a chain's, its delay after its parent's), faded quickly once its run ends or
-- its parent's is cut, let go once gone. Whether any shows.
local function LinkFrame(options, now)
    local warning = options.linkWarning;
    linkOn = options.linkLines[1] == true and warning ~= nil and warning[1] == true;
    if (not linkOn) then
        DropLinks();
        return false;
    end
    linkChained = options.linkChains[1] == true;
    local last, any = linkFrame - 1, false;
    for index, seen in pairs(linkSeen) do
        local reported = seen == last;
        local live = reported and (linkChained or linkHop[index] == 1);
        local parent = linkParent[index];
        -- its reports stopped: joined the fight (fighting within JOIN_WAIT), or walked off and the rest
        if (not reported and linkFlash[index] == nil) then
            local gone = linkGone[index] or now;
            linkGone[index] = gone;
            if (now - gone <= JOIN_WAIT and Joined(index)) then
                linkFlash[index], linkFrom[index] = now, parent;
                linkStart[index], linkCut[index], linkCutAlpha[index], linkFor[index] = nil, nil, nil, nil;
            end
        elseif (reported) then
            linkGone[index] = nil;
        end
        local chained = linkHop[index] ~= 1;
        local start = linkStart[index];
        local flash = linkFlash[index];
        if (flash ~= nil) then
            -- the join's flash: full length, held, faded; then let go
            local age = now - flash;
            local alpha = age <= FLASH_HOLD and 1 or 1 - (age - FLASH_HOLD) / FLASH_FADE;
            if (alpha > 0) then
                linkAlpha[index], linkReach[index] = alpha, 1;
            else
                linkFrom[index], linkAlpha[index], linkReach[index], linkFlash[index] = nil, nil, nil, nil;
                live = false;
            end
        elseif (start ~= nil) then
            local age = now - start;
            local reach = age >= LINK_DRAW_IN and 1 or (age > 0 and age / LINK_DRAW_IN or 0);
            local alpha = 0.2 + 0.8 * reach;
            if (age > LINK_DRAW_IN + LINK_HOLD) then
                alpha = math.min(alpha, 1 - (age - LINK_DRAW_IN - LINK_HOLD) / LINK_FADE);
            end
            -- its run over, another target or parent, or (a chain's) its parent's line cut or gone
            if (linkCut[index] == nil and (not live or linkRun[index] ~= linkFor[index] or parent ~= linkFrom[index]
                    or (chained and (linkCut[parent] ~= nil or linkSeen[parent] == nil)))) then
                linkCut[index], linkCutAlpha[index] = now, age >= 0 and alpha or 0;
            end
            local cut = linkCut[index];
            if (cut ~= nil) then
                alpha = math.min(alpha, linkCutAlpha[index] * (1 - (now - cut) / LINK_CUT));
            end
            if (age < 0 and cut == nil) then
                -- a chain's line waiting its delay: not drawn yet
                linkAlpha[index], linkReach[index] = 0, 0;
            elseif (alpha > 0) then
                linkAlpha[index], linkReach[index] = alpha, reach;
            else
                -- run its course (not cut short): the same again LINK_EVERY after it began (a chain's
                -- when its parent's begins again)
                if (cut == nil and not chained) then linkNext[index] = start + LINK_EVERY; end
                linkFrom[index], linkStart[index], linkCut[index], linkCutAlpha[index] = nil, nil, nil, nil;
                linkAlpha[index], linkReach[index], linkFor[index], linkLineHop[index] = nil, nil, nil, nil;
            end
        end
        if (linkStart[index] == nil and linkFlash[index] == nil and live) then
            if (not chained) then
                local again = linkNext[index];
                if (linkFresh[index] or (again ~= nil and now >= again)) then
                    linkFresh[index], linkNext[index] = false, nil;
                    linkFrom[index], linkStart[index] = parent, now;
                    linkAlpha[index], linkReach[index] = 0.2, 0;
                end
            else
                -- in step with its parent's line: CHAIN_DELAY after that began, once for each of its
                local began = linkStart[parent];
                if (began ~= nil and linkCut[parent] == nil and began ~= linkNext[index]) then
                    linkFresh[index], linkNext[index] = false, began;
                    linkFrom[index], linkStart[index] = parent, began + CHAIN_DELAY;
                    linkAlpha[index], linkReach[index] = 0, 0;
                end
            end
            if (linkStart[index] ~= nil) then
                linkFor[index], linkLineHop[index] = linkRun[index], linkHop[index];
            end
        end
        if (linkStart[index] ~= nil or linkFlash[index] ~= nil) then
            any = true;
        elseif (not live and (reported or now - (linkGone[index] or now) > JOIN_WAIT)) then
            DropLink(index);
        end
    end
    return any;
end

function lines.HandlePacket(e, options)
    local id = e.id;
    if (id == 0x00A) then DropLinks(); end
    if (not options.targetLines[1]) then return; end
    if (id == 0x028) then
        track.Action(e.data_raw, os.clock(), options);
    elseif (id == 0x029) then
        track.Message(e.data, os.clock());
    elseif (id == 0x068) then
        if (options.targetLinesPetLine[1]) then track.PetSync(e.data, os.clock()); end
    elseif (id == 0x00A) then
        track.Reset();
    end
end

local function Byte(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5); end

-- A colour setting as ARGB, opaque; its row's own colour where it is unusable
local function Colour(color, fallback)
    if (type(color) ~= 'table') then return fallback; end
    local r, g, b = color[1], color[2], color[3];
    if (type(r) ~= 'number' or type(g) ~= 'number' or type(b) ~= 'number' or r ~= r or g ~= g or b ~= b) then
        return fallback;
    end
    return 0xFF000000 + Byte(r) * 0x10000 + Byte(g) * 0x100 + Byte(b);
end

local function Drawer()
    drawer = require('lines_draw');
    return drawer;
end

-- A frame with nothing drawn: no line of a frame before is left in the world (the drawing, once loaded)
local function Idle()
    if (drawer ~= nil) then drawer.Idle(); end
end

function lines.Unload()
    Idle();
end

function lines.Frame(options)
    local now = os.clock();
    linkFrame = linkFrame + 1;
    local linking = LinkFrame(options, now);
    local targeting = options.targetLines[1] == true;
    if (not targeting) then
        if (on) then track.Reset(); on, testFrom = false, nil; end
    else
        on = true;
        if (options.targetLinesAggroSound[1]) then track.PrepareSound(); end
        track.Update(now, options);
    end
    local test = targeting and lines.TestLine[1] == true;
    if (not test) then testFrom = nil; end
    local tracked = targeting and track.Count() > 0;
    if (not tracked and not test and not linking) then Idle(); return; end

    local opacity = (100 - options.targetLinesTransparency[1]) / 100;
    local begun, ready = false, false;
    if (tracked or test) then
        for i, lineType in ipairs(lineTypes) do colours[i] = Colour(options[lineType.setting], lineType.fallback); end
    end
    if (tracked) then
        local mode = options.targetLinesFilter[1];
        local filtered = mode == 'Party' or mode == 'Alliance';
        local quiet = options.targetLinesQuietMode[1];
        local mobBrief = options.targetLinesMobBrief[1];
        local memory, player, pet, target = nil, 0, 0, 0;
        if (quiet) then
            memory = AshitaCore:GetMemoryManager();
            local entity = memory:GetEntity();
            player = memory:GetParty():GetMemberTargetIndex(0) or 0;
            pet = player ~= 0 and (entity:GetPetTargetIndex(player) or 0) or 0;
            local targets = memory:GetTarget();
            target = targets:GetTargetIndex(targets:GetIsSubTargetActive()) or 0;
        end
        local quietTarget = 0;
        if (quiet and target ~= 0 and bit.band(memory:GetEntity():GetSpawnFlags(target) or 0, 0x10) ~= 0) then
            quietTarget = target;
        end

        for src, line in pairs(track.lines) do
            local alpha, reach = track.Look(line, now, mobBrief);
            if (alpha > 0) then
                local dst = line.dst;
                local shown = not filtered or track.Connected(src, mode, now);
                if (shown and quiet) then
                    shown = (player ~= 0 and (src == player or dst == player)) or (pet ~= 0 and (src == pet or dst == pet))
                        or (quietTarget ~= 0 and src == quietTarget);
                end
                if (shown) then
                    if (not begun) then
                        begun = true;
                        ready = Drawer().Begin(options);
                    end
                    if (not ready) then break; end
                    -- upright, unless the other end has a line back: then each leans aside, as far as the
                    -- other is there (its fade and its drawing in), so neither jumps
                    local lean = 0;
                    local back = track.lines[dst];
                    if (back ~= nil and back.dst == src and back ~= line) then
                        local backAlpha, backReach = track.Look(back, now, mobBrief);
                        lean = math.max(0, math.min(1, backAlpha)) * backReach;
                        lean = lean * lean * (3 - 2 * lean);
                    end
                    drawer.Line(src, dst, colours[line.class], alpha * opacity, reach, lean);
                end
            end
        end
    end

    -- the test line: you to your target, drawing in again every three seconds
    if (test) then
        local memory = AshitaCore:GetMemoryManager();
        local player = memory:GetParty():GetMemberTargetIndex(0) or 0;
        local targets = memory:GetTarget();
        local target = targets:GetTargetIndex(targets:GetIsSubTargetActive()) or 0;
        if (player ~= 0 and target ~= 0 and player ~= target) then
            testFrom = testFrom or now;
            if (not begun) then
                begun = true;
                ready = Drawer().Begin(options);
            end
            if (ready) then
                local reach = math.min(1, ((now - testFrom) % TEST_EVERY) / 0.5);
                drawer.Line(player, target, colours[1], opacity, reach);
            end
        end
    end

    -- Link Lines: the target to each monster that has come to qualify, upright, in its name's colour
    if (linking) then
        if (not begun) then
            begun = true;
            ready = Drawer().Begin(options);
        end
        if (ready) then
            local solid = LINK_ALPHA * opacity;
            for index, from in pairs(linkFrom) do
                -- a join's flash at full Opacity; else the link alpha, fainter each hop of a chain
                local alpha = linkFlash[index] ~= nil and linkAlpha[index] * opacity
                    or linkAlpha[index] * solid * CHAIN_FADE ^ ((linkLineHop[index] or 1) - 1);
                if (alpha > 0) then
                    drawer.Line(from, index, 0xFF000000 + linkRgb[index], alpha, linkReach[index], 0);
                end
            end
        end
    end
    if (begun and ready) then
        drawer.Finish();
    elseif (not begun) then
        Idle();
    end
end


-- /winplates lines fog: the fog the last frame's lines took, and what the device said, to check Fade Into Fog by
function lines.FogReport()
    if (drawer == nil) then return 'No line has been drawn yet: turn on Show Test Line with a target, then ask again.'; end
    local read = drawer.backend ~= nil and drawer.backend.Fog or nil;
    local colour, from, to;
    if (read ~= nil) then colour, from, to = read(); end
    local device = colour and ('the device has colour %06X, from %s to %s'):format(colour, tostring(from), tostring(to)) or 'the device\'s fog could not be read';
    local on, start, finish, used = drawer.Fog();
    if (not on) then return 'The lines take no fog (Fade Into Fog off, or no range to believe); ' .. device .. '.'; end
    return ('The lines fade from %.0f to %.0f yalms toward colour %06X; %s.'):format(start, finish, used, device);
end

function lines.Set(options, on)
    options.targetLines[1] = on and true or false;
end

-- The Target Lines tab. Every row but Target Lines waits for it; Anchor Height and Anchor Gap wait for
-- Anchor To Nameplate too. Each change is saved at once.
local dependent = {};                            -- greyed while Target Lines is off
local dependentExperimental = { experimental = true };
local dependentPercent = {};                     -- the same, for the percentage sliders
local anchorSpec = {};                           -- Anchor Height and Anchor Gap
local bodySpec = {};                             -- Body Height: greyed with Anchor To Nameplate on too
local persistent = { true };                     -- Persistent Enemy Targets, shown as mobBrief's opposite
local opacity = { 80 };                          -- Opacity, shown as transparency's complement

function lines.DrawSettings(options, save)
    local on = options.targetLines;
    dependent.parent, dependentExperimental.parent, dependentPercent.parent = on, on, on;
    anchorSpec.parent = (on[1] and options.targetLinesNameplateAnchor[1]) == true;
    bodySpec.parent = (on[1] and not options.targetLinesNameplateAnchor[1]) == true;
    local changed = false;

    if (controls.Section('Lines', true)) then
        if (controls.Checkbox('Target Lines', '##name.targetLines', on,
                'Draws a curved line from each fighter to whoever it acts on. /winplates lines switches it too.')) then
            changed = true;
        end
        widgets.Gap();
        if (controls.Choice('Filters', '##name.targetLines.filter', options.targetLinesFilter, FILTERS,
                'Draws everyone\'s lines, or only those tied to your party or alliance.', dependent)) then
            changed = true;
        end
        if (controls.Checkbox('Quiet Mode', '##name.targetLines.quietMode', options.targetLinesQuietMode,
                'Draws only the lines to or from you, your pet and your target.', dependent)) then
            changed = true;
        end
        persistent[1] = not options.targetLinesMobBrief[1];
        if (controls.Checkbox('Persistent Enemy Targets', '##name.targetLines.persistentEnemy', persistent,
                'Keeps an enemy\'s line up while it applies. Off, only a few seconds.', dependent)) then
            options.targetLinesMobBrief[1] = not persistent[1];
            changed = true;
        end
        if (controls.Checkbox('Show Pet Enmity', '##name.targetLines.petLine', options.targetLinesPetLine,
                'Draws a line from your pet to whatever it is attacking.', dependent)) then
            changed = true;
        end
        if (controls.Checkbox('Enmity Mode', '##name.targetLines.mobThreat', options.targetLinesMobThreat,
                'Draws an enemy\'s line to whoever it is fighting. Off, only when it acts.', dependentExperimental)) then
            changed = true;
        end
        widgets.Gap();
        if (controls.Checkbox('Enmity Alert Sound', '##name.targetLines.aggroSound', options.targetLinesAggroSound,
                'Plays a sound when an enemy turns on you or your pet, or someone starts helping you.', dependent)) then
            changed = true;
        end
    end

    if (controls.Section('Look')) then
        controls.Checkbox('Show Test Line', '##name.targetLines.testLine', lines.TestLine,
            'Draws a line from you to your target, to set the look by. Not saved.', dependent);
        opacity[1] = 100 - options.targetLinesTransparency[1];
        if (controls.Slider('Opacity', '##name.targetLines.opacity', opacity, 100 - MOST_TRANSPARENCY, 100, '%d%%',
                'How solid the lines are.', dependentPercent)) then
            options.targetLinesTransparency[1] = math.max(0, math.min(MOST_TRANSPARENCY, 100 - opacity[1]));
            changed = true;
        end
        if (controls.Slider('Curve', '##name.targetLines.curve', options.targetLinesCurve, CURVE_MIN, CURVE_MAX, '%d%%',
                'How far each line bows out. 100 is the usual curve.', dependentPercent)) then
            changed = true;
        end
        if (controls.Slider('Arrow Size', '##name.targetLines.orbScale', options.targetLinesOrbScale, ORB_MIN, ORB_MAX, '%d%%',
                'How big the arrow at the tip of each line is.', dependentPercent)) then
            changed = true;
        end
        if (controls.Checkbox('Fade Into Fog', '##name.targetLines.fog', options.targetLinesFog,
                'Dims each line into the zone\'s fog with distance, as the world is.', dependent)) then
            changed = true;
        end
        widgets.Gap();
        if (controls.Slider('Body Height', '##name.targetLines.bodyHeight', options.targetLinesBodyHeight, BODY_MIN, BODY_MAX, '%d%%',
                'How high on the body each line starts and ends. 0 is the feet, 50 the middle.', bodySpec)) then
            changed = true;
        end
        if (controls.Checkbox('Anchor To Nameplate', '##name.targetLines.nameplateAnchor', options.targetLinesNameplateAnchor,
                'Starts and ends each line at the character\'s name instead of its body.', dependentExperimental)) then
            changed = true;
            anchorSpec.parent = (on[1] and options.targetLinesNameplateAnchor[1]) == true;
            bodySpec.parent = (on[1] and not options.targetLinesNameplateAnchor[1]) == true;
        end
        if (controls.Input('Anchor Height', '##name.targetLines.nameplateRaise', options.targetLinesNameplateRaise, RAISE_MIN, RAISE_MAX, '%d',
                'How far above the name each line starts and ends. Below 0 is under it.', anchorSpec)) then
            changed = true;
        end
        if (controls.Input('Anchor Gap', '##name.targetLines.nameplateInset', options.targetLinesNameplateInset, INSET_MIN, INSET_MAX, '%d',
                'How far short of each name a line stops. 0 runs it the whole way.', anchorSpec)) then
            changed = true;
        end
        if (controls.Checkbox('Hide Behind Objects', '##name.targetLines.occlude', options.targetLinesOcclude,
                'Hides any part of a line that is behind a wall, the ground or a character.', dependentExperimental)) then
            changed = true;
        end
    end

    if (controls.Section('Colours')) then
        for _, lineType in ipairs(lineTypes) do
            local color = options[lineType.setting];
            if (controls.Color(lineType.label, lineType.id, color, lineType.sentence, dependent)) then
                color[4] = 1; -- the lines' opacity is Opacity's
                changed = true;
            end
        end
        widgets.Gap();
        if (widgets.Action('Reset Colours', 'Puts every line colour back to its default.', 'Reset##name.targetLines.resetColours', dependent)) then
            for _, lineType in ipairs(lineTypes) do
                local default = settings[lineType.setting]();
                local color = options[lineType.setting];
                color[1], color[2], color[3], color[4] = default[1], default[2], default[3], default[4];
            end
            changed = true;
        end
    end

    if (changed and save ~= nil) then
        save();
    end
end

return lines;
