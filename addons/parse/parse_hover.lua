-- Hover Details: a person's whole figures in a small tooltip, when the mouse rests on their row.
-- Lines (pure) turns one person's figures (Core:Person) into the tooltip's lines, once each time the
-- person hovered or the snapshot changes; Draw only draws them, in winxi's tooltip (Winxi Theme's).
-- Nothing that is zero or unknown gets a line.
local core = require('parse_core')
local view = require('parse_view')
local M = {}
M.Rest = 0.25 -- seconds the mouse rests on a row before the details show
-- The counters that are not amounts of their own (already in the WS and spell lines)
local bookkeeping = { ws_count = true, ws_hits = true, ws_unknown = true, magic_accuracy = true }
local unnamed = { melee = true, ranged = true, counter = true, spikes = true, retaliation = true, additional = true }
local avoidLabels = { shadows = 'Shadows', anticipated = 'Anticipated', dodged = 'Dodged', parried = 'Parried',
    countered = 'Countered', resisted = 'Resisted' }
local function n(value) return view.Thousands(value) end
local function pct(value) return ('%.1f%%'):format(value) end
-- words joined by wide gaps, those that are nil left out
local function join(...)
    local parts = {}
    for i = 1, select('#', ...) do
        local part = select(i, ...)
        if part and part ~= '' then parts[#parts + 1] = part end
    end
    return table.concat(parts, '   ')
end
local function stat(book, category) return book.categories[category] end
-- The single biggest of a ledger's abilities: amount and key
local function biggest(book)
    local best, key = 0, nil
    for abilityKey, s in pairs(book.abilities) do
        local category = core.AbilityParts(abilityKey)
        if not bookkeeping[category] and (s.max or 0) > best then best, key = s.max, abilityKey end
    end
    return best, key
end
-- person: Core:Person's; info: { name, job (its words, written after the name; nil for none), mine, duration, label = function(abilityKey), fightLabel, sample, marker,
-- top (how many top abilities, 4) }. Returns { lines = { { kind, label, value } }, name, mine }: kind
-- 'name', 'row' (label at left, value at right), 'gap', or 'note' (dim, alone).
function M.Lines(person, info)
    local lines = {}
    local label = info.label or function(key) return key end
    local duration = info.duration or 0
    local function row(left, value) if value and value ~= '' then lines[#lines + 1] = { kind = 'row', label = left, value = value } end end
    local function gap() if #lines > 0 and lines[#lines].kind ~= 'gap' then lines[#lines + 1] = { kind = 'gap' } end end
    local function perSecond(amount) return duration > 0 and amount > 0 and n(amount / duration) or nil end
    lines[1] = { kind = 'name', label = (info.name or '?') .. (info.job and info.job ~= '' and ('  ' .. info.job) or '') }
    -- damage dealt
    local dealt = person.dealt
    if dealt.damage > 0 then
        gap()
        row('Damage', n(dealt.damage))
        if person.dealtTotal > 0 then row('Share', pct(dealt.damage / person.dealtTotal * 100)) end
        row('Per Second', perSecond(dealt.damage))
        local best, key = biggest(dealt)
        if best > 0 then row('Highest Hit', join(n(best), label(key))) end
    end
    -- by kind
    local kinds = #lines
    gap()
    local function rate(s) local r = s and core.Rate(s); return r and (pct(r) .. ' hit') or nil end
    local function crit(s) return s and s.hits > 0 and s.criticals > 0 and (pct(s.criticals / s.hits * 100) .. ' crit') or nil end
    for _, kind in ipairs({ { 'melee', 'Melee' }, { 'ranged', 'Ranged' } }) do
        local s = stat(dealt, kind[1])
        if s and (s.damage > 0 or s.hits + s.misses > 0) then
            row(kind[2], join(s.damage > 0 and n(s.damage) or nil, rate(s), crit(s)))
        end
    end
    local ws = stat(dealt, 'ws')
    if ws and ws.damage > 0 then
        local counted = stat(dealt, 'ws_count')
        local count = counted and counted.count or ws.count
        local average = core.Average(ws)
        row('Weapon Skills', join(n(ws.damage), 'x' .. count, average and ('avg ' .. n(average)) or nil, ws.max > 0 and ('top ' .. n(ws.max)) or nil))
    end
    local spell, accuracy = stat(dealt, 'spell'), stat(dealt, 'magic_accuracy')
    local land = accuracy and core.Rate(accuracy)
    if (spell and spell.damage > 0) or land then
        row('Magic', join(spell and spell.damage > 0 and n(spell.damage) or nil, land and (pct(land) .. ' land') or nil,
            accuracy and accuracy.misses > 0 and (accuracy.misses .. (accuracy.misses == 1 and ' resist' or ' resists')) or nil))
    end
    for _, kind in ipairs({ { 'burst', 'Magic Bursts' }, { 'skillchain', 'Skillchains' } }) do
        local s = stat(dealt, kind[1])
        if s and s.damage > 0 then row(kind[2], join(n(s.damage), 'x' .. s.count)) end
    end
    for _, kind in ipairs({ { 'ability', 'Abilities' }, { 'pet_ability', 'Pet Abilities' } }) do
        local s = stat(dealt, kind[1])
        if s and s.damage > 0 then row(kind[2], n(s.damage)) end
    end
    local other = 0
    for _, category in ipairs({ 'additional', 'counter', 'spikes', 'retaliation' }) do
        local s = stat(dealt, category)
        if s then other = other + s.damage end
    end
    if other > 0 then row('Other', n(other)) end
    if dealt.pet > 0 then row('From Pets', n(dealt.pet)) end
    if #lines == kinds + 1 then lines[#lines] = nil end
    -- the biggest abilities by name (swings, shots, counters and the like are in the lines above)
    local list = {}
    for key, s in pairs(dealt.abilities) do
        local category = core.AbilityParts(key)
        if not bookkeeping[category] and not unnamed[category] and s.damage > 0 then list[#list + 1] = { key = key, damage = s.damage } end
    end
    table.sort(list, function(a, b) return a.damage == b.damage and a.key < b.key or a.damage > b.damage end)
    if #list > 1 then
        gap()
        for i = 1, math.min(#list, info.top or 4) do row(label(list[i].key), n(list[i].damage)) end
    end
    -- damage taken
    local taken = person.taken
    local avoided = {}
    local misses = 0
    for _, s in pairs(taken.categories) do
        misses = misses + s.misses
        for _, avoid in ipairs(core.Avoids) do avoided[avoid] = (avoided[avoid] or 0) + (s[avoid] or 0) end
    end
    if taken.damage > 0 or misses > 0 or next(avoided) then
        local start = #lines
        gap()
        row('Taken', taken.damage > 0 and n(taken.damage) or nil)
        row('Taken Per Second', perSecond(taken.damage))
        if misses > 0 then row('Enemy Misses', tostring(misses)) end
        for _, avoid in ipairs(core.Avoids) do
            if avoided[avoid] > 0 then row(avoidLabels[avoid], tostring(avoided[avoid])) end
        end
        if #lines == start + 1 then lines[#lines] = nil end
    end
    -- healing
    local healing = person.healing
    if healing.damage > 0 then
        gap()
        row('Healed', n(healing.damage))
        row('Healed Per Second', perSecond(healing.damage))
        local best, key = biggest(healing)
        if best > 0 then row('Biggest Heal', join(n(best), label(key))) end
    end
    -- which: a fight, test data, a log looked back at (info.marker, HISTORY)
    local marker = info.sample and 'TEST' or info.marker
    if info.fightLabel or marker then
        gap()
        if info.fightLabel then lines[#lines + 1] = { kind = 'note', label = info.fightLabel } end
        if marker then lines[#lines + 1] = { kind = 'note', label = marker } end
    end
    if lines[#lines].kind == 'gap' then lines[#lines] = nil end
    return { lines = lines, name = info.name, mine = info.mine == true }
end
local foreground = { 0.933, 0.957, 0.973, 1 }
local muted = { 0.725, 0.776, 0.820, 1 }
local dim = { 0.624, 0.690, 0.741, 0.85 }
local gapSize = { 1, 3 }
-- data: Lines'; tooltip: winxi.tooltip; font and size: the Minimal font and its size over a minimal view
-- (nil: the tooltip's own); mineColor: Your Row Colour. The label column's width is measured once a size.
local imgui
function M.Draw(data, tooltip, font, size, mineColor)
    imgui = imgui or require('imgui') -- only to draw: Lines stays pure
    if not data or not tooltip.Begin() then return false end
    if size then imgui.PushFont(font, size) end
    local key = size or 0
    if data.widthFor ~= key then
        local width = 0
        for _, line in ipairs(data.lines) do
            if line.kind == 'row' then width = math.max(width, (imgui.CalcTextSize(line.label))) end
        end
        data.width, data.widthFor = width, key
    end
    local column = data.width + math.floor((size or 14) * 1.2)
    for _, line in ipairs(data.lines) do
        if line.kind == 'name' then
            imgui.TextColored(data.mine and mineColor or foreground, line.label)
        elseif line.kind == 'row' then
            local x = imgui.GetCursorPosX()
            imgui.TextColored(muted, line.label)
            imgui.SameLine((x or 0) + column)
            imgui.TextColored(foreground, line.value)
        elseif line.kind == 'gap' then
            imgui.Dummy(gapSize)
        else
            imgui.TextColored(dim, line.label)
        end
    end
    if size then imgui.PopFont() end
    tooltip.End()
    return true
end
return M
