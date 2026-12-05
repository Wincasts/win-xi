-- enemies: the monsters fighting you or your party, for the Enemy List (enemylist.lua). Packets go in, a
-- list comes out, with no imgui: what the game is asked goes through the entity manager handed in
-- (AshitaCore's, or a check's), and who is on your side through allies, a table of server id -> entity
-- index (roster.Allies: you, your party and alliance, and their pets).
--
--     enemies.Configure(on)                        off, nothing is followed and the list is emptied
--     enemies.HandlePacket(e, allies, entities, now)   each inbound packet (only 0x00A, 0x00B, 0x00E,
--                                                  0x028 are looked at)
--     enemies.Update(entities, now)                once a frame: who has left, and each one's HP
--     enemies.List()                               the records, in the order they joined, and how many
--     enemies.Clear()                              none
--
-- A record: index, id (its server id), name, hpp, claim, targetId (the server id its last action was
-- on, 0 for none) and what the drawing keeps with it (line, statuses). Records are kept and used again.
--
-- The rule (a first, simple one: the server never sends its threat table, so this is not that). A
-- monster joins when
--   1. its claim becomes one of yours (the entity update 0x00E, UPDATE_STATUS, its claimer at 0x2C),
--   2. it acts on one of yours (0x028: any of its targets is one of yours), or
--   3. one of yours acts on it (0x028: it is among the targets);
-- and leaves when it dies (HP 0, or the death animation), when its entity is gone or not shown for a
-- moment, when the area changes, or when it has been unclaimed and not engaged for a few seconds (it
-- has lost interest). Joins and Lost below are the rule: a better guess plugs in there.
-- (Server: packets/entity_update.cpp; entities/base_entity.h UPDATE_*; zone_entities.cpp for dynamic ids.)
local bit = require('bit')

local enemies = { }

local CAP = 32         -- monsters followed at most
local IDLE = 5         -- seconds unclaimed and not engaged before one is dropped
local MISSING = 1.5    -- seconds its entity may be gone or hidden before it is dropped
local NPC_ID = 0x1000000
local MONSTER, MONSTER_MASK = 0x10, 0x110 -- spawn flags: a monster, and not a pet (as winplates tells them)
local SPAWNED = 0x200  -- GetRenderFlags0: the client is showing this entity
local ENGAGED = 1      -- an entity's status (animation): 1 fighting, 2 and 3 dead
enemies.Idle, enemies.Missing, enemies.Cap = IDLE, MISSING, CAP

local on = false
local list, count = { }, 0
local spare = { }

-- The entity index for a monster's server id: its low bits, or for one the server made as it went (a
-- pet, a summoned monster) those less 0x100; never past the list's end (0x900), and only where the
-- index still holds that id
local function IndexOf(id, entities)
    if id < NPC_ID then return nil end
    local low = bit.band(id, 0xFFF)
    if low < 0x900 and entities:GetServerId(low) == id then return low end
    low = low - 0x100
    if low >= 0x700 and low <= 0x8FF and entities:GetServerId(low) == id then return low end
    return nil
end
enemies.IndexOf = IndexOf

local function Find(index, id)
    for i = 1, count do
        local record = list[i]
        if record.index == index and record.id == id then return record, i end
    end
    return nil
end

local function DropAt(i)
    local record = list[i]
    for j = i, count - 1 do list[j] = list[j + 1] end
    list[count] = nil
    count = count - 1
    spare[#spare + 1] = record
end

local function Drop(index, id)
    local _, i = Find(index, id)
    if i then DropAt(i) end
end

function enemies.Clear()
    while count > 0 do DropAt(count) end
end

function enemies.Configure(wanted)
    wanted = wanted and true or false
    if on and not wanted then enemies.Clear() end
    on = wanted
end

local function Dead(entities, index)
    local status = entities:GetStatus(index)
    return entities:GetHPPercent(index) == 0 or status == 2 or status == 3
end

-- A monster the rule says is fighting you: listed at the bottom, if it is a living monster still at
-- its index and there is room. Its name is read once, here.
local function Join(index, id, entities, now)
    if index == nil or index >= 0x900 then return nil end
    local record = Find(index, id)
    if record then return record end
    if count >= CAP or entities:GetServerId(index) ~= id then return nil end
    if bit.band(entities:GetSpawnFlags(index) or 0, MONSTER_MASK) ~= MONSTER or Dead(entities, index) then return nil end
    record = spare[#spare]
    if record then spare[#spare] = nil else record = { } end
    record.index, record.id, record.joined = index, id, now
    record.name = entities:GetName(index) or '???'
    record.hpp, record.claim, record.targetId = entities:GetHPPercent(index), 0, 0
    record.missingSince, record.idleSince = nil, nil
    count = count + 1
    list[count] = record
    return record
end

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

local function U32(data, at)
    local a, b, c, d = data:byte(at + 1, at + 4)
    return a + b * 256 + c * 65536 + d * 16777216
end

-- The entity update: gone (mask 0x20), dead (HP, mask 0x04: its percentage at 0x1E, animation at 0x1F),
-- or claimed by one of yours (status, mask 0x02: the claimer at 0x2C)
local function EntityUpdate(data, allies, entities, now)
    if #data < 0x0C then return end
    local id, index, mask = U32(data, 0x04), data:byte(0x09) + data:byte(0x0A) * 256, data:byte(0x0B)
    if bit.band(mask, 0x20) ~= 0 then Drop(index, id) return end
    if bit.band(mask, 0x04) ~= 0 and #data >= 0x20 then
        local hpp, animation = data:byte(0x1F), data:byte(0x20)
        if hpp == 0 or animation == 2 or animation == 3 then Drop(index, id) return end
    end
    -- rule 1: its claim is one of yours
    if bit.band(mask, 0x02) ~= 0 and #data >= 0x30 then
        local claim = U32(data, 0x2C)
        if claim ~= 0 and allies[claim] then Join(index, id, entities, now) end
    end
end

-- An action: each target in turn, an id (32 bits) and a count (4) of results, each 85 bits, then a bit
-- and 37 more for an added effect, then a bit and 34 more for a spike's
local function Action(data, allies, entities, now)
    local actor, targets = read(data, 40, 32), read(data, 72, 6)
    if not actor or actor == 0 or not targets or targets == 0 then return end
    local ally = allies[actor] ~= nil
    local actorIndex = not ally and IndexOf(actor, entities) or nil
    if not ally and actorIndex == nil then return end
    local record = actorIndex and Find(actorIndex, actor) or nil
    local first = 0
    local at, last = 150, #data * 8
    for _ = 1, targets do
        if at + 36 > last then break end
        local target, results = read(data, at, 32), read(data, at + 32, 4)
        at = at + 36
        if ally then
            -- rule 3: one of yours acted on it
            if target ~= actor and allies[target] == nil then
                Join(IndexOf(target, entities), target, entities, now)
            end
        else
            if first == 0 and target ~= actor then first = target end
            -- rule 2: it acted on one of yours
            if record == nil and allies[target] then record = Join(actorIndex, actor, entities, now) end
        end
        for _ = 1, results do
            if at + 87 > last then return end
            at = at + 85
            if read(data, at, 1) == 1 then at = at + 37 end
            at = at + 1
            if at + 1 > last then return end
            if read(data, at, 1) == 1 then at = at + 34 end
            at = at + 1
        end
    end
    -- who it last acted on, for Show Enemy Target
    if record and first ~= 0 then record.targetId = first end
end

function enemies.HandlePacket(e, allies, entities, now)
    if not on then return end
    local id = e.id
    if id == 0x00A or id == 0x00B then enemies.Clear() return end
    if (id ~= 0x00E and id ~= 0x028) or e.blocked then return end
    local data = e.data
    if type(data) ~= 'string' or allies == nil then return end
    if id == 0x00E then EntityUpdate(data, allies, entities, now) else Action(data, allies, entities, now) end
end

-- Whether a monster has left the fight: dead, gone a moment, or idle and unclaimed a few seconds
local function Lost(record, entities, now)
    local index = record.index
    local shown = entities:GetServerId(index) == record.id
        and bit.band(entities:GetRenderFlags0(index) or 0, SPAWNED) ~= 0
    if not shown then
        record.missingSince = record.missingSince or now
        return now - record.missingSince >= MISSING
    end
    record.missingSince = nil
    if Dead(entities, index) then return true end
    record.hpp = entities:GetHPPercent(index)
    record.claim = entities:GetClaimStatus(index) or 0
    if record.claim == 0 and entities:GetStatus(index) ~= ENGAGED then
        record.idleSince = record.idleSince or now
        return now - record.idleSince >= IDLE
    end
    record.idleSince = nil
    return false
end

function enemies.Update(entities, now)
    if not on then return end
    local i = 1
    while i <= count do
        if Lost(list[i], entities, now) then DropAt(i) else i = i + 1 end
    end
end

function enemies.List()
    return list, count
end

return enemies
