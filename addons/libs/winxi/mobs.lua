-- winxi.mobs: an area's monsters as the server has them, from winxi.gamedata's mobs and placeholders.
--
--     mobs.Zone(zone, subZone)        the area's tables, { Names = { [name] = monster },
--                                     Indices = { [index] = monster } }, or nil; a part of an area
--                                     (numbered 1000 to 1299, as mobdb has it) with tables of its own
--                                     has those
--     mobs.Find(tables, index, name)  one monster of them: by its index, and failing that by its name,
--                                     two of one name in an area being able to be of different levels
--     mobs.Placeholders(zone)         the area's notorious monsters and what each is drawn by lot from,
--                                     { [name] = { index, ... } }, or nil where the server lists none
--     mobs.Links(zone)                the area's monsters that take part in the server's link parties
--                                     (winxi 84), { ForceLink = true in a Dynamis area, Monsters =
--                                     { [index] = { FamilyId, Link, Sublink, LinkRadius, ForceLink,
--                                     Superlink, Group, NoLink, OneWay, Sight, Sound } } }, each field only
--                                     where it is not the default (false, 0, a LinkRadius of 10), or nil
--                                     where none. From winxi 96 with what the monsters' scripts set: a
--                                     superlink or sublink of onMobInitialize, or a battlefield's, is its
--                                     Superlink or Sublink (the parties are built with it); a superlink
--                                     onMobSpawn sets is Group, the one compared while it fights (0: none),
--                                     only where it differs from Superlink; NoLink and OneWay (it brings no
--                                     one) as its script leaves them
--
-- A monster is as mobdb has it: Name, Notorious, Aggro, Link, TrueSight, Family, Job, SubJob,
-- MinLevel, MaxLevel, Immunities, Respawn, the senses (Sight, Sound, Blood, Magic, JA, Scent), Drops,
-- Steal, Despoil, Spells and Modifiers. The game tells none of it; the tables are read when asked
-- for, which is once an area for those that keep them, and nothing is kept here.
local gamedata = require('winxi.gamedata');

local mobs = {};

function mobs.Zone(zone, subZone)
    local tables = nil;
    if (type(subZone) == 'number' and subZone >= 1000 and subZone <= 1299) then
        tables = gamedata.Read('mobs', subZone);
    end
    if (tables == nil and type(zone) == 'number' and zone > 0) then
        tables = gamedata.Read('mobs', zone);
    end
    return tables;
end

function mobs.Find(tables, index, name)
    if (tables == nil) then
        return nil;
    end
    return (tables.Indices ~= nil and index ~= nil and tables.Indices[index])
        or (tables.Names ~= nil and name ~= nil and tables.Names[name]) or nil;
end

function mobs.Placeholders(zone)
    if (type(zone) ~= 'number' or zone <= 0) then
        return nil;
    end
    return gamedata.Read('placeholders', zone);
end

function mobs.Links(zone)
    if (type(zone) ~= 'number' or zone <= 0) then
        return nil;
    end
    return gamedata.Read('links', zone);
end

return mobs;
