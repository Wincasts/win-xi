-- History, pure: a whole log read back as one session to look back at (Load), what the History tab's list
-- says of it (Summary), the index the summaries are kept in between loads (Encode, Decode, Fresh, Prune),
-- the list's cells (Cells) and two summaries side by side (Compare). Nothing here opens a file.
--
-- A log is replayed whole, not from its last reset: the session is marked whole (parse_session), so a
-- reset in it (a clear) ends the fight going on and the clock waits for the next blow, but nothing before
-- it is cleared. Every fight of the file is kept (FightsKept). The session is made with Sample, never New,
-- which the test stand-in watches for the live one.
local capture = require('parse_capture')
local restore = require('parse_restore')
local sessions = require('parse_session')
local core = require('parse_core')
local view = require('parse_view')
local M = {}
-- FightsKept: a history session's fights kept (every fight of any log there is)
-- MinSpan: the least time an hour's experience is taken over, as winxi.infopanel.exp's, so one kill does
-- not read as a great rate
M.FightsKept, M.MinSpan = 500, 60
-- The amount of an experience message kept in a log (P, 0x02D): what winxi.infopanel.exp counted as a
-- gain of the player's own (messages 8, 253, 371, 372) is all a log holds, the amount the first number,
-- at 0x10. nil for a packet too short to be one.
local function Gain(data)
    if type(data) ~= 'string' or #data < 0x1A then return nil end
    local a, b, c, d = data:byte(0x11, 0x14)
    return a + b * 256 + c * 65536 + d * 16777216
end
M.Gain = Gain
-- text: a whole log. Returns nil and why not, or:
--   { session        the whole file replayed, every fight kept, nothing written
--     clock          the time the session is looked at (the last record's)
--     wall, wallAt   the T record: the wall clock (seconds since 1970) at wallAt of the record clock
--     last           the time of the last record
--     me, meId       the name and server id of the one whose log it is, where a record says
--     meJob, meSub   their main and support job ids, the last a record gave (nil where none did)
--     zones          the zone ids of the Z records, each once, in the order first met
--     played         the time the file covers on the record clock, its gaps (G) left out
--     gained         experience and limit points gained (the P records' amounts)
--     missed }       lines that could not be read or replayed (a torn last line is not one)
function M.Load(text)
    if type(text) ~= 'string' then return nil, 'nothing read' end
    local lines = {}
    for line in text:gmatch('[^\n]+') do lines[#lines + 1] = (line:gsub('\r$', '')) end
    if lines[1] ~= (capture.Header:gsub('\n$', '')) then return nil, 'it is not a log this parse wrote' end
    local wall = lines[2] and capture.Read(lines[2])
    if not wall or wall.kind ~= 'T' then return nil, 'it does not say when it began' end
    local whole = text:sub(-1) == '\n'
    local session = sessions.Sample()
    session.whole, session.fightsKept = true, M.FightsKept
    local data = { session = session, wall = wall.wall, wallAt = wall.time, last = wall.time, zones = {},
        played = 0, gained = 0, missed = 0 }
    local seen, gaps, fought = {}, 0, false
    for i = 3, #lines do
        local record = capture.Read(lines[i])
        if not record then
            if not (i == #lines and not whole) then data.missed = data.missed + 1 end
        else
            if record.time > data.last then data.last = record.time end
            if record.kind == 'Z' then
                if not seen[record.id] then seen[record.id] = true; data.zones[#data.zones + 1] = record.id end
            elseif record.kind == 'P' then
                if record.id == 0x02D then data.gained = data.gained + (Gain(record.data) or 0) end
            elseif record.kind == 'G' then
                gaps = gaps + (record.time - record.from)
            elseif record.kind == 'D' then
                fought = true
                for _, info in pairs(record.identities) do
                    if info.kind == 'me' then
                        if not data.me then data.me, data.meId = info.name, info.id end
                        if info.job and info.id == data.meId then data.meJob, data.meSub = info.job, info.sub end
                    end
                end
            end
            if not session:Replay(record) then data.missed = data.missed + 1 end
        end
    end
    if not fought then return nil, 'nothing was fought in it' end
    data.clock = data.last
    session:Tick(data.clock)
    data.played = math.max(0, data.last - data.wallAt - gaps)
    return data
end
-- The rows of the one whose log it is in a snapshot (with Combine Pets: theirs and their pets'), summed:
-- damage, max, and their categories merged
local function Mine(snapshot, suffix)
    local mine = { damage = 0, max = 0, categories = {} }
    for _, row in ipairs(snapshot.rows) do
        if view.IsMine(row.key, suffix) then
            mine.damage = mine.damage + row.damage
            if row.max > mine.max then mine.max = row.max end
            for category, stat in pairs(row.categories) do
                mine.categories[category] = mine.categories[category] or core.Bucket()
                core.Add(mine.categories[category], stat)
            end
        end
    end
    return mine
end
-- What the list says of a log, worked out from data (Load's) or text. name: the file's name. Returns nil and
-- why, or { file, character, job and sub (the character's main and support job ids, the last the log gave;
-- nil in a log from before jobs were kept), began, ended (seconds since 1970), length (the session clock: pauses and gaps
-- left out), played, zones, fights, party (everyone's damage dealt), and for the log's own character, pets
-- combined as the windows show them by default: damage, dps, share, hitRate (melee and WS hits, as the Melee
-- column), wsCount, wsAvg, highest, taken, healing; gained and expRate (experience and limit points an
-- hour of play) }. A figure that cannot be worked out is nil.
function M.Summary(text, name, data)
    local why
    if not data then data, why = M.Load(text) end
    if not data then return nil, why end
    local session, clock = data.session, data.clock
    local options = { combinePets = true, includeSkillchains = true }
    local dealt = session:Snapshot(clock, options)
    local suffix = view.MineSuffix(data.meId)
    local mine = Mine(dealt, suffix)
    options.ledger = 'taken'
    local taken = Mine(session:Snapshot(clock, options), suffix)
    options.ledger = 'healing'
    local healing = Mine(session:Snapshot(clock, options), suffix)
    local log = restore.LogName(name)
    local length = dealt.duration
    local ws, counted = mine.categories.ws, mine.categories.ws_count
    local wsCount = counted and counted.count or ws and ws.count or 0
    return {
        file = name, character = data.me or (log and log.name) or '', job = data.meJob, sub = data.meSub,
        began = data.wall, ended = data.wall + (data.last - data.wallAt),
        length = length, played = data.played, zones = data.zones, fights = #session:Fights(clock),
        party = dealt.total, damage = mine.damage,
        dps = length > 0 and mine.damage / length or nil,
        share = dealt.total > 0 and mine.damage / dealt.total * 100 or nil,
        hitRate = core.MeleeRate(mine), wsCount = wsCount, wsAvg = core.Average(ws),
        highest = mine.max, taken = taken.damage, healing = healing.damage,
        gained = data.gained,
        expRate = data.gained > 0 and data.gained / math.max(M.MinSpan, data.played) * 3600 or nil,
    }
end
-----------------------------------------------------------------------------------------------------
-- The index: logs/history.idx, the summaries kept between loads so the list does not read every log each
-- time. Text, never loaded as Lua: a header line, then one line a log, its fields apart by tabs in the
-- order of Fields; strings hex (as a capture's), numbers as they are ('-' for none), lists of whole
-- numbers apart by commas. An entry is the log's summary and size (the text's length: a log carried on is
-- longer, and summarised again), or a log that cannot be summarised, with why (error), so it is not read
-- again until it changes.
-----------------------------------------------------------------------------------------------------
M.IndexName = 'history.idx'
-- version 2 added the jobs; an index of version 1 is read as empty, so every log is summarised again
M.IndexHeader = 'parse-history\t2\n'
local Fields = {
    { 'file', 's' }, { 'size', 'n' }, { 'error', 's' }, { 'character', 's' }, { 'began', 'n' }, { 'ended', 'n' },
    { 'length', 'n' }, { 'played', 'n' }, { 'zones', 'l' }, { 'fights', 'n' }, { 'party', 'n' }, { 'damage', 'n' },
    { 'dps', 'n' }, { 'share', 'n' }, { 'hitRate', 'n' }, { 'wsCount', 'n' }, { 'wsAvg', 'n' }, { 'highest', 'n' },
    { 'taken', 'n' }, { 'healing', 'n' }, { 'gained', 'n' }, { 'expRate', 'n' }, { 'job', 'n' }, { 'sub', 'n' },
}
M.Fields = Fields
local function Number(value)
    if value == nil then return '-' end
    if value == math.floor(value) and math.abs(value) < 2^53 then return ('%.0f'):format(value) end
    return ('%.17g'):format(value)
end
-- An entry's line (with its line end)
function M.EncodeEntry(entry)
    local out = {}
    for i, field in ipairs(Fields) do
        local value = entry[field[1]]
        if field[2] == 's' then out[i] = capture.Hex(tostring(value or ''))
        elseif field[2] == 'l' then
            local list = {}
            for j, n in ipairs(value or {}) do list[j] = ('%.0f'):format(n) end
            out[i] = table.concat(list, ',')
        else out[i] = Number(value) end
    end
    return table.concat(out, '\t') .. '\n'
end
-- index: { [file name] = entry }. The whole file's text, entries in the order of their names.
function M.Encode(index)
    local names = {}
    for name in pairs(index) do names[#names + 1] = name end
    table.sort(names)
    local out = { M.IndexHeader }
    for _, name in ipairs(names) do out[#out + 1] = M.EncodeEntry(index[name]) end
    return table.concat(out)
end
-- One line read back, or nil and why
function M.DecodeEntry(line)
    local ok, entry = pcall(function()
        local parts = {}
        for part in (line .. '\t'):gmatch('(.-)\t') do parts[#parts + 1] = part end
        assert(#parts == #Fields, 'wrong number of fields')
        local entry = {}
        for i, field in ipairs(Fields) do
            local part = parts[i]
            if field[2] == 's' then entry[field[1]] = capture.Unhex(part)
            elseif field[2] == 'l' then
                local list = {}
                for n in part:gmatch('[^,]+') do
                    n = tonumber(n)
                    assert(n and n == math.floor(n) and n >= 0 and n < 65536, 'invalid list')
                    list[#list + 1] = n
                end
                entry[field[1]] = list
            elseif part ~= '-' then
                local n = tonumber(part)
                assert(n and n == n and n > -math.huge and n < math.huge, 'invalid number')
                entry[field[1]] = n
            end
        end
        assert(restore.LogName(entry.file), 'not a log\'s name')
        assert(entry.size and entry.size >= 0, 'no size')
        if entry.error == '' then entry.error = nil end
        return entry
    end)
    if not ok then return nil, tostring(entry) end
    return entry
end
-- The index's text read back: { [file name] = entry }. Lines that cannot be read are passed over; a text
-- that is not an index (or none) gives an empty one.
function M.Decode(text)
    local index = {}
    if type(text) ~= 'string' or text:sub(1, #M.IndexHeader) ~= M.IndexHeader then return index end
    for line in text:sub(#M.IndexHeader + 1):gmatch('[^\n]+') do
        local entry = M.DecodeEntry((line:gsub('\r$', '')))
        if entry then index[entry.file] = entry end
    end
    return index
end
-- Whether the index holds a summary of that file as it is (size: its length now)
function M.Fresh(index, name, size)
    local entry = index[name]
    return entry ~= nil and entry.size == size
end
-- The entries whose file is not among files (names) taken out; returns how many were
function M.Prune(index, files)
    local present = {}
    for _, name in pairs(files or {}) do present[name] = true end
    local removed = 0
    for name in pairs(index) do
        if not present[name] then index[name] = nil; removed = removed + 1 end
    end
    return removed
end
-- An entry for a log that could not be summarised
function M.Failed(name, size, why)
    return { file = name, size = size, error = tostring(why or 'it cannot be read'), zones = {} }
end
-- The entries to list (none that could not be summarised), newest first by their names; character, where
-- given, only that character's
function M.List(index, character)
    local list = {}
    for name, entry in pairs(index) do
        local log = restore.LogName(name)
        if log and not entry.error and (not character or entry.character == character) then
            list[#list + 1] = entry
            entry.order = log.order
        end
    end
    table.sort(list, function(a, b) return a.order == b.order and a.file > b.file or a.order > b.order end)
    return list
end
-- The characters with logs in the index, in the order of their names
function M.Characters(index)
    local seen, list = {}, {}
    for _, entry in pairs(index) do
        local name = entry.character
        if not entry.error and name and name ~= '' and not seen[name] then seen[name] = true; list[#list + 1] = name end
    end
    table.sort(list)
    return list
end
-----------------------------------------------------------------------------------------------------
-- The list's cells and the comparison
-----------------------------------------------------------------------------------------------------
local function Decimal(value) return value and ('%.1f'):format(value) or '--' end
local function Rate(value) return value and ('%.1f%%'):format(value) or '--' end
local function Whole(value) return value and view.Thousands(value) or '--' end
-- The zone cell: the first zone's name, '+N' for the others. zoneName(id): a zone's name.
function M.Zone(entry, zoneName)
    local zones = entry.zones or {}
    if #zones == 0 then return '--' end
    local name = zoneName and zoneName(zones[1]) or ('Zone %d'):format(zones[1])
    if #zones > 1 then name = ('%s +%d'):format(name, #zones - 1) end
    return name
end
-- The list's columns, in order: { key, label }
M.Columns = {
    { key = 'date', label = 'Date' }, { key = 'job', label = 'Job' }, { key = 'zone', label = 'Zone' }, { key = 'length', label = 'Length' },
    { key = 'fights', label = 'Fights' }, { key = 'party', label = 'Party Damage' }, { key = 'dps', label = 'My DPS' },
    { key = 'hitRate', label = 'Hit %' }, { key = 'wsAvg', label = 'WS Avg' }, { key = 'expRate', label = 'Exp/h' },
}
-- An entry's cells, in the order of Columns. date: os.date, for a check to stand in for.
function M.Cells(entry, zoneName, date)
    date = date or os.date
    return { date('%Y-%m-%d %H:%M', entry.began), view.JobWords(entry.job, entry.sub, 'both'), M.Zone(entry, zoneName), view.Time(entry.length),
        tostring(entry.fights or 0), Whole(entry.party), Decimal(entry.dps), Rate(entry.hitRate),
        Whole(entry.wsAvg), Whole(entry.expRate) }
end
-- The figures compared: { key, label, kind } (kind: how it is written: time, whole, decimal, rate)
M.Compared = {
    { key = 'length', label = 'Length', kind = 'time' },
    { key = 'party', label = 'Party Damage', kind = 'whole' },
    { key = 'damage', label = 'My Damage', kind = 'whole' },
    { key = 'dps', label = 'My DPS', kind = 'decimal' },
    { key = 'hitRate', label = 'Hit %', kind = 'rate' },
    { key = 'wsCount', label = 'WS Count', kind = 'whole' },
    { key = 'wsAvg', label = 'WS Avg', kind = 'whole' },
    { key = 'highest', label = 'Highest Hit', kind = 'whole' },
    { key = 'taken', label = 'Damage Taken', kind = 'whole' },
    { key = 'expRate', label = 'Exp/h', kind = 'whole' },
}
local function Write(value, kind)
    if value == nil then return '--' end
    if kind == 'time' then return view.Time(value) end
    if kind == 'decimal' then return Decimal(value) end
    if kind == 'rate' then return Rate(value) end
    return Whole(value)
end
-- A difference, signed ('+0' where there is none); a rate's in points ('+2.5%')
local function Signed(value, kind)
    if value == nil then return '--' end
    local sign = value < 0 and '-' or '+'
    local size = math.abs(value)
    if kind == 'time' then return sign .. view.Time(size) end
    if kind == 'decimal' then return sign .. ('%.1f'):format(size) end
    if kind == 'rate' then return sign .. ('%.1f%%'):format(size) end
    return sign .. view.Thousands(size)
end
-- Two entries side by side: a list in the order of Compared, { label, a, b, difference (b - a, nil where
-- either is missing), aText, bText, differenceText }
function M.Compare(a, b)
    local rows = {}
    for _, figure in ipairs(M.Compared) do
        local x, y = a[figure.key], b[figure.key]
        local difference = (x ~= nil and y ~= nil) and y - x or nil
        rows[#rows + 1] = { label = figure.label, a = x, b = y, difference = difference,
            aText = Write(x, figure.kind), bText = Write(y, figure.kind), differenceText = Signed(difference, figure.kind) }
    end
    return rows
end
return M
