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
--     organize.Grid()                 whether the host's grid is shown (true, to start; the host's own)
--     organize.HeartbeatSeconds, organize.TimeoutSeconds   the half second and the two seconds above
--     organize.OnEvent, organize.OffEvent                  the plugin events' names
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
organize.HeartbeatSeconds = 0.5;
organize.TimeoutSeconds = 2;

-- the host's own state: set directly, never through the events it raises
local isHost = false;
local hostActive = false;
local hostGrid = true;
local lastBeat = nil;   -- os.clock of the last 'on' the host raised
local noData = {};      -- the events carry nothing: their names say it all

-- a listener's: os.clock of the last 'on' heard, nil after an 'off'
local heard = nil;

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

function organize.IsActive()
    if isHost then
        return hostActive;
    end
    return heard ~= nil and os.clock() - heard < organize.TimeoutSeconds;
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
    if AshitaCore == nil then
        return;
    end
    local manager = AshitaCore:GetPluginManager();
    if manager ~= nil then
        manager:RaiseEvent(name, noData);
    end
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

-- The host's, every frame: Organize on or off for every addon, and the grid drawn while it is on and
-- grid is true. Raises 'on' as it is switched on and every half second while it stays on, and 'off' as
-- it is switched off.
function organize.Host(active, grid)
    isHost = true;
    active = active and true or false;
    if grid ~= nil then
        hostGrid = grid and true or false;
    end

    if active then
        local now = os.clock();
        if not hostActive or lastBeat == nil or now - lastBeat >= organize.HeartbeatSeconds then
            lastBeat = now;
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

-- Every addon hears the host: the time of its last 'on', or that it has been switched off
if ashita ~= nil and ashita.events ~= nil then
    ashita.events.register('plugin_event', 'winxi_organize_plugin_event', function(e)
        local name = e.name;
        if name == organize.OnEvent then
            heard = os.clock();
        elseif name == organize.OffEvent then
            heard = nil;
        end
    end);
end

return organize;
