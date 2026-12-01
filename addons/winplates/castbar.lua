-- name's cast bars: winxi.castbar's observed casts, switched on by Show Cast Bar (while names are
-- drawn) and Show Weaponskills, kept a moment as they end with Interrupted And Completed (winxi's
-- Endings). Everything else is winxi.castbar's own.
--
--   castbar.Words(entry, name, entities, withTarget)   what is written for the cast: Interrupted, or
--                         its action's name, with its target's after it under Show Cast Target
--                         ("Bomb Toss > Tester"); made once a cast, never every frame
local bit = require('bit');
local casts = require('winxi.castbar');
local castbar = setmetatable({}, { __index = casts });
castbar.Interrupted = 'Interrupted';
castbar.Arrow = ' > '; -- the names' letters are read a byte at a time: no arrow of Unicode's would draw
local function wanted(options)
    return options.showCastBar and options.showCastBar[1] and (not options.drawNames or options.drawNames[1]) or false,
        options.castBarWeaponskills and options.castBarWeaponskills[1] or false;
end
local function endings(options)
    casts.Endings(options.castBarEndings ~= nil and options.castBarEndings[1] == true);
end
function castbar.Configure(options) endings(options); return casts.Configure(wanted(options)); end
function castbar.Begin(options, now)
    local on, withSkills = wanted(options);
    endings(options);
    casts.Begin(on, withSkills, now);
end
function castbar.HandlePacket(e, options)
    if e.id ~= 0x00A then castbar.Configure(options); end
    casts.HandlePacket(e);
end

-- The entity a server ID is now: an NPC's, a monster's or a pet's by the index in its ID, else a
-- player's, looked for among the players' indices. Asked once a cast, never every frame.
local function indexOf(entities, id)
    if id >= 0x01000000 then
        -- one the server made as it went (a pet, a summoned monster) is 0x100 under the low bits of its ID,
        -- which run past the end of the entity list (0x900 long): never asked for out there
        local index = bit.band(id, 0xFFF);
        if index < 0x900 and entities:GetServerId(index) == id then return index; end
        index = index - 0x100;
        if index >= 0x700 and index <= 0x8FF and entities:GetServerId(index) == id then return index; end
        return nil;
    end
    for index = 0x400, 0x6FF do
        if entities:GetServerId(index) == id then return index; end
    end
    return nil;
end

-- The target's name, once for each cast: nil where it is the caster, unknown or not in sight
local function targetName(entry, name, entities)
    local id = entry.target;
    -- the manager itself, not the frame's answers kept for each name drawn (custom.lua's askedOnce)
    entities = entities and entities.real or entities;
    if id == nil or id == name.ServerId or entities == nil or entities.GetServerId == nil or entities.GetName == nil then return nil; end
    local ok, index = pcall(indexOf, entities, id);
    if not ok or index == nil then return nil; end
    local named, found = pcall(entities.GetName, entities, index);
    if not named or type(found) ~= 'string' then return nil; end
    found = found:gsub('[^\32-\126]', '');
    return found ~= '' and found or nil;
end

local previewWords = {}; -- the preview's few samples, with a target, each made once
function castbar.Words(entry, name, entities, withTarget)
    if entry.ended == 'interrupted' then return castbar.Interrupted; end
    if not withTarget then return entry.name; end
    if entry.preview then
        local words = previewWords[entry.name];
        if words == nil then
            words = entry.name .. castbar.Arrow .. 'Preview Target';
            previewWords[entry.name] = words;
        end
        return words;
    end
    if entry.words == nil then
        local target = targetName(entry, name, entities);
        entry.words = target and (entry.name .. castbar.Arrow .. target) or entry.name;
    end
    return entry.words;
end
return castbar;
