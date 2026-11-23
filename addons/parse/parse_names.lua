-- Display names for ability keys ('<category>:<packet category>:<ability id>', parse_core), worked out
-- through resolver functions passed in, so this stays pure and testable. parse_names_live.lua makes the
-- real resolvers from Ashita's resource manager.
--
-- resolvers (each optional; returns a name, or nil where it has none):
--   spell(id)        a spell, by the packet's id (packet category 4)
--   weaponskill(id)  a weapon skill, by the packet's id, 1-256 (categories 3 and 11 below 257)
--   mobskill(index)  a monster's TP move, by its index in the game's monster abilities: the packet's id
--                    less 256 (categories 3 and 11 from 257 up, as windamage and mobcast read them)
--   ability(id)      a job ability, by the server's id (categories 6, 14, 15); the game's list has it 512 on
--   petability(id)   a pet's ability (category 13), the same numbering as ability(); ability() where absent
-- A name that cannot be resolved falls back to the kind and the id ('Spell 144').
local core = require('parse_core')
local M = {}
-- Categories named plainly, whatever the action
M.Plain = { melee = 'Melee', ranged = 'Ranged Attack', counter = 'Counter', spikes = 'Spikes',
    retaliation = 'Retaliation', additional = 'Additional Effect' }
-- Each category's own label, for a column or a filter
M.CategoryLabels = { melee = 'Melee', ranged = 'Ranged', ws = 'Weapon Skill', spell = 'Spell', burst = 'Magic Burst',
    ability = 'Ability', pet_ability = 'Pet Ability', mob_skill = 'TP Move', skillchain = 'Skillchain',
    additional = 'Additional Effect', counter = 'Counter', spikes = 'Spikes', retaliation = 'Retaliation',
    ws_count = 'WS Count', ws_hits = 'WS Hits (TP)', ws_unknown = 'WS Unknown (TP)', magic_accuracy = 'Magic Accuracy' }
local function call(resolver, id)
    if type(resolver) ~= 'function' or id == nil then return nil end
    local ok, name = pcall(resolver, id)
    if ok and type(name) == 'string' and name ~= '' then return name end
    return nil
end
-- The action's own name, by its packet category and id: name (or nil), and the fallback
function M.Action(packet, id, resolvers)
    resolvers = resolvers or {}
    if packet == 4 then return call(resolvers.spell, id), ('Spell %s'):format(tostring(id)) end
    if packet == 3 or packet == 11 then
        if id and id > 256 then return call(resolvers.mobskill, id - 256), ('TP Move %s'):format(tostring(id)) end
        return call(resolvers.weaponskill, id), ('Weapon Skill %s'):format(tostring(id))
    end
    if packet == 13 then
        return call(resolvers.petability, id) or call(resolvers.ability, id), ('Pet Ability %s'):format(tostring(id))
    end
    if packet == 6 or packet == 14 or packet == 15 then return call(resolvers.ability, id), ('Ability %s'):format(tostring(id)) end
    return nil, ('Action %s:%s'):format(tostring(packet), tostring(id))
end
-- An ability key's label: plain categories by their name, a skillchain as 'Skillchain (closing action)',
-- the rest by the action's name, or the fallback
function M.Label(key, resolvers)
    local category, packet, id = core.AbilityParts(key)
    local plain = M.Plain[category]
    if plain then return plain end
    local name, fallback = M.Action(packet, id, resolvers)
    if category == 'skillchain' then return ('Skillchain (%s)'):format(name or fallback) end
    return name or fallback
end
-- A labeller that keeps each key's label once worked out (for a window drawing every frame)
function M.Cache(resolvers)
    local known = {}
    return function(key)
        local label = known[key]
        if not label then label = M.Label(key, resolvers); known[key] = label end
        return label
    end
end
return M
