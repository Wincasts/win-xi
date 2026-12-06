-- enemylist: the Enemy List, the monsters fighting you or your party (enemies.lua), each a line in a
-- window like the party's: the lines are the target window's (frames.Draw, kind 'target'), so the name,
-- the HP bar and its percentage under it, the distance where a party member's TP goes, no cursor
-- and no target's colour on the one targeted (0.14.1), the cast taking the line over as a member's does, and the debuffs seen
-- to land on it beside the window as a target's icons are, on the side Debuff Side says. With One-Line
-- Rows each is one row: the name, the bar, the percentage and the distance side by side. Bar Height
-- and Name Size make the bars and the words smaller or larger, the rows following (frames' Compact).
-- Show Aggro puts a mark before each name for who the enemy last acted on (Aggro below).
--
--     enemylist.Draw(saved, organizing)   the window, while anything is listed or it is fading out;
--                                         five made-up enemies while organizing
--     enemylist.Wanted(saved, organizing) whether there is anything to draw (else skip Draw)
--
-- Each line is kept with its enemy, and turned to words only where something changes: the name with
-- who it is on (" > Name"), the percentage, the distance to a tenth. Only the listed enemies are read.
-- With Click To Target (and Lock Windows off), clicking a line targets that enemy: /target and its id.
local imgui = require('imgui')
local options = require('options')
local frames = require('frames')
local windows = require('windows')
local enemies = require('enemies')
local casts = require('casts')
local debuffs = require('debuffs')
local roster = require('roster')
local namecolors = require('namecolors')
local target = require('target')

local enemylist = { }

local window = windows.List.enemies
local lines = { }       -- the lines drawn this frame, filled again each frame
local who = { }         -- the enemy asked about, as namecolors.For and target.Letter take an entity
local style = nil
local drawing = { saved = nil, sample = false }
local position = { 0, 0 }

-- The made-up enemies while organizing: one casting, one on someone
local sampleStatuses = { 4, 13, 134 } -- Paralyze, Slow and Dia, as the target's sample
local sampleCast = { kind = 'spell', name = 'Firaga III', progress = 0.6, timer = '~1.2s' }
-- (and with Show Aggro, each of its three marks: on you, on one of yours, on no one yet)
local samples = {
    { name = 'Sample Enemy', tail = ' > Tester', hpp = 64, hpText = '64%', sampleAggro = 'you' },
    { name = 'Goblin Smithy', hpp = 100, hpText = '100%', sampleAggro = 'other' },
    { name = 'Orcish Grunt', hpp = 38, hpText = '38%', cast = sampleCast, sampleAggro = 'other' },
    { name = 'Bat Trio', tail = ' > Member', hpp = 82, hpText = '82%', sampleAggro = 'ally' },
    { name = 'Tiger', hpp = 12, hpText = '12%', sampleAggro = 'other' },
}
for index, line in ipairs(samples) do
    line.serverId, line.isInZone, line.plainHp, line.tp, line.tpText = -(5000 + index), true, true, 0, ('%.1fm'):format(4 + index * 2.3)
    -- the state each is in, for the colour over its head (one not yet claimed, one another's:
    -- FillSample asks namecolors each frame, winplates' Colour Overrides and all), and each its spawn letter
    line.sampleState = index == 2 and 'unclaimed' or (index == 5 and 'claimedOther' or 'claimedParty')
    line.letter = string.char(64 + index)
end

-- A record's line, kept with it: made once, its words made again only where they change
local function Line(record)
    local line = record.line
    if line == nil then
        line = { isInZone = true, plainHp = true }
        record.line, record.statuses = line, { }
    end
    if line.forId ~= record.id then
        -- a record used again for another enemy: nothing of the last one kept
        line.forId, line.serverId, line.statusServerId = record.id, -(record.id + 0x40000000), record.id
        line.hpp, line.baseName, line.onId, line.onName, line.tenths, line.name = nil, nil, nil, nil, nil, nil
        line.tail, line.letter, line.letterOf = nil, nil, nil
    end
    return line
end

-- The name of whoever a server id is, where they are an ally in sight or a monster here, or nil
local function NameOf(id, allies, entities)
    local index = allies[id]
    if index == nil then index = enemies.IndexOf(id, entities) end
    if index == nil or index == 0 or entities:GetServerId(index) ~= id then return nil end
    local name = entities:GetName(index)
    return type(name) == 'string' and name ~= '' and name or nil
end

local function Words(record, line, showTarget, allies, entities)
    local onId = showTarget and record.targetId or 0
    if onId ~= line.onId then
        line.onId = onId
        line.onName = onId ~= 0 and NameOf(onId, allies, entities) or nil
        line.baseName = nil
    end
    if line.baseName ~= record.name then
        -- the name, then (after its letter) who it is on: frames' tail
        line.baseName = record.name
        line.name = record.name
        line.tail = line.onName and (' > ' .. line.onName) or nil
    end
end

-- Show Aggro: who the enemy last acted on (record.targetId, from its actions; the server sends no
-- enmity and no monster's battle target), as frames' aggro marks: you, one of yours (allies: your
-- party, alliance and their pets), or anyone else, no one yet included
local function Aggro(targetId, me, allies)
    if targetId == 0 then return 'other' end
    if targetId == me then return 'you' end
    return allies[targetId] ~= nil and 'ally' or 'other'
end
enemylist.Aggro = Aggro

local function Fill(saved, now)
    local settings = saved.enemies
    local list, count = enemies.List()
    local shown = math.min(count, settings.maxRows[1])
    local entities = AshitaCore:GetMemoryManager():GetEntity()
    local allies = roster.Allies(now)
    local showTarget, showCasts = settings.showTarget[1], settings.showCasts[1]
    local showAggro = settings.showAggro[1]
    local party = showAggro and AshitaCore:GetMemoryManager():GetParty() or nil
    local me = party and party:GetMemberServerId(0) or 0
    local showDebuffs, showDistance = settings.showDebuffs[1] and saved.style.showStatuses[1], settings.showDistance[1]
    if showCasts then casts.Begin(now) end
    namecolors.BeginFrame()
    for i = 1, shown do
        local record = list[i]
        local line = Line(record)
        Words(record, line, showTarget, allies, entities)
        if line.hpp ~= record.hpp then
            line.hpp = record.hpp
            line.hpText = ('%d%%'):format(record.hpp)
        end
        if showDistance then
            local tenths = math.floor(math.sqrt(entities:GetDistance(record.index) or 0) * 10 + 0.5)
            if line.tenths ~= tenths then
                line.tenths = tenths
                line.tpText = ('%.1fm'):format(tenths / 10)
            end
            line.tp = 0
        else
            line.tp = nil
        end
        -- no cursor, and no target's colour: a name keeps its nameplate's colour whoever is targeted
        line.aggro = showAggro and Aggro(record.targetId or 0, me, allies) or nil
        -- the colour the name has over the monster's head, as the target windows write it (namecolors:
        -- winplates' Colour Overrides while it is loaded, the game's where it gives one, call for help,
        -- the claim's); by the claim alone where nothing is known of the entity
        who.SpawnFlags, who.Status = entities:GetSpawnFlags(record.index), entities:GetStatus(record.index)
        who.ServerId, who.HPPercent, who.Name = record.id, record.hpp, record.name
        local claim = record.claim or 0
        line.nameColor = namecolors.For(who, record.index)
            or (claim == 0 and namecolors.Colors.unclaimed
            or (allies[claim] and namecolors.Colors.claimedParty or namecolors.Colors.claimedOther))
        -- its spawn letter, always, after its name (the target window's, the same on every screen)
        if line.letterOf ~= record.name then
            line.letterOf = record.name
            line.letter = target.Letter(who, record.index)
        end
        line.cast = showCasts and casts.Of(record.id, record.index, now, record.hpp == 0) or nil
        line.statusIds = showDebuffs and debuffs.Ids(record.id, record.statuses) or nil
        lines[i] = line
    end
    for i = #lines, shown + 1, -1 do lines[i] = nil end
end

local function FillSample(saved)
    local settings = saved.enemies
    local shown = math.min(#samples, settings.maxRows[1])
    namecolors.BeginFrame()
    for i = 1, shown do
        local line = samples[i]
        line.nameColor = namecolors.Sample('enemyNames', line.sampleState)
        line.statusIds = settings.showDebuffs[1] and saved.style.showStatuses[1] and sampleStatuses or nil
        line.tp = settings.showDistance[1] and 0 or nil
        line.aggro = settings.showAggro[1] and line.sampleAggro or nil
        lines[i] = line
    end
    for i = #lines, shown + 1, -1 do lines[i] = nil end
end

-- The line under the mouse, clicked: that enemy targeted
local function Clicked(saved)
    if drawing.sample or saved.clickThrough[1] or not saved.enemies.clickTarget[1] then return end
    if not imgui.IsMouseClicked(0) or not imgui.IsWindowHovered() then return end
    local x, y = imgui.GetMousePos()
    local left, top, step, width, count = frames.Lines()
    if x < left or x >= left + width or y < top or step <= 0 then return end
    local row = math.floor((y - top) / step) + 1
    if row > count then return end
    local list = enemies.List()
    local record = list[row]
    if record == nil or lines[row] ~= record.line then return end
    AshitaCore:GetChatManager():QueueCommand(-1, '/target ' .. record.id)
end

local function DrawContent()
    local saved = drawing.saved
    local settings = saved.enemies
    style = options.Style(saved)
    style.scale = style.scale * (tonumber(settings.scale[1]) or 100) / 100
    style.showTp = settings.showDistance[1]
    style.showMp = false
    style.trimLast = true
    -- One-Line Rows: name, bar and percentage side by side (frames' oneLine)
    style.oneLine = settings.oneLine[1]
    -- Bar Height and Name Size: the rows' HP bars and words, the rows only as tall as they need
    -- (frames' Compact; the names' and figures' sizes on top of the Style tab's)
    style.barHeight, style.textHeight = settings.barHeight[1], settings.nameSize[1]
    -- Debuff Side: the list's own side for its icons, or Status Growth's, set each frame (the style is
    -- made afresh by options.Style for every window, so the party's and the targets' keep theirs)
    local side = settings.debuffSide
    if side ~= 'party' then style.buffDirection = side end
    -- at first, at the right of the screen, a third of the way down
    local pos = settings.pos
    if pos[1] == -1 and pos[2] == -1 then
        local display = imgui.GetIO().DisplaySize
        local width = frames.FullSize(1, 'target', style)
        pos[1] = math.floor((display.x or display[1]) - width - 40)
        pos[2] = math.floor((display.y or display[2]) * 0.3)
        imgui.SetWindowPos(window.name, pos)
    end
    frames.Draw(lines, 'target', roster.StatusTexture, style)
    Clicked(saved)
end

local shownLast = false

function enemylist.Wanted(saved, organizing)
    if organizing then return true end
    local _, count = enemies.List()
    return count > 0 or shownLast
end

function enemylist.Draw(saved, organizing)
    drawing.saved, drawing.sample = saved, organizing
    local _, count = enemies.List()
    local wanted = organizing or count > 0
    if organizing then
        FillSample(saved)
    elseif count > 0 then
        Fill(saved, os.clock())
    elseif not (shownLast and #lines > 0 and lines[1] ~= samples[1] and windows.Lingers(window)) then
        -- nothing listed and nothing fading: the last lines are let go
        shownLast = false
        for i = #lines, 1, -1 do lines[i] = nil end
        return
    end
    shownLast = true
    windows.Draw(window, DrawContent, wanted)
end

return enemylist
