-- Link Warning: which monsters would join the fight if the player attacked their target, as the
-- server decides it, so far as the client can know it.
--
--   links.Begin(options, entities, target, ready)  once a frame, before the names: whether there is
--                            anything to warn of (Link Warning on, ready the sign's sheet loaded, and the
--                            player's target a living monster of the area's link parties). entities is
--                            the frame's entity manager (custom.lua's, whose real is the game's own),
--                            target the game's target manager
--   links.Of(index, entities)  whether the monster at this entity index gets the link sign this frame
--   links.Chain(index)       the monster it would link off and its hop, for one that would link off one
--                            that would itself link (Link Chains: 2 to CHAIN_HOPS), else 0, 0
--   links.Target()           the target's entity index this frame (0 while there is nothing to warn of)
--   links.AtAggro(parts, written, hasSign)  whether its line writes an aggro sign for the link sign to go
--                            beside (else the sign leads the name)
--   links.Party(index)       the number of the link party the monster at this index is in, or nil
--   links.Set(tables)        the area's links set given (winxi.mobs.Links' table), for the checks: kept
--                            until levels' tables are set again
--
-- The server's rule (Phoenix's live branch, read in .cache/endgame-guide/links/MECHANISMS.md):
--
-- Parties. As a zone loads, CZoneEntities::FindPartyForMob visits its monsters in index order. One
-- takes part if it is force-linked, has the link flag or has a sublink, and joins the party of the
-- first monster before it, already in a party, that matches: a superlink matches the same superlink;
-- else a force-linked one matches any other force-linked one, whatever its family; else the other has
-- the link flag and the same family, or both have the same sublink. Failing that it starts a party of
-- its own. Parties are chains (A with B by family and B with C by sublink puts C with A), so they are
-- built here the same way, once an area, and not tested pair by pair. Every monster of a Dynamis area
-- is force-linked, as is a battlefield monster and one with a superlink (the zone data's or its script's).
--
-- The link check. While a monster fights, every idle member of its party (alive, not fighting, not
-- a pet) joins it when CMobEntity::CanLink says so: one that has the fighting monster's superlink joins
-- at once, from any distance, whatever it faces or sees; else one that detects by sight and not by
-- hearing must face the fighting monster; it must be within its link radius (10 unless the zone data
-- says) of it; it must not have the no-link mod; and it must see it (line of sight, which the client
-- cannot know: the sign is a suspicion, and may show through a wall). A member of the fighting
-- monster's own family is skipped when the fighting monster has neither the link flag nor force-linking
-- (CMobController::TryLink), and a fighting monster with the one-way mod brings no one.
--
-- Scripted groups (winxi 96's links set): the superlinks and sublinks a monster's script sets as the
-- zone loads (onMobInitialize: Fomor parties, the sea's Jailers and Ix'aerns with their pets) are its
-- Superlink and Sublink, and make the parties as the zone data's do; one its onMobSpawn sets after the
-- parties are built (Riverne's dobsonflies and goblins) is its Group, the superlink the check compares
-- while it fights, in the party it already has; a battlefield's groups are its monsters' Superlink, as
-- the battlefield builds their parties again with them (one made-up number for each set of monsters
-- that superlink together in an arena). So a superlinked group shows the sign on every member the
-- client has, wherever it stands, the moment one of them is the target. NoLink and OneWay from the
-- scripts too. Not here: what only the running server decides (the assist mob mod, superlinks set while
-- fighting, the sleep_at_night mixin's no-link by the hour, monsters a script spawns), and members out
-- of the client's sight, which it has no entity for.
--
-- Cost: the parties are built once an area (sorting the area's indices once); each frame Begin reads
-- the target; each name is a few table reads and some arithmetic, and only while there is a monster
-- target. With Link Chains, Begin reads where the frame before's direct linkers and near party members
-- are (CHAIN_MOST of each at most) and tries each pair once a hop. Nothing is made a frame.
local levels = require('levels');
local mobs = require('winxi.mobs');
local rules = require('block_rules');

local links = {};

local LINK_RADIUS = 10;   -- the link_radius mob mod's default (src/map/utils/mobutils.cpp)
-- CanLink's facing(loc.p, *pos, 64): in LandSandBoat's src/common/utils.cpp, abs(int8(worldAngle(M, T)
-- - M.rotation)) < 64 / 2, on a turn of 256 steps. The fighting monster within 45 degrees either side
-- of where the member faces, and not at 45 itself. (The server clone lacks src/common.)
local FACING_HALF_ARC = math.pi / 4;
local FACING_COS = math.cos(FACING_HALF_ARC);
local SPAWNED = 0x200;    -- GetRenderFlags0: the client is showing this entity
local IDLE = 0;           -- GetStatus: standing about; 1 is fighting, 2 and 3 dead

local area = {
    stamp = nil,      -- levels' stamp of the tables these are of
    generation = 0,   -- one more each time the tables are set
    monsters = nil,   -- index -> what the links set says of it
    forced = false,   -- a Dynamis area: every monster force-linked
    party = nil,      -- index -> party number, built when first asked for
};
-- this frame's target, read by Begin
local now = { active = false, index = 0, party = nil, family = nil, links = false, superlink = 0, pet = 0, x = 0, y = 0, z = 0 };

require('winxi.gamedata').OnChange(function () area.stamp = nil; end);

-- force-linked as the zone loads, for the parties (CMobEntity::ShouldForceLink then)
local function forced(monster)
    return area.forced or monster.ForceLink == true or (monster.Superlink or 0) ~= 0;
end

-- the superlink the link check compares while it fights: what its spawn set, else what it had as the
-- parties were built
local function superlinkNow(monster)
    local group = monster.Group;
    if (group ~= nil) then return group; end
    return monster.Superlink or 0;
end

-- whether it brings its own family as it fights (TryLink's skip): the link flag, or force-linked then
-- (ForceLink is a battlefield's monster or one superlinked as the zone loads; a spawn that clears that
-- superlink leaves it not)
local function linksNow(monster)
    if (monster.Link == true or area.forced or superlinkNow(monster) ~= 0) then return true; end
    return monster.ForceLink == true and not (monster.Group == 0 and (monster.Superlink or 0) ~= 0);
end

-- The parties, as FindPartyForMob builds them. A monster joins the first earlier member that matches;
-- the earlier members are kept by what they can be matched by, the first of each, so it is one pass.
local function build()
    local party = {};
    area.party = party;
    local monsters = area.monsters;
    if (monsters == nil) then
        return party;
    end
    local order = {};
    for index in pairs(monsters) do
        if (type(index) == 'number') then order[#order + 1] = index; end
    end
    table.sort(order);
    local byFamily, bySublink, bySuperlink, firstForced = {}, {}, {}, nil;
    local count = 0;
    for k = 1, #order do
        local index = order[k];
        local monster = monsters[index];
        local sublink, superlink = monster.Sublink or 0, monster.Superlink or 0;
        local force = forced(monster);
        if (force or monster.Link or sublink ~= 0) then
            local first;
            if (superlink ~= 0) then
                first = bySuperlink[superlink];
            elseif (force) then
                first = firstForced;
            else
                -- the other's link flag and the same family (its own flag is not asked), or the same sublink
                local family = byFamily[monster.FamilyId];
                local shared = sublink ~= 0 and bySublink[sublink] or nil;
                first = (family ~= nil and shared ~= nil) and math.min(family, shared) or family or shared;
            end
            local joined = first ~= nil and party[first] or nil;
            if (joined == nil) then
                count = count + 1;
                joined = count;
            end
            party[index] = joined;
            if (monster.Link and byFamily[monster.FamilyId] == nil) then byFamily[monster.FamilyId] = index; end
            if (sublink ~= 0 and bySublink[sublink] == nil) then bySublink[sublink] = index; end
            if (superlink ~= 0 and bySuperlink[superlink] == nil) then bySuperlink[superlink] = index; end
            if (force and firstForced == nil) then firstForced = index; end
        end
    end
    return party;
end

-- The area's set, read again whenever levels' tables are set (a new area)
local function current()
    local zone, stamp = levels.Area();
    if (stamp ~= area.stamp) then
        local tables = mobs.Links(zone);
        area.stamp, area.generation = stamp, area.generation + 1;
        area.monsters = tables ~= nil and tables.Monsters or nil;
        area.forced = tables ~= nil and tables.ForceLink == true or false;
        area.party = nil;
    end
    return area.monsters;
end

function links.Set(tables)
    local _, stamp = levels.Area();
    area.stamp, area.generation = stamp, area.generation + 1;
    area.monsters = tables ~= nil and tables.Monsters or nil;
    area.forced = tables ~= nil and tables.ForceLink == true or false;
    area.party = nil;
end

function links.Party(index)
    if (current() == nil) then
        return nil;
    end
    return (area.party or build())[index];
end

-- Whether the monster at this index (its links-set row, where it stands, its heading or nil to read it
-- when needed) would join a fight of the
-- monster at from*: its family, whether it brings its own (linksNow) and its superlink. Its party and
-- that it is idle are asked by the caller. CMobController::TryLink's skip, then CMobEntity::CanLink.
local function joins(monster, index, real, x, y, z, heading, fromX, fromY, fromZ, fromFamily, fromLinks, fromSuperlink)
    if (monster.FamilyId == fromFamily and not fromLinks) then
        return false;
    end
    -- the fighting monster's superlink: at once, from anywhere
    if (fromSuperlink ~= 0 and superlinkNow(monster) == fromSuperlink) then
        return true;
    end
    if (monster.NoLink) then
        return false;
    end
    local dx, dy, dz = fromX - x, fromY - y, fromZ - z;
    local radius = monster.LinkRadius or LINK_RADIUS;
    if (dx * dx + dy * dy + dz * dz > radius * radius) then
        return false;
    end
    if (monster.Sight and not monster.Sound) then
        -- The way an entity faces: heading h, in radians, is the direction (cos h, -sin h) on the ground
        -- (X east, Y north, as atlas's markers draw it: maps.ToMap turns -Y down the map, and the
        -- arrow points along (cos h, sin h) there). Facing is the angle to the fighting one, on the ground.
        heading = heading or real:GetHeading(index);
        local across = math.sqrt(dx * dx + dy * dy);
        if (type(heading) ~= 'number') then
            return false;
        end
        if (across > 0 and math.cos(heading) * dx - math.sin(heading) * dy <= across * FACING_COS) then
            return false;
        end
    end
    return true;
end

-- Idle: alive, not fighting, claimed by no one (IsRoaming, as near as the client sees it)
local function idle(entities, index)
    local hp = entities:GetHPPercent(index);
    if (type(hp) ~= 'number' or hp <= 0 or entities:GetStatus(index) ~= IDLE) then
        return false;
    end
    local claim = entities.GetClaimStatus ~= nil and entities:GetClaimStatus(index) or 0;
    return claim == 0;
end

-- Chains: a monster that would link off one that would itself link, as if that one were fighting (the
-- same check, from where it stands: its party, its range, facing it, its own family and superlink), to
-- CHAIN_HOPS from the target. The names loop asks Of for each monster's name; what it finds (the direct
-- linkers, and the idle members of the target's party that are not) is kept, and the next frame's Begin
-- follows the chains from them, so a chain is a frame late. Each chained monster is kept with the
-- nearest hop it links off, and of those the nearest monster. The lists are dropped when the target or
-- the area changes. At most CHAIN_MOST of each kind a frame.
local CHAIN_HOPS = 3;     -- the target's direct linkers are the first hop
local CHAIN_MOST = 32;
local chain = {
    on = false,                       -- Link Lines and Link Chains on, as Begin found them
    generation = 0,                   -- the area's tables the lists below were found in
    direct = {}, directCount = 0,     -- this frame's direct linkers, as Of finds them
    near = {}, nearCount = 0,         -- this frame's idle party members that are not
    lastDirect = {}, lastDirectCount = 0, lastNear = {}, lastNearCount = 0, -- the frame before's
    -- the monsters chains are followed through, this frame: index, place, hop (0 not reached) and parent
    index = {}, x = {}, y = {}, z = {}, h = {}, hop = {}, from = {}, count = 0,
    parent = {}, hops = {},           -- index -> the monster it links off and its hop, for links.Chain
    set = {}, setCount = 0,           -- the indices parent and hops have this frame, to clear them
};

local function dropChains()
    for k = 1, chain.setCount do
        local index = chain.set[k];
        chain.parent[index], chain.hops[index] = nil, nil;
    end
    chain.setCount = 0;
end

-- one monster to follow chains through: false where it cannot be read
local function follow(real, index, hop)
    local x, y, z = real:GetLocalPositionX(index), real:GetLocalPositionY(index), real:GetLocalPositionZ(index);
    if (type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number') then
        return false;
    end
    -- the heading read once, for one that would have to face its parent
    local monster = area.monsters[index];
    local heading = false;
    if (hop == 0 and monster.Sight and not monster.Sound) then
        heading = real:GetHeading(index);
        if (type(heading) ~= 'number') then return false; end
    end
    local k = chain.count + 1;
    chain.count = k;
    chain.index[k], chain.x[k], chain.y[k], chain.z[k], chain.h[k], chain.hop[k], chain.from[k] = index, x, y, z, heading, hop, 0;
    return true;
end

-- the chains, from the frame before's lists, to CHAIN_HOPS
local function chains(entities)
    local real = entities.real or entities;
    local monsters, party = area.monsters, area.party;
    chain.count = 0;
    for k = 1, chain.lastDirectCount do
        local index = chain.lastDirect[k];
        local hp = entities:GetHPPercent(index);
        if (index ~= now.index and monsters[index] ~= nil and party[index] == now.party and type(hp) == 'number' and hp > 0) then
            follow(real, index, 1);
        end
    end
    local first = chain.count + 1;
    for k = 1, chain.lastNearCount do
        local index = chain.lastNear[k];
        if (index ~= now.index and index ~= now.pet and monsters[index] ~= nil and party[index] == now.party and idle(entities, index)) then
            follow(real, index, 0);
        end
    end
    local last = chain.count;
    for hop = 2, CHAIN_HOPS do
        local any = false;
        for c = first, last do
            if (chain.hop[c] == 0) then
                local index = chain.index[c];
                local monster = monsters[index];
                local x, y, z, heading = chain.x[c], chain.y[c], chain.z[c], chain.h[c] or nil;
                local best, bestDistance = 0, math.huge;
                for p = 1, last do
                    if (chain.hop[p] == hop - 1) then
                        local from = monsters[chain.index[p]];
                        if (not from.OneWay and joins(monster, index, real, x, y, z, heading, chain.x[p], chain.y[p], chain.z[p],
                                from.FamilyId, linksNow(from), superlinkNow(from))) then
                            local dx, dy, dz = chain.x[p] - x, chain.y[p] - y, chain.z[p] - z;
                            local distance = dx * dx + dy * dy + dz * dz;
                            if (distance < bestDistance) then best, bestDistance = p, distance; end
                        end
                    end
                end
                if (best ~= 0) then
                    chain.from[c] = best;
                    any = true;
                end
            end
        end
        -- this hop's are found before any is a parent: a monster links off the hop before its own
        for c = first, last do
            if (chain.hop[c] == 0 and chain.from[c] ~= 0) then
                chain.hop[c] = hop;
                local index = chain.index[c];
                chain.parent[index], chain.hops[index] = chain.index[chain.from[c]], hop;
                chain.setCount = chain.setCount + 1;
                chain.set[chain.setCount] = index;
            end
        end
        if (not any) then break; end
    end
end

-- this frame's lists become the frame before's, kept only for the same target in the same area
local function turnLists(keep)
    if (keep) then
        chain.direct, chain.lastDirect = chain.lastDirect, chain.direct;
        chain.near, chain.lastNear = chain.lastNear, chain.near;
        chain.lastDirectCount, chain.lastNearCount = chain.directCount, chain.nearCount;
    else
        chain.lastDirectCount, chain.lastNearCount = 0, 0;
    end
    chain.directCount, chain.nearCount = 0, 0;
end

function links.Begin(options, entities, target, ready)
    local wasTarget, wasGeneration = now.active and now.index or 0, chain.generation;
    now.active, now.index = false, 0;
    dropChains();
    local warning, lined, chained = options.linkWarning, options.linkLines, options.linkChains;
    chain.on = warning ~= nil and warning[1] == true and lined ~= nil and lined[1] == true and chained ~= nil and chained[1] == true;
    if (warning == nil or warning[1] ~= true or not ready or entities == nil or target == nil) then
        turnLists(false);
        return false;
    end
    -- the game holds its targets as a stack: with a sub target out, that is first and the target second
    local index = target:GetTargetIndex(0);
    if (target.GetIsSubTargetActive ~= nil and target:GetIsSubTargetActive() == 1) then
        index = target:GetTargetIndex(1);
    end
    if (index == nil or index == 0 or (target.GetIsActive ~= nil and target:GetIsActive(0) ~= 1)) then
        turnLists(false);
        return false;
    end
    local monsters = current();
    local monster = monsters ~= nil and monsters[index] or nil;
    local real = entities.real or entities;
    if (monster == nil or monster.OneWay or entities.GetHPPercent == nil or entities.GetStatus == nil
            or real.GetLocalPositionX == nil or real.GetHeading == nil) then
        turnLists(false);
        return false;
    end
    local party = (area.party or build())[index];
    local hp = entities:GetHPPercent(index);
    local flags = entities.GetRenderFlags0 ~= nil and entities:GetRenderFlags0(index) or SPAWNED;
    if (party == nil or type(hp) ~= 'number' or hp <= 0 or type(flags) ~= 'number' or bit.band(flags, SPAWNED) == 0) then
        turnLists(false);
        return false;
    end
    local x, y, z = real:GetLocalPositionX(index), real:GetLocalPositionY(index), real:GetLocalPositionZ(index);
    if (type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number') then
        turnLists(false);
        return false;
    end
    now.index, now.party, now.family = index, party, monster.FamilyId;
    now.links, now.superlink = linksNow(monster), superlinkNow(monster);
    -- its pet comes with it, as a pet and not by linking
    now.pet = real.GetPetTargetIndex ~= nil and real:GetPetTargetIndex(index) or 0;
    now.x, now.y, now.z = x, y, z;
    now.active = true;
    turnLists(chain.on and wasTarget == index and wasGeneration == area.generation);
    chain.generation = area.generation;
    if (chain.on and chain.lastDirectCount > 0) then
        chains(entities);
    end
    return true;
end

function links.Of(index, entities)
    if (not now.active or index == now.index or index == now.pet) then
        return false;
    end
    local monster = area.monsters[index];
    if (monster == nil or area.party[index] ~= now.party or not idle(entities, index)) then
        return false;
    end
    local real = entities.real or entities;
    local x, y, z = real:GetLocalPositionX(index), real:GetLocalPositionY(index), real:GetLocalPositionZ(index);
    if (type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number') then
        return false;
    end
    if (joins(monster, index, real, x, y, z, nil, now.x, now.y, now.z, now.family, now.links, now.superlink)) then
        if (chain.on and chain.directCount < CHAIN_MOST) then
            chain.directCount = chain.directCount + 1;
            chain.direct[chain.directCount] = index;
        end
        return true;
    end
    if (chain.on and chain.nearCount < CHAIN_MOST) then
        chain.nearCount = chain.nearCount + 1;
        chain.near[chain.nearCount] = index;
    end
    return false;
end

-- The monster this one would link off and its hop (2 to CHAIN_HOPS), as this frame's Begin found the
-- chains; 0, 0 for one that is not chained (or is a direct linker: Of says so)
function links.Chain(index)
    local hop = chain.hops[index];
    if (hop == nil) then
        return 0, 0;
    end
    return chain.parent[index], hop;
end

function links.Target()
    return now.active and now.index or 0;
end

function links.AtAggro(parts, written, hasSign)
    if (not hasSign or not parts.aggro) then
        return false;
    end
    for index = 1, #parts do
        local part = parts[index];
        if (part.kind == 'aggro' and (not parts.rules or rules.Visible(part, written))) then
            return true;
        end
    end
    return false;
end

return links;
