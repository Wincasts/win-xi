-- Target Info: a brief, text-only caption after an enemy's name, on its line, when it acts on a new
-- target (>> and the target's name, yours and your pet's as any other), not a ranked enmity table. custom.lua draws it.
-- Remember each enemy's last target until zoning/settings/mode reset, even after
-- its two-second caption expires. Same-target actions never renew the caption.
--
--   info.Defaults(defaults)       its settings' defaults put into winplates' defaults
--   info.Settle(options)          each setting made good (a wrong kind or NaN back to its default, numbers
--                                 floored and kept in range), the retired ones cleared, every record dropped
--   info.DrawSettings(options, save)  the Target Info tab; each change saved at once
--   info.HandlePacket(e, options, now)  actions (0x028) followed; a zone in (0x00A) drops everything
--   info.Frame(options, now)      from winplates' present handler: records and ids pruned every few seconds
--   info.Begin(options, entities, targets, party, now)  once a frame, before the names
--   info.View(name, now)          the caption for this name, its opacity and settle, or nil
--   info.Resolve(id, now)         a server id's entity index, or nil
--   info.Reset()                  every record and remembered id dropped
--   info.Guesses()                 how many targets were guessed, and how many the next action bore out
--
-- Guess Before It Acts: the server names a monster's target only in its actions (the entity update's
-- facetarget is never set for a monster, and its BtTargetID is who claimed it), so an enemy that has
-- engaged and not yet acted is given a target by what made it engage, the surest first:
--   pulled   a character's or pet's action landed on it as it engaged, or since: that one, at once
--            (CBattleEntity's ClaimMob and the enmity of the action; an aggro's own enmity is the least)
--   linked   a fighting monster of its link party has a known target: that one (CMobController::
--            TryLink engages each member on the fighting one's own target)
--   aggro    neither: whoever is inside its senses (CanDetectTarget: sight 15 yalms, hearing 8; 20 here
--            for the monsters given more). The only one there; or, of several, the one it stands
--            facing within reach, or clearly faces, three looks running
-- Its first action then says whether that was right, and puts it right where it was not.
--
local bit = require('bit');
local controls = require('controls');
local links = require('links');
local widgets = require('winxi.widgets');
local info = {
    Test = { false }, TestTarget = { 'You' }, -- unsaved, selected-name preview
    Look = { labelScale = 0.8, labelGap = 0.35, opacity = 1 },
};

-- What can be set, each with its default
local settings = {
    targetInfo             = function () return T{ true }; end,
    targetInfoSelectedOnly = function () return T{ true }; end,
    targetInfoGuess        = function () return T{ true }; end,
    targetInfoFont         = function () return T{ '' }; end,    -- same as names
    targetInfoLabelSize    = function () return T{ 80 }; end,
    targetInfoGap          = function () return T{ 35 }; end,   -- after the line, a share of the name's height
    targetInfoOpacity      = function () return T{ 100 }; end,
};
-- What Settle makes good: the setting, the kind of value it holds, and for a number its bounds
local settled = {
    { 'targetInfo', 'boolean' }, { 'targetInfoSelectedOnly', 'boolean' }, { 'targetInfoGuess', 'boolean' },
    { 'targetInfoFont', 'string' },
    { 'targetInfoLabelSize', 'number', 40, 150 }, { 'targetInfoGap', 'number', 0, 100 },
    { 'targetInfoOpacity', 'number', 20, 100 },
};

local records, spare = {}, {};
local enabled, entity = false, nil;
local world = nil; -- the entity manager itself, for what the names' entities do not answer (info.Begin)
local player, pet, selected = 0, 0, 0;
local selectedOnly = true;
local SHOWN, FADE = 2, 0.35;
local Guess, Pulls;
local previewStart, previewIndex, previewId, previewKind = nil, nil, nil, nil;
local nextPrune = 0;

-- Guess Before It Acts. A fight is one engagement of one enemy: looked at every GUESS_EVERY seconds
-- (GUESS_SLOW after GUESS_PATIENCE of them with no answer) until a target is guessed or it acts.
local guessing = true;
local fights, spareFights = {}, {};   -- entity index -> { id, done, since, next, choice, votes, puller, pullerId, pulledAt, x, y }
local crowd, crowdCount, crowdAt = {}, 0, -1; -- who could be a target: characters and pets, read every CROWD_EVERY
local GUESS_EVERY, GUESS_SLOW, GUESS_PATIENCE, CROWD_EVERY = 0.1, 0.5, 3, 0.25;
local GUESS_VOTES = 3;                -- looks running that must name the same one
local PULL_KEPT = 8;                  -- seconds an action on an enemy is kept for it to engage, or to act
local AGGRO_RANGE = 20;               -- yalms: inside an enemy's senses
local CHASE_RANGE = 50;               -- yalms: with no one inside its senses, how far the one it faces may be
local REACH = 6;                      -- yalms: a standing enemy and the one it is fighting
local GUESS_FACED = math.rad(12);     -- the faced one is within this of where the enemy looks,
local GUESS_APART = math.rad(12);     -- and the next nearest to its look is this much further off
local REACH_FACED = math.rad(25);
-- the actions that land on their target: melee, ranged, weapon skill, spell, item, ability, monster
-- skill, pet ability, dance, rune (not a spell's, a skill's or a shot's beginning)
local LANDS = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [11] = true,
    [13] = true, [14] = true, [15] = true };
local KINDS = { 'pulled', 'linked', 'aggro' };
local guessStats = { pulled = { 0, 0, 0 }, linked = { 0, 0, 0 }, aggro = { 0, 0, 0 } }; -- made, right, wrong

-- Server id to entity index: an NPC's from its id, a player's looked for once and remembered
local NPC_ID = 0x1000000;
local FAILED_FOR = 1;              -- a player id not found is not looked for again for this long
local indexOf, failedAt = {}, {};  -- player server id -> entity index; and when one was not found

function info.Defaults(defaults)
    for key, make in pairs(settings) do
        defaults[key] = make();
    end
    return defaults;
end

function info.Enabled(options)
    return options.targetInfo ~= nil and options.targetInfo[1] == true;
end

local function Drop(index)
    local record = records[index];
    if (record ~= nil) then records[index] = nil; spare[#spare + 1] = record; end
end

local function Clear(t) for k in pairs(t) do t[k] = nil; end end

function info.RestartTest()
    previewStart, previewIndex, previewId, previewKind = nil, nil, nil, nil;
end

local function DropFight(index)
    local fight = fights[index];
    if (fight ~= nil) then fights[index] = nil; spareFights[#spareFights + 1] = fight; end
end
local function Fight(index, id, now, done)
    local fight = spareFights[#spareFights];
    if (fight ~= nil) then spareFights[#spareFights] = nil; else fight = {}; end
    fights[index] = fight;
    fight.id, fight.done, fight.since, fight.next, fight.choice, fight.votes = id, done, now, 0, 0, 0;
    fight.puller, fight.pullerId, fight.pulledAt, fight.x, fight.y = nil, nil, nil, nil, nil;
    return fight;
end

-- How many targets were guessed, borne out and wrong; of one kind ('pulled', 'linked', 'aggro') or of all
function info.Guesses(kind)
    local made, right, wrong = 0, 0, 0;
    for _, name in ipairs(KINDS) do
        if (kind == nil or kind == name) then
            local stats = guessStats[name];
            made, right, wrong = made + stats[1], right + stats[2], wrong + stats[3];
        end
    end
    return made, right, wrong;
end

function info.Reset()
    for index in pairs(records) do Drop(index); end
    for index in pairs(fights) do DropFight(index); end
    crowdCount, crowdAt = 0, -1;
    Clear(indexOf); Clear(failedAt);
    entity, world, nextPrune = nil, nil, 0;
    info.Test[1] = false;
    info.RestartTest();
end

function info.Settle(options)
    -- Callout text and chevron now always inherit the actual name colour.
    options.targetInfoColour, options.targetInfoMatchNameColour = nil, nil;
    options.targetInfoYouColor, options.targetInfoPetColor, options.targetInfoOtherColor = nil, nil, nil;
    options.targetInfoLabelGap = nil; -- how far above the name, when the caption was over it
    options.targetInfoLabel, options.targetInfoPulse, options.targetInfoMarkerSize, options.targetInfoMarkerGap = nil, nil, nil, nil;
    for _, spec in ipairs(settled) do
        local key, kind = spec[1], spec[2];
        local value = options[key];
        if (type(value) ~= 'table' or type(value[1]) ~= kind or value[1] ~= value[1]) then
            options[key] = settings[key]();
        elseif (kind == 'number') then
            value[1] = math.max(spec[3], math.min(spec[4], math.floor(value[1])));
        end
    end
    info.Reset();
end

function info.Resolve(id, now)
    if (id == nil or id == 0) then return nil; end
    local entities = AshitaCore:GetMemoryManager():GetEntity();
    if (bit.band(id, NPC_ID) ~= 0) then
        local low = bit.band(id, 0xFFF);
        if (low < 0x900 and entities:GetServerId(low) == id) then return low; end
        local dynamic = low - 0x100;
        if (dynamic >= 0x700 and dynamic <= 0x8FF and entities:GetServerId(dynamic) == id) then return dynamic; end
        return nil;
    end
    local known = indexOf[id];
    if (known ~= nil) then
        if (entities:GetServerId(known) == id) then return known; end
        indexOf[id] = nil;
    end
    now = now or os.clock();
    local failed = failedAt[id];
    if (failed ~= nil and now - failed < FAILED_FOR) then return nil; end
    for i = 0x400, 0x6FF do
        if (entities:GetServerId(i) == id) then
            indexOf[id], failedAt[id] = i, nil;
            return i;
        end
    end
    failedAt[id] = now;
    return nil;
end

local function Sync(options)
    local wanted = info.Enabled(options);
    if (wanted ~= enabled) then info.Reset(); enabled = wanted; end
    return enabled;
end

function info.Frame(options, now)
    if (not Sync(options) or now < nextPrune) then return; end
    nextPrune = now + 5;
    if (next(records) == nil and next(indexOf) == nil and next(failedAt) == nil and next(fights) == nil) then return; end
    local entities = AshitaCore:GetMemoryManager():GetEntity();
    for index, record in pairs(records) do
        -- Only slot identity invalidates target memory; caption expiry, inactivity
        -- and same-target actions must never make an old target look new again.
        if (entities:GetServerId(index) ~= record.sourceId) then Drop(index); end
    end
    for index, fight in pairs(fights) do
        if (entities:GetServerId(index) ~= fight.id) then DropFight(index); end
    end
    for id, index in pairs(indexOf) do
        if (entities:GetServerId(index) ~= id) then indexOf[id] = nil; end
    end
    for id, at in pairs(failedAt) do
        if (now - at >= FAILED_FOR) then failedAt[id] = nil; end
    end
end

-- A character's or pet's action: each enemy it landed on that is not yet fighting, or is and has no
-- target told, is marked as pulled by the one who acted. The action's targets follow one another in
-- the packet: an id (32 bits) and a count (4) of results, each 85 bits, then a bit and 37 more
-- for an added effect, then a bit and 34 more for a spike's.
Pulls = function (data, size, actor, actorId, entities, now)
    local bits = ashita.bits.unpack_be;
    if (not LANDS[bits(data, 82, 4)] or bit.band(entities:GetSpawnFlags(actor) or 0, 0x101) == 0) then return; end
    local count, at, last = bits(data, 72, 6), 150, size * 8;
    for _ = 1, count do
        if (at + 36 > last) then return; end
        local id, results = bits(data, at, 32), bits(data, at + 32, 4);
        at = at + 36;
        for _ = 1, results do
            if (at + 87 > last) then return; end
            at = at + 85;
            if (bits(data, at, 1) == 1) then at = at + 37; end
            at = at + 1;
            if (at + 1 > last) then return; end
            if (bits(data, at, 1) == 1) then at = at + 34; end
            at = at + 1;
        end
        local index = bit.band(id, NPC_ID) ~= 0 and id ~= actorId and info.Resolve(id, now) or nil;
        if (index ~= nil and bit.band(entities:GetSpawnFlags(index) or 0, 0x110) == 0x10) then
            local fight = fights[index];
            if (fight ~= nil and (fight.id ~= id or (fight.done and entities:GetStatus(index) ~= 1))) then
                DropFight(index); fight = nil;   -- another monster's, or an engagement that ended unseen
            end
            if (fight == nil) then fight = Fight(index, id, now, false); end
            if (not fight.done) then
                fight.puller, fight.pullerId, fight.pulledAt = actor, actorId, now;
            end
        end
    end
end;

function info.HandlePacket(e, options, now)
    if (e.id == 0x00A) then info.Reset(); return; end
    if (not Sync(options) or e.id ~= 0x028) then return; end
    -- data_raw is the packet's bytes as a pointer, which is what unpack_be reads; its length is e.size
    local data = e.data_raw;
    if (data == nil or (e.size or 0) < 23) then return; end
    local bits = ashita.bits.unpack_be;
    if (bits(data, 72, 6) == 0) then return; end
    local sourceId, targetId = bits(data, 40, 32), bits(data, 150, 32);
    if (sourceId == 0 or targetId == 0) then return; end
    local source = info.Resolve(sourceId, now);
    if (source == nil) then return; end
    local entities = AshitaCore:GetMemoryManager():GetEntity();
    if (bit.band(entities:GetSpawnFlags(source) or 0, 0x110) ~= 0x10) then
        if (options.targetInfoGuess ~= nil and options.targetInfoGuess[1] == true) then Pulls(data, e.size, source, sourceId, entities, now); end
        return;
    end
    local record = records[source];
    if (record == nil) then
        record = spare[#spare];
        if (record ~= nil) then spare[#spare] = nil; else record = {}; end
        records[source] = record;
        record.sourceId, record.targetId = nil, nil;
    end
    -- the guess its first action on a character or pet bears out or not: the one showing, or the
    -- one an action on itself or on a monster has since taken the place of (owed)
    local kind = record.guessed;
    local guessed = kind and record.sourceId == sourceId and record.targetId or nil;
    if (guessed == nil and record.sourceId == sourceId and record.owed ~= nil) then
        kind, guessed = record.owed, record.owedId;
    end
    record.owed, record.owedId = nil, nil;
    if (record.sourceId ~= sourceId or record.targetId ~= targetId) then
        record.changed, record.label = now, nil;
    end
    record.sourceId, record.targetId, record.guessed = sourceId, targetId, nil;
    record.target = info.Resolve(targetId, now);
    local flags = record.target ~= nil and (entities:GetSpawnFlags(record.target) or 0) or 0;
    -- Remember unresolvable/self/monster actions as target changes too, without
    -- showing a caption for them or retaining the previous relationship.
    record.silent = record.target == nil or sourceId == targetId or bit.band(flags, 0x110) == 0x10;
    -- it has acted: nothing more is guessed this engagement, and a guess is borne out or not by
    -- the first action on a character or pet
    local fight = fights[source];
    if (fight == nil or fight.id ~= sourceId) then DropFight(source); Fight(source, sourceId, now, true); else fight.done = true; end
    if (guessed ~= nil and record.silent) then
        record.owed, record.owedId = kind, guessed;
    elseif (guessed ~= nil) then
        local stats = guessStats[kind];
        if (guessed == targetId) then stats[2] = stats[2] + 1; else stats[3] = stats[3] + 1; end
    end
end

local function Percent(options, key, fallback)
    return options[key] ~= nil and options[key][1] / 100 or fallback;
end
local function Opacity(age)
    return math.max(0, math.min(1, age / 0.12, (SHOWN - age) / FADE));
end
local function Settle(age)
    return math.max(0, 1 - age / 0.18) ^ 3;
end

function info.Begin(options, entities, targets, party, now)
    info.Frame(options, now);
    -- the names' entities answer only what the names ask, each once a frame (custom.lua, askedOnce):
    -- where a thing stands, how it faces and what it is are asked of the manager itself, as
    -- links.lua and castbar.lua ask
    world = entities ~= nil and (entities.real or entities) or nil;
    guessing = enabled and options.targetInfoGuess ~= nil and options.targetInfoGuess[1] == true
        and world ~= nil and world.GetHeading ~= nil and world.GetLocalPositionX ~= nil and world.GetSpawnFlags ~= nil;
    if (not enabled or (not info.Test[1] and not guessing and next(records) == nil)) then
        entity, world = nil, nil; info.RestartTest(); return;
    end
    entity = entities;
    info.Look.labelScale = Percent(options, 'targetInfoLabelSize', 0.8);
    info.Look.labelGap = Percent(options, 'targetInfoGap', 0.35);
    info.Look.opacity = Percent(options, 'targetInfoOpacity', 1);
    if (not info.Test[1]) then info.RestartTest(); end
    player = party ~= nil and (party:GetMemberTargetIndex(0) or 0) or 0;
    pet = player ~= 0 and entities ~= nil and entities.GetPetTargetIndex ~= nil and (entities:GetPetTargetIndex(player) or 0) or 0;
    -- the game holds its targets as a stack: with a sub target out, that is first and the target second
    local slot = targets ~= nil and targets.GetIsSubTargetActive ~= nil and targets:GetIsSubTargetActive() == 1 and 1 or 0;
    selected = targets ~= nil and (targets:GetTargetIndex(slot) or 0) or 0;
    if (info.Test[1] and selected ~= previewIndex) then previewStart = nil; end
    selectedOnly = options.targetInfoSelectedOnly == nil or options.targetInfoSelectedOnly[1] == true;
end

local function Alive(index, id)
    if (entity == nil or entity:GetServerId(index) ~= id) then return false; end
    if (entity.GetRawEntity ~= nil and entity:GetRawEntity(index) == nil) then return false; end
    return (entity:GetHPPercent(index) or 0) > 0;
end

-- Who could be a target: characters and pets that are there and alive, not enemies
local function Crowd(now)
    crowdAt, crowdCount = now, 0;
    for i = 0x400, 0x8FF do
        if (entity:GetServerId(i) ~= 0) then
            local flags = world:GetSpawnFlags(i) or 0;
            if (bit.band(flags, 0x101) ~= 0 and bit.band(flags, 0x110) ~= 0x10 and (entity:GetHPPercent(i) or 0) > 0
                    and (entity.GetRawEntity == nil or entity:GetRawEntity(i) ~= nil)) then
                crowdCount = crowdCount + 1;
                crowd[crowdCount] = i;
            end
        end
    end
end

-- Linked: a fighting monster of this one's link party whose target is known, and alive
local function Linked(index)
    local party = links.Party(index);
    if (party == nil) then return 0; end
    for other, record in pairs(records) do
        if (other ~= index and not record.silent and record.target ~= nil and links.Party(other) == party
                and entity:GetStatus(other) == 1 and entity:GetServerId(other) == record.sourceId
                and entity:GetServerId(record.target) == record.targetId and (entity:GetHPPercent(record.target) or 0) > 0) then
            return record.target;
        end
    end
    return 0;
end

-- Aggro: whoever is inside its senses. An entity's heading h is the direction (cos h, -sin h) on the
-- ground (links.lua). The one named this look, or 0.
local function Sensed(fight, index)
    local heading = world:GetHeading(index);
    if (type(heading) ~= 'number') then return 0; end
    local x, y = world:GetLocalPositionX(index), world:GetLocalPositionY(index);
    local still = fight.x ~= nil and math.abs(x - fight.x) < 0.05 and math.abs(y - fight.y) < 0.05;
    fight.x, fight.y = x, y;
    local faceX, faceY = math.cos(heading), -math.sin(heading);
    -- within its senses, and failing anyone there, as far as a chase goes
    for pass = 1, 2 do
        local range = pass == 1 and AGGRO_RANGE or CHASE_RANGE;
        local near, only, best, bestAngle, nextAngle = 0, 0, 0, math.pi, math.pi;
        local reached, reachedCount = 0, 0;
        for i = 1, crowdCount do
            local who = crowd[i];
            local dx, dy = world:GetLocalPositionX(who) - x, world:GetLocalPositionY(who) - y;
            local far = dx * dx + dy * dy;
            if (far <= range * range) then
                near, only = near + 1, who;
                local angle = far > 0.01 and math.acos(math.max(-1, math.min(1, (faceX * dx + faceY * dy) / math.sqrt(far)))) or 0;
                if (angle < bestAngle) then
                    best, bestAngle, nextAngle = who, angle, bestAngle;
                elseif (angle < nextAngle) then
                    nextAngle = angle;
                end
                if (far <= REACH * REACH and angle <= REACH_FACED) then reached, reachedCount = who, reachedCount + 1; end
            end
        end
        if (near == 1 and pass == 1) then return only; end              -- nobody else it could have sensed
        if (near > 0) then
            if (still and reachedCount == 1) then return reached; end   -- it has stopped in front of one
            if (bestAngle <= GUESS_FACED and nextAngle - bestAngle >= GUESS_APART) then return best; end
            return 0;
        end
    end
    return 0;
end

-- One look at an engaged enemy that has not acted. A pull or a link is taken at once; an aggro wants
-- three looks running that name the same one. What is made is the record its first action would
-- have made, marked with the kind of guess.
Guess = function (index, id, now)
    local fight = fights[index];
    if (fight ~= nil and fight.id ~= id) then DropFight(index); fight = nil; end
    if (entity:GetStatus(index) ~= 1) then
        -- the engagement is over, and the next one is looked at anew; a pull waits for it to engage
        if (fight ~= nil and (fight.done or fight.pulledAt == nil or now - fight.pulledAt > PULL_KEPT)) then DropFight(index); end
        return;
    end
    if (fight == nil) then
        if (bit.band(world:GetSpawnFlags(index) or 0, 0x110) ~= 0x10) then return; end
        fight = Fight(index, id, now, false);
    end
    if (fight.done or now < fight.next) then return; end
    fight.next = now + ((now - fight.since) < GUESS_PATIENCE and GUESS_EVERY or GUESS_SLOW);
    local pick, kind = 0, nil;
    if (fight.puller ~= nil and now - fight.pulledAt <= PULL_KEPT and entity:GetServerId(fight.puller) == fight.pullerId
            and (entity:GetHPPercent(fight.puller) or 0) > 0) then
        pick, kind = fight.puller, 'pulled';
    end
    if (pick == 0) then
        pick = Linked(index);
        if (pick ~= 0) then kind = 'linked'; end
    end
    if (pick == 0) then
        if (now - crowdAt >= CROWD_EVERY or now < crowdAt) then Crowd(now); end
        local sensed = Sensed(fight, index);
        if (sensed ~= 0 and sensed == fight.choice) then
            fight.votes = fight.votes + 1;
        else
            fight.choice, fight.votes = sensed, sensed ~= 0 and 1 or 0;
        end
        if (fight.votes < GUESS_VOTES) then return; end
        pick, kind = sensed, 'aggro';
    end
    fight.done = true;
    local targetId = entity:GetServerId(pick);
    if (targetId == 0) then return; end
    local record = records[index];
    if (record == nil) then
        record = spare[#spare];
        if (record ~= nil) then spare[#spare] = nil; else record = {}; end
        records[index] = record;
        record.sourceId, record.targetId = nil, nil;
    end
    -- as an action on a new target is: the same one as before is not shown again
    if (record.sourceId ~= id or record.targetId ~= targetId) then
        record.changed, record.label = now, nil;
    end
    record.sourceId, record.targetId, record.target, record.silent, record.guessed = id, targetId, pick, false, kind;
    record.owed, record.owedId = nil, nil;
    guessStats[kind][1] = guessStats[kind][1] + 1;
end;

-- Short caption, timing opacity, what is left of its settling into place. The renderer adds the
-- >> sign and colours the whole callout with the actual name's text colour.
function info.View(name, now)
    if (not enabled) then return nil; end
    local index = name.EntityIndex;
    if (info.Test[1] and selected ~= 0 and index == selected and entity ~= nil and entity:GetServerId(index) == name.ServerId) then
        local kind = info.TestTarget[1];
        if (previewStart == nil or previewIndex ~= index or previewId ~= name.ServerId or previewKind ~= kind) then
            previewStart, previewIndex, previewId, previewKind = now, index, name.ServerId, kind;
        end
        local age = (now - previewStart) % 3;
        if (age >= SHOWN) then return nil; end
        -- your name, your pet's (a sample's with none out), or a sample of another's
        local who = kind == 'You' and player or (kind == 'Pet' and pet or 0);
        local words = who ~= 0 and entity.GetName ~= nil and entity:GetName(who) or nil;
        if (type(words) ~= 'string' or words == '') then words = kind == 'Pet' and 'Carbuncle' or 'Aldric'; end
        return words:sub(1, 24), Opacity(age), Settle(age);
    end
    if (selectedOnly and index ~= selected) then return nil; end
    if (guessing) then Guess(index, name.ServerId, now); end
    local record = records[index];
    if (record == nil or record.silent) then return nil; end
    local age = now - record.changed;
    if (age >= SHOWN or record.sourceId ~= name.ServerId or not Alive(index, record.sourceId)
            or not Alive(record.target, record.targetId) or (entity.GetStatus ~= nil and entity:GetStatus(index) ~= 1)) then return nil; end
    -- the target's name as it is, yours and your pet's too
    if (record.label == nil and entity.GetName ~= nil) then
        local words = entity:GetName(record.target);
        if (type(words) == 'string' and words ~= '') then record.label = words:sub(1, 24); end
    end
    return record.label, Opacity(age), Settle(age);
end

-- The Target Info tab. Changes save at once; the test preview is not saved.
local TEST_TARGETS = { { key = 'You', label = 'You' }, { key = 'Pet', label = 'Pet' }, { key = 'Other', label = 'Other' } };
local SIZE   = { 'Target Label Size', 'targetInfoLabelSize', 40, 150, 'How big the caption is next to the name. 100 is the name\'s size.' };
local GAP    = { 'Target Label Gap', 'targetInfoGap', 0, 100, 'How far after the name the caption starts, as a share of the name\'s height.' };
local OPAQUE = { 'Info Opacity', 'targetInfoOpacity', 20, 100, 'How solid the caption is before it fades with distance.' };
local LOOK = { SIZE, GAP, OPAQUE };
local infoSpec = {};      -- greyed while Target Info is off
local guessSpec = { experimental = true };
local testSpec = {};      -- Test Target: while Show Test Info is on

function info.DrawSettings(options, save)
    local changed = false;
    infoSpec.parent = options.targetInfo;
    if (controls.Section('Target Info', true)) then
        if (controls.Checkbox('Target Info', '##name.targetInfo', options.targetInfo,
                'When an enemy acts on someone new, writes their name after its name for two seconds.')) then
            info.Reset();
            changed = true;
        end
        if (controls.Checkbox('Selected Enemy Only', '##name.targetInfo.selectedOnly', options.targetInfoSelectedOnly,
                'Writes it only over the enemy you have selected. Off, over any enemy in view.', infoSpec)) then changed = true; end
        guessSpec.parent = options.targetInfo;
        if (controls.Checkbox('Guess Before It Acts', '##name.targetInfo.guess', options.targetInfoGuess,
                'Names whom an enemy that has just engaged is after, before its first action tells: who pulled it, who its link is fighting, or who it sensed.', guessSpec)) then
            info.Reset();
            changed = true;
        end
        if (controls.Checkbox('Show Test Info', '##name.targetInfo.test', info.Test,
                'Writes a sample over the NPC or character you have selected, with no fight needed. Not saved.', infoSpec)) then
            info.RestartTest();
        end
        testSpec.parent = (options.targetInfo[1] and info.Test[1]) == true;
        if (controls.Choice('Test Target', '##name.targetInfo.testTarget', info.TestTarget, TEST_TARGETS,
                'Whose name the sample shows: yours, your pet\'s or another character\'s, for two seconds in every three.', testSpec)) then
            info.RestartTest();
        end
        widgets.Gap();
        if (controls.Choice('Target Info Font', '##name.targetInfo.font', options.targetInfoFont, require('custom_settings').TextFonts(),
                'The caption\'s font; Same as Names follows the names. Bold and outline always follow the name.', infoSpec)) then changed = true; end
        if (controls.Slider(SIZE[1], '##name.' .. SIZE[2], options[SIZE[2]], SIZE[3], SIZE[4], '%d%%', SIZE[5], infoSpec)) then changed = true; end
        if (controls.Slider(OPAQUE[1], '##name.' .. OPAQUE[2], options[OPAQUE[2]], OPAQUE[3], OPAQUE[4], '%d%%', OPAQUE[5], infoSpec)) then changed = true; end
        if (controls.Sub('Advanced##name.targetInfo.advanced', false, true)) then
            if (controls.Slider(GAP[1], '##name.' .. GAP[2], options[GAP[2]], GAP[3], GAP[4], '%d%%', GAP[5], infoSpec)) then changed = true; end
        end
        controls.EndSub();
        widgets.Gap();
        if (widgets.Action('Reset Appearance', 'Puts the font, size, gap and opacity back to their defaults.',
                'Reset##name.targetInfo.appearance', infoSpec)) then
            options.targetInfoFont[1] = '';
            for _, spec in ipairs(LOOK) do options[spec[2]][1] = settings[spec[2]]()[1]; end
            changed = true;
        end
    end
    if (changed and save ~= nil) then
        save();
    end
end

return info;
