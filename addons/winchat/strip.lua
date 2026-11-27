-- The expanded log's tabs, drawn as winxi's buttons along the top of the log. uihook measures the game's tab
-- strip as it is drawn and, asked, leaves it undrawn; which tabs there are, their order and which is chosen
-- are the game's, read from that strip, and choosing one (Square, the arrows) is still the game's. The game
-- draws each tab not chosen only its first 30 units wide, the next one over the rest; these are all whole,
-- side by side from where the game's strip starts, as wide as the longest name needs (all the same width,
-- as the game's), narrowed only to fit the log. Each is flat, as Tab Style Inside Strip's: rounded at the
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
-- One button: the background under it (where there is one), the button's colour or the chosen one, its name
-- centred with winxi's dark edge, cut to what fits
local function Button(list, left, top, right, bottom, name, chosen, colors, measure, rounding)
    local a, b = { left, top }, { right, bottom }
    local radius = math.floor(math.min(rounding, (bottom - top) / 2, (right - left) / 2))
    if colors.background then list:AddRectFilled(a, b, imgui.GetColorU32(colors.background), radius) end
    list:AddRectFilled(a, b, imgui.GetColorU32(chosen and colors.chosen or colors.button), radius)
    local label = M.Fit(name, right - left - 2 * M.Inset, measure)
    local width, height = measure(label)
    text.Draw(list, left + (right - left - width) / 2, top + (bottom - top - height) / 2, colors.text, label, 1)
end
-- One of the expanded log's tabs, as Tab Style Inside Strip's: the log's background under it (where there is one),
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

-- Window 2 As Tab: the compact log's two tabs, Window 1 and Window 2, at its frame's top left (the title, at the
-- frame's right, kept clear), in one of four Tab Styles: Folder Tabs, joined to the frame's top; Inside Strip, in a
-- strip across the box's first row; Pills, floating rounder above it with the count as a badge; Buttons, the expanded
-- log's buttons. Pure but for the drawing: Style, Label, Count, PairLayout, PairBadges and PairHit are the tests'.
M.PairPadding, M.PairInset, M.PairLeft = 6, 3, 4 -- Buttons: either side of a name, above and below it, in from the box's left
M.UnreadMost = 99
M.Styles = { 'Folder Tabs', 'Inside Strip', 'Pills', 'Buttons' }
M.DefaultStyle = 'Folder Tabs'
M.Accent = { 0.94, 0.78, 0.38, 1 } -- the count's gold, in a label and as the pills' badge
M.BadgeInk, M.BadgeScale = { 0.1, 0.1, 0.14, 1 }, 0.85 -- the badge's dark text, and its font of the tabs'
-- Each style's sizes in pixels at a 10 px label, grown with the label's height (Px): padding either side of a name,
-- above and below it, the gap between tabs, how far in from the box's left the first starts, how much taller the
-- tab shown stands (Folder Tabs) or how far above the frame the feet are (Pills), the corners' radius
M.InsideThick = 1 -- Inside Strip: how thick its Highlight Color line is
M.InsideLine = 4 -- Inside Strip: how far in from a tab's sides its Highlight Color line stops
M.Folder = { padding = 7, above = 4, below = 3, gap = 2, left = 6, lift = 2, radius = 4, line = 2 }
M.Inside = { padding = 8 }
M.Pills = { padding = 8, inset = 3, gap = 5, lift = 2, badgePadding = 3 }
-- imgui's corner flags (ImDrawFlags, 1.82 on): the top two, and the top left alone
local TOP, TOP_LEFT = ImDrawFlags_RoundCornersTop or 0x30, ImDrawFlags_RoundCornersTopLeft or 0x10

local function Px(n, height) return math.max(1, math.floor(n * (height or 10) / 10 + 0.5)) end
M.Px = Px

-- The style saved, or Folder Tabs for one not known
function M.Style(value)
    for _, style in ipairs(M.Styles) do if value == style then return style end end
    return M.DefaultStyle
end

-- A tab's unread count as it is written, '3' or '99+'; none, nil
function M.Count(unread)
    unread = tonumber(unread) or 0
    if unread < 1 then return nil end
    return unread > M.UnreadMost and (M.UnreadMost .. '+') or tostring(math.floor(unread))
end

-- A tab's name with the messages it has had since it was last shown, '(3)', capped at '(99+)'; none, the name
function M.Label(name, unread)
    local count = M.Count(unread)
    if not count then return name end
    return ('%s (%s)'):format(name, count)
end

-- The places of everything drawn, kept on pair as its left, top, right and bottom: what the clip covers, and its top
-- the topmost y drawn, which the game's menus are asked down to
local function Extent(pair, left, top, right, bottom)
    pair.left, pair.top = math.min(pair.left or left, left), math.min(pair.top or top, top)
    pair.right, pair.bottom = math.max(pair.right or right, right), math.max(pair.bottom or bottom, bottom)
end

-- The tabs' places, into pair (one table each, kept and filled afresh), labels the names to show (Pills: without the
-- count, which is its badge), all standing on foot (the frame's top). Buttons (and no style): each as wide as its
-- label needs and PairPadding either side, all one height (the tallest label and PairInset above and below), Gap
-- apart, the first starting at left. The others take extra: left and right (the box's edges), step (a chat row's
-- height), chosen (the tab shown) and counts (each tab's Count, or nil):
-- Folder Tabs: Folder's padding, Folder.left in from the box's left, Folder.gap apart, their feet a pixel into the
--   frame's top (drawn over by its border, so no gap shows), the one shown Folder.lift taller;
-- Inside Strip: the strip (pair.strip) across the box's top, a row tall; the tabs in it from its left, full height;
-- Pills: as Buttons with Pills' padding, inset and gap, their feet Pills.lift above the frame.
-- Sets left, top, right, bottom, label, count, head and textX, textY (where the label is written) on each, and
-- pair.style, pair.height (the tallest label's) and its extent; returns pair.
function M.PairLayout(pair, labels, left, foot, measure, style, extra)
    style = style or 'Buttons'
    local tallest, widths = 0, pair.widths or {}
    pair.widths, pair.style, pair.left, pair.top, pair.right, pair.bottom = widths, style, nil, nil, nil, nil
    for i, label in ipairs(labels) do
        local width, height = measure(label)
        widths[i] = width
        tallest = math.max(tallest, height or 0)
    end
    local h = tallest
    pair.height = h
    local padding, gap, top, bottom, edge = M.PairPadding, M.Gap, foot - h - 2 * M.PairInset, foot, left
    local counts, boxLeft = extra and extra.counts, extra and extra.left or (left - M.PairLeft)
    if style == 'Folder Tabs' then
        local f = M.Folder
        padding, gap, top, bottom, edge = Px(f.padding, h), Px(f.gap, h), foot - h - Px(f.above, h) - Px(f.below, h), foot + 1, boxLeft + Px(f.left, h)
    elseif style == 'Inside Strip' then
        local step = extra and extra.step or (h + 4)
        local s = pair.strip or {}
        pair.strip, s.left, s.top, s.right, s.bottom = s, boxLeft, foot, extra and extra.right or boxLeft, foot + step
        padding, gap, top, bottom, edge = Px(M.Inside.padding, h), 0, foot, foot + step, boxLeft + 1
        Extent(pair, s.left, s.top, s.right, s.bottom)
    elseif style == 'Pills' then
        local p = M.Pills
        padding, gap = Px(p.padding, h), Px(p.gap, h)
        bottom = foot - Px(p.lift, h)
        top = bottom - h - 2 * Px(p.inset, h)
    end
    if style ~= 'Inside Strip' then pair.strip = nil end
    for i = 1, #labels do
        local entry = pair[i]
        if not entry then entry = {}; pair[i] = entry end
        local label, count = labels[i], counts and counts[i] or nil
        local width = widths[i] + 2 * padding
        entry.left, entry.top, entry.right, entry.bottom, entry.label = edge, top, edge + width, bottom, label
        if style == 'Folder Tabs' and extra and extra.chosen == i then entry.top = top - Px(M.Folder.lift, h) end
        entry.count, entry.head, entry.badged = count, nil, false
        -- the label with its count, '(12)', written in two: the name, then the count in the gold (not on Buttons or Pills)
        if count and style ~= 'Buttons' and style ~= 'Pills' then
            local tail = ' (' .. count .. ')'
            if label:sub(-#tail) == tail then entry.head = label:sub(1, #label - #tail) end
        end
        entry.tailX = entry.head and (measure(entry.head .. ' ')) or 0
        entry.textX = edge + padding
        if style == 'Folder Tabs' then entry.textY = foot - Px(M.Folder.below, h) - h -- the one baseline, the shown tab taller above it
        elseif style == 'Buttons' then entry.textY = top + M.PairInset
        else entry.textY = top + math.floor((bottom - top - h) / 2) end
        Extent(pair, entry.left, entry.top, entry.right, entry.bottom)
        edge = entry.right + gap
    end
    for i = #labels + 1, #pair do pair[i] = nil end
    if not pair.left then pair.left, pair.top, pair.right, pair.bottom = left, foot, left, foot end
    return pair
end

-- Pills: each count's badge (entry.badge, entry.badged), in the badge's font (measure): fully rounded, its text's
-- height and a pixel above and below tall, Pills.badgePadding either side and never narrower than tall, centred on
-- the tab's top-right corner; the tab's own place unchanged, the pair's extent grown to cover it. Not hit-tested.
function M.PairBadges(pair, measure)
    for _, entry in ipairs(pair) do
        entry.badged = false
        if entry.count then
            local width, height = measure(entry.count)
            height = height or 0
            local tall = height + 2
            local wide = math.max(tall, width + 2 * Px(M.Pills.badgePadding, height))
            local b = entry.badge or {}
            entry.badge, entry.badged = b, true
            b.left, b.top = math.floor(entry.right - wide / 2 + 0.5), math.floor(entry.top - tall / 2 + 0.5)
            b.right, b.bottom = b.left + wide, b.top + tall
            b.textX, b.textY = b.left + math.floor((wide - width) / 2 + 0.5), b.top + 1
            Extent(pair, b.left, b.top, b.right, b.bottom)
        end
    end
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
local darker, dimmed, faint, lighter = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local footLine, divider = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local fallbackBackground = { 0, 0, 0, 0.8 }
local function Shade(into, color, scale, alpha)
    into[1], into[2], into[3], into[4] = color[1] * scale, color[2] * scale, color[3] * scale, color[4] * (alpha or 1)
    return into
end
local function Lighten(into, color, by)
    into[1], into[2], into[3], into[4] = color[1] + (1 - color[1]) * by, color[2] + (1 - color[2]) * by, color[3] + (1 - color[3]) * by, color[4]
    return into
end
local pointA, pointB, corner = { 0, 0 }, { 0, 0 }, { 0, 0 }
local function Fill(list, left, top, right, bottom, color, radius, flags)
    pointA[1], pointA[2], pointB[1], pointB[2] = left, top, right, bottom
    list:AddRectFilled(pointA, pointB, imgui.GetColorU32(color), radius or 0, flags or 0)
end
local function WindowRounding()
    local style = imgui.GetStyle and imgui.GetStyle()
    return style and tonumber(style.WindowRounding) or 0
end
-- The label at its place: the name in color, the count after it in the gold where it has one, winxi's dark edge
local function Write(list, entry, color)
    if entry.head then
        text.Draw(list, entry.textX, entry.textY, color, entry.head, 1)
        text.Draw(list, entry.textX + entry.tailX, entry.textY, M.Accent, '(' .. entry.count .. ')', 1)
    else
        text.Draw(list, entry.textX, entry.textY, color, entry.label, 1)
    end
end
-- Folder Tabs: the background (the window's for the tab shown, darker for the other), its top corners rounded; the
-- frame's border colour round its left, top and right (a path, none along the foot); the shown one's Highlight
-- Color line along its top inside it, and its label in the text colour, the other's dimmed
local function Folder(list, entry, shown, colors, h)
    local background = colors.background or fallbackBackground
    local radius = Px(M.Folder.radius, h)
    local left, top, right, bottom = entry.left, entry.top, entry.right, entry.bottom
    Fill(list, left, top, right, bottom, shown and background or Shade(darker, background, 0.7), radius, TOP)
    if colors.border and list.PathLineTo then
        local l, t, r = left + 0.5, top + 0.5, right - 0.5
        corner[1], corner[2] = l, bottom
        list:PathLineTo(corner)
        corner[1], corner[2] = l + radius, t + radius
        list:PathArcToFast(corner, radius, 6, 9)
        corner[1], corner[2] = r - radius, t + radius
        list:PathArcToFast(corner, radius, 9, 12)
        corner[1], corner[2] = r, bottom
        list:PathLineTo(corner)
        list:PathStroke(imgui.GetColorU32(colors.border), 0, 1)
    end
    if shown and colors.chosen then Fill(list, left + 1, top + 1, right - 1, top + 1 + Px(M.Folder.line, h), colors.chosen, math.max(0, radius - 1), TOP) end
    Write(list, entry, shown and colors.text or Shade(dimmed, colors.text, 1, 0.75))
end
-- Inside Strip, one tab: over the log's own background, the one shown with a line of the Highlight Color along its
-- foot (above the strip's foot line), half its padding in from either side; the other's label is dimmed; a faint
-- line in the border colour at its right
local function Inside(list, entry, shown, colors, first, h)
    local left, top, right, bottom = entry.left, entry.top + 1, entry.right, entry.bottom - 1
    if shown and colors.chosen then
        local inset = Px(M.InsideLine, h)
        Fill(list, left + inset, bottom - Px(M.InsideThick, h), right - 1 - inset, bottom, colors.chosen)
    end
    if colors.border then Fill(list, right - 1, top, right, bottom, Shade(divider, colors.border, 1, 0.45)) end
    Write(list, entry, shown and colors.text or Shade(dimmed, colors.text, 1, 0.75))
end
-- Pills: fully rounded; the background darker for the tab not shown, the Highlight Color over it for the one shown;
-- a pixel's outline, the border colour faded or the Highlight Color lightened
local function Pill(list, entry, shown, colors)
    local background = colors.background or fallbackBackground
    local left, top, right, bottom = entry.left, entry.top, entry.right, entry.bottom
    local radius = (bottom - top) / 2
    if shown then
        Fill(list, left, top, right, bottom, background, radius)
        if colors.chosen then Fill(list, left, top, right, bottom, colors.chosen, radius) end
    else
        Fill(list, left, top, right, bottom, Shade(darker, background, 0.7), radius)
    end
    local outline = shown and colors.chosen and Lighten(lighter, colors.chosen, 0.35) or colors.border and Shade(faint, colors.border, 1, 0.7)
    if outline then
        pointA[1], pointA[2], pointB[1], pointB[2] = left, top, right, bottom
        list:AddRect(pointA, pointB, imgui.GetColorU32(outline), radius, 0, 1)
    end
    Write(list, entry, colors.text)
end
-- The tabs as PairLayout placed them in its style (or style), the one shown chosen. colors as Draw's, with border
-- (the frame's border colour) for the styles that outline. Pills' badges are drawn after, in their font (BadgeDraw).
function M.PairDraw(list, pair, chosen, colors, measure, style)
    style = style or pair.style or 'Buttons'
    if style == 'Folder Tabs' then
        -- the tab not shown first, so the shown one's outline is drawn over where they meet
        for i, entry in ipairs(pair) do if i ~= chosen then Folder(list, entry, false, colors, pair.height) end end
        if pair[chosen] then Folder(list, pair[chosen], true, colors, pair.height) end
    elseif style == 'Inside Strip' then
        local s = pair.strip
        if s then
            if colors.border then Fill(list, s.left + 1, s.bottom - 1, s.right - 1, s.bottom, Shade(footLine, colors.border, 1, 0.6)) end
        end
        for i, entry in ipairs(pair) do Inside(list, entry, i == chosen, colors, i == 1, pair.height) end
    elseif style == 'Pills' then
        for i, entry in ipairs(pair) do Pill(list, entry, i == chosen, colors) end
    else
        local rounding = Rounding()
        for i, entry in ipairs(pair) do
            Button(list, entry.left, entry.top, entry.right, entry.bottom, entry.label, i == chosen, colors, measure, rounding)
        end
    end
end

-- Pills' badges as PairBadges placed them: the gold, fully rounded, the count in dark text with no edge, in the
-- badge's font (pushed by the caller)
function M.BadgeDraw(list, pair)
    for _, entry in ipairs(pair) do
        local b = entry.badged and entry.badge
        if b then
            Fill(list, b.left, b.top, b.right, b.bottom, M.Accent, (b.bottom - b.top) / 2)
            text.Draw(list, b.textX, b.textY, M.BadgeInk, entry.count, 0)
        end
    end
end
-- The expanded log's tabs inline, as Tab Style Inside Strip's: a strip across the box's top row (box: left, top,
-- right; step: the row's height), the tabs in it from its left side by side, the chosen one (the game's) with the
-- Highlight Color line along its foot, cut off at the box's right. colors as PairDraw's. Their tables are kept here.
local inline, inlineLabels, inlineExtra = {}, {}, { counts = {} }
function M.DrawInline(list, strip, filters, art, colors, measure, left, top, right, step)
    local named = M.Named(strip, filters, art)
    if #named == 0 then return nil end
    local chosen = 0
    for i = #inlineLabels, 1, -1 do inlineLabels[i] = nil end
    for i, entry in ipairs(named) do
        inlineLabels[i] = entry.name
        if entry.tab.selected then chosen = i end
    end
    inlineExtra.left, inlineExtra.right, inlineExtra.step, inlineExtra.chosen = left, right, step, chosen
    M.PairLayout(inline, inlineLabels, left + M.PairLeft, top, measure, 'Inside Strip', inlineExtra)
    M.PairDraw(list, inline, chosen, colors, measure, 'Inside Strip')
    return inline
end
return M
