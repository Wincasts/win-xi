-- Pure accounting. Entity keys, never display names, own the data. Presentation grouping
-- is reversible: changing pet/skillchain options cannot change recorded observations.
--
-- Three ledgers, kept apart so nothing of one mixes into another's totals:
--   dealt   (event.ledger nil or 'dealt'): a friendly damages a mob. actor = the friendly, target = the mob.
--           These are `self.actors`, as they always were, and the only ledger that starts the encounter
--           clock or counts in event_count, so what the windows show is unchanged by the other two.
--   taken   ('taken'): a mob damages a friendly. actor = the friendly who was hit (the row's owner),
--           target = the mob (the other side). Avoided outcomes carry an extra counter named by
--           event.avoid (see M.Avoids), alongside excluded.
--   healing ('healing'): a friendly restores a friendly's HP. actor = the healer (the row's owner),
--           target = the one healed. damage = HP restored as the packet gives it.
-- Every ledger has the same shape: actors[key] = { info, targets[key] = { info, categories, abilities } },
-- each a bucket (M.Bucket). A bucket's max is the highest single value; it combines as a maximum wherever
-- buckets are merged (add below), every other field as a sum.
local M = {}
local Core = {}; Core.__index = Core
-- The extra counters a taken bucket may carry, one per avoided outcome (each also counts as excluded)
M.Avoids = { 'shadows', 'anticipated', 'dodged', 'parried', 'countered', 'resisted' }
M.Ledgers = { 'dealt', 'taken', 'healing' }
local function bucket()
    return { damage = 0, hits = 0, misses = 0, excluded = 0, criticals = 0, count = 0, max = 0 }
end
M.Bucket = bucket
local function add(to, from)
    for key, value in pairs(from) do
        if key == 'max' then
            if value > (to.max or 0) then to.max = value end
        else
            to[key] = (to[key] or 0) + value
        end
    end
end
M.Add = add
-- history: false leaves out the bounded diagnostic ring (a fight's own core has no need of it)
function M.New(history)
    return setmetatable({ actors = {}, unknown = {}, unknown_other = {}, history = {}, history_next = 1, running = true,
        elapsed = 0, revision = 0, event_count = 0, other_count = 0, keep_history = history ~= false,
        ledgers = nil }, Core):Ledgers()
end
-- ledgers.dealt is self.actors, the same table
function Core:Ledgers()
    self.ledgers = { dealt = self.actors, taken = {}, healing = {} }
    return self
end
function Core:Reset(now)
    self.actors, self.unknown, self.unknown_other, self.history = {}, {}, {}, {}
    self.history_next, self.elapsed, self.since, self.event_count, self.other_count = 1, 0, nil, 0, 0
    self.running, self.revision = true, self.revision + 1
    self:Ledgers()
end
function Core:Pause(now)
    if not self.running then return end
    if self.since then self.elapsed = self.elapsed + math.max(0, now - self.since) end
    self.since, self.running, self.revision = nil, false, self.revision + 1
end
function Core:Resume(now)
    if self.running then return end
    self.running = true
    if self.event_count > 0 then self.since = now end
    self.revision = self.revision + 1
end
-- A gap (a reload): the time from from to to left out of the clock, as a pause and a resume would, without
-- stopping; a paused clock is left as it is
function Core:Gap(from, to)
    if not self.running or not self.since then return end
    self.elapsed = self.elapsed + math.max(0, from - self.since)
    self.since = to
end
function Core:Duration(now)
    return self.elapsed + (self.running and self.since and math.max(0, now - self.since) or 0)
end
-- unknown: the dealt ledger's unclassified messages (what the windows and report count as Unknown).
-- unknownOther: the taken and healing ledgers', keyed '<ledger>:<category>:<part>:<message>', kept apart
-- in self.unknown_other so they never inflate that count.
function Core:Record(events, unknown, now, unknownOther)
    if not self.running then return end
    for key, count in pairs(unknown or {}) do self.unknown[key] = (self.unknown[key] or 0) + count end
    if unknownOther then
        for key, count in pairs(unknownOther) do self.unknown_other[key] = (self.unknown_other[key] or 0) + count end
    end
    for _, event in ipairs(events) do
        local ledger = event.ledger
        local actors
        if ledger == nil or ledger == 'dealt' then
            if not self.since then self.since = now end
            actors = self.actors
        else
            actors = self.ledgers[ledger]
        end
        if actors then
            local id = event.actor.key
            local actor = actors[id]
            if not actor then
                actor = { info = event.actor, targets = {} }
                actors[id] = actor
            end
            -- the first identity seen is kept, but a job known later (or changed) is taken into it
            local job = event.actor.job
            if job and job ~= 0 and actor.info ~= event.actor then
                local info = actor.info
                if info.job ~= job or info.sub ~= event.actor.sub then info.job, info.sub = job, event.actor.sub end
            end
            local target = actor.targets[event.target.key]
            if not target then
                target = { info = event.target, categories = {}, abilities = {} }
                actor.targets[event.target.key] = target
            end
            local stat = bucket()
            stat.damage, stat.count = event.damage or 0, event.count or 1
            stat.max = stat.damage
            stat.hits = event.hits or (event.outcome == 'hit' and 1 or 0)
            stat.misses = event.misses or (event.outcome == 'miss' and 1 or 0)
            stat.excluded = event.excluded or (event.outcome == 'excluded' and 1 or 0)
            stat.criticals = event.critical and 1 or 0
            if event.avoid then stat[event.avoid] = 1 end
            local cat = event.category
            target.categories[cat] = target.categories[cat] or bucket()
            add(target.categories[cat], stat)
            local ability = cat .. ':' .. tostring(event.ability_category) .. ':' .. tostring(event.ability)
            target.abilities[ability] = target.abilities[ability] or bucket()
            add(target.abilities[ability], stat)
            if self.keep_history then
                -- Bounded diagnostic history, including both identities and the exact result.
                self.history[self.history_next] = { time = now, event = event }
                self.history_next = self.history_next % 128 + 1
            end
            if actors == self.actors then self.event_count = self.event_count + 1
            else self.other_count = self.other_count + 1 end
        end
    end
    self.revision = self.revision + 1
end
function M.Rate(stat)
    local trials = stat.hits + stat.misses
    return trials > 0 and stat.hits / trials * 100 or nil
end
function M.MeleeRate(row)
    local melee, ws = row.categories.melee or {}, row.categories.ws_hits or {}
    return M.Rate({ hits = (melee.hits or 0) + (ws.hits or 0), misses = (melee.misses or 0) + (ws.misses or 0) })
end
-- The average value of a bucket's landed results (damage / hits), nil where none landed
function M.Average(stat)
    return stat and stat.hits and stat.hits > 0 and stat.damage / stat.hits or nil
end
-- An ability key ('<category>:<packet category>:<ability id>') taken apart: category (string),
-- packet category (number or nil) and ability id (number or nil). Kept once worked out.
local parts = {}
function M.AbilityParts(key)
    local known = parts[key]
    if not known then
        local category, packet, id = tostring(key):match('^([^:]*):([^:]*):(.*)$')
        known = { category or tostring(key), tonumber(packet), tonumber(id) }
        parts[key] = known
    end
    return known[1], known[2], known[3]
end
-- The sum of a ledger's damage (all categories, skillchains included), as Snapshot's total with no options
function Core:Total(ledger)
    local total = 0
    for _, actor in pairs(self.ledgers[ledger or 'dealt'] or {}) do
        for _, target in pairs(actor.targets) do
            for _, stat in pairs(target.categories) do total = total + stat.damage end
        end
    end
    return total
end
-- A set from options.categories, which may be a set ({ skillchain = true }) or a list ({ 'skillchain' })
local function categorySet(categories)
    if type(categories) ~= 'table' then return nil end
    if categories[1] == nil then return categories end
    local set = {}
    for _, name in ipairs(categories) do set[name] = true end
    return set
end
-- options (all optional; none given = exactly the snapshot as it always was):
--   ledger             'dealt' (default), 'taken' or 'healing'
--   combinePets        pets' rows go under their owners' (any ledger: a pet hit, or a pet healing)
--   includeSkillchains false leaves the skillchain category out
--   target             only results against this target key
--   categories         only these categories (set or list); rows, totals, shares and DPS are worked out
--                      over them alone, and rows with none of them are left out
-- duration: the seconds DPS is worked out over, in place of this core's encounter clock (a fight's).
-- Rows: key, name, job and sub (the person's main and support job ids, nil where not known), damage, dps,
-- share, max (highest single value), members (set of actor keys),
-- categories[name] and abilities[key] (buckets). The snapshot: rows (sorted by damage), total, duration,
-- running, ledger.
function Core:Snapshot(now, options, duration)
    options = options or {}
    local ledger = options.ledger or 'dealt'
    local source = self.ledgers[ledger] or {}
    local chosen = categorySet(options.categories)
    local rows, total = {}, 0
    for key, actor in pairs(source) do
        local info = actor.info
        local group = options.combinePets and info.owner_key or key
        local row = rows[group]
        if not row then
            row = { key = group, name = group ~= key and (info.owner_name or tostring(info.owner_id)) or info.name,
                damage = 0, categories = {}, abilities = {}, members = {}, max = 0 }
            rows[group] = row
        end
        row.members[key] = true
        for targetKey, target in pairs(actor.targets) do
            if not options.target or targetKey == options.target then
                for category, stat in pairs(target.categories) do
                    if (options.includeSkillchains ~= false or category ~= 'skillchain') and (not chosen or chosen[category]) then
                        row.categories[category] = row.categories[category] or bucket()
                        add(row.categories[category], stat)
                        row.damage = row.damage + stat.damage
                        if stat.max > row.max then row.max = stat.max end
                    end
                end
                for ability, stat in pairs(target.abilities) do
                    local category = chosen and M.AbilityParts(ability)
                    if (options.includeSkillchains ~= false or ability:sub(1, 11) ~= 'skillchain:') and (not chosen or chosen[category]) then
                        row.abilities[ability] = row.abilities[ability] or bucket()
                        add(row.abilities[ability], stat)
                    end
                end
            end
        end
    end
    local list = {}
    duration = duration or self:Duration(now)
    for _, row in pairs(rows) do
        -- the person's jobs: the row's own actor's (an owner's, with pets combined; none where only the pet fought)
        local own = source[row.key]
        if own then row.job, row.sub = own.info.job, own.info.sub end
        if not chosen or next(row.categories) then
            total = total + row.damage
            row.dps = duration > 0 and row.damage / duration or nil
            list[#list + 1] = row
        end
    end
    for _, row in ipairs(list) do row.share = total > 0 and row.damage / total * 100 or nil end
    table.sort(list, function(a, b) return a.damage == b.damage and a.key < b.key or a.damage > b.damage end)
    return { rows = list, total = total, duration = duration, running = self.running, ledger = ledger }
end
-- One person's figures in every ledger, for the hover details: what Snapshot would give their row in each,
-- without making three whole snapshots. key: a row's key (an owner's, with combinePets); options:
-- combinePets, includeSkillchains, as the snapshot shown. Returns { dealt = B, taken = B, healing = B,
-- dealtTotal (everyone's damage dealt, for the share) }, B = { damage, categories, abilities, pet (the part
-- of their pets, with combinePets) }.
function Core:Person(key, options)
    options = options or {}
    local result = { dealtTotal = 0 }
    for _, ledger in ipairs(M.Ledgers) do
        local book = { damage = 0, pet = 0, categories = {}, abilities = {} }
        for actorKey, actor in pairs(self.ledgers[ledger] or {}) do
            local group = options.combinePets and actor.info.owner_key or actorKey
            local theirs = group == key
            if theirs or ledger == 'dealt' then
                for _, target in pairs(actor.targets) do
                    for category, stat in pairs(target.categories) do
                        if options.includeSkillchains ~= false or category ~= 'skillchain' then
                            if ledger == 'dealt' then result.dealtTotal = result.dealtTotal + stat.damage end
                            if theirs then
                                book.categories[category] = book.categories[category] or bucket()
                                add(book.categories[category], stat)
                                book.damage = book.damage + stat.damage
                                if actorKey ~= key then book.pet = book.pet + stat.damage end
                            end
                        end
                    end
                    if theirs then
                        for ability, stat in pairs(target.abilities) do
                            if options.includeSkillchains ~= false or ability:sub(1, 11) ~= 'skillchain:' then
                                book.abilities[ability] = book.abilities[ability] or bucket()
                                add(book.abilities[ability], stat)
                            end
                        end
                    end
                end
            end
        end
        result[ledger] = book
    end
    return result
end
-- One row's abilities as a list, highest damage first: { key, category, packet, id, damage, count, hits,
-- misses, criticals, max, average (nil where nothing landed) } plus any avoided counters. The bucket's
-- own fields are copied, so the list may be kept.
function M.Abilities(row)
    local list = {}
    for key, stat in pairs(row and row.abilities or {}) do
        local entry = {}
        for field, value in pairs(stat) do entry[field] = value end
        entry.key = key
        entry.category, entry.packet, entry.id = M.AbilityParts(key)
        entry.average = M.Average(stat)
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b) return a.damage == b.damage and a.key < b.key or a.damage > b.damage end)
    return list
end
return M
