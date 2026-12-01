-- winxi.damagetypes: the kind of damage a hit does, slashing, piercing, blunt or magic, as the server takes it
-- (its xi.damageType: piercing, slashing, blunt and hand-to-hand, which is shown as blunt, then elemental and the
-- elements, all magic), from winxi.gamedata's damagetypes set (tools/build_damage_types.py). No packet carries
-- it: it is worked out from what the action was and who did it, and nil wherever that cannot be told.
--
--   damagetypes.Hit(category, id, animation, arms)   a hit's kind: 'slashing', 'piercing', 'blunt', 'magic' or
--                                                    nil, for an action packet's category (packets.inbound.action:
--                                                    1 a melee swing, 2 a ranged attack, 3 a weapon skill, 4 a
--                                                    spell, 6, 14, 15 abilities, 11 a monster's move, 13 a pet's),
--                                                    its param (id) and the result's animation (sub_kind: a swing's
--                                                    hand, 0 the main, 1 the off hand, 2 and 3 kicks, 4 a thrown
--                                                    shuriken), the attacker's arms as Arms gives them
--   damagetypes.Arms(serverId, index)                the attacker's arms, read from the game: { kind, main, sub,
--                                                    ranged, rangedSlot, ammo, handToHand }; kind is 'you',
--                                                    'player', 'monster', 'pet', 'trust' or 'other', the rest the kind
--                                                    of damage of each slot's weapon (a swing of the main hand, the
--                                                    off hand, a ranged attack, a ranged weapon skill, a thrown
--                                                    shuriken), nil where it cannot be told. Kept ARMS_KEEP seconds
--                                                    for each attacker, so a round of hits reads the game once
--   damagetypes.Added(message)                       an added effect's kind, by its message: 'magic' for the
--                                                    damage of an added effect and a skillchain, else nil
--   damagetypes.Automaton(data)                      packet 0x044's description of your automaton: its frame kept,
--                                                    for the kind of its melee (Valoredge slashing, the rest blunt)
--   damagetypes.AutomatonFrame(entity, index)        the frame of the automaton at an entity index, by the model
--                                                    the game shows for it (anyone's), or nil
--   damagetypes.Frame(number)                        your automaton's frame as last told, or nil; with a number,
--                                                    that frame taken where none is known yet (one an addon kept
--                                                    through its reload: the server tells it only on entering an
--                                                    area and as the automaton is changed)
--
-- and the parts they are made of, for a check or another reader:
--   damagetypes.Kind(code)           the kind of a server damage type number (1 piercing ... 13 dark), or nil
--   damagetypes.Item(id)             the kind of a weapon's damage by its item id, or nil
--   damagetypes.Model(slot, look)    the kind of the weapon whose model the client shows in slot 'Main', 'Sub' or
--                                    'Ranged' (GetLookMain and the like, 0x6000 and the rest taken off), or nil;
--                                    the fists (model 21, the server's for one who fights barehanded) blunt
--   damagetypes.Pet(name)            a pet's melee by its name (an avatar, an elemental, a jug pet), or nil
--   damagetypes.Monster(zone, index) a monster's melee, by its area and entity index
--   damagetypes.Action(category, id, kind)   what an action's damage is, 'main' or 'ranged' for the weapon in
--                                    that slot, by who did it (Arms' kind), or nil
--
-- How each is decided, from the server's code (see tools/build_damage_types.py for where):
--   your swings and shots: the weapon in the slot that hit (the off hand's for an off-hand swing, unless the
--     main is hand-to-hand; the ammunition for a ranged attack where it is thrown, else the ranged weapon), as
--     equipped; barehanded, hand-to-hand where the server gives fists, else none
--   another player's: the same, by the models of the weapons shown (a model weapons of different kinds share
--     gives none, and a lockstyled weapon is taken to be of the kind it shows)
--   a monster's: blunt, but slashing where it dual wields (a Fomor ninja); none for a Fomor whose job the server's
--     data does not write, none in the areas where a monster's own script makes one dual wield, none for its
--     ranged attacks
--   a pet's: an avatar's, elemental's or jug pet's by its name, a wyvern's, and an automaton's by its frame:
--     the frame its model shows (anyone's: puppetutils' calculateAutomatonModel, a model for each frame and head),
--     else, for yours, the one 0x044 told; an automaton's ranged attacks piercing, whatever its frame (petutils'
--     automaton ranged weapon)
--   a trust's: none (the server gives trusts' weapons no kind)
--   weapon skills, abilities that strike with a weapon (Jump): the weapon's; magical ones magic
--   spells: magic, but physical blue magic its own; monsters' and pets' moves as their scripts say
local gamedata = require('winxi.gamedata');

local damagetypes = {};

local ARMS_KEEP = 1.0;      -- seconds an attacker's arms are kept
local ARMS_MOST = 64;       -- attackers kept at once
local FISTS = 21;           -- the model the server shows for one who fights barehanded with hand-to-hand
local JOB_DRG, JOB_PUP = 14, 18;

local index, items = nil, nil;          -- the set's two files, read when first wanted
local arms, armsCount = {}, 0;          -- by server id: { at = clock, ... }
local frame = nil;                      -- your automaton's frame, as 0x044 last said

gamedata.OnChange(function () index, items, arms, armsCount = nil, nil, {}, 0; end);

local function Index()
    if (index == nil) then index = gamedata.Read('damagetypes', 'index') or {}; end
    return index;
end
local function Items()
    if (items == nil) then items = gamedata.Read('damagetypes', 'items') or {}; end
    return items;
end

-- The server's numbers, as shown: hand-to-hand is blunt, every element magic
local Kinds = { [1] = 'piercing', [2] = 'slashing', [3] = 'blunt', [4] = 'blunt' };
for code = 5, 13 do Kinds[code] = 'magic'; end
function damagetypes.Kind(code)
    return Kinds[code];
end

function damagetypes.Item(id)
    local found = Items().Items;
    return found ~= nil and Kinds[found[id or -1]] or nil;
end

local function model(look)
    return type(look) == 'number' and look % 0x1000 or 0;
end
function damagetypes.Model(slot, look)
    local m = model(look);
    if (m == 0) then return nil; end
    if (slot == 'Main' and m == FISTS) then return 'blunt'; end
    local found = Items()[slot];
    return found ~= nil and Kinds[found[m]] or nil;
end

function damagetypes.Pet(name)
    local found = Index().Pets;
    return (found ~= nil and type(name) == 'string') and Kinds[found[name]] or nil;
end

function damagetypes.Monster(zone, index)
    local found = Index();
    local rule = found.Monsters;
    if (rule == nil or zone == nil or index == nil) then return nil; end
    if (found.UnsureZones ~= nil and found.UnsureZones[zone]) then return nil; end
    local unsure = found.UnsureMonsters and found.UnsureMonsters[zone];
    if (unsure ~= nil and unsure[index]) then return nil; end   -- a Fomor whose job is not known: it may dual wield
    local wields = found.DualWielders and found.DualWielders[zone];
    if (wields ~= nil and wields[index]) then return rule.DualWield; end
    return rule.Default;
end

-- What an action's damage is, by who did it: a kind, 'main' or 'ranged', or nil
function damagetypes.Action(category, id, kind)
    local found = Index();
    if (category == 3) then
        if (kind == 'you' or kind == 'player') then return found.WeaponSkills and found.WeaponSkills[id] or nil; end
        if (kind == nil) then return nil; end   -- a player's weapon skill or a monster's move of that number: not known which
        return found.MobSkills and found.MobSkills[id] or nil;
    end
    if (category == 4) then
        return found.Spells and found.Spells[id] or 'magic';
    end
    if (category == 6 or category == 14 or category == 15) then
        return found.Abilities and found.Abilities[id] or nil;
    end
    if (category == 11) then
        local pet = found.PetSkills and found.PetSkills[11] and found.PetSkills[11][id] or nil;
        local mob = found.MobSkills and found.MobSkills[id] or nil;
        if (kind == 'pet') then return pet; end
        if (kind == 'monster' or kind == 'trust' or pet == nil or pet == mob) then return mob; end
        return nil;   -- not known whether a pet's: its two scripts disagree
    end
    if (category == 13) then
        return found.PetSkills and found.PetSkills[13] and found.PetSkills[13][id] or nil;
    end
    return nil;
end

function damagetypes.Hit(category, id, animation, arms)
    if (category == 1) then
        if (arms == nil) then return nil; end
        if (arms.handToHand) then return arms.main; end
        if (animation == 1 or animation == 3) then return arms.sub; end
        if (animation == 4) then return arms.ammo; end
        return arms.main;
    end
    if (category == 2) then return arms ~= nil and arms.ranged or nil; end
    local word = damagetypes.Action(category, id, arms ~= nil and arms.kind or nil);
    if (word == 'main') then return arms ~= nil and arms.main or nil; end
    if (word == 'ranged') then return arms ~= nil and arms.rangedSlot or nil; end
    return word;
end

-- An added effect's damage (msg_basic AddEffectHPDrained 161, AddEffectDamage 163, AddEffectAdditionalDamage
-- 229) and a skillchain's (288 Light to 301 Impaction; 767 and 768, the client's Radiance and Umbra); not a
-- skillchain the target absorbs (385 and on), which heals it
local Added = { [161] = true, [163] = true, [229] = true, [767] = true, [768] = true };
for message = 288, 301 do Added[message] = true; end
function damagetypes.Added(message)
    return Added[message or 0] and 'magic' or nil;
end

-- packet 0x044, the job's extra data: for a puppetmaster (its byte 4) the automaton's head (8) and frame (9)
function damagetypes.Automaton(data)
    if (type(data) ~= 'string' or #data < 10 or data:byte(5) ~= JOB_PUP) then return; end
    frame = data:byte(10);
end

function damagetypes.Frame(number)
    if (frame == nil and type(number) == 'number') then
        frame = number;
        arms, armsCount = {}, 0;
    end
    return frame;
end

-- The game's: who an attacker is and their weapons
local function ownArms(memory, entity, index)
    local inventory = memory:GetInventory();
    local function item(slot)
        local equipped = inventory:GetEquippedItem(slot);
        if (equipped == nil or (equipped.Index or 0) == 0) then return nil; end
        local found = inventory:GetContainerItem(math.floor(equipped.Index / 256), equipped.Index % 256);
        if (found == nil or found.Id == 0 or found.Id == 65535) then return nil; end
        return found.Id;
    end
    local list = Items();
    local main, sub, range, ammo = item(0), item(1), item(2), item(3);
    local found = { kind = 'you' };
    if (main ~= nil) then
        found.main = damagetypes.Item(main);
        found.handToHand = list.HandToHandItems ~= nil and list.HandToHandItems[main] == true;
    elseif (index ~= nil and model(entity:GetLookMain(index)) == FISTS) then
        found.main, found.handToHand = 'blunt', true;   -- barehanded, with hand-to-hand
    end
    found.sub = sub ~= nil and damagetypes.Item(sub) or nil;
    found.rangedSlot = range ~= nil and damagetypes.Item(range) or nil;
    found.ammo = ammo ~= nil and damagetypes.Item(ammo) or nil;
    local thrown = ammo ~= nil and list.ThrowingAmmo ~= nil and list.ThrowingAmmo[ammo] == true;
    found.ranged = thrown and found.ammo or found.rangedSlot;
    return found;
end

local function lookArms(entity, index)
    local main = model(entity:GetLookMain(index));
    local list = Items();
    local found = { kind = 'player' };
    found.main = damagetypes.Model('Main', main);
    found.handToHand = main == FISTS or (list.HandToHand ~= nil and list.HandToHand[main] == true);
    found.sub = damagetypes.Model('Sub', entity:GetLookSub(index));
    found.ranged = damagetypes.Model('Ranged', entity:GetLookRanged(index));
    found.rangedSlot = found.ranged;
    return found;
end

local function monsterArms(memory, index)
    local found = { kind = 'monster' };
    found.main = damagetypes.Monster(memory:GetParty():GetMemberZone(0), index);
    found.sub = found.main;   -- a monster that dual wields hits as hard and as sharp with either
    return found;
end

-- An automaton's frame (0x20 Harlequin to 0x23 Stormwaker) by the model the game shows for it, one for each frame
-- and head (the server's puppetutils, calculateAutomatonModel); nil for what is no automaton. The model is the
-- second word of an NPC's look (the first its kind of model), read here from either of the look's first two.
local AutomatonModels = {};
for frame, models in pairs({
    [0x20] = { 0x7B9, 0x7BA, 0x7BB, 0x7BC, 0x7D3, 0x7D7 }, [0x21] = { 0x7BE, 0x7BF, 0x7C0, 0x7C1, 0x7D4, 0x7D8 },
    [0x22] = { 0x7C3, 0x7C4, 0x7C5, 0x7C6, 0x7D5, 0x7D9 }, [0x23] = { 0x7C8, 0x7C9, 0x7CA, 0x7CB, 0x7D6, 0x7DA } }) do
    for _, m in ipairs(models) do AutomatonModels[m] = frame; end
end
function damagetypes.AutomatonFrame(entity, index)
    for _, read in ipairs({ 'GetLookHead', 'GetLookHair' }) do
        local ok, look = pcall(function () return entity[read](entity, index); end);
        local found = ok and type(look) == 'number' and AutomatonModels[look] or nil;
        if (found ~= nil) then return found; end
    end
    return nil;
end

local function petArms(memory, entity, serverId, index)
    local party = memory:GetParty();
    local name = entity:GetName(index);
    local shown = damagetypes.AutomatonFrame(entity, index);   -- the frame its model shows, where it is an automaton
    local frames = Index().Frames;
    for member = 0, 17 do
        local at = party:GetMemberTargetIndex(member);
        if (at ~= nil and at > 0) then
            if (party:GetMemberServerId(member) == serverId) then return { kind = 'trust' }; end
            if (entity:GetPetTargetIndex(at) == index) then
                local found = { kind = 'pet' };
                local job = party:GetMemberMainJob(member);
                found.main = damagetypes.Pet(name);
                if (found.main == nil and job == JOB_DRG) then found.main = damagetypes.Pet('Wyvern'); end
                if (found.main == nil and shown ~= nil) then
                    found.main = frames ~= nil and Kinds[frames[shown]] or nil;
                end
                if (found.main == nil and job == JOB_PUP and member == 0 and frame ~= nil) then
                    found.main = frames ~= nil and Kinds[frames[frame]] or nil;
                end
                -- an automaton's shots: piercing, whatever the frame
                if (job == JOB_PUP or shown ~= nil) then found.ranged, found.rangedSlot = 'piercing', 'piercing'; end
                return found;
            end
        end
    end
    -- someone else's: an automaton by its model, an avatar, elemental or jug pet by its name
    if (shown ~= nil) then
        return { kind = 'pet', main = frames ~= nil and Kinds[frames[shown]] or nil, ranged = 'piercing', rangedSlot = 'piercing' };
    end
    local main = damagetypes.Pet(name);
    if (main ~= nil) then return { kind = 'pet', main = main }; end
    return { kind = 'other' };
end

-- A player's index, by their server id: looked for among the players' (and kept, checked again each time)
local playerIndex, playerCount = {}, 0;
local function findPlayer(entity, serverId)
    local kept = playerIndex[serverId];
    if (kept ~= nil and entity:GetServerId(kept) == serverId) then return kept; end
    for at = 0x400, 0x6FF do
        if (entity:GetServerId(at) == serverId) then
            if (playerCount >= ARMS_MOST) then playerIndex, playerCount = {}, 0; end
            playerCount = playerCount + 1;
            playerIndex[serverId] = at;
            return at;
        end
    end
    return nil;
end

local function read(serverId, index)
    local memory = AshitaCore:GetMemoryManager();
    local entity = memory:GetEntity();
    local party = memory:GetParty();
    if (index == nil or entity:GetServerId(index) ~= serverId) then
        index = nil;
        if (serverId == party:GetMemberServerId(0)) then
            index = party:GetMemberTargetIndex(0);
        elseif (serverId >= 0x1000000) then
            -- one the server made as it went (a pet, a summoned monster) is 0x100 under the low bits of its id,
            -- which run past the end of the entity list (0x900 long): never asked for out there
            local low = serverId % 0x1000;
            index = nil;
            if (low < 0x900 and entity:GetServerId(low) == serverId) then index = low;
            elseif (low >= 0x800 and low <= 0x9FF and entity:GetServerId(low - 0x100) == serverId) then index = low - 0x100; end
        else
            index = findPlayer(entity, serverId);
        end
    end
    if (serverId == party:GetMemberServerId(0)) then return ownArms(memory, entity, index); end
    if (index == nil) then return { kind = serverId < 0x1000000 and 'player' or 'other' }; end
    if (serverId < 0x1000000) then return lookArms(entity, index); end
    if (index < 0x400) then return monsterArms(memory, index); end
    return petArms(memory, entity, serverId, index);
end

function damagetypes.Arms(serverId, index)
    if (type(serverId) ~= 'number' or serverId <= 0) then return nil; end
    local now = os.clock();
    local kept = arms[serverId];
    if (kept ~= nil and now >= kept.at and now - kept.at < ARMS_KEEP) then return kept; end
    local ok, found = pcall(read, serverId, index);
    if (not ok or found == nil) then return nil; end
    if (kept == nil) then
        if (armsCount >= ARMS_MOST) then arms, armsCount = {}, 0; end
        armsCount = armsCount + 1;
    end
    found.at = now;
    arms[serverId] = found;
    return found;
end

-- Everything read let go (a check, or another server's data)
function damagetypes.Clear()
    index, items, arms, armsCount, frame = nil, nil, {}, 0, nil;
    playerIndex, playerCount = {}, 0;
end

return damagetypes;
