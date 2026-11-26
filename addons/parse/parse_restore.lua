-- Restoring from a log, pure: a log's text read back, and replayed into a session so the totals, the
-- fights and the clock are as they were. Nothing here opens a file.
local capture = require('parse_capture')
local M = {}
-- Recent: a log that ended within this many seconds is restored on its own at load
-- ClockSlack: how far the record clock and the wall clock may disagree and still be the same clock
M.Recent, M.ClockSlack = 600, 3
-- text: a whole log. Returns nil and why not, or:
--   { wall, wallAt   the T record: the wall clock (seconds since 1970) at wallAt of the record clock
--     records        from the last reset on (what was showing), as parse_capture.Read gives them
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
    local data = { wall = wall.wall, wallAt = wall.time, records = {}, last = wall.time, epoch = 0, whole = whole }
    for i = from, #lines do
        local record, why = capture.Read(lines[i])
        if not record then
            if i == #lines and not whole then break end
            return nil, ('line %d: %s'):format(i, tostring(why))
        end
        if record.time < data.last then return nil, ('line %d: time moved backwards'):format(i) end
        data.last = record.time
        data.records[#data.records + 1] = record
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
-- Replays data into session (as it stands; the log's own reset clears it), its times moved by shift.
-- The time between the log's end and now is left out of the clock, as a pause is: the fight going on
-- at the end is ended there. Recording is left as it was at the end: going, or paused.
-- file: the log's own file opened to be added to, or nil; it becomes the session's log before the
-- pause and resume that close the gap are written. Nothing is written while replaying.
-- Returns how many records were replayed and how many could not be.
function M.Apply(session, data, now, shift, file)
    local open = session.logOpen
    session.logOpen = nil
    local records, running, missed = data.records, true, 0
    for i, record in ipairs(records) do
        record.time = record.time + shift
        if i == #records and record.kind == 'S' then running = session.core.running end
        if not session:Replay(record) then missed = missed + 1 end
    end
    local last = records[#records]
    if last.kind ~= 'S' then running = session.core.running end
    session.epoch = math.max(session.epoch, data.epoch + 1)
    session.logOpen = open
    if file then session.log, session.logFlushed, session.logError = file, now, nil end
    if session.core.running then session:Pause(last.time) end
    if running then session:Resume(now) end
    return #records, missed
end
return M
