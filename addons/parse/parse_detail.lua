-- The Breakdown window: one person's abilities for the measure and fight shown. Its words are worked out
-- once a snapshot (Prepare, four times a second at most), and only drawn each frame (Draw).
local imgui = require('imgui')
local bit = require('bit')
local window = require('winxi.window')
local style = require('winxi.style')
local core = require('parse_core')
local view = require('parse_view')
local M = { Name = 'winxi.parse.detail' }
-- The counters a row of the window is not about: the WS and magic tallies are counts beside the damage,
-- already in the WS and spell rows
local bookkeeping = { ws_count = true, ws_hits = true, ws_unknown = true, magic_accuracy = true }
local avoidLabels = { shadows = 'Shadows', anticipated = 'Anticipated', dodged = 'Dodged', parried = 'Parried',
    countered = 'Countered', resisted = 'Resisted' }
local amountLabels = { damage = 'Damage', taken = 'Taken', healing = 'Healed', chains = 'Damage' }
local function Find(snapshot, key, name)
    for _, row in ipairs(snapshot.rows) do if row.key == key then return row end end
    for _, row in ipairs(snapshot.rows) do if name and row.name == name then return row end end
    return nil
end
-- snapshot: as the windows have it (with measure and fightTitle); key and name: whose (the name finds them
-- again where the key has changed, as with Combine Pets); label(key): an ability's name; sample: test data.
-- Returns { key, name, people = { { key, label } }, context, summary, columns, lines = { { words... } },
-- empty } with every word ready.
function M.Prepare(snapshot, key, name, label, sample)
    local measure = view.Measure(snapshot.measure)
    local data = { people = {}, lines = {}, columns = {} }
    for _, row in ipairs(snapshot.rows) do data.people[#data.people + 1] = { key = row.key, label = row.name } end
    local where = snapshot.fightTitle or 'Overall'
    local marker = sample and 'TEST' or snapshot.marker -- HISTORY: a log looked back at
    data.context = (marker and (marker .. '  /  ') or '') .. measure.label .. '  /  ' .. where
    local row = Find(snapshot, key, name)
    if not row then
        data.key, data.name = key, name
        data.summary = ('Nothing recorded for %s in what is shown.'):format(name or 'them')
        data.empty = true
        return data
    end
    data.key, data.name = row.key, row.name
    local job = snapshot.jobShown and view.JobWords(row.job, row.sub, snapshot.jobShown) or ''
    data.summary = ('%s%s %s  /  %.0f%%  /  %s/s'):format(job ~= '' and (job .. '  /  ') or '', view.Thousands(row.damage), measure.lower,
        row.share or 0, row.dps and view.Thousands(row.dps) or '--')
    local list, avoided = {}, {}
    for _, entry in ipairs(core.Abilities(row)) do
        if not bookkeeping[entry.category] then
            list[#list + 1] = entry
            for _, avoid in ipairs(core.Avoids) do if (entry[avoid] or 0) > 0 then avoided[avoid] = true end end
        end
    end
    local columns = { 'Ability', amountLabels[measure.key] or 'Amount', '%', 'Count', 'Average', 'Highest', 'Misses', 'Crits' }
    local extra = {}
    for _, avoid in ipairs(core.Avoids) do
        if avoided[avoid] then extra[#extra + 1] = avoid; columns[#columns + 1] = avoidLabels[avoid] end
    end
    data.columns = columns
    for _, entry in ipairs(list) do
        local words = { label(entry.key) }
        if entry.category == 'burst' then words[1] = words[1] .. ' (Burst)' end
        words[2] = view.Thousands(entry.damage)
        words[3] = row.damage > 0 and ('%.1f%%'):format(entry.damage / row.damage * 100) or '--'
        words[4] = tostring(entry.count)
        words[5] = entry.average and view.Thousands(entry.average) or '--'
        words[6] = view.Thousands(entry.max or 0)
        words[7] = tostring(entry.misses or 0)
        words[8] = tostring(entry.criticals or 0)
        for _, avoid in ipairs(extra) do words[#words + 1] = tostring(entry[avoid] or 0) end
        data.lines[#data.lines + 1] = words
    end
    if #data.lines == 0 then data.empty = true end
    return data
end
local windowStyle = { title = 'Breakdown' }
local current, action = { }, nil
local tableFlags
local placedFor
local comboLabels = {}
local function Content()
    local data = current.data
    local x, y = imgui.GetWindowPos()
    current.pos[1], current.pos[2] = x, y
    -- whose: a choice of everyone in what is shown, and the way to close the window
    if imgui.BeginCombo('##parse.detail.person', data.name or '') then
        for index, person in ipairs(data.people) do
            local id = comboLabels[index]
            if not id or id.label ~= person.label then
                id = { label = person.label, text = person.label .. '##parse.detail.person.' .. index }
                comboLabels[index] = id
            end
            if imgui.Selectable(id.text, person.key == data.key) and person.key ~= data.key then action = person end
        end
        imgui.EndCombo()
    end
    imgui.SameLine()
    if imgui.Button('Close##parse.detail.close') then action = 'close' end
    imgui.TextDisabled(data.context)
    imgui.Text(data.summary)
    if data.empty or #data.columns == 0 then return end
    tableFlags = tableFlags or bit.bor(ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg)
    if imgui.BeginTable('##parse.detail.table', #data.columns, tableFlags) then
        for _, column in ipairs(data.columns) do imgui.TableSetupColumn(column, ImGuiTableColumnFlags_WidthFixed) end
        imgui.TableHeadersRow()
        for _, words in ipairs(data.lines) do
            imgui.TableNextRow()
            for index, text in ipairs(words) do
                imgui.TableSetColumnIndex(index - 1)
                imgui.Text(text)
            end
        end
        imgui.EndTable()
    end
end
-- Once a frame while it is open. pos: the saved { x, y }, the character's (put back when it is another
-- table: another character's settings); open: { true }. Returns 'close', a person picked
-- ({ key, label }), or nil.
function M.Draw(pos, open, data, alpha)
    if not data then return nil end
    imgui.SetNextWindowPos(pos, placedFor ~= pos and ImGuiCond_Always or ImGuiCond_FirstUseEver)
    placedFor = pos
    current.data, current.pos, action = data, pos, nil
    windowStyle.alpha = alpha or 1
    window.Full(M.Name, open, style.TitlelessFlags(), Content, windowStyle)
    current.data = nil
    return action
end
return M
