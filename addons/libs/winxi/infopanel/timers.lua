-- Pickup and entry timers: the waits the server keeps for a character (an ENM's key item, the Assault tags,
-- Limbus, Dynamis, the Shikaree letters, Uninvited Guests, the Imperial orders), learned from what the client is
-- sent, for the calendar tooltip. The waits and what tells of them are the timers set, built from the server's
-- scripts by tools/build_timers.py; nothing here asks the game, so it can be checked on its own.
--
-- The state is a plain table of numbers, saved with the character's settings (winchat keeps it at
-- options.infoPanel.timers), every time in Unix seconds:
--     state[key] = { at = when the wait ends }       a fixed wait, the tally's or midnight's
--     state.tags = { zero = t, period = s }          the Assault tags: the stock is floor((now - zero) / period),
--                                                    at most the set's stock (Rytaal's numbers, kept)
--     state.tags = { stock = n, period = s }         a stock not coming back (Rytaal had it full)
-- What is not saved (the key item tables last seen, the event going on, the option chosen, the area) is kept
-- beside each state table, so a new table (another character's settings) begins again from nothing.
--
--   timers.Packet(state, id, data, now, zone)   a packet the server sent: 0x00A (the area), 0x00B (leaving it: the
--                                               key item tables sent again on entering the next are a baseline),
--                                               0x032 and 0x034 (an event begins), 0x05C (it is updated), 0x055 (a
--                                               key item table);
--                                               zone, the area where 0x00A has not been seen; true when a wait changed
--   timers.Outgoing(state, id, data)            a packet the client sent: 0x05B, the option chosen in an event
--   timers.KeyItems(state, index, bits, zone, now)  a key item table (its 64 bytes): the first of each seen since
--                                               a load, another character or leaving an area is the baseline and
--                                               starts nothing
--   timers.Zone(state, zone, now)               the area entered
--   timers.Event(state, zone, event, kind, params, now)  an event's numbers ('start' or 'update', params[0..7])
--   timers.Chosen(state, zone, event, option)   the option the player chose in an event
--   timers.Build(state, now)                    the known timers as rows, running ones soonest first, then the
--                                               ready ones: { key, name, ready, remaining, at, text, when, label,
--                                               left }: the tooltip's three columns are label (the tags' count
--                                               after the name: 'Assault Tags (2 of 3)'), left ('Ready' or the
--                                               Duration left: '2d 4h') and when ('Sat 14:30', nil when ready);
--                                               text is the chat's words ('in 2d 4h', '2 of 3, next in 6h', 'Ready')
--   timers.Duration(seconds)                    a wait in words (tips.Duration): '2d 4h', '1d', '4h 12m', '1h', '12m', 'under 1m'
--   timers.Find(words)                          the timer a name or key means: timer, or nil and the candidates
--   timers.Set(state, key, hours, now)          ready in that many hours (the tags: the stock full then)
--   timers.Clear(state, key)                    forgets one ('all': every one)
--   timers.Command(state, args, say, now)       /winchat timers [set <name> <hours> | clear <name|all>]
--   timers.Complete(state)                      a saved state made good: a table, each entry numbers
--   timers.Reset(state)                         forgets what is not saved (the baseline above); ResetAll, for
--                                               every state
--   timers.NextTally(t), timers.NextMidnight(t) the conquest tally and midnight in Japan after t
--   timers.Use(data)                            for the checks: a set of their own (nil: the generated one)
local M = {}

local data = nil
pcall(function() require('winxi.gamedata').OnChange(function() data = nil end) end) -- another server's data chosen
local function Data()
    if data == nil then
        local ok, found = pcall(function() return require('winxi.gamedata').Read('timers', 'index') end)
        data = ok and type(found) == 'table' and type(found.timers) == 'table' and type(found.events) == 'table' and found or false
        if data then
            data.byKey = {}
            for _, timer in ipairs(data.timers) do data.byKey[timer.key] = timer end
        end
    end
    return data or nil
end
function M.Use(tables)
    data = tables
    if tables then
        tables.byKey = {}
        for _, timer in ipairs(tables.timers) do tables.byKey[timer.key] = timer end
    end
end
function M.Timers() local d = Data(); return d and d.timers or {} end

M.Rytaal = 900 -- seconds after Rytaal's numbers within which a tag appearing is taken as drawn from her stock

-- What is kept beside each state table and not saved
local runtimes = setmetatable({}, { __mode = 'k' })
local function Runtime(state)
    local r = runtimes[state]
    if r == nil then r = { tables = {} }; runtimes[state] = r end
    return r
end
function M.Reset(state) if type(state) == 'table' then runtimes[state] = nil end end
function M.ResetAll() for state in pairs(runtimes) do runtimes[state] = nil end end

local function Count(value)
    value = tonumber(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then return nil end
    return math.floor(value)
end

function M.Complete(state)
    if type(state) ~= 'table' then return {} end
    for key, entry in pairs(state) do
        if type(entry) ~= 'table' then state[key] = nil
        elseif key == 'tags' then
            entry.zero, entry.stock, entry.period = Count(entry.zero), Count(entry.stock), Count(entry.period)
            if (entry.zero == nil and entry.stock == nil) or (entry.period or 0) <= 0 then state[key] = nil end
        else
            entry.at = Count(entry.at)
            if entry.at == nil then state[key] = nil end
        end
    end
    return state
end

-- The conquest tally and midnight in Japan (earth_time's: jst seconds ahead of UTC, the week from Monday), strictly
-- after t, as the server's time, a moment past a whole second, has them
function M.NextMidnight(t)
    local d = Data()
    local jst = d and d.jst or 32400
    return (math.floor((t + jst) / 86400) + 1) * 86400 - jst
end
function M.NextTally(t)
    local d = Data()
    local jst, first = d and d.jst or 32400, d and d.weekday or 0
    local weekday = (math.floor((t + jst) / 86400) + 3) % 7 -- 0 Monday: 1 January 1970 was a Thursday
    return M.NextMidnight(t) + 86400 * ((6 - weekday + first) % 7)
end

local function Ends(timer, now)
    if timer.kind == 'tally' then return M.NextTally(now) end
    if timer.kind == 'midnight' then return M.NextMidnight(now) end
    return now + (timer.seconds or 0)
end

local function Start(state, timer, now)
    local at = Ends(timer, now)
    local entry = state[timer.key]
    if type(entry) == 'table' and entry.at == at then return false end
    state[timer.key] = { at = at }
    return true
end

-- The wait over now, where one is known and still running
local function Over(state, key, now)
    local entry = state[key]
    if type(entry) ~= 'table' or entry.at == nil or entry.at <= now then return false end
    entry.at = now
    return true
end

local function Until(state, key, at)
    local entry = state[key]
    if type(entry) == 'table' and entry.at == at then return false end
    state[key] = { at = at }
    return true
end

-- The Assault tags: how many are in Rytaal's stock at now, and the most there can be
local function Stock(timer, entry, now)
    local most = timer.stock or 3
    if entry.zero == nil then return math.min(most, entry.stock or most), most end
    return math.max(0, math.min(most, math.floor((now - entry.zero) / entry.period))), most
end

local function Tags(state, timer, reader, params, now)
    local r = Runtime(state)
    local slots = reader.tags
    local stock, zero = params[slots.stock] or 0, params[slots.zero] or 0
    local period = (params[slots.fast] or 0) == 1 and (timer.fastPeriod or timer.period) or timer.period
    r.rytaal = { at = now, assault = params[slots.assault] or 0, held = params[slots.held] or 0 }
    local entry = zero == 0 and { stock = stock, period = period } or { zero = zero + (reader.offset or 0), period = period }
    local old = state.tags
    if type(old) == 'table' and old.zero == entry.zero and old.stock == entry.stock and old.period == entry.period then return false end
    state.tags = entry
    return true
end

-- A tag appeared: drawn from Rytaal's stock where her numbers just said none was held and no assault taken (the
-- other way to have one is an assault given up, which keeps the stock as it was)
local function Drawn(state, timer, now)
    local r = Runtime(state)
    local seen, entry = r.rytaal, state.tags
    r.rytaal = nil
    if not seen or now - seen.at > M.Rytaal or seen.assault ~= 0 or seen.held ~= 0 or type(entry) ~= 'table' then return false end
    local stock, most = Stock(timer, entry, now)
    if stock <= 0 then return false end
    if stock >= most then
        state.tags = { zero = now - (most - 1) * entry.period, period = entry.period } -- the wait begins as a full stock is drawn
    elseif entry.zero then
        entry.zero = entry.zero + entry.period
    else
        entry.stock = stock - 1
    end
    return true
end

local function Has(list, value)
    for _, v in ipairs(list or {}) do if v == value then return true end end
    return false
end

local function Bit(bits, index)
    local byte = bits:byte(math.floor(index / 8) + 1) or 0
    return math.floor(byte / 2 ^ (index % 8)) % 2 == 1
end

function M.KeyItems(state, index, bits, zone, now)
    local d = Data()
    if not d or type(bits) ~= 'string' or type(index) ~= 'number' then return false end
    local r = Runtime(state)
    local before = r.tables[index]
    r.tables[index] = bits
    if before == nil then return false end -- the first seen: what was there already
    local changed = false
    local first, last = index * 512, index * 512 + 511
    local function Gained(id) return id >= first and id <= last and Bit(bits, id - first) and not Bit(before, id - first) end
    local function Lost(id) return id >= first and id <= last and not Bit(bits, id - first) and Bit(before, id - first) end
    for _, timer in ipairs(d.timers) do
        for _, id in ipairs(timer.gain or {}) do
            if Gained(id) then changed = Start(state, timer, now) or changed end
        end
        for _, id in ipairs(timer.lose or {}) do
            if Lost(id) and Has(timer.zones, zone) then changed = Start(state, timer, now) or changed end
        end
        if timer.tag and Gained(timer.tag) then changed = Drawn(state, timer, now) or changed end
    end
    return changed
end

function M.Zone(state, zone, now)
    local d = Data()
    local r = Runtime(state)
    r.zone, r.event, r.chosen = zone, nil, nil
    if not d then return false end
    local changed = false
    for _, timer in ipairs(d.timers) do
        if timer.enter and Has(timer.enter, zone) then
            local entry = state[timer.key]
            -- a wait running is not begun again: going out and back in during the same run
            if type(entry) ~= 'table' or entry.at == nil or entry.at <= now then changed = Start(state, timer, now) or changed end
        end
    end
    return changed
end

function M.Chosen(state, zone, event, option)
    Runtime(state).chosen = { zone = zone, event = event, option = option }
end

function M.Event(state, zone, event, kind, params, now)
    local d = Data()
    local r = Runtime(state)
    if kind == 'start' then r.event, r.chosen = { zone = zone, event = event }, nil end
    if not d then return false end
    local changed = false
    for _, reader in ipairs(d.events) do
        if reader.zone == zone and reader.event == event and reader.packet == kind then
            local key = reader.timer
            if reader.choices then key = reader.choices[params[reader.choiceParam or 0] or 0] end
            if reader.chosen then
                local chosen = r.chosen
                key = chosen and chosen.zone == zone and chosen.event == event and reader.chosen[chosen.option] or nil
            end
            local matched = key ~= nil and d.byKey[key] ~= nil
            for i, value in pairs(reader.when or {}) do
                if (params[i] or 0) ~= value then matched = false end
            end
            if matched then
                local timer = d.byKey[key]
                if reader.tags then changed = Tags(state, timer, reader, params, now) or changed
                elseif reader.start then changed = Start(state, timer, now) or changed
                elseif reader.ready then changed = Over(state, key, now) or changed
                elseif reader.at then
                    local value = params[reader.at] or 0
                    if reader.idle ~= nil and value == reader.idle then changed = Over(state, key, now) or changed
                    elseif value ~= 0 then changed = Until(state, key, value + (reader.offset or 0)) or changed end
                end
            end
        end
    end
    return changed
end

-- Reading the packets: little-endian numbers, offsets from the packet's start (its four bytes of header included)
local function U16(s, at) local a, b = s:byte(at + 1, at + 2); return a and b and a + b * 256 or nil end
local function U32(s, at)
    local a, b, c, e = s:byte(at + 1, at + 4)
    return e and a + b * 256 + c * 65536 + e * 16777216 or nil
end
local function Params(s, at)
    local params = {}
    for i = 0, 7 do params[i] = U32(s, at + 4 * i) or 0 end
    return params
end

function M.Packet(state, id, s, now, zone)
    if type(s) ~= 'string' or type(state) ~= 'table' then return false end
    local r = Runtime(state)
    if id == 0x00B then
        -- leaving the area (or the game): the server sends every key item table again as the next one is entered
        -- (0x00C's answer), and that list is a baseline too, whoever logs in next
        r.tables, r.event, r.chosen = {}, nil, nil
        return false
    elseif id == 0x00A then
        local area = U16(s, 0x30)
        return area ~= nil and M.Zone(state, area, now) or false
    elseif id == 0x055 then
        local index = U16(s, 0x84)
        if not index or #s < 0x44 then return false end
        return M.KeyItems(state, index, s:sub(5, 0x44), r.zone or zone, now)
    elseif id == 0x032 then
        local area, event = U16(s, 0x0A), U16(s, 0x0C)
        return area ~= nil and event ~= nil and M.Event(state, area, event, 'start', Params('', 0), now) or false
    elseif id == 0x034 then
        local area, event = U16(s, 0x2A), U16(s, 0x2C)
        return area ~= nil and event ~= nil and M.Event(state, area, event, 'start', Params(s, 0x08), now) or false
    elseif id == 0x05C then
        local running = r.event
        if not running or #s < 0x24 then return false end
        return M.Event(state, running.zone, running.event, 'update', Params(s, 0x04), now)
    end
    return false
end

-- 0x05B: the option at 0x08, whether the event goes on (1) at 0x0E, its area and id at 0x10 and 0x12
function M.Outgoing(state, id, s)
    if id ~= 0x05B or type(s) ~= 'string' or type(state) ~= 'table' or #s < 0x14 then return end
    if U16(s, 0x0E) ~= 1 then return end
    M.Chosen(state, U16(s, 0x10), U16(s, 0x12), U32(s, 0x08))
end

-- Words for a wait (winxi.infopanel.tips'): 2d 4h, 1d, 4h 12m, 1h, 12m, under 1m
M.Duration = require('winxi.infopanel.tips').Duration
local function When(at) return os.date('%a %H:%M', at) end

function M.Build(state, now)
    local d = Data()
    local rows = {}
    if not d or type(state) ~= 'table' then return rows end
    for order, timer in ipairs(d.timers) do
        local entry = state[timer.key]
        if type(entry) == 'table' then
            local row = { key = timer.key, name = timer.name, label = timer.name, order = order }
            if timer.kind == 'tags' then
                if entry.period and (entry.zero or entry.stock) then
                    local stock, most = Stock(timer, entry, now)
                    local count = ('%d of %d'):format(stock, most)
                    row.ready = stock >= most
                    row.label = ('%s (%s)'):format(timer.name, count)
                    if row.ready then row.text, row.left = count, 'Ready'
                    else
                        row.at = entry.zero and entry.zero + (stock + 1) * entry.period or nil
                        row.remaining = row.at and row.at - now or nil
                        row.left = row.at and M.Duration(row.remaining) or ''
                        row.text = count .. (row.at and (', next in ' .. row.left) or '')
                        row.when = row.at and When(row.at) or nil
                    end
                    rows[#rows + 1] = row
                end
            elseif entry.at then
                row.at, row.ready = entry.at, entry.at <= now
                row.remaining = math.max(0, entry.at - now)
                if row.ready then row.text, row.left = 'Ready', 'Ready'
                else
                    row.left, row.when = M.Duration(row.remaining), When(entry.at)
                    row.text = 'in ' .. row.left
                end
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.ready ~= b.ready then return not a.ready end
        if not a.ready and a.at ~= b.at then return (a.at or math.huge) < (b.at or math.huge) end
        return a.order < b.order
    end)
    return rows
end

-- A timer by its name or key, loosely: the one named or keyed exactly, else the one whose name or key begins with
-- the words, else the one that has them in it; several, the candidates
function M.Find(words)
    local d = Data()
    words = tostring(words or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    if not d or words == '' then return nil, {} end
    for _, timer in ipairs(d.timers) do
        if timer.key == words or timer.name:lower() == words then return timer, { timer } end
    end
    for _, test in ipairs({
        function(text) return text:sub(1, #words) == words end,
        function(text) return text:find(words, 1, true) ~= nil end,
    }) do
        local found = {}
        for _, timer in ipairs(d.timers) do
            if test(timer.key) or test(timer.name:lower()) then found[#found + 1] = timer end
        end
        if #found == 1 then return found[1], found end
        if #found > 1 then return nil, found end
    end
    return nil, {}
end

function M.Set(state, key, hours, now)
    local d = Data()
    local timer = d and d.byKey[key]
    if not timer then return false end
    local at = now + math.floor(math.max(0, hours) * 3600 + 0.5)
    if timer.kind == 'tags' then
        local period = type(state.tags) == 'table' and state.tags.period or timer.period
        state.tags = { zero = at - (timer.stock or 3) * period, period = period }
    else
        state[key] = { at = at }
    end
    return true
end

function M.Clear(state, key)
    if key == 'all' then
        for k in pairs(state) do state[k] = nil end
        return true
    end
    if state[key] == nil then return false end
    state[key] = nil
    return true
end

local usage = '/winchat timers lists the timers; /winchat timers set <name> <hours> sets one to be ready in that many hours (0: now); /winchat timers clear <name|all> forgets one or all.'
local function Names(list)
    local names = {}
    for _, timer in ipairs(list) do names[#names + 1] = timer.name end
    return table.concat(names, ', ')
end

-- args as the shell gives them: '/winchat', 'timers', then the words; true when the state changed
function M.Command(state, args, say, now)
    local verb = args[3] and args[3]:lower()
    if verb == nil or verb == 'list' then
        local rows = M.Build(state, now)
        if #rows == 0 then say('No timers known yet. They start as you pick up an ENM\'s key item, draw an Assault tag, enter Limbus or Dynamis, or talk to the NPC who keeps the wait.'); return false end
        for _, row in ipairs(rows) do say(('%s: %s%s'):format(row.name, row.text, row.when and (' (' .. row.when .. ')') or '')) end
        return false
    end
    if verb == 'set' then
        local hours = tonumber(args[#args])
        local words = table.concat(args, ' ', 4, #args - 1)
        if #args < 5 or not hours or hours ~= hours or hours < 0 or hours > 24 * 365 then say(usage); return false end
        local timer, candidates = M.Find(words)
        if not timer then
            say(#candidates > 0 and ('"%s" could be: %s.'):format(words, Names(candidates)) or ('No timer is called "%s". The timers: %s.'):format(words, Names(M.Timers())))
            return false
        end
        M.Set(state, timer.key, hours, now)
        say(timer.kind == 'tags' and ('%s: full in %s.'):format(timer.name, M.Duration(hours * 3600))
            or hours == 0 and ('%s: ready now.'):format(timer.name)
            or ('%s: ready in %s (%s).'):format(timer.name, M.Duration(hours * 3600), When(state[timer.key].at)))
        return true
    end
    if verb == 'clear' then
        local words = table.concat(args, ' ', 4)
        if words == '' then say(usage); return false end
        if words:lower() == 'all' then M.Clear(state, 'all'); say('Every timer forgotten.'); return true end
        local timer, candidates = M.Find(words)
        if not timer then
            say(#candidates > 0 and ('"%s" could be: %s.'):format(words, Names(candidates)) or ('No timer is called "%s".'):format(words))
            return false
        end
        local had = M.Clear(state, timer.key)
        say(had and ('%s forgotten.'):format(timer.name) or ('%s was not known.'):format(timer.name))
        return had
    end
    say(usage)
    return false
end

return M
