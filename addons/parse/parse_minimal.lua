-- Quiet, background-free presentation of the same encounter snapshot: the minimal view's window, in the
-- look the Theme setting chooses. Plain is drawn here as an imgui table; the others are parse_looks'.
local imgui = require('imgui')
local bit = require('bit')
local window = require('winxi.window')
local style = require('winxi.style')
local fade = require('winxi.fade')
local fonts = require('winxi.fonts')
local outlined = require('winxi.text')
local values = require('parse_columns')
local organize = require('winxi.organize')
local anchor = require('winxi.anchor')
local view = require('parse_view')
local looks = require('parse_looks')
local icons = require('parse_jobicons')
local M = {}
-- Independent visibility from the full view; share its stat labels and formatting.
M.Stats = view.Stats
local clear = { 0, 0, 0, 0 }
local name = 'winxi.parse.minimal'
local shownWhileOrganizing = { true } -- the window's switch while organizing: shown whatever its own says
organize.SetLabels({ [name] = 'Minimal' })
local foreground = { 0.9, 0.94, 0.97, 1 }
-- Grow From: the corner of the window that stays where it is as rows come and go (winxi.anchor), so a
-- bottom corner has the view grow upwards. The top left is imgui's own and needs none of it. The corner's
-- place is kept in the settings (minimalCorner, for the corner minimalCornerOf names) beside minimalPos,
-- the top left organize tracks: the window is not the size it was saved at when it is next loaded.
local heldFor, heldAs = nil, nil -- the settings and the corner the anchor was last told of
local function Corner(options)
    local mode = options.minimalGrowFrom
    return anchor.Labels[mode] and mode ~= anchor.Default and mode or nil
end
-- Revert, on wxi's Organize bar: the corner goes back with the window, and is told to the anchor afresh
organize.Remember(function()
    local o = heldFor
    return o and { o.minimalCorner[1], o.minimalCorner[2], o.minimalCornerOf } or nil
end, function(was)
    local o = heldFor
    if not (o and was) then return end
    o.minimalCorner[1], o.minimalCorner[2], o.minimalCornerOf = was[1], was[2], was[3]
    anchor.Reset(name)
end)
local muted = { 0.75, 0.8, 0.85, 0.7 }
-- Words with the theme's Text Outline round them, or plain where that is 0
function M.Text(words, color)
    if outlined.Edge() <= 0 then imgui.TextColored(color, words); return end
    local x, y = imgui.GetCursorScreenPos()
    local width, height = imgui.CalcTextSize(words)
    imgui.Dummy({ width, height })
    outlined.Draw(imgui.GetWindowDrawList(), x, y, color, words)
end
function M.Number(value, compact)
    if compact then
        if value >= 1000000 then return ('%.1fM'):format(value / 1000000) end
        if value >= 1000 then return ('%.1fK'):format(value / 1000) end
    end
    return ('%.0f'):format(value)
end
-- A click on a row (the minimal view unlocked): the row under the mouse as it went down, kept until it
-- comes up; a click, not a drag of the window, where the window has not moved in between
local pressed = { key = nil, x = 0, y = 0 }
local function Clicked(hovered, wx, wy)
    local clicked = nil
    if hovered and imgui.IsMouseClicked and imgui.IsMouseClicked(0) then
        pressed.key, pressed.x, pressed.y = hovered, wx, wy
    end
    if pressed.key and imgui.IsMouseReleased and imgui.IsMouseReleased(0) then
        if hovered == pressed.key and wx == pressed.x and wy == pressed.y then clicked = hovered end
        pressed.key = nil
    end
    return clicked
end
local function MousePos()
    if not imgui.GetMousePos then return nil end
    local x, y = imgui.GetMousePos()
    if type(x) == 'table' then x, y = x.x or x[1], x.y or x[2] end
    return x, y
end
local clickedKey, hoverKey
-- Scrolling: with more people than Rows, the mouse wheel over the view moves through them, a row a
-- notch. scroll: how many rows are out of sight above. box: where the view was last drawn and what it
-- held, for Wheel; shown only in a frame it was drawn in.
local scroll = 0
local box = { shown = false, x1 = 0, y1 = 0, x2 = 0, y2 = 0, total = 0, rows = 0 }
-- The wheel turned by delta (up is more than 0) with the mouse at x, y, or where imgui has it. true
-- where the view took it: the mouse over it, and more people than it shows. Never while organizing.
function M.Wheel(delta, x, y)
    if not box.shown or box.total <= box.rows or organize.IsActive() then return false end
    if not x or not y then x, y = MousePos() end
    if not x or not y or x < box.x1 or x >= box.x2 or y < box.y1 or y >= box.y2 then return false end
    scroll = view.Scroll(scroll + (delta > 0 and -1 or 1), box.total, box.rows)
    return true
end
function M.Scrolled() return scroll end
-- A pair from imgui, given as two numbers or a table
local function Pair(x, y)
    if type(x) == 'table' then return x.x or x[1], x.y or x[2] end
    return x, y
end
-- Whether the mouse may be over a row for Hover Details: not while a button is down (a drag), and, the
-- window locked (click-through, so imgui sees no hover in it), not while another window is under the mouse
local function MayHover(locked)
    if imgui.IsMouseDown and imgui.IsMouseDown(0) then return false end
    if locked then return not (imgui.IsWindowHovered and imgui.IsWindowHovered(ImGuiHoveredFlags_AnyWindow)) end
    return imgui.IsWindowHovered ~= nil and imgui.IsWindowHovered() == true
end
-- Plain's rows, where they were drawn (for the locked window, which imgui cannot say is hovered)
local plainRows = {}
-- Plain's jobs: each row's as parse_looks shows them (JobParts), with its width
local plainJobs = {}
local white, jobRoom = { 1, 1, 1, 1 }, { 0, 0 }
-- A row's job drawn where the cursor is, in room jobW wide (the widest row's), the icons the font's height
local function PlainJob(r, jobW, iconW, subW, near)
    local x, y = imgui.GetCursorScreenPos()
    if type(x) == 'table' then x, y = x.x or x[1], x.y or x[2] end
    jobRoom[1], jobRoom[2] = jobW, iconW
    imgui.Dummy(jobRoom)
    local list = imgui.GetWindowDrawList()
    local tint = imgui.GetColorU32(white)
    if r.jobIcon then icons.Draw(list, r.jobIcon, x, y, iconW, tint) end
    if r.subIcon then icons.Draw(list, r.subIcon, x + iconW + near, y + iconW - subW, subW, tint) end
    if r.jobText then
        if outlined.Edge() > 0 then outlined.Draw(list, x + r.jobTextX, y, muted, r.jobText)
        else list:AddText({ x + r.jobTextX, y }, imgui.GetColorU32(muted), r.jobText) end
    end
end
-- foot: the line under everything (experience an hour, "12,400 EXP/h"), or nil for none; it never makes
-- an empty view count as one with something in it (Hide When Empty).
-- preview: the snapshot is made-up people (the test preview, or the sample while organizing). While
-- organizing (wxi's Organize) the window shows whatever its switch, Hide When Empty, fade and Lock Window
-- say, labelled, and is dragged where it is to be.
-- Returns the key of a row clicked this frame (the window not locked), or nil; and the key of the row the
-- mouse is over (locked or not; never while organizing), or nil.
function M.Draw(options, snapshot, preview, foot)
    clickedKey, hoverKey = nil, nil
    box.shown = false
    local organizing = organize.IsActive()
    scroll = view.Scroll(scroll, #snapshot.rows, options.minimalRows[1])
    local offset = scroll
    local wanted = organizing or options.isVisible[1] and not (options.minimalHideEmpty[1] and #snapshot.rows == 0)
    local alpha = options.fadeInOut[1] and fade.Presence(name, wanted) or (wanted and 1 or 0)
    if organizing then alpha = 1 end
    if alpha <= 0.01 then return nil end
    local corner = Corner(options)
    if options ~= heldFor or corner ~= heldAs then
        -- another corner chosen: taken afresh from where the window is. Other settings loaded: theirs.
        if options == heldFor then options.minimalCornerOf = '' end
        anchor.Reset(name)
        heldFor, heldAs = options, corner
    end
    if corner and options.minimalCornerOf == corner and anchor.Point(name) == nil then
        anchor.Set(name, corner, options.minimalCorner[1], options.minimalCorner[2])
    end
    organize.Place(name, options.minimalPos)
    local flags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoBackground,
        ImGuiWindowFlags_NoScrollbar, ImGuiWindowFlags_NoFocusOnAppearing,
        ImGuiWindowFlags_NoBringToFrontOnFocus)
    local locked = options.minimalLocked[1] and not organizing
    window.Plain(name, organizing and shownWhileOrganizing or options.isVisible, flags, function()
        organize.Label(name)
        -- with a corner held the content is drawn twice a frame, first off screen (out past -10000) to
        -- be measured: nothing is tracked, clicked or hovered there
        local wx, wy = Pair(imgui.GetWindowPos())
        local measuring = corner ~= nil and type(wx) == 'number' and wx < -10000
        if not measuring then
            options.minimalPos[1], options.minimalPos[2] = wx, wy
            local w, h = Pair(imgui.GetWindowSize())
            if type(wx) == 'number' and type(w) == 'number' then
                box.shown, box.x1, box.y1, box.x2, box.y2 = true, wx, wy, wx + w, wy + h
                box.total, box.rows = #snapshot.rows, options.minimalRows[1]
            end
        end
        local font = fonts.Get(options.minimalFontFile)
        if font then imgui.PushFont(font, options.minimalFontSize[1]) end
        if options.view ~= 'plain' then
            looks.Draw(options, snapshot, preview, options.view, font, foot, offset)
            if font then imgui.PopFont() end
            if measuring then return end
            organize.Track(name, options.minimalPos)
            if not locked and not organizing and imgui.IsWindowHovered and imgui.IsWindowHovered() then
                clickedKey = Clicked(looks.Hovered(MousePos()), wx, wy)
            elseif not locked then
                Clicked(nil, wx, wy)
            end
            if not organizing and MayHover(locked) then hoverKey = looks.Hovered(MousePos()) end
            return
        end
        local measure = view.Measure(snapshot.measure)
        local hovered = nil
        local widest = 0 -- of the summary and the rows, for the foot to spread over
        local function text(words, color)
            widest = math.max(widest, (imgui.CalcTextSize(words)))
            M.Text(words, color or foreground)
        end
        imgui.PushStyleVar(ImGuiStyleVar_ItemSpacing, { 4, options.minimalRowSpacing[1] })
        imgui.PushStyleVar(ImGuiStyleVar_CellPadding, { 3, options.minimalRowSpacing[1] / 2 })
        local function number(value) return M.Number(value, options.minimalCompact[1]) end
        local fight = snapshot.fightLabel and (snapshot.fightLabel .. '  /  ') or ''
        -- TEST, or HISTORY for a log looked back at (snapshot.marker)
        local marker = preview and 'TEST' or snapshot.marker
        if options.minimalSummary[1] then
            text(('%s%s%s  /  %.0fs  /  %s'):format(
                marker and (marker .. '  /  ') or '', fight, number(snapshot.total), snapshot.duration,
                snapshot.running and measure.lower or 'PAUSED'), muted)
        elseif marker or not snapshot.running then
            -- Never disguise test data, a log looked back at or a paused encounter when the summary is hidden.
            text(fight .. (marker or 'PAUSED'), muted)
        elseif snapshot.fightLabel then
            text(snapshot.fightLabel, muted) -- nor a fight for the overall figures
        end
        local count = math.min(#snapshot.rows, options.minimalRows[1])
        local scale = options.minimalFontSize[1] / 12
        -- the jobs, where a row shown has one: room for the widest before every name
        local jobW, iconW = 0, options.minimalFontSize[1]
        local subW, near = math.floor(iconW * 0.7 + 0.5), 3
        if options.job ~= 'off' then
            for i = 1, count do
                local r = plainJobs[i] or {}
                plainJobs[i] = r
                looks.JobParts(r, snapshot.rows[offset + i], options.job, options.jobShown)
                local w = r.jobIcon and iconW or 0
                if r.subIcon then w = w + near + subW end
                r.jobTextX = w > 0 and w + near or 0
                if r.jobText then w = r.jobTextX + imgui.CalcTextSize(r.jobText) end
                if w > jobW then jobW = w end
            end
            if jobW > 0 then jobW = jobW + 4 end
        end
        local columns = { { label = 'Actor', width = options.minimalNameWidth[1] * scale + jobW } }
        for _, stat in ipairs(M.Stats) do
            if options[stat.option][1] and view.ForMeasure(stat.key, measure.key) then
                columns[#columns + 1] = { key = stat.key, label = values.Definitions[stat.key].label, width = stat.width * scale }
            end
        end
        if count == 0 then
            text(snapshot.running and measure.waiting or '/parse resume to record', muted)
        elseif imgui.BeginTable('##parse.minimal.rows', #columns, ImGuiTableFlags_SizingFixedFit) then
            for _, column in ipairs(columns) do
                imgui.TableSetupColumn(column.label, ImGuiTableColumnFlags_WidthFixed, column.width)
            end
            for i = 1, count do
                local row = snapshot.rows[offset + i]
                imgui.TableNextRow()
                for index, column in ipairs(columns) do
                    imgui.TableSetColumnIndex(index - 1)
                    local text = row.name
                    if column.key == 'share' then text = ('%.0f%%'):format(row.share or 0)
                    elseif column.key == 'damage' then text = number(row.damage)
                    elseif column.key == 'dps' then text = row.dps and (number(row.dps) .. '/s') or '--/s'
                    elseif column.key then
                        text = values.Value(column.key, row)
                        if column.key == 'magic' then text = number(tonumber(text)) end
                    elseif jobW > 0 then
                        -- the rank, the job, then the name
                        if options.minimalRanks[1] then M.Text((offset + i) .. '. ', foreground); imgui.SameLine(0, 0) end
                        PlainJob(plainJobs[i], jobW, iconW, subW, near)
                        imgui.SameLine(0, 0)
                    elseif options.minimalRanks[1] then text = (offset + i) .. '. ' .. text end
                    if column.key then
                        local x = imgui.GetCursorPosX()
                        imgui.SetCursorPosX(x + math.max(0, column.width - imgui.CalcTextSize(text)))
                    end
                    M.Text(text, foreground)
                    if not hovered and imgui.IsItemHovered and imgui.IsItemHovered() then hovered = row.key end
                    if index == 1 and locked then
                        local r = plainRows[i] or {}
                        plainRows[i] = r
                        r.key = row.key
                        r.y1 = select(2, Pair(imgui.GetItemRectMin()))
                        r.y2 = select(2, Pair(imgui.GetItemRectMax()))
                    end
                end
            end
            imgui.EndTable()
            local x1, x2 = Pair(imgui.GetItemRectMin()), Pair(imgui.GetItemRectMax())
            if x1 and x2 then widest = math.max(widest, x2 - x1) end
        end
        local more = options.minimalMore[1] and view.More(#snapshot.rows, count, offset)
        if more then text(' ' .. more, muted) end
        if foot then
            -- its parts spread over the width of what is above: the first at the left, the last at the right
            local parts, widths, sum = view.Parts(foot), {}, 0
            for i, part in ipairs(parts) do widths[i] = imgui.CalcTextSize(part); sum = sum + widths[i] end
            local natural, height = imgui.CalcTextSize(foot)
            local width = math.max(widest, natural)
            local x, y = imgui.GetCursorScreenPos()
            imgui.Dummy({ width, height })
            local list = imgui.GetWindowDrawList()
            for i, part in ipairs(parts) do
                local px = x + view.Spread(i, widths, sum, width)
                if outlined.Edge() > 0 then outlined.Draw(list, px, y, muted, part)
                else list:AddText({ px, y }, imgui.GetColorU32(muted), part) end
            end
        end
        imgui.PopStyleVar(2)
        if font then imgui.PopFont() end
        if measuring then return end
        organize.Track(name, options.minimalPos)
        if not locked and not organizing then clickedKey = Clicked(hovered, wx, wy) end
        if not organizing and MayHover(locked) then
            if not locked then
                hoverKey = hovered
            else
                local mx, my = MousePos()
                local width = Pair(imgui.GetWindowSize())
                if mx and my and width and mx >= wx and mx < wx + width then
                    for i = 1, count do
                        local r = plainRows[i]
                        if r and r.y1 and r.y2 and my >= r.y1 and my < r.y2 then hoverKey = r.key; break end
                    end
                end
            end
        end
    end, { padding = 2, fontSize = options.minimalFontSize[1], alpha = alpha * options.minimalOpacity[1],
        background = clear, border = clear, textColor = { 0.9, 0.94, 0.97, 1 }, shadow = false,
        locked = locked, clickThrough = locked, -- Lock Window, let go while organizing
        growFrom = corner })
    if corner then
        local x, y = anchor.Point(name)
        if x then options.minimalCorner[1], options.minimalCorner[2], options.minimalCornerOf = x, y, corner end
    end
    return clickedKey, hoverKey
end
return M
