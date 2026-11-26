-- Isolated, deterministic sample observations. Never written into the live session.
local core = require('parse_core')
local M = { Duration = 180 }
local names = { 'Aldric', 'Brigid', 'Caelum', 'Dahlia', 'Emrys', 'Fiora', 'Galen', 'Hazel',
    'Iona', 'Jasper', 'Kaida', 'Lorien', 'Mira', 'Nolan', 'Orla', 'Perrin', 'Quinn', 'Rowan' }
-- their jobs, main and support (the server's ids: WAR/NIN, MNK/WAR, SAM/WAR, THF/NIN, DRK/SAM, RNG/NIN, ...)
local jobs = { { 1, 13 }, { 2, 1 }, { 12, 1 }, { 6, 13 }, { 8, 12 }, { 11, 13 }, { 14, 1 }, { 13, 1 }, { 4, 3 },
    { 5, 4 }, { 3, 5 }, { 10, 3 }, { 17, 13 }, { 18, 2 }, { 7, 1 }, { 15, 3 }, { 19, 13 }, { 9, 3 } }
M.Jobs = jobs
-- The i-th made-up person
local function Person(i)
    local job = jobs[i] or jobs[1]
    return { key = 'preview:' .. i, id = i, name = names[i], kind = 'party', job = job[1], sub = job[2] }
end
M.Person = Person
function M.New(count)
    local model = core.New()
    local target = { key = 'preview:target', id = 100, name = 'Training Target', kind = 'mob' }
    local events = {}
    local function emit(actor, category, damage, outcome, critical)
        events[#events + 1] = { actor = actor, target = target, category = category,
            damage = damage, outcome = outcome, critical = critical, ability = 42, ability_category = 1 }
    end
    for i = 1, count do
        local actor = Person(i)
        for hit = 1, 40 do
            local miss = hit % (5 + i % 6) == 0
            emit(actor, 'melee', miss and 0 or (19 - i) * 135 + hit * 7, miss and 'miss' or 'hit', not miss and hit % 4 == 0)
        end
        for shot = 1, 12 do
            local miss = shot % (3 + i % 5) == 0
            emit(actor, 'ranged', miss and 0 or (19 - i) * 95, miss and 'miss' or 'hit', not miss and shot % 5 == 0)
        end
        emit(actor, 'ws', (19 - i) * 2200, 'hit')
        emit(actor, 'ws_count', 0, 'excluded')
        events[#events + 1] = { actor = actor, target = target, category = 'ws_hits', damage = 0,
            hits = 4 - i % 3, misses = i % 3, ability = 42, ability_category = 3 }
        events[#events + 1] = { actor = actor, target = target, category = 'magic_accuracy', damage = 0,
            hits = 20 - i % 5, misses = i % 4, excluded = 1, ability = 42, ability_category = 4 }
        emit(actor, 'spell', i * 700, 'hit')
        emit(actor, 'skillchain', (19 - i) * 600, 'hit')
        -- Separate pet observations demonstrate the real grouping setting, too.
        if i % 3 == 0 then
            local pet = { key = 'preview:pet:' .. i, id = 200 + i, name = 'Companion', kind = 'pet',
                owner_id = i, owner_key = actor.key, owner_name = actor.name }
            emit(pet, 'melee', i * 1100, 'hit')
        end
    end
    M.Others(events, count, target)
    model:Record(events, {}, 0)
    model:Pause(M.Duration)
    return model
end
-- A little damage taken and healing beside the damage dealt (their own ledgers: the dealt figures above
-- are the same with or without them)
function M.Others(events, count, target)
    for i = 1, count do
        local actor = Person(i)
        local tank = i == 1
        for hit = 1, tank and 30 or 4 do
            local outcome = hit % 6 == 0 and 'miss' or hit % 7 == 0 and 'excluded' or 'hit'
            events[#events + 1] = { ledger = 'taken', actor = actor, target = target, category = 'melee',
                damage = outcome == 'hit' and 180 + hit * 3 or 0, outcome = outcome, critical = hit % 9 == 0,
                avoid = outcome == 'excluded' and (hit % 2 == 0 and 'shadows' or 'parried') or nil, ability = 0, ability_category = 1 }
        end
        events[#events + 1] = { ledger = 'taken', actor = actor, target = target, category = 'mob_skill',
            damage = 600 + i * 20, outcome = 'hit', ability = 300, ability_category = 11 }
        if i % 4 == 2 then
            -- a healer: cures on everyone up to six
            for to = 1, math.min(count, 6) do
                local healed = Person(to)
                events[#events + 1] = { ledger = 'healing', actor = actor, target = healed, category = 'spell',
                    damage = 300 + to * 25, outcome = 'hit', ability = 3, ability_category = 4 }
            end
        end
    end
end
-- A session with two closed fights and one open, for a fight list (the open one's clock reads to
-- M.Duration): fight 1 a single Training Target, fight 2 two of them, fight 3 still going.
-- Built through Session:Record, never the live session.
function M.Session(count)
    local session = require('parse_session').Sample()
    local spans = { { 0, 40, 1 }, { 60, 110, 2 }, { 150, 175, 1 } }
    for number, span in ipairs(spans) do
        local targets = {}
        for m = 1, span[3] do
            targets[m] = { key = 'preview:target:' .. number .. ':' .. m, id = 100 + number * 10 + m,
                name = 'Training Target', kind = 'mob' }
        end
        for t = span[1], span[2], 5 do
            for _, target in ipairs(targets) do
                local events = {}
                for i = 1, count do
                    local actor = Person(i)
                    events[#events + 1] = { actor = actor, target = target, category = 'melee',
                        damage = (19 - i) * 40 + t, outcome = 'hit', ability = 0, ability_category = 1 }
                end
                M.Others(events, math.min(count, 2), target)
                session:Record(events, {}, t)
            end
        end
        if number < #spans then
            for _, target in ipairs(targets) do session:Defeated(target.id, span[2] + 1) end
        end
    end
    return session
end
-- The test preview as the windows use it: the overall figures are New's (the same people and numbers as
-- ever), the fights to choose from are Session's. It answers what the windows ask of the live session.
local Preview = {}; Preview.__index = Preview
function M.Preview(count)
    return setmetatable({ core = M.New(count), sample = M.Session(count) }, Preview)
end
function Preview:Snapshot(now, options)
    if options and options.fight ~= nil then return self.sample:Snapshot(now, options) end
    return self.core:Snapshot(now, options)
end
function Preview:Tick() end
function Preview:CoreFor(number)
    if number == nil then return self.core end
    return self.sample:CoreFor(number)
end
function Preview:Fights(now) return self.sample:Fights(now) end
function Preview:Fight(number) return self.sample:Fight(number) end
function Preview:OpenFight(now) return self.sample:OpenFight(now) end
function Preview:CurrentFight(now) return self.sample:CurrentFight(now) end
function Preview:LastFight(now) return self.sample:LastFight(now) end
return M
