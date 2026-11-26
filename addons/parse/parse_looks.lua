-- The minimal view's four drawn looks: Hierarchy, Underline Bars, Smoke Bars and Ticker. Each is drawn by
-- hand on the window's draw list, at a place worked out from the font size, then the room it took is
-- reserved (imgui.Dummy) so the auto-sized window fits it. Plain is parse_minimal's own.
--
-- What is written depends only on the snapshot (made afresh four times a second) and the settings, so the
-- words and their widths are worked out once a snapshot (Prepare) and drawn from there each frame. Drawing
-- goes by size, all of one size together, so the font is pushed a few times a frame, not once a cell.
-- The foot (experience an hour, made afresh once a second) is part of what is prepared: a change of its
-- words prepares again.
--
-- The Job setting puts each person's job between the rank and the name: the icon (the row's text height;
-- with Main And Sub and Icon alone, the support job's icon smaller after it, or its words where it has
-- none), then the words, small and dim as the ranks are. A job with no icon is written. The job's room is
-- kept on every row, so the names stay in a column, wherever one row shown has a job; none where no row has.
local imgui = require('imgui')
local outlined = require('winxi.text')
local values = require('parse_columns')
local view = require('parse_view')
local icons = require('parse_jobicons')
local M = {}

-- The colours of the mockups; Text Opacity is the window's alpha, which imgui applies to them all
local foreground = { 0.933, 0.957, 0.973, 1 } -- #eef4f8: names, DPS, the total
local muted = { 0.725, 0.776, 0.820, 1 }      -- #b9c6d1: the other figures, the time
local dim = { 0.624, 0.690, 0.741, 1 }        -- #9fb0bd: ranks, "/s"
local hairline = { 0.933, 0.957, 0.973, 0.7 } -- the line under Hierarchy's header, the Ticker's tick
local white = { 1, 1, 1, 1 }                  -- the job icons, as they are
local smoke = { 11 / 255, 15 / 255, 20 / 255, 0.5 }
local smokeMine = { 92 / 255, 70 / 255, 12 / 255, 0.65 }
M.Foreground, M.Muted, M.Dim = foreground, muted, dim

-- a rank's words, made as each is first wanted (the view scrolled, a rank may be past 18)
local ranks = setmetatable({}, { __index = function(t, i) local words = tostring(i); t[i] = words; return words end })
local slash, testLabel, pausedLabel = '/s', 'TEST', 'PAUSED'
local resume = '/parse resume to record'

-- Sizes of the mockups, drawn at 14 pixels: in pixels at the font size chosen
local function Px(value, unit) return math.floor(value * unit + 0.5) end
-- How far down smaller words go so they sit on the same line as the larger: most of the difference in size
-- is above the baseline
local function Drop(large, small) return math.floor((large - small) * 0.8 + 0.5) end

-- What Prepare worked out, kept until the snapshot or a setting it depends on changes
local cache = { rows = {}, stats = {}, count = 0 }
local function Width(words) return (imgui.CalcTextSize(words)) end

-- Whether anything Prepare depends on differs from last time; noted for next time
local function Stale(c, snapshot, options, preview, suffix, look, mask, foot, offset)
    local stale = c.offset ~= offset or c.snapshot ~= snapshot or c.preview ~= preview or c.suffix ~= suffix or c.look ~= look
        or c.mask ~= mask or c.foot ~= foot or c.compact ~= options.minimalCompact[1] or c.ranked ~= options.minimalRanks[1]
        or c.wanted ~= options.minimalRows[1] or c.fontFile ~= options.minimalFontFile
        or c.fontSize ~= options.minimalFontSize[1] or c.nameWidth ~= options.minimalNameWidth[1]
        or c.jobDisplay ~= options.job or c.jobShown ~= options.jobShown
    c.jobDisplay, c.jobShown = options.job, options.jobShown
    c.snapshot, c.preview, c.suffix, c.look, c.mask, c.foot, c.offset = snapshot, preview, suffix, look, mask, foot, offset
    c.compact, c.ranked, c.wanted = options.minimalCompact[1], options.minimalRanks[1], options.minimalRows[1]
    c.fontFile, c.fontSize, c.nameWidth = options.minimalFontFile, options.minimalFontSize[1], options.minimalNameWidth[1]
    return stale
end

-- The words of a stat column of a row, as the Plain look writes them (with the new looks' numbers)
local function Cell(key, row, compact)
    if key == 'share' then return ('%.0f%%'):format(row.share or 0) end
    if key == 'damage' then return view.Number(row.damage, compact) end
    if key == 'magic' then return view.Number(tonumber(values.Value(key, row)) or 0, compact) end
    return values.Value(key, row)
end

-- A row's job as it is shown (see the top): r.jobIcon, r.subIcon (handles) and r.jobText, each nil where
-- not shown. display: the Job setting; shown: Job Shown ('both' or 'main').
local slashWords = setmetatable({}, { __index = function(t, abbr) local words = '/' .. abbr; t[abbr] = words; return words end })
local function JobParts(r, row, display, shown)
    r.jobIcon, r.subIcon, r.jobText = nil, nil, nil
    if display == nil or display == 'off' then return end
    local words = view.JobWords(row.job, row.sub, shown)
    if words == '' then return end
    if display == 'text' then r.jobText = words; return end
    local icon = icons.Get(row.job)
    r.jobIcon = icon
    if display == 'both' or not icon then r.jobText = words; return end
    if shown ~= 'main' and (tonumber(row.sub) or 0) > 0 then
        local sub = icons.Get(row.sub)
        if sub then r.subIcon = sub
        else
            local abbr = view.JobAbbr(row.sub)
            r.jobText = abbr and slashWords[abbr] or nil
        end
    end
end
M.JobParts = JobParts

-- The words and their widths for this snapshot. font: the Minimal font (nil for the theme's), pushed at each
-- size to measure in it.
-- foot: the line at the very bottom (experience an hour), or nil.
-- offset: how many rows the view is scrolled past (the rows shown are those after them).
local function Prepare(options, snapshot, preview, suffix, look, font, sizes, foot, offset)
    local c = cache
    local compact = options.minimalCompact[1]
    local rows = snapshot.rows
    local count = math.min(#rows, options.minimalRows[1])
    c.count = count
    -- the stat columns chosen, DPS apart: it is always last
    local stats = c.stats
    for i = #stats, 1, -1 do stats[i] = nil end
    c.dps = options.minimalDPS[1]
    -- the measure's header word and waiting words; the stats that mean something for it (all, for Damage)
    local measure = view.Measure(snapshot.measure)
    c.word, c.waiting = measure.word, measure.waiting
    for _, stat in ipairs(view.Stats) do
        if stat.key ~= 'dps' and options[stat.option][1] and view.ForMeasure(stat.key, measure.key) then stats[#stats + 1] = stat end
    end
    -- the fight shown, a tag beside TEST (or HISTORY: snapshot.marker, a log looked back at) and PAUSED, so it
    -- is never taken for the overall figures
    c.fight = snapshot.fightLabel
    c.marker = preview and testLabel or snapshot.marker
    local figure = look == 'ticker' and view.TickerFigure(options) or nil
    c.figure = figure
    local top = rows[1] and rows[1].damage or 0
    for i = 1, count do
        local row = rows[offset + i]
        local r = c.rows[i]
        if not r then r = { cells = {}, widths = {} }; c.rows[i] = r end
        r.rank = ranks[offset + i]
        r.name = row.name or '?'
        r.key = row.key
        JobParts(r, row, options.job, options.jobShown)
        r.mine = (preview and offset + i == view.PreviewMine) or (not preview and view.IsMine(row.key, suffix))
        r.fraction = top > 0 and math.max(0, math.min(1, row.damage / top)) or 0
        r.dps = row.dps and view.Number(row.dps, compact) or '--'
        if look == 'ticker' then
            if figure == 'share' then r.figure = ('%.0f%%'):format(row.share or 0)
            elseif figure == 'dps' then r.figure = r.dps .. slash
            elseif figure == 'damage' then r.figure = view.Number(row.damage, compact)
            else r.figure = nil end
        else
            for j, stat in ipairs(stats) do r.cells[j] = Cell(stat.key, row, compact) end
        end
    end
    -- the header's words
    c.total = look == 'ticker' and view.Compact(snapshot.total) or view.Number(snapshot.total, compact)
    c.time = view.Time(snapshot.duration)
    c.more = view.More(#rows, count, offset)
    c.exp = foot
    -- and their widths, by size: the window's own is the Minimal font size already
    local S, T = sizes[2], sizes[3]
    c.totalW, c.timeW = Width(c.total), Width(c.time)
    for i = 1, count do
        local r = c.rows[i]
        r.nameW = Width(r.name)
        r.dpsW = Width(r.dps)
    end
    imgui.PushFont(font, S)
    c.testW, c.pausedW = c.marker and Width(c.marker) or 0, Width(pausedLabel)
    c.fightW = c.fight and Width(c.fight) or 0
    c.moreW = c.more and Width(c.more) or 0
    c.expW = c.exp and Width(c.exp) or 0 -- as one line, its parts a "  /  " apart: the least room it takes
    c.expParts, c.expPartW, c.expSum = view.Parts(c.exp), {}, 0
    for i, part in ipairs(c.expParts) do c.expPartW[i] = Width(part); c.expSum = c.expSum + c.expPartW[i] end
    for i = 1, count do
        local r = c.rows[i]
        if look == 'ticker' then
            r.figureW = r.figure and Width(r.figure) or 0
        else
            for j = 1, #stats do r.widths[j] = Width(r.cells[j]) end
        end
    end
    imgui.PopFont()
    imgui.PushFont(font, T)
    c.slashW, c.damageW = Width(slash), Width(c.word)
    for i = 1, count do c.rows[i].rankW = Width(c.rows[i].rank) end
    -- the jobs: icons the row's text height, the support job's smaller, the words in the ranks' size
    local unit = sizes[1] / 14
    local iconW, subW, near = sizes[1], math.floor(sizes[1] * 0.7 + 0.5), Px(3, unit)
    c.jobW = 0
    for i = 1, count do
        local r = c.rows[i]
        local w = r.jobIcon and iconW or 0
        if r.subIcon then w = w + near + subW end
        r.jobTextX = w > 0 and w + near or 0
        if r.jobText then w = r.jobTextX + Width(r.jobText) end
        r.jobW = w
        if w > c.jobW then c.jobW = w end
    end
    if c.jobW > 0 then c.jobW = c.jobW + Px(5, unit) end
    c.iconW, c.subW, c.iconNear = iconW, subW, near
    imgui.PopFont()
end

-- Colours as imgui packs them, made once a frame (they carry the window's fading alpha)
local packed = {}
local function Pack(options)
    local u32 = imgui.GetColorU32
    packed.foreground, packed.muted, packed.dim = u32(foreground), u32(muted), u32(dim)
    packed.mine = u32(options.minimalMineColor)
    packed.hairline = u32(hairline)
    packed.white = u32(white)
    local opacity = options.minimalBarOpacity[1] / 100
    smoke[4], smokeMine[4] = opacity, math.min(1, opacity + 0.15)
    packed.smoke, packed.smokeMine = u32(smoke), u32(smokeMine)
    packed.edge = u32(outlined.EdgeColor())
end

local corner1, corner2 = { 0, 0 }, { 0, 0 }
local function Rect(list, x1, y1, x2, y2, color, rounding)
    corner1[1], corner1[2], corner2[1], corner2[2] = x1, y1, x2, y2
    list:AddRectFilled(corner1, corner2, color, rounding or 0)
end
-- A filled line or bar with the dark 1px edge round it, where the theme's Text Outline has one
local function Edged(list, x1, y1, x2, y2, color, edge)
    if edge > 0 then Rect(list, x1 - 1, y1 - 1, x2 + 1, y2 + 1, packed.edge) end
    Rect(list, x1, y1, x2, y2, color)
end

local edge = 1
local function Put(list, x, y, color, words) outlined.Packed(list, x, y, color, words, edge, packed.edge) end

-- The foot line (experience an hour), small and muted as "+N more" is, on a line whose top is y: its parts
-- spread over the width, the first at the left, the last ending at the right, the room between them equal
local function Foot(list, x, y, lift, s, width)
    local c = cache
    imgui.PushFont(s.font, s.S)
    for i, part in ipairs(c.expParts) do
        Put(list, x + view.Spread(i, c.expPartW, c.expSum, width), y + lift + s.dropS, packed.muted, part)
    end
    imgui.PopFont()
end

-- The header: total, DAMAGE, TEST (or HISTORY) / PAUSED, and the time at the right. Without the summary, TEST
-- and PAUSED alone, so test data, a log looked back at and a paused fight are never disguised. Returns how
-- far down it went.
local function Header(list, x, y, width, options, running, s)
    local c = cache
    local marker = c.marker
    local shown = false
    if options.minimalSummary[1] then
        Put(list, x, y, packed.foreground, c.total)
        local at = x + c.totalW + s.gap
        imgui.PushFont(s.font, s.T)
        Put(list, at, y + s.dropT, packed.muted, c.word)
        imgui.PopFont()
        at = at + c.damageW + s.gap
        Put(list, x + width - c.timeW, y, packed.muted, c.time)
        s.tagsAt = at
        shown = true
    elseif marker or not running or c.fight then
        s.tagsAt = x
        shown = true
    end
    if marker or not running or c.fight then
        imgui.PushFont(s.font, s.S)
        local at = s.tagsAt
        if marker then Put(list, at, y + s.dropS, packed.foreground, marker); at = at + c.testW + s.gap end
        if not running then Put(list, at, y + s.dropS, packed.foreground, pausedLabel); at = at + c.pausedW + s.gap end
        if c.fight then Put(list, at, y + s.dropS, packed.foreground, c.fight) end
        imgui.PopFont()
    end
    return shown and s.F or 0
end

-- How wide the header's words are together, so the block is never narrower
local function HeaderWidth(options, running, s)
    local c = cache
    local width = 0
    if options.minimalSummary[1] then width = c.totalW + s.gap + c.damageW + s.gap + c.timeW end
    if c.marker then width = width + c.testW + s.gap end
    if not running then width = width + c.pausedW + s.gap end
    if c.fight then width = width + c.fightW + s.gap end
    return width
end

-- The jobs of the rows, where each row's job begins at x (xs: a field of the rows for the Ticker, which
-- places each apart) and its line's top at y + (i - 1) * pitch
local function Jobs(list, x, y, pitch, s, xs)
    local c = cache
    for i = 1, c.count do
        local r = c.rows[i]
        local at, top = xs and r[xs] or x, y + (i - 1) * pitch
        if r.jobIcon then icons.Draw(list, r.jobIcon, at, top, c.iconW, packed.white) end
        if r.subIcon then icons.Draw(list, r.subIcon, at + c.iconW + c.iconNear, top + c.iconW - c.subW, c.subW, packed.white) end
    end
    imgui.PushFont(s.font, s.T)
    for i = 1, c.count do
        local r = c.rows[i]
        local at = xs and r[xs] or x
        if r.jobText then Put(list, at + r.jobTextX, y + (i - 1) * pitch + s.dropT, packed.dim, r.jobText) end
    end
    imgui.PopFont()
end

-- Hierarchy, Underline Bars and Smoke Bars: a header, then a row a person
local function DrawTable(list, x0, y0, options, snapshot, preview, look, s)
    local c = cache
    local u = s.unit
    local pad = look == 'bars' and Px(6, u) or 0
    local scale = options.minimalFontSize[1] / 12
    local rankW = options.minimalRanks[1] and Px(18, u) or 0
    local nameW = math.floor(options.minimalNameWidth[1] * scale + 0.5)
    local jobW = c.jobW
    local width = pad + rankW + jobW + nameW
    for _, stat in ipairs(c.stats) do width = width + math.floor(stat.width * scale + 0.5) end
    local dpsW = c.dps and math.floor(view.DPSWidth * scale + 0.5) or 0
    width = width + dpsW + pad
    local barsW = width -- the bars are as long as the columns; the block may be wider for its header
    width = math.max(width, HeaderWidth(options, snapshot.running, s) + 2 * pad)
    if c.more then width = math.max(width, c.moreW + 2 * pad) end
    if c.exp then width = math.max(width, c.expW + 2 * pad) end
    local line = Px(18, u)                     -- a line's height, the mockups' line-height
    local lift = math.floor((line - s.F) / 2)  -- the words in the middle of it
    local spacing = options.minimalRowSpacing[1]
    local gap = (look == 'underline' and Px(5, u) or look == 'bars' and Px(2, u) or 1) + spacing
    local y = y0
    local header = Header(list, x0 + pad, y + lift, width - 2 * pad, options, snapshot.running, s)
    if header > 0 then
        y = y + line + Px(3, u)
        if look == 'hierarchy' and options.minimalSummary[1] then
            Edged(list, x0, y, x0 + width, y + 1, packed.hairline, edge)
            y = y + 1 + Px(5, u)
        else
            y = y + gap
        end
    end
    local count = c.count
    if count == 0 then
        local words = snapshot.running and c.waiting or resume
        Put(list, x0 + pad, y + lift, packed.muted, words)
        y = y + line
        width = math.max(width, Width(words) + 2 * pad)
        if c.exp then Foot(list, x0 + pad, y + gap, lift, s, width - 2 * pad); y = y + gap + line end
        return width, y - y0
    end
    local rowH = look == 'underline' and line + Px(2, u) + 2 or look == 'bars' and line + Px(4, u) or line
    local textDown = look == 'bars' and Px(2, u) + lift or lift
    local pitch = rowH + gap
    -- where each row is, for a click on it
    for i = 1, count do
        local r = c.rows[i]
        r.x1, r.x2, r.y1 = x0, x0 + width, y + (i - 1) * pitch
        r.y2 = r.y1 + rowH
    end
    -- bars first, under the words
    if look == 'bars' then
        local radius = 2
        for i = 1, count do
            local r = c.rows[i]
            local top = y + (i - 1) * pitch
            local right = x0 + math.floor(barsW * r.fraction + 0.5)
            if right - x0 >= 1 then Rect(list, x0, top, right, top + rowH, r.mine and packed.smokeMine or packed.smoke, radius) end
        end
    elseif look == 'underline' then
        for i = 1, count do
            local r = c.rows[i]
            local top = y + (i - 1) * pitch + line + Px(2, u)
            local right = x0 + math.floor(barsW * r.fraction + 0.5)
            if right - x0 >= 1 then Edged(list, x0, top, right, top + 2, r.mine and packed.mine or packed.foreground, edge) end
        end
    end
    local x = x0 + pad
    -- ranks, small and dim
    if rankW > 0 then
        imgui.PushFont(s.font, s.T)
        for i = 1, count do Put(list, x, y + (i - 1) * pitch + textDown + s.dropT, packed.dim, c.rows[i].rank) end
        imgui.PopFont()
        x = x + rankW
    end
    -- jobs, where a row shown has one
    if jobW > 0 then
        Jobs(list, x, y + textDown, pitch, s)
        x = x + jobW
    end
    -- names, cut at Name Width
    corner1[1], corner1[2], corner2[1], corner2[2] = x - 2, y - 2, x + nameW - Px(4, u), y + count * pitch + 2
    list:PushClipRect(corner1, corner2, true)
    for i = 1, count do
        local r = c.rows[i]
        Put(list, x, y + (i - 1) * pitch + textDown, r.mine and packed.mine or packed.foreground, r.name)
    end
    list:PopClipRect()
    x = x + nameW
    -- the other figures, smaller and muted, each at the right of its column
    if #c.stats > 0 then
        imgui.PushFont(s.font, s.S)
        for j, stat in ipairs(c.stats) do
            x = x + math.floor(stat.width * scale + 0.5)
            for i = 1, count do
                local r = c.rows[i]
                Put(list, x - r.widths[j], y + (i - 1) * pitch + textDown + s.dropS, packed.muted, r.cells[j])
            end
        end
        imgui.PopFont()
    end
    -- DPS last: the figure at full size, its "/s" small and dim
    if c.dps then
        local right = x + dpsW - c.slashW
        for i = 1, count do
            local r = c.rows[i]
            Put(list, right - r.dpsW, y + (i - 1) * pitch + textDown, r.mine and packed.mine or packed.foreground, r.dps)
        end
        imgui.PushFont(s.font, s.T)
        for i = 1, count do Put(list, right, y + (i - 1) * pitch + textDown + s.dropT, packed.dim, slash) end
        imgui.PopFont()
    end
    y = y + count * pitch - gap
    if c.more then
        imgui.PushFont(s.font, s.S)
        Put(list, x0 + pad, y + gap + lift + s.dropS, packed.muted, c.more)
        imgui.PopFont()
        y = y + gap + line
    end
    if c.exp then
        Foot(list, x0 + pad, y + gap, lift, s, width - 2 * pad)
        y = y + gap + line
    end
    return width, y - y0
end

-- Ticker: everything on one line, and the foot (experience an hour) on a second under it, spread over its width
local function DrawTicker(list, x0, y0, options, snapshot, preview, s)
    local c = cache
    local u = s.unit
    local line = Px(18, u)
    local y = y0 + math.floor((line - s.F) / 2)
    local x = x0
    local spread, near = Px(14, u), Px(4, u)
    local running = snapshot.running
    local marker = c.marker
    if options.minimalSummary[1] then
        Put(list, x, y, packed.foreground, c.total)
        x = x + c.totalW + Px(6, u)
        Put(list, x, y, packed.muted, c.time)
        x = x + c.timeW
    end
    if marker or not running or c.fight then
        imgui.PushFont(s.font, s.S)
        if x > x0 then x = x + Px(6, u) end
        if marker then Put(list, x, y + s.dropS, packed.foreground, marker); x = x + c.testW end
        if not running then
            if marker then x = x + Px(6, u) end
            Put(list, x, y + s.dropS, packed.foreground, pausedLabel); x = x + c.pausedW
        end
        if c.fight then
            if marker or not running then x = x + Px(6, u) end
            Put(list, x, y + s.dropS, packed.foreground, c.fight); x = x + c.fightW
        end
        imgui.PopFont()
    end
    if x > x0 then
        local tick = Px(12, u)
        local top = y0 + math.floor((line - tick) / 2)
        x = x + spread
        Edged(list, x, top, x + 1, top + tick, packed.hairline, edge)
        x = x + 1 + spread
    end
    local lift = y - y0
    local count = c.count
    if count == 0 then
        local words = running and c.waiting or resume
        Put(list, x, y, packed.muted, words)
        local width = math.max(x + Width(words) - x0, c.exp and c.expW or 0)
        if c.exp then Foot(list, x0, y0 + line, lift, s, width) end
        return width, c.exp and 2 * line or line
    end
    -- where each entry's parts go, then each size drawn together
    local ranked = options.minimalRanks[1]
    for i = 1, count do
        local r = c.rows[i]
        r.rankX = x
        if ranked then x = x + r.rankW + near end
        r.jobX = x
        if r.jobW > 0 then x = x + r.jobW + near end
        r.nameX = x
        x = x + r.nameW
        if r.figure then x = x + near; r.figureX = x; x = x + r.figureW end
        r.x1, r.x2, r.y1, r.y2 = r.rankX, x, y0, y0 + line
        x = x + spread
    end
    if ranked then
        imgui.PushFont(s.font, s.T)
        for i = 1, count do Put(list, c.rows[i].rankX, y + s.dropT, packed.dim, c.rows[i].rank) end
        imgui.PopFont()
    end
    if c.jobW > 0 then Jobs(list, 0, y, 0, s, 'jobX') end
    for i = 1, count do
        local r = c.rows[i]
        Put(list, r.nameX, y, r.mine and packed.mine or packed.foreground, r.name)
    end
    imgui.PushFont(s.font, s.S)
    for i = 1, count do
        local r = c.rows[i]
        if r.figure then Put(list, r.figureX, y + s.dropS, packed.muted, r.figure) end
    end
    if c.more then Put(list, x, y + s.dropS, packed.muted, c.more); x = x + c.moreW + spread end
    imgui.PopFont()
    if c.exp then
        local width = math.max(x - spread - x0, c.expW)
        Foot(list, x0, y0 + line, lift, s, width)
        return width, 2 * line
    end
    return x - spread - x0, line
end

-- Sizes of a frame, kept in one table
local sizes, s = { 0, 0, 0 }, {}
local room = { 0, 0 }
-- Whose row is the player's: their server id, as a key's ending, worked out once the id changes
local mineId, mineSuffix = nil, nil
local function Suffix(preview)
    if preview then return nil end
    local memory = AshitaCore and AshitaCore:GetMemoryManager()
    local party = memory and memory:GetParty()
    local id = party and party:GetMemberServerId(0)
    if id ~= mineId then mineId, mineSuffix = id, view.MineSuffix(id) end
    return mineSuffix
end
M.Suffix = Suffix

-- In the minimal window, its font pushed at the Minimal font size. font: the Minimal font, or nil.
-- foot: the line at the very bottom (experience an hour, "12,400 EXP/h"), or nil for none.
-- offset: how many rows the view is scrolled past (nil: none).
function M.Draw(options, snapshot, preview, look, font, foot, offset)
    offset = view.Scroll(offset, #snapshot.rows, options.minimalRows[1])
    local F = options.minimalFontSize[1]
    sizes[1], sizes[2], sizes[3] = F, math.floor(F * 0.86 + 0.5), math.floor(F * 0.79 + 0.5)
    s.F, s.S, s.T, s.font, s.unit = sizes[1], sizes[2], sizes[3], font, F / 14
    s.dropS, s.dropT = Drop(F, s.S), Drop(F, s.T)
    s.gap = Px(8, s.unit)
    local mask = 0
    for _, stat in ipairs(view.Stats) do mask = mask * 2 + (options[stat.option][1] and 1 or 0) end
    -- a log looked back at says whose it is (snapshot.mineSuffix)
    local suffix = snapshot.mineSuffix or Suffix(preview)
    if Stale(cache, snapshot, options, preview, suffix, look, mask, foot, offset) then
        Prepare(options, snapshot, preview, suffix, look, font, sizes, foot, offset)
    end
    edge = outlined.Edge()
    Pack(options)
    local list = imgui.GetWindowDrawList()
    local x0, y0 = imgui.GetCursorScreenPos()
    local width, height
    if look == 'ticker' then
        width, height = DrawTicker(list, x0, y0, options, snapshot, preview, s)
    else
        width, height = DrawTable(list, x0, y0, options, snapshot, preview, look, s)
    end
    room[1], room[2] = math.max(1, width), math.max(1, height)
    imgui.Dummy(room)
end
-- The key of the row drawn at that point of the screen (the last frame's places), or nil
function M.Hovered(x, y)
    if not x or not y then return nil end
    for i = 1, cache.count do
        local r = cache.rows[i]
        if r.x1 and x >= r.x1 and x < r.x2 and y >= r.y1 and y < r.y2 then return r.key end
    end
    return nil
end
-- For a check: what Prepare last worked out
M.Cache = cache
return M
