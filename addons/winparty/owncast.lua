-- owncast: the player's own cast, for the Player panel's cast bar (player.DrawCast), and nobody else's.
-- Kept apart from what draws it: action packets go in, and what is being cast, how far it has gone and
-- the time left come out, with no imgui.
--
--     owncast.Use(learned)                 the character's learned spell times (saved.player.castTimes):
--                                          spell id -> seconds, read and written in place
--     owncast.HandlePacket(e, me, now)     each inbound packet; me the player's server id
--     owncast.Current(now, items, ranged)  the cast to show, or nil: { kind, id, name, progress, timer,
--                                          ended }; items and ranged false leave those out
--     owncast.TakeSave(now)                true when the learned times want writing to disk (once)
--     owncast.Clear()                      no cast in progress (what was learned is kept)
--     owncast.Active()                     whether there is a cast, or one just ended, to show
--
-- The server says when a cast starts and when it ends, but never how long it will take: the start (0x028
-- category 8, a spell; 9, an item; 12, a ranged attack, each with the param's low half 'ca', 0x6163) has
-- no time in it, and the time the server takes (fast cast, gear, statuses) cannot be worked out here. So
-- each cast is measured, from its start to its finish (category 4, the spell; 5, the item; 2, the shot),
-- and the next cast of the same thing is timed by the last one's measure, shown plain ('1.8s'). With none
-- measured yet a spell is timed by its base time (winxi.castbar's Seconds) and an item by its resource's
-- cast time, each marked '~'; with neither, the time is counted up ('+1.2s'). A cast interrupted (the
-- param's low half 'sp', 0x7073, on the start's category) teaches nothing, nor does one lost to a change
-- of area (0x00A, 0x00B) or one whose finish never came (dropped its time and 10 s after it began), nor
-- a spell's finish that says it was stopped (paralysed or intimidated: its result's animation 508).
-- Spells' measures are kept per character (owncast.Use); items' and ranged attacks' for the session.
-- (Server: src/map/enums/action/category.h, enums/four_cc.h; item_state.cpp, range_state.cpp,
-- action/interrupts.cpp.)
local castbar = require('winxi.castbar')

local owncast = { }

local START, INTERRUPT = 0x6163, 0x7073
local STOPPED = 508 -- a result's animation for an action stopped (ActionAnimation::SkillInterrupt)
local starts = { [8] = 'spell', [9] = 'item', [12] = 'ranged' }
local finishes = { [4] = 'spell', [5] = 'item', [2] = 'ranged' }
local GRACE = 10              -- a cast with no finish is dropped this long after its time
local LEAST, MOST = 0.1, 60   -- a measure outside these is not believed
local CHANGE = 0.05           -- a learned spell time is written to disk only when it moves this far
local SAVE_GAP = 5            -- and never more often than once in this long
owncast.Change, owncast.SaveGap = CHANGE, SAVE_GAP
-- how long an ended cast stays: winxi.castbar's (Interrupted 0.6 s, completed 0.25 s)
local ended = castbar.EndedSeconds or { interrupted = 0.6, completed = 0.25 }
owncast.EndedSeconds = ended

local learned = { }                                  -- saved, per character: spell id -> seconds
local measured = { spell = { }, item = { }, ranged = { } } -- this session's, the newest: kind -> id -> seconds
local names = { spell = { }, item = { } }
local itemBase = { }
local dirty, lastSave = false, nil

-- The one cast followed; active false when there is none. Its fields are kept as they were last shown,
-- for the bar to fade out with.
local cast = { active = false, kind = nil, id = 0, name = '', started = 0, expected = nil, mark = '', limit = 0,
    sequence = nil, ended = nil, endedAt = 0, progress = 0, timer = '', tenth = nil }

-- A length-bounded reader (as winxi.castbar's): nil past the end of the bytes received
local function read(data, at, width)
    if at + width > #data * 8 then return nil end
    local index, shift = math.floor(at / 8) + 1, at % 8
    local value, factor = 0, 1
    while width > 0 do
        local take = math.min(8 - shift, width)
        value = value + math.floor(data:byte(index) / 2 ^ shift) % 2 ^ take * factor
        factor = factor * 2 ^ take
        width = width - take
        index, shift = index + 1, 0
    end
    return value
end

local function Valid(seconds)
    return type(seconds) == 'number' and seconds == seconds and seconds >= LEAST and seconds <= MOST
end

function owncast.Use(table)
    if table ~= learned then measured.spell = { } end
    learned = type(table) == 'table' and table or { }
    -- whatever is there that is not a spell's number and a believable time is dropped
    local wrong = nil
    for id, seconds in pairs(learned) do
        if type(id) ~= 'number' or not Valid(seconds) then
            wrong = wrong or { }
            wrong[#wrong + 1] = id
        end
    end
    if wrong then
        for _, id in ipairs(wrong) do
            local number, seconds = tonumber(id), learned[id]
            learned[id] = nil
            if number and Valid(seconds) then learned[number] = seconds end
        end
    end
    dirty = false
end

function owncast.Clear()
    cast.active = false
end

-- Whether a cast is being followed, or has just ended: nothing need be drawn otherwise
function owncast.Active()
    return cast.active
end

local function Resource(kind, id)
    local cache = names[kind]
    if cache[id] == nil then
        local ok, record = pcall(function()
            local resources = AshitaCore:GetResourceManager()
            if kind == 'spell' then return resources:GetSpellById(id) end
            return resources:GetItemById(id)
        end)
        local name = ok and record and record.Name and record.Name[1]
        cache[id] = type(name) == 'string' and name ~= '' and name or ((kind == 'spell' and 'Spell ' or 'Item ') .. id)
        if kind == 'item' then
            -- the item's cast time, in seconds as the server's item_usable activation is
            local seconds = ok and record and tonumber(record.CastTime)
            itemBase[id] = (seconds and seconds > 0 and seconds <= 30) and seconds or false
        end
    end
    return cache[id]
end

local function Start(kind, id, sequence, now)
    local known, base
    if kind == 'spell' then
        known, base = measured.spell[id] or learned[id], castbar.Seconds('spell', id)
        cast.name = Resource('spell', id)
    elseif kind == 'item' then
        cast.name = Resource('item', id)
        known, base = measured.item[id], itemBase[id] or nil
    else
        cast.name = 'Ranged Attack'
        known = measured.ranged[0]
    end
    cast.active, cast.kind, cast.id, cast.sequence = true, kind, id, sequence
    cast.started, cast.ended, cast.tenth = now, nil, nil
    cast.expected = known or base
    cast.mark = known and '' or (base and '~' or '+')
    cast.limit = now + math.max(known or 0, base or 0) + GRACE
    cast.progress, cast.timer = 0, ''
end

local function Learn(now)
    local took = now - cast.started
    if now >= cast.limit or not Valid(took) then return end
    took = math.floor(took * 100 + 0.5) / 100
    measured[cast.kind][cast.id] = took
    if cast.kind == 'spell' then
        local old = learned[cast.id]
        if old == nil or math.abs(took - old) >= CHANGE - 1e-9 then
            learned[cast.id] = took
            dirty = true
        end
    end
end

local function End(how, now)
    cast.ended, cast.endedAt, cast.progress = how, now, 1
end

function owncast.HandlePacket(e, me, now)
    if e.id == 0x00A or e.id == 0x00B then
        cast.active = false
        return
    end
    if e.id ~= 0x028 or e.blocked then return end
    local data = e.data
    if type(data) ~= 'string' or #data < 19 or not me or me == 0 then return end
    if read(data, 40, 32) ~= me then return end
    local category, param = read(data, 82, 4), read(data, 86, 32)
    local live = cast.active and not cast.ended
    local kind = starts[category]
    if kind then
        local half = param % 65536
        if half == INTERRUPT then
            if live and cast.kind == kind then End('interrupted', now) end
            return
        end
        if half ~= START then return end
        local id = 0
        if kind ~= 'ranged' then
            -- the spell or item is the first result's value, of the first target
            local targets, results = read(data, 72, 6), read(data, 182, 4)
            if not targets or targets == 0 or not results or results == 0 then return end
            id = read(data, 213, 17)
            if not id or id == 0 or id > 65535 then return end
        end
        local sequence = read(data, 16, 16)
        if live and cast.kind == kind and cast.id == id and cast.sequence == sequence then return end
        Start(kind, id, sequence, now)
        return
    end
    -- a spell paralysed or intimidated is a finish whose result is the interruption's animation, the
    -- interruption itself coming after it (action/interrupts.cpp, MagicParalyzed)
    if category == 4 and live and (read(data, 182, 4) or 0) > 0 and read(data, 191, 12) == STOPPED then
        End('interrupted', now)
        return
    end
    kind = finishes[category]
    if kind and live and cast.kind == kind and (kind == 'ranged' or cast.id == param) then
        Learn(now)
        End('completed', now)
    end
end

function owncast.Current(now, items, ranged)
    if not cast.active then return nil end
    if cast.ended then
        if now - cast.endedAt >= ended[cast.ended] then
            cast.active = false
            return nil
        end
    elseif now >= cast.limit then
        cast.active = false
        return nil
    else
        local elapsed = math.max(0, now - cast.started)
        local expected, remaining = cast.expected, elapsed
        if expected then
            -- a finish later than the time holds the bar full until it comes
            cast.progress = math.min(1, elapsed / expected)
            remaining = math.max(0, expected - elapsed)
        else
            cast.progress = 0
        end
        local tenth = math.floor(remaining * 10 + 0.5)
        if tenth ~= cast.tenth then
            cast.tenth = tenth
            cast.timer = ('%s%.1fs'):format(cast.mark, tenth / 10)
        end
    end
    if (cast.kind == 'item' and items == false) or (cast.kind == 'ranged' and ranged == false) then return nil end
    return cast
end

function owncast.TakeSave(now)
    if not dirty or (lastSave ~= nil and now - lastSave < SAVE_GAP and now >= lastSave) then return false end
    dirty, lastSave = false, now
    return true
end

-- For the checks: what has been measured this session
function owncast.Measured(kind, id)
    return measured[kind][id]
end

return owncast
