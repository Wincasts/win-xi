-- The rows for one info panel's own parts, as described rows (winxi 65): its data slots, its separators and
-- where its day and weather icons go. winxi.infopanel.chat_settings lays them out in winchat's Info Panel tab.
-- Every change calls changed(), which invalidates the sampled slot contents and saves.
local imgui = require('imgui')
local widgets = require('winxi.widgets')
local panel = require('winxi.infopanel.panel')
local M = {}
local buffers = setmetatable({}, { __mode = 'k' }) -- each slot's text being edited, by slot (winchat has two panels)
local function Choices(names)
    local list = {}
    for i, name in ipairs(names) do list[i] = { key = i, label = name } end
    return list
end
local alignChoices = Choices(panel.Alignments)
local styleChoices = Choices({ 'Fine', 'Beveled', 'Ornament' })
local placeChoices = Choices(panel.IconPlaces)
local weightSpec = { float = true, format = '%.1fx' }
-- a slot's ids, made once per prefix and slot
local slotIds = {}
local function SlotIds(prefix, i)
    local key = prefix .. i
    local ids = slotIds[key]
    if ids == nil then
        ids = { format = prefix .. 'format' .. i, align = prefix .. 'align' .. i, weight = prefix .. 'weight' .. i,
            field = prefix .. 'field' .. i, divider = 'Add##' .. prefix:gsub('^##', '') .. 'divider' .. i }
        slotIds[key] = ids
    end
    return ids
end
-- One data slot's rows: p.slots[i]; prefix makes its ids apart from the other panel's ('##chatbox.panel.')
function M.Slot(p, i, fields, changed, prefix)
    local s = p.slots[i]
    local ids = SlotIds(prefix, i)
    buffers[s] = buffers[s] or { s.format }
    local buffer = buffers[s]
    if not imgui.IsAnyItemActive() then buffer[1] = s.format end
    widgets.BeginRow('Data Format', 'What this slot shows: your own words, and fields in braces such as {time}.')
    if imgui.InputText(ids.format, buffer, 1024) then s.format = buffer[1]; changed() end
    widgets.EndRow()
    local chosen = widgets.Dropdown('Alignment', 'Where the words sit in the slot.', alignChoices, s.align[1], ids.align)
    if chosen ~= nil then s.align[1] = chosen; changed() end
    if widgets.Slider('Relative Width', 'This slot\'s share of the panel\'s width, against the other two slots.', s.weight, 0.1, 10, ids.weight, weightSpec) then changed() end
    widgets.BeginRow('Add Data', 'Adds a field, such as the time or the weather, to the end of Data Format.')
    if imgui.BeginCombo(ids.field, 'Choose A Field') then
        for _, field in ipairs(fields.All) do
            if imgui.Selectable(field.label .. ids.field .. field.token, false) then
                s.format = s.format .. (s.format ~= '' and '  ' or '') .. '{' .. field.token .. '}'
                buffer[1] = s.format; changed()
            end
            if imgui.IsItemHovered() then imgui.SetTooltip(field.tip) end
        end
        imgui.EndCombo()
    end
    widgets.EndRow()
    if widgets.Action('Add Separator', 'Adds a | to the end of Data Format, drawn as a separator line.', ids.divider) then
        s.format = s.format .. ' | '; buffer[1] = s.format; changed()
    end
end
function M.Separators(p, changed)
    if widgets.Check('Slot Separators', 'Draws a line between the panel\'s three slots.', p.separators, '##chatbox.panel.separators') then changed() end
    local chosen = widgets.Dropdown('Separator Style', 'How the lines between slots, and any | typed in a slot, are drawn.', styleChoices, p.separatorStyle[1], '##chatbox.panel.separatorStyle')
    if chosen ~= nil then p.separatorStyle[1] = chosen; changed() end
    if widgets.Slider('Separator Inset', 'How far the separator lines stop short of the panel\'s top and bottom.', p.separatorInset, 0, 64, '##chatbox.panel.separatorInset', widgets.Pixels) then changed() end
end
local iconRows = {
    { kind = 'day', title = 'Day Icon', token = '{dayicon}' },
    { kind = 'weather', title = 'Weather Icon', token = '{weathericon}' },
}
for _, r in ipairs(iconRows) do
    r.place, r.after, r.x, r.y = r.kind .. 'Place', r.kind .. 'After', r.kind .. 'X', r.kind .. 'Y'
    r.placeSentence = ('Which slot shows the %s, or none. Typing %s in a slot puts it there instead.'):format(r.title:lower(), r.token)
    r.ids = { place = '##chatbox.panel.' .. r.place, after = '##chatbox.panel.' .. r.after,
        x = '##chatbox.panel.' .. r.x, y = '##chatbox.panel.' .. r.y }
end
-- Where the day and weather icons go: a sub-section for each
function M.IconPlacement(p, changed)
    for index, r in ipairs(iconRows) do
        if widgets.SubHeader(r.title, index == 1) then
            local chosen = widgets.Dropdown('Slot', r.placeSentence, placeChoices, p[r.place][1], r.ids.place)
            if chosen ~= nil then p[r.place][1] = chosen; changed() end
            if widgets.Check('After The Words', 'Puts the icon after the slot\'s words instead of before them.', p[r.after], r.ids.after) then changed() end
            if widgets.Slider('Horizontal Offset', 'Moves the icon left or right in its slot.', p[r.x], -128, 128, r.ids.x, widgets.Pixels) then changed() end
            if widgets.Slider('Vertical Offset', 'Moves the icon up or down in its slot.', p[r.y], -128, 128, r.ids.y, widgets.Pixels) then changed() end
        end
    end
    widgets.EndSub()
end
return M
