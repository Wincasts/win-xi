-- player: the Player panel, the player's own job, HP, MP and TP and nobody else's, set out as FFXIV sets
-- out its parameter bar: three bars side by side in one row, each with a small label under its left end
-- and the number, larger, under its right end, both over the bar's lower edge; the job and level to
-- the left of the HP bar, the support job smaller after it. There is no window round it: the bars and
-- words are drawn straight over the game, the bars as the party's are (frames.Bars: the Winxi Theme's
-- Bar Texture, bookends, frame, glow and the bar shadows), the words in the party's fonts, every one
-- with the theme's dark edge, at least a pixel thick, whatever its Text Outline.
--
--     player.Draw(saved, sample)            the panel, in its window (windows.List.player); sample while
--                                           organizing, made up so that it shows at its full size
--     player.Read(sample)                   the player as the panel shows them, or nil while there is
--                                           none to show (zoning, or no job yet)
--     player.Max(current, percent, known)   the most HP or MP to measure a bar by (below)
--     player.HasMp(mp, mpp, maxMp, main, sub)   whether the character has MP to show
--     player.JobWords(main, level, sub, subLevel)   'PUP75' and '/WAR37', as written
--
-- The most HP and MP: the game keeps the player's own (GetHPMax, GetMPMax) from a packet of its own,
-- which can be behind what the server says after a level, a level sync, gear or a status, and then a
-- full bar would never fill. What the server sends for the party list is the percentage, worked out
-- from its own most HP (CBattleEntity::GetHPP: the HP over the most, times 100, rounded down, and at
-- least 1). The game's own is used where it gives that percentage, within one for rounding, as it is
-- finer; where it does not, the most is worked out from the percentage, as the middle of the values that
-- would give it, and never less than the HP there is. The bar is the HP over that.
require('common')
local imgui = require('imgui')
local theme = require('winxi.theme')
local fonts = require('winxi.fonts')
local outlinedText = require('winxi.text')
local options = require('options')
local frames = require('frames')
local windows = require('windows')
local roster = require('roster')
local game = require('game')
local draw = require('draw')
local perf = require('perf')

local player = { }

local window = windows.List.player

-- The layout, in pixels at a scale of 100. The text sizes are the party's (frames' layout): the job
-- at the names' size and the numbers at the values', each times Name Text Size or Value Text Size.
local nameSize, valueSize = 18.4, 14.72
local labelShare = 0.6    -- the labels HP, MP and TP, of the numbers' size
local subShare = 0.68     -- the support job, of the job's size
local overlap = 0.35      -- how far up into the bar the numbers start, of their size
local barGap = 12         -- between one bar and the next
local jobGap = 6          -- between the job and the HP bar
local margin = 2          -- round the whole, for the dark edge
local shadowReach = 3     -- how far right of and below a bar its shadow goes
local tpMost = 3000       -- a full TP bar
local tpReady = 1000      -- where TP can be used, and changes colour

-- the art's measures, as frames.BarPlace takes them: the frame 28 of the inside's 16, the inside 6 down
-- and 6 in from each end
local frameShare, insideTop, insideSide = 28 / 16, 6 / 16, 6 / 16

local tpLow = { 0.77, 0.90, 1, 1 } -- the TP bar below 1000: a pale blue, as the HP and MP bars are pale
local tpPulse = { 0, 0, 0, 1 }      -- the TP number at 1000 and over, this frame

-- What is read: one table, filled again each frame
local line = { main = 0, mainLevel = 0, sub = 0, subLevel = 0, hp = 0, hpp = 0, maxHp = 0, mp = 0, mpp = 0, maxMp = 0,
    tp = 0, hasMp = false }
-- what is shown while organizing: a red mage with a white mage's support, TP ready to see its colour
local sample = { main = 5, mainLevel = 75, sub = 3, subLevel = 37, hp = 1180, hpp = 92, maxHp = 1280, mp = 640, mpp = 80,
    maxMp = 800, tp = 1250, hasMp = true }

function player.Max(current, percent, known)
    current, percent, known = tonumber(current) or 0, tonumber(percent) or 0, tonumber(known) or 0
    if current <= 0 or percent <= 0 then
        return known
    end
    if known >= current then
        local given = math.max(1, math.floor(current * 100 / known))
        if math.abs(given - percent) <= 1 then
            return known
        end
    end
    if percent >= 100 then
        return current
    end
    return math.max(current, math.floor(current * 100 / (percent + 0.5) + 0.5))
end

-- MP that is there, or a job with MP and the game's most above none: a job without MP has none whatever
-- its gear, and a most kept from the job before a change goes with a job that has none
function player.HasMp(mp, mpp, maxMp, main, sub)
    if (tonumber(mp) or 0) > 0 or (tonumber(mpp) or 0) > 0 then
        return true
    end
    return (tonumber(maxMp) or 0) > 0 and (roster.MpJob(main) or roster.MpJob(sub))
end

local function JobPart(job, level, before)
    local abbr = game.JobAbbr(job)
    if abbr == nil then
        return before == '' and '???' or ''
    end
    if type(level) == 'number' and level > 0 then
        return ('%s%s%d'):format(before, abbr, level)
    end
    return before .. abbr
end

function player.JobWords(main, level, sub, subLevel)
    return JobPart(main, level, ''), JobPart(sub, subLevel, '/')
end

function player.Read(wanted)
    if wanted then
        return sample
    end
    local memory = AshitaCore:GetMemoryManager()
    local me = memory:GetPlayer()
    if me == nil or GetPlayerEntity() == nil or me:GetIsZoning() ~= 0 then
        return nil
    end
    local main = me:GetMainJob()
    if main == nil or main == 0 then
        return nil
    end
    local party = memory:GetParty()
    if party == nil then
        return nil
    end
    line.main, line.mainLevel, line.sub, line.subLevel = main, me:GetMainJobLevel(), me:GetSubJob(), me:GetSubJobLevel()
    line.hp, line.hpp, line.mp, line.mpp = party:GetMemberHP(0), party:GetMemberHPPercent(0), party:GetMemberMP(0), party:GetMemberMPPercent(0)
    line.tp = party:GetMemberTP(0)
    line.maxHp = player.Max(line.hp, line.hpp, me:GetHPMax())
    local maxMp = me:GetMPMax()
    line.hasMp = player.HasMp(line.mp, line.mpp, maxMp, main, line.sub)
    line.maxMp = player.Max(line.mp, line.mpp, maxMp)
    return line
end

-- What is drawn, kept between frames: each figure as it was last written and measured, so that it is
-- made into words and measured again only when it changes
local function TextSize(text)
    perf.Count('text measurements')
    return imgui.CalcTextSize(text)
end

local figures = { hp = { }, mp = { }, tp = { } }
local function Figure(kept, amount, size, face)
    if kept.amount ~= amount then
        kept.amount, kept.words, kept.width = amount, tostring(amount), nil
    end
    if kept.width == nil or kept.size ~= size or kept.face ~= face then
        kept.size, kept.face, kept.width = size, face, TextSize(kept.words)
    end
    return kept.words, kept.width
end

-- the job's words, made again when a job or a level changes, and measured again when their size does
local job = { main = -1, mainLevel = -1, sub = -1, subLevel = -1, words = '', subWords = '' }
-- the room the job is given: at least as wide as a wide job's, so the bars do not move with its level
local reserve = { size = -1, face = false, width = 0 }
local labels = { hp = 'HP', mp = 'MP', tp = 'TP' }

local places = { { }, { }, { } }
local bars = { { fraction = 0 }, { fraction = 0 }, { fraction = 0 } }
local kinds = { 'hp', 'mp', 'tp' }
local room = { 0, 0 }
local clipMin, clipMax = { 0, 0 }, { 0, 0 }

local function Percent(value)
    return (type(value) == 'number' and value > 0) and value / 100 or 1
end

local function Fraction(current, most)
    if most == nil or most <= 0 then return 0 end
    return math.max(0, math.min(1, current / most))
end

local drawing = { saved = nil, line = nil }

local function DrawContent()
    local saved, shown = drawing.saved, drawing.line
    local settings = saved.player
    local style = options.Style(saved)
    local factor = frames.Scale(style) * Percent(settings.scale[1])
    local nameFace, valueFace = fonts.Get(style.nameFont), fonts.Get(style.valueFont)
    local nameScale, valueScale = Percent(style.nameSize), Percent(style.valueSize)
    local showJob = settings.showJob[1]

    -- the bars, in order: MP left out only while there is none to have and it is to be left out then
    local withMp = shown.hasMp or settings.showMp == 'always'
    kinds[2], kinds[3] = withMp and 'mp' or 'tp', withMp and 'tp' or nil
    local count = withMp and 3 or 2

    -- sizes, in the layout's pixels and on screen
    local inside = settings.barHeight[1]
    local width = settings.barWidth[1]
    local frameHeight = inside * frameShare
    local insideBottom = inside * (insideTop + 1)
    local valueUnits, jobUnits = valueSize * valueScale, nameSize * nameScale
    local labelUnits, subUnits = valueUnits * labelShare, jobUnits * subShare
    local valuePx, labelPx = valueUnits * factor, labelUnits * factor
    local jobPx, subPx = jobUnits * factor, subUnits * factor

    -- the job's words and their room, measured in the names' font
    local jobRoom, mainWidth, subWidth = 0, 0, 0
    local nameFile = nameFace or theme.Get().FontFile or ''
    if showJob then
        if job.main ~= shown.main or job.mainLevel ~= shown.mainLevel or job.sub ~= shown.sub or job.subLevel ~= shown.subLevel then
            job.main, job.mainLevel, job.sub, job.subLevel = shown.main, shown.mainLevel, shown.sub, shown.subLevel
            job.words, job.subWords = player.JobWords(shown.main, shown.mainLevel, shown.sub, shown.subLevel)
            job.size = nil
        end
        if job.size ~= jobPx or job.face ~= nameFile then
            imgui.PushFont(nameFace, jobPx)
            job.mainWidth = TextSize(job.words)
            imgui.PopFont()
            imgui.PushFont(nameFace, subPx)
            job.subWidth = job.subWords ~= '' and TextSize(job.subWords) or 0
            imgui.PopFont()
            job.size, job.face = jobPx, nameFile
        end
        if reserve.size ~= jobPx or reserve.face ~= nameFile then
            imgui.PushFont(nameFace, jobPx)
            local wide = TextSize('MNK75')
            imgui.PopFont()
            imgui.PushFont(nameFace, subPx)
            wide = wide + TextSize('/MNK37')
            imgui.PopFont()
            reserve.size, reserve.face, reserve.width = jobPx, nameFile, wide
        end
        mainWidth, subWidth = job.mainWidth, job.subWidth
        jobRoom = math.max(reserve.width, mainWidth + subWidth) / factor + jobGap
    end

    -- down the panel: the bars' frames, the numbers over their lower edge, and the job in the middle of
    -- the two, the whole moved down as far as the job stands above the bars
    local valueTop = insideBottom - valueUnits * overlap
    local labelTop = valueTop + (valueUnits - labelUnits) * 0.8
    local textBottom = valueTop + valueUnits
    local jobTop = showJob and (textBottom - jobUnits) / 2 or 0
    local top = margin + math.max(0, -jobTop)
    local left = margin + jobRoom
    local totalWidth = left + count * width + (count - 1) * barGap + margin + shadowReach
    local bottom = math.max(textBottom, frameHeight + shadowReach, showJob and jobTop + jobUnits or 0)
    room[1], room[2] = math.ceil(totalWidth * factor), math.ceil((top + bottom + margin) * factor)

    -- at first, low in the middle of the screen
    local pos = settings.pos
    if pos[1] == -1 and pos[2] == -1 then
        local display = imgui.GetIO().DisplaySize
        pos[1] = math.floor(((display.x or display[1]) - room[1]) / 2)
        pos[2] = math.floor((display.y or display[2]) * 0.78 - room[2] / 2)
        imgui.SetWindowPos(window.name, pos)
    end

    local x, y = imgui.GetCursorScreenPos()
    imgui.Dummy(room)
    x, y = math.floor(x), math.floor(y)

    local list = imgui.GetWindowDrawList()
    local display = imgui.GetIO().DisplaySize
    clipMax[1], clipMax[2] = display.x or display[1], display.y or display[2]
    list:PushClipRect(clipMin, clipMax, false)
    draw.Use(list)

    -- the bars
    local colors = frames.Colors
    for index = 1, count do
        local kind = kinds[index]
        local place = frames.BarPlace(places[index], left + (index - 1) * (width + barGap), top, width, inside)
        local bar = bars[index]
        if kind == 'hp' then
            bar.fraction, bar.color = Fraction(shown.hp, shown.maxHp), colors.hp
        elseif kind == 'mp' then
            if shown.hasMp then
                bar.fraction, bar.color = Fraction(shown.mp, shown.maxMp), colors.mp
            else
                bar.fraction, bar.color = 1, colors.noMp -- none to have: grey, and full, as the party's
            end
        else
            local ready = shown.tp >= tpReady
            bar.fraction = Fraction(shown.tp, tpMost)
            bar.color = ready and (style.tpColor or tpLow) or tpLow
        end
        place.color = bar.color
    end
    frames.Bars(places, bars, count, style, x, y, factor)

    -- the words, each with the dark edge
    local edge = math.max(1, math.floor(outlinedText.Edge() * factor + 0.5))
    local dark = draw.Packed(outlinedText.EdgeColor(), 1)
    local textColor = theme.Get().TextColor
    local text = draw.Packed(textColor, 1)
    local labelY = math.floor(y + (top + labelTop) * factor)
    local valueY = math.floor(y + (top + valueTop) * factor)

    imgui.PushFont(nameFace, labelPx)
    for index = 1, count do
        local place = places[index]
        draw.Text(math.floor(x + place.body.left * factor), labelY, text, labels[kinds[index]], edge, dark)
    end
    imgui.PopFont()

    imgui.PushFont(valueFace, valuePx)
    local valueFile = valueFace or theme.Get().FontFile or ''
    for index = 1, count do
        local kind = kinds[index]
        local amount, color = nil, nil
        if kind == 'hp' then
            amount, color = shown.hp, frames.HpColor(shown.hpp)
        elseif kind == 'mp' then
            amount = shown.hasMp and shown.mp or nil
        else
            amount = shown.tp
            if amount >= tpReady then color = frames.TpColor(style, tpPulse) end
        end
        if amount ~= nil then
            local words, wide = Figure(figures[kind], amount, valuePx, valueFile)
            local right = math.floor(x + places[index].body.right * factor)
            draw.Text(right - math.floor(wide + 0.5), valueY, color and draw.Packed(color, 1) or text, words, edge, dark)
        end
    end
    imgui.PopFont()

    if showJob then
        -- the job and its level, then the support job smaller, their bottoms level, right up to the HP bar
        local right = math.floor(x + (left - jobGap) * factor)
        local jobY = math.floor(y + (top + jobTop) * factor)
        local subLeft = right - math.floor(subWidth + 0.5)
        imgui.PushFont(nameFace, jobPx)
        draw.Text(subLeft - math.floor(mainWidth + 0.5), jobY, text, job.words, edge, dark)
        imgui.PopFont()
        if job.subWords ~= '' then
            imgui.PushFont(nameFace, subPx)
            draw.Text(subLeft, math.floor(jobY + (jobPx - subPx) * 0.8), text, job.subWords, edge, dark)
            imgui.PopFont()
        end
    end

    list:PopClipRect()
end

-- Whether the panel was shown last frame: once it is no longer wanted it is drawn as it last was for as
-- long as it fades out (the player's, not the sample's)
local wasShown = false

function player.Draw(saved, organizing)
    local shown = player.Read(organizing)
    local wanted = shown ~= nil
    if wanted and not organizing and saved.player.hideInParty[1] then
        local _, _, _, inParty = roster.Counts()
        wanted = not inParty
    end
    if wanted then
        drawing.line = shown
    elseif not (wasShown and drawing.line == line and windows.Lingers(window)) then
        wasShown = false
        return
    end
    wasShown = true
    drawing.saved = saved
    windows.Draw(window, DrawContent, wanted)
end

return player
