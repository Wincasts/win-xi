-- The pieces every info panel tooltip is drawn with, so the four look alike: a title in the text's colour,
-- facts as two columns with the labels dim, sections under a line and a dim heading, and tables of aligned
-- columns. Drawn every frame while hovered: nothing here makes a table as it draws.
--
--   tips.Duration(seconds)               a wait in words, its two largest units, a zero second one left out:
--                                        '2d 4h', '1d', '4h 12m', '1h', '12m', 'under 1m' (the timers' and
--                                        the next day's, in the tooltips and /winchat timers alike)
--   tips.Gap(imgui)                      the room between two columns: two spaces, at least 8 pixels
--   tips.Title(imgui, text)              the first line
--   tips.Pairs(imgui, pairs, style)      { { label, value }, ... }: the labels in style.dim, the values in a
--                                        column of their own past the widest label
--   tips.Heading(imgui, text, style)     a section: a line across, then its heading in style.dim
--   tips.Table(imgui, rows, style, spec) rows of cells ({ 'Today', 'Windsday 30', '50%', 'Clear skies' }), each
--                                        column as wide as its widest cell (a column with nothing in it takes no
--                                        room); spec (made once): dim[i] that column in style.dim, right[i]
--                                        its cells to the right, tight[i] one space before it, not the gap
--   tips.Card(imgui, card, style)        the day's and the weather's tooltips: title, pairs, then the
--                                        forecast (heading, then rows in a table or one line) where there is one
local M = {}

function M.Duration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local days, hours, minutes = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
    if days > 0 then return hours > 0 and ('%dd %dh'):format(days, hours) or ('%dd'):format(days) end
    if hours > 0 then return minutes > 0 and ('%dh %dm'):format(hours, minutes) or ('%dh'):format(hours) end
    if minutes > 0 then return ('%dm'):format(minutes) end
    return 'under 1m'
end

function M.Gap(imgui)
    return math.max(8, (imgui.CalcTextSize('  ')))
end

function M.Title(imgui, text)
    imgui.Text(text)
end

local function Dim(imgui, text, color)
    if color then imgui.PushStyleColor(ImGuiCol_Text, color) end
    imgui.Text(text)
    if color then imgui.PopStyleColor() end
end
M.Dim = Dim

function M.Pairs(imgui, pairs, style)
    if not pairs or #pairs == 0 then return end
    local left, widest = imgui.GetCursorPosX(), 0
    for _, pair in ipairs(pairs) do widest = math.max(widest, (imgui.CalcTextSize(pair[1]))) end
    local column = left + widest + M.Gap(imgui)
    for _, pair in ipairs(pairs) do
        imgui.SetCursorPosX(left)
        Dim(imgui, pair[1], style and style.dim)
        imgui.SameLine()
        imgui.SetCursorPosX(column)
        imgui.Text(pair[2])
    end
end

function M.Heading(imgui, text, style)
    imgui.Separator()
    Dim(imgui, text, style and style.dim)
end

local widths = {}
function M.Table(imgui, rows, style, spec)
    spec = spec or {}
    local columns = 0
    for i = 1, #widths do widths[i] = 0 end
    for _, row in ipairs(rows) do
        for i, cell in ipairs(row) do
            widths[i] = math.max(widths[i] or 0, cell ~= '' and (imgui.CalcTextSize(cell)) or 0)
            if i > columns then columns = i end
        end
    end
    local gap, space = M.Gap(imgui), (imgui.CalcTextSize(' '))
    local left = imgui.GetCursorPosX()
    for _, row in ipairs(rows) do
        local x, drawn = left, false
        for i = 1, columns do
            if widths[i] > 0 then
                if x > left then x = x + (spec.tight and spec.tight[i] and space or gap) end
                local cell = row[i]
                if cell and cell ~= '' then
                    if drawn then imgui.SameLine() end
                    drawn = true
                    imgui.SetCursorPosX(spec.right and spec.right[i] and x + widths[i] - (imgui.CalcTextSize(cell)) or x)
                    Dim(imgui, cell, spec.dim and spec.dim[i] and style and style.dim or nil)
                end
                x = x + widths[i]
            end
        end
    end
end

-- The forecast's columns: when (dim), the day, then each weather's chance (to the right) and its name
local forecastSpec = { dim = { true }, right = { [3] = true, [5] = true, [7] = true }, tight = { [4] = true, [6] = true, [8] = true } }
M.ForecastSpec = forecastSpec

function M.Card(imgui, card, style)
    M.Title(imgui, card.title)
    M.Pairs(imgui, card.pairs, style)
    local forecast = card.forecast
    if forecast then
        M.Heading(imgui, forecast.heading, style)
        if forecast.line then imgui.Text(forecast.line)
        else M.Table(imgui, forecast.rows, style, forecastSpec) end
    end
end

return M
