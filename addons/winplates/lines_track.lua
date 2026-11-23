-- Target Lines' tracking: who acts on whom, from the packets and from the entities, kept as one line a
-- source, and which lines the filters let through. lines.lua hands it the packets and calls Update once
-- a frame while Target Lines is on; while it is off nothing here runs.
--
--   track.lines            source entity index -> its line: { src, dst, class, refreshed, shown, grown }
--                          (class one of track.PLAYER, ENEMY, FRIENDLY, PET, OTHER, the order of the
--                          colour rows)
--   track.Count()          how many lines there are
--   track.Action(data, now, options)   an action packet (0x028, its raw data): the actor's line to its
--                          first target, the same-target memory and the alert
--   track.Message(data, now)           a message packet (0x029): a defeat ends the killer's line, and the
--                          dead one's to the killer, with the usual half-second fade
--   track.PetSync(data, now)           the pet's sync packet (0x068): what the player's pet is attacking
--   track.Update(now, options)         once a frame: the pet line, the Enmity Mode check (four times a
--                          second), this frame's share of the claim scan, the five-second prune, and the
--                          lines past their life removed
--   track.Look(line, now, mobBrief)    how the line shows now: alpha (0 to 1, 0 hidden) and the share of
--                          it drawn from its source. No memory is read
--   track.Connected(index, mode, now)  whether a line from index is tied to the party (mode 'Party') or
--                          alliance ('Alliance'); the set is worked out again only when a line is added,
--                          retargeted or removed, the mode changes, or a quarter second has passed
--   track.Resolve(id, now)  a server id's entity index, or nil
--   track.Reset()          every line, record, cache and the pet's record dropped
--   track.PrepareSound()   the alert's voices opened and its file read, once
--
-- The rules are the spec's (1.1 to 1.9, 2.1, 6.4): five classes from the spawn flags; a Friendly line
-- once per new target, a spell's finish ending the caster's Friendly line; a renewed line (same target)
-- shown at once at full strength; Player, Pet and (with Persistent Enemy Targets off) Enemy lines shown
-- 2.5 seconds after they are first shown and faded out by 3, then kept, unseen; the same-target memory
-- per server id, a minute long; Enmity Mode holding an engaged monster's line and giving a monster
-- that has not acted yet a line to its claimer; the pet line from the sync packet, held while the pet
-- fights; the alert at most once a second, only for a line to the player or the player's pet.
--
-- Cost: a packet is four bit reads (0x028) or a few byte reads, and a table look-up or two. A frame:
-- the pet's record checked (a few entity reads, when there is a pet), the Enmity check every quarter
-- second (each Enemy line's two ends), about 26 slots of the claim scan at 60 fps (only with Enmity
-- Mode on; most slots cost one GetSpawnFlags), and the expiry pass over the lines. Lines are kept for
-- reuse, so making one makes nothing once a few have been.
local bit = require('bit');
local audio = require('winxi.audio');

local track = {};

local PLAYER, ENEMY, FRIENDLY, PET, OTHER = 1, 2, 3, 4, 5;
track.PLAYER, track.ENEMY, track.FRIENDLY, track.PET, track.OTHER = PLAYER, ENEMY, FRIENDLY, PET, OTHER;
local LIFE = { 6, 6, 2, 6, 2 };   -- seconds a line lives after its last refresh, by class
track.LIFE = LIFE;

local DRAW_IN, FADE = 0.5, 0.5;
local BRIEF_SHOWN, BRIEF_FADE = 2.5, 0.5;
local HOLD = 1;                    -- a held line's last refresh is never older than this
local REMEMBERED = 60;             -- the same-target memory
local PAST = -1e9;                 -- a first-shown moment long ago: a brief line that never shows
local ENMITY_EVERY, PRUNE_EVERY, FILTER_EVERY = 0.25, 5, 0.25;
local FAILED_FOR = 1;              -- a player id not found is not looked for again for this long
local SCAN_SLOTS, SCAN_PASS = 1535, 0.5;
local MONSTER, PETFLAG = 0x10, 0x100;
local NPC_ID = 0x1000000;
local SPELL_FINISHED = 4;
local DEFEATS = { [6] = true, [20] = true, [97] = true, [113] = true, [406] = true, [605] = true, [646] = true };
local SOUND = (addon and addon.path or '') .. 'assets\\lines\\aggro.wav';

local lines = {};                  -- source index -> line
track.lines = lines;
local count = 0;
local spare = {};                  -- lines let go of, for reuse

local lastTarget, lastAt = {}, {}; -- actor server id -> the server id it last acted on, and when
local indexOf, failedAt = {}, {};  -- player server id -> entity index; and when one was not found
local petIndex, petTargetId, petTarget = 0, 0, 0; -- the player's pet, and what the sync packet says it attacks
local scanAt, scanCarry, lastFrame = 0, 0, nil;
local enmityOn, nextEnmity, nextPrune = false, 0, 0;
local lastAlert = -math.huge;
local soundReady = false;

local connected, visited = {}, {}; -- the Party / Alliance filter's set
local filterDirty, filterMode, filterAt = true, nil, -math.huge;

local function Entity() return AshitaCore:GetMemoryManager():GetEntity(); end
local function Party() return AshitaCore:GetMemoryManager():GetParty(); end

local function Clear(t) for k in pairs(t) do t[k] = nil; end end

function track.Reset()
    for src, line in pairs(lines) do
        lines[src] = nil;
        spare[#spare + 1] = line;
    end
    count = 0;
    Clear(lastTarget); Clear(lastAt); Clear(indexOf); Clear(failedAt);
    petIndex, petTargetId, petTarget = 0, 0, 0;
    scanAt, scanCarry, lastFrame = 0, 0, nil;
    enmityOn, nextEnmity, nextPrune = false, 0, 0;
    Clear(connected); Clear(visited);
    filterDirty, filterMode, filterAt = true, nil, -math.huge;
end

function track.Count() return count; end

function track.PrepareSound()
    if (soundReady) then return; end
    soundReady = true;
    audio.Prepare(SOUND);
end

-- Server id to entity index (6.4)
local function Resolve(id, entity, now)
    if (id == nil or id == 0) then return nil; end
    if (bit.band(id, NPC_ID) ~= 0) then
        local low = bit.band(id, 0xFFF);
        if (low < 0x900 and entity:GetServerId(low) == id) then return low; end
        local dynamic = low - 0x100;
        if (dynamic >= 0x700 and dynamic <= 0x8FF and entity:GetServerId(dynamic) == id) then return dynamic; end
        return nil;
    end
    local known = indexOf[id];
    if (known ~= nil) then
        if (entity:GetServerId(known) == id) then return known; end
        indexOf[id] = nil;
    end
    local failed = failedAt[id];
    if (failed ~= nil and now - failed < FAILED_FOR) then return nil; end
    for i = 0x400, 0x6FF do
        if (entity:GetServerId(i) == id) then
            indexOf[id], failedAt[id] = i, nil;
            return i;
        end
    end
    failedAt[id] = now;
    return nil;
end

function track.Resolve(id, now)
    return Resolve(id, Entity(), now or os.clock());
end

local function IsNew(actorId, targetId, now)
    return lastTarget[actorId] ~= targetId or now - lastAt[actorId] >= REMEMBERED;
end

local function Remember(actorId, targetId, now)
    lastTarget[actorId], lastAt[actorId] = targetId, now;
end

-- A dead entity's record, and every record that names it
local function Forget(id)
    lastTarget[id], lastAt[id] = nil, nil;
    for actor, target in pairs(lastTarget) do
        if (target == id) then lastTarget[actor], lastAt[actor] = nil, nil; end
    end
end

local function Alive(entity, index)
    return index ~= nil and index ~= 0 and entity:GetRawEntity(index) ~= nil and (entity:GetHPPercent(index) or 0) > 0;
end

local function Set(src, dst, class, now, shown)
    local line = lines[src];
    if (line == nil) then
        line = spare[#spare];
        if (line ~= nil) then spare[#spare] = nil; else line = {}; end
        lines[src] = line;
        count = count + 1;
    end
    line.src, line.dst, line.class, line.refreshed, line.shown, line.grown = src, dst, class, now, shown, false;
    filterDirty = true;
    return line;
end

local function Remove(src)
    local line = lines[src];
    if (line == nil) then return; end
    lines[src] = nil;
    count = count - 1;
    spare[#spare + 1] = line;
    filterDirty = true;
end

-- Into its last half second of life, unless further along already
local function Fade(line, now)
    local at = now - (LIFE[line.class] - FADE);
    if (line.refreshed > at) then line.refreshed = at; end
end

local function Hold(line, now)
    if (line.refreshed < now - HOLD) then line.refreshed = now - HOLD; end
end

local function Classify(entity, src, dst)
    local from, to = entity:GetSpawnFlags(src) or 0, entity:GetSpawnFlags(dst) or 0;
    local plainMonster = bit.band(from, MONSTER) ~= 0 and bit.band(from, PETFLAG) == 0;
    local atMonster = bit.band(to, MONSTER) ~= 0;
    if (plainMonster) then return atMonster and OTHER or ENEMY; end
    return atMonster and PLAYER or FRIENDLY;
end

local function Alert(dst, player, pet, now, options)
    if (not options.targetLinesAggroSound[1]) then return; end
    if (dst ~= player and (pet == 0 or dst ~= pet)) then return; end
    if (now - lastAlert < 1) then return; end
    lastAlert = now;
    audio.Play(SOUND);
end

function track.Action(data, now, options)
    local Bits = ashita.bits.unpack_be;
    if (Bits(data, 72, 6) == 0) then return; end
    local actorId, targetId = Bits(data, 40, 32), Bits(data, 150, 32);
    if (actorId == targetId) then return; end
    local entity = Entity();
    local src = Resolve(actorId, entity, now);
    if (src == nil) then return; end
    local dst = Resolve(targetId, entity, now);
    if (dst == nil) then return; end
    local player = Party():GetMemberTargetIndex(0);
    local pet = player ~= 0 and entity:GetPetTargetIndex(player) or 0;
    if (src == player and pet ~= 0 and dst == pet) then return; end
    local existing = lines[src];
    -- the pet's attack on what the pet line already shows
    if (src == petIndex and petIndex ~= 0 and dst == petTarget and existing ~= nil and existing.class == PET) then return; end

    local class = Classify(entity, src, dst);
    local new = IsNew(actorId, targetId, now);
    if (new and (class == ENEMY or class == OTHER or (class == FRIENDLY and src ~= player))) then
        Alert(dst, player, pet, now, options);
    end
    Remember(actorId, targetId, now);

    local finished = Bits(data, 82, 4) == SPELL_FINISHED;
    if (class == FRIENDLY) then
        -- a Friendly line once a target. A spell's finish ends the line its cast began (to this target,
        -- or, where the finish names a target not seen from this caster, whichever Friendly line it has)
        -- and draws none of its own while the caster has a line
        if (finished and existing ~= nil) then
            if (existing.class == FRIENDLY and (new or existing.dst == dst)) then Remove(src); end
            return;
        end
        if (not new) then return; end
    end

    if (existing ~= nil and existing.dst == dst) then
        -- renewed: not drawn in again, its life begun again
        if (existing.class ~= PLAYER and existing.class ~= ENEMY) then existing.shown = now; end
        existing.class, existing.refreshed, existing.grown = class, now, true;
        return;
    end
    local shown = now;
    if ((class == PLAYER or class == ENEMY) and not new) then shown = PAST; end
    Set(src, dst, class, now, shown);
end

local function Byte(data, at) return data:byte(at + 1) or 0; end
local function Word(data, at) return Byte(data, at) + Byte(data, at + 1) * 0x100; end
local function Long(data, at) return Word(data, at) + Word(data, at + 2) * 0x10000; end

function track.Message(data, now)
    if (type(data) ~= 'string' or #data < 0x1A) then return; end
    if (not DEFEATS[Word(data, 0x18)]) then return; end
    local killer, dead = Word(data, 0x14), Word(data, 0x16);
    Forget(Long(data, 0x08));
    local line = lines[killer];
    if (line == nil) then return; end
    Fade(line, now);
    local deadLine = lines[dead];
    if (deadLine ~= nil and deadLine.dst == killer) then Fade(deadLine, now); end
end

local function FadePet(now)
    local line = lines[petIndex];
    if (line ~= nil and line.class == PET) then Fade(line, now); end
end

function track.PetSync(data, now)
    if (type(data) ~= 'string' or #data < 0x18) then return; end
    if (Byte(data, 0x04) % 64 ~= 0x04) then return; end
    if (Long(data, 0x08) ~= Party():GetMemberServerId(0)) then return; end
    local index, targetId = Word(data, 0x0C), Long(data, 0x14);
    local target = nil;
    if (index ~= 0 and targetId ~= 0) then target = Resolve(targetId, Entity(), now); end
    if (target == nil or target == index) then
        if (petIndex ~= 0) then FadePet(now); end
        petIndex, petTargetId, petTarget = 0, 0, 0;
        return;
    end
    if (petIndex ~= 0 and petIndex ~= index) then FadePet(now); end
    petIndex, petTargetId, petTarget = index, targetId, target;
end

local function PetFrame(now, options, entity)
    if (petIndex == 0) then return; end
    if (not options.targetLinesPetLine[1]) then
        FadePet(now);   -- the record kept: back when it is on again
        return;
    end
    local player = Party():GetMemberTargetIndex(0);
    local current = player ~= 0 and entity:GetPetTargetIndex(player) or 0;
    if (current ~= petIndex or not Alive(entity, petIndex) or not Alive(entity, petTarget)) then
        FadePet(now);
        petIndex, petTargetId, petTarget = 0, 0, 0;
        return;
    end
    local line = lines[petIndex];
    if (line == nil or (line.class == PET and line.dst ~= petTarget)) then
        local new = IsNew(entity:GetServerId(petIndex), petTargetId, now);
        line = Set(petIndex, petTarget, PET, now, new and now or PAST);
    elseif (line.dst == petTarget) then
        line.class = PET;   -- its own attack came first: it keeps its timing
        Hold(line, now);
    end
    -- (a line of another class to somewhere else is left to finish)
    if (line.class == PET) then Remember(entity:GetServerId(petIndex), petTargetId, now); end
end

local function EnmityCheck(now, options, entity)
    if (now < nextEnmity) then return; end
    nextEnmity = now + ENMITY_EVERY;
    enmityOn = options.targetLinesMobThreat[1] == true;
    if (not enmityOn) then return; end
    for src, line in pairs(lines) do
        if (line.class == ENEMY) then
            if (Alive(entity, src) and entity:GetStatus(src) == 1 and Alive(entity, line.dst)) then
                Hold(line, now);
            else
                Fade(line, now);
            end
        end
    end
end

-- Slot s (0 to 1534) of the scan: the monsters' indices, 1 to 0x3FF then 0x700 to 0x8FF
local function ScanIndex(s)
    if (s < 0x3FF) then return s + 1; end
    return 0x700 + (s - 0x3FF);
end

local function ClaimScan(now, options, entity, player, pet)
    local share = scanCarry + (lastFrame ~= nil and (now - lastFrame) or 0) / SCAN_PASS * SCAN_SLOTS;
    local slots = math.floor(share);
    scanCarry = share - slots;
    if (slots < 1) then slots, scanCarry = 1, 0; end
    if (slots > SCAN_SLOTS) then slots, scanCarry = SCAN_SLOTS, 0; end
    for _ = 1, slots do
        local index = ScanIndex(scanAt);
        scanAt = scanAt + 1;
        if (scanAt >= SCAN_SLOTS) then scanAt = 0; end
        if (lines[index] == nil) then
            local flags = entity:GetSpawnFlags(index) or 0;
            if (bit.band(flags, MONSTER) ~= 0 and bit.band(flags, PETFLAG) == 0 and entity:GetStatus(index) == 1
                    and (entity:GetHPPercent(index) or 0) > 0 and entity:GetRawEntity(index) ~= nil) then
                local claimId = entity:GetClaimStatus(index) or 0;
                if (claimId ~= 0) then
                    local claimer = Resolve(claimId, entity, now);
                    if (claimer ~= nil and claimer ~= index and Alive(entity, claimer)) then
                        local mobId = entity:GetServerId(index);
                        local new = IsNew(mobId, claimId, now);
                        Set(index, claimer, ENEMY, now, new and now or PAST);
                        if (new) then Alert(claimer, player, pet, now, options); end
                        Remember(mobId, claimId, now);
                    end
                end
            end
        end
    end
end

local function Prune(now, entity)
    if (now < nextPrune) then return; end
    nextPrune = now + PRUNE_EVERY;
    for actor, at in pairs(lastAt) do
        if (now - at >= REMEMBERED) then lastTarget[actor], lastAt[actor] = nil, nil; end
    end
    for id, index in pairs(indexOf) do
        if (entity:GetServerId(index) ~= id) then indexOf[id] = nil; end
    end
    for id, at in pairs(failedAt) do
        if (now - at >= FAILED_FOR) then failedAt[id] = nil; end
    end
end

function track.Update(now, options)
    local entity = Entity();
    PetFrame(now, options, entity);
    EnmityCheck(now, options, entity);
    if (enmityOn) then
        local player = Party():GetMemberTargetIndex(0);
        local pet = player ~= 0 and entity:GetPetTargetIndex(player) or 0;
        ClaimScan(now, options, entity, player, pet);
    end
    lastFrame = now;
    Prune(now, entity);
    for src, line in pairs(lines) do
        if (now - line.refreshed >= LIFE[line.class]) then Remove(src); end
    end
end

function track.Look(line, now, mobBrief)
    local class = line.class;
    local brief = class == PLAYER or class == PET or (class == ENEMY and mobBrief);
    if (brief) then
        local since = now - line.shown;
        if (since >= BRIEF_SHOWN + BRIEF_FADE) then return 0, 1; end
        if (since >= BRIEF_SHOWN) then return 1 - (since - BRIEF_SHOWN) / BRIEF_FADE, 1; end
    end
    local age = now - line.refreshed;
    local life = LIFE[class];
    if (age >= life) then return 0, 1; end
    local alpha, reach = 1, 1;
    if (not line.grown and age < DRAW_IN) then
        reach = age > 0 and age / DRAW_IN or 0;
        alpha = 0.2 + 0.8 * reach;
    end
    if (age > life - FADE) then alpha = math.min(alpha, (life - age) / FADE); end
    return alpha, reach;
end

-- The connected set (2.1): from each active member and the member's pet, along the lines
local function Walk(start)
    local at = start;
    while (at ~= nil and at ~= 0 and not visited[at]) do
        visited[at] = true;
        for src, line in pairs(lines) do
            if (line.dst == at) then connected[src] = true; end
        end
        local own = lines[at];
        if (own == nil) then return; end
        connected[at] = true;
        at = own.dst;
    end
end

function track.Connected(index, mode, now)
    if (filterDirty or mode ~= filterMode or now - filterAt >= FILTER_EVERY) then
        filterDirty, filterMode, filterAt = false, mode, now;
        Clear(connected); Clear(visited);
        local party, entity = Party(), Entity();
        local last = mode == 'Alliance' and 17 or 5;
        for i = 0, last do
            if ((party:GetMemberIsActive(i) or 0) ~= 0) then
                local member = party:GetMemberTargetIndex(i);
                if (member ~= nil and member ~= 0) then
                    Walk(member);
                    local pet = entity:GetPetTargetIndex(member) or 0;
                    if (pet ~= 0) then Walk(pet); end
                end
            end
        end
    end
    return connected[index] == true;
end

-- For the checks: the pet's record, and whether the claim scan runs
function track.State()
    return petIndex, petTarget, enmityOn;
end

return track;
