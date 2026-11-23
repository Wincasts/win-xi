-- Quiet, background-free presentation of the same encounter snapshot.
local imgui = require('imgui')
local bit = require('bit')
local window = require('winxi.window')
local style = require('winxi.style')
local fade = require('winxi.fade')
local fonts = require('winxi.fonts')
local outlined = require('winxi.text')
local values = require('parse_columns')
local organize = require('winxi.organize')
local M = {}
-- Independent visibility from the full view; share its stat labels and formatting.
M.Stats = {
    { key = 'share', option = 'minimalShare', width = 38 },
    { key = 'damage', option = 'minimalDamage', width = 58 },
    { key = 'dps', option = 'minimalDPS', width = 56 },
    { key = 'melee', option = 'minimalMelee', width = 52 },
    { key = 'ranged', option = 'minimalRanged', width = 52 },
    { key = 'magic', option = 'minimalMagic', width = 58 },
    { key = 'ws_count', option = 'minimalWSCount', width = 48 },
    { key = 'ws_accuracy', option = 'minimalWSAccuracy', width = 52 },
    { key = 'ws_unknown', option = 'minimalWSUnknown', width = 48 },
    { key = 'magic_accuracy', option = 'minimalMagicAccuracy', width = 52 },
    { key = 'magic_resists', option = 'minimalMagicResists', width = 48 },
}
local clear = { 0, 0, 0, 0 }
local name = 'winxi.parse.minimal'
local shownWhileOrganizing = { true } -- the window's switch while organizing: shown whatever its own says
organize.SetLabels({ [name] = 'Minimal' })
local foreground = { 0.9, 0.94, 0.97, 1 }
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
-- preview: the snapshot is made-up people (the test preview, or the sample while organizing). While
-- organizing (wxi's Organize) the window shows whatever its switch, Hide When Empty, fade and Lock Window
-- say, labelled, and is dragged where it is to be.
function M.Draw(options, snapshot, preview)
    local organizing = organize.IsActive()
    local wanted = organizing or options.isVisible[1] and not (options.minimalHideEmpty[1] and #snapshot.rows == 0)
    local alpha = options.fadeInOut[1] and fade.Presence(name, wanted) or (wanted and 1 or 0)
    if organizing then alpha = 1 end
    if alpha <= 0.01 then return end
    organize.Place(name, options.minimalPos)
    local flags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoBackground,
        ImGuiWindowFlags_NoScrollbar, ImGuiWindowFlags_NoFocusOnAppearing,
        ImGuiWindowFlags_NoBringToFrontOnFocus)
    local locked = options.minimalLocked[1] and not organizing
    window.Plain(name, organizing and shownWhileOrganizing or options.isVisible, flags, function()
        organize.Label(name)
        options.minimalPos[1], options.minimalPos[2] = imgui.GetWindowPos()
        local font = fonts.Get(options.minimalFontFile)
        if font then imgui.PushFont(font, options.minimalFontSize[1]) end
        local function text(words, color) M.Text(words, color or foreground) end
        imgui.PushStyleVar(ImGuiStyleVar_ItemSpacing, { 4, options.minimalRowSpacing[1] })
        imgui.PushStyleVar(ImGuiStyleVar_CellPadding, { 3, options.minimalRowSpacing[1] / 2 })
        local function number(value) return M.Number(value, options.minimalCompact[1]) end
        if options.minimalSummary[1] then
            text(('%s%s  /  %.0fs  /  %s'):format(
                preview and 'TEST  /  ' or '', number(snapshot.total), snapshot.duration,
                snapshot.running and 'damage' or 'PAUSED'), muted)
        elseif preview or not snapshot.running then
            -- Never disguise test data or a paused encounter when the summary is hidden.
            text(preview and 'TEST' or 'PAUSED', muted)
        end
        local count = math.min(#snapshot.rows, options.minimalRows[1])
        local scale = options.minimalFontSize[1] / 12
        local columns = { { label = 'Actor', width = options.minimalNameWidth[1] * scale } }
        for _, stat in ipairs(M.Stats) do
            if options[stat.option][1] then
                columns[#columns + 1] = { key = stat.key, label = values.Definitions[stat.key].label, width = stat.width * scale }
            end
        end
        if count == 0 then
            text(snapshot.running and 'Waiting for damage' or '/parse resume to record', muted)
        elseif imgui.BeginTable('##parse.minimal.rows', #columns, ImGuiTableFlags_SizingFixedFit) then
            for _, column in ipairs(columns) do
                imgui.TableSetupColumn(column.label, ImGuiTableColumnFlags_WidthFixed, column.width)
            end
            for i = 1, count do
                local row = snapshot.rows[i]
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
                    elseif options.minimalRanks[1] then text = i .. '. ' .. text end
                    if column.key then
                        local x = imgui.GetCursorPosX()
                        imgui.SetCursorPosX(x + math.max(0, column.width - imgui.CalcTextSize(text)))
                    end
                    M.Text(text, foreground)
                end
            end
            imgui.EndTable()
        end
        if options.minimalMore[1] and #snapshot.rows > count then text((' +%d more'):format(#snapshot.rows - count), muted) end
        imgui.PopStyleVar(2)
        if font then imgui.PopFont() end
        organize.Track(name, options.minimalPos)
    end, { padding = 2, fontSize = options.minimalFontSize[1], alpha = alpha * options.minimalOpacity[1],
        background = clear, border = clear, textColor = { 0.9, 0.94, 0.97, 1 }, shadow = false,
        locked = locked, clickThrough = locked }) -- Lock Window, let go while organizing
end
return M
