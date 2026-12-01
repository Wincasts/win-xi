-- The ships' and airships' timetable, as the Phoenix server runs them (src/map/transports/ship_handler.cpp;
-- the runs in transports.lua, built by tools/build_transports.py from data/zones/<name>/zone.yaml), for the
-- tooltip over the panel's zone name: the next few to leave, of the lines the player wants to see.
--
-- Every run is a cycle of `every` seconds from its `offset`, the seconds into it being (raw - offset) mod
-- every, raw the client's raw game time (the Earth seconds since the Vana'diel epoch, which is the server's
-- Vana'diel timestamp). The door opens at `boards` seconds into the cycle and shuts at `leaves`; the riders
-- are put ashore at `disembark` seconds into it, so the crossing takes (disembark - leaves) mod every.
--
--   schedule.Lines()                    every line, in order: { key, group (its label), from, to }, for the
--                                       settings' whitelist; nil without the tables
--   schedule.Count                      how many ships are shown: 4
--   schedule.Range                      how far a port may be, in zone lines on foot, to count as near: 3
--   schedule.Into(run, raw)             seconds into the run's cycle
--   schedule.Status(run, raw)           boarding (the door open now), boardsIn, leavesIn, trip (seconds),
--                                       carrying (riders at sea or in the air), ashoreIn
--   schedule.Clock(raw)                 the Vana'diel time of a raw timestamp: '8:00'
--   schedule.Span(seconds)              Earth time to come: '4:25', '1:02:14' past an hour
--   schedule.Local                      the groups that lose a tie to the others: barge, manaclipper
--   schedule.Nearest(zone)              the ports nearest the zone on foot, if within Range: a set of the
--                                       zones they board in and the zone lines to them (0 for the zone's
--                                       own); nil out of range, for a zone the tables' near has not, or
--                                       for tables without one
--   schedule.Build(zone, raw, shown)    the timetable from the zone the player is in and the sample's raw
--                                       time, of the lines shown (a map of line key to true or false, or
--                                       to { true } or { false } as the settings hold them; nil for every
--                                       line): nil without the tables or a timestamp; otherwise
--                                         title     'Ships and airships'
--                                         nearest   with a near port that has a line shown: 'Nearest:
--                                                   Windurst' (where its runs leave from; several joined
--                                                   with commas, for ports alike near), 'Here: Windurst'
--                                                   in the port's own zone; otherwise nil
--                                         near      the same as a pair for the tooltip: { { 'Nearest',
--                                                   'Windurst' } } or { { 'Here', 'Windurst' } }
--                                         hops      the zone lines to the nearest port, with nearest
--                                         aboard    lines for a player on a crossing ('Bound for Jeuno: ashore
--                                                   in 2:14'), or nil
--                                         columns   the headings: From, To, Boarding, Leaves, At, Trip Time
--                                         rows      each { cells = { ... }, here = bool, key }: a line's two
--                                                   runs (the barge from the central landing by day and by
--                                                   night) count once, the nearer. With a near port: every
--                                                   shown line leaving from it, soonest first, here, then the
--                                                   soonest of the rest, max(2, Count - those) of them.
--                                                   Otherwise the next Count to leave, soonest first, here
--                                                   marking the rows that board in the player's zone
--                                         here      whether any row is marked
--                                         empty     what to say where no line is shown, or nil
--   schedule.Draw(imgui, data, style)   draws it, inside a tooltip: the title as a section heading (in
--                                       style.dim, under a line when style.section), the nearest port as a
--                                       dim label and its value, the aboard lines, the headings in
--                                       style.dim, the rows in columns, the marked rows over style.highlight
local tips = require('winxi.infopanel.tips')
local M = {}

M.SecondsPerDay = 3456 -- Earth seconds in a Vana'diel day
M.Columns = { 'From', 'To', 'Boarding', 'Leaves', 'At', 'Trip Time' }
M.Title = 'Ships and airships'
M.Count = 4
M.Range = 3 -- zone lines on foot
M.Empty = 'No lines are shown: tick some in the Timetable tab of the Info Panel settings.'

local data = nil
require('winxi.gamedata').OnChange(function () data = nil end) -- another server's data chosen
local function Data()
    if data == nil then
        local found = require('winxi.gamedata').Read('transports', 'index') -- the chosen server's transports set
        data = type(found) == 'table' and type(found.runs) == 'table' and found or false
    end
    return data or nil
end

-- For the checks: tables in place of the generated ones (nil for the generated ones again)
function M.Use(tables) data = tables end

function M.Lines()
    local tables = Data()
    if not tables or type(tables.lines) ~= 'table' then return nil end
    local labels = {}
    for _, group in ipairs(tables.groups or {}) do labels[group.key] = group.label end
    local lines = {}
    for _, line in ipairs(tables.lines) do
        lines[#lines + 1] = { key = line.key, group = labels[line.group] or line.group, from = line.from, to = line.to }
    end
    return lines
end

function M.Into(run, raw)
    return (raw - run.offset) % run.every
end

function M.Status(run, raw)
    local into = M.Into(run, raw)
    local every = run.every
    local boarding = into >= run.boards and into < run.leaves
    local carrying
    if run.leaves <= run.disembark then
        carrying = into >= run.leaves and into < run.disembark
    else
        carrying = into >= run.leaves or into < run.disembark
    end
    return {
        boarding = boarding,
        boardsIn = boarding and 0 or (run.boards - into) % every,
        leavesIn = (run.leaves - into) % every,
        trip = (run.disembark - run.leaves) % every,
        carrying = carrying,
        ashoreIn = (run.disembark - into) % every,
    }
end

function M.Clock(raw)
    local day = raw % M.SecondsPerDay
    return ('%d:%02d'):format(math.floor(day / 144), math.floor(day % 144 / 2.4))
end

function M.Span(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds >= 3600 then
        return ('%d:%02d:%02d'):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
    end
    return ('%d:%02d'):format(math.floor(seconds / 60), seconds % 60)
end

local function Shown(shown, key)
    if shown == nil then return true end
    local value = shown[key]
    if type(value) == 'table' then value = value[1] end
    return value ~= false
end

-- The groups whose lines go about one place (the barge, the manaclipper): on a tie, a port of the others (an
-- airship's, a ferry's) is the nearest alone
M.Local = { barge = true, manaclipper = true }
local function Nearest(tables, zone, shown)
    local near = zone and type(tables.near) == 'table' and tables.near[zone]
    if type(near) ~= 'table' then return nil end
    local best
    for _, hops in pairs(near) do
        if type(hops) == 'number' and hops <= M.Range and (not best or hops < best) then best = hops end
    end
    if not best then return nil end
    local ports, count = {}, 0
    for port, hops in pairs(near) do if hops == best then ports[port] = true; count = count + 1 end end
    if count > 1 then
        -- the tied ports with a shown line that goes between towns; where there is one, the others are dropped
        local far, any = {}, false
        for _, run in ipairs(tables.runs) do
            if ports[run.zone] and not M.Local[run.group] and Shown(shown, run.line or run.name) then far[run.zone] = true; any = true end
        end
        if any then ports = far end
    end
    return ports, best
end

function M.Nearest(zone, shown)
    local tables = Data()
    if not tables then return nil end
    return Nearest(tables, tonumber(zone), shown)
end

function M.Build(zone, raw, shown)
    local tables = Data()
    raw, zone = tonumber(raw), tonumber(zone)
    if not tables or not raw or raw ~= raw then return nil end
    local built = { title = M.Title, columns = M.Columns, rows = {}, here = false }
    local rows, byLine = {}, {}
    local aboard = {}
    local any = false
    local ports, hops = Nearest(tables, zone, shown)
    local names, named = {}, {}
    for _, run in ipairs(tables.runs) do
        local status = M.Status(run, raw)
        local key = run.line or run.name
        if Shown(shown, key) then
            any = true
            if ports and ports[run.zone] and not named[run.from] then
                named[run.from] = true
                names[#names + 1] = run.from
            end
            local row = byLine[key]
            if not row or status.leavesIn < row.leavesIn then
                if not row then
                    row = { key = key }
                    rows[#rows + 1] = row
                    byLine[key] = row
                end
                row.leavesIn = status.leavesIn
                row.here = run.zone == zone
                row.near = ports ~= nil and ports[run.zone] == true
                row.cells = { run.from, run.to, status.boarding and 'now' or M.Span(status.boardsIn),
                    M.Span(status.leavesIn), M.Clock(raw + status.leavesIn), M.Span(status.trip) }
            end
        end
        if zone and status.carrying then
            for _, crossing in ipairs(run.crossings) do
                if crossing == zone then
                    aboard[#aboard + 1] = ('Bound for %s: ashore in %s'):format(run.to, M.Span(status.ashoreIn))
                end
            end
        end
    end
    -- the soonest to leave first; alike, in the tables' order
    for i, row in ipairs(rows) do row.order = i end
    table.sort(rows, function(a, b)
        if a.leavesIn ~= b.leavesIn then return a.leavesIn < b.leavesIn end
        return a.order < b.order
    end)
    local chosen = {}
    if #names > 0 then
        -- a near port with a line shown: all its lines first, marked, then the soonest of the rest
        local rest = {}
        for _, row in ipairs(rows) do
            row.here = row.near
            if row.near then chosen[#chosen + 1] = row else rest[#rest + 1] = row end
        end
        for i = 1, math.min(math.max(2, M.Count - #chosen), #rest) do chosen[#chosen + 1] = rest[i] end
        built.nearest = (hops == 0 and 'Here: ' or 'Nearest: ') .. table.concat(names, ', ')
        built.near = { { hops == 0 and 'Here' or 'Nearest', table.concat(names, ', ') } }
        built.hops = hops
    else
        for i = 1, math.min(M.Count, #rows) do chosen[i] = rows[i] end
    end
    for i, row in ipairs(chosen) do
        row.order, row.leavesIn, row.near = nil, nil, nil
        built.rows[i] = row
        if row.here then built.here = true end
    end
    if not any then built.empty = M.Empty end
    if #aboard == 0 and zone then
        for _, run in ipairs(tables.runs) do
            for _, crossing in ipairs(run.crossings) do
                if crossing == zone and #aboard == 0 then aboard[1] = 'Arriving: the riders are put ashore now.' end
            end
        end
    end
    if #aboard > 0 then built.aboard = aboard end
    return built
end

local rowMin, rowMax = { 0, 0 }, { 0, 0 }
function M.Draw(imgui, built, style)
    style = style or {}
    if style.section then tips.Heading(imgui, built.title, style) else tips.Dim(imgui, built.title, style.dim) end
    if built.near then tips.Pairs(imgui, built.near, style) end
    for _, line in ipairs(built.aboard or {}) do imgui.Text(line) end
    if built.empty then
        imgui.Text(built.empty)
        return
    end
    -- each column as wide as its widest words, a gap between
    local widths = {}
    for i, heading in ipairs(built.columns) do widths[i] = imgui.CalcTextSize(heading) end
    for _, row in ipairs(built.rows) do
        for i, cell in ipairs(row.cells) do widths[i] = math.max(widths[i] or 0, imgui.CalcTextSize(cell)) end
    end
    local gap = tips.Gap(imgui)
    local left = imgui.GetCursorPosX()
    local total = 0
    for i = 1, #widths do total = total + widths[i] + (i > 1 and gap or 0) end
    local function Cells(cells, dim)
        if dim then imgui.PushStyleColor(ImGuiCol_Text, dim) end
        local x = left
        for i, cell in ipairs(cells) do
            if i > 1 then imgui.SameLine() end
            imgui.SetCursorPosX(x)
            imgui.Text(cell)
            x = x + widths[i] + gap
        end
        if dim then imgui.PopStyleColor() end
    end
    Cells(built.columns, style.dim)
    local size = imgui.GetFontSize()
    for _, row in ipairs(built.rows) do
        if row.here and style.highlight then
            imgui.SetCursorPosX(left)
            local x, y = imgui.GetCursorScreenPos()
            rowMin[1], rowMin[2], rowMax[1], rowMax[2] = x - 3, y - 1, x + total + 3, y + size + 1
            imgui.GetWindowDrawList():AddRectFilled(rowMin, rowMax, imgui.GetColorU32(style.highlight), 3)
        end
        Cells(row.cells)
    end
end

return M
