-- Deliberately conservative message coverage. Unknown outcomes remain diagnostics,
-- never guessed damage. Message numbers are protocol identifiers, not localized text.
local M = {}
local finished = { [1]=true, [2]=true, [3]=true, [4]=true, [6]=true, [11]=true, [13]=true, [14]=true, [15]=true }
local spells = { [2]=true, [227]=true }
local bursts = { [252]=true, [265]=true, [274]=true, [379]=true, [747]=true, [748]=true }
local skills = { [185]=true, [187]=true, [197]=true }
local abilities = { [77]=true, [110]=true, [157]=true, [317]=true, [522]=true, [802]=true }
local ranged = { [352]=true, [353]=true, [576]=true, [577]=true }
local magicSuccess = { [82]=true, [230]=true, [236]=true, [237]=true, [277]=true, [278]=true }
local magicResist = { [85]=true, [284]=true, [653]=true, [654]=true, [655]=true, [656]=true }
local magicExcluded = { [75]=true, [283]=true } -- no effect is not proof of an accuracy failure
local sc = { [732]=true, [767]=true, [768]=true, [769]=true, [770]=true }
for i = 288, 302 do sc[i] = true end
for i = 385, 398 do sc[i] = true end
local ignored = { [0]=true, [7]=true, [24]=true, [82]=true, [85]=true, [100]=true, [101]=true,
    [102]=true, [103]=true, [186]=true, [189]=true, [230]=true, [236]=true, [237]=true,
    [238]=true, [242]=true, [243]=true, [263]=true, [266]=true, [267]=true, [277]=true,
    [278]=true, [283]=true, [284]=true, [319]=true, [320]=true, [323]=true, [367]=true }
local function category(c)
    if c == 3 then return 'ws' end
    if c == 4 then return 'spell' end
    if c == 11 or c == 13 then return 'pet_ability' end
    return 'ability'
end
-----------------------------------------------------------------------------------------------------
-- The taken and healing ledgers. Message numbers checked against the server's own (Phoenix, an LSB
-- server: src/map/enums/msg_basic.h, scripts/enum/msg.lua, and where each is sent, named beside it).
-- As for damage dealt, a message is counted only where its meaning is known; anything else on a
-- mob-to-friendly or friendly-to-friendly result goes to the ledger's own unknown diagnostics
-- (core.unknown_other), never into the totals and never into the Unknown count the windows show.
-----------------------------------------------------------------------------------------------------
-- A mob's result on a friendly that is HP taken. 1/67 melee (67 critical), 352/353/576/577 ranged
-- (353 critical), 2 spell, 227 spell HP drain, 252/274 magic burst (and drain), 185 TP move damage,
-- 187 TP move HP drain, 197 resisted but damaged, 264 the area variant of a damage message
-- (messageutils.h aoeVariants), 317/110/77/157/522 ability damage. A TP move may carry 1, 352 or 317
-- as its primary message (mobskills.lua resolveMissMessage), so these are taken by message, not category.
local takenDamage = { [1]=true, [67]=true, [352]=true, [353]=true, [576]=true, [577]=true, [2]=true,
    [227]=true, [252]=true, [274]=true, [185]=true, [187]=true, [197]=true, [264]=true, [317]=true,
    [110]=true, [77]=true, [157]=true, [522]=true }
local takenCritical = { [67]=true, [353]=true }
local takenBurst = { [252]=true, [274]=true }
-- The mob missed: 15 melee (and 63, as damage dealt reads it), 282 the area variant of a TP move's miss
-- (battle_entity.cpp: TargetEvades), 188 TP move miss, 354 ranged miss, 158/324 ability miss.
local takenMiss = { [15]=true, [63]=true, [282]=true, [188]=true, [354]=true, [158]=true, [324]=true }
-- The friendly avoided it, by what (each an extra counter in the bucket, and excluded): 31 shadows
-- (melee and TP moves: battle_entity.cpp, mobskills.lua), 30 anticipated (Third Eye), 32 dodged
-- (Perfect Dodge), 70 parried, 33 countered (the retail main message), 14 countered with the counter
-- taken by the mob's own shadows, and 85/284/653-656 the spell resisted.
local takenAvoid = { [31]='shadows', [30]='anticipated', [32]='dodged', [70]='parried', [33]='countered',
    [14]='countered', [85]='resisted', [284]='resisted', [653]='resisted', [654]='resisted',
    [655]='resisted', [656]='resisted' }
-- Not HP taken, and known so: nothing shown (0), statuses gained, received, worn or removed, no effect,
-- intimidated, MP/TP drained, and HP the friendly gained by absorbing the element (7, 24, 102, 103, 263,
-- 367: messageutils.h absorbVariants and the mob skill code).
local takenIgnored = { [0]=true, [7]=true, [24]=true, [75]=true, [82]=true, [83]=true, [100]=true,
    [101]=true, [102]=true, [103]=true, [106]=true, [127]=true, [156]=true, [159]=true, [186]=true,
    [189]=true, [225]=true, [226]=true, [228]=true, [230]=true, [236]=true, [237]=true, [242]=true,
    [243]=true, [263]=true, [266]=true, [267]=true, [268]=true, [271]=true, [277]=true, [283]=true,
    [319]=true, [320]=true, [323]=true, [341]=true, [362]=true, [367]=true, [431]=true, [454]=true }
-- Additional effects on a mob's hit that are not HP: statuses (160, 164), a self buff (166), a dispel (168)
local takenIgnoredAdditional = { [0]=true, [160]=true, [164]=true, [166]=true, [168]=true }
-- HP restored by a friendly to a friendly. The number is what was restored, worked out on the server
-- after the clamp to the HP missing (cure.lua, curaga.lua and the rest: final = min(final, max - hp);
-- dancer.lua's waltzes the same; mobskills.lua mobHealMove for avatars' and wyverns' heals; addHP
-- returns the change), so there is no overcure in the packet to show.
-- 7 spell (cure, curaga's main target, blue magic heals: bluemagic.lua), 263 the others in an area heal
-- (curaga/cura/blue magic SELF_HEAL_SECONDARY, divine waltz's area variant, spirit bond's wyvern), 367
-- the area variant of 7 (messageutils.h), 102 ability (curing waltz, chakra: abilities.sql message1),
-- 318 a pet's heal (healing breath, healing ruby: JA_RECOVERS_HP_2), 103 a skill's heal and 24 its area
-- variant, 238 a skill heal (an automaton's), 306 an item's heal in an area.
local healMessages = { [7]=true, [263]=true, [367]=true, [102]=true, [318]=true, [103]=true, [24]=true,
    [238]=true, [306]=true }
-- Only actions that can heal: spells, abilities, pet and TP moves, dances and runes. Not melee or ranged.
local healCategories = { [4]=true, [6]=true, [11]=true, [13]=true, [14]=true, [15]=true }
-- Friendly-to-friendly results that are known not to restore HP (buffs, MP, TP, no effect, rolls):
-- left out of the healing ledger's unknowns, which would otherwise be every buff cast.
local healIgnored = { [0]=true, [25]=true, [26]=true, [75]=true, [83]=true, [100]=true, [101]=true,
    [123]=true, [126]=true, [146]=true, [147]=true, [149]=true, [150]=true, [151]=true, [156]=true,
    [159]=true, [186]=true, [189]=true, [194]=true, [205]=true, [224]=true, [230]=true, [231]=true,
    [266]=true, [267]=true, [276]=true, [283]=true, [285]=true, [286]=true, [287]=true, [319]=true,
    [320]=true, [321]=true, [323]=true, [341]=true, [358]=true, [360]=true, [361]=true, [364]=true,
    [365]=true, [409]=true, [414]=true, [415]=true, [416]=true, [420]=true, [421]=true, [422]=true,
    [423]=true, [424]=true, [425]=true, [426]=true, [427]=true, [435]=true, [441]=true, [451]=true,
    [452]=true, [532]=true, [571]=true, [668]=true, [669]=true, [670]=true, [671]=true }
local function takenCategory(c, m)
    if takenBurst[m] then return 'burst' end
    if c == 1 then return 'melee' end
    if c == 2 then return 'ranged' end
    if c == 3 then return 'ws' end
    if c == 4 then return 'spell' end
    if c == 11 or c == 13 then return 'mob_skill' end
    return 'ability'
end
local function friendly(entity) return entity and entity.kind ~= 'mob' and entity.kind ~= 'other' end
local function isMob(entity) return entity ~= nil and entity.kind == 'mob' end
-- victim: the friendly hit; mob: the mob. avoid: one of core.Avoids, or nil.
local function taken(events, action, victim, mob, kind, value, outcome, critical, avoid)
    events[#events + 1] = { ledger = 'taken', actor = victim, target = mob, category = kind, damage = value,
        outcome = outcome, critical = critical == true, avoid = avoid, ability = action.ability, ability_category = action.category }
end
local function otherUnknown(other, ledger, c, part, message)
    local key = ('%s:%d:%s:%d'):format(ledger, c, part, message)
    other[key] = (other[key] or 0) + 1
end
-- Returns events (every ledger's; event.ledger nil for damage dealt, 'taken' or 'healing'), the dealt
-- ledger's unknown counts, and the other ledgers' unknown counts (keys '<ledger>:<category>:<part>:<message>').
function M.Events(action, resolve)
    local events, unknown, other = {}, {}, {}
    if not finished[action.category] then return events, unknown, other end
    local actor = resolve(action.actor)
    local actorMob, actorFriendly = isMob(actor), friendly(actor)
    local function relevant(source, target) return friendly(source) and target and target.kind == 'mob' end
    local function emit(source, target, kind, value, outcome, critical)
        if relevant(source, target) then
            events[#events + 1] = { actor = source, target = target, category = kind, damage = value,
                outcome = outcome, critical = critical == true, ability = action.ability, ability_category = action.category }
        end
    end
    local function unclassified(part, message, source, target)
        if relevant(source, target) and message ~= 0 then
            local key = ('%d:%s:%d'):format(action.category, part, message)
            unknown[key] = (unknown[key] or 0) + 1
        end
    end
    for _, targetData in ipairs(action.targets) do
        local target = resolve(targetData.id)
        for _, r in ipairs(targetData.results) do
            local m, c = r.message, action.category
            if c == 4 then
                if spells[m] or bursts[m] or m == 264 or magicSuccess[m] then
                    emit(actor, target, 'magic_accuracy', 0, 'hit')
                elseif magicResist[m] then
                    emit(actor, target, 'magic_accuracy', 0, 'miss')
                elseif magicExcluded[m] then
                    emit(actor, target, 'magic_accuracy', 0, 'excluded')
                end
            end
            if m == 33 then
                emit(target, actor, 'counter', r.value, 'hit')
                if c == 1 then emit(actor, target, 'melee', 0, 'excluded') end
            elseif c == 1 and (m == 1 or m == 67) then
                emit(actor, target, 'melee', r.value, 'hit', m == 67)
            elseif c == 1 and (m == 15 or m == 63 or m == 282) then
                emit(actor, target, 'melee', 0, 'miss')
            elseif c == 1 and (m == 14 or m == 30 or m == 31 or m == 32 or m == 70) then
                -- These are not evidence of an accuracy miss. Keep them separately.
                emit(actor, target, 'melee', 0, 'excluded')
            elseif c == 2 and ranged[m] then
                emit(actor, target, 'ranged', r.value, 'hit', m == 353)
            elseif c == 2 and m == 354 then
                emit(actor, target, 'ranged', 0, 'miss')
            elseif (c == 3 or c == 11 or c == 13) and skills[m] then
                emit(actor, target, category(c), r.value, 'hit')
            elseif c == 3 and m == 188 then
                emit(actor, target, 'ws', 0, 'miss')
            elseif (c == 4 and spells[m]) or bursts[m] then
                emit(actor, target, bursts[m] and 'burst' or 'spell', r.value, 'hit')
            elseif abilities[m] then
                emit(actor, target, 'ability', r.value, 'hit')
            elseif m == 158 or m == 324 then
                emit(actor, target, 'ability', 0, 'miss')
            elseif m == 264 then
                -- AoE secondary results use the packet category, not previous target order.
                emit(actor, target, category(c), r.value, 'hit')
            elseif not ignored[m] and not (c == 4 and (magicSuccess[m] or magicResist[m] or magicExcluded[m])) then
                unclassified('base', m, actor, target)
            end
            local p = r.additional
            if p then
                if sc[p.message] then
                    emit(actor, target, 'skillchain', p.value, 'hit')
                elseif p.message == 163 or p.message == 229 then
                    emit(actor, target, 'additional', p.value, 'hit')
                else
                    -- HP/MP drain is not blindly added to damage (may be part of the hit).
                    unclassified('additional', p.message, actor, target)
                end
            end
            local react = r.reactive
            if react then
                if react.message == 33 then
                    if m ~= 33 then emit(target, actor, 'counter', react.value, 'hit') end
                elseif react.message == 44 or react.message == 132 or react.message == 536 then
                    emit(target, actor, react.message == 536 and 'retaliation' or 'spikes', react.value, 'hit')
                elseif react.message ~= 373 and react.message ~= 535 then -- healing / shadows are not damage
                    unclassified('reactive', react.message, target, actor)
                end
            end
            -- The taken and healing ledgers (after the dealt ones, which they never change)
            if actorMob and friendly(target) then
                -- A mob's action on a friendly
                if takenDamage[m] then
                    taken(events, action, target, actor, takenCategory(c, m), r.value, 'hit', takenCritical[m])
                elseif takenMiss[m] then
                    taken(events, action, target, actor, takenCategory(c, m), 0, 'miss')
                elseif takenAvoid[m] then
                    taken(events, action, target, actor, takenCategory(c, m), 0, 'excluded', false, takenAvoid[m])
                elseif not takenIgnored[m] then
                    otherUnknown(other, 'taken', c, 'base', m)
                end
                if p then
                    if sc[p.message] then
                        taken(events, action, target, actor, 'skillchain', p.value, 'hit')
                    elseif p.message == 163 or p.message == 229 then
                        taken(events, action, target, actor, 'additional', p.value, 'hit')
                    elseif not takenIgnoredAdditional[p.message] then
                        -- HP drain (161) stays out here as it does for damage dealt
                        otherUnknown(other, 'taken', c, 'additional', p.message)
                    end
                end
                -- The friendly countered: the mob's swing did not land. The server sends the counter as
                -- the reaction with no main message (battle_entity.cpp: spikesMessage AttackCounteredDamage,
                -- or CounterAbsByShadow where the mob's shadows took the counter).
                if react and (react.message == 33 or react.message == 14) and not takenAvoid[m] then
                    taken(events, action, target, actor, takenCategory(c, m), 0, 'excluded', false, 'countered')
                end
            elseif actorFriendly and isMob(target) then
                -- A friendly's action on a mob that hurt the friendly: the mob countered, its spikes or retaliation
                if m == 33 then
                    taken(events, action, actor, target, 'counter', r.value, 'hit')
                elseif m == 14 then
                    taken(events, action, actor, target, 'counter', 0, 'excluded', false, 'shadows')
                end
                if react then
                    local rm = react.message
                    if rm == 33 then
                        if m ~= 33 then taken(events, action, actor, target, 'counter', react.value, 'hit') end
                    elseif rm == 14 then
                        if m ~= 14 then taken(events, action, actor, target, 'counter', 0, 'excluded', false, 'shadows') end
                    elseif rm == 44 or rm == 132 then
                        taken(events, action, actor, target, 'spikes', react.value, 'hit')
                    elseif rm == 536 then
                        taken(events, action, actor, target, 'retaliation', react.value, 'hit')
                    elseif rm == 535 then
                        taken(events, action, actor, target, 'retaliation', 0, 'excluded', false, 'shadows')
                    elseif rm ~= 0 and rm ~= 373 and rm ~= 374 and rm ~= 383 then
                        otherUnknown(other, 'taken', c, 'reactive', rm)
                    end
                end
            elseif actorFriendly and friendly(target) and healCategories[c] then
                if healMessages[m] then
                    events[#events + 1] = { ledger = 'healing', actor = actor, target = target, category = category(c),
                        damage = r.value, outcome = 'hit', critical = false, ability = action.ability, ability_category = c }
                elseif not healIgnored[m] then
                    otherUnknown(other, 'healing', c, 'base', m)
                end
            end
        end
    end
    if action.category == 3 then
        -- One count per recognized WS packet, not one per AoE target or inferred strike.
        for _, event in ipairs(events) do
            if event.ledger == nil and (event.category == 'ws' or event.category == 'burst') then
                emit(actor, event.target, 'ws_count', 0, 'excluded')
                break
            end
        end
    end
    return events, unknown, other
end
return M
