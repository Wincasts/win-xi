-- The box: a small window in the theme that says for a few seconds what the enemies about are doing,
-- a line for each. It is trigger's indicator, taken further: a line is known by whose it is and what
-- kind of thing it says, so that the end of a cast takes the place of its beginning rather than
-- joining it. It fades in as it appears and out as it goes, as winxi's windows do.
local bit = require('bit')
local imgui = require('imgui')
local window = require('winxi.window')
local text = require('winxi.text')
local fade = require('winxi.fade')
local anchor = require('winxi.anchor')
local game = require('winxi.game')
local theme = require('winxi.theme')
local fonts = require('winxi.fonts')
local bars = require('winxi.bars')
local castbar = require('winxi.castbar')
local organize = require('winxi.organize')
local shared = require('shared')

-- sample: switched on by the settings each frame they are drawn. The box is then shown with a line
-- of each kind to see it by, so that it can be put where it is wanted. It is shown so while organizing
-- (wxi's Organize) too, whatever the hiding rules, Lock Window and its fading say.
local box = { sample = false }

-- The side the window grows from, which stays where it is as what is said gets longer or shorter:
-- the choices there are, what winxi.anchor calls each, and how far along the window that side is.
-- The lines are set to that side too.
box.Grows = { 'Left', 'Center', 'Right' }
box.DefaultGrow = 'Center'
-- The side the lines are set to within the box (Align Lines): the same three, and to begin with the
-- side the box grows from
box.Aligns = box.Grows
local growModes = { Left = 'TopLeft', Center = 'TopCenter', Right = 'TopRight' }
local growShare = { Left = 0, Center = 0.5, Right = 1 }

-- Where the newest line is: at the bottom, the lines in the order they were said, or at the top, in
-- the order the other way about, the newest always in the same place under the top edge
box.Newests = { 'Bottom', 'Top' }
box.DefaultNewest = 'Bottom'

-- How each line is drawn. Sentence: the chat log's words in the kind's colour. Action First: the
-- enemy, the action and what has come of it, in three columns. Cast Bars: the enemy, then a bar in the
-- theme's Bar Texture filling as the cast goes, the action on it and the seconds left at its end. Slot
-- And Caption: a glyph of the kind in a slot, the action beside it and under it who does it, and at whom.
box.LineStyles = {
    { key = 'sentence', label = 'Sentence' },
    { key = 'action', label = 'Action First' },
    { key = 'bars', label = 'Cast Bars' },
    { key = 'slot', label = 'Slot And Caption' },
}
box.DefaultLineStyle = 'sentence'

-- Where a fresh install puts the box: the middle of the game's window, a sixth of the way down it.
-- Until imgui knows the window's size (the addon loaded with the game, before its first frame) the
-- box is put there at its first frame: placeLater is the settings it is to be put by then, until it is.
local placeLater = nil
function box.FirstPos(options)
    local io = imgui.GetIO()
    local display = io and io.DisplaySize
    local width = display and (display.x or display[1]) or 0
    local height = display and (display.y or display[2]) or 0
    placeLater = not (width > 0 and height > 0) and options or nil
    if placeLater ~= nil then
        options.pos = T{ 0, 0 }
    else
        options.pos = T{ math.floor(width / 2), math.floor(height / 6) }
    end
end

-- The lines up, the first said at the top: { key, text, color, till }, and for the styles that are
-- not a sentence what reader.lua knows of it (Follow). key is whose line it is and of what kind
-- (reader.lua's), or nil for one that stands alone. A line said again while it is up stays up longer,
-- and is not said twice; a line of the same key takes the old one's place. The last lines up stay in
-- the list after their time, for the window to fade out with: they go once it has.
local lines = { }

-- What has come of an action, in a word: after the action (Action First), at the bar's end (Cast
-- Bars), and as the caption with Show Enemy Name off (Slot And Caption)
local stateWords = {
    spell = { start = 'casting', done = 'cast' },
    skill = { start = 'readying', done = 'used' },
    ability = { start = 'using', done = 'used' },
}
local stoppedWords = { broken = 'interrupted', paralyzed = 'paralyzed', intimidated = 'intimidated' }
local kindNames = { } -- a kind -> what an action of it is called where its name is not known
for _, kind in ipairs(shared.kinds) do
    kindNames[kind.key] = kind.single
end

-- The words of a line as the styles that are not a sentence draw them, made once as it changes
local function Worded(line)
    local kind, phase = line.kind or 'ability', line.phase or 'done'
    local stopped = stoppedWords[phase]
    line.stopped = stopped ~= nil
    line.action = line.action or line.text
    local state = stopped or (stateWords[kind] or stateWords.ability)[phase] or 'used'
    local onTarget = (not stopped and line.target ~= nil) and (' on ' .. line.target) or ''
    line.state = state .. onTarget
    line.stateAlone = state
    line.captionAlone = state:sub(1, 1):upper() .. state:sub(2) .. onTarget
    -- under the action, who and at whom, and no more: what stopped it is said, and with no one to
    -- name the caption is what it is with Show Enemy Name off
    if line.actor == nil then
        line.caption = line.captionAlone
    elseif stopped then
        line.caption = line.actor .. ' is ' .. stopped
    else
        line.caption = line.actor .. onTarget
    end
end

-- What reader.lua knows of a line, kept with it: who, what, of what kind, how far on (phase: start,
-- done, broken, paralyzed or intimidated) and at whom. A cast begun remembers when, and the seconds it
-- is thought to take (winxi.castbar's), for its bar; its end or its breaking off takes its place, the
-- bar left full, or where it stopped.
local function Follow(line, info, now)
    if info == nil then
        return
    end
    local before = line.phase
    line.kind, line.actor = info.kind, info.actor or line.actor
    line.action = info.action or (before ~= nil and line.action) or kindNames[info.kind]
    if info.phase == 'start' then
        if before ~= 'start' or line.actionId ~= info.actionId or line.started == nil then
            line.started = now
            line.seconds = info.seconds or castbar.Seconds(info.kind, info.actionId)
        end
        line.target, line.fill = info.target, nil
    elseif info.phase == 'done' then
        line.target = info.target or (before == 'start' and line.target) or nil
        line.fill = nil
    else
        -- stopped: the bar stays where it had got to, or full where its time was not known
        local fill = 1
        if before == 'start' and line.started ~= nil and line.seconds ~= nil then
            fill = math.min(1, math.max(0, (now - line.started) / line.seconds))
        end
        line.target, line.fill = nil, info.fill or fill
    end
    line.phase, line.actionId, line.loop = info.phase, info.actionId, info.loop
    Worded(line)
end

-- key: whose line, and of what kind, or nil. color: a table of four, kept hold of (the setting's own).
-- info, for the styles that are not a sentence: { kind, phase, actor, action, target, actorId,
-- actionId }, read here and not kept hold of
function box.Say(key, words, color, seconds, info)
    local now = os.clock()
    local till = now + seconds
    for _, line in ipairs(lines) do
        if (key ~= nil and line.key == key) or line.text == words then
            line.text, line.color, line.till = words, color, till
            Follow(line, info, now)
            line.loop = nil
            return
        end
    end
    local line = { key = key, text = words, color = color, till = till }
    Follow(line, info, now)
    line.loop = nil -- the sample's bar fills over and over; a line said fills once
    lines[#lines + 1] = line
    -- no more lines than wanted: the oldest go
    local most = shared.app.options.maxLines[1]
    while #lines > most do
        table.remove(lines, 1)
    end
end

-- How many lines are up and still in their time
function box.Live()
    local now, live = os.clock(), 0
    for _, line in ipairs(lines) do
        if now < line.till then
            live = live + 1
        end
    end
    return live
end

local function ForgetLines()
    for index = #lines, 1, -1 do
        lines[index] = nil
    end
end
box.Forget = ForgetLines

-- A window as recast's is: the theme's, with nothing to it but its lines, as big as they are. It is
-- moved by dragging it, and does not take the keyboard or the controller from the game as it appears.
local windowName = 'mobcast.box'
local windowOpen = { true }
local windowFlags = bit.bor(ImGuiWindowFlags_NoDecoration, ImGuiWindowFlags_AlwaysAutoResize, ImGuiWindowFlags_NoSavedSettings,
    ImGuiWindowFlags_NoFocusOnAppearing or 0, ImGuiWindowFlags_NoNav or 0)
local windowSpacing = { 8, 4 }
local windowPadding = { 0, 0 }
local windowStyle = { alpha = 1, title = 'Mobcast' }
-- while organizing the box is labelled with the addon's name alone, and tracked where it is drawn. Its
-- place in the settings is the side it grows from, which winxi.anchor keeps: the top left corner organize
-- notes goes in a table of its own.
organize.SetLabels({ [windowName] = 'mobcast' })
local organizedAt = { 0, 0 }
-- Revert, on wxi's Organize bar: the side it grows from, kept in the settings, goes back where it was as
-- organizing started, and winxi.anchor takes it again from there
organize.Remember(function()
    local pos = shared.app.options.pos
    return { pos[1], pos[2] }
end, function(kept)
    local pos = shared.app.options.pos
    pos[1], pos[2] = kept[1], kept[2]
    anchor.Reset(windowName)
end)

-- What is shown with the settings open and nothing to say: a line of each kind, in its colour. The
-- styles that are not a sentence show a broken-off spell too, and the spell's bar fills over and
-- over (loop, its seconds), so that each can be judged.
local sampleLines = {
    { text = 'Mad Sheep readies Sheep Song.', kind = 'skill',
      info = { kind = 'skill', phase = 'start', actor = 'Mad Sheep', action = 'Sheep Song' } },
    { text = 'Goblin Smithy starts casting Fire on Tester.', kind = 'spell',
      info = { kind = 'spell', phase = 'start', actor = 'Goblin Smithy', action = 'Fire', target = 'Tester', seconds = 3, loop = 3 } },
    { text = 'Orcish Fighter uses Mighty Strikes.', kind = 'ability',
      info = { kind = 'ability', phase = 'done', actor = 'Orcish Fighter', action = 'Mighty Strikes' } },
    { text = 'Yagudo Acolyte\'s casting is interrupted.', kind = 'spell', notSentence = true,
      info = { kind = 'spell', phase = 'broken', actor = 'Yagudo Acolyte', action = 'Cure', fill = 0.4 } },
}
local sampleSentences = { } -- the sample as a sentence draws it: the lines before the broken-off one
local sampleColors = { } -- a kind -> the setting of its colour
for _, kind in ipairs(shared.kinds) do
    sampleColors[kind.key] = kind.color
end
for _, line in ipairs(sampleLines) do
    Follow(line, line.info, 0)
    if not line.notSentence then
        sampleSentences[#sampleSentences + 1] = line
    end
end

local shown = nil -- the lines drawn this frame, and what it fades out with after

local now = 0 -- the time of the frame being drawn

local function DrawSentences()
    -- each line to the side the window grows from: as far in as it is shorter than the longest
    local options = shared.app.options
    local share = growShare[options.align] or growShare[options.grow] or 0
    local left, widest = imgui.GetCursorPosX(), 0
    if share > 0 then
        for _, line in ipairs(shown) do
            widest = math.max(widest, (imgui.CalcTextSize(line.text)))
        end
    end
    imgui.PushStyleVar(ImGuiStyleVar_FramePadding, windowPadding)
    local first, last, step = 1, #shown, 1
    if options.newest == 'Top' then
        first, last, step = #shown, 1, -1
    end
    for index = first, last, step do
        local line = shown[index]
        if share > 0 then
            imgui.SetCursorPosX(left + (widest - imgui.CalcTextSize(line.text)) * share)
        end
        text.Outlined(line.text, line.color or (line.kind and options[sampleColors[line.kind]]))
    end
    imgui.PopStyleVar()
end

---------------------------------------------------------------------------------------------------
-- The styles that are not a sentence: each line measured, the room for all of them taken, and each
-- drawn there with imgui's draw list, its words with the theme's Text Outline
---------------------------------------------------------------------------------------------------

local list, edge, dark -- the window's draw list, the outline's width and its colour, this frame
local tint = { 1, 1, 1, 1 }
local room = { 0, 0 }
local cornerA, cornerB = { 0, 0 }, { 0, 0 }
local pointA, pointB, pointC, pointD = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 }
local softRed = { 1.00, 0.50, 0.45, 1.0 } -- what has come of a line broken off
local grey = { 0.55, 0.55, 0.55, 1.0 }    -- the name of what was broken off, and its bar
local SLOT_FILL = 0.55                    -- how solid the theme's background is in a slot
local DIM_BAR = 0.5                       -- how solid a bar is whose seconds are not known
local secondsSample = '~88.8s'            -- as wide as the seconds left get

-- The fonts pushed and not yet popped: DrawStyled pops any an error leaves behind
local pushes = 0
local function PushFont(face, size)
    imgui.PushFont(face, size)
    pushes = pushes + 1
end
local function PopFont()
    imgui.PopFont()
    pushes = pushes - 1
end

local function Round(value)
    return math.floor(value + 0.5)
end

-- How wide words are in a font at a size, and how tall a line of it is
local function Width(face, size, words)
    PushFont(face, size)
    local width = imgui.CalcTextSize(words)
    PopFont()
    return width
end
local function Height(face, size)
    PushFont(face, size)
    local _, height = imgui.CalcTextSize('A')
    PopFont()
    return height
end

-- A colour as imgui takes it, its own or with its red, green, blue and how solid it is given
local function Packed(color, r, g, b, a)
    tint[1], tint[2], tint[3], tint[4] = r or color[1], g or color[2], b or color[3], a or color[4]
    return imgui.GetColorU32(tint)
end

-- The theme's Text Color, dimmed: for who acts, beside what they do
local function Dimmed(color)
    return Packed(color, nil, nil, nil, color[4] * 0.7)
end

-- Words in a font at a size, with the edge
local function Words(face, size, x, y, packed, words)
    PushFont(face, size)
    text.Packed(list, x, y, packed, words, edge, dark)
    PopFont()
end

-- A line through words from x1 to x2 at y, with the edge under it
local function Strike(x1, x2, y, thickness, packed)
    pointA[1], pointA[2], pointB[1], pointB[2] = x1, y, x2, y
    if edge > 0 then
        list:AddLine(pointA, pointB, dark, thickness + 2 * edge)
    end
    list:AddLine(pointA, pointB, packed, thickness)
end

-- The lines in the order they are drawn, top to bottom
local function Order(options, count)
    if options.newest == 'Top' then
        return count, 1, -1
    end
    return 1, count, 1
end

-- How full a line's bar is, and the seconds left to write at its end (nil: what has come of it)
local function Fill(line)
    if line.stopped then
        return line.fill or 1, nil
    end
    if line.phase ~= 'start' then
        return 1, nil
    end
    local seconds, elapsed = line.seconds, now - (line.started or now)
    if line.loop ~= nil then
        seconds, elapsed = line.loop, now % line.loop
    end
    if seconds == nil or elapsed >= seconds then
        return 1, nil
    end
    return math.max(0, elapsed / seconds), ('~%.1fs'):format(seconds - elapsed)
end

-- Words with the seconds a cast has left after them, where Show Timer is on and they are known: the
-- words to draw, and the same with every figure a nought to measure by, so that the row keeps its
-- width as the seconds run down
local function Timed(line, options, words)
    if not options.showTimer[1] then
        return words, words
    end
    local _, seconds = Fill(line)
    if seconds == nil then
        return words, words
    end
    local timed = words .. ' ' .. seconds
    return timed, (timed:sub(1, #words) .. timed:sub(#words + 1):gsub('%d', '0'))
end

-- A glyph of the kind, centred on cx, cy, radius r: a diamond for a spell, a triangle for a
-- weaponskill, a disc for an ability; broken off, a cross over it
local function Glyph(kind, cx, cy, r, packed, stopped)
    if kind == 'spell' then
        pointA[1], pointA[2], pointB[1], pointB[2] = cx, cy - r, cx + r * 0.75, cy
        pointC[1], pointC[2], pointD[1], pointD[2] = cx, cy + r, cx - r * 0.75, cy
        list:AddQuadFilled(pointA, pointB, pointC, pointD, packed)
    elseif kind == 'skill' then
        pointA[1], pointA[2] = cx, cy - r
        pointB[1], pointB[2] = cx + r * 0.9, cy + r * 0.7
        pointC[1], pointC[2] = cx - r * 0.9, cy + r * 0.7
        list:AddTriangleFilled(pointA, pointB, pointC, packed)
    else
        pointA[1], pointA[2] = cx, cy
        list:AddCircleFilled(pointA, r * 0.8, packed, 16)
    end
    if stopped then
        local cross, thickness = Packed(softRed), math.max(1.5, r * 0.25)
        pointA[1], pointA[2], pointB[1], pointB[2] = cx - r, cy - r, cx + r, cy + r
        list:AddLine(pointA, pointB, cross, thickness)
        pointA[1], pointA[2], pointB[1], pointB[2] = cx - r, cy + r, cx + r, cy - r
        list:AddLine(pointA, pointB, cross, thickness)
    end
end

-- The colour of a line's kind: its own, or the setting of its kind's colour (the sample's)
local function KindColor(line, options)
    return line.color or options[sampleColors[line.kind] or 'abilityColor']
end

-- Action First: who (small, dimmed, to the right of its column), what (larger, in the Title Font and
-- the kind's colour), and what has come of it (small); broken off, what greyed and struck through and
-- what came of it in red
local function DrawActionFirst(options, look, face, titleFace, size, x, y)
    local alone = not options.showName[1]
    local nameSize, actionSize, stateSize = Round(size * 0.85), Round(size * 1.15), math.max(8, Round(size * 0.75))
    local nameHeight, actionHeight, stateHeight = Height(face, nameSize), Height(titleFace, actionSize), Height(face, stateSize)
    local gap, rowGap = Round(size * 0.5), windowSpacing[2]
    local nameColumn, actionColumn, stateColumn = 0, 0, 0
    for _, line in ipairs(shown) do
        line.nameWidth = alone and 0 or Width(face, nameSize, line.actor or '')
        line.actionWidth = Width(titleFace, actionSize, line.action)
        local measured
        line.stateShown, measured = Timed(line, options, line.state)
        line.stateWidth = Width(face, stateSize, measured)
        nameColumn = math.max(nameColumn, line.nameWidth)
        actionColumn = math.max(actionColumn, line.actionWidth)
        stateColumn = math.max(stateColumn, line.stateWidth)
    end
    local nameRoom = alone and 0 or nameColumn + gap
    local rowHeight = math.max(nameHeight, actionHeight, stateHeight)
    room[1] = nameRoom + actionColumn + gap + stateColumn
    room[2] = #shown * rowHeight + (#shown - 1) * rowGap
    imgui.Dummy(room)

    local textColor = look.TextColor
    local first, last, step = Order(options, #shown)
    local top = y
    for index = first, last, step do
        local line = shown[index]
        -- each set on the foot of the row, as words of different sizes sit on a line
        local foot = top + rowHeight
        if not alone then
            Words(face, nameSize, x + nameColumn - line.nameWidth, foot - nameHeight, Dimmed(textColor), line.actor or '')
        end
        local left = x + nameRoom
        local actionTop = foot - actionHeight
        if line.stopped then
            local packed = Packed(grey)
            Words(titleFace, actionSize, left, actionTop, packed, line.action)
            Strike(left - 1, left + line.actionWidth + 1, actionTop + actionHeight * 0.55, math.max(1, Round(size / 12)), packed)
            Words(face, stateSize, left + actionColumn + gap, foot - stateHeight, Packed(softRed), line.stateShown)
        else
            Words(titleFace, actionSize, left, actionTop, Packed(KindColor(line, options)), line.action)
            Words(face, stateSize, left + actionColumn + gap, foot - stateHeight, Packed(textColor), line.stateShown)
        end
        top = foot + rowGap
    end
end

-- Cast Bars: who (to the right of its column), then a bar tinted the kind's colour that fills as the
-- cast goes, the action on it at the left and the seconds left at the right. Done, the bar is full and
-- says so; broken off, it is grey where it stopped; with no seconds known it is full and dimmer.
local function DrawCastBars(options, look, face, titleFace, size, x, y)
    local alone = not options.showName[1]
    local nameSize, rightSize = Round(size * 0.9), math.max(8, Round(size * 0.8))
    local nameHeight, textHeight, rightHeight = Height(face, nameSize), Height(face, size), Height(face, rightSize)
    local gap, rowGap = Round(size * 0.5), windowSpacing[2]
    local pad, inside = Round(size * 0.45), Round(size * 0.2)
    local nameColumn, actionColumn, rightColumn = 0, 0, Width(face, rightSize, secondsSample)
    for _, line in ipairs(shown) do
        line.nameWidth = alone and 0 or Width(face, nameSize, line.actor or '')
        line.actionWidth = Width(face, size, line.action)
        line.stateWidth = Width(face, rightSize, line.stateAlone)
        nameColumn = math.max(nameColumn, line.nameWidth)
        actionColumn = math.max(actionColumn, line.actionWidth)
        rightColumn = math.max(rightColumn, line.stateWidth)
    end
    local nameRoom = alone and 0 or nameColumn + gap
    local barWidth = math.max(Round(size * 10), pad + actionColumn + gap + rightColumn + pad)
    local barHeight = textHeight + 2 * inside
    local rowHeight = math.max(nameHeight, barHeight)
    room[1] = nameRoom + barWidth
    room[2] = #shown * rowHeight + (#shown - 1) * rowGap
    imgui.Dummy(room)

    local textColor = look.TextColor
    local first, last, step = Order(options, #shown)
    local top = y
    for index = first, last, step do
        local line = shown[index]
        if not alone then
            Words(face, nameSize, x + nameColumn - line.nameWidth, top + (rowHeight - nameHeight) / 2, Dimmed(textColor), line.actor or '')
        end
        local left, barTop = x + nameRoom, top + (rowHeight - barHeight) / 2
        local fill, seconds = Fill(line)
        if not options.showTimer[1] then
            seconds = nil
        end
        local color = line.stopped and grey or KindColor(line, options)
        local solid = color[4]
        if not line.stopped and line.phase == 'start' and line.seconds == nil and line.loop == nil then
            solid = solid * DIM_BAR
        end
        tint[1], tint[2], tint[3], tint[4] = color[1], color[2], color[3], solid
        if not bars.Draw(list, left, barTop, barWidth, barHeight, fill, tint) then
            -- no Bar Texture to be had: a plain bar, its empty part dark
            cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, barTop, left + barWidth, barTop + barHeight
            list:AddRectFilled(cornerA, cornerB, Packed(look.BackgroundColor, nil, nil, nil, SLOT_FILL), barHeight / 4)
            cornerB[1] = left + barWidth * fill
            list:AddRectFilled(cornerA, cornerB, Packed(color, nil, nil, nil, solid), barHeight / 4)
        end
        local wordsTop = barTop + inside
        Words(face, size, left + pad, wordsTop, Packed(line.stopped and grey or textColor), line.action)
        local right = seconds or line.stateAlone
        local rightWidth = seconds ~= nil and Width(face, rightSize, seconds) or line.stateWidth
        Words(face, rightSize, left + barWidth - pad - rightWidth, barTop + (barHeight - rightHeight) / 2,
            Packed(line.stopped and softRed or textColor), right)
        top = top + rowHeight + rowGap
    end
end

-- Slot And Caption: a glyph of the kind in a slot of the theme's background edged in the kind's
-- colour, the action beside it in the text colour, and under it who does it and at whom in the kind's colour;
-- broken off, the action greyed and struck through and the caption in red. Each line to the side the
-- window grows from.
local function DrawSlots(options, look, face, titleFace, size, x, y)
    local alone = not options.showName[1]
    local captionSize = math.max(8, Round(size * 0.7))
    local textHeight, captionHeight = Height(face, size), Height(titleFace, captionSize)
    local slot = textHeight + captionHeight
    local gap, rowGap = Round(size * 0.4), windowSpacing[2]
    local timerGap = Round(size * 0.9)
    local widest = 0
    for _, line in ipairs(shown) do
        line.actionWidth = Width(face, size, line.action)
        line.captionShown = alone and line.captionAlone or line.caption
        line.captionWidth = Width(titleFace, captionSize, line.captionShown)
        line.wordsWidth = math.max(line.actionWidth, line.captionWidth)
        line.rowWidth = slot + gap + line.wordsWidth
        -- the seconds left, as big as the action, after the words and a little apart from them: the
        -- room kept is that of noughts, so that the row keeps its width as they run down
        line.timer = nil
        if options.showTimer[1] then
            local _, seconds = Fill(line)
            if seconds ~= nil then
                line.timer = seconds
                line.rowWidth = line.rowWidth + timerGap + Width(face, size, (seconds:gsub('%d', '0')))
            end
        end
        widest = math.max(widest, line.rowWidth)
    end
    room[1] = widest
    room[2] = #shown * slot + (#shown - 1) * rowGap
    imgui.Dummy(room)

    local share = growShare[options.align] or growShare[options.grow] or 0
    local textColor, back = look.TextColor, look.BackgroundColor
    local first, last, step = Order(options, #shown)
    local top = y
    for index = first, last, step do
        local line = shown[index]
        local color = KindColor(line, options)
        local left = x + (widest - line.rowWidth) * share
        cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, top, left + slot, top + slot
        list:AddRectFilled(cornerA, cornerB, Packed(back, nil, nil, nil, SLOT_FILL), 3)
        list:AddRect(cornerA, cornerB, Packed(color), 3, 0, 1.5)
        Glyph(line.kind, left + slot / 2, top + slot / 2, slot * 0.28, Packed(color), line.stopped)
        left = left + slot + gap
        local caption = line.captionShown
        if line.stopped then
            local packed = Packed(grey)
            Words(face, size, left, top, packed, line.action)
            Strike(left - 1, left + line.actionWidth + 1, top + textHeight * 0.55, math.max(1, Round(size / 12)), packed)
            Words(titleFace, captionSize, left, top + textHeight, Packed(softRed), caption)
        else
            Words(face, size, left, top, Packed(textColor), line.action)
            Words(titleFace, captionSize, left, top + textHeight, Packed(color), caption)
            if line.timer ~= nil then
                -- in the middle of the row's height, in the action's colour
                Words(face, size, left + line.wordsWidth + timerGap, top + (slot - textHeight) / 2, Packed(textColor), line.timer)
            end
        end
        top = top + slot + rowGap
    end
end

local styleDrawers = { action = DrawActionFirst, bars = DrawCastBars, slot = DrawSlots }

local function DrawStyled(drawStyle, options)
    local look = theme.Get()
    local face, size = imgui.GetFont(), imgui.GetFontSize()
    local titleFace = fonts.Get(look.TitleFontFile) or face
    list = imgui.GetWindowDrawList()
    edge = text.Edge() -- the theme's Text Outline
    dark = imgui.GetColorU32(text.EdgeColor())
    local x, y = imgui.GetCursorScreenPos()
    drawStyle(options, look, face, titleFace, size, x, y)
end

local function DrawLines()
    local options = shared.app.options
    local drawStyle = styleDrawers[options.lineStyle]
    if drawStyle == nil then
        DrawSentences()
        return
    end
    local ok, err = pcall(DrawStyled, drawStyle, options)
    while pushes > 0 do PopFont() end
    if not ok then error(err, 0) end
end

local function DrawContent()
    organize.Label(windowName)
    DrawLines()
    organize.Track(windowName, organizedAt)
end

local function Draw(sample)
    -- a line whose time is up goes, unless every line's is: those stay, to fade out
    local live = 0
    for _, line in ipairs(lines) do
        if now < line.till then
            live = live + 1
        end
    end
    if live > 0 then
        for index = #lines, 1, -1 do
            if now >= lines[index].till then
                table.remove(lines, index)
            end
        end
    elseif sample then
        -- the sample is what is shown with nothing to say
        ForgetLines()
    end
    local options = shared.app.options
    if #lines > 0 then
        shown = lines
    elseif sample then
        shown = styleDrawers[options.lineStyle] and sampleLines or sampleSentences
    end
    -- out of the way of what recast's window is: the chat log opened out, the map, an event, the
    -- interface hidden; not while organizing
    local organizing = organize.IsActive()
    if shown == nil or (not organizing and game.IsHidden(options.hide)) then
        return
    end

    -- wanted while there is something to say: after that it is drawn until it has faded out
    local wanted = live > 0 or sample
    local alpha = options.fadeInOut[1] and fade.Presence(windowName, wanted) or (wanted and 1 or 0)
    if organizing then
        alpha = 1
    end
    if alpha <= 0.01 then
        if not wanted then
            ForgetLines()
            shown = nil
        end
        return
    end

    -- where it is, kept in the settings, is where the side it grows from is: the left, the middle
    -- or the right of its top edge. winxi.anchor holds it there, told of it the first time.
    if placeLater == options then
        -- a fresh install loaded before the game's window had a size: put where it starts now
        box.FirstPos(options)
        anchor.Reset(windowName)
        if placeLater == nil then shared.app:Save() end
    end
    local pos = options.pos
    local mode = growModes[options.grow] or growModes[box.DefaultGrow]
    if anchor.Point(windowName) == nil then
        anchor.Set(windowName, mode, pos[1], pos[2])
    end

    imgui.SetNextWindowPos(pos, ImGuiCond_FirstUseEver)
    imgui.PushStyleVar(ImGuiStyleVar_ItemSpacing, windowSpacing)
    windowOpen[1] = true
    windowStyle.alpha, windowStyle.growFrom = alpha, mode
    local size = tonumber(options.fontSize[1]) or 0
    windowStyle.fontSize = size > 0 and size or nil
    windowStyle.locked = options.locked[1] and not organizing or nil
    windowStyle.clickThrough = windowStyle.locked
    window.Plain(windowName, windowOpen, windowFlags, DrawContent, windowStyle)
    imgui.PopStyleVar()

    -- dragged, or grown from another side now, it is somewhere else
    local x, y = anchor.Point(windowName)
    if x ~= nil then
        pos[1], pos[2] = x, y
    end
end

-- Other settings have been loaded: where the box is, is asked of them again
function box.Reset()
    anchor.Reset(windowName)
end

-- The settings' Position row has been changed: the box goes there, by the side it grows from (the
-- anchor is told afresh the next frame), and at once as imgui places it
function box.Move(options)
    anchor.Reset(windowName)
    imgui.SetWindowPos(windowName, options.pos)
end

-- The sample lines, said as if they were real: for /mobcast test and the settings' Test button. The
-- broken-off spell is said in the styles that are not a sentence.
function box.Test()
    local options = shared.app.options
    local sentence = styleDrawers[options.lineStyle] == nil
    for _, line in ipairs(sampleLines) do
        if not (sentence and line.notSentence) then
            box.Say(nil, line.text, options[sampleColors[line.kind]], options.seconds[1], line.info)
        end
    end
end

-- Once a frame, after the settings have been drawn
function box.Frame(time)
    now = time
    local sample = box.sample or organize.IsActive()
    if #lines > 0 or sample or shown ~= nil then
        Draw(sample)
    end
    box.sample = false
end

return box
