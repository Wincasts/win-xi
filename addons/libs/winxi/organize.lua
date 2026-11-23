-- winxi.organize: arranging the windows of every winxi addon on screen, at once.
--
-- Organize is switched on in one place, wxi (its Organize tab, or /wxi organize). While it is on, every
-- winxi addon shows its windows filled with sample data so that they can be dragged into place. Each
-- window is labelled with its addon's name and what it is ("winparty: Party"), wxi draws an alignment
-- grid behind them if it is asked to, and dropping one window onto another of the same addon links
-- them: the dropped window snaps against the side it was dropped towards and is held there, a fixed gap
-- away, as the other moves or changes size. A small Unlink button beside each linked window breaks its
-- link. Links are the addon's to save: it hands over a list, which is added to and removed from in place.
--
-- How the addons hear of it. Each addon is a Lua state of its own, so nothing is shared in memory: the
-- host (wxi) calls organize.Host every frame, which raises the plugin event 'winxi_organize_on' as
-- Organize is switched on and again about every half second while it stays on, and 'winxi_organize_off'
-- as it is switched off. Every addon that loads this file listens: organize.IsActive() is true there
-- while the last 'on' is under two seconds old, so an addon loaded in the middle of organizing joins in
-- within half a second, and none is left showing sample data if wxi goes away without a word.
--
-- Choosing which addons show (winxi 93). wxi lists the addons that take part and can leave any of them
-- out. This is all done here, so no addon has anything to call for it:
--   - An addon takes part once it has called organize.Label or organize.Track (as every window that can
--     be arranged does, the shell's included). It then raises 'winxi_organize_here_<its name>' as it
--     starts organizing (the first 'on' after none), with the next 'on' if it first takes part while
--     organizing, and in answer to 'winxi_organize_who' (raised by the host as it starts). Drawing a
--     window never raises anything.
--   - The host keeps the names it hears, and answers each 'here' with 'winxi_organize_hide_<name>' for
--     an addon left out or 'winxi_organize_show_<name>' for one shown; it raises the same at once when
--     the choice changes. Every addon left out is told 'hide' again just before every 'on' (so one
--     loaded in the middle of organizing never shows its windows).
--   - An addon told 'hide' is not organizing (IsActive() is false) until it is told 'show': ending
--     Organize does not clear it, so it cannot flash its sample windows when Organize starts again. It
--     says 'here' as organizing starts even if it never got as far as taking part, so the host answers.
--   - What is said in answer to an event ('here' to 'on' or 'who', 'hide' or 'show' to 'here') is
--     raised at the next frame, never from inside the handler hearing it.
--
-- TAKING PART
--
-- (a) An addon built on winxi.shell with one main window (app:Window) has its window shown, labelled,
--     tracked, draggable and at full opacity while organizing, whatever its own switch, fade, hiding
--     rules, Lock Window or Clickthrough say: the shell does it. The addon only has to
--       - draw sample data in its window when organize.IsActive() is true, and
--       - keep calling app:Window while organizing, even when it has nothing live to show (no target,
--         nothing in the list), instead of returning early.
--     The label is the shell spec's title, or the addon's name (see winxi.shell).
--
-- (b) An addon drawing its own windows (winxi.window and the like) does, for each window that can be
--     arranged:
--         organize.SetLinks(settings.links)          -- once, after loading settings (and whenever they are
--                                                    --   replaced): a list it saves; optional
--         organize.SetLabels({ ['window name'] = 'Label' })   -- optional: what each window is called
--     and every frame:
--         organize.BeginFrame()                      -- before any window
--         ... for each window that can be arranged:
--             organize.Place(name, pos)              -- before its Begin: pos is its saved { x, y }
--             organize.Label(name)                   -- inside it, before its content
--             organize.Track(name, pos)              -- inside it, after its content
--         organize.EndFrame()                        -- after every window; draws the Unlink buttons
--     While organize.IsActive() it draws every window with sample data, and ignores its own Clickthrough,
--     Lock, hiding rules and fading (full opacity), so each window shows and can be dragged.
--     BeginFrame and EndFrame are safe to call twice: a second BeginFrame before EndFrame does nothing,
--     as does an EndFrame with no BeginFrame before it (a shell addon's app:BeginFrame calls both).
--
-- The rest of the API:
--     organize.IsActive()             whether windows are being arranged, in this addon
--     organize.IsLinked(name)         whether a window is held against another, which decides where it is
--     organize.SetLabel(name, text)   names one window, apart from SetLabels' list (winxi.shell's)
--     organize.Host(active, grid)     wxi's alone, every frame: switches Organize on or off for every
--                                     addon, and draws the grid while grid is true
--     organize.HostOff()              wxi's alone, as it unloads: Organize off for every addon
--     organize.HostSetAddons(saved, onChange)   wxi's alone, every frame (only a new table counts): hands
--                                     over the saved table of addon name -> shown (false: left out),
--                                     added to in place as addons are heard; onChange() is called after
--                                     every change, for it to be saved. Every name in it is told its
--                                     choice as it is handed over.
--     organize.HostAddons()           the names known, sorted (the same table until one is added)
--     organize.HostShown(name)        whether an addon's windows show while organizing
--     organize.HostSetShown(name, shown)   shows or leaves out an addon, telling it at once
--     organize.Grid()                 whether the host's grid is shown (true, to start; the host's own)
--     organize.HeartbeatSeconds, organize.TimeoutSeconds   the half second and the two seconds above
--     organize.OnEvent, organize.OffEvent, organize.WhoEvent   the plugin events' names, and
--     organize.HerePrefix, organize.HidePrefix, organize.ShowPrefix   those followed by an addon's name
--
-- Kept, harmless, for addons released before Organize moved to wxi (winparty 0.6.4 and older):
-- organize.SetActive(value) does nothing (Organize is wxi's to switch), and organize.Controls() draws
-- nothing (the button is wxi's now).
local bit = require('bit');
local imgui = require('imgui');
local tooltip = require('winxi.tooltip');

local organize = {};

organize.OnEvent = 'winxi_organize_on';
organize.OffEvent = 'winxi_organize_off';
organize.WhoEvent = 'winxi_organize_who';
organize.HerePrefix = 'winxi_organize_here_';
organize.HidePrefix = 'winxi_organize_hide_';
organize.ShowPrefix = 'winxi_organize_show_';
organize.HeartbeatSeconds = 0.5;
organize.TimeoutSeconds = 2;

-- the host's own state: set directly, never through the events it raises
local isHost = false;
local hostActive = false;
local hostGrid = true;
local lastBeat = nil;   -- os.clock of the last 'on' the host raised
local hostAsked = false; -- 'who' raised, as the host starts
local hostAddons = {};  -- addon name -> shown (false: left out): the host's saved table, in place
local hostList = {};    -- the names in it, sorted
local hostOnChange = nil;
local hostEvents = {};  -- addon name -> { hide = event, show = event }: made once
local noData = {};      -- the events carry nothing: their names say it all

-- a listener's: os.clock of the last 'on' heard, nil after an 'off'
local heard = nil;
local tookPart = false;     -- has called Label or Track: has windows to arrange
local announced = false;    -- has said 'here' since organizing last started
local hiddenByHost = false; -- told 'hide', and not 'show' since
local ownEvents = nil;      -- this addon's here, hide and show events: made once

local labels = {};      -- window name -> what it is called while organizing (SetLabels)
local ownLabels = {};   -- window name -> the same, one at a time (SetLabel)
local shownLabels = {}; -- window name -> the label as shown, with the addon's name: made once
local links = {};       -- { child = window name, parent = window name, side = 'below'|'above'|'right'|'left' }
local rects = {};       -- window name -> where it was last drawn: { x, y, w, h, frame }
local frame = 0;
local inFrame = false;  -- between BeginFrame and EndFrame
local dragging = nil;   -- the window the mouse went down on, and where it was then: { name, x, y }

local linkGap = 5;      -- between a linked window and the one it is held against

local labelText = { 0.81, 0.81, 0.50, 1.0 };
local labelBackground = { 0.08, 0.08, 0.08, 0.8 };

-- Two points, reused for whatever is drawn or placed next: imgui copies them as it is given them
local from, to = { 0, 0 }, { 0, 0 };

local function AddonName()
    return (addon ~= nil and addon.name or 'winxi'):lower();
end

-- Whether the host's 'on' has been heard lately, whether or not this addon is left out
local function Heard()
    return heard ~= nil and os.clock() - heard < organize.TimeoutSeconds;
end

function organize.IsActive()
    if isHost then
        return hostActive;
    end
    return not hiddenByHost and Heard();
end

-- Older addons switched Organize on and off for themselves: it is wxi's to switch now
function organize.SetActive(value)
end

-- Older addons' Organize button, in their settings window: wxi has it now
function organize.Controls(framePadding)
end

function organize.Grid()
    return hostGrid;
end

local function Raise(name)
    if AshitaCore == nil or AshitaCore.GetPluginManager == nil then
        return;
    end
    local manager = AshitaCore:GetPluginManager();
    if manager ~= nil then
        manager:RaiseEvent(name, noData);
    end
end

-- Events to raise at the next frame: what is said in answer to an event is not raised from inside the
-- handler hearing it, so Ashita is never asked to raise one event while it is raising another
-- (two lists, taking turns: what is said while the waiting ones are raised waits for the frame after)
local later, raising = {}, {};
local laterCount = 0;

local function RaiseLater(name)
    laterCount = laterCount + 1;
    later[laterCount] = name;
end

local function RaiseWaiting()
    if laterCount == 0 then
        return;
    end
    local list, count = later, laterCount;
    later, raising, laterCount = raising, list, 0;
    for index = 1, count do
        local name = list[index];
        list[index] = nil;
        Raise(name);
    end
end

-- the addon's name as it loaded this file, for its events
local ownName = AddonName();

local function OwnEvents()
    if ownEvents == nil then
        local name = ownName;
        ownEvents = {
            here = organize.HerePrefix .. name,
            hide = organize.HidePrefix .. name,
            show = organize.ShowPrefix .. name,
        };
    end
    return ownEvents;
end

-- Called by Label and Track: the addon has windows to arrange. It says so with the next 'on' it hears
-- (nothing is raised from drawing a window)
local function TakePart()
    tookPart = true;
end

-- Hands over the saved list of links, which is then added to and removed from in place
function organize.SetLinks(savedLinks)
    links = savedLinks or {};
end

function organize.SetLabels(windowLabels)
    labels = windowLabels or {};
    shownLabels = {};
end

function organize.SetLabel(name, text)
    ownLabels[name] = text;
    shownLabels[name] = nil;
end

-- What a window is called while organizing: its addon's name and its own ("winparty: Party"), or the
-- addon's name alone where its own would say it again
local function LabelFor(name)
    local shown = shownLabels[name];
    if shown == nil then
        local own = labels[name] or ownLabels[name] or name;
        local addonName = AddonName();
        if own:lower() == addonName then
            shown = addonName;
        else
            shown = addonName .. ': ' .. own;
        end
        shownLabels[name] = shown;
    end
    return shown;
end

local function FindLink(child)
    for index, link in ipairs(links) do
        if link.child == child then
            return link, index;
        end
    end
    return nil;
end

-- Whether a window is held against another, which then decides where it is
function organize.IsLinked(name)
    return FindLink(name) ~= nil;
end

-- True when ancestor is the parent of name, or its parent's parent, and so on
local function IsLinkedUnder(name, ancestor)
    local link = FindLink(name);
    local steps = 0;
    while link ~= nil and steps < 32 do
        if link.parent == ancestor then
            return true;
        end
        link = FindLink(link.parent);
        steps = steps + 1;
    end
    return false;
end

-- Where a linked window belongs, from where its parent was last drawn. Nothing when it has no link, or
-- when there is not yet enough to go on. The same table is handed back each time, to be used at once:
-- this runs for every window, every frame.
local linkedPos = { 0, 0 };

local function LinkedPos(name)
    local link = FindLink(name);
    if link == nil then
        return nil;
    end

    local parent = rects[link.parent];
    if parent == nil then
        return nil;
    end

    local pos = linkedPos;
    if link.side == 'below' then
        pos[1], pos[2] = parent.x, parent.y + parent.h + linkGap;
        return pos;
    elseif link.side == 'right' then
        pos[1], pos[2] = parent.x + parent.w + linkGap, parent.y;
        return pos;
    end

    -- above and to the left depend on the window's own size as well
    local own = rects[name];
    if own == nil then
        return nil;
    end

    if link.side == 'above' then
        pos[1], pos[2] = parent.x, parent.y - linkGap - own.h;
    else
        pos[1], pos[2] = parent.x - linkGap - own.w, parent.y;
    end
    return pos;
end

-- Positions the window about to be drawn: against its parent if it is linked, unless it is the one
-- being dragged, otherwise wherever it was left. pos is the window's saved { x, y }, kept up to date.
function organize.Place(name, pos)
    local linked = nil;
    if dragging == nil or dragging.name ~= name then
        linked = LinkedPos(name);
    end

    if linked ~= nil then
        pos[1], pos[2] = linked[1], linked[2];
        imgui.SetNextWindowPos(linked, ImGuiCond_Always);
    else
        imgui.SetNextWindowPos(pos, ImGuiCond_FirstUseEver);
    end
end

-- Names the window being drawn, while organizing. The name goes just above the window, outside it, so
-- the window keeps its real size; below it when there is no room above.
function organize.Label(name)
    TakePart();
    if not organize.IsActive() then
        return;
    end

    local text = LabelFor(name);

    -- Older builds cannot draw outside a window: there the name becomes the window's first line
    if imgui.GetForegroundDrawList == nil then
        imgui.PushStyleColor(ImGuiCol_Text, labelText);
        imgui.Text(('[ %s ]'):format(text));
        imgui.PopStyleColor();
        return;
    end

    local x, y = imgui.GetWindowPos();
    local _, windowHeight = imgui.GetWindowSize();
    local textWidth, textHeight = imgui.CalcTextSize(text);

    local labelY = y - textHeight - 6;
    if labelY < 0 then
        labelY = y + windowHeight + 2;
    end

    local drawList = imgui.GetForegroundDrawList();
    from[1], from[2] = x, labelY;
    to[1], to[2] = x + textWidth + 8, labelY + textHeight + 4;
    drawList:AddRectFilled(from, to, imgui.GetColorU32(labelBackground), 2);
    from[1], from[2] = x + 4, labelY + 2;
    drawList:AddText(from, imgui.GetColorU32(labelText), text);
end

-- Notes where the window being drawn is, and whether a drag has just started on it
function organize.Track(name, pos)
    TakePart();
    local x, y = imgui.GetWindowPos();
    local w, h = imgui.GetWindowSize();

    pos[1], pos[2] = x, y;

    local rect = rects[name];
    if rect == nil then
        rect = {};
        rects[name] = rect;
    end
    rect.x, rect.y, rect.w, rect.h, rect.frame = x, y, w, h, frame;

    if dragging == nil and organize.IsActive() and imgui.IsWindowHovered() and imgui.IsMouseClicked(0) then
        dragging = { name = name, x = x, y = y };
    end
end

-- A dragged window has been let go. If it was dropped overlapping another window it is linked to that
-- one (the one it overlaps most), on whichever side it was dropped towards.
local function ResolveDrop(drag)
    local own = rects[drag.name];
    if own == nil then
        return;
    end

    -- a click, not a drag
    if math.abs(own.x - drag.x) < 3 and math.abs(own.y - drag.y) < 3 then
        return;
    end

    local target, targetArea = nil, 0;
    for name, other in pairs(rects) do
        -- only windows on screen now, and never one that is itself held against the dragged window
        if name ~= drag.name and other.frame >= frame - 1 and not IsLinkedUnder(name, drag.name) then
            local overlapW = math.min(own.x + own.w, other.x + other.w) - math.max(own.x, other.x);
            local overlapH = math.min(own.y + own.h, other.y + other.h) - math.max(own.y, other.y);
            if overlapW > 0 and overlapH > 0 and overlapW * overlapH > targetArea then
                target, targetArea = name, overlapW * overlapH;
            end
        end
    end

    if target == nil then
        return;
    end

    -- which side: compare the two centres, scaled so a wide window does not always win sideways
    local other = rects[target];
    local dx = ((own.x + own.w / 2) - (other.x + other.w / 2)) / ((own.w + other.w) / 2);
    local dy = ((own.y + own.h / 2) - (other.y + other.h / 2)) / ((own.h + other.h) / 2);

    local side;
    if math.abs(dy) >= math.abs(dx) then
        side = dy >= 0 and 'below' or 'above';
    else
        side = dx >= 0 and 'right' or 'left';
    end

    local link = FindLink(drag.name);
    if link ~= nil then
        link.parent = target;
        link.side = side;
    else
        table.insert(links, { child = drag.name, parent = target, side = side });
    end
end

local gridSpacing = 25;
local gridColor = { 1.0, 1.0, 1.0, 0.12 };
local gridCenterColor = { 1.0, 1.0, 1.0, 0.45 };
local gridVisible = { true };
local gridFlags = nil;
local gridName = nil;
local noPadding = { 0, 0 };

local function Line(drawList, x1, y1, x2, y2, color, thickness)
    from[1], from[2] = x1, y1;
    to[1], to[2] = x2, y2;
    drawList:AddLine(from, to, color, thickness);
end

local function GridLines(drawList, width, height)
    local centerX, centerY = math.floor(width / 2), math.floor(height / 2);
    local thin = imgui.GetColorU32(gridColor);
    local bold = imgui.GetColorU32(gridCenterColor);

    for offset = gridSpacing, math.max(centerX, centerY), gridSpacing do
        if offset <= centerX then
            Line(drawList, centerX - offset, 0, centerX - offset, height, thin, 1);
            Line(drawList, centerX + offset, 0, centerX + offset, height, thin, 1);
        end
        if offset <= centerY then
            Line(drawList, 0, centerY - offset, width, centerY - offset, thin, 1);
            Line(drawList, 0, centerY + offset, width, centerY + offset, thin, 1);
        end
    end

    Line(drawList, centerX, 0, centerX, height, bold, 3);
    Line(drawList, 0, centerY, width, centerY, bold, 3);
end

-- A grid over the whole screen for lining windows up against, with bold lines through the centre.
-- The lines are spaced outwards from the centre, so the grid is the same on both sides of it. Drawn
-- behind every window; where imgui cannot draw there, in a see-through window that takes no input.
local function DrawGrid()
    local display = imgui.GetIO().DisplaySize;
    local width, height = display.x, display.y;

    if imgui.GetBackgroundDrawList ~= nil then
        GridLines(imgui.GetBackgroundDrawList(), width, height);
        return;
    end

    gridFlags = gridFlags or bit.bor(
        ImGuiWindowFlags_NoDecoration,
        ImGuiWindowFlags_NoInputs,
        ImGuiWindowFlags_NoSavedSettings,
        ImGuiWindowFlags_NoBackground or 0,
        ImGuiWindowFlags_NoBringToFrontOnFocus or 0,
        ImGuiWindowFlags_NoFocusOnAppearing or 0);
    gridName = gridName or ('winxi.grid.' .. AddonName());

    from[1], from[2] = 0, 0;
    to[1], to[2] = width, height;
    imgui.SetNextWindowPos(from);
    imgui.SetNextWindowSize(to);
    imgui.PushStyleVar(ImGuiStyleVar_WindowPadding, noPadding);
    if imgui.Begin(gridName, gridVisible, gridFlags) then
        GridLines(imgui.GetWindowDrawList(), width, height);
    end
    imgui.End();
    imgui.PopStyleVar();
    gridVisible[1] = true;
end

-- The host's: an addon's hide and show events, made once
local function HostEvents(name)
    local events = hostEvents[name];
    if events == nil then
        events = { hide = organize.HidePrefix .. name, show = organize.ShowPrefix .. name };
        hostEvents[name] = events;
    end
    return events;
end

local function HostRebuild()
    local list = {};
    for name in pairs(hostAddons) do
        if type(name) == 'string' and name ~= '' then
            list[#list + 1] = name;
        end
    end
    table.sort(list);
    hostList = list;
end

-- Tells an addon whether it is left out: at once, or at the next frame when answering an event
local function HostTell(name, answering)
    local events = HostEvents(name);
    local event = hostAddons[name] == false and events.hide or events.show;
    if answering then
        RaiseLater(event);
    else
        Raise(event);
    end
end

local function HostChanged()
    if hostOnChange ~= nil then
        hostOnChange();
    end
end

-- The saved table of addon name -> shown, handed over every frame: only a new one counts. Every addon
-- in it is told its choice, as a new table (another character's settings) may choose otherwise.
function organize.HostSetAddons(saved, onChange)
    hostOnChange = onChange;
    if saved == nil or saved == hostAddons then
        return;
    end
    hostAddons = saved;
    HostRebuild();
    for _, name in ipairs(hostList) do
        HostTell(name);
    end
end

function organize.HostAddons()
    return hostList;
end

function organize.HostShown(name)
    return hostAddons[name] ~= false;
end

function organize.HostSetShown(name, shown)
    shown = shown and true or false;
    local was = hostAddons[name];
    if was == shown then
        return;
    end
    hostAddons[name] = shown;
    if was == nil then
        HostRebuild();
    end
    HostTell(name);
    HostChanged();
end

-- An addon has said it takes part: listed if it is new, and told whether it is left out
local function HostHeard(eventName)
    local prefix = organize.HerePrefix;
    if eventName:find(prefix, 1, true) ~= 1 then
        return;
    end
    local name = eventName:sub(#prefix + 1);
    if name == '' then
        return;
    end
    if hostAddons[name] == nil then
        hostAddons[name] = true;
        HostRebuild();
        HostChanged();
    end
    HostTell(name, true);
end

-- The host's, every frame: Organize on or off for every addon, and the grid drawn while it is on and
-- grid is true. Raises 'on' as it is switched on and every half second while it stays on, each time
-- just after telling every addon left out 'hide', and 'off' as it is switched off. The first time,
-- asks every addon that takes part to say so ('who').
function organize.Host(active, grid)
    isHost = true;
    active = active and true or false;
    if grid ~= nil then
        hostGrid = grid and true or false;
    end
    if not hostAsked then
        hostAsked = true;
        Raise(organize.WhoEvent);
    end

    if active then
        local now = os.clock();
        if not hostActive or lastBeat == nil or now - lastBeat >= organize.HeartbeatSeconds then
            lastBeat = now;
            for index = 1, #hostList do
                local name = hostList[index];
                if hostAddons[name] == false then
                    Raise(HostEvents(name).hide);
                end
            end
            Raise(organize.OnEvent);
        end
        hostActive = true;
        if hostGrid then
            DrawGrid();
        end
    elseif hostActive then
        hostActive = false;
        lastBeat = nil;
        Raise(organize.OffEvent);
    end
end

-- The host's, as it unloads: Organize off for every addon, whether or not it was on
function organize.HostOff()
    isHost = true;
    hostActive = false;
    lastBeat = nil;
    Raise(organize.OffEvent);
end

-- Call once a frame, before any window is drawn
function organize.BeginFrame()
    if inFrame then
        return;
    end
    inFrame = true;
    frame = frame + 1;

    if dragging ~= nil and not imgui.IsMouseDown(0) then
        if organize.IsActive() then
            ResolveDrop(dragging);
        end
        dragging = nil;
    end
end

local unlinkVisible = { true };
local unlinkFlags = nil;
local unlinkPadding = { 4, 4 };
local unlinkPivot = { 1, 0 };  -- the button's top right corner goes at the point
local unlinkNames = {};        -- window name -> its button's window: made once

-- Call once a frame, after every window has been drawn. While organizing, puts a small floating Unlink
-- button beside each linked window, for breaking its link.
function organize.EndFrame()
    if not inFrame then
        return;
    end
    inFrame = false;

    if not organize.IsActive() then
        return;
    end

    unlinkFlags = unlinkFlags or bit.bor(
        ImGuiWindowFlags_NoDecoration,
        ImGuiWindowFlags_AlwaysAutoResize,
        ImGuiWindowFlags_NoSavedSettings,
        ImGuiWindowFlags_NoMove or 0,
        ImGuiWindowFlags_NoFocusOnAppearing or 0);

    for index = #links, 1, -1 do
        local link = links[index];
        local rect = rects[link.child];

        if rect ~= nil and rect.frame == frame then
            -- beside the window's top corner, on the side away from its parent
            if link.side == 'left' then
                from[1], from[2] = rect.x - 4, rect.y;
                imgui.SetNextWindowPos(from, ImGuiCond_Always, unlinkPivot);
            else
                from[1], from[2] = rect.x + rect.w + 4, rect.y;
                imgui.SetNextWindowPos(from, ImGuiCond_Always);
            end

            -- every addon draws in the one imgui: the button's window is named for the addon as well
            local name = unlinkNames[link.child];
            if name == nil then
                name = 'winxi.unlink.' .. AddonName() .. '.' .. link.child;
                unlinkNames[link.child] = name;
            end

            imgui.PushStyleVar(ImGuiStyleVar_WindowPadding, unlinkPadding);
            if imgui.Begin(name, unlinkVisible, unlinkFlags) then
                if imgui.Button('Unlink') then
                    table.remove(links, index);
                end
                if imgui.IsItemHovered() then
                    tooltip.Show(('Stop holding %s against %s.'):format(LabelFor(link.child), LabelFor(link.parent)));
                end
            end
            imgui.End();
            imgui.PopStyleVar();
            unlinkVisible[1] = true;
        end
    end
end

-- Every addon hears the host: the time of its last 'on', or that it has been switched off, and whether
-- it is left out. The host hears which addons take part.
if ashita ~= nil and ashita.events ~= nil then
    ashita.events.register('plugin_event', 'winxi_organize_plugin_event', function(e)
        local name = e.name;
        if type(name) ~= 'string' then
            return;
        end
        if name == organize.OnEvent then
            if not Heard() then
                announced = false;
            end
            heard = os.clock();
            -- starting to organize, or taking part since it started: an addon that takes part, or is
            -- left out, says so for the host, once
            if not announced and not isHost and (tookPart or hiddenByHost) then
                announced = true;
                RaiseLater(OwnEvents().here);
            end
        elseif name == organize.OffEvent then
            heard = nil;
        elseif isHost then
            HostHeard(name);
        else
            local own = OwnEvents();
            if name == own.hide then
                hiddenByHost = true;
            elseif name == own.show then
                hiddenByHost = false;
            elseif name == organize.WhoEvent and (tookPart or hiddenByHost) then
                RaiseLater(own.here);
            end
        end
    end);
    -- what was said in answer, raised once the event heard is over
    ashita.events.register('d3d_present', 'winxi_organize_present', RaiseWaiting);
end

return organize;
