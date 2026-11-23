-- The real resolvers for parse_names, from Ashita's resource manager (not pure: needs AshitaCore). Each id
-- space as other addons here read action packets (windamage's actionName, mobcast's ActionName):
--   spells:          GetSpellById(id)
--   weapon skills:   GetAbilityById(id), 1-256
--   monster TP moves: GetString('monsters.abilities', index, 2), index = packet id - 256
--   job and pet abilities: GetAbilityById(id + 512)
-- Names come back with their terminator and anything after it, which is cut off.
local M = {}
local function clean(name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('[%z\1-\31].*', '')
    return name ~= '' and name or nil
end
local function ask(fn)
    local ok, name = pcall(fn)
    return ok and clean(name) or nil
end
-- resources: AshitaCore:GetResourceManager()
function M.Resolvers(resources)
    return {
        spell = function(id) return ask(function() return resources:GetSpellById(id).Name[1] end) end,
        weaponskill = function(id) return ask(function() return resources:GetAbilityById(id).Name[1] end) end,
        mobskill = function(index) return ask(function() return resources:GetString('monsters.abilities', index, 2) end) end,
        ability = function(id) return ask(function() return resources:GetAbilityById(id + 512).Name[1] end) end,
        petability = function(id) return ask(function() return resources:GetAbilityById(id + 512).Name[1] end) end,
    }
end
return M
