-- casts: a member's spell while they cast it, from winxi.castbar's watch on the action packets, for
-- Show Cast Bars. A line given one has its cast in place of its HP bar and name (frames: cast). The
-- Enemy List's Show Enemy Casts asks it too (casts.Enemies, casts.Of): winxi.castbar is switched on for
-- either, always with both wishes together, so neither switches it off under the other.
local castbar = require('winxi.castbar')

local casts = { }

local wanted = false
local enemiesWanted = false -- Show Enemy Casts, with the Enemy List on

-- Whether the Enemy List wants casts: told before the packets and the frames that use it
function casts.Enemies(on)
    enemiesWanted = on and true or false
end
local who = { ServerId = 0, EntityIndex = 0 } -- the member asked about, as winxi.castbar takes one
-- A cast is kept by the caster's server ID, which is never another's, and roster has already checked
-- their entity (member.entity): winxi.castbar is not to read it again, nor drop a cast for a member
-- too far away to have one
local entities = { GetServerId = function() return who.ServerId end }

-- Every inbound packet, whether the windows are drawn or not: a cast begun while they were hidden ends
-- as it should
function casts.HandlePacket(e, on)
    wanted = on and true or false
    if e.id ~= 0x00A then castbar.Configure(wanted or enemiesWanted, false) end
    castbar.HandlePacket(e)
end

-- A made-up line casting (sampleCast) while the windows are arranged, to see how a cast looks
local sample = { kind = 'spell', name = 'Cure IV', progress = 0, timer = '' }
local sampleTenth = nil

local function Sample(now)
    local elapsed = now % 3
    local tenth = math.floor((3 - elapsed) * 10 + 0.5)
    if tenth ~= sampleTenth then sampleTenth, sample.timer = tenth, ('~%.1fs'):format(tenth / 10) end
    sample.progress = elapsed / 3
    return sample
end

-- Gives each line in the area the cast it is in the middle of, or none. sampled, while the windows are
-- arranged: a list with nobody casting, its places all taken by real members, has the made-up cast on
-- its last member in the area, so that a cast is always there to be seen
function casts.Mark(members, on, now, sampled)
    wanted = on and true or false
    castbar.Begin(wanted or enemiesWanted, false, now)
    local any, last = false, nil
    for _, member in ipairs(members) do
        local cast = nil
        if wanted and member.sampleCast then
            cast = Sample(now)
        elseif wanted and member.isInZone and member.targetIndex and (member.serverId or 0) > 0 then
            who.ServerId, who.EntityIndex = member.serverId, member.targetIndex
            cast = castbar.Of(who, entities, now, (member.hpp or 0) == 0)
        end
        member.cast = cast
        if cast then any = true end
        if member.isInZone then last = member end
    end
    if sampled and wanted and not any and last then last.cast = Sample(now) end
    return members
end

-- An enemy's cast, by its server id and entity index (checked to be its), for the Enemy List; Begin
-- once a frame first
local enemy = { ServerId = 0, EntityIndex = 0 }
function casts.Begin(now)
    castbar.Begin(wanted or enemiesWanted, false, now)
end
function casts.Of(serverId, index, now, dead)
    if not enemiesWanted then return nil end
    enemy.ServerId, enemy.EntityIndex = serverId, index
    return castbar.Of(enemy, AshitaCore:GetMemoryManager():GetEntity(), now, dead)
end

return casts
