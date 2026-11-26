local packet = require('parse_packet')
local classify = require('parse_classify')
local core = require('parse_core')
local capture = require('parse_capture')
local M = {}
local Session = {}; Session.__index = Session
-----------------------------------------------------------------------------------------------------
-- A session: the overall accounting (self.core, every ledger: see parse_core) and the fights it is
-- split into. Fights never change the overall totals: each event is recorded into the overall core
-- and, as well, into the open fight's own core.
--
-- Fights
--   A fight opens at the first event involving a mob (damage dealt or taken) while none is open and
--   recording runs; healing alone never opens one, but is recorded into an open one. It closes:
--     'timeout'  no event involving a mob for fightTimeout seconds (worked out lazily: on the next
--                event, defeat, Tick or query, so live and replay close it alike and at its last event),
--     'defeat'   every mob it involved (hit, or hit someone) reported defeated (Defeated, from 0x029),
--     'pause', 'zone' on Pause or Zone, and on Reset it is dropped with the history.
--   A Gap (a reload) leaves it open where its last event was less than fightTimeout before the gap's
--   end, the gap left out of its length; otherwise it is closed at its last event, as a timeout.
--   Derived WS results (WSResult) go into an open fight but never open one or keep it open.
--   A fight: { number, core, start, last (its last event involving a mob), closed (true once closed),
--   reason, mobs[id] = info, mob_count, alive, defeated[id] = time }. Its duration is last - start once
--   closed, now - start while open (no pause falls inside a fight: a pause closes it).
--   The last fightsKept closed fights are kept, oldest dropped; numbers run from 1 since the last Reset.
--
-- API for the windows (all take now, the same clock as Process):
--   session:Tick(now)                 closes the open fight if it has timed out (cheap; call each frame)
--   session:Fights(now)               list, oldest first, the open one last: { number, name, start,
--                                     duration, damage (total dealt), open, reason, mobs (count) }
--   session:OpenFight(now)            the open fight, or nil
--   session:CurrentFight(now)         the open fight, or else the last ended; nil where there is none
--   session:LastFight(now)            the last fight ended, or nil
--   session:Fight(number)             a kept or open fight by number, or nil
--   session:FightName(fight)          the mob dealt the most damage, '+N' for the others ('Crab +2')
--   session:FightDuration(fight, now)
--   session:Snapshot(now, options)    options as Core:Snapshot's (ledger, categories, combinePets,
--                                     includeSkillchains, target) plus fight = number (nil: overall).
--                                     A fight's snapshot uses its own duration and adds fight, name and
--                                     open; running is whether it is open. nil for a fight not kept.
--   session:Defeated(id, now)         a mob reported defeated (0x029 messages 6 and 20; 97 is harmless)
--   session:Gap(from, to)             nothing was read from from to to (a reload): left out of the clock
--   session.fightTimeout (30), session.fightsKept (20) may be set at any time.
--   session.whole                     a whole log looked back at (parse_history): a reset replayed there
--                                     (Boundary) ends the fight going on and the clock waits for the next
--                                     blow, but nothing before it is cleared and fight numbers run on
-----------------------------------------------------------------------------------------------------
M.FightTimeout, M.FightsKept = 30, 20
local function Create()
    return setmetatable({ core = core.New(), diagnostics = { packets = 0, malformed = 0, unresolved = 0 }, epoch = 1,
        fights = {}, fight = nil, fight_number = 0, fightTimeout = M.FightTimeout, fightsKept = M.FightsKept }, Session)
end
M.New = Create
-- The same, for a sample (parse_preview): never the one a check's stand-in takes, watching New, for the live session
M.Sample = Create
-----------------------------------------------------------------------------------------------------
-- The log: every record a capture would hold, written as it is read, to a file of the addon's making.
--   session.logOpen   set by the addon to turn the log on: a function returning an open file, or nil
--                     and why not. It is called at the first packet recorded, so a session in which
--                     nothing is fought leaves no file. The file begins as a capture does (the header,
--                     then T, the wall clock, R, and Z with session.zone where it is known), so
--                     tools/parse_replay.lua reads it.
--   session.zone      the zone the player is in (a number the addon keeps; nil where not known)
--   session:EndLog(now)   writes E and closes it; the next packet opens another. E stops nothing, so a
--                         log carried on after a reload (G) replays as one session.
--   session:Zone(now, id) a zone change: Z to an open log (paused or not), and recording paused
--   session:LogPacket(now, id, data)  a packet kept as it came (P), to an open log only, paused or not;
--                     it never opens one. The experience messages, which the session does not read.
--   session.logError      why the log stopped, where a file could not be made or written to
-- Unlike a capture it resets nothing and is not written out at each record: at most every LogFlush
-- seconds (on a record or a Tick), and on a pause, a zone change and the close.
-----------------------------------------------------------------------------------------------------
M.LogFlush = 5
function Session:CloseLog()
    if self.log then self.log:close(); self.log = nil end
end
function Session:FlushLog(now)
    if self.log and self.logUnwritten then
        self.log:flush()
        self.logUnwritten, self.logFlushed = false, now
    end
end
function Session:EndLog(now)
    if self.log then self:WriteLog(capture.End(now), now) end
    self:CloseLog()
end
-- opens: a packet's record, which alone opens the file
function Session:WriteLog(text, now, opens)
    if not self.log then
        if not opens or not self.logOpen then return end
        local file, why = self.logOpen()
        if not file then self.logError, self.logOpen = tostring(why), nil; return end
        self.log, self.logError, self.logFlushed = file, nil, now
        text = capture.Header .. capture.Wall(now, (self.wall or os.time)()) .. capture.Control('R', now)
            .. (self.zone and capture.Zone(now, self.zone) or '') .. text
    end
    local ok, why = self.log:write(text)
    if not ok then self.logError, self.logOpen = tostring(why), nil; self:CloseLog(); return end
    self.logUnwritten = true
    if now - (self.logFlushed or now) >= M.LogFlush then self:FlushLog(now) end
end
-- Whether a record has anywhere to go (so none is made for nothing)
function Session:Recording()
    return self.file ~= nil or self.log ~= nil or self.logOpen ~= nil
end
-- A record to the capture and the log. now: the record's time; opens: see WriteLog
function Session:Write(text, now, opens)
    if now then self:WriteLog(text, now, opens) end
    if not self.file then return false end
    local ok, err = self.file:write(text)
    if ok then ok, err = self.file:flush() end
    if not ok then self.error = tostring(err); self:CloseCapture() end
    return ok ~= nil and ok ~= false
end
function Session:CloseCapture()
    if self.file then self.file:close(); self.file = nil end
end
function Session:EndCapture(now)
    -- Freeze the offline timeline at capture-off without stopping live accounting.
    if self.file then self:Write(capture.Control('S', now)) end
    self:CloseCapture()
end
function Session:StartCapture(file, now)
    self:EndCapture(now)
    self.file = file
    if self:Write(capture.Header) then self:Reset(now) end
end
function Session:Reset(now)
    self.core:Reset(now)
    self.diagnostics = { packets = 0, malformed = 0, unresolved = 0 }
    self.error = nil
    self.fights, self.fight, self.fight_number = {}, nil, 0
    self:Write(capture.Control('R', now), now)
end
-- A reset in a whole log (session.whole): the open fight ended ('clear'), the clock stopped until the next
-- blow and recording going, as after a reset, the totals and fights kept
function Session:Boundary(now)
    self:CloseFight('clear')
    self.core:Pause(now)
    self.core.running = true
end
function Session:Pause(now)
    self:CloseFight('pause')
    self.core:Pause(now)
    self:Write(capture.Control('S', now), now)
    self:FlushLog(now)
end
function Session:Resume(now)
    self.core:Resume(now)
    self:Write(capture.Control('U', now), now)
end
-- id: the zone arrived in, or nil where it is not known
function Session:Zone(now, id)
    self:CloseFight('zone')
    if id then
        self.zone = id
        self:WriteLog(capture.Zone(now, id), now)
    end
    self:Pause(now)
    self.epoch = self.epoch + 1
end
function Session:LogPacket(now, id, data)
    if self.log then self:WriteLog(capture.Packet(now, id, data), now) end
end
-- Nothing was read between from and to (a reload; to is never before from): the time between is out
-- of the clock, the open fight carried on or ended (see Fights), and G written to an open log
function Session:Gap(from, to)
    to = math.max(to, from)
    self.core:Gap(from, to)
    local fight = self.fight
    if fight then
        if to - fight.last < (tonumber(self.fightTimeout) or M.FightTimeout) then
            local gap = to - from
            fight.start, fight.last = fight.start + gap, fight.last + gap
            fight.core:Gap(from, to)
        else
            self:CloseFight('timeout')
        end
    end
    self:WriteLog(capture.Gap(from, to), to)
end
-----------------------------------------------------------------------------------------------------
-- Fights
-----------------------------------------------------------------------------------------------------
function Session:CloseFight(reason)
    local fight = self.fight
    if not fight then return end
    fight.closed, fight.reason, self.fight = true, reason, nil
    local kept = self.fights
    kept[#kept + 1] = fight
    local limit = math.max(0, math.floor(tonumber(self.fightsKept) or M.FightsKept))
    while #kept > limit do table.remove(kept, 1) end
end
function Session:Tick(now)
    local fight = self.fight
    if fight and now - fight.last >= (tonumber(self.fightTimeout) or M.FightTimeout) then self:CloseFight('timeout') end
    if self.logUnwritten and now - (self.logFlushed or now) >= M.LogFlush then self:FlushLog(now) end
end
-- events into the open fight (opening one where a mob is involved); derived: a WS result, which neither
-- opens nor extends a fight
function Session:RecordFight(events, now, derived)
    if #events == 0 then return end
    self:Tick(now)
    local mob = false
    if not derived then
        for _, event in ipairs(events) do
            if event.ledger ~= 'healing' then mob = true; break end
        end
    end
    local fight = self.fight
    if not fight then
        if not mob then return end
        self.fight_number = self.fight_number + 1
        fight = { number = self.fight_number, core = core.New(false), start = now, last = now,
            mobs = {}, order = {}, mob_count = 0, alive = 0, defeated = {} }
        self.fight = fight
    end
    fight.core:Record(events, nil, now)
    if mob then
        fight.last = now
        for _, event in ipairs(events) do
            -- dealt and taken events alike have the mob as their target
            local target = event.ledger ~= 'healing' and event.target
            if target and target.id and not fight.mobs[target.id] then
                fight.mobs[target.id] = target
                fight.mob_count, fight.alive = fight.mob_count + 1, fight.alive + 1
                fight.order[target.id] = fight.mob_count
            end
        end
    end
end
function Session:Defeated(id, now)
    if not self.core.running or not id then return end
    if self:Recording() then self:Write(capture.Defeat(now, id), now) end
    self:Tick(now)
    local fight = self.fight
    if not fight or not fight.mobs[id] or fight.defeated[id] then return end
    fight.defeated[id] = now
    fight.alive = fight.alive - 1
    if fight.alive <= 0 then self:CloseFight('defeat') end
end
function Session:OpenFight(now)
    if now then self:Tick(now) end
    return self.fight
end
-- What Current Fight shows: the open fight, or the last one ended; nil where there is none
function Session:CurrentFight(now)
    return self:OpenFight(now) or self.fights[#self.fights]
end
-- The last fight ended (kept), or nil
function Session:LastFight(now)
    if now then self:Tick(now) end
    return self.fights[#self.fights]
end
-- The core holding what is shown: a fight's (by number), or the overall one; nil for a fight not kept
function Session:CoreFor(number)
    if number == nil then return self.core end
    local fight = self:Fight(number)
    return fight and fight.core or nil
end
function Session:Fight(number)
    if self.fight and self.fight.number == number then return self.fight end
    for _, fight in ipairs(self.fights) do
        if fight.number == number then return fight end
    end
    return nil
end
function Session:FightDuration(fight, now)
    local finish = fight.closed and fight.last or math.max(fight.last, now or fight.last)
    return math.max(0, finish - fight.start)
end
function Session:FightName(fight)
    local damage = {}
    for _, actor in pairs(fight.core.actors) do
        for _, target in pairs(actor.targets) do
            local id = target.info.id
            if id then
                for _, stat in pairs(target.categories) do damage[id] = (damage[id] or 0) + stat.damage end
            end
        end
    end
    local best
    for id, info in pairs(fight.mobs) do
        if not best or (damage[id] or 0) > (damage[best] or 0)
            or ((damage[id] or 0) == (damage[best] or 0) and fight.order[id] < fight.order[best]) then
            best = id
        end
    end
    if not best then return ('Fight %d'):format(fight.number) end
    local name = fight.mobs[best].name or ('Fight %d'):format(fight.number)
    if fight.mob_count > 1 then name = ('%s +%d'):format(name, fight.mob_count - 1) end
    return name
end
function Session:Fights(now)
    if now then self:Tick(now) end
    local list = {}
    local function summary(fight)
        list[#list + 1] = { number = fight.number, name = self:FightName(fight), start = fight.start,
            duration = self:FightDuration(fight, now), damage = fight.core:Total('dealt'),
            open = not fight.closed, reason = fight.reason, mobs = fight.mob_count }
    end
    for _, fight in ipairs(self.fights) do summary(fight) end
    if self.fight then summary(self.fight) end
    return list
end
function Session:Snapshot(now, options)
    options = options or {}
    if options.fight == nil then return self.core:Snapshot(now, options) end
    self:Tick(now)
    local fight = self:Fight(options.fight)
    if not fight then return nil end
    local snapshot = fight.core:Snapshot(now, options, self:FightDuration(fight, now))
    snapshot.running, snapshot.open = not fight.closed, not fight.closed
    snapshot.fight, snapshot.name = fight.number, self:FightName(fight)
    return snapshot
end
-----------------------------------------------------------------------------------------------------
-- Recording
-----------------------------------------------------------------------------------------------------
-- Classified events into the overall core and the open fight (what Process does after decoding; the
-- test preview builds its sample fights through it too)
function Session:Record(events, unknown, now, other)
    self.core:Record(events, unknown, now, other)
    if self.core.running then self:RecordFight(events, now) end
end
function Session:Process(data, now, resolve)
    if not self.core.running then return false end
    local action, err = packet.Decode(data)
    if not action then
        self.diagnostics.malformed = self.diagnostics.malformed + 1
        self.error = err
        return false
    end
    self.diagnostics.packets = self.diagnostics.packets + 1
    local identities = {}
    local function identity(id)
        if not identities[id] then
            local info = resolve(id)
            if not info then
                info = { id = id, key = tostring(self.epoch) .. ':' .. tostring(id), kind = 'other', name = 'Unresolved' }
            end
            identities[id] = info
            if info.kind == 'other' then self.diagnostics.unresolved = self.diagnostics.unresolved + 1 end
        end
        return identities[id]
    end
    local events, unknown, other = classify.Events(action, identity)
    self:Record(events, unknown, now, other)
    if self:Recording() then self:Write(capture.Data(now, data, identities), now, true) end
    return true, action, events
end
function Session:WSResult(result, now)
    if not self.core.running then return end
    local event = { actor = result.actor, target = result.target, ability = result.ability, ability_category = 3,
        category = result.hits ~= nil and 'ws_hits' or 'ws_unknown', damage = 0,
        hits = result.hits or 0, misses = result.misses or 0, excluded = result.hits == nil and 1 or 0,
        reason = result.reason, tp = result.tp, calibration = result.profile }
    self.core:Record({ event }, {}, now)
    self:RecordFight({ event }, now, true)
    if self:Recording() then self:Write(capture.WS(now, result), now) end
end
function Session:Replay(record)
    if record.kind == 'T' or record.kind == 'E' or record.kind == 'Z' or record.kind == 'P' then return true
    elseif record.kind == 'G' then self:Gap(record.from, record.time)
    elseif record.kind == 'R' then
        if self.whole then self:Boundary(record.time) else self:Reset(record.time) end
    elseif record.kind == 'S' then self:Pause(record.time)
    elseif record.kind == 'U' then self:Resume(record.time)
    elseif record.kind == 'K' then self:Defeated(record.id, record.time)
    elseif record.kind == 'W' then
        if not self.core.running then return false end
        local actor = self.core.actors[record.actor_key]
        local target = actor and actor.targets[record.target_key]
        if not target then return false end
        local result = { actor = actor.info, target = target.info, ability = record.ability,
            tp = record.tp >= 0 and record.tp or nil, profile = { base = record.base, store = record.store, attempts = record.attempts } }
        if record.reason == '' then
            local hits, misses = require('parse_ws').Solve(record.tp, result.profile, record.hits > 0)
            if hits == nil or hits ~= record.hits or misses ~= record.misses then return false end
            result.hits, result.misses = hits, misses
        else
            if record.hits ~= -1 or record.misses ~= -1 then return false end
            result.reason = record.reason
        end
        self:WSResult(result, record.time)
    else
        return self:Process(record.data, record.time, function(id) return record.identities[id] end)
    end
    return true
end
return M
