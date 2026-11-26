-- Restoring from a log, pure: a log's text read back, and replayed into a session so the totals, the
-- fights and the clock are as they were; the logs' names, and which are old enough to remove. Nothing
-- here opens a file.
local capture = require('parse_capture')
local M = {}
-- Recent: a log that ended within this many seconds is restored on its own at load
-- ClockSlack: how far the record clock and the wall clock may disagree and still be the same clock
M.Recent, M.ClockSlack = 600, 3
-- text: a whole log. Returns nil and why not, or:
--   { wall, wallAt   the T record: the wall clock (seconds since 1970) at wallAt of the record clock
--     records        from the last reset on (what was showing), as parse_capture.Read gives them
--     packets        every P record of the whole file, oldest first (the experience messages, which a
--                    clear does not reset), apart from those in records: Apply moves both
--     zones          the zone ids of the Z records in the whole file, each once, in the order first met
--     zone           the last zone the file says the player was in, or nil
--     last           the time of the last record
--     me             the name of the one whose log it is, where a record says
--     epoch          the highest zone number in any key (see parse_identity)
--     whole }        whether the text ends at a line's end (a torn last line is left out, and nothing
--                    may be written after it)
function M.Read(text)
    if type(text) ~= 'string' then return nil, 'nothing read' end
    local lines = {}
    for line in text:gmatch('[^\n]+') do lines[#lines + 1] = (line:gsub('\r$', '')) end
    if lines[1] ~= (capture.Header:gsub('\n$', '')) then return nil, 'it is not a log this parse wrote' end
    local wall = lines[2] and capture.Read(lines[2])
    if not wall or wall.kind ~= 'T' then return nil, 'it does not say when it began' end
    local whole = text:sub(-1) == '\n'
    local from = 3
    for i = #lines, 3, -1 do
        if lines[i]:sub(1, 2) == 'R\t' then from = i; break end
    end
    local data = { wall = wall.wall, wallAt = wall.time, records = {}, packets = {}, zones = {}, last = wall.time,
        epoch = 0, whole = whole }
    local seen = {}
    local function keep(record)
        if record.kind == 'P' then
            data.packets[#data.packets + 1] = { kind = 'P', time = record.time, id = record.id, data = record.data }
        elseif record.kind == 'Z' then
            if not seen[record.id] then seen[record.id] = true; data.zones[#data.zones + 1] = record.id end
            data.zone = record.id
        end
    end
    -- before the last reset only the zones and the packets are wanted; a line there that cannot be read
    -- is passed over, as it is not replayed
    for i = 3, from - 1 do
        local head = lines[i]:sub(1, 2)
        if head == 'P\t' or head == 'Z\t' then
            local record = capture.Read(lines[i])
            if record then keep(record) end
        end
    end
    for i = from, #lines do
        local record, why = capture.Read(lines[i])
        if not record then
            if i == #lines and not whole then break end
            return nil, ('line %d: %s'):format(i, tostring(why))
        end
        if record.time < data.last then return nil, ('line %d: time moved backwards'):format(i) end
        data.last = record.time
        data.records[#data.records + 1] = record
        keep(record)
        for _, info in pairs(record.identities or {}) do
            if info.kind == 'me' and not data.me then data.me = info.name end
            local epoch = tonumber(info.key:match('^(%d+):'))
            if epoch and epoch > data.epoch then data.epoch = epoch end
        end
    end
    local fought = false
    for _, record in ipairs(data.records) do
        if record.kind == 'D' then fought = true; break end
    end
    if not fought then return nil, 'nothing was fought in it' end
    return data
end
-- How long ago the log ended, by the wall clock (wall: now, seconds since 1970)
function M.Age(data, wall)
    return wall - (data.wall + (data.last - data.wallAt))
end
-- What to add to the log's times to put them on the record clock as it is now (now, at wall), and
-- whether that is nothing: the same clock still running, so the log can be carried on in its file
function M.Shift(data, now, wall)
    local shift = (now - (wall - data.wall)) - data.wallAt
    if math.abs(shift) <= M.ClockSlack and now >= data.last then return 0, true end
    return shift, false
end
-- Replays data into session (as it stands; the log's own reset clears it), its times (and those of
-- data.packets) moved by shift, then leaves the time from the log's last record to now out of the
-- clock (session:Gap): the fight going on at the end carries on where the gap is short enough.
-- Recording is left as the log left it, going or paused, whether or not the log was closed (E).
-- file: the log's own file opened to be added to, or nil; it becomes the session's log before the gap
-- (and Z, where session.zone is not the zone the log last gave) is written to it. Nothing is written
-- while replaying.
-- Returns how many records were replayed and how many could not be.
function M.Apply(session, data, now, shift, file)
    local open = session.logOpen
    session.logOpen = nil
    local records, missed = data.records, 0
    for _, record in ipairs(records) do
        record.time = record.time + shift
        if record.from then record.from = record.from + shift end
        if not session:Replay(record) then missed = missed + 1 end
    end
    for _, record in ipairs(data.packets) do record.time = record.time + shift end
    session.epoch = math.max(session.epoch, data.epoch + 1)
    session.logOpen = open
    if file then session.log, session.logFlushed, session.logError = file, now, nil end
    session:Gap(records[#records].time, now)
    -- the game started again elsewhere, the same clock still running: the zone it is in now
    if session.log and session.zone and session.zone ~= data.zone then session:WriteLog(capture.Zone(now, session.zone), now) end
    return #records, missed
end
-----------------------------------------------------------------------------------------------------
-- The logs' names: parse-<YYYYMMDD>-<HHMMSS>[-<Name>][-<n>].txt, the name the player's (letters alone),
-- n the second and later of the same second
-----------------------------------------------------------------------------------------------------
-- The name a log begun at stamp (os.date('%Y%m%d-%H%M%S')) is given, without .txt, for name (or nil)
function M.LogBase(stamp, name)
    name = type(name) == 'string' and name:gsub('[^%a]', '') or ''
    return 'parse-' .. stamp .. (name ~= '' and ('-' .. name) or '')
end
-- A file's name read back: { stamp = 'YYYYMMDD-HHMMSS', name (or nil), n (1 for the first), order (what
-- sorts them by when they began) }, or nil for a file that is not a log of parse's
function M.LogName(file)
    if type(file) ~= 'string' then return nil end
    local date, time, rest = file:match('^parse%-(%d%d%d%d%d%d%d%d)%-(%d%d%d%d%d%d)(.-)%.txt$')
    if not date then return nil end
    local name, n = rest:match('^%-(%a+)%-(%d+)$')
    if not name then name = rest:match('^%-(%a+)$') end
    if not name then n = rest:match('^%-(%d+)$') end
    if not name and not n and rest ~= '' then return nil end
    n = tonumber(n) or 1
    if n < 2 and rest:find('%d') then return nil end
    local stamp = date .. '-' .. time
    return { stamp = stamp, name = name, n = n, order = ('%s-%06d'):format(stamp, n) }
end
-- The newest log of files (names) not in skip (a set of names) and not, by its name, another's than
-- me's (letters alone; nil: anyone's); nil where there is none
function M.Newest(files, me, skip)
    me = type(me) == 'string' and me:gsub('[^%a]', '') or ''
    local best, bestOrder
    for _, file in pairs(files or {}) do
        local log = M.LogName(file)
        if log and not (skip and skip[file]) and not (log.name and me ~= '' and log.name ~= me)
            and (not bestOrder or log.order > bestOrder) then
            best, bestOrder = file, log.order
        end
    end
    return best
end
-- Keep Logs For: its choices, and how many days each keeps (nil: every log is kept)
M.KeepChoices = {
    { key = 'always', label = 'Always' },
    { key = 'week', label = '1 Week', days = 7 },
    { key = 'month', label = '1 Month', days = 31 },
    { key = 'quarter', label = '3 Months', days = 92 },
    { key = 'year', label = '1 Year', days = 366 },
}
local keepDays = {}
for _, choice in ipairs(M.KeepChoices) do keepDays[choice.key] = choice.days or false end
function M.ValidKeep(key) return keepDays[key] ~= nil end
-- The files (names) to remove, kept for keep (a KeepChoices key) at wall (seconds since 1970, the local
-- clock): logs whose name says they began longer ago than that, none in own (a set of names: those of
-- this load's making), nothing that is not a log's name. time: os.time, for a check to stand in for.
function M.TooOld(files, keep, wall, own, time)
    local days = keepDays[keep]
    local old = {}
    if not days then return old end
    time = time or os.time
    local before = wall - days * 86400
    for _, file in pairs(files or {}) do
        local log = M.LogName(file)
        if log and not (own and own[file]) then
            local y, mo, d, h, mi, s = log.stamp:match('^(%d%d%d%d)(%d%d)(%d%d)%-(%d%d)(%d%d)(%d%d)$')
            local began = time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d),
                hour = tonumber(h), min = tonumber(mi), sec = tonumber(s) })
            if began and began < before then old[#old + 1] = file end
        end
    end
    table.sort(old)
    return old
end
return M
