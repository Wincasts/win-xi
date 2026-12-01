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
-- Where an icon goes: a slot, or none. panel.IconPlaces has two that place nothing here (Hidden and Native, the
-- second from the clock this panel came from); the list shows one, None, and a saved Native reads as it.
local placeChoices = { { key = 1, label = 'None' } }
for i = 3, #panel.IconPlaces do placeChoices[#placeChoices + 1] = { key = i, label = panel.IconPlaces[i] } end
local fieldChoices -- Choose A Field, then every field: made once
local function FieldChoices(fields)
    if fieldChoices == nil then
        fieldChoices = { { key = 0, label = 'Choose A Field' } }
        for i, field in ipairs(fields.All) do fieldChoices[i + 1] = { key = i, label = field.label } end
    end
    return fieldChoices
end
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
    local added = widgets.Dropdown('Add Data', 'Adds a field, such as the time, to the end of Data Format.', FieldChoices(fields), 0, ids.field)
    local field = added and fields.All[added]
    if field then
        s.format = s.format .. (s.format ~= '' and '  ' or '') .. '{' .. field.token .. '}'
        buffer[1] = s.format; changed()
    end
    if widgets.Action('Add Separator', 'Adds a | to the end of Data Format, drawn as a separator line.', ids.divider) then
        s.format = s.format .. ' | '; buffer[1] = s.format; changed()
    end
end
function M.Separators(p, changed)
    if widgets.Check('Slot Separators', 'Draws a line between the panel\'s three slots.', p.separators, '##chatbox.panel.separators') then changed() end
    local chosen = widgets.Dropdown('Separator Style', 'How the lines between slots, and any | you type, are drawn.', styleChoices, p.separatorStyle[1], '##chatbox.panel.separatorStyle')
    if chosen ~= nil then p.separatorStyle[1] = chosen; changed() end
    if widgets.Slider('Separator Inset', 'How far the separator lines stop short of the panel\'s top and bottom.', p.separatorInset, 0, 64, '##chatbox.panel.separatorInset', widgets.Pixels) then changed() end
end
local iconRows = {
    { kind = 'day', title = 'Day Icon', token = '{dayicon}' },
    { kind = 'weather', title = 'Weather Icon', token = '{weathericon}' },
}
for _, r in ipairs(iconRows) do
    r.place, r.after, r.x, r.y = r.kind .. 'Place', r.kind .. 'After', r.kind .. 'X', r.kind .. 'Y'
    r.placeSentence = ('Which slot shows the %s, or none.'):format(r.title:lower())
    r.ids = { place = '##chatbox.panel.' .. r.place, after = '##chatbox.panel.' .. r.after,
        x = '##chatbox.panel.' .. r.x, y = '##chatbox.panel.' .. r.y }
end
-- Where the day and weather icons go: a sub-section for each
local placed = { format = '%d px' } -- the rows under Slot
function M.IconPlacement(p, changed)
    for index, r in ipairs(iconRows) do
        if widgets.SubHeader(r.title, index == 1) then
            local place = p[r.place][1]
            local chosen = widgets.Dropdown('Slot', r.placeSentence, placeChoices, place < 3 and 1 or place, r.ids.place)
            if chosen ~= nil then p[r.place][1] = chosen; changed() end
            placed.parent = place >= 3 -- the rest is the icon's place in its slot: greyed with no slot
            if widgets.Check('After The Words', 'Puts the icon after the slot\'s words instead of before them.', p[r.after], r.ids.after, placed) then changed() end
            if widgets.Slider('Horizontal Offset', 'Moves the icon left or right in its slot.', p[r.x], -128, 128, r.ids.x, placed) then changed() end
            if widgets.Slider('Vertical Offset', 'Moves the icon up or down in its slot.', p[r.y], -128, 128, r.ids.y, placed) then changed() end
        end
    end
    widgets.EndSub()
end
return M
