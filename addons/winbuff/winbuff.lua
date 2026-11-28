addon.name    = 'winbuff';
addon.author  = 'win';
addon.version = '1.5';
addon.desc    = 'The statuses you are under, with FFXIV\'s icons and the time each has left.';
addon.link    = 'https://github.com/Wincasts/win-xi';

-- The player's own statuses in a window, in place of the game's row of icons: each with an icon
-- of winxi's (FFXIV's: see winxi.statusicons) or the game's own where winxi has none, and the time it has left under it. After the statustimers addon (heals), which showed
-- how the times are read and how the game's own icons are switched off.
--
--   /winbuff        opens or closes the settings (Visible, in them, shows or hides the bar)
--   /winbuff help   lists the commands
--
-- In the game's buff selector, with the plugin loaded, the game's hand (which points at where the
-- game's icons would be) is drawn again at the left of the status the game's cursor is on; a click on an icon then removes it.
-- The controller's confirm (A, or the bottom face button of a DirectInput make) on the status the cursor is on removes it
-- too, and so does the keyboard's Enter: the press is left to the game, and if the game has not asked for the status to be
-- removed a moment later, buff asks.
--
-- Sort Order and Separate Debuffs (both experimental, off to begin with) show the statuses in another
-- order than the game's: the shortest time left first, or the debuffs first; and the debuffs on rows of
-- their own. Every cell of the bar (its tooltip, its click, its fade and marks) is the status shown
-- there. In the selector the game still moves its own cursor through its own list: with uihook 1.77 or
-- newer, buff reads each move the game makes (left, right, up or down, or the mouse), moves its own
-- cursor that way through the order shown, and asks the plugin to put the game's cursor on the same
-- status, so the game's confirm and its own words name the status the hand is on. Nothing is kept from
-- the game. With an older uihook the selector shows the game's order while it is open.
--
-- Anchored to the game's icons' place, with the uihook plugin loaded, the bar is drawn by the
-- plugin where and when the game draws its icons, in their place (hook.lua): the menus the game opens
-- over its icons are drawn over the bar, and it goes when they would. Without the plugin, or not
-- anchored, it is a window of imgui's, over everything.

-- The winxi this addon was made with, or a newer one: each addon is released with its own copy, so an
-- older one may have been put over it (winxi.version)
local winxiNeeded = 91; -- Organize from wxi (91), winxi.cleanse (78), winxi.owntimers (77) (68: winxi.abi, uihook's block read as plugins/ABI.md promises)
do
    local ok, found = pcall(require, 'winxi.version');
    local number = ok and type(found) == 'table' and found.Number or 0;
    if number < winxiNeeded then
        local text = ('%s needs winxi %d or newer, and addons/libs/winxi is %d: install the newest release of any winxi addon.'):format(addon.name, winxiNeeded, number);
        print(('\30\68[%s]\30\01 %s'):format(addon.name, text));
        error(text, 0);
    end
end

require('common');
local imgui = require('imgui');
local widgets = require('winxi.widgets');
local tips = require('winxi.tooltip');
local shell = require('winxi.shell');
local theme = require('winxi.theme');
local text = require('winxi.text');
local fonts = require('winxi.fonts');
local icons = require('winxi.statusicons');
local native = require('native');
local statuses = require('statuses');
local anchoring = require('anchoring');
local hook = require('hook');
local fade = require('winxi.fade');
local style = require('winxi.style');
local controller = require('winxi.controller');
local anchor = require('winxi.anchor');
local hand = require('winxi.cursor');
local sound = require('winxi.sound');
local bit = require('bit');
local organize = require('winxi.organize');
local game = require('winxi.game');

local windowName = 'winxi.buff';
local selecting = false; -- whether the game's buff selector is open, this frame
local gap = 4;      -- between one icon and the next
local timerGap = 1; -- between an icon and its time

-- The settings, kept for each character. The shell adds its own: fading in and out, the rules for
-- hiding, the theme.
local defaults = T{
    isVisible = T{ true },
    pos = T{ 100, 100 }, -- kept separately for free-position mode
    anchorToDefault = T{ true },
    hide = T{ UnderMap = true },
    -- Separate from obsolete anchorOffset: old absolute (6,6) must not shift this anchor.
    anchorAdjustment = T{ 0, 0 },
    lockPosition = T{ false }, -- off, the bar is dragged: anchored, its adjustment; else the window
    iconSize = T{ 40 },       -- an icon's height
    perRow = T{ 16 },         -- how many icons before a new row
    showTimers = T{ true },
    mineColor = T{ 0.45, 1.0, 0.55, 1.0 }, -- the time under a status the player put there
    lowTime = T{ 10 },                     -- seconds left under which an icon fades out and in; 0 for none
    removableMarks = T{ false },           -- a mark on each debuff Erase, a -na spell or a waltz takes off
    removableOnlyMine = T{ false },        -- and only where a spell the player can cast now does
    cureMarkColor = T{ 0.35, 0.85, 1.0, 1.0 }, -- its colour
    fontFile = '',          -- empty inherits the Winxi theme font
    fontSize = T{ 0 },      -- zero inherits the current font size
    hideGameIcons = T{ true },
    growFrom = 'Left',      -- which way a row grows as statuses come: Left, Right or Middle
    showBackdrop = T{ true }, -- the dragged window's backdrop, border and shadow
    cursorSize = T{ 60 },     -- the selector's hand, as a share of an icon's height, in percent
    controller = T{ true },        -- the controller's confirm in the selector removes the status
    controllerSounds = T{ false },
    controllerType = 'auto',       -- which kind: Automatic (the game's own setting) or a key of winxi.controller's Layouts
    sortOrder = 'Game Default',    -- the order the statuses are shown in: Game Default, Time Left or Debuffs First
    separateDebuffs = T{ false },  -- the debuffs on rows of their own, after the others'
};

-- Grow From: where a row's icons sit across the bar. Anchored, the bar is as wide as a full row of
-- Icons Per Row, from where it is placed: Left keeps them at its left, as the game does, Right at its
-- right and Middle in its middle. The dragged window holds the matching corner of itself still.
local growAligns = { Left = 0, Right = 1, Middle = 0.5 };
local growCorners = { Left = 'TopLeft', Right = 'TopRight', Middle = 'TopCenter' };
local growModes = { 'Left', 'Right', 'Middle' };

local function GrowAlign(options)
    return growAligns[options.growFrom] or 0;
end

-- How wide count cells are, side by side
local function RowWidth(count, cellWidth)
    return count * cellWidth + (count - 1) * gap;
end

-- The order the statuses are shown in (Sort Order), and where each goes (Separate Debuffs), made once a
-- frame by Arrange from a list in the game's order: order[i] is the i-th shown and orderFrom[i] its place
-- in that list; cellOf[i] the cell it is in, counted from 0 across the rows, Icons Per Row to a row.
-- rowFirst[r] and rowLength[r] (r from 0) are the first shown in a row and how many the row has;
-- rowCount the rows, widestRow the longest. With Game Default and Separate Debuffs off it is the
-- game's order, a row each Icons Per Row, as it always was.
local order, orderFrom, cellOf, rowFirst, rowLength = {}, {}, {}, {}, {};
local rowCount, widestRow, arrangedPerRow = 0, 0, 1;
local groupOf, timeOf = {}, {}; -- for the sort, by place in the list read
local sortModes = { 'Game Default', 'Time Left', 'Debuffs First' };
local NO_TIME = math.huge;     -- a status with no time to show: after every one with
local harm = require('winxi.statuses');

-- Whether the statuses are shown in another order than the game's
local function Sorted(options)
    local sort = options.sortOrder;
    return sort == 'Time Left' or sort == 'Debuffs First' or options.separateDebuffs[1] == true;
end

-- How far right of the bar's left a row (from 0) starts, in a bar span wide
local function RowShift(row, cellWidth, span, align)
    if align == 0 then
        return 0;
    end
    return math.floor(align * (span - RowWidth(rowLength[row] or 0, cellWidth)) + 0.5);
end

-- The time left as the window writes it: seconds under a minute, then minutes, then hours. Each is
-- made once.
local labels = {};

local function Label(seconds)
    local key, format, value;
    if seconds >= 3600 then
        value = math.floor(seconds / 3600);
        key, format = 20000 + value, '%dh';
    elseif seconds >= 60 then
        value = math.floor(seconds / 60);
        key, format = 10000 + value, '%dm';
    else
        key, format, value = seconds, '%d', seconds;
    end
    local label = labels[key];
    if label == nil then
        label = format:format(value);
        labels[key] = label;
    end
    return label;
end

local timerHidden = {}; -- resource flags are static; never keep a borrowed resource pointer
local function HidesTimer(id)
    local hidden = timerHidden[id];
    if hidden == nil then
        local icon = AshitaCore:GetResourceManager():GetStatusIconByIndex(id);
        hidden = icon ~= nil and icon.HideTimer ~= 0;
        -- Retry missing resources rather than caching an early load failure.
        if icon ~= nil then timerHidden[id] = hidden; end
    end
    return hidden;
end

local function Tooltip(id)
    local resources = AshitaCore:GetResourceManager();
    local icon = resources:GetStatusIconByIndex(id);
    if tips.Begin() then
        imgui.Text(('%s (%d)'):format(resources:GetString('buffs.names', id) or '?', id));
        if icon ~= nil then
            if icon.Description ~= nil and icon.Description[1] ~= nil then
                imgui.Text(icon.Description[1]);
            end
            if icon.CanCancel ~= 0 then
                imgui.TextDisabled(selecting and 'Click, or confirm, to remove.' or 'Right click to remove.');
            end
        end
        tips.End();
    end
    return icon ~= nil and icon.CanCancel ~= 0;
end

local current = {}; -- the statuses this frame

-- While organizing (wxi's Organize), the window you drag shows these instead: made once, never read
-- from the game, and nothing done with a click on one. { id, seconds, mine }, as statuses.Read fills.
local sampleStatuses = {
    { id = 40, seconds = 1520, mine = true },   -- Protect
    { id = 41, seconds = 1490, mine = false },  -- Shell
    { id = 33, seconds = 162, mine = true },    -- Haste
    { id = 43, seconds = 84, mine = false },    -- Refresh
    { id = 42, seconds = 8, mine = true },      -- Regen, running out
    { id = 3, seconds = 27, mine = false },     -- Poison
    { id = 251, seconds = nil, mine = false },  -- Food
};
local shownStatuses = current; -- what the bar being drawn shows: current, or the sample while organizing

-- Whether the shown order puts a status before another: by their places in the list read. Ties keep
-- the game's order, so the sort is stable.
local function Before(a, b, grouped, timed)
    if grouped and groupOf[a] ~= groupOf[b] then
        return groupOf[a] < groupOf[b];
    end
    if timed and timeOf[a] ~= timeOf[b] then
        return timeOf[a] < timeOf[b];
    end
    return false;
end

-- list (in the game's order) into order and its cells, as Sort Order and Separate Debuffs say; plain,
-- in the game's order whatever they say. Debuffs First puts the harmful first (winxi.statuses), each
-- group in the game's order; Time Left the shortest first, those with no time to show last; Separate
-- Debuffs starts a row for the debuffs after the others' rows (before them, with Debuffs First). Sorted
-- in place, one into the others before it, with nothing made: there are 32 at most.
local function Arrange(list, options, plain)
    local count = #list;
    local perRow = math.max(1, options.perRow[1]);
    local sort = plain and 'Game Default' or options.sortOrder;
    local separate = not plain and options.separateDebuffs[1] == true;
    local first = sort == 'Debuffs First';
    local grouped, timed = separate or first, sort == 'Time Left';
    for index = 1, count do
        orderFrom[index] = index;
        local status = list[index];
        if grouped then
            groupOf[index] = (harm.Harmful(status.id) == first) and 0 or 1;
        end
        if timed then
            timeOf[index] = (status.seconds ~= nil and not HidesTimer(status.id)) and status.seconds or NO_TIME;
        end
    end
    if grouped or timed then
        for index = 2, count do
            local from, at = orderFrom[index], index - 1;
            while at >= 1 and Before(from, orderFrom[at], grouped, timed) do
                orderFrom[at + 1] = orderFrom[at];
                at = at - 1;
            end
            orderFrom[at + 1] = from;
        end
    end
    local cellAt, rows, widest = 0, 0, 0;
    for index = 1, count do
        local from = orderFrom[index];
        order[index] = list[from];
        if separate and index > 1 and groupOf[from] ~= groupOf[orderFrom[index - 1]] and cellAt % perRow ~= 0 then
            cellAt = cellAt + perRow - cellAt % perRow;
        end
        cellOf[index] = cellAt;
        local row = math.floor(cellAt / perRow);
        if row >= rows then
            rowFirst[row], rowLength[row], rows = index, 0, row + 1;
        end
        rowLength[row] = rowLength[row] + 1;
        if rowLength[row] > widest then widest = rowLength[row]; end
        cellAt = cellAt + 1;
    end
    for index = #order, count + 1, -1 do
        order[index], orderFrom[index], cellOf[index] = nil, nil, nil;
    end
    rowCount, widestRow, arrangedPerRow = rows, widest, perRow;
end

-- The game's buff selector, this frame: whether it is open, and which of the statuses shown the cursor
-- is on, by its place in order (nil without the plugin to say)
local cursorIndex = nil;

local function FindCursor(found)
    cursorIndex = nil;
    if not selecting or found == nil then
        return;
    end
    local status = hook.CursorStatus(found);
    for index, entry in ipairs(order) do
        if entry.id == status then
            cursorIndex = index;
            return;
        end
    end
end

-- With the statuses shown in another order, buff's own cursor in the selector: a status shown, which
-- the game's cursor is put on as well (uihook 1.77). Each status of current is the slot of the game's
-- list (from 0) that has its id as many times over: gameSlot[j] for current[j], which is the nth of its
-- id (nthOf[j]); two songs or two rolls may have the same.
local gameSlot, nthOf = {}, {};
local follow = {
    on = false,   -- following since the selector opened
    id = nil,     -- buff's cursor: the status, the nth of its id in current
    nth = 1,
    index = 1,    -- and where it was shown, for when it has gone
    slot = -1,    -- the slot of the game's list it was last settled on, or asked for
    drawn = nil,  -- the block's DrawnFrame as the last request was made: no answer until it changes
    count = -1,   -- the game's list as it was last frame
    list = {},
    mx = nil,     -- and the mouse
    my = nil,
};

local function StopFollowing()
    follow.on, follow.id, follow.nth, follow.index, follow.slot = false, nil, 1, 1, -1;
    follow.drawn, follow.count, follow.mx, follow.my = nil, -1, nil, nil;
end

-- Each status of current to its slot in the game's list: false where the two do not agree
local function MapSlots(listCount, listed)
    local count = #current;
    if listed == nil or listCount ~= count then
        return false;
    end
    for index = 1, count do
        local id, nth = current[index].id, 1;
        for before = 1, index - 1 do
            if current[before].id == id then nth = nth + 1; end
        end
        nthOf[index] = nth;
        local slot, seen = -1, 0;
        for item = 0, listCount - 1 do
            if listed[item] == id then
                seen = seen + 1;
                if seen == nth then slot = item; break; end
            end
        end
        if slot < 0 then
            return false;
        end
        gameSlot[index] = slot;
    end
    return true;
end

-- Where buff's cursor is shown, or nil where its status has gone
local function OursShown()
    if follow.id == nil then
        return nil;
    end
    for index = 1, #order do
        local from = orderFrom[index];
        if current[from].id == follow.id and nthOf[from] == follow.nth then
            return index;
        end
    end
    return nil;
end

-- buff's cursor onto the index-th shown, and the game's onto its slot, unless it is there already
local function Settle(found, index)
    local from = orderFrom[index];
    follow.id, follow.nth, follow.index = current[from].id, nthOf[from], index;
    follow.slot, follow.drawn = gameSlot[from], nil;
    if found.Cursor ~= follow.slot then
        hook.WantCursor(found, follow.slot, follow.id);
        follow.drawn = found.DrawnFrame;
    end
end

-- The way the game moved its cursor, from slot from to slot to of count: right and left step, and wrap
-- from the last to the first and back; any other move is a row down or up
local function Direction(from, to, count)
    if to == from + 1 or (from == count - 1 and to == 0) then return 'right'; end
    if to == from - 1 or (from == 0 and to == count - 1) then return 'left'; end
    return to > from and 'down' or 'up';
end

-- The status shown a step from the index-th that way: along the order, round from the end to the
-- start; or a row up or down, round from the last row to the first, in the same column where that
-- row has one, else at its end
local function Step(index, way)
    local count = #order;
    if way == 'right' then return index % count + 1; end
    if way == 'left' then return (index - 2) % count + 1; end
    local row, column = math.floor(cellOf[index] / arrangedPerRow), cellOf[index] % arrangedPerRow;
    local to = (row + (way == 'down' and 1 or -1)) % rowCount;
    return rowFirst[to] + math.min(column, rowLength[to] - 1);
end

local CellUnder; -- the status shown under the mouse, by its place in order, or nil: below

-- Once a frame in the selector, with another order than the game's and a plugin that follows: the
-- move the game made with its cursor made in the order shown, and the game's cursor put on the status
-- buff's is on
local function Follow(options, found, hooked)
    local mx, my = imgui.GetMousePos();
    local moved = follow.mx ~= nil and (mx ~= follow.mx or my ~= follow.my);
    follow.mx, follow.my = mx, my;
    local listCount, listed = hook.List(found);
    if not hook.Drawn(found) or #order == 0 or not MapSlots(listCount, listed) then
        -- the game's list and buff's do not agree this frame: nothing done
        cursorIndex = follow.on and OursShown() or nil;
        return;
    end
    local changed = listCount ~= follow.count;
    for item = 0, listCount - 1 do
        if follow.list[item] ~= listed[item] then
            changed = true;
            follow.list[item] = listed[item];
        end
    end
    follow.count = listCount;

    if not follow.on then
        -- the selector just opened: the first shown
        follow.on = true;
        Settle(found, 1);
    elseif changed then
        -- a status came or went: the same one, if it is still there, else the one in its place
        Settle(found, OursShown() or math.max(1, math.min(follow.index, #order)));
    elseif follow.drawn == nil or found.DrawnFrame ~= follow.drawn then
        follow.drawn = nil;
        local at = OursShown() or math.max(1, math.min(follow.index, #order));
        local cursor = found.Cursor;
        if cursor ~= follow.slot then
            if moved then
                -- the game's menus choose under the mouse, by the game's own icons: buff's by its own
                at = CellUnder(options, found, hooked, mx, my) or at;
            elseif cursor >= 0 and follow.slot >= 0 then
                at = Step(at, Direction(follow.slot, cursor, listCount));
            end
            Settle(found, at);
        else
            follow.index = at;
        end
    end
    cursorIndex = OursShown();
end

-- Once a frame, before the bar is drawn: whether the selector is open, the order shown, and the
-- status the selector's cursor is on. While the selector is open with another order and a uihook too
-- old to follow it, the game's order is shown, so the cursor never seems to jump about.
local function Prepare(options, found, hooked)
    selecting = anchoring.SelectorOpen();
    local following = selecting and found ~= nil and Sorted(options);
    local plain = following and not hook.Follows(found);
    Arrange(current, options, plain);
    if following and not plain then
        Follow(options, found, hooked);
        return;
    end
    StopFollowing();
    FindCursor(found);
end

local app;

-- Anchored, the bar is dragged with the left button to move it from where the game puts its icons:
-- its Anchor Adjustment. Not in the selector, where a click removes a status, nor with Lock Position.
local dragFrom = nil; -- the mouse and the adjustment as the drag began, while one is going on
local dragStart = { 0, 0, 0, 0 };

local function StartDrag(options)
    if dragFrom ~= nil or selecting or options.lockPosition[1] or not options.anchorToDefault[1]
        or not imgui.IsMouseClicked(ImGuiMouseButton_Left) then
        return;
    end
    dragStart[1], dragStart[2] = imgui.GetMousePos();
    dragStart[3], dragStart[4] = options.anchorAdjustment[1], options.anchorAdjustment[2];
    dragFrom = dragStart;
end

-- Once a frame: the adjustment follows the mouse until the button is let go, and is then saved
local function FollowDrag(options)
    if dragFrom == nil then
        return;
    end
    if not imgui.IsMouseDown(ImGuiMouseButton_Left) or not options.anchorToDefault[1] then
        dragFrom = nil;
        app:Save();
        return;
    end
    local mx, my = imgui.GetMousePos();
    options.anchorAdjustment[1] = math.floor(dragFrom[3] + mx - dragFrom[1] + 0.5);
    options.anchorAdjustment[2] = math.floor(dragFrom[4] + my - dragFrom[2] + 0.5);
end

-- A status is removed with a right click, or in the selector with any click
local function ClickedToRemove()
    return imgui.IsItemClicked(ImGuiMouseButton_Right) or (selecting and imgui.IsItemClicked(ImGuiMouseButton_Left));
end

-- The controller's confirm in the selector removes the status its cursor is on. The press is never
-- kept from the game, which may remove it itself: its own request (0xF1) for that status, seen going
-- out within confirmWait, is enough, and buff asks only when none was. XInput's A is always heard;
-- on DirectInput the bottom face button of the make chosen (PlayStation's cross for XInput). The
-- keyboard's Enter is heard the same way, whatever Controller Navigation says, while no line of chat
-- is being typed (Enter then sends the line).
local confirmWait = 0.25;
local confirmed = nil; -- { id, at }: a status confirmed in the selector, not yet asked to be removed

local cancellable = {};
local function CanCancel(id)
    local can = cancellable[id];
    if can == nil then
        local icon = AshitaCore:GetResourceManager():GetStatusIconByIndex(id);
        can = icon ~= nil and icon.CanCancel ~= 0;
        if icon ~= nil then cancellable[id] = can; end
    end
    return can;
end

local function Confirmed(keyboard)
    local status = cursorIndex ~= nil and order[cursorIndex] or nil;
    if status == nil or not selecting or app == nil or not CanCancel(status.id) then
        return;
    end
    if not keyboard and not app.options.controller[1] then
        return;
    end
    confirmed = { id = status.id, at = os.clock() };
    if not keyboard and app.options.controllerSounds[1] then
        sound.Play('confirm');
    end
end

-- The DirectInput button (DIJOYSTATE's offset) that is the bottom face button of the make chosen
local function DirectConfirm()
    local fallback;
    for _, layout in ipairs(controller.Layouts) do
        if layout.buttons ~= nil then
            for offset, button in pairs(layout.buttons) do
                if button == controller.Button.A then
                    if layout.key == controller.GetLayout() then return offset; end
                    if layout.key == 'playstation' then fallback = offset; end
                end
            end
        end
    end
    return fallback;
end

ashita.events.register('xinput_button', 'buff_xinput', function(e)
    if e.button == controller.Button.A and e.state == 1 then Confirmed(); end
end);

ashita.events.register('dinput_button', 'buff_dinput', function(e)
    if e.state == 128 and e.button == DirectConfirm() then Confirmed(); end
end);

-- The keyboard's Enter (the numpad's too), as it goes down: not its repeats, and not while a line of chat is typed
local function Typing()
    local ok, state = pcall(function() return AshitaCore:GetChatManager():IsInputOpen(); end);
    return ok and state ~= 0;
end

ashita.events.register('key', 'buff_key', function(e)
    if e.blocked or tonumber(e.wparam) ~= 13 or not selecting then return; end
    local lparam = tonumber(e.lparam) or 0;
    if bit.band(lparam, 0x80000000) ~= 0 or bit.band(lparam, 0x40000000) ~= 0 then return; end
    if not Typing() then Confirmed(true); end
end);

-- The game's own request to remove the confirmed status
-- What lands on the player and who put it there, for Your Colour: followed while times are shown
ashita.events.register('packet_in', 'buff_packet_in', function(e)
    local options = app ~= nil and app.options or nil;
    if options ~= nil and options.showTimers[1] then
        statuses.HandlePacket(e);
    end
end);

ashita.events.register('packet_out', 'buff_packet_out', function(e)
    if confirmed == nil or e.id ~= 0xF1 or e.injected then return; end
    local data = e.data;
    if type(data) == 'string' and #data >= 6 and data:byte(5) + data:byte(6) * 256 == confirmed.id then
        confirmed = nil;
    end
end);

-- The player's statuses into current, read from the game once a frame: the count. Their times are
-- read for Show Durations, and for Sort Order's Time Left
local readThisFrame = nil;
local function ReadCurrent(options)
    if readThisFrame == nil then
        readThisFrame = statuses.Read(current, options.showTimers[1] or options.sortOrder == 'Time Left');
    end
    return readThisFrame;
end

-- Once a frame: buff asks for a confirmed status the game has not
local function FollowConfirm()
    if confirmed ~= nil and os.clock() - confirmed.at >= confirmWait then
        statuses.Cancel(confirmed.id);
        confirmed = nil;
    end
end

local cell = { 0, 0 };
local cornerA, cornerB = { 0, 0 }, { 0, 0 };
local uvA, uvB = { 0, 0 }, { 1, 1 };
local white = imgui.GetColorU32({ 1, 1, 1, 1 });
local statustimes = require('winxi.statustimes');
local fading = { 1, 1, 1, 1 }; -- an icon running out, as solid as statustimes.Blink says this moment

-- Whether a status gets a mark: a debuff Erase, a -na spell or a waltz takes off, and with Only What You
-- Can Remove one a spell the player can cast now does (winxi.cleanse). The player's own buffs have none:
-- Dispel is for a monster's
local cleanse = require('winxi.cleanse');
local function Curable(options, id)
    return options.removableMarks[1] and cleanse.Kind(id) == 'cure'
        and (not options.removableOnlyMine[1] or cleanse.Can(id)) or false;
end

-- Where the mark goes on an icon from left, top, width wide and height high: a small square in a dark
-- border, the whole of it inside the icon's top right corner. border, then the square's corners
local function MarkPlace(left, top, width, height)
    local border = math.max(1, math.floor(height * 0.04 + 0.5));
    local side = math.max(2, math.floor(height * 0.14 + 0.5));
    local inset = math.max(1, math.floor(height * 0.06 + 0.5));
    local right, high = left + width - inset, top + inset;
    return border, right - side - border, high + border, right - border, high + border + side;
end
local markA, markB = { 0, 0 }, { 0, 0 };
local MARK_DARK = { 0.06, 0.06, 0.06, 1 };
local MARK_EDGE = imgui.GetColorU32(MARK_DARK);

-- Whether a status is running out: its time shown, and no more than Low Time Warning's seconds
local function RunningOut(options, status)
    local low = options.lowTime[1];
    return options.showTimers[1] and low > 0 and status.seconds ~= nil and status.seconds <= low
        and not HidesTimer(status.id);
end
local widest, textHeight, measuredFont, measuredSize;
local labelWidths = {}; -- measured only once per label for the current font and size
local function MeasureTimers()
    local font, size = imgui.GetFont(), imgui.GetFontSize();
    if widest == nil or font ~= measuredFont or size ~= measuredSize then
        measuredFont, measuredSize = font, size;
        widest = imgui.CalcTextSize('00m');
        local _, height = imgui.CalcTextSize('0');
        textHeight = height;
        for label in pairs(labelWidths) do labelWidths[label] = nil; end
    end
end

-- winxi's highlight round the status the selector's cursor is on, as the controller draws it round
-- a window: a line, and a fainter one just outside it
local cursorGlow = { 0, 0, 0, 0 };
local cursorMin, cursorMax = { 0, 0 }, { 0, 0 };
local handUvA, handUvB = { 0, 0 }, { 0, 0 };

local function GlowColor()
    local color = controller.HighlightColor;
    cursorGlow[1], cursorGlow[2], cursorGlow[3], cursorGlow[4] = color[1], color[2], color[3], color[4] * 0.35;
    return cursorGlow;
end

-- The game's hand, as its menus point with it (the right-pointing anc_s, read from its menu DAT),
-- at the left of the status the selector's cursor is on: its fingertip, the pivot, at the icon's
-- left edge, the hand Cursor Size of the icon's height and in the middle of it. nil where the hand
-- could not be read: the highlight is drawn round the status instead.
local handLeft, handTop, handRight, handBottom = 0, 0, 0, 0;
local function HandAt(x, y, height, percent)
    local handle, frame = hand.Get();
    if handle == nil then
        return nil;
    end
    local corners, scale = frame.corners, height * percent / 100 / frame[6];
    local pivotY = y + (height - (corners[8] + corners[2]) * scale) / 2;
    handLeft, handTop = x + corners[1] * scale, pivotY + corners[2] * scale;
    handRight, handBottom = x + corners[7] * scale, pivotY + corners[8] * scale;
    return handle, frame;
end

local function DrawCursor(drawList, x, y, width, height, percent)
    local handle, frame = HandAt(x, y, height, percent);
    if handle ~= nil then
        cursorMin[1], cursorMin[2], cursorMax[1], cursorMax[2] = handLeft, handTop, handRight, handBottom;
        handUvA[1], handUvA[2], handUvB[1], handUvB[2] = frame[1], frame[2], frame[3], frame[4];
        -- over the window's edge, where it points at a row's first status
        local over = imgui.GetForegroundDrawList ~= nil and imgui.GetForegroundDrawList() or drawList;
        over:AddImage(handle, cursorMin, cursorMax, handUvA, handUvB, white);
        return;
    end
    cursorMin[1], cursorMin[2], cursorMax[1], cursorMax[2] = x - 2, y - 2, x + width + 2, y + height + 2;
    drawList:AddRect(cursorMin, cursorMax, imgui.GetColorU32(GlowColor()), 2, 0, 2);
    cursorMin[1], cursorMin[2], cursorMax[1], cursorMax[2] = x, y, x + width, y + height;
    drawList:AddRect(cursorMin, cursorMax, imgui.GetColorU32(controller.HighlightColor), 0, 0, 2);
end

-- A label's width in the font in use: measured once each, for as long as the font stays the same
local function LabelWidth(label)
    local width = labelWidths[label];
    if width == nil then
        width = imgui.CalcTextSize(label);
        labelWidths[label] = width;
    end
    return width;
end

local fullSpan = false; -- whether the bar being drawn is anchored: as wide as a full row, for Grow From
-- the window's cells as it last drew them, in imgui's pixels, for the selector to find the one under
-- the mouse: each one's corner, and their size
local windowCellX, windowCellY, windowCell, windowCells = {}, {}, { 0, 0 }, 0;

local function DrawStatusesContent(options)
    local height = options.iconSize[1];
    local width = math.floor(height * icons.OwnAspect + 0.5);
    local showTimers = options.showTimers[1];
    local useOwn = theme.Get().StatusIcons;
    local perRow = math.max(1, options.perRow[1]);
    if showTimers then MeasureTimers(); end

    -- a status has one item, as wide as its icon or its time, whichever is wider
    cell[1] = showTimers and math.max(width, widest) or width;
    cell[2] = showTimers and height + timerGap + textHeight or height;

    local drawList = imgui.GetWindowDrawList();
    local textColor = theme.Get().TextColor;
    local sample = shownStatuses ~= current; -- the sample's icons do nothing as they are pointed at or clicked
    local align = GrowAlign(options);
    local span = RowWidth(fullSpan and perRow or widestRow, cell[1]);
    local left = imgui.GetCursorPosX();
    windowCells, windowCell[1], windowCell[2] = sample and 0 or #order, cell[1], cell[2];
    for index, status in ipairs(order) do
        local column = cellOf[index] % perRow;
        if index > 1 and column ~= 0 then
            imgui.SameLine(0, gap);
        elseif align ~= 0 then
            imgui.SetCursorPosX(left + RowShift(math.floor(cellOf[index] / perRow), cell[1], span, align));
        end

        local x, y = imgui.GetCursorScreenPos();
        windowCellX[index], windowCellY[index] = x, y;
        imgui.Dummy(cell);
        if not sample and imgui.IsItemHovered() then
            StartDrag(options);
            local canCancel = Tooltip(status.id);
            if canCancel and ClickedToRemove() then
                statuses.Cancel(status.id);
            end
        end
        if index == cursorIndex then
            DrawCursor(drawList, x + (cell[1] - width) / 2, y, width, height, options.cursorSize[1]);
        end

        local handle, own = icons.Get(status.id, useOwn);
        if handle ~= nil then
            local left = x + (cell[1] - width) / 2;
            if own then
                cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, y, left + width, y + height;
                uvA[1], uvB[1] = icons.OwnLeft, icons.OwnRight;
            else
                -- the game's icons are square: as wide as the others, in the middle of their height
                local top = y + (height - width) / 2;
                cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, top, left + width, top + width;
                uvA[1], uvB[1] = 0, 1;
            end
            local tint = white;
            if RunningOut(options, status) then
                fading[4] = statustimes.Blink();
                tint = imgui.GetColorU32(fading);
            end
            drawList:AddImage(handle, cornerA, cornerB, uvA, uvB, tint);
            if Curable(options, status.id) then
                local border, x0, y0, x1, y1 = MarkPlace(cornerA[1], cornerA[2], cornerB[1] - cornerA[1], cornerB[2] - cornerA[2]);
                markA[1], markA[2], markB[1], markB[2] = x0 - border, y0 - border, x1 + border, y1 + border;
                drawList:AddRectFilled(markA, markB, MARK_EDGE);
                markA[1], markA[2], markB[1], markB[2] = x0, y0, x1, y1;
                drawList:AddRectFilled(markA, markB, imgui.GetColorU32(options.cureMarkColor));
            end
        end

        if showTimers and status.seconds ~= nil and not HidesTimer(status.id) then
            local label = Label(status.seconds);
            text.Draw(drawList, x + (cell[1] - LabelWidth(label)) / 2, y + height + timerGap,
                status.mine and options.mineColor or textColor, label);
        end
    end
end

-- One push per bar, not per timer. The existing measurement cache follows the active font.
local function DrawStatuses(options)
    local face = fonts.Get(options.fontFile);
    local size = options.fontSize[1];
    if face == nil and size <= 0 then return DrawStatusesContent(options); end
    imgui.PushFont(face, size > 0 and size or imgui.GetFontSize());
    local ok, err = pcall(DrawStatusesContent, options);
    imgui.PopFont();
    if not ok then error(err, 0); end
end

-- The bar as the uihook plugin draws it, in the game's icons' place: laid out as the window lays
-- it out, in imgui's pixels, and handed over in the game's. The times are in the same font as the
-- window's, a rectangle of imgui's font texture for each letter, with the same dark edge.
local rowGap = 4; -- between one row and the next, as the anchored window has it
local anchoredName, hoverName = windowName .. '.anchored', windowName .. '.hooked';

local function Byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5);
end

-- A colour of imgui's, { r, g, b, a } from 0 to 1, as 0xAARRGGBB, faded by alpha
local function ARGB(color, alpha)
    return Byte((color[4] or 1) * alpha) * 0x1000000 + Byte(color[1]) * 0x10000 + Byte(color[2]) * 0x100 + Byte(color[3]);
end

-- The letters of the font in use, by byte, copied out of imgui once each: each field of imgui's is a
-- call into it, and a bar's times read thousands a frame. Where a letter is in the font's texture
-- moves when imgui makes the texture again, so one letter is looked at each frame, and when it has
-- moved, or the font, its size or its texture is another, the letters are looked up afresh.
-- glyphsMade goes up each time, for whoever keeps something made from them.
local PROBE = 48; -- '0', which every time has
local glyphs, glyphsMade = {}, 0;
local glyphFont, glyphSize, glyphTexture = nil, nil, nil;
local probe = { 0, 0, 0, 0 };

local function CheckGlyphs(baked, texture)
    local font, size = imgui.GetFont(), imgui.GetFontSize();
    local found = baked:FindGlyph(PROBE);
    local u0, v0, u1, v1 = 0, 0, 0, 0;
    if found ~= nil then u0, v0, u1, v1 = found.U0, found.V0, found.U1, found.V1; end
    if font ~= glyphFont or size ~= glyphSize or texture ~= glyphTexture
        or u0 ~= probe[1] or v0 ~= probe[2] or u1 ~= probe[3] or v1 ~= probe[4] then
        glyphFont, glyphSize, glyphTexture = font, size, texture;
        probe[1], probe[2], probe[3], probe[4] = u0, v0, u1, v1;
        for byte in pairs(glyphs) do glyphs[byte] = nil; end
        glyphsMade = glyphsMade + 1;
    end
end

-- { x0, y0, x1, y1, u0, v0, u1, v1, advance, visible }, or nil where the font has no such letter
local function Glyph(baked, byte)
    local glyph = glyphs[byte];
    if glyph == nil then
        local found = baked:FindGlyph(byte);
        glyph = found ~= nil and { found.X0, found.Y0, found.X1, found.Y1, found.U0, found.V0, found.U1, found.V1,
            found.AdvanceX, found.Visible ~= 0 and found.Visible ~= false } or false;
        glyphs[byte] = glyph;
    end
    return glyph or nil;
end

local opaque = { 1, 1, 1, 1 };

-- The words at pen, top, in imgui's pixels: first the dark edge, the words again towards each corner,
-- then the words
local function WriteWords(baked, words, pen, top, sx, sy, color, edge, slot)
    for pass = 1, 5 do
        local dx, dy, tint = 0, 0, color;
        if pass <= 4 then
            dx, dy, tint = (pass % 2 == 1) and -1 or 1, (pass <= 2) and -1 or 1, edge;
        end
        local at = pen + dx;
        for index = 1, #words do
            local glyph = Glyph(baked, words:byte(index));
            if glyph ~= nil then
                if glyph[10] then
                    hook.Quad((at + glyph[1]) * sx, (top + dy + glyph[2]) * sy, (at + glyph[3]) * sx, (top + dy + glyph[4]) * sy,
                        glyph[5], glyph[6], glyph[7], glyph[8], tint, slot);
                end
                at = at + glyph[9];
            end
        end
    end
end

-- A frame of colour alone round x0, y0 to x1, y1, thickness wide, inside it; in imgui's pixels
local function SolidFrame(x0, y0, x1, y1, thickness, color, sx, sy)
    local solid = hook.Solid;
    hook.Quad(x0 * sx, y0 * sy, x1 * sx, (y0 + thickness) * sy, 0, 0, 0, 0, color, solid);
    hook.Quad(x0 * sx, (y1 - thickness) * sy, x1 * sx, y1 * sy, 0, 0, 0, 0, color, solid);
    hook.Quad(x0 * sx, (y0 + thickness) * sy, (x0 + thickness) * sx, (y1 - thickness) * sy, 0, 0, 0, 0, color, solid);
    hook.Quad((x1 - thickness) * sx, (y0 + thickness) * sy, x1 * sx, (y1 - thickness) * sy, 0, 0, 0, 0, color, solid);
end

-- Where the bar's cells are, this frame, for the mouse: in imgui's pixels from the bar's corner
local layout = { width = 0, height = 0, perRow = 1, align = 0 };

-- Everything the bar handed over is made from, in order, this frame and the last that wrote it. The
-- bar changes as a time does, about once a second: a frame whose are the same as the last's hands
-- over what is there again, and writes nothing.
local made, last = {}, {};
-- each status's icon (the texture, its place on it or nil for the whole, whether it is the set's
-- shape) and its time as written (or false): once a frame
local handles, places, owns, labels, lows, curables = {}, {}, {}, {}, {}, {};

-- A status's icon for the plugin: from winxi's sheet of every icon where it is on it already (the
-- set's with the game's for the rest, or the game's alone with Custom Icons off), so that the bar is
-- drawn from a texture or two; from its own until then, as the sheet is filled a few a frame.
local function BarIcon(id, useOwn, sheet)
    if sheet ~= nil then
        local place, own;
        if useOwn then
            place, own = icons.MixedPlace(id);
        else
            place, own = icons.GameSheetPlace(id), false;
        end
        if place ~= nil then
            return sheet, place, own;
        end
    end
    local handle, own = icons.Get(id, useOwn);
    return handle, nil, own;
end
local madeCount, lastCount = 0, -1;

local function Note(value)
    madeCount = madeCount + 1;
    made[madeCount] = value;
end

local function Unchanged()
    if madeCount ~= lastCount then
        return false;
    end
    for index = 1, madeCount do
        if made[index] ~= last[index] then
            return false;
        end
    end
    return true;
end

-- An empty bar, for the game's icons to stay away while the bar is not shown: written once, then
-- handed over again as it was. It leaves nothing for WriteHooked to compare with.
local emptyHanded = false;

local function HandEmpty(found)
    if emptyHanded and hook.Holds(found) then
        hook.Keep(found);
        return;
    end
    hook.Begin(found);
    hook.Finish();
    emptyHanded, lastCount = true, -1;
end

local function WriteHooked(options, found, alpha)
    local height = options.iconSize[1];
    local width = math.floor(height * icons.OwnAspect + 0.5);
    local showTimers = options.showTimers[1];
    local useOwn = theme.Get().StatusIcons;
    local perRow = math.max(1, options.perRow[1]);
    if showTimers then MeasureTimers(); end
    local cellWidth = showTimers and math.max(width, widest) or width;
    local cellHeight = showTimers and height + timerGap + textHeight or height;
    local align = GrowAlign(options);
    layout.width, layout.height, layout.perRow, layout.align = cellWidth, cellHeight, perRow, align;

    local sx, sy = hook.Scale(found);
    local nudgeX, nudgeY = options.anchorAdjustment[1], options.anchorAdjustment[2];
    local iconColor = ARGB(opaque, alpha);
    local textColor = ARGB(theme.Get().TextColor, alpha);
    local mineColor = ARGB(options.mineColor, alpha);
    -- an icon running out fades out and in: as solid as this moment's blink, of the bar's own fade
    local fadedColor = ARGB(opaque, alpha * statustimes.Blink());
    local marking = options.removableMarks[1];
    local markColor = marking and ARGB(options.cureMarkColor, alpha) or 0;
    local markEdge = marking and ARGB(MARK_DARK, alpha) or 0;
    local edgeColor = ARGB(text.EdgeColor(), alpha);

    local baked, texture = nil, nil;
    if showTimers then
        baked = imgui.GetFontBaked();
        -- the plugin is given the mark, and reads imgui's font texture itself: which texture it is
        -- (imgui's unique id) is what says the letters may have moved
        local which;
        texture, which = fonts.Texture();
        if texture == nil then which = nil; end
        if baked ~= nil then CheckGlyphs(baked, which); end
    end

    madeCount = 0;
    Note(cellWidth); Note(cellHeight); Note(perRow); Note(width); Note(height); Note(useOwn);
    Note(sx); Note(sy); Note(nudgeX); Note(nudgeY); Note(iconColor); Note(textColor); Note(mineColor); Note(edgeColor);
    Note(cursorIndex or 0); Note(texture or 0); Note(glyphsMade); Note(baked ~= nil); Note(align);
    -- the hand's frame, as it moves: written afresh with each, while the selector is open
    local handle, handFrame = nil, nil;
    if cursorIndex ~= nil then
        handle, handFrame = hand.Get();
    end
    Note(handFrame or false); Note(options.cursorSize[1]);
    local sheet = useOwn and icons.MixedSheet() or icons.GameSheet();
    for index, status in ipairs(order) do
        Note(status.id); Note(cellOf[index]);
        local handle, place, own = BarIcon(status.id, useOwn, sheet);
        handles[index], places[index], owns[index] = handle, place, own;
        Note(handle or 0); Note(place or false); Note(own);
        local label = status.seconds ~= nil and showTimers and not HidesTimer(status.id) and Label(status.seconds) or false;
        labels[index] = label;
        lows[index] = RunningOut(options, status) and true or false;
        curables[index] = marking and Curable(options, status.id) and true or false;
        if marking then Note(curables[index] and markColor or false); end
        Note(label); Note(status.mine == true); Note(lows[index] and fadedColor or false);
    end
    if Unchanged() then
        return false;
    end
    made, last = last, made;
    lastCount, emptyHanded = madeCount, false;

    local fontSlot = hook.Texture(texture);
    local count, span = #order, RowWidth(perRow, cellWidth);
    for index, status in ipairs(order) do
        local row = math.floor(cellOf[index] / perRow);
        local x = nudgeX + RowShift(row, cellWidth, span, align) + (cellOf[index] % perRow) * (cellWidth + gap);
        local y = nudgeY + row * (cellHeight + rowGap);

        local left = x + (cellWidth - width) / 2;
        if index == cursorIndex and handle == nil then
            SolidFrame(left - 4, y - 4, left + width + 4, y + height + 4, 2, ARGB(GlowColor(), alpha), sx, sy);
            SolidFrame(left - 2, y - 2, left + width + 2, y + height + 2, 2, ARGB(controller.HighlightColor, alpha), sx, sy);
        end

        local slot = hook.Texture(handles[index]);
        if slot ~= nil then
            local place, own = places[index], owns[index];
            local u0, v0, u1, v1 = 0, 0, 1, 1;
            if place ~= nil then
                u0, v0, u1, v1 = place[1], place[2], place[3], place[4];
            elseif own then
                u0, u1 = icons.OwnLeft, icons.OwnRight;
            end
            -- the game's icons are square: as wide as the others, in the middle of their height
            local top = own and y or y + (height - width) / 2;
            local bottom = own and y + height or top + width;
            hook.Quad(left * sx, top * sy, (left + width) * sx, bottom * sy, u0, v0, u1, v1, lows[index] and fadedColor or iconColor, slot);
            if curables[index] then
                local border, x0, y0, x1, y1 = MarkPlace(left, top, width, bottom - top);
                hook.Quad((x0 - border) * sx, (y0 - border) * sy, (x1 + border) * sx, (y1 + border) * sy, 0, 0, 0, 0, markEdge, hook.Solid);
                hook.Quad(x0 * sx, y0 * sy, x1 * sx, y1 * sy, 0, 0, 0, 0, markColor, hook.Solid);
            end
        end

        local label = labels[index];
        if baked ~= nil and fontSlot ~= nil and label then
            local pen = math.floor(x + (cellWidth - LabelWidth(label)) / 2);
            WriteWords(baked, label, pen, y + height + timerGap, sx, sy,
                status.mine and mineColor or textColor, edgeColor, fontSlot);
        end
    end
    -- the hand over the icons, at the left of the cursor's status, over the one before it
    if handle ~= nil and cursorIndex <= count then
        local index = cursorIndex;
        local row = math.floor(cellOf[index] / perRow);
        local x = nudgeX + RowShift(row, cellWidth, span, align) + (cellOf[index] % perRow) * (cellWidth + gap);
        local y = nudgeY + row * (cellHeight + rowGap);
        HandAt(x + (cellWidth - width) / 2, y, height, options.cursorSize[1]);
        hook.Quad(handLeft * sx, handTop * sy, handRight * sx, handBottom * sy,
            handFrame[1], handFrame[2], handFrame[3], handFrame[4], iconColor, hook.Texture(handle));
    end
    return true;
end

-- The rows of the bar handed over, from its first icon's corner: their left, top, right and bottom
local function BarBounds(left, top, cellWidth, cellHeight, span, align)
    local rows = rowCount;
    local x0, x1 = math.huge, -math.huge;
    for row = 0, rows - 1 do
        local rowLeft = left + RowShift(row, cellWidth, span, align);
        x0 = math.min(x0, rowLeft);
        x1 = math.max(x1, rowLeft + RowWidth(rowLength[row], cellWidth));
    end
    return x0, top, x1, top + rows * cellHeight + (rows - 1) * rowGap;
end

-- The status shown under mx, my on the bar handed over, from its first icon's corner at left, top: its
-- place in order and its cell's corner, or nil
local function HookedCell(left, top, mx, my)
    local perRow = layout.perRow;
    local span = RowWidth(perRow, layout.width);
    local row = math.floor((my - top) / (layout.height + rowGap));
    if my < top or row >= rowCount then
        return nil;
    end
    local rowLeft = left + RowShift(row, layout.width, span, layout.align);
    local column = math.floor((mx - rowLeft) / (layout.width + gap));
    if mx < rowLeft or column >= rowLength[row] then
        return nil;
    end
    local cx, cy = rowLeft + column * (layout.width + gap), top + row * (layout.height + rowGap);
    if mx <= cx + layout.width and my <= cy + layout.height then
        return rowFirst[row] + column, cx, cy;
    end
    return nil;
end

CellUnder = function(options, found, hooked, mx, my)
    if hooked then
        local left, top = hook.Origin(found);
        if left == nil then
            return nil;
        end
        return (HookedCell(left + options.anchorAdjustment[1], top + options.anchorAdjustment[2], mx, my));
    end
    for index = 1, math.min(windowCells, #order) do
        local x, y = windowCellX[index], windowCellY[index];
        if mx >= x and my >= y and mx < x + windowCell[1] and my < y + windowCell[2] then
            return index;
        end
    end
    return nil;
end

-- Under the mouse, a status's description, and a right click to remove it: while the game has drawn
-- the bar and no menu of the game's is open, as one may be over it. An invisible window over the
-- cell the mouse is on takes the click, so that the game does not. Between the icons an invisible
-- window over the whole bar takes it instead: anywhere on the bar starts a drag.
local hoverCell = { 0, 0 };
local hoverPos = { 0, 0 };
local noPadding = { 0, 0 };
local hoverFlags = nil;

local function Interact(options, found)
    local left, top = hook.Origin(found);
    if left == nil or #current == 0 then
        return;
    end
    left, top = left + options.anchorAdjustment[1], top + options.anchorAdjustment[2];
    local mx, my = imgui.GetMousePos();
    local span = RowWidth(layout.perRow, layout.width);
    local x0, y0, x1, y1 = BarBounds(left, top, layout.width, layout.height, span, layout.align);
    if mx < x0 or mx >= x1 or my < y0 or my >= y1 or not hook.Drawn(found) or anchoring.MenuOpen() ~= nil then
        return;
    end

    -- the status under the mouse, if it is on one
    local status, x, y = nil, x0, y0;
    local index, cx, cy = HookedCell(left, top, mx, my);
    if index ~= nil and order[index] ~= nil then
        status, x, y = order[index], cx, cy;
    end

    hoverFlags = hoverFlags or bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoBackground,
        ImGuiWindowFlags_NoMove, ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoFocusOnAppearing,
        ImGuiWindowFlags_NoNav or 0);
    hoverPos[1], hoverPos[2] = x, y;
    if status ~= nil then
        hoverCell[1], hoverCell[2] = layout.width, layout.height;
    else
        hoverCell[1], hoverCell[2] = x1 - x0, y1 - y0;
    end
    imgui.SetNextWindowPos(hoverPos, ImGuiCond_Always);
    imgui.PushStyleVar(ImGuiStyleVar_WindowPadding, noPadding);
    imgui.PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0);
    if imgui.Begin(hoverName, nil, hoverFlags) then
        imgui.Dummy(hoverCell);
        if imgui.IsItemHovered() then
            StartDrag(options);
            if status ~= nil then
                local canCancel = Tooltip(status.id);
                if canCancel and ClickedToRemove() then
                    statuses.Cancel(status.id);
                end
            end
        end
    end
    imgui.End();
    imgui.PopStyleVar(2);
end

local function DrawHooked(options, found)
    local wanted = options.isVisible[1];
    local alpha = wanted and 1 or 0;
    if options.fadeInOut[1] then alpha = fade.Presence(anchoredName, wanted); end
    if alpha <= 0.01 or ReadCurrent(options) == 0 then
        HandEmpty(found);
        return;
    end
    Prepare(options, found, true);

    -- the window's font: the theme's, then the one chosen for the bar
    local pushedTheme = fonts.Push();
    local face, size = fonts.Get(options.fontFile), options.fontSize[1];
    local pushedOwn = face ~= nil or size > 0;
    if pushedOwn then imgui.PushFont(face, size > 0 and size or imgui.GetFontSize()); end
    -- a plugin loaded again since has nothing of the last bar
    if not hook.Holds(found) then
        lastCount = -1;
    end
    hook.Begin(found);
    local ok, written = pcall(WriteHooked, options, found, alpha);
    local err = written;
    if ok and not written then
        hook.Keep(found);
    else
        hook.Finish();
        if not ok then lastCount = -1; end
    end
    if ok and wanted then ok, err = pcall(Interact, options, found); end
    if pushedOwn then imgui.PopFont(); end
    fonts.Pop(pushedTheme);
    if not ok then error(err, 0); end
end

local hideFailed = false; -- said once, if the game's icons cannot be switched off
local hiddenRow, hiddenOther = nil, nil; -- as the game's icons were last set

-- The game's row of icons is hidden by changing its code, unless the plugin is drawing the bar in
-- its place; the rest of its status icons as the setting says. Set again only when that changes.
local function UpdateGameIcons(options, hooked)
    local hide = options.hideGameIcons[1];
    local row = hide and not hooked;
    if row == hiddenRow and hide == hiddenOther then
        return;
    end
    hiddenRow, hiddenOther = row, hide;
    if not native.Set(row, hide) and not hideFailed then
        hideFailed = true;
        print(('\30\81[%s]\30\01 %s'):format(addon.name, 'The game\'s own status icons could not be hidden: another addon may have hidden them already.'));
    end
end

local function ApplyGameIcons(options)
    -- Restore map hiding once, including settings migrated by the previous version.
    -- Subsequent manual changes to the shared hiding rules remain respected.
    if not options.anchoredInventoryHideUpdated then
        options.hide.UnderMap = true;
        options.anchoredInventoryHideUpdated = true;
    end
    hiddenRow, hiddenOther = nil, nil;
end

-- A position as two sliders, X and Y, across the screen: from 0, or from as far the other way for a
-- nudge. Returns whether either was changed.
local sliderIds = {};
local sliderBox = { 0 };
local nudgeSpec = { format = '%d px', parent = true };

local function AxisSlider(values, axis, label, id, low, high, sentence, spec)
    sliderBox[1] = values[axis];
    local changed = widgets.Slider(label, sentence, sliderBox, low, high, id, spec);
    if changed then values[axis] = sliderBox[1]; end
    return changed;
end

local function PositionSliders(values, label, id, signed, sentenceX, sentenceY, spec)
    local display = imgui.GetIO().DisplaySize;
    local width = math.floor(display.x or display[1] or 1920);
    local height = math.floor(display.y or display[2] or 1080);
    local ids = sliderIds[id];
    if ids == nil then
        ids = { label .. ' X', label .. ' Y', id .. 'X', id .. 'Y' };
        sliderIds[id] = ids;
    end
    local changedX = AxisSlider(values, 1, ids[1], ids[3], signed and -width or 0, width, sentenceX, spec);
    local changedY = AxisSlider(values, 2, ids[2], ids[4], signed and -height or 0, height, sentenceY, spec);
    return changedX or changedY;
end

local controllerTip = 'In the game\'s buff selector, confirm (A, or the bottom face button) removes the status its cursor is on, as a click does. Needs the uihook plugin, which says which one that is.\nThe press still reaches the game: winbuff asks for the status to be removed only when the game has not, a moment later.\nAn XInput controller\'s A is always heard; Controller Type picks the DirectInput make (PlayStation where XInput is in use).';

local lockSpec = { description = 'Keeps the bar where it is. Off, drag it with the mouse to move it.' };
local fontSpec = { description = 'The font for the times and the status tooltips. Theme Font follows the Winxi Theme.' };
local sizeSpec = { description = 'How big the times and tooltips are. Theme Size follows the Winxi Theme.' };
local mineSpec = {}; -- greyed while Show Time Left is off
local lowSpec = { format = '%d s' }; -- the same, in seconds
local markSpec = {};                 -- greyed while Removable Marks is off
local experimentalSpec = { experimental = true };

local function DrawSettings(options)
    if widgets.Header('Window', true) then
        widgets.Check('Visible', 'Shows the bar while you are under a status.', options.isVisible, '##buff.visible');
        widgets.Check('Anchor To Default Location', 'Puts the bar where the game default status icons are.', options.anchorToDefault, '##buff.anchorToDefault');
        if options.anchorToDefault[1] then
            local problem = hook.Problem();
            if problem ~= nil then
                widgets.Note(problem);
            end
            PositionSliders(options.anchorAdjustment, 'Anchor Adjustment', '##buff.anchorAdjustment', true,
                'How far the bar is moved sideways from the game default icons. Dragging the bar sets it too.',
                'How far the bar is moved up or down from them.', nudgeSpec);
        else
            if PositionSliders(options.pos, 'Position', '##buff.position', false,
                'How far the bar\'s corner is from the left of the screen. Dragging the bar sets it too.',
                'How far the bar\'s corner is from the top of the screen.', widgets.Pixels) then
                imgui.SetWindowPos(windowName, options.pos);
                anchor.Reset(windowName);
            end
        end
        widgets.Lock(options.lockPosition, '##buff.lockPosition', lockSpec);
        widgets.Check('Show Backdrop', 'A background and border behind the bar. Off, the icons sit straight over the game.', options.showBackdrop, '##buff.showBackdrop');
        if widgets.Check('Hide Game Default Icons', 'Hides the game default status icons, since this bar stands in for them.', options.hideGameIcons, '##buff.hideGameIcons') then
            hideFailed = false;
            ApplyGameIcons(options);
        end
    end

    if widgets.Header('Icons') then
        widgets.Slider('Icon Size', 'How tall each icon is. At 32 or 64 they are at their sharpest.', options.iconSize, 16, 96, '##buff.iconSize', widgets.Pixels);
        widgets.Slider('Cursor Size', 'How big the game default pointing hand is in the buff selector, compared with an icon.', options.cursorSize, 25, 100, '##buff.cursorSize', widgets.Percent);
        widgets.Slider('Icons Per Row', 'How many icons sit in a row before a new row starts.', options.perRow, 1, 32, '##buff.perRow');
        local chosen = widgets.Dropdown('Grow From', 'Which way a row fills as statuses come and go.', growModes, options.growFrom, '##buff.growFrom');
        if chosen ~= nil then
            options.growFrom = chosen;
        end
        local sort = widgets.Dropdown('Sort Order', 'The order the icons are shown in: the game default, the shortest time left first, or debuffs first.',
            sortModes, options.sortOrder, '##buff.sortOrder', experimentalSpec);
        if sort ~= nil then
            options.sortOrder = sort;
        end
        widgets.Check('Separate Debuffs', 'Puts your debuffs on rows of their own, apart from your other statuses.',
            options.separateDebuffs, '##buff.separateDebuffs', experimentalSpec);
        if Sorted(options) then
            local found = hook.Block();
            if found ~= nil and not hook.Follows(found) then
                widgets.Note('The buff selector shows the game default order while it is open: the uihook plugin loaded is too old for its cursor to follow this order. Install uihook 1.77 or newer.');
            end
        end
    end

    -- the rows that wait for Show Durations and for Removable Marks, whichever sections are open
    mineSpec.parent, lowSpec.parent, markSpec.parent = options.showTimers, options.showTimers, options.removableMarks;
    if widgets.Header('Durations') then
        widgets.Check('Show Durations', 'Writes the time left under each icon.', options.showTimers, '##buff.showTimers');
        widgets.Color('Your Colour', 'The colour of times on statuses you cast, so you can see when someone else\'s replaces yours.',
            options.mineColor, '##buff.mineColor', mineSpec);
        widgets.Slider('Low Time Warning', 'Below this many seconds left, the icon fades in and out. At 0 there is no warning.',
            options.lowTime, 0, 60, '##buff.lowTime', lowSpec);
        widgets.FontFile(options, 'fontFile', '##buff.fontFile', fontSpec);
        widgets.FontSize(options, 'fontSize', '##buff.fontSize', sizeSpec);
    end

    if widgets.Header('Removable Marks') then
        widgets.Check('Removable Marks', 'Marks your debuffs that Erase, a -na spell or a waltz removes.', options.removableMarks, '##buff.removableMarks');
        widgets.Check('Only What You Can Remove', 'Marks only what a spell you know and can cast at your level now takes off, level sync included.',
            options.removableOnlyMine, '##buff.removableOnlyMine', markSpec);
        widgets.Color('Curable Mark Colour', 'The colour of the mark.', options.cureMarkColor, '##buff.cureMarkColor', markSpec);
    end

    if widgets.Header('Controller') then
        shell.ControllerSettings(options, controllerTip);
        if options.controllerType ~= controller.GetChoice() then controller.SetLayout(options.controllerType); end
    end
end

app = shell.New({
    defaults = defaults,
    window = windowName,
    configTitle = 'winbuff Settings',
    command = '/winbuff',
    aliases = { '/buff' },
    formerName = 'buff',
    help = 'Use /winbuff to open the settings; Visible, under Window, shows or hides the bar. /winbuff help lists the commands.',
    bareOpensConfig = true,
    menuOnlyCommands = true,
    commands = {
        help = function()
            app:Say('Commands (/buff works as /winbuff):');
            app:Say('/winbuff - opens or closes the settings.');
            app:Say('/winbuff help - lists these commands.');
        end,
    },
    drawSettings = DrawSettings,
    onSettings = function(options)
        -- the kind of controller whose confirm button is heard, set as the settings load
        controller.SetLayout(options.controllerType);
        ApplyGameIcons(options);
    end,
});

ashita.events.register('unload', 'buff_unload', function()
    native.Set(false, false);
end);

local windowExtra = {}; -- for the dragged window: whether it is locked
local clear = { 0, 0, 0, 0 }; -- the dragged window's backdrop and border with Show Backdrop off

ashita.events.register('d3d_present', 'buff_present', function()
    local options = app.options;
    -- With the plugin, the game's icons are its to stand in for: anchored, it draws the bar in their
    -- place; dragged elsewhere with them hidden, it draws nothing there, and the game's hand with them
    local found = hook.Block();
    local anchored = options.anchorToDefault[1];
    if found ~= nil and not anchored and not options.hideGameIcons[1] then
        found = nil;
    end
    UpdateGameIcons(options, found ~= nil);
    FollowConfirm();
    -- the statuses read once a frame, while the bar is in use, drawn or hidden: what is new on the player
    -- is seen to begin when it does, for Your Colour
    readThisFrame = nil;
    if options.showTimers[1] and (options.isVisible[1] or options.fadeInOut[1]) and GetPlayerEntity() ~= nil then
        ReadCurrent(options);
    end
    selecting, cursorIndex = false, nil;
    shownStatuses = current;
    local canDraw = app:BeginFrame();
    -- Organizing shows the window you drag whatever the hiding rules say; the anchored bar, whose place
    -- is the game's, is not organized and keeps to them
    local organizing = organize.IsActive();
    if canDraw and organizing and anchored and game.IsHidden(options.hide) then
        canDraw = false;
    end
    if not canDraw then
        -- an empty bar: the game's icons stay away while the bar is hidden
        if found ~= nil then
            HandEmpty(found);
        end
        return;
    end
    FollowDrag(options);
    if found ~= nil and anchored then
        DrawHooked(options, found);
        return;
    end
    if found ~= nil then
        HandEmpty(found);
    end
    if organizing and not anchored then
        -- the window you drag, with the sample, whatever its switch and with no status on you
        shownStatuses = sampleStatuses;
        Arrange(sampleStatuses, options, true);
    else
        -- the window is there only while there is a status to show
        if not options.isVisible[1] and not options.fadeInOut[1] then return; end
        if ReadCurrent(options) == 0 then
            return;
        end
        Prepare(options, found, false);
    end
    fullSpan = anchored;
    if anchored then
        anchoring.Draw(anchoredName, options, DrawStatuses);
    else
        windowExtra.locked = options.lockPosition[1] or nil;
        local look = app.windowStyle;
        if options.showBackdrop[1] then
            look.background, look.border, look.shadow = nil, nil, nil;
        else
            look.background, look.border, look.shadow = clear, clear, false;
        end
        look.growFrom = growCorners[options.growFrom];
        app:Window(options.isVisible, DrawStatuses, windowExtra);
    end
end);
