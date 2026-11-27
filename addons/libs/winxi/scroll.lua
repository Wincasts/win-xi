-- winxi.scroll: a box of lines that scroll, as sct's statuses and windamage's Scrolling List are. A line
-- comes in at one end of the box and moves to the other at the speed set, fading out over the last fifth
-- of the way; one waits behind the line before it until that one has moved a line's height and the
-- spacing, so they never overlap. The addon draws each line itself: this keeps the lines, says where each
-- is and how solid, and draws the box's window around them.
--
-- The stream, the lines waiting or moving, oldest first:
--   scroll.Stream(most)                        { lines = {}, nextStart = 0, most }: past most lines, the oldest go
--   scroll.Enqueue(stream, line, now, spacing) puts a line in: line.start is when it leaves its end of the box,
--                                              later than now while it waits spacing seconds behind the last;
--                                              no spacing (nil): it starts now, and waits for nothing
--   scroll.Prune(stream, now, duration)        lets go of the lines that have reached the far end
--   scroll.Clear(stream)                       no lines; gives the stream's new (empty) lines
--   scroll.Hold(lines, now, duration)          sample lines held still along the box, short of where they fade
--
-- Catching up (winxi 98), for a stream that asks for it: the stream keeps a clock of its own, and the
-- addon gives that clock, not the real one, as now to everything of the stream's (Enqueue, Prune, Hold,
-- Draw). The clock runs as the real one while few lines wait, and faster while many do, so a backlog
-- clears sooner; every line moves by the same clock, so they keep their spacing. A stream that is never
-- ticked has no clock, and is as it was.
--   scroll.Tick(stream, now)                   once a frame, now the real time: moves the stream's clock on
--                                              and gives it. The real step is at most CATCH_STEP (a long
--                                              frame or a zone load does not make it leap); the rate is 1
--                                              up to CATCH_FROM lines waiting (their start still to come),
--                                              rising evenly to CATCH_MOST at CATCH_FULL, eased towards over
--                                              about CATCH_EASE seconds
--   scroll.Now(stream, now)                    the stream's clock, or now before it is first ticked
--
-- Timing, from the box's height, a line's height and the speed in pixels a second:
--   scroll.Travel(height, lineHeight)          how far a line moves
--   scroll.Duration(height, lineHeight, speed) the seconds it takes
--   scroll.Spacing(lineHeight, spacing, speed) the seconds a line waits behind the one before it
--   scroll.Alpha(progress)                     how solid a line is that far along (0 to 1): whole, and fading
--                                              out past FADE_FROM
--   scroll.Left(align, x, width, whole)        where a line whole pixels wide begins, Aligned 'left', 'center'
--                                              or 'right' in a box at x, width wide
--
-- The box, a window of its own:
--   scroll.Box(name, draw)                     made once: the box's settings, set by the addon each frame
--                                              (below), and draw(box, x, y, now, lines), the addon's, which
--                                              draws the lines inside the window, its font pushed
--   scroll.Draw(box, lines, now)               each frame: the window, where the settings say; true if drawn
--   scroll.Timing(box)                         inside draw, once box.lineHeight is measured: box.travel and
--                                              box.duration, and gives them
--   scroll.At(box, line, now, y)               inside draw: the line's top and how solid it is, or nil while it
--                                              waits or once it is done
--
-- A box's settings, values (not the addon's settings by their keys), set before scroll.Draw:
--   width, height, speed, lineHeight   pixels, pixels a second
--   pos                 the addon's { x, y }: where the window goes, and where a drag leaves it
--   locked              Lock Window: kept where it is and clicked through, and with no lines no window
--   background          Full Background (the theme's window), or Text Only
--   outline             the box's edge while unlocked or organizing, with Text Only
--   shown, fade, config whether it is switched on; whether it fades in and out (winxi.fade's Presence); the
--                       settings open (placing: a window with no lines)
--   place               put at pos (this frame), not left where it was dragged: the addon clears it
--   up, round, fadeIn   moving up from the foot; a line's top on whole pixels; seconds a line takes to come in
--   face, textSize      the font and size pushed around draw (nil and 0: the window's own), or fontFile
--                       (winxi.fonts) for the face
--   options             anything of the addon's for draw; cleanup(), after draw, failed or not
--
-- While organizing (wxi's Organize) the box is shown at full opacity, labelled, neither locked nor
-- clicked through, and placed and tracked by winxi.organize.
local bit = require('bit');
local imgui = require('imgui');
local theme = require('winxi.theme');
local window = require('winxi.window');
local fade = require('winxi.fade');
local fonts = require('winxi.fonts');
local style = require('winxi.style');
local organize = require('winxi.organize');

local scroll = {};

scroll.FADE_FROM = 0.8; -- how far along the box a line begins to fade
scroll.MOST_LINES = 40; -- lines waiting or moving at once, unless a stream says otherwise
local FADE_FROM = scroll.FADE_FROM;

scroll.BoxStyles = { { key = 'text', label = 'Text Only' }, { key = 'background', label = 'Full Background' } };
scroll.Aligns = { { key = 'left', label = 'Left' }, { key = 'center', label = 'Center' }, { key = 'right', label = 'Right' } };

-- The stream

function scroll.Stream(most)
    return { lines = {}, nextStart = 0, most = most or scroll.MOST_LINES };
end

function scroll.Enqueue(stream, line, now, spacing)
    local start = now;
    if spacing ~= nil then
        if stream.nextStart > start then start = stream.nextStart; end
        stream.nextStart = start + spacing;
    end
    line.start = start;
    local lines = stream.lines;
    local count = #lines + 1;
    lines[count] = line;
    local most = stream.most or scroll.MOST_LINES;
    if count > most then
        -- the oldest let go, the rest moved down at once
        local gone = count - most;
        for index = 1, most do lines[index] = lines[index + gone]; end
        for index = most + 1, count do lines[index] = nil; end
    end
end

-- The lines start in the order they were put in (each at least spacing after the last, or now), so those
-- done are at the front: on most frames the first is still moving, and nothing is done
function scroll.Prune(stream, now, duration)
    local lines = stream.lines;
    local count = #lines;
    if count == 0 then return; end
    local done = 0;
    while done < count and now - lines[done + 1].start >= duration do done = done + 1; end
    if done == 0 then return; end
    if done == count then
        for index = 1, count do lines[index] = nil; end
        stream.nextStart = 0;
        return;
    end
    local kept = count - done;
    for index = 1, kept do lines[index] = lines[index + done]; end
    for index = kept + 1, count do lines[index] = nil; end
end

-- Catching up
scroll.CATCH_FROM = 2    -- lines waiting at which the clock still runs as the real one
scroll.CATCH_FULL = 10   -- lines waiting at which it runs CATCH_MOST times as fast
scroll.CATCH_MOST = 3
scroll.CATCH_EASE = 0.25 -- seconds over which the rate eases towards where the waiting lines put it
scroll.CATCH_STEP = 0.25 -- the most real time one tick moves the clock by, before the rate

function scroll.Tick(stream, now)
    local last, clock = stream.tickedAt, stream.clock;
    stream.tickedAt = now;
    if last == nil or clock == nil then
        stream.clock, stream.rate = clock or now, 1;
        return stream.clock;
    end
    local step = math.max(0, math.min(now - last, scroll.CATCH_STEP));
    local waiting, lines = 0, stream.lines;
    for index = 1, #lines do
        if lines[index].start > clock then waiting = waiting + 1; end
    end
    local from, full, most = scroll.CATCH_FROM, scroll.CATCH_FULL, scroll.CATCH_MOST;
    local target = 1;
    if waiting >= full then
        target = most;
    elseif waiting > from then
        target = 1 + (most - 1) * (waiting - from) / (full - from);
    end
    local rate = stream.rate or 1;
    rate = rate + (target - rate) * (1 - math.exp(-step / scroll.CATCH_EASE));
    stream.rate = rate;
    clock = clock + step * rate;
    stream.clock = clock;
    return clock;
end

function scroll.Now(stream, now)
    return stream.clock or now;
end

function scroll.Clear(stream)
    stream.lines, stream.nextStart = {}, 0;
    return stream.lines;
end

function scroll.Hold(lines, now, duration)
    local count = #lines;
    for index = 1, count do
        lines[index].start = now - duration * FADE_FROM * (index - 0.5) / count;
    end
end

-- Timing

function scroll.Travel(height, lineHeight)
    return math.max(1, height - lineHeight);
end

function scroll.Duration(height, lineHeight, speed)
    return math.max(1, height - lineHeight) / math.max(1, speed);
end

function scroll.Spacing(lineHeight, spacing, speed)
    return (lineHeight + spacing) / math.max(1, speed);
end

function scroll.Alpha(progress)
    return progress < FADE_FROM and 1 or (1 - progress) / (1 - FADE_FROM);
end

function scroll.Left(align, x, width, whole)
    if align == 'center' then return x + (width - whole) / 2; end
    if align == 'right' then return x + width - whole; end
    return x;
end

function scroll.Timing(box)
    local travel = math.max(1, box.height - box.lineHeight);
    local duration = travel / math.max(1, box.speed);
    box.travel, box.duration = travel, duration;
    return travel, duration;
end

function scroll.At(box, line, now, y)
    local age = now - line.start;
    local progress = age / box.duration;
    if progress < 0 or progress >= 1 then return nil; end
    local alpha = progress < FADE_FROM and 1 or (1 - progress) / (1 - FADE_FROM);
    local fadeIn = box.fadeIn;
    if fadeIn and age < fadeIn then alpha = alpha * age / fadeIn; end
    local top = y + box.travel * (box.up and 1 - progress or progress);
    -- on a whole pixel: imgui puts text on whole pixels and shapes and images anywhere, so a line placed
    -- between two has its parts step at different moments
    if box.round then top = math.floor(top + 0.5); end
    return top, alpha;
end

-- The box

local outlineMin, outlineMax = { 0, 0 }, { 0, 0 };
local transparent = { 0, 0, 0, 0 };
local plainFlags, backgroundFlags; -- the window's flags, with no background and with one: worked out once

local function Content(box)
    local name, organizing = box.name, box.organizing;
    organize.Label(name);
    local x, y = imgui.GetCursorScreenPos();
    local size = box.boxSize;
    size[1], size[2] = box.width, box.height;
    imgui.Dummy(size);
    -- unlocked (or organizing) with no box to see, its edge shows where it is, to be dragged
    if (organizing or not box.locked) and not box.background and box.outline then
        outlineMin[1], outlineMin[2], outlineMax[1], outlineMax[2] = x, y, x + size[1], y + size[2];
        imgui.GetWindowDrawList():AddRect(outlineMin, outlineMax, imgui.GetColorU32(theme.Get().TextColor), 0, 0, 1);
    end

    local face, textSize = box.face, box.textSize or 0;
    if face == nil and box.fontFile ~= nil then face = fonts.Get(box.fontFile); end
    local pushed = face ~= nil or textSize > 0;
    if pushed then imgui.PushFont(face, textSize > 0 and textSize or imgui.GetFontSize()); end
    local ok, err = pcall(box.draw, box, x, y, box.now, box.lines);
    if box.cleanup ~= nil then box.cleanup(); end
    if pushed then imgui.PopFont(); end
    if not ok then error(err, 0); end

    local pos = box.pos;
    if organizing then
        -- where it is, kept as a drag keeps it, and noted for organizing
        organize.Track(name, pos);
        pos[1], pos[2] = math.floor(pos[1] + 0.5), math.floor(pos[2] + 0.5);
    elseif not box.locked then
        local wx, wy = imgui.GetWindowPos();
        pos[1], pos[2] = math.floor(wx + 0.5), math.floor(wy + 0.5);
    end
end

function scroll.Box(name, draw)
    local box = {
        name = name, draw = draw,
        width = 260, height = 300, speed = 90, lineHeight = 20, travel = 1, duration = 1,
        pos = { 100, 300 }, locked = false, background = false, outline = true,
        shown = true, fade = false, config = false, place = true,
        up = false, round = false, fadeIn = false, textSize = 0,
        boxSize = { 0, 0 }, open = { true }, windowOptions = { alpha = 1 },
    };
    -- the window's content: one function for every frame, in place of one made each time
    box.content = function () Content(box); end
    return box;
end

function scroll.Draw(box, lines, now)
    local name = box.name;
    -- organizing: shown whatever its switch and fade, at full opacity, and neither locked nor click-through
    local organizing = organize.IsActive();
    local wanted = box.shown or organizing;
    local alpha = wanted and 1 or 0;
    if box.fade then alpha = fade.Presence(name, wanted); end
    if organizing then alpha = 1; end
    if alpha <= 0.01 then return false; end
    -- nothing to show: no window, unless it is there to be placed or set
    if #lines == 0 and not (organizing or not box.locked or box.config) then return false; end

    if backgroundFlags == nil then
        backgroundFlags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoFocusOnAppearing,
            ImGuiWindowFlags_NoNav, ImGuiWindowFlags_NoScrollbar, ImGuiWindowFlags_NoScrollWithMouse);
        plainFlags = bit.bor(backgroundFlags, ImGuiWindowFlags_NoBackground);
    end
    local background = box.background;
    local options = box.windowOptions;
    options.alpha = alpha;
    local locked = box.locked and not organizing;
    options.locked, options.clickThrough = locked, locked; -- Lock Window
    options.background = not background and transparent or nil;
    options.border = not background and transparent or nil;
    options.padding = not background and 0 or nil;
    if background then options.shadow = nil; else options.shadow = false; end

    if organizing and not box.place then
        organize.Place(name, box.pos);
    else
        imgui.SetNextWindowPos(box.pos, (locked or box.place) and ImGuiCond_Always or ImGuiCond_FirstUseEver);
    end
    box.organizing, box.now, box.lines = organizing, now, lines;
    window.Plain(name, box.open, background and backgroundFlags or plainFlags, box.content, options);
    box.lines = nil; -- nothing of the addon's kept alive by the box between frames
    return true;
end

return scroll;
