--[[
* Addons - Copyright (c) 2021 Ashita Development Team
* Contact: https://www.ashitaxi.com/
* Contact: https://discord.gg/Ashita
*
* This file is part of Ashita.
*
* Ashita is free software: you can redistribute it and/or modify
* it under the terms of the GNU General Public License as published by
* the Free Software Foundation, either version 3 of the License, or
* (at your option) any later version.
*
* Ashita is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
* GNU General Public License for more details.
*
* You should have received a copy of the GNU General Public License
* along with Ashita.  If not, see <https://www.gnu.org/licenses/>.
--]]

addon.name      = 'cooldowns';
addon.author    = 'atom0s, Thorny, RZN, lin, win';
addon.version   = '2.13';
addon.desc      = 'Displays ability and spell recast times.';
addon.link      = 'https://ashitaxi.com/';

require('common')
local Settings = require('settings')
local Game = require('winxi.game')
local Imgui = require('imgui')

-- Window styling belongs to winxi. Skill-name and countdown urgency colors are configured here.
local Theme = require('winxi.theme')
local Window = require('winxi.window')
local Style = require('winxi.style')
local Outlined = require('winxi.text')
local PetRecasts = require('winxi.automaton.recasts')
-- fork: wxi's Organize, for every winxi addon at once: the window shown with sample data, to be dragged
local Organize = require('winxi.organize')
-- fork: the side a ticker grows from (winxi.anchor holds the middle or the right of its top edge still)
local Anchor = require('winxi.anchor')
-- fork: Transparent's soft black backdrop, as tcrossbar's fork has (backdrop.lua)
local Backdrop = require('backdrop')
local ElementColors = require('winxi.automaton.colors')
local ManeuverColors = {}
for i, element in ipairs({ 'fire', 'ice', 'wind', 'earth', 'thunder', 'water', 'light', 'dark' }) do
    ManeuverColors[element] = ElementColors[i]
end

---@class RecastSettings
---@field windowName string
---@field windowSize Vec2
---@field windowPos Vec2
---@field abilityNameColor table RGBA color for player ability names
---@field spellNameColor table RGBA color for player spell names

local DefaultColors = {
    abilityNameColor = { 1, 1, 1, 1 },
    spellNameColor = { 1, 1, 1, 1 },
    warningColor = { 1.00, 1.00, 0.00, 1.0 },
    criticalColor = { 0.95, 0.20, 0.20, 1.0 },
}

---@type RecastSettings
-- Ashita's settings loader calls :copy(true) on defaults for a fresh settings directory.
local Defaults = T{
    windowName = 'Cooldowns',
    legacySettingsChecked = false,
    windowSize = { -1, -1 },
    windowPos = { 100, 100 },
    transparent = false, -- fork: a widget (winxi.window's Widget kind): outlined words straight over the game
    backdropOpacity = 50, -- fork: with Transparent, how dark the soft backdrop's middle is, 0 to 100
    backdropSize = 130, -- fork: how far it reaches, percent of the window
    ticker = false, -- fork: the timers in a row across, each name with its time beside it
    tickerWidth = 0, -- fork: pixels a row of the ticker may take before the next begins; 0 for one row
    tickerGrow = 'Left', -- fork: the side of the ticker that stays put as it changes length: Left, Middle, Right
    listWidth = 0, -- fork: pixels wide the list (not the ticker) is, never less than its timers need; 0 to fit them
    abilityNameColor = { unpack(DefaultColors.abilityNameColor) },
    spellNameColor = { unpack(DefaultColors.spellNameColor) },
    showPlayerCooldowns = true,
    showPetCooldowns = true,
    sortByTime = false,
    sortDescending = false,
    warningSeconds = 20,
    criticalSeconds = 5,
    warningColor = { unpack(DefaultColors.warningColor) },
    criticalColor = { unpack(DefaultColors.criticalColor) },
    petAutomaton = { attachments = {} },
}

---@type RecastSettings
local Config = Settings.load(Defaults)

local function Threshold(value, fallback)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then return fallback end
    return math.max(0, math.min(2147483647, math.floor(number)))
end

local function MigrateSettings()
    -- Import the old character's settings once, without changing or deleting the source files.
    if not Config.legacySettingsChecked then
        if type(Settings.settings_path) == 'function' then
            local path = Settings.settings_path()
            for _, oldName in ipairs({ 'recast', 'imrecast' }) do
                local oldPath = path:gsub('\\cooldowns\\', '\\' .. oldName .. '\\')
                local loader = oldPath ~= path and loadfile(oldPath .. 'settings.lua')
                if loader then
                    local ok, old = pcall(loader)
                    if ok and type(old) == 'table' then
                        for _, key in ipairs({ 'windowSize', 'windowPos', 'abilityNameColor', 'spellNameColor',
                            'showPetCooldowns', 'petAutomaton' }) do
                            if old[key] ~= nil then Config[key] = old[key] end
                        end
                        break
                    end
                end
            end
        end
        Config.legacySettingsChecked = true
    end
    Config.windowName = 'Cooldowns'
    if type(Config.showPlayerCooldowns) ~= 'boolean' then Config.showPlayerCooldowns = true end
    if Config.showPetCooldowns == nil then Config.showPetCooldowns = true end
    if type(Config.sortByTime) ~= 'boolean' then Config.sortByTime = false end
    if type(Config.sortDescending) ~= 'boolean' then Config.sortDescending = false end
    if type(Config.ticker) ~= 'boolean' then Config.ticker = false end
    Config.backdropOpacity = math.min(100, Threshold(Config.backdropOpacity, 50))
    Config.backdropSize = math.max(50, math.min(300, Threshold(Config.backdropSize, 130)))
    Config.tickerWidth = Threshold(Config.tickerWidth, 0)
    Config.listWidth = Threshold(Config.listWidth, 0)
    if Config.tickerGrow ~= 'Middle' and Config.tickerGrow ~= 'Right' then Config.tickerGrow = 'Left' end
    Config.warningSeconds = Threshold(Config.warningSeconds, 20)
    Config.criticalSeconds = math.min(Threshold(Config.criticalSeconds, 5), Config.warningSeconds)
    if type(Config.petAutomaton) ~= 'table' then Config.petAutomaton = { attachments = {} } end
    for _, key in ipairs({ 'abilityNameColor', 'spellNameColor', 'warningColor', 'criticalColor' }) do
        if type(Config[key]) ~= 'table' then Config[key] = {} end
        for channel = 1, 4 do
            local value = tonumber(Config[key][channel])
            if not value or value ~= value or value == math.huge or value == -math.huge then
                value = DefaultColors[key][channel]
            end
            Config[key][channel] = math.max(0, math.min(1, value))
        end
    end
    -- Old local style overrides no longer apply; winxi owns the shared look.
    for _, key in ipairs({ 'useSharedTheme', 'theme', 'bgColor', 'borderColor', 'textColor', 'padding' }) do
        Config[key] = nil
    end
end

MigrateSettings()
Settings.save()

---@type integer
local SchJp = 0

-- The /cooldowns settings window: whether it is open
local ShowConfig = { false }
local ShowSamples = { false } -- preview only; never saved
-- fork: the sample while organizing, made once (the one-hour ability's name set for the job each frame)
local OrganizeTimers = { { name = 'Two-hour ability', timer = 7157 * 60, kind = 'ability' },
    { name = 'Maneuver (sample)', timer = 1800, kind = 'ability' },
    { name = 'Cure IV (sample)', timer = 720, kind = 'spell' } }
local OrganizePetTimers = nil -- PetRecasts.Samples(), the first time it is wanted
local NoTimers = {}
local ShowPlayerCooldowns = { Config.showPlayerCooldowns }
local ShowPetCooldowns = { Config.showPetCooldowns }
local SortByTime = { Config.sortByTime }
local WarningSeconds = { Config.warningSeconds }
local CriticalSeconds = { Config.criticalSeconds }

local TwoHours = {
    [ 1] = 'Mighty Strikes',
    [ 2] = 'Hundred Fists',
    [ 3] = 'Benediction',
    [ 4] = 'Manafont',
    [ 5] = 'Chainspell',
    [ 6] = 'Perfect Dodge',
    [ 7] = 'Invincible',
    [ 8] = 'Blood Weapon',
    [ 9] = 'Familiar',
    [10] = 'Soul Voice',
    [11] = 'Eagle Eye Shot',
    [12] = 'Meikyo Shisui',
    [13] = 'Mijin Gakure',
    [14] = 'Spirit Surge',
    [15] = 'Astral Flow',
    [16] = 'Azure Lore',
    [17] = 'Wild Card',
    [18] = 'Overdrive',
    [19] = 'Trance',
    [20] = 'Tabula Rasa',
    [21] = 'Bolster',
    [22] = 'Elemental Sforzo',
}
-- fork: each job's one-hour ability as the server has it (winxi.abilities: the job's ability on recast 0
-- at the lowest level), the table above where winxi's data is not installed
do
    local ok, abilities = pcall(require, 'winxi.abilities')
    local found = {}
    for _, id in ipairs(ok and abilities.Ids() or {}) do
        local record = abilities.Get(id)
        local data = record and record.Data
        if data and data.recastId == 0 and data.job and data.job > 0 then
            local best = found[data.job]
            if best == nil or data.level < best.level then
                found[data.job] = { level = data.level, name = record.Name:gsub('(%a)([%w\']*)', function(a, b) return a:upper() .. b end) }
            end
        end
    end
    if next(found) ~= nil then
        TwoHours = {}
        for job, entry in pairs(found) do TwoHours[job] = entry.name end
    end
end

-- Recast timers that several abilities share, and what to call them. The game's resources would give the
-- first ability on the timer, whichever was used: every puppetmaster maneuver showed as Fire Maneuver.
local SharedTimers = {
    [210] = 'Maneuver',
}

-- fork: the puppetmaster's own recasts that are about the automaton, by recast timer: with the pet's
-- cooldowns shown they are listed with them (and Overdrive, the one-hour ability, on a PUP main), your
-- own list shown or not
local PupTimers = {
    [205] = 'Activate',
    [208] = 'Deactivate',
}
local PupJob = 18

local PlayerTimers, PlayerCollectedAt, NextPlayerScan = {}, 0, 0
local ScannedSpells = nil -- whether the last scan read the spells too
local LastJob, LastSubJob, LastOwner
local AbilityNames, SpellNames, FallbackNames = {}, {}, nil
local ScanInterval = 0.1

local function ResetCollection()
    PlayerTimers, PlayerCollectedAt, NextPlayerScan, ScannedSpells = {}, 0, 0, nil
    AbilityNames, SpellNames, FallbackNames = {}, {}, nil
    LastJob, LastSubJob, LastOwner = nil, nil, nil
end

-- fork: Grow From. A ticker held by the middle or the right of its top edge (winxi.anchor's name for
-- each); Window Position is then that point. HeldBy is this frame's, nil for the top left corner, where
-- nothing is held; SetAnchor, that the point is to be taken from the settings and not from the window.
local Grows = { 'Left', 'Middle', 'Right' }
local GrowModes = { Middle = 'TopCenter', Right = 'TopRight' }
local GrowLabels = { Left = 'Left##cooldowns.grow', Middle = 'Middle##cooldowns.grow', Right = 'Right##cooldowns.grow' }
local HeldBy, SetAnchor = nil, true

---@param s RecastSettings?
local function UpdateSettings(s)
    if (s ~= nil) then
        Config = s
        MigrateSettings()
        ShowPlayerCooldowns[1] = Config.showPlayerCooldowns
        ShowPetCooldowns[1] = Config.showPetCooldowns
        SortByTime[1] = Config.sortByTime
        WarningSeconds[1], CriticalSeconds[1] = Config.warningSeconds, Config.criticalSeconds
        PetRecasts.Clear()
        ResetCollection()
        SetAnchor = true
    end

    Settings.save()
end

--[[
* Returns a formatted recast timestamp.
*
* @param {number} timer - The recast timestamp to format.
* @return {string} The formatted timestamp.
--]]
local function format_timestamp(timer)
    local t = math.floor(timer / 60)
    local h = math.floor(t / (60 * 60))
    local m = math.floor(t / 60 - h * 60)
    local s = math.floor(t - (m + h * 60) * 60)

    if h > 0 then
        return ('%ih %im %is'):fmt(h, m, s)
    elseif m > 0 then
        return ('%im %is'):fmt(m, s)
    else
        return ('%is'):fmt(s)
    end
end

--[[
* Returns an abilities name as a fallback if the ability is not known to the player.
*
* @param {number} id - The recast timer id of the ability to obtain.
* @return {string} The ability name if found, nil otherwise.
* @note
*
* This is not guaranteed to get the desired ability as the game shares recast timer ids based on the players
* job combo. Because of this, another ability may be returned instead of what was expected if it was found first.
--]]
local function get_ability_fallback(id)
    if FallbackNames == nil then
        FallbackNames = {}
        local resMgr = AshitaCore:GetResourceManager()
        for x = 0, 2048 do
            local ability = resMgr:GetAbilityById(x)
            if ability and FallbackNames[ability.RecastTimerId] == nil then
                FallbackNames[ability.RecastTimerId] = ability.Name[1]
            end
        end
    end
    return FallbackNames[id]
end

local function AbilityName(resources, id)
    local name = AbilityNames[id]
    if name == nil then
        local ability = resources:GetAbilityByTimerId(id)
        name = ability and ability.Name[1] or get_ability_fallback(id)
        if not name or name == '' then name = ('(Unknown: %d)'):fmt(id) end
        AbilityNames[id] = name
    end
    return name
end

local function SpellName(resources, id)
    local name = SpellNames[id]
    if name == nil then
        local spell = resources:GetSpellById(id)
        name = spell and spell.Name[1]
        if not name or name == '' then name = ('Unknown Spell: %d'):fmt(id) end
        SpellNames[id] = name
    end
    return name
end

local function TimerText(timer)
    local second = math.floor(timer.timer / 60)
    if timer.textSecond ~= second then
        timer.textSecond, timer.text = second, format_timestamp(timer.timer)
    end
    return timer.text
end

local timerRight = 0 -- shared content right edge for both groups this frame
local ColumnGap = 8
-- fork: the ticker: the gap between a name and its time, between one timer and the next, and between
-- your timers and the pet's
local TickerNameGap, TickerGap, TickerGroupGap = 5, 18, 36

local function DrawTimer(timer, ticker)
    -- Only the countdown changes urgency color; the skill name keeps its semantic color.
    local color = nil
    if timer.timer <= Config.criticalSeconds * 60 then
        color = Config.criticalColor
    elseif timer.timer < Config.warningSeconds * 60 then
        color = Config.warningColor
    end

    local nameColor = ManeuverColors[timer.element]
        or (timer.kind == 'spell' and Config.spellNameColor)
        or (timer.kind == 'ability' and Config.abilityNameColor)
    local text = TimerText(timer)
    if Config.transparent then
        -- fork: over the game, with the theme's dark edge round the words (winxi.text), as puppet writes
        Outlined.Outlined(timer.name, nameColor or nil)
        if ticker then
            Imgui.SameLine(0, TickerNameGap)
        else
            Imgui.SameLine(0, 0)
            Imgui.SetCursorPosX(timerRight - Imgui.CalcTextSize(text))
        end
        Outlined.Outlined(text, color)
        return
    end
    if nameColor then Imgui.TextColored(nameColor, timer.name) else Imgui.Text(timer.name) end
    if ticker then
        Imgui.SameLine(0, TickerNameGap)
    else
        Imgui.SameLine(0, 0)
        Imgui.SetCursorPosX(timerRight - Imgui.CalcTextSize(text))
    end
    if color then
        Imgui.PushStyleColor(ImGuiCol_Text, color)
        Imgui.Text(text)
        Imgui.PopStyleColor()
    else
        Imgui.Text(text)
    end
end

local function CompareTimers(a, b)
    -- Equal durations retain their normal collection order in either direction.
    if a.timer == b.timer then return a.sortOrder < b.sortOrder end
    if Config.sortDescending then return a.timer > b.timer end
    return a.timer < b.timer
end

local function SortTimers(timers)
    if not Config.sortByTime or #timers < 2 then return end
    for i, timer in ipairs(timers) do timer.sortOrder = i end
    table.sort(timers, CompareTimers)
end

local function DrawRecast(timers)
    for _, timer in ipairs(timers) do
        DrawTimer(timer)
    end
end

local RecastOpen = { true }
local ItemSpacing = { 8, 4 }
local FramePadding = { 0, 0 }

-- What the recast window shows this frame, for DrawRecastContent
local CurrentTimers = nil
local CurrentPetTimers = {}
local RecastStyle = { title = 'Cooldowns' }

-- fork: the ticker. The timers go across, each name with its time beside it, your timers and then the
-- pet's after a wider gap; with a Ticker Width a timer that would pass it begins the next row.
local TickerX, TickerAny, TickerNextGap = 0, false, 0

local function DrawTickerGroup(timers)
    local limit = Config.tickerWidth
    for _, timer in ipairs(timers) do
        local width = Imgui.CalcTextSize(timer.name) + TickerNameGap + Imgui.CalcTextSize(TimerText(timer))
        if TickerAny then
            if limit > 0 and TickerX + TickerNextGap + width > limit then
                TickerX = 0
            else
                Imgui.SameLine(0, TickerNextGap)
                TickerX = TickerX + TickerNextGap
            end
        end
        DrawTimer(timer, true)
        TickerX, TickerAny, TickerNextGap = TickerX + width, true, TickerGap
    end
end

local function DrawTicker()
    TickerX, TickerAny, TickerNextGap = 0, false, 0
    DrawTickerGroup(CurrentTimers)
    TickerNextGap = TickerGroupGap
    DrawTickerGroup(CurrentPetTimers)
end

-- fork: where the window is, kept in the settings as it is dragged (saved once the mouse lets go), and
-- set from the settings' Window Position
local PositionField = { 100, 100 }
local PlaceWindow, PositionMoved = false, false

local function KeepPosition(x, y)
    x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    if x ~= Config.windowPos[1] or y ~= Config.windowPos[2] then
        Config.windowPos[1], Config.windowPos[2] = x, y
        PositionField[1], PositionField[2] = x, y
        PositionMoved = true
    end
    if PositionMoved and not Imgui.IsMouseDown(0) then
        PositionMoved = false
        Settings.save()
    end
end

local function FollowWindow()
    -- held by another side, the point is winxi.anchor's, taken once the window is drawn
    if HeldBy ~= nil then return end
    local x, y = Imgui.GetWindowPos()
    if type(x) ~= 'number' or type(y) ~= 'number' or PlaceWindow then return end
    KeepPosition(x, y)
end

-- fork: where organize notes the window; its place in the settings is FollowWindow's
local OrganizedPos = { 0, 0 }
-- fork: Revert, on wxi's Organize bar, puts Config.windowPos back where it was as organizing began: the
-- top left corner (organize does that too, as Place is handed it) or the point a ticker is held by, which
-- winxi.anchor is told of again. Nothing is seen to move then, so it is saved here.
if Organize.Remember ~= nil then
    Organize.Remember(function()
        return { Config.windowPos[1], Config.windowPos[2] }
    end, function(kept)
        if type(kept) == 'table' then
            Config.windowPos[1], Config.windowPos[2] = kept[1], kept[2]
            SetAnchor = true
        end
        Settings.save()
    end)
end

-- fork: Transparent's backdrop, on imgui's background list, under the window: black in the middle,
-- fading to nothing towards its edge. Not for the copy winxi.anchor lays out off screen to measure.
local function DrawBackdrop()
    if not Config.transparent or Config.backdropOpacity <= 0 or Imgui.GetBackgroundDrawList == nil then return end
    local x, y = Imgui.GetWindowPos()
    if type(x) ~= 'number' or type(y) ~= 'number' or x < -10000 then return end
    local w, h = Imgui.GetWindowSize()
    Backdrop.Draw(Imgui.GetBackgroundDrawList(), Imgui, x, y, w, h, Config.backdropOpacity, Config.backdropSize,
        (Imgui.GetFontSize() or 14) * 0.75)
end

local ListNeeded = 0 -- fork: the width the list last needed, window padding and all
local ListSize = { -1, -1 }

local function DrawRecastContent()
    Organize.Label(Config.windowName)
    FollowWindow()
    DrawBackdrop()
    Imgui.PushStyleVar(ImGuiStyleVar_FramePadding, FramePadding)
    if Config.ticker then
        DrawTicker()
        Imgui.PopStyleVar()
        Organize.Track(Config.windowName, OrganizedPos)
        return
    end
    -- Measure in the active winxi font. Reserve enough room for the widest name and countdown,
    -- including hours-long recasts, without letting either column overlap on auto-fit frames.
    local nameWidth, timeWidth = 0, 0
    for _, group in ipairs({ CurrentTimers, CurrentPetTimers }) do
        for _, timer in ipairs(group) do
            nameWidth = math.max(nameWidth, (Imgui.CalcTextSize(timer.name)))
            timeWidth = math.max(timeWidth, (Imgui.CalcTextSize(TimerText(timer))))
        end
    end
    -- fork: what the list needs across, its padding with it, for List Width never to cut a timer short
    ListNeeded = math.ceil(2 * Imgui.GetCursorPosX() + nameWidth + ColumnGap + timeWidth)
    timerRight = Imgui.GetCursorPosX() + math.max(Imgui.GetContentRegionAvail(), nameWidth + ColumnGap + timeWidth)
    DrawRecast(CurrentTimers)
    if #CurrentPetTimers > 0 then
        if #CurrentTimers > 0 then
            local padding = { 0, Style.Padding() }
            Imgui.Dummy(padding)
            if not Config.transparent then Imgui.Separator() end -- over the game the gap alone parts them
            Imgui.Dummy(padding)
        end
        DrawRecast(CurrentPetTimers)
    end
    Imgui.PopStyleVar()
    Organize.Track(Config.windowName, OrganizedPos)
end

-- The recast window, drawn with winxi's theme
local function DrawRecastWindow(timers, petTimers)
    CurrentTimers, CurrentPetTimers = timers, petTimers

    -- fork: List Width. The list as wide as asked, or as its timers need if that is more (as they
    -- needed a frame ago); its height still fits them
    if not Config.ticker and Config.listWidth > 0 then
        ListSize[1], ListSize[2] = math.max(Config.listWidth, ListNeeded), Config.windowSize[2]
        Imgui.SetNextWindowSize(ListSize, ImGuiCond_Always)
    else
        Imgui.SetNextWindowSize(Config.windowSize, ImGuiCond_Always)
    end
    local mode = Config.ticker and GrowModes[Config.tickerGrow] or nil
    if mode ~= nil then
        -- fork: a ticker held by the middle or the right of its top edge. winxi.anchor measures it and
        -- places it each frame; it is told the point from the settings the first time, and when Window
        -- Position or Revert changes it. Chosen while the window is up, the point is taken from the window.
        if SetAnchor or PlaceWindow then
            Anchor.Set(Config.windowName, mode, Config.windowPos[1], Config.windowPos[2])
        end
        PlaceWindow = false
        Imgui.SetNextWindowPos(Config.windowPos, ImGuiCond_FirstUseEver)
    else
        -- no longer held: the window stays where it is, and FollowWindow takes its corner
        if HeldBy ~= nil then Anchor.Reset(Config.windowName) end
        if PlaceWindow then
            Imgui.SetNextWindowPos(Config.windowPos, ImGuiCond_Always)
            PlaceWindow = false
        else
            Organize.Place(Config.windowName, Config.windowPos)
        end
    end
    HeldBy, SetAnchor = mode, false
    RecastStyle.growFrom = mode

    Imgui.PushStyleVar(ImGuiStyleVar_ItemSpacing, ItemSpacing)
    RecastOpen[1] = true
    -- fork: Transparent makes the window a widget (no backdrop, border, shadow or title). Behind it is
    -- the soft backdrop (DrawBackdrop) and not the shade every widget has, which is left out (a shade of
    -- 0); where the backdrop's texture could not be made, the widgets' shade as before.
    local transparent = Config.transparent and true or false
    RecastStyle.shade = transparent and (Config.backdropOpacity <= 0 or Backdrop.Ready()) and 0 or nil
    RecastStyle.title = not transparent and 'Cooldowns' or nil
    RecastStyle.kind = transparent and Window.Widget or nil
    Window.Full(Config.windowName, RecastOpen, ImGuiWindowFlags_NoDecoration, DrawRecastContent, RecastStyle)
    Imgui.PopStyleVar()
    if mode ~= nil then
        -- dragged, or held by another side now, the point is somewhere else
        local x, y = Anchor.Point(Config.windowName)
        if x ~= nil then KeepPosition(x, y) end
    end
end

local ConfigStyle = { kind = Window.Settings }
local ConfigFlags = ImGuiWindowFlags_NoSavedSettings -- a settings window: winxi.window sizes it

local Transparent = { false }
local BackdropOpacity, BackdropSize = { 50 }, { 130 }
local Ticker = { false }
local TickerWidth = { 0 }
local ListWidth = { 0 }

local function DrawConfigContent()
    Imgui.TextDisabled('Window styling is managed by winxi.')
    PositionField[1], PositionField[2] = Config.windowPos[1], Config.windowPos[2]
    if Imgui.InputInt2('Window Position', PositionField) then
        Config.windowPos[1], Config.windowPos[2] = math.floor(PositionField[1]), math.floor(PositionField[2])
        PlaceWindow = true
        Settings.save()
    end
    Imgui.TextDisabled('The window\'s top left corner, in pixels, or the point a ticker grows from. Dragging changes it too.')
    Transparent[1] = Config.transparent and true or false
    if Imgui.Checkbox('Transparent', Transparent) then
        Config.transparent = Transparent[1]
        Settings.save()
    end
    Imgui.TextDisabled('Outlined words straight over the game, over a soft black backdrop.')
    if Config.transparent then
        BackdropOpacity[1] = Config.backdropOpacity
        if Imgui.SliderInt('Backdrop Opacity', BackdropOpacity, 0, 100, '%d%%') then
            Config.backdropOpacity = math.min(100, Threshold(BackdropOpacity[1], 50))
            Settings.save()
        end
        Imgui.TextDisabled('How dark the backdrop is in the middle.')
        BackdropSize[1] = Config.backdropSize
        if Imgui.SliderInt('Backdrop Size', BackdropSize, 50, 300, '%d%%') then
            Config.backdropSize = math.max(50, math.min(300, Threshold(BackdropSize[1], 130)))
            Settings.save()
        end
        Imgui.TextDisabled('How far the backdrop reaches, against the window\'s size.')
    end
    Ticker[1] = Config.ticker and true or false
    if Imgui.Checkbox('Ticker', Ticker) then
        Config.ticker = Ticker[1]
        Settings.save()
    end
    Imgui.TextDisabled('The timers in a row across, each name with its time beside it.')
    if Config.ticker then
        TickerWidth[1] = Config.tickerWidth
        if Imgui.InputInt('Ticker Width', TickerWidth) then
            Config.tickerWidth = Threshold(TickerWidth[1], 0)
            Settings.save()
        end
        Imgui.TextDisabled('The pixels a row may take before the next begins. 0 keeps one row.')
        Imgui.Text('Grow From')
        for _, grow in ipairs(Grows) do
            Imgui.SameLine()
            if Imgui.RadioButton(GrowLabels[grow], Config.tickerGrow == grow) and Config.tickerGrow ~= grow then
                Config.tickerGrow = grow
                Settings.save()
            end
        end
        Imgui.TextDisabled('The side of the ticker that stays put as timers come and go.')
    else
        ListWidth[1] = Config.listWidth
        if Imgui.InputInt('List Width', ListWidth) then
            Config.listWidth = Threshold(ListWidth[1], 0)
            Settings.save()
        end
        Imgui.TextDisabled('How wide the list is, in pixels, and never narrower than its timers need. 0 fits them.')
    end
    Imgui.Separator()
    if Imgui.ColorEdit4('Ability name color', Config.abilityNameColor) then Settings.save() end
    if Imgui.ColorEdit4('Spell name color', Config.spellNameColor) then Settings.save() end
    Imgui.Separator()
    local thresholdsChanged = Imgui.InputInt('Warning below (seconds)', WarningSeconds)
    if Imgui.ColorEdit4('Warning countdown color', Config.warningColor) then Settings.save() end
    if Imgui.InputInt('Critical at or below (seconds)', CriticalSeconds) then thresholdsChanged = true end
    if Imgui.ColorEdit4('Critical countdown color', Config.criticalColor) then Settings.save() end
    if thresholdsChanged then
        Config.warningSeconds = Threshold(WarningSeconds[1], 20)
        Config.criticalSeconds = math.min(Threshold(CriticalSeconds[1], 5), Config.warningSeconds)
        WarningSeconds[1], CriticalSeconds[1] = Config.warningSeconds, Config.criticalSeconds
        Settings.save()
    end
    Imgui.TextDisabled('Countdowns only. Critical cannot exceed warning; values must be non-negative.')
    Imgui.Separator()
    if Imgui.Checkbox('Show Player Cooldowns', ShowPlayerCooldowns) then
        Config.showPlayerCooldowns = ShowPlayerCooldowns[1]
        Settings.save()
    end
    Imgui.TextDisabled('Your own ability and spell recasts.')
    if Imgui.Checkbox('Show pet cooldowns', ShowPetCooldowns) then
        Config.showPetCooldowns = ShowPetCooldowns[1]
        Settings.save()
    end
    Imgui.TextDisabled('The automaton\'s cooldowns, with your Overdrive, Activate and Deactivate.')
    Imgui.Checkbox('Show sample data', ShowSamples)
    Imgui.Separator()
    if Imgui.Checkbox('Sort by time remaining', SortByTime) then
        Config.sortByTime = SortByTime[1]
        Settings.save()
    end
    if Config.sortByTime then
        if Imgui.RadioButton('Ascending (shortest first)', not Config.sortDescending) then
            Config.sortDescending = false
            Settings.save()
        end
        if Imgui.RadioButton('Descending (longest first)', Config.sortDescending) then
            Config.sortDescending = true
            Settings.save()
        end
        Imgui.TextDisabled('Player and pet cooldowns are sorted separately.')
    end
end

-- The settings window opened by /cooldowns
local function DrawConfig()
    if not ShowConfig[1] then
        return
    end

    Window.Full('Cooldowns Settings', ShowConfig, ConfigFlags, DrawConfigContent, ConfigStyle)
end

-- fork: the Stratagems a SCH of a level has and the seconds each takes to come back, as the server has
-- them (winxi.abilities' Charges, from its abilities_charges table), or nil where winxi's data is not
-- installed or has none for that level
local stratagemRows = nil
local function ServerStratagems(level)
    if stratagemRows == nil then
        stratagemRows = {}
        local ok, abilities = pcall(require, 'winxi.abilities')
        if ok then
            for _, id in ipairs(abilities.Ids()) do
                local record = abilities.Get(id)
                for _, row in ipairs(record and record.Charges or {}) do
                    if row.recastId == 231 and row.job == 20 then stratagemRows[#stratagemRows + 1] = row end
                end
                if #stratagemRows > 0 then break end -- every stratagem shares the one timer's rows
            end
        end
    end
    local best = nil
    for _, row in ipairs(stratagemRows) do
        if row.level <= level and (best == nil or row.level > best.level) then best = row end
    end
    return best
end

-- spells false: the abilities alone (your list hidden, the puppetmaster's three still wanted)
local function CollectPlayerTimers(mmPlayer, mmRecast, resMgr, playerJob, spells)
    local timers = {}
    -- Obtain the players ability recasts..
    for x = 0, 31 do
        local id = mmRecast:GetAbilityTimerId(x)
        local timer = mmRecast:GetAbilityTimer(x)

        -- Ensure the ability is valid and has a current recast timer..
        if ((id ~= 0 or x == 0) and timer > 0) then
            -- Obtain the resource entry for the ability..
            local name

            -- Determine the name to be displayed..
            if (x == 0) then
                name = TwoHours[playerJob] or AbilityName(resMgr, id)
            elseif (id == 231) then
                -- Determine the players SCH level..
                local lvl = (playerJob == 20) and mmPlayer:GetMainJobLevel() or mmPlayer:GetSubJobLevel()

                -- Adjust the timer offset by the players level..
                local val = 48
                if (lvl < 30) then
                    val = 240
                elseif (lvl < 50) then
                    val = 120
                elseif (lvl < 70)then
                    val = 80
                elseif (lvl < 90) then
                    val = 60
                end

                -- Calculate the stratagems amount..
                local stratagems = 0
                local row = ServerStratagems(lvl)
                if row then
                    val = row.chargeTime
                    stratagems = math.floor((row.maxCharges * row.chargeTime - (timer / 60)) / val)
                elseif (lvl == 99 and SchJp >= 550) then
                    val = 33
                    stratagems = math.floor((165 - (timer / 60)) / val)
                else
                    stratagems = math.floor((240 - (timer / 60)) / val)
                end

                -- Update the name and timer..
                name = ('Stratagems[%d]'):fmt(stratagems)
                timer = math.fmod(timer, val * 60)
            elseif (PupTimers[id] ~= nil) then
                name = PupTimers[id]
            elseif (SharedTimers[id] ~= nil) then
                name = SharedTimers[id]
            else
                name = AbilityName(resMgr, id)
            end

            -- Append the timer to the table..
            local newTimer = {
                name = name,
                timer = timer,
            }
            newTimer.kind, newTimer.collectedTimer = 'ability', timer
            newTimer.pet = (x == 0 and playerJob == PupJob) or (x ~= 0 and PupTimers[id] ~= nil)
            timers[#timers + 1] = newTimer
        end
    end

    -- Obtain the players spell recasts..
    for x = 0, (spells and 1024 or -1) do
        local id = x
        local timer = mmRecast:GetSpellTimer(x)

        -- Ensure the spell has a current recast timer..
        if (timer > 0) then
            local name = SpellName(resMgr, id)

            -- Append the timer to the table..
            local newTimer = {
                name = name,
                timer = timer,
            }
            newTimer.kind, newTimer.collectedTimer = 'spell', timer
            timers[#timers + 1] = newTimer
        end
    end

    return timers
end

local function DrawFrame()
    Theme.Configure(true)
    DrawConfig()
    local memory = AshitaCore:GetMemoryManager()
    local mmPlayer = memory:GetPlayer()
    local playerJob = mmPlayer:GetMainJob()
    -- fork: while organizing the window shows whatever hides it otherwise
    local organizing = Organize.IsActive()
    if playerJob == nil or playerJob == 0 or (not organizing and (Game.IsChatExpanded() or Game.IsMapOpen()
        or Game.IsEventHappening() or Game.IsInterfaceHidden())) then
        -- Refresh immediately when the game UI returns; never display an old snapshot.
        NextPlayerScan = 0
        return
    end
    local subjob, owner = mmPlayer:GetSubJob(), memory:GetParty():GetMemberServerId(0)
    if playerJob ~= LastJob or subjob ~= LastSubJob or owner ~= LastOwner then
        ResetCollection()
        LastJob, LastSubJob, LastOwner = playerJob, subjob, owner
    end
    local now = os.clock()
    -- fork: a puppetmaster's Overdrive, Activate and Deactivate go with the pet's cooldowns while those show
    local pup = Config.showPetCooldowns and (playerJob == PupJob or subjob == PupJob)
    if not Config.showPlayerCooldowns and not pup then
        -- Hidden player recasts are not scanned; showing them again scans at once.
        PlayerTimers, NextPlayerScan, ScannedSpells = {}, 0, nil
    elseif now >= NextPlayerScan or ScannedSpells ~= Config.showPlayerCooldowns then
        -- With your list hidden the abilities alone are read, for the puppetmaster's three.
        ScannedSpells = Config.showPlayerCooldowns
        PlayerTimers = CollectPlayerTimers(mmPlayer, memory:GetRecast(), AshitaCore:GetResourceManager(), playerJob,
            ScannedSpells)
        PlayerCollectedAt, NextPlayerScan = now, now + ScanInterval
    end
    local timers, pupTimers = {}, nil
    for _, timer in ipairs(PlayerTimers) do
        timer.timer = math.max(0, timer.collectedTimer - (now - PlayerCollectedAt) * 60)
        if timer.timer > 0 then
            if pup and timer.pet then
                pupTimers = pupTimers or {}
                pupTimers[#pupTimers + 1] = timer
            elseif Config.showPlayerCooldowns then
                timers[#timers + 1] = timer
            end
        end
    end
    -- Packet observation continues while the pet section is disabled, but row calculation does not.
    local petTimers = Config.showPetCooldowns and PetRecasts.Timers(Config.petAutomaton) or {}
    if pupTimers then
        -- before the automaton's own, pet out or not
        for _, timer in ipairs(petTimers) do pupTimers[#pupTimers + 1] = timer end
        petTimers = pupTimers
    end
    if ShowConfig[1] and ShowSamples[1] then
        timers = { { name = TwoHours[playerJob] or 'Two-hour ability', timer = 7157 * 60, kind = 'ability' },
            { name = 'Maneuver (sample)', timer = 1800, kind = 'ability' },
            { name = 'Cure IV (sample)', timer = 720, kind = 'spell' } }
        petTimers = PetRecasts.Samples()
    elseif organizing then
        -- fork: the sample, never saved or sent; with both sections switched off there is no window
        OrganizeTimers[1].name = TwoHours[playerJob] or 'Two-hour ability'
        OrganizePetTimers = OrganizePetTimers or PetRecasts.Samples()
        timers, petTimers = OrganizeTimers, OrganizePetTimers
    end
    if not Config.showPlayerCooldowns then timers = NoTimers end
    if not Config.showPetCooldowns then petTimers = NoTimers end
    if #timers == 0 and #petTimers == 0 and ShowConfig[1] then
        timers = { { name = 'Sample', timer = 3600 } }
    end

    SortTimers(timers)
    SortTimers(petTimers)
    if #timers > 0 or #petTimers > 0 then
        DrawRecastWindow(timers, petTimers)
    end
end

-- fork: the frame, between organize's (not built on winxi.shell, so its own to call)
local function OnPresent()
    Organize.BeginFrame()
    DrawFrame()
    Organize.EndFrame()
end

local function OnLoad()
end

local function OnUnload()
    UpdateSettings()
end

-- /cooldowns opens or closes settings; no differently named addon or command alias.
local function OnCommand(e)
    local args = e.command:args()
    if (#args == 0 or args[1]:lower() ~= '/cooldowns') then
        return
    end

    e.blocked = true
    if args[2] and args[2]:lower() == 'debug' then
        for _, line in ipairs(PetRecasts.Debug(Config.petAutomaton)) do
            print('[cooldowns] ' .. line)
        end
        return
    end
    ShowConfig[1] = not ShowConfig[1]
end

---@param e PacketInEventArgs
local function OnPacket(e)
    if e.id == 0x00A then ResetCollection() end
    if PetRecasts.Packet(e, Config.petAutomaton) then Settings.save() end
    -- Packet: Job Points
    local data = e.data_modified or e.data
    if (e.id == 0x0063 and type(data) == 'string' and #data >= 0x8A) then
        if (struct.unpack('B', data, 0x04 + 0x01) == 5) then
            SchJp = struct.unpack('H', data, 0x88 + 0x01)
        end
    end
end

Settings.register('settings', 'settings_update', UpdateSettings)
ashita.events.register('load', 'on_load', OnLoad)
ashita.events.register('unload', 'on_unload', OnUnload)
ashita.events.register('packet_in', 'on_packet_in', OnPacket)
ashita.events.register('command', 'on_command', OnCommand)
ashita.events.register('d3d_present', 'on_d3d_present', OnPresent)
