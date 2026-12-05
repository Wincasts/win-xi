-- player: the Player panel, the player's own job, HP, MP and TP and nobody else's, set out as FFXIV sets
-- out its parameter bar: three bars side by side in one row, each with a small label under its left end
-- and the number, larger, under its right end, both over the bar's lower edge (or, On The Bar, both
-- inside the bar, which is then made as tall as the number needs); the job and level to the left of
-- the HP bar, the support job smaller after it (or Stacked, under it). There is no window round it: it
-- is a winxi widget, drawn straight over the game with the widgets' soft shade round what it draws
-- (windows.Shade), the bars as the party's are (frames.Bars: the theme's Bar Texture, bookends, frame,
-- glow and the bar shadows), the words in the party's fonts and the theme's Text Color, every one with
-- the theme's dark edge (Text Outline and Outline Color), at least a pixel thick even at 0.
--
--     player.Draw(saved, sample)            the panel, in its window (windows.List.player); sample while
--                                           organizing, made up so that it shows at its full size
--     player.Read(sample)                   the player as the panel shows them, or nil while there is
--                                           none to show (zoning, or no job yet)
--     player.Max(current, percent, known)   the most HP or MP to measure a bar by (below)
--     player.HasMp(mp, mpp, maxMp, main, sub)   whether the character has MP to show
--     player.JobWords(main, level, sub, subLevel, levels, slash)   'PUP75' and '/WAR37', as written;
--                                           without levels 'PUP' and '/WAR', without the slash 'WAR37'
--     player.DrawCast(saved, organizing)    the cast bar, in its own window (windows.List.cast): the
--                                           player's own cast (owncast), or a made-up one while organizing
--     player.CastWanted(organizing)         whether the cast bar has anything to draw (else skip DrawCast)
--
-- The cast bar is drawn as the panel is, with no window round it: one bar (frames.Bars) in the party's
-- cast colour, the spell's name under its left end and the time left under its right, with the dark
-- edge, and the shade round them. Interrupted, the bar is red and says Interrupted a moment; completed,
-- it stays full a moment, and then it fades out as it goes. Player Scale sizes it too.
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
local owncast = require('owncast')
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
local jobGap = 6          -- between the job and the HP bar
local margin = 2          -- round the whole, for the dark edge
local shadowReach = 3     -- how far right of and below a bar its shadow goes
local tpMost = 3000       -- a full TP bar
local tpReady = 1000      -- where TP can be used, and changes colour
local onBarFit = 0.75     -- On The Bar: the bars at least this share of the numbers' size tall inside
local onBarInset = 2      -- and the words this far in from each end of a bar's inside
local stackLine = 0.9     -- Stacked: the support job starts this share of the job's size under it
local stackLeast = 0.6    -- and the two are made no smaller than this share, to fit
local shadeOver = 2       -- the shade reaches this far above and below the bars' inside (the caps)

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

local function JobPart(job, level, before, levels, main)
    local abbr = game.JobAbbr(job)
    if abbr == nil then
        return main and '???' or ''
    end
    if levels ~= false and type(level) == 'number' and level > 0 then
        return ('%s%s%d'):format(before, abbr, level)
    end
    return before .. abbr
end

-- levels false leaves the levels out, slash false the slash before the support job (stacked)
function player.JobWords(main, level, sub, subLevel, levels, slash)
    return JobPart(main, level, '', levels, true), JobPart(sub, subLevel, slash == false and '' or '/', levels, false)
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

-- The job's words, made again when a job, a level or how they are written changes, and measured again
-- when they or their size or font do
local job = { main = -1, mainLevel = -1, sub = -1, subLevel = -1, levels = nil, slash = nil, showSub = nil,
    words = '', subWords = '', mainWidth = 0, subWidth = 0, mainKept = { }, subKept = { } }
-- The room the job is given: at least as wide as a wide job's written the same way (MNK75 and /MNK37,
-- less what is left out), so the bars do not move with a level, and no wider than that asks
local reserve = { main = '', sub = '', mainKept = { }, subKept = { } }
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

-- The width of words at a size, in the names' font (pushed here): measured only when asked again with
-- other words, size or font
local function Measure(kept, words, face, file, size)
    if kept.words ~= words or kept.size ~= size or kept.face ~= file then
        kept.words, kept.size, kept.face = words, size, file
        if words == '' then
            kept.width = 0
        else
            imgui.PushFont(face, size)
            kept.width = TextSize(words)
            imgui.PopFont()
        end
    end
    return kept.width
end

-- The job's two parts side by side or one over the other, and the room they take: in a row, the two
-- together; stacked, the wider
local function Room(stacked, main, sub)
    if stacked then return math.max(main, sub) end
    return main + sub
end

local drawing = { saved = nil, line = nil }
local panelHeight = nil -- the panel's height as last drawn, for the cast bar's first place above it

local function DrawContent()
    local saved, shown = drawing.saved, drawing.line
    local settings = saved.player
    local style = options.Style(saved)
    local factor = frames.Scale(style) * Percent(settings.scale[1])
    local nameFace, valueFace = fonts.Get(style.nameFont), fonts.Get(style.valueFont)
    local nameScale, valueScale = Percent(style.nameSize), Percent(style.valueSize)
    local showJob = settings.showJob[1]
    local stacked = settings.jobLayout == 'stacked'
    local showSub = settings.showSubJob[1]
    local levels = settings.showLevels[1]
    local showLabels = settings.showLabels[1]
    local onBar = settings.numberPlace == 'on'
    local barGap = settings.barGap[1]

    -- the bars, in order: MP left out only while there is none to have and it is to be left out then
    local withMp = shown.hasMp or settings.showMp == 'always'
    kinds[2], kinds[3] = withMp and 'mp' or 'tp', withMp and 'tp' or nil
    local count = withMp and 3 or 2

    -- sizes, in the layout's pixels: the numbers and labels, and the bars, as tall inside as the
    -- numbers need where they are written on them
    local valueUnits, jobUnits = valueSize * valueScale, nameSize * nameScale
    local labelUnits, subUnits = valueUnits * labelShare, jobUnits * subShare
    local inside = settings.barHeight[1]
    if onBar then inside = math.max(inside, valueUnits * onBarFit) end
    local width = settings.barWidth[1]
    local frameHeight = inside * frameShare
    local insideTopUnits, insideBottom = inside * insideTop, inside * (insideTop + 1)

    -- down the panel: the numbers and labels over the bars' lower edge, or in the middle of them
    local valueTop, labelTop, textBottom
    if onBar then
        local middle = (insideTopUnits + insideBottom) / 2
        valueTop, labelTop = middle - valueUnits / 2, middle - labelUnits / 2
        textBottom = insideBottom
    else
        valueTop = insideBottom - valueUnits * overlap
        labelTop = valueTop + (valueUnits - labelUnits) * 0.8
        textBottom = valueTop + valueUnits
    end

    -- the job: in a row its two parts on one line, stacked one over the other, made smaller as far as
    -- it takes for the two to fit beside what is under them (never below stackLeast)
    local jobRoom, jobTop, jobHeight = 0, 0, 0
    local mainPx, subPx = 0, 0
    local nameFile = nameFace or theme.Get().FontFile or ''
    if showJob then
        if job.main ~= shown.main or job.mainLevel ~= shown.mainLevel or job.sub ~= shown.sub or job.subLevel ~= shown.subLevel
                or job.levels ~= levels or job.slash ~= not stacked or job.showSub ~= showSub then
            job.main, job.mainLevel, job.sub, job.subLevel = shown.main, shown.mainLevel, shown.sub, shown.subLevel
            job.levels, job.slash, job.showSub = levels, not stacked, showSub
            job.words, job.subWords = player.JobWords(shown.main, shown.mainLevel, shown.sub, shown.subLevel, levels, not stacked)
            if not showSub then job.subWords = '' end
            reserve.main, reserve.sub = player.JobWords(2, 75, showSub and 2 or 0, 37, levels, not stacked)
        end
        -- beside the numbers and the bars' frames, or on the bar beside the bars' inside alone
        local blockTop = onBar and insideTopUnits - shadeOver or 0
        local blockBottom = onBar and insideBottom + shadeOver or textBottom
        local mainUnits, subUnitsNow = jobUnits, subUnits
        if stacked and job.subWords ~= '' then
            local tall = jobUnits * stackLine + subUnits
            local fit = math.max(stackLeast, math.min(1, (blockBottom - blockTop) / tall))
            mainUnits, subUnitsNow = jobUnits * fit, subUnits * fit
            jobHeight = mainUnits * stackLine + subUnitsNow
        else
            jobHeight = mainUnits
        end
        jobTop = (blockTop + blockBottom - jobHeight) / 2
        mainPx, subPx = mainUnits * factor, subUnitsNow * factor
        job.mainWidth = Measure(job.mainKept, job.words, nameFace, nameFile, mainPx)
        job.subWidth = Measure(job.subKept, job.subWords, nameFace, nameFile, subPx)
        local wide = Room(stacked, Measure(reserve.mainKept, reserve.main, nameFace, nameFile, mainPx),
            Measure(reserve.subKept, reserve.sub, nameFace, nameFile, subPx))
        jobRoom = math.max(wide, Room(stacked, job.mainWidth, job.subWidth)) / factor + jobGap
    end

    -- the panel from the highest thing drawn to the lowest: under the bars, from the frames' tops to the
    -- numbers' feet; on the bars, from their inside (and caps) to their shadow, the art's empty rows above
    -- and below left out, so it is as short as the bars
    local highest = math.min(onBar and insideTopUnits - shadeOver or 0, showJob and jobTop or 0)
    local top = margin - highest
    local left = margin + jobRoom
    local barsRight = left + count * width + (count - 1) * barGap
    local totalWidth = barsRight + margin + shadowReach
    local bottom = math.max(onBar and insideBottom + shadowReach or math.max(textBottom, frameHeight + shadowReach),
        showJob and jobTop + jobHeight or 0)
    room[1], room[2] = math.ceil(totalWidth * factor), math.ceil((top + bottom + margin) * factor)
    panelHeight = room[2]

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

    -- the widgets' shade, round what is drawn: from the job's words, or the first bar, to the last bar,
    -- and from the bars' inside, or the job, to the numbers, or the job
    local jobRight = left - jobGap
    local shadeLeft = showJob and jobRight - Room(stacked, job.mainWidth, job.subWidth) / factor or left
    local shadeTop = math.min(insideTopUnits - shadeOver, showJob and jobTop or insideTopUnits)
    local shadeBottom = math.max(onBar and insideBottom + shadeOver or textBottom, showJob and jobTop + jobHeight or 0)
    windows.Shade(math.floor(x + shadeLeft * factor), math.floor(y + (top + shadeTop) * factor),
        math.ceil(x + barsRight * factor), math.ceil(y + (top + shadeBottom) * factor))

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

    -- the words, each with the theme's dark edge
    local edge = math.max(1, math.floor(outlinedText.Edge() * factor + 0.5))
    local dark = draw.Packed(outlinedText.EdgeColor(), 1)
    local textColor = theme.Get().TextColor
    local text = draw.Packed(textColor, 1)
    local labelY = math.floor(y + (top + labelTop) * factor)
    local valueY = math.floor(y + (top + valueTop) * factor)
    local inset = onBar and onBarInset or 0 -- on the bar, the words a little in from the inside's ends

    if showLabels then
        imgui.PushFont(nameFace, labelUnits * factor)
        for index = 1, count do
            local place = places[index]
            draw.Text(math.floor(x + (place.body.left + inset) * factor), labelY, text, labels[kinds[index]], edge, dark)
        end
        imgui.PopFont()
    end

    local valuePx = valueUnits * factor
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
            local right = math.floor(x + (places[index].body.right - inset) * factor)
            draw.Text(right - math.floor(wide + 0.5), valueY, color and draw.Packed(color, 1) or text, words, edge, dark)
        end
    end
    imgui.PopFont()

    if showJob then
        -- right up to the HP bar: in a row the job, then the support job smaller, their feet level;
        -- stacked, each line against the bar, the support job under the job
        local right = math.floor(x + jobRight * factor)
        local jobY = math.floor(y + (top + jobTop) * factor)
        local mainLeft, subLeft, subY
        if stacked then
            mainLeft = right - math.floor(job.mainWidth + 0.5)
            subLeft = right - math.floor(job.subWidth + 0.5)
            subY = math.floor(jobY + mainPx * stackLine)
        else
            subLeft = right - math.floor(job.subWidth + 0.5)
            mainLeft = subLeft - math.floor(job.mainWidth + 0.5)
            subY = math.floor(jobY + (mainPx - subPx) * 0.8)
        end
        imgui.PushFont(nameFace, mainPx)
        draw.Text(mainLeft, jobY, text, job.words, edge, dark)
        imgui.PopFont()
        if job.subWords ~= '' then
            imgui.PushFont(nameFace, subPx)
            draw.Text(subLeft, subY, text, job.subWords, edge, dark)
            imgui.PopFont()
        end
    end

    list:PopClipRect()
end

-- The cast bar
local castWindow = windows.List.cast
local castLift = 6           -- at first, the cast bar this far above the panel's first place
local castPanel = 30         -- the panel's height at a scale of 100, where it has not been drawn
local castPlace = { { } }
local castBars = { { fraction = 0 } }
local castRoom = { 0, 0 }
local castDrawing = { saved = nil, cast = nil }
local castTimerKept = { }
local interruptedWords = 'Interrupted'

local function DrawCastContent()
    local saved, cast = castDrawing.saved, castDrawing.cast
    local settings = saved.player
    local style = options.Style(saved)
    local factor = frames.Scale(style) * Percent(settings.scale[1])
    local nameFace, valueFace = fonts.Get(style.nameFont), fonts.Get(style.valueFont)
    local valueUnits = valueSize * Percent(style.valueSize)
    local inside, width = settings.castHeight[1], settings.castWidth[1]
    local frameHeight = inside * frameShare
    local insideTopUnits, insideBottom = inside * insideTop, inside * (insideTop + 1)
    -- the words under the bar, over its lower edge, as the panel's numbers are
    local textTop = insideBottom - valueUnits * overlap
    local textBottom = textTop + valueUnits
    local top, left = margin, margin
    castRoom[1] = math.ceil((margin + width + shadowReach + margin) * factor)
    castRoom[2] = math.ceil((top + math.max(textBottom, frameHeight + shadowReach) + margin) * factor)

    -- at first, in the middle just above where the panel is at first
    local pos = settings.castPos
    if pos[1] == -1 and pos[2] == -1 then
        local display = imgui.GetIO().DisplaySize
        local below = panelHeight or math.ceil(castPanel * factor)
        pos[1] = math.floor(((display.x or display[1]) - castRoom[1]) / 2)
        pos[2] = math.floor((display.y or display[2]) * 0.78 - below / 2 - castLift * factor - castRoom[2])
        imgui.SetWindowPos(castWindow.name, pos)
    end

    local x, y = imgui.GetCursorScreenPos()
    imgui.Dummy(castRoom)
    x, y = math.floor(x), math.floor(y)

    local list = imgui.GetWindowDrawList()
    local display = imgui.GetIO().DisplaySize
    clipMax[1], clipMax[2] = display.x or display[1], display.y or display[2]
    list:PushClipRect(clipMin, clipMax, false)
    draw.Use(list)

    local place = frames.BarPlace(castPlace[1], left, top, width, inside)
    windows.Shade(math.floor(x + place.body.left * factor), math.floor(y + (top + insideTopUnits - shadeOver) * factor),
        math.ceil(x + place.body.right * factor), math.ceil(y + (top + textBottom) * factor))

    local interrupted = cast.ended == 'interrupted'
    local bar = castBars[1]
    bar.fraction = math.max(0, math.min(1, cast.progress or 0))
    bar.color = interrupted and frames.Colors.interrupted or frames.Colors.cast
    place.color = bar.color
    frames.Bars(castPlace, castBars, 1, style, x, y, factor)

    local edge = math.max(1, math.floor(outlinedText.Edge() * factor + 0.5))
    local dark = draw.Packed(outlinedText.EdgeColor(), 1)
    local text = draw.Packed(theme.Get().TextColor, 1)
    local textY = math.floor(y + (top + textTop) * factor)
    local valuePx = valueUnits * factor
    local timerWide = 0
    if settings.castTime[1] and not interrupted and cast.timer ~= '' then
        local file = valueFace or theme.Get().FontFile or ''
        timerWide = Measure(castTimerKept, cast.timer, valueFace, file, valuePx)
        imgui.PushFont(valueFace, valuePx)
        draw.Text(math.floor(x + place.body.right * factor) - math.floor(timerWide + 0.5), textY, text, cast.timer, edge, dark)
        imgui.PopFont()
    end
    imgui.PushFont(nameFace, valuePx)
    draw.Text(math.floor(x + place.body.left * factor), textY, interrupted and draw.Packed(frames.Colors.interrupted, 1) or text,
        interrupted and interruptedWords or cast.name, edge, dark)
    imgui.PopFont()

    list:PopClipRect()
end

-- what is shown while organizing: Cure IV, filling over three seconds and starting again
local castSample = { kind = 'spell', name = 'Cure IV', progress = 0, timer = '', ended = nil }
local castSampleTenth = nil
local function CastSample(now)
    local elapsed = now % 3
    local tenth = math.floor((3 - elapsed) * 10 + 0.5)
    if tenth ~= castSampleTenth then castSampleTenth, castSample.timer = tenth, ('~%.1fs'):format(tenth / 10) end
    castSample.progress = elapsed / 3
    return castSample
end

local castShown = false
-- Whether the cast bar has anything to draw this frame: a cast, one fading out, or the sample
function player.CastWanted(organizing)
    return organizing or castShown or owncast.Active()
end

function player.DrawCast(saved, organizing)
    local settings = saved.player
    local cast
    if organizing then
        cast = CastSample(os.clock())
    else
        cast = owncast.Current(os.clock(), settings.castItems[1], settings.castRanged[1])
    end
    local wanted = cast ~= nil
    if wanted then
        castDrawing.cast = cast
    elseif not (castShown and castDrawing.cast ~= castSample and castDrawing.cast ~= nil and windows.Lingers(castWindow)) then
        castShown = false
        return
    end
    castShown = true
    castDrawing.saved = saved
    windows.Draw(castWindow, DrawCastContent, wanted)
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
