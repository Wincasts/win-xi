-- The one chat line a parse is shared as (party or linkshell), pure. Plain printable ASCII only: the
-- game's chat has its own encoding and auto-translate bytes, so anything else in a name is left out.
--   parse Greater Colibri 3:00 546.8K: Aldric 24% 730/s, Brigid 22% 661/s, Caelum 18% 547/s
-- Taken and healing say so after the label ('parse overall taken 3:00 ...', 'healed').
local view = require('parse_view')
local M = { MaxLength = 100, MaxPeople = 5 }
-- The figures after each name: 'dps' (share and per second, the default), 'share', 'damage' (each one's
-- total), or 'all' (share, total and per second)
M.Measures = { dps = true, share = true, damage = true, all = true }
local ledgerWords = { taken = 'taken', healing = 'healed' }
local function plain(text)
    return (tostring(text or ''):gsub('[^\32-\126]', ''):gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', ''))
end
local function person(row, measure)
    local share = ('%.0f%%'):format(row.share or 0)
    local rate = row.dps and ('%.0f/s'):format(row.dps) or '--/s'
    local figure
    if measure == 'share' then figure = share
    elseif measure == 'damage' then figure = view.Compact(row.damage)
    elseif measure == 'all' then figure = share .. ' ' .. view.Compact(row.damage) .. ' ' .. rate
    else figure = share .. ' ' .. rate end
    return plain(row.name) .. ' ' .. figure
end
-- snapshot: a Core/Session snapshot (rows highest first); label: the fight's name or 'overall';
-- measure: see M.Measures; maxLength (100) and maxPeople (5): people are dropped from the end until the
-- line fits, and a label too long for even none is cut short. People with nothing recorded are left out.
function M.Line(snapshot, label, measure, maxLength, maxPeople)
    measure = M.Measures[measure] and measure or 'dps'
    maxLength = math.max(20, math.floor(tonumber(maxLength) or M.MaxLength))
    maxPeople = math.max(0, math.floor(tonumber(maxPeople) or M.MaxPeople))
    local tail = ' ' .. view.Time(snapshot.duration) .. ' ' .. view.Compact(snapshot.total or 0)
    local word = ledgerWords[snapshot.ledger]
    if word then tail = ' ' .. word .. tail end
    label = plain(label)
    if label == '' then label = 'overall' end
    local room = maxLength - #'parse ' - #tail
    if #label > room then label = label:sub(1, math.max(0, room)):gsub(' $', '') end
    local head = 'parse ' .. label .. tail
    local parts = {}
    for _, row in ipairs(snapshot.rows or {}) do
        if #parts >= maxPeople then break end
        if (row.damage or 0) > 0 then parts[#parts + 1] = person(row, measure) end
    end
    while #parts > 0 do
        local line = head .. ': ' .. table.concat(parts, ', ')
        if #line <= maxLength then return line end
        parts[#parts] = nil
    end
    return head
end
return M
