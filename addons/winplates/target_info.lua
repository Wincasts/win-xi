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
-- facetarget is never set for a monster, and its BtTargetID is who claimed it), so until it acts all
-- that tells is the monster itself: it is engaged, and it faces its target where it stands and the way
-- to it where it runs. An engaged enemy with no action yet is given the character or pet it faces,
-- when only one is near it or one is clearly the one faced, three looks running. Its first action
-- then says whether that was right, and puts it right where it was not.
--
-- Cost: while off, a table read a frame and one a packet. Nothing is made a frame: records are reused.
local bit = require('bit');
local controls = require('controls');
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
local player, pet, selected = 0, 0, 0;
local selectedOnly = true;
local SHOWN, FADE = 2, 0.35;
local Guess;
local previewStart, previewIndex, previewId, previewKind = nil, nil, nil, nil;
local nextPrune = 0;

-- Guess Before It Acts. A fight is one engagement of one enemy: looked at every GUESS_EVERY seconds
-- (GUESS_SLOW after GUESS_PATIENCE of them with no answer) until a target is guessed or it acts.
local guessing = true;
local fights, spareFights = {}, {};   -- entity index -> { id, done, since, next, choice, votes }
local crowd, crowdCount, crowdAt = {}, 0, -1; -- who could be a target: characters and pets, read every CROWD_EVERY
local GUESS_EVERY, GUESS_SLOW, GUESS_PATIENCE, CROWD_EVERY = 0.1, 0.5, 3, 0.25;
local GUESS_VOTES = 3;                -- looks running that must name the same one
local GUESS_RANGE = 50;               -- yalms: who is counted as near the enemy
local GUESS_FACED = math.rad(12);     -- the faced one is within this of where the enemy looks,
local GUESS_APART = math.rad(12);     -- and the next nearest to its look is this much further off
local guessStats = { made = 0, right = 0, wrong = 0 };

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
    return fight;
end

function info.Guesses()
    return guessStats.made, guessStats.right, guessStats.wrong;
end

function info.Reset()
    for index in pairs(records) do Drop(index); end
    for index in pairs(fights) do DropFight(index); end
    crowdCount, crowdAt = 0, -1;
    Clear(indexOf); Clear(failedAt);
    entity, nextPrune = nil, 0;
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
    if (bit.band(entities:GetSpawnFlags(source) or 0, 0x110) ~= 0x10) then return; end
    local record = records[source];
    if (record == nil) then
        record = spare[#spare];
        if (record ~= nil) then spare[#spare] = nil; else record = {}; end
        records[source] = record;
        record.sourceId, record.targetId = nil, nil;
    end
    local guessed = record.guessed and record.sourceId == sourceId and record.targetId or nil;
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
    if (guessed ~= nil and not record.silent) then
        if (guessed == targetId) then guessStats.right = guessStats.right + 1; else guessStats.wrong = guessStats.wrong + 1; end
    elseif (guessed ~= nil) then
        record.guessed = nil;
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
    guessing = enabled and options.targetInfoGuess ~= nil and options.targetInfoGuess[1] == true
        and entities ~= nil and entities.GetHeading ~= nil and entities.GetLocalPositionX ~= nil;
    if (not enabled or (not info.Test[1] and not guessing and next(records) == nil)) then
        entity = nil; info.RestartTest(); return;
    end
    entity = entities;
    info.Look.labelScale = Percent(options, 'targetInfoLabelSize', 0.8);
    info.Look.labelGap = Percent(options, 'targetInfoGap', 0.35);
    info.Look.opacity = Percent(options, 'targetInfoOpacity', 1);
    if (not info.Test[1]) then info.RestartTest(); end
    player = party ~= nil and (party:GetMemberTargetIndex(0) or 0) or 0;
    pet = player ~= 0 and entities ~= nil and entities.GetPetTargetIndex ~= nil and (entities:GetPetTargetIndex(player) or 0) or 0;
    selected = targets ~= nil and (targets:GetTargetIndex(0) or 0) or 0;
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
            local flags = entity:GetSpawnFlags(i) or 0;
            if (bit.band(flags, 0x101) ~= 0 and bit.band(flags, 0x110) ~= 0x10 and (entity:GetHPPercent(i) or 0) > 0
                    and (entity.GetRawEntity == nil or entity:GetRawEntity(i) ~= nil)) then
                crowdCount = crowdCount + 1;
                crowd[crowdCount] = i;
            end
        end
    end
end

-- One look at an engaged enemy that has not acted: whom it faces. An entity's heading h is the
-- direction (cos h, -sin h) on the ground (links.lua). Three looks running that name the same one
-- make the record its first action would have, marked as guessed.
Guess = function (index, id, now)
    local fight = fights[index];
    if (fight ~= nil and fight.id ~= id) then DropFight(index); fight = nil; end
    if (entity:GetStatus(index) ~= 1) then
        if (fight ~= nil) then DropFight(index); end   -- the engagement is over: the next one is looked at anew
        return;
    end
    if (fight == nil) then
        if (bit.band(entity:GetSpawnFlags(index) or 0, 0x110) ~= 0x10) then return; end
        fight = Fight(index, id, now, false);
    end
    if (fight.done or now < fight.next) then return; end
    fight.next = now + ((now - fight.since) < GUESS_PATIENCE and GUESS_EVERY or GUESS_SLOW);
    if (now - crowdAt >= CROWD_EVERY or now < crowdAt) then Crowd(now); end
    local heading = entity:GetHeading(index);
    if (type(heading) ~= 'number') then return; end
    local x, y = entity:GetLocalPositionX(index), entity:GetLocalPositionY(index);
    local faceX, faceY = math.cos(heading), -math.sin(heading);
    local near, only, best, bestAngle, nextAngle = 0, 0, 0, math.pi, math.pi;
    for i = 1, crowdCount do
        local who = crowd[i];
        local dx, dy = entity:GetLocalPositionX(who) - x, entity:GetLocalPositionY(who) - y;
        local far = dx * dx + dy * dy;
        if (far <= GUESS_RANGE * GUESS_RANGE) then
            near, only = near + 1, who;
            local angle = far > 0.01 and math.acos(math.max(-1, math.min(1, (faceX * dx + faceY * dy) / math.sqrt(far)))) or 0;
            if (angle < bestAngle) then
                best, bestAngle, nextAngle = who, angle, bestAngle;
            elseif (angle < nextAngle) then
                nextAngle = angle;
            end
        end
    end
    local pick = 0;
    if (near == 1) then
        pick = only;                                  -- nobody else it could be
    elseif (near > 1 and bestAngle <= GUESS_FACED and nextAngle - bestAngle >= GUESS_APART) then
        pick = best;
    end
    if (pick ~= 0 and pick == fight.choice) then
        fight.votes = fight.votes + 1;
    else
        fight.choice, fight.votes = pick, pick ~= 0 and 1 or 0;
    end
    if (fight.votes < GUESS_VOTES) then return; end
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
    record.sourceId, record.targetId, record.target, record.silent, record.guessed = id, targetId, pick, false, true;
    guessStats.made = guessStats.made + 1;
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
                'Names whom an enemy that has just engaged is facing, before its first action tells.', guessSpec)) then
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
