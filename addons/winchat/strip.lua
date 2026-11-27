-- The expanded log's tabs, drawn as winxi's buttons along the top of the log. uihook measures the game's tab
-- strip as it is drawn and, asked, leaves it undrawn; which tabs there are, their order and which is chosen
-- are the game's, read from that strip, and choosing one (Square, the arrows) is still the game's. The game
-- draws each tab not chosen only its first 30 units wide, the next one over the rest; these are all whole,
-- side by side from where the game's strip starts, as wide as the longest name needs (all the same width,
-- as the game's), narrowed only to fit the log. Each is flat, as Window 2 As Tab's: rounded at the
-- style's FrameRounding, no fill of its own, a thin line of the Highlight Color along the chosen tab's
-- foot, over the log's background (the strip may stand above its frame), its short name (Win 1, LS 1,
-- A (J)...) centred in the chat's font a little smaller than its Font Size with winxi's dark edge, cut to what
-- fits. No mouse light: the game's hit-tests for its tabs
-- are its own places, not these. A tab is named by its art, which uihook gives as its channel, through the
-- client's own pairing of art and filter (channels.Art) to the filter's name; one whose art is not known by
-- its place.
local imgui = require('imgui')
local text = require('winxi.text')
local M = { Gap = 4, Padding = 10, Grow = 4, Rounding = 4, Inset = 3 }

-- The name cut to fit a width, a letter at a time from its end (the names are the game's English ones)
function M.Fit(name, width, measure)
    local label = name
    while #label > 1 and measure(label) > width do label = label:sub(1, -2) end
    return label
end

-- The tabs left to right, each with its name: its art's filter's tab name (or its name), or 'Tab n'
function M.Named(strip, filters, art)
    local sorted = {}
    for i, tab in ipairs(strip) do sorted[i] = tab end
    table.sort(sorted, function(a, b) return a.left < b.left end)
    local named = {}
    for i, tab in ipairs(sorted) do
        local filter = tab.channel ~= nil and art[tab.channel] or nil
        local known = filter ~= nil and filters[filter] or nil
        named[i] = { tab = tab, name = known and (known.tab or known.name) or ('Tab ' .. i) }
    end
    return named
end

-- Where each is drawn: from the strip's left, each Padding either side of the longest name, Gap apart, all
-- one width, narrowed so the row ends by right (the log's edge), Grow taller than the game's strip upward, its foot
-- at foot (the log's frame's top) or the game's. Sets left and right on each; returns the row's top and bottom.
function M.Layout(named, right, measure, foot)
    local top, bottom, start, widest = nil, nil, nil, 0
    for _, entry in ipairs(named) do
        local tab = entry.tab
        top = math.min(top or tab.top, tab.top)
        bottom = math.max(bottom or tab.bottom, tab.bottom)
        start = math.min(start or tab.left, tab.left)
        widest = math.max(widest, (measure(entry.name)))
    end
    local width = widest + 2 * M.Padding
    local count = #named
    if right and count > 0 and start + count * width + (count - 1) * M.Gap > right then
        width = math.max(1, (right - start - (count - 1) * M.Gap) / count)
    end
    for i, entry in ipairs(named) do
        entry.left = start + (i - 1) * (width + M.Gap)
        entry.right = entry.left + width
    end
    if top and foot then top, bottom = foot - (bottom - top), foot end
    return top and top - M.Grow, bottom
end

-- The style's FrameRounding, as a winxi game window's buttons have it
local function Rounding()
    local style = imgui.GetStyle and imgui.GetStyle()
    return style and style.FrameRounding or M.Rounding
end
-- One of the expanded log's tabs, as Window 2 As Tab's: the log's background under it (where there is one),
-- no fill of its own, a thin line of the chosen colour along the chosen one's foot, in from its sides, its name
-- centred with winxi's dark edge, cut to what fits, dimmed for the ones not chosen
local flatDim, flatA, flatB = { 0, 0, 0, 0 }, { 0, 0 }, { 0, 0 }
local function Flat(list, left, top, right, bottom, name, chosen, colors, measure, rounding)
    local radius = math.floor(math.min(rounding, (bottom - top) / 2, (right - left) / 2))
    flatA[1], flatA[2], flatB[1], flatB[2] = left, top, right, bottom
    if colors.background then list:AddRectFilled(flatA, flatB, imgui.GetColorU32(colors.background), radius) end
    local label = M.Fit(name, right - left - 2 * M.Inset, measure)
    local width, height = measure(label)
    if chosen and colors.chosen then
        local inset = math.max(1, math.floor(M.InsideLine * height / 10 + 0.5))
        local thick = math.max(1, math.floor(M.InsideThick * height / 10 + 0.5))
        flatA[1], flatA[2], flatB[1], flatB[2] = left + inset, bottom - 1 - thick, right - inset, bottom - 1
        list:AddRectFilled(flatA, flatB, imgui.GetColorU32(colors.chosen), 0)
    end
    local ink = colors.text
    if not chosen then
        flatDim[1], flatDim[2], flatDim[3], flatDim[4] = ink[1], ink[2], ink[3], ink[4] * 0.75
        ink = flatDim
    end
    text.Draw(list, left + (right - left - width) / 2, top + (bottom - top - height) / 2, ink, label, 1)
end
-- strip: the tabs as winxi.nativechat gives them (left, top, right, bottom, channel, selected). filters:
-- filter -> { name = ... }; art: a tab's art (its channel) -> filter. colors: button, chosen, text (each a
-- table of four), background (under the buttons; may be nil), right (where the row must end) and foot (where its
-- foot stands: the log's frame's top), each may be nil.
-- measure(words) -> width, height.
function M.Draw(list, strip, filters, art, colors, measure)
    local named = M.Named(strip, filters, art)
    if #named == 0 then return end
    local top, bottom = M.Layout(named, colors.right, measure, colors.foot)
    local rounding = Rounding()
    for _, entry in ipairs(named) do
        Flat(list, entry.left, top, entry.right, bottom, entry.name, entry.tab.selected, colors, measure, rounding)
    end
end

-- Window 2 As Tab: the compact log's two tabs, Window 1 and Window 2, in a strip across the box's first row (the
-- title, at the frame's right, kept clear). The expanded log's inline tabs (DrawInline) are laid out and drawn the
-- same way. Pure but for the drawing: PairLayout and PairHit are the tests'.
M.PairLeft = 4 -- how far in from the box's left the tabs' left is given (the strip starts at the box's left)
M.Accent = { 0.94, 0.78, 0.38, 1 } -- the gold of the dot after a tab's name: something in it not yet read
M.Dot = 2 -- the dot's radius
M.DotGap = 2 -- from the name's end to the dot's left, within the tab's padding
-- Sizes in pixels at a 10 px label, grown with the label's height (Px)
M.InsideThick = 1 -- how thick the Highlight Color line is
M.InsideLine = 4 -- how far in from a tab's sides the Highlight Color line stops
M.Inside = { padding = 8 } -- either side of a name

local function Px(n, height) return math.max(1, math.floor(n * (height or 10) / 10 + 0.5)) end
M.Px = Px

-- The places of everything drawn, kept on pair as its left, top, right and bottom: what the clip covers, and its top
-- the topmost y drawn, which the game's menus are asked down to
local function Extent(pair, left, top, right, bottom)
    pair.left, pair.top = math.min(pair.left or left, left), math.min(pair.top or top, top)
    pair.right, pair.bottom = math.max(pair.right or right, right), math.max(pair.bottom or bottom, bottom)
end

-- The tabs' places, into pair (one table each, kept and filled afresh), labels the names to show, the strip
-- (pair.strip) across the box's top from foot (the frame's top), a row tall; the tabs in it from its left, side by
-- side, full height, Inside.padding either side of a label. extra: left and right (the box's edges; left is
-- left - PairLeft without it), step (a chat row's height; the label's and 4 without it) and unread (true for each tab
-- with something not yet read). Sets left, top, right, bottom, label, textX, textY (where the label is written) and
-- dotX, dotY, dotR (the dot's centre and radius, in the padding after the name; dotX nil with nothing unread) on
-- each, and pair.height (the tallest label's) and its extent; returns pair. A tab is as wide with the dot as without.
function M.PairLayout(pair, labels, left, foot, measure, extra)
    local tallest, widths = 0, pair.widths or {}
    pair.widths, pair.left, pair.top, pair.right, pair.bottom = widths, nil, nil, nil, nil
    for i, label in ipairs(labels) do
        local width, height = measure(label)
        widths[i] = width
        tallest = math.max(tallest, height or 0)
    end
    local h = tallest
    pair.height = h
    local unread, boxLeft = extra and extra.unread, extra and extra.left or (left - M.PairLeft)
    local step = extra and extra.step or (h + 4)
    local s = pair.strip or {}
    pair.strip, s.left, s.top, s.right, s.bottom = s, boxLeft, foot, extra and extra.right or boxLeft, foot + step
    local padding, top, bottom, edge = Px(M.Inside.padding, h), foot, foot + step, boxLeft + 1
    Extent(pair, s.left, s.top, s.right, s.bottom)
    for i = 1, #labels do
        local entry = pair[i]
        if not entry then entry = {}; pair[i] = entry end
        local label = labels[i]
        local width = widths[i] + 2 * padding
        entry.left, entry.top, entry.right, entry.bottom, entry.label = edge, top, edge + width, bottom, label
        entry.textX = edge + padding
        entry.textY = top + math.floor((bottom - top - h) / 2)
        entry.dotX = nil
        if unread and unread[i] then
            local r = Px(M.Dot, h)
            entry.dotX, entry.dotY, entry.dotR = entry.textX + widths[i] + Px(M.DotGap, h) + r, top + math.floor((bottom - top) / 2), r
        end
        Extent(pair, entry.left, entry.top, entry.right, entry.bottom)
        edge = entry.right
    end
    for i = #labels + 1, #pair do pair[i] = nil end
    return pair
end

-- The tab under x, y (its number), or nil
function M.PairHit(pair, x, y)
    if not x or not y then return nil end
    for i, entry in ipairs(pair) do
        if x >= entry.left and x < entry.right and y >= entry.top and y < entry.bottom then return i end
    end
    return nil
end

-- The colours worked out from the theme's, into tables kept here, one for each use (imgui copies the colour it is given)
local dimmed, footLine, divider = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local function Shade(into, color, scale, alpha)
    into[1], into[2], into[3], into[4] = color[1] * scale, color[2] * scale, color[3] * scale, color[4] * (alpha or 1)
    return into
end
local pointA, pointB = { 0, 0 }, { 0, 0 }
local function Fill(list, left, top, right, bottom, color, radius, flags)
    pointA[1], pointA[2], pointB[1], pointB[2] = left, top, right, bottom
    list:AddRectFilled(pointA, pointB, imgui.GetColorU32(color), radius or 0, flags or 0)
end
-- The label at its place in color, winxi's dark edge; after it the gold dot where the tab has something unread
local dotAt = { 0, 0 }
local function Write(list, entry, color)
    text.Draw(list, entry.textX, entry.textY, color, entry.label, 1)
    if entry.dotX then
        dotAt[1], dotAt[2] = entry.dotX, entry.dotY
        list:AddCircleFilled(dotAt, entry.dotR, imgui.GetColorU32(M.Accent))
    end
end
-- One tab: over the log's own background, the one shown with a line of the Highlight Color along its foot (above
-- the strip's foot line), in from either side; the other's label is dimmed; a faint line in the border colour at
-- its right
local function Inside(list, entry, shown, colors, h)
    local left, top, right, bottom = entry.left, entry.top + 1, entry.right, entry.bottom - 1
    if shown and colors.chosen then
        local inset = Px(M.InsideLine, h)
        Fill(list, left + inset, bottom - Px(M.InsideThick, h), right - 1 - inset, bottom, colors.chosen)
    end
    if colors.border then Fill(list, right - 1, top, right, bottom, Shade(divider, colors.border, 1, 0.45)) end
    Write(list, entry, shown and colors.text or Shade(dimmed, colors.text, 1, 0.75))
end
-- The tabs as PairLayout placed them, the one shown chosen: the strip's foot line in the border colour, then each
-- tab. colors as Draw's, with border (the frame's border colour).
function M.PairDraw(list, pair, chosen, colors)
    local s = pair.strip
    if s and colors.border then Fill(list, s.left + 1, s.bottom - 1, s.right - 1, s.bottom, Shade(footLine, colors.border, 1, 0.6)) end
    for i, entry in ipairs(pair) do Inside(list, entry, i == chosen, colors, pair.height) end
end

-- The expanded log's tabs inline, as Window 2 As Tab's: a strip across the box's top row (box: left, top,
-- right; step: the row's height), the tabs in it from its left side by side, the chosen one (the game's) with the
-- Highlight Color line along its foot, cut off at the box's right. colors as PairDraw's. Their tables are kept here.
local inline, inlineLabels, inlineExtra = {}, {}, { unread = {} }
function M.DrawInline(list, strip, filters, art, colors, measure, left, top, right, step)
    local named = M.Named(strip, filters, art)
    if #named == 0 then return nil end
    local chosen = 0
    for i = #inlineLabels, 1, -1 do inlineLabels[i] = nil end
    for i, entry in ipairs(named) do
        inlineLabels[i] = entry.name
        if entry.tab.selected then chosen = i end
    end
    inlineExtra.left, inlineExtra.right, inlineExtra.step = left, right, step
    M.PairLayout(inline, inlineLabels, left + M.PairLeft, top, measure, inlineExtra)
    M.PairDraw(list, inline, chosen, colors)
    return inline
end
return M
