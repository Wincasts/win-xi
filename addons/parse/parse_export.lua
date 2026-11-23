-- Export data, pure: overall or one fight as a plain Lua table, ready to write, and serialisers to CSV
-- and JSON. Nothing here writes a file.
local core = require('parse_core')
local names = require('parse_names')
local M = {}
M.Ledgers = core.Ledgers -- dealt, taken, healing
-- session: a parse_session; now: the clock; options (all optional):
--   fight              a fight number (nil: overall)
--   combinePets, includeSkillchains   as for Snapshot
--   resolvers          parse_names resolvers (labels fall back to the kind and id without them)
-- Returns nil for a fight not kept, else:
--   { fight = number or nil, name = 'Overall' or the fight's name, duration = seconds, open = bool,
--     ledgers = { dealt = L, taken = L, healing = L } }
--   L = { total, people = { { name, key, damage, dps, share, abilities = { { key, label, category,
--         damage, count, hits, misses, criticals, max }, ... } }, ... } }
-- people and abilities highest first, as the snapshot sorts them.
function M.Data(session, now, options)
    options = options or {}
    local label = names.Cache(options.resolvers)
    local data = { fight = options.fight, ledgers = {} }
    for _, ledger in ipairs(M.Ledgers) do
        local snapshot = session:Snapshot(now, { fight = options.fight, ledger = ledger,
            combinePets = options.combinePets, includeSkillchains = options.includeSkillchains })
        if not snapshot then return nil end
        data.name = snapshot.name or 'Overall'
        data.duration = snapshot.duration
        data.open = snapshot.running
        local people = {}
        for _, row in ipairs(snapshot.rows) do
            local abilities = {}
            for _, entry in ipairs(core.Abilities(row)) do
                abilities[#abilities + 1] = { key = entry.key, label = label(entry.key), category = entry.category,
                    damage = entry.damage, count = entry.count, hits = entry.hits, misses = entry.misses,
                    criticals = entry.criticals, max = entry.max }
            end
            people[#people + 1] = { name = row.name, key = row.key, damage = row.damage, dps = row.dps,
                share = row.share, abilities = abilities }
        end
        data.ledgers[ledger] = { total = snapshot.total, people = people }
    end
    return data
end
-- CSV: a field quoted where it holds a comma, a quote, a line break or edge spaces, quotes doubled
local function field(value)
    local text = type(value) == 'number' and (value == math.floor(value) and ('%.0f'):format(value) or ('%.2f'):format(value))
        or tostring(value == nil and '' or value)
    if text:find('[,"\r\n]') or text:find('^%s') or text:find('%s$') then
        text = '"' .. text:gsub('"', '""') .. '"'
    end
    return text
end
M.CSVColumns = { 'fight', 'ledger', 'person', 'category', 'ability', 'damage', 'count', 'hits', 'misses', 'criticals', 'highest' }
-- One row per person per ability, every ledger; fight is 'Overall' or 'Fight <n>: <name>'. Lines end in CRLF.
function M.CSV(data)
    local fight = data.fight and ('Fight %d: %s'):format(data.fight, data.name) or data.name or 'Overall'
    local lines = { table.concat(M.CSVColumns, ',') }
    for _, ledger in ipairs(M.Ledgers) do
        local book = data.ledgers[ledger]
        for _, person in ipairs(book and book.people or {}) do
            for _, a in ipairs(person.abilities) do
                lines[#lines + 1] = table.concat({ field(fight), field(ledger), field(person.name), field(a.category),
                    field(a.label), field(a.damage), field(a.count), field(a.hits), field(a.misses),
                    field(a.criticals), field(a.max) }, ',')
            end
        end
    end
    return table.concat(lines, '\r\n') .. '\r\n'
end
-- JSON: a small encoder. A table with keys 1..n and nothing else is an array (an empty table is an
-- object), any other an object with its keys sorted, so the output is the same each time. Strings: every
-- byte outside printable ASCII is written \u00XX, so the file is valid JSON whatever the game's encoding;
-- numbers that are not finite become null.
local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function encodeString(text)
    return '"' .. text:gsub('[%c"\\\127-\255]', function(c) return escapes[c] or ('\\u%04x'):format(c:byte()) end) .. '"'
end
local function isArray(value)
    local count = 0
    for _ in pairs(value) do count = count + 1 end
    if count == 0 then return false end
    for i = 1, count do if value[i] == nil then return false end end
    return true
end
local function encode(value, out, depth)
    assert(depth < 64, 'JSON nesting too deep')
    local kind = type(value)
    if kind == 'nil' then out[#out + 1] = 'null'
    elseif kind == 'boolean' then out[#out + 1] = value and 'true' or 'false'
    elseif kind == 'number' then
        if value ~= value or value == math.huge or value == -math.huge then out[#out + 1] = 'null'
        elseif value == math.floor(value) and math.abs(value) < 2^53 then out[#out + 1] = ('%.0f'):format(value)
        else out[#out + 1] = ('%.14g'):format(value) end
    elseif kind == 'string' then out[#out + 1] = encodeString(value)
    elseif kind == 'table' then
        if isArray(value) then
            out[#out + 1] = '['
            for i, item in ipairs(value) do
                if i > 1 then out[#out + 1] = ',' end
                encode(item, out, depth + 1)
            end
            out[#out + 1] = ']'
        else
            local keys = {}
            for key in pairs(value) do keys[#keys + 1] = tostring(key) end
            table.sort(keys)
            out[#out + 1] = '{'
            for i, key in ipairs(keys) do
                if i > 1 then out[#out + 1] = ',' end
                out[#out + 1] = encodeString(key)
                out[#out + 1] = ':'
                local item = value[key]
                if item == nil then item = value[tonumber(key)] end
                encode(item, out, depth + 1)
            end
            out[#out + 1] = '}'
        end
    else
        error('cannot encode a ' .. kind .. ' as JSON')
    end
end
function M.JSON(value)
    local out = {}
    encode(value, out, 0)
    return table.concat(out)
end
return M
