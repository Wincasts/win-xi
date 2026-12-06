-- frames: draws lines of bars. A list of members, of pets, or a target is a list of lines, and each
-- line is a name, an HP bar and a smaller MP bar with their figures, and TP as a figure alone, set out
-- the way XivParty, a party list addon for Windower 4 by Tylas, sets out its compact layout
-- (https://github.com/Tylas11/XivParty; its layouts/ffxi2.xml). The bars are that addon's images, in
-- assets/bars with its licence. What is XivParty's and is not here: its background, job icons and cursor;
-- its glow over a bar that changes; a mark for the quartermaster; and click-to-target behavior.
-- Status filtering and optional hover details are implemented locally. What is here and is not XivParty's: a soft
-- shadow under each bar, silver bookends at its ends, and circles for leaders.
--
--     frames.Draw(lines, kind, StatusTexture, style)
--
-- is called inside a window. It takes up the room the list needs and draws into it; buffs are drawn
-- beyond that room, beside the window. StatusTexture(id, useOwn) gives the texture for a status icon,
-- or nil, and whether it is one of winxi's own, which are narrower than they are tall.
--
-- kind is 'party' for the player's own party (its lines have buffs), 'alliance' or 'pets' for lines
-- without, and 'target' for a line whose HP figure is under its bar, level with the TP figure.
--
-- A line is a table of:
--     name, serverId           what is kept for a line between frames goes by its serverId
--     isInZone, zoneId         isInZone false for a member in another area: the line is their name and its
--     hp, hpp, mp, mpp, tp     mpp left out for a line with no MP bar, tp for one with no TP
--     hpText, mpText, tpText   a figure in words of the line's own, in place of the number
--     noMp                     the most MP they can have is none: a grey, full MP bar and no MP figure
--     plainHp                  an HP figure that keeps its colour however low the HP is
--     isPartyLeader, isAllianceLeader          a circle before the name, or two: yellow for the party, white for the alliance
--     isLevelSync              the level sync designee: a red circle at the line's right, as high as a leader's
--                              (the upper of an alliance leader's two)
--     isTarget, isSubTarget, isPartyTarget     native DAT cursor before the name; text markers on load failure
--     isPlayer, targetIndex, entity            for how far away they are: bars dim with distance
--     statusIds                their buffs
--     nameColor                the name's colour, where not the theme's text colour (a target's or an enemy's: its nameplate's, namecolors)
--     lockedOn                 a target the player is locked on to: brackets at either side of the window
--     letter                   a monster's spawn letter (as name writes it), in a badge after the name
--     tail                     words after the name and its letter (the Enemy List's ' > who it is on'),
--                              cut short or left out where the name and the letter leave too little room
--     cast                     a spell being cast (winxi.castbar's: name, progress 0 to 1, timer): its
--                              name in place of the line's, its progress in the HP bar, in the cast's
--                              colour, and its timer where the HP figure is; style.castPlace may put
--                              it elsewhere (below)
--     aggro                    the Enemy List's Show Aggro: 'you', 'ally' or 'other', a red square, a
--                              yellow triangle or a green circle before the name, the name after it
--
-- style says how (options.lua makes one from the settings), each left out for the usual:
--     scale, nameSize, valueSize, buffSize     percentages: of everything, and of each alone
--     buffSpacing, buffDistance                room between buff icons, and between them and the window
--     ffxivIcons               false for the game's own status icons in place of winxi's
--     hpOffset, mpOffset, tpOffset             { x, y } to move that figure from its place
--     targetHpOffset, distanceOffset           the same for a target's HP percentage and distance
--     bookends, tpFlash                        false to leave each out
--     tpColor                                  { r, g, b, a } for TP of 1000 and over, or nil for blue
--     bracketColor                             { r, g, b, a } for the lock-on brackets, or nil for white
--     nameFont, valueFont      a font file of C:\Windows\Fonts for the names or the values; nil or '' for the theme's
--     bookendOpacity                           0 to 100: how solid the bookends are (100 unless given)
--     barGlow                  0 to 100: how bright the light at the end of each fill is (none unless given)
--     barBackdrop              a colour for the empty part of the bars, over their back; nil for none
--     barFrame                 'capsule' or 'capsule_silver' for a capsule's rim in place of the texture's frame
--     barFrameOpacity          0 to 100: how solid that frame, or the texture's, is (100 unless given)
--     showMp, showTp           false to leave the MP or the TP figure out; the MP bar is drawn either way
--     nameChars                at most this many characters of a name, as well as what fits (nil: no limit)
--     trimLast                 true for a list that is the last thing in its window: its last line is
--                              then only as tall as what is on it
--     oneLine                  true for one row a line, about half as tall (oneLine below): the name in a
--                              column, the HP bar after it, no MP bar, and the figures in columns after the
--                              bar: HP, MP and TP for 'party' and 'pets', the HP figure and TP (a target's
--                              distance) for 'target', none for 'alliance'
--     castPlace                where a line's cast is drawn (the party lists' Cast Bar Place; nil is 'hp'):
--                              'hp' takes the HP bar and figure over, as above; 'mp' the MP bar and
--                              figure, the HP left as it is (a line with no MP bar, or on one line, as
--                              'hp'); 'line' a thin line along the HP bar's foot, nothing else changed;
--                              'beside' a small bar of its own outside the window, level with the line,
--                              the spell's name and the time on it, the line left as it is
--     castSide                 for 'beside': 'left', 'right' or 'opposite' (nil) the status icons; the
--                              other side where the screen has no room; a line's icons on the same side
--                              start beyond its bar
--     castName                 false to keep the line's own name during a cast (always so for 'beside')
--     barHeight, textHeight    percentages, for a 'target' list alone (the Enemy List's Bar Height and
--                              Name Size; nil, as options.Style leaves them, for 100): how tall the
--                              HP bar is and how large the name and figures are, on top of scale and
--                              nameSize/valueSize; the rows follow, only as tall as what is on them
--                              needs (Compact). Widths are unchanged.
--
-- Bars that stand alone, not on a line (the Player panel's), are drawn with the same art and the same
-- layers, shadows, caps and frame:
--
--     frames.BarPlace(place, x, y, width, inside)    fills place, a table the caller keeps, with a bar
--                              whose frame's top left is x, y in pixels at a scale of 100, width long, its
--                              inside inside high; its ends keep their shape however long it is
--     frames.Bars(places, bars, count, style, x, y, scale)
--                              draws the first count of them, their origin at x, y on screen, on the
--                              draw list draw.Use was given; each bar a table of fraction (0 to 1) and
--                              color, layer by layer as a list's bars are
--     frames.HpColor(percent)  the HP figure's colour at that percentage: nil for the text colour
--     frames.TpColor(style, into)   the colour of TP of 1000 and over this moment, pulsing or not, written into into
--     frames.Colors            hp, mp, noMp, cast, interrupted: what the bars are tinted
--     frames.Lines()           where the list last drawn put its lines: left, top, step, width, count
require('common')
local imgui = require('imgui')
local theme = require('winxi.theme')
local fonts = require('winxi.fonts')
local outlinedText = require('winxi.text')
local draw = require('draw')
local colors = require('colors')
local statusicons = require('winxi.statusicons')
local statustimes = require('winxi.statustimes')
local cursor = require('winxi.cursor')
local statuses = require('statuses')
local details = require('details')
local perf = require('perf')
local function TextSize(text)
    perf.Count('text measurements')
    return imgui.CalcTextSize(text)
end

local frames = { }

local castRange = 20.79       -- beyond this a member's bars are dimmed, and beyond targetRange dimmed further
local targetRange = 50
local beyondCastOpacity = 0.7    -- how much of a bar's colour is left beyond casting range
local beyondTargetOpacity = 0.45 -- and beyond targeting range, or where the distance is not known

-- A colour as XivParty's layouts write it
local function Hex(code)
    return { tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255, tonumber(code:sub(5, 6), 16) / 255, 1 }
end

local white = { 1, 1, 1, 1 }
local black = { 0, 0, 0, 1 }
local hpYellow = Hex('F3F37C') -- an HP figure below 75%
local hpOrange = Hex('F8BA80') -- below 50%
local hpRed = Hex('FC8182')    -- below 25%
-- A TP figure at 1000 and over is in the TP ready colour (style.tpColor, blue unless chosen), and
-- pulses between it and a lighter one, so that TP that can be used is noticed: there and back once
-- every tpPulsePeriod seconds. The lighter one is the colour two thirds of the way to white, or for
-- the blue, the light blue it has always pulsed to.
local tpFull = Hex('50B4FA')
local tpFullLight = Hex('C4E6FF')
local tpLightShare = 2 / 3
local tpPulsePeriod = 1.2
local tpPulse = { 0, 0, 0, 1 } -- the colour it is, for the list being drawn
local tpPulseBlend = 1          -- how far from the light blue towards the deeper one the pulse is this frame
local noMpGrey = { 0.55, 0.55, 0.55, 1 } -- the MP bar of a member with no MP to have: grey, and full
local castColor = Hex('A8B8FF') -- the HP bar of a member casting, filling as the cast goes
local interruptedColor = Hex('D83C3C') -- a cast interrupted, a moment (winplates' Interrupted)
-- A cast's colour: the interrupted one for the moment an interrupted cast is kept, the cast's otherwise
local function CastColor(cast)
    return cast.ended == 'interrupted' and interruptedColor or castColor
end

local barShadowReach = 3 -- how far below a bar its shadow goes
local hpColor, mpColor = Hex('FF9597'), Hex('FFFF9C') -- what the bars' images, which are grey, are tinted
frames.Colors = { hp = hpColor, mp = mpColor, noMp = noMpGrey, cast = castColor, interrupted = interruptedColor }

-- The HP figure's colour: the text colour (nil) at 75% and over, then yellow, orange and red
function frames.HpColor(percent)
    if percent < 25 then
        return hpRed
    elseif percent < 50 then
        return hpOrange
    elseif percent < 75 then
        return hpYellow
    end
    return nil
end

-- The bookends: a small silver cap at each end of a bar, as tall as the whole bar, frame and all, and
-- standing half on it, after the ones the bars of the game's own party list have. A cap is an image:
-- it shares the bar's front image, to the right of the front, so that the two are drawn as one batch.
local bookend = { width = 3.6, over = 1.8 } -- how wide a cap is, and how far past the bar's inside its frame goes, above and below
-- Rounded caps (after the game's own) are not on the bar's ends but beyond them, carrying the bar on: as
-- tall as its frame, which is edge past its inside above and below, and width times as wide as that. The
-- image is the left one; the right is the same turned about.
local rounded = { edge = 1.2, width = 0.55 }
local roundedStyles = { rounded = true, rounded_silver = true }

-- A capsule's rim, in place of the texture's frame: along the bar above and below its inside, as far out
-- as a rounded cap reaches, its outer part (outer of it) in the rim's dark colour and the rest in its
-- light one, as the rounded caps are. Where the caps are not rounded, its ends are closed square.
local capsuleFrames = {
    capsule = { dark = { 10 / 255, 52 / 255, 150 / 255, 1 }, light = { 40 / 255, 214 / 255, 1, 0.85 } },
    capsule_silver = { dark = { 40 / 255, 46 / 255, 60 / 255, 1 }, light = { 184 / 255, 194 / 255, 210 / 255, 0.85 } },
}
local capsuleOuter = 0.58

-- The light at the end of a fill: an image as tall as the fill's, brightest at its right edge, glow
-- times the frame's height long, drawn over the fill's end in white
local glowFile = 'bars/glow.png'
local glow = 0.55

-- The layout: where everything on a line is, from the line's top left, and how big, in pixels at a
-- scale of 100. It began as XivParty's own numbers, a fifth larger, without the job icon and cursor
-- that layout has to the left of the name: the name starts the line.
--
-- A bar is three images, a back, a fill and a front, tinted its colour. frame is where the back and
-- the front go; the fill starts at fill.x, on the frame's top and of its height, and is fill.width
-- long when the bar is full. body is the inside of the bar: its ends are where the bookends go, and
-- its bottom is what a line's height is reckoned from. figure is where the bar's value is written:
-- with alignRight its right end goes there. The front's image has the bar's cap in it as well:
-- frontPart is how far across the image the front itself goes, and cap the part that is the cap, as
-- left, top, right and bottom, each from 0 to 1.
local barTextureSets = { glass = true, detailed = true, crystal = true, satin = true, runic = true, classic = true, radiant = true,
    chrome = true, flat = true, segmented = true, ember = true,
    kingdom = true, magitek = true, aether = true, elven = true, gothic = true,
    enamel = true, enamel_rim = true, enamel_gradient = true, tube = true, tube_deep = true, glass_enamel = true }
local bookendFiles = {}  -- one to match each of winxi's window borders, by its name
for _, style in ipairs({ 'silver', 'bronze', 'ffxi', 'crystal', 'royal', 'obsidian', 'royal_silver', 'royal_platinum',
    'mythril', 'adaman', 'jade', 'amethyst', 'kingdom', 'magitek', 'aether', 'elven', 'gothic', 'rounded', 'rounded_silver' }) do
    bookendFiles[style] = 'bookends/' .. style .. '.png'
end
bookendFiles.obsidian_plain = bookendFiles.obsidian -- Plain Obsidian's border matches Obsidian's bookends
local wholeCap = { 0, 0, 1, 1 }
local barKinds = { 'hp', 'mp' }
local barTextureSet = false -- the set the bars' paths below were last made for: none yet (nil is the usual set)
local layout = {
    width = 163.2, rowHeight = 38.4,
    valueSize = 14.72, -- the HP, MP and TP figures are written at one size, in pixels as the names' is
    hp = { value = 'hp', color = hpColor,
           back = 'bars/hp_back.png', fillImage = 'bars/hp_fill.png', front = 'bars/hp_front.png',
           frame = { x = 18, y = 9.6, width = 132, height = 16.8 },
           frontPart = 220 / 226, cap = { 222 / 226, 0, 1, 14 / 28 },
           fill = { x = 22.8, width = 122.4 },
           body = { left = 21.6, top = 13.2, right = 146.4, bottom = 22.8 },
           figure = { x = 144, y = 4.8, alignRight = true } },
    mp = { value = 'mp', color = mpColor,
           back = 'bars/mp_back.png', fillImage = 'bars/mp_fill.png', front = 'bars/mp_front.png',
           frame = { x = 66, y = 21.6, width = 98.4, height = 14.4 },
           frontPart = 164 / 170, cap = { 166 / 170, 0, 1, 11 / 24 },
           fill = { x = 70.8, width = 88.8 },
           body = { left = 69.6, top = 25.2, right = 160.8, bottom = 32.4 },
           figure = { x = 158.4, y = 18, alignRight = true } },
    -- a target's HP figure, in place of the one above: under the bar, level with the TP figure (where a
    -- target's distance is), its right end at the bar's. A target's figures are moved by its own offsets.
    targetHpFigure = { x = 145.2, y = 21.6, alignRight = true },
    -- TP is a figure alone, to the left of the MP bar: in the same place on every line, the player's
    -- party, the other two and the pets alike, and level with the MP bar
    tp = { value = 'tp', figure = { x = 67.2, y = 21.6, alignRight = true } },
    name = { x = 0, y = 0, size = 18.4 }, -- as much of it as fits before the HP bar's right end
    zone = { x = 163.2, y = 16.8, size = 18.4, maxChars = 16 }, -- its right end goes at x
    -- the buffs run leftwards from the window's edge, sixteen at most; gap is between the two, whatever the scale
    buffs = { y = 6, size = 24, gap = 4, most = 16 },
}

-- One-line rows (style.oneLine): each line is a single row, about half as tall. The name has a column
-- of its own at the left, nameRight long; the HP bar follows it, bar = { x, length }, drawn as the
-- Player panel's bars are (frames.BarPlace), its ends keeping their shape however short it is; and
-- after the bar, as many figure columns as the kind has, each right-aligned at its end so the figures
-- line up down the list: the party's and the pets' HP, MP and TP (a column left out where Show MP or
-- Show TP Values is off, and the window narrower), a target's HP percentage and its distance (where TP
-- goes), and none for the alliance's other two parties. There is no MP bar. Everything on a row is
-- centred on the name, which starts at the row's top: a taller row has it all lower by half the
-- difference. nudge is where a figure goes with its Value Offset at the default, so the defaults
-- written for two lines leave the figures in their columns and level with the name.
-- A level sync circle goes at the end of the name column, and the name gives it room.
local oneLine = {
    gap = 4,           -- between the bar's frame and the first column
    inside = 8.4,      -- how tall the bar's inside is
    middle = 9.6,      -- how far down a row of rowHeight 21.6 its middle is, the name's middle
    figureUp = 6.6,    -- how far above the middle a figure's top is
    zoneSize = 14.72,  -- an area's name, written after the name column at the figures' size
    party = { rowHeight = 26.4, nameRight = 80, bar = { 84, 60 },
              columns = { hp = 40, mp = 36, tp = 36 },
              nudge = { hp = { 7.2, 0 }, mp = { 2.4, 0 }, tp = { 3.6, 2.4 } } },
    target = { rowHeight = 21.6, nameRight = 96, bar = { 100, 68 },
               columns = { hp = 44, tp = 42 },
               nudge = { hp = { 0, 2.4 }, tp = { 3.6, 2.4 } } },
    alliance = { rowHeight = 21.6, nameRight = 92, bar = { 96, 72 } },
}
oneLine.pets = oneLine.party -- under the party, in its window: the same columns, the same width
local oneLineSets = { oneLine.party, oneLine.target, oneLine.alliance }
local figureKinds = { 'hp', 'mp', 'tp' }

-- Where a cast may be drawn (style.castPlace), anything else being 'hp'
local castPlaces = { hp = true, mp = true, line = true, beside = true }
-- Cast Bar Place's Line Under HP Bar: how thick the line is, at least minimum pixels
local castLine = { thick = 2.5, minimum = 2 }
-- Beside The Window: a bar of its own, width long, its inside inside high (its frame a little taller than
-- the HP bar's), gap from the window, its middle level with the line's HP bar; the spell's name and the
-- time written over it, text tall, pad in from the inside's ends. Made once its place (sidePlace),
-- after BarPlace, and its frame's height (sideFrameHeight).
local sideCast = { width = 86, inside = 11, gap = 4, text = 13.2, pad = 2.4 }
local sidePlace, sideFrameHeight = nil, 0

-- What is being drawn: set by Draw and by each member's turn, and read by the helpers below
local scale = 1
local itemX, itemY = 0, 0 -- the top left of the member being drawn, on screen
local textColor = white   -- the theme's
local valueScale = 1      -- how much larger or smaller than the layout's the HP, MP and TP figures are
local nameScale = 1       -- and the names
local buffScale = 1       -- and the buff icons
local buffSpacing = 0     -- the room between one buff icon and the next
local ownIcons = true     -- winxi's status icons, where it has one, in place of the game's
local bookends = true     -- whether the bars have caps
local bookendFile = nil   -- separate ornamental cap, or the selected bar's atlas
local bookendAlpha = 1    -- how solid the caps are, 0 to 1
local roundedCaps = false -- whether the caps are rounded, beyond the bar's ends
local glowAlpha = 0       -- how bright the light at a fill's end is, 0 to 1
local backdropColor = nil -- the empty part of a bar's colour, or nil to leave its back as it is
local capsuleFrame = nil  -- the capsule's rim (capsuleFrames), or nil for the texture's own frame
local frameAlpha = 1      -- how solid the frame is, 0 to 1
local valueOffsets = { }  -- hp, mp, tp -> { x, y }: how far that figure is moved from its place, if at all
local outlined = true     -- whether the names and figures have winxi's dark edge
local nameChars = nil     -- how much of a name is written, where it is not the layout's own
local activeStyle = {}
local rowHeight = layout.rowHeight
-- The one-line set the list being drawn or measured uses (oneLine), or nil for two lines; where its
-- name goes; how wide its lines are; and how far down a row the jobs are written while rearranging
local single = nil
local namePlace = layout.name
local lineWidth = layout.width
local jobsY = layout.buffs.y
-- The two-line layout in use: layout itself, or for a 'target' list with Bar Height or Text Height
-- (style.barHeight, style.textHeight) a compact one made from it (Compact below); and those two as
-- factors, 1 for every other list
local lay = layout
local rowBar, rowText = 1, 1
-- The room a status icon has, size tall in the layout's units, shared between the icon and the
-- duration under it: how tall each is, the duration Duration Text Size of the icon. The rows are as tall
-- with durations as without: the icons are smaller. The duration 0 when none are written.
local function DurationSplit(style, size)
    if not style.showDurations then return size, 0 end
    local icon = math.floor(size * 100 / (100 + (tonumber(style.durationSize) or 45)) + 0.5)
    return icon, size - icon
end
-- A row's height before status rows: the two lines' or the one-line set's
local function BaseRow()
    return single and single.rowHeight or lay.rowHeight
end
-- How far from a one-line row's top and bottom its status icons keep
local oneLineIconMargin = 1.2
local function RowHeight(style, kind)
    if kind == 'party' or kind == 'target' or kind == 'pets' then
        local size = layout.buffs.size * (style.buffSize or 100) / 100
        local rows = math.max(1, math.min(2, style.buffRows or 1))
        if rows > 1 then
            -- two rows of icons: the row as tall as they are, one line or two
            if single then
                return math.max(single.rowHeight, rows * size + (rows - 1) * 2 + 2 * oneLineIconMargin)
            end
            return math.max(lay.rowHeight, layout.buffs.y + rows * size + (rows - 1) * 2 + 3)
        end
    end
    return BaseRow()
end

-- The figure columns of a one-line set, for the figures shown: each figure's right end, and the line's
-- width, the last column's end (or, with none, the bar's, past its caps). Nothing is made: the places
-- are the set's own.
local function Columns(set, showMp, showTp)
    local columns = set.columns
    local right = set.bar[1] + set.bar[2]
    if columns == nil then
        return right + oneLine.gap
    end
    right = right + oneLine.gap
    for _, kind in ipairs(figureKinds) do
        local width = columns[kind]
        if width and (kind == 'hp' or (kind == 'mp' and showMp) or (kind == 'tp' and showTp)) then
            right = right + width
            set.figures[kind].x = right + set.nudge[kind][1]
        end
    end
    return right + 2
end

-- A size percentage as a factor, held to the settings' range: 1 where there is none
local function RowFactor(value, low, high)
    if type(value) ~= 'number' or value ~= value then return 1 end
    return math.max(low, math.min(high, value)) / 100
end

-- The compact places for a set (or the two-line layout) and the two factors: made once each (below)
local Compact = nil

-- Which set a style and kind call for, and so where the name goes and how wide the lines are. Bar
-- Height and Text Height are a 'target' list's alone (the Enemy List sets them); at 100 the places
-- are the usual ones themselves.
local function UseLine(style, kind)
    single = style.oneLine and (oneLine[kind] or oneLine.alliance) or nil
    lay = layout
    rowBar, rowText = 1, 1
    if kind == 'target' then
        rowBar, rowText = RowFactor(style.barHeight, 25, 150), RowFactor(style.textHeight, 50, 150)
        if rowBar ~= 1 or rowText ~= 1 then
            if single then single = Compact(single, rowBar, rowText) else lay = Compact(layout, rowBar, rowText) end
        end
    end
    namePlace = single and single.name or layout.name
    lineWidth = single and Columns(single, style.showMp ~= false, style.showTp ~= false) or layout.width
    jobsY = single and single.name.y or layout.buffs.y
end

-- An image, by its file or the number of a texture, at a place in the layout's units; u2, if given,
-- is how far across the image the part to draw goes, from its left (0 to 1)
local function Image(image, x, y, width, height, color, alpha, u2, u1)
    local handle = type(image) == 'number' and image or draw.Texture(image)
    if not handle or width == 0 then
        return
    end

    local left, top = itemX + x * scale, itemY + y * scale
    draw.Image(handle, left, top, left + width * scale, top + height * scale, draw.Packed(color or white, alpha or 1), u1 or 0, 0, u2, 1)
end

local outlineEdge = 1     -- how thick winxi's dark edge is, for this list
local outlinePacked = 0   -- and its colour

-- The size of font on screen for text of a size in the layout
local function FontSize(size)
    return size * scale
end

-- A line of text at a place in the layout's units, in the font in use: the font is pushed by whoever
-- writes a run of text of one size. With width, the text's own, its right end goes at x.
local function Write(text, x, y, color, width)
    local left = math.floor(itemX + x * scale - (width or 0))
    local top = math.floor(itemY + y * scale)
    if outlined then
        draw.Text(left, top, draw.Packed(color or textColor, 1), text, outlineEdge, outlinePacked)
    else
        draw.Text(left, top, draw.Packed(color or textColor, 1), text)
    end
end

-- Names cut short, kept: by how many characters, then by name
local trimmed = { }
local trimmedCount = 0

local function Trimmed(text, maxChars)
    if maxChars == nil or #text <= maxChars then
        return text
    end

    local byLength = trimmed[maxChars]
    if byLength == nil then
        byLength = { }
        trimmed[maxChars] = byLength
    end
    local short = byLength[text]
    if short == nil then
        -- targets come and go: start afresh now and then rather than keep every name ever seen
        if trimmedCount > 256 then
            trimmed, trimmedCount = { [maxChars] = { } }, 0
            byLength = trimmed[maxChars]
        end
        short = text:sub(1, math.max(1, maxChars - 1)) .. '...'
        byLength[text] = short
        trimmedCount = trimmedCount + 1
    end
    return short
end

-- A name as much of it as fits in room pixels, in the font and size pushed: all of it if it fits, or
-- as many of its first letters as fit with '...' after them. At least one letter, whatever the room.
local ellipsis = '...'

local function Fitted(text, room)
    if TextSize(text) <= room then
        return text
    end
    local low, high = 1, #text - 1
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        if TextSize(text:sub(1, middle) .. ellipsis) <= room then
            low = middle
        else
            high = middle - 1
        end
    end
    return text:sub(1, low) .. ellipsis
end

-- An area's name as it is written, in brackets and cut short, by the area's number: the game's own
-- name for it, or with Short Zone Names its short form (the whole name where it has none), asked for
-- once each. False where the game has neither.
local zoneTexts = { [true] = { }, [false] = { } }

local function ZoneText(id, maxChars)
    local short = activeStyle.zoneAbbr == true
    local known = zoneTexts[short]
    local text = known[id]
    if text == nil then
        local resources = AshitaCore:GetResourceManager()
        local name = short and resources:GetString('zones.names_abbr', id)
        if type(name) ~= 'string' or name == '' then name = resources:GetString('zones.names', id) end
        text = (type(name) == 'string' and name ~= '') and Trimmed(('(%s)'):format(name), maxChars) or false
        known[id] = text
    end
    return text
end

-- What is kept for each line between frames, by member: each figure as it was last written, so that
-- it is only made into words and measured again when it changes
local animations = { }
local animationCount = 0
local lastFrame = os.clock() -- when a list was last drawn in a frame of its own
local displayWidth, displayHeight = nil, nil -- the screen's size, asked for once a frame

-- A line with no id yet (a member the game has not finished telling of) goes by its place in the
-- list: lines that shared one would be drawn with one another's bars.
local function Animation(member, index)
    local key = member.serverId
    if key == nil or key == 0 then
        key = -(4000 + index)
    end
    local state = animations[key]
    if state == nil then
        -- members come and go: start afresh now and then rather than keep every one ever seen
        if animationCount > 64 then
            animations, animationCount = { }, 0
        end
        state = { hp = { }, mp = { }, tp = { }, side = { } } -- side: a cast's bar beside the window
        animations[key] = state
        animationCount = animationCount + 1
    end
    return state
end

-- How far away a member is, as how strongly their bars are drawn: 1 within casting range, less within
-- targeting range, and less again beyond it or where the distance is not known.
-- A member made up to fill the list while it is being arranged is taken to be beside the player.
local function RangeOpacity(member)
    if member.isPlayer or (member.targetIndex == nil and member.isInZone) then
        return 1
    end
    local entity = member.entity
    if entity == nil or entity.Distance == nil then
        return beyondTargetOpacity
    end

    local distance = math.sqrt(entity.Distance)
    if distance <= castRange then
        return 1
    elseif distance <= targetRange then
        return beyondCastOpacity
    end
    return beyondTargetOpacity
end

-- The lines of the list being drawn: what is kept for each, and where each is on screen
local lineStates, lineY = { }, { }
local drawn = { left = 0, top = 0, step = 0, width = 0, count = 0 }

-- The layers of a bar, each drawn for every line before the next: a list is drawn a layer at a time
-- and not a line at a time, so that what is drawn with one image, or in one font, is drawn together.
-- Under a bar goes a soft shadow, down and to the right, to lift it off the window: the bar's own back
-- in black, twice, the further one fainter.
-- A bar's back or front over its frame, moved by dx, dy: the image stretched to the frame, or for a bar
-- standing alone (place.ends, BarPlace) in three, its ends place.ends long at the height's scale and the
-- middle stretched between. used is how far across the image the bar goes, cut how far each end is.
local function Framed(place, image, dx, dy, color, alpha, used, cut)
    local frame = place.frame
    local ends = place.ends
    if ends == nil then
        Image(image, frame.x + dx, frame.y + dy, frame.width, frame.height, color, alpha, used)
        return
    end
    local x, y, width, height = frame.x + dx, frame.y + dy, frame.width, frame.height
    ends = math.min(ends, width / 2)
    Image(image, x, y, ends, height, color, alpha, cut, 0)
    Image(image, x + ends, y, width - 2 * ends, height, color, alpha, used - cut, cut)
    Image(image, x + width - ends, y, ends, height, color, alpha, used, used - cut)
end

local function ShadowNear(place)
    Framed(place, place.back, 1.2, 1.8, black, 0.45, 1, place.backCut)
end

local function ShadowFar(place)
    Framed(place, place.back, 2.4, 3, black, 0.2, 1, place.backCut)
end

-- A line's bar is in the bar's own colour unless the line has another for it (bar.color)
local function Back(place, bar)
    Framed(place, place.back, 0, 0, bar.color or place.color, nil, 1, place.backCut)
end

local function Fill(place, bar, opacity)
    local frame, fill = place.frame, place.fill
    Image(place.fillImage, fill.x, frame.y, fill.width * bar.fraction, frame.height, bar.color or place.color, opacity)
end

-- The empty part of a bar, in a colour of its own: over the back and under the fill, on the bar's inside
local function Backdrop(place)
    local body = place.body
    draw.Rect(math.floor(itemX + body.left * scale + 0.5), math.floor(itemY + body.top * scale + 0.5),
        math.floor(itemX + body.right * scale + 0.5), math.floor(itemY + body.bottom * scale + 0.5), draw.Packed(backdropColor, 1))
end

-- The light at the end of a fill, over its last part: all of the image where the fill is longer than
-- it, and as much of its right end as fits where it is not
local function Glow(place, bar, opacity)
    local length = place.fill.width * bar.fraction
    if length <= 0 then
        return
    end
    local frame = place.frame
    local full = frame.height * glow
    local width = math.min(length, full)
    Image(glowFile, place.fill.x + length - width, frame.y, width, frame.height, white, glowAlpha * opacity, 1, 1 - width / full)
end

local function Front(place, bar)
    Framed(place, place.front, 0, 0, bar.color or place.color, frameAlpha, place.frontPart, place.frontCut)
end

-- A bar's two bookends. Each is the cap's image, put on whole pixels: at a scale of 100 that is the
-- image's own size, so it is drawn as it is, pixel for pixel, and at any other it is stretched to fit.
-- Every cap is the same whole number of pixels wide, wherever its bar's end falls.
local function Cap(texture, part, centre, top, bottom)
    local width = math.max(2, math.floor(bookend.width * scale + 0.5))
    local left = math.floor(itemX + centre * scale - width / 2 + 0.5)
    top, bottom = math.floor(itemY + top * scale + 0.5), math.floor(itemY + bottom * scale + 0.5)
    draw.Image(texture, left, top, left + width, bottom, draw.Packed(white, bookendAlpha), part[1], part[2], part[3], part[4])
end

-- The capsule's rim, on whole pixels: a band above and below the bar's inside, reaching as far out as a
-- rounded cap does, each its dark outer part and its light inner one; and, unless rounded caps close
-- them, the same at each end
-- How much of a rim edge pixels deep is its dark outer part
local function Outer(edge)
    return edge > 1 and math.max(1, math.min(edge - 1, math.floor(edge * capsuleOuter + 0.5))) or 0
end

-- A band of the rim, where it has room
local function Band(x1, y1, x2, y2, packed)
    if x2 > x1 and y2 > y1 then draw.Rect(x1, y1, x2, y2, packed) end
end

local function CapsuleRim(place)
    local body = place.body
    local top = math.floor(itemY + (body.top - rounded.edge) * scale + 0.5)
    local bottom = math.floor(itemY + (body.bottom + rounded.edge) * scale + 0.5)
    local inTop = math.floor(itemY + body.top * scale + 0.5)
    local inBottom = math.floor(itemY + body.bottom * scale + 0.5)
    local left = math.floor(itemX + body.left * scale + 0.5)
    local right = math.floor(itemX + body.right * scale + 0.5)
    -- each side its own, as it rounds: a rim of one pixel is all light, which shows; of more, at
    -- least one pixel of each
    top, bottom = math.min(top, inTop - 1), math.max(bottom, inBottom + 1)
    local above, below = Outer(inTop - top), Outer(bottom - inBottom)
    local dark, light = draw.Packed(capsuleFrame.dark, frameAlpha), draw.Packed(capsuleFrame.light, frameAlpha)
    Band(left, top, right, top + above, dark)
    Band(left, top + above, right, inTop, light)
    Band(left, inBottom, right, bottom - below, light)
    Band(left, bottom - below, right, bottom, dark)
    if not (bookends and roundedCaps) then
        local edge = inTop - top
        local outer = Outer(edge)
        Band(left - edge, top, left - edge + outer, bottom, dark)
        Band(left - edge + outer, top + above, left, bottom - below, light)
        Band(right + edge - outer, top, right + edge, bottom, dark)
        Band(right, top + above, right + edge - outer, bottom - below, light)
    end
end

-- A rounded cap at each end, beyond it: the left one with its flat side on the bar's left end, the right
-- turned about with its flat side on the right end. Both on whole pixels, of one width.
local function RoundedCaps(place, texture)
    local body = place.body
    local top = math.floor(itemY + (body.top - rounded.edge) * scale + 0.5)
    local bottom = math.floor(itemY + (body.bottom + rounded.edge) * scale + 0.5)
    local width = math.max(2, math.floor((bottom - top) * rounded.width + 0.5))
    local packed = draw.Packed(white, bookendAlpha)
    local left = math.floor(itemX + body.left * scale + 0.5)
    draw.Image(texture, left - width, top, left, bottom, packed, 0, 0, 1, 1)
    local right = math.floor(itemX + body.right * scale + 0.5)
    draw.Image(texture, right, top, right + width, bottom, packed, 1, 0, 0, 1)
end

-- the top and bottom of a cap are those of the bar's frame
local function Bookends(place)
    local texture = bookendFile and draw.Texture(bookendFile)
    if texture and roundedCaps then
        RoundedCaps(place, texture)
        return
    end
    local part = texture and wholeCap or place.cap
    texture = texture or draw.Texture(place.front)
    if not texture then
        return
    end
    local body = place.body
    local top, bottom = body.top - bookend.over, body.bottom + bookend.over
    Cap(texture, part, body.left, top, bottom)
    Cap(texture, part, body.right, top, bottom)
end

-- One layer of a bar, for every line that has the bar: every line in the area has an HP bar, and an
-- MP bar unless it has no MP to show (another player's pet)
local function Layer(count, kind, place, paint)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and (kind == 'hp' or state.hasMp) then
            itemY = lineY[index]
            paint(place, state[kind], state.opacity)
        end
    end
end

-- Every layer of a bar, from the bottom up, each by layer(count, kind, place, paint)
local function Layers(layer, count, kind, place)
    if activeStyle.barShadows ~= 'off' then layer(count, kind, place, ShadowNear) end
    if activeStyle.barShadows == nil or activeStyle.barShadows == 'full' then layer(count, kind, place, ShadowFar) end
    layer(count, kind, place, Back)
    if backdropColor then layer(count, kind, place, Backdrop) end
    layer(count, kind, place, Fill)
    if glowAlpha > 0 then layer(count, kind, place, Glow) end
    if frameAlpha > 0 then
        layer(count, kind, place, capsuleFrame and CapsuleRim or Front)
    end
    if bookends then
        layer(count, kind, place, Bookends)
    end
end

local function DrawBars(count, kind, place)
    Layers(Layer, count, kind, place)
end

-- A list's bars: the HP bar and the MP bar, or on one line the set's shorter HP bar alone
local function ListBars(count)
    if single then
        DrawBars(count, 'hp', single.hp)
    else
        DrawBars(count, 'hp', lay.hp)
        DrawBars(count, 'mp', layout.mp)
    end
end

-- Bars standing alone (frames.Bars): each its own place, drawn a layer at a time as a list's are
local alonePlaces, aloneBars = nil, nil
local function AloneLayer(count, _, _, paint)
    for index = 1, count do
        paint(alonePlaces[index], aloneBars[index], 1)
    end
end


-- A leader's mark: a circle in front of the name, where the name's first letter would be, in the
-- party's colour for a party's leader. An alliance's leader has two, one over the other: the
-- alliance's above and the party's below. Drawn in the names' font, whose size on screen is nameFont.
-- Returns how much room it took, in the layout's units, for the name to start after it.
local nameFont = 0
local nameFontFile = nil  -- the names' font, as chosen: a name is fitted again when it changes
local nameFace = nil      -- and its face, as imgui takes it, for the list being drawn
local valueFontFile = nil -- the values' font, as chosen: a value's width is measured again when it changes

local function Circle(x, y, radius, color)
    if outlined then
        draw.Circle(x, y, radius + outlineEdge, outlinePacked)
    end
    draw.Circle(x, y, radius, draw.Packed(color, 1))
end

local function DrawLeaderMarks(member)
    local name = namePlace
    local radius = nameFont * 0.19
    local centre = math.floor(itemX + name.x * scale) + radius + 1
    local top = math.floor(itemY + name.y * scale)

    if member.isAllianceLeader then
        -- a little smaller than one alone, and a little apart
        local small = nameFont * 0.17
        Circle(centre, top + nameFont * 0.26, small, colors.AllianceLeader)
        Circle(centre, top + nameFont * 0.78, small, colors.PartyLeader)
    else
        Circle(centre, top + nameFont * 0.52, radius, colors.PartyLeader)
    end
    return (2 * radius + 1 + nameFont * 0.22) / scale
end

-- A monster's letter after its name, as name writes it over the monster: a rounded box in the name's
-- colour, a little smaller than the name's letters, with the letter in the outline's dark cut into it
-- (and a pair of letters, past z, in a box half as wide again). Returns how wide it is, in pixels,
-- with the room before it; drawn only when left is given.
local badge = { size = 0.68, gap = 0.3, pair = 1.5, glyph = 0.8, rounding = 0.12 } -- of the names' font size
local dark = { 0, 0, 0, 1 }
local function LetterBadge(state, letter, left, top, color)
    local side = math.max(4, math.floor(nameFont * badge.size + 0.5))
    local width = #letter > 1 and math.floor(side * badge.pair + 0.5) or side
    local gap = math.max(2, math.floor(nameFont * badge.gap + 0.5))
    if left == nil then return gap + width end
    local x1 = math.floor(left + gap)
    local y1 = math.floor(top + (nameFont - side) * 0.55)
    local rounding = math.max(1, side * badge.rounding)
    if outlined then
        draw.Rect(x1 - outlineEdge, y1 - outlineEdge, x1 + width + outlineEdge, y1 + side + outlineEdge, outlinePacked, rounding + outlineEdge)
    end
    draw.Rect(x1, y1, x1 + width, y1 + side, draw.Packed(color, 1), rounding)
    local size = math.max(4, math.floor(side * badge.glyph + 0.5))
    imgui.PushFont(nameFace, size)
    if state.letterOf ~= letter or state.letterSize ~= size or state.letterFace ~= nameFontFile then
        state.letterOf, state.letterSize, state.letterFace = letter, size, nameFontFile
        state.letterWidth = TextSize(letter)
    end
    draw.Text(math.floor(x1 + (width - state.letterWidth) / 2), math.floor(y1 + (side - size) / 2),
        outlined and outlinePacked or draw.Packed(dark, 1), letter)
    imgui.PopFont()
    return gap + width
end

-- The level sync designee's mark: a red circle the size of a party leader's and as high, at the right
-- end of their line (on one line, at the end of the name's column); for an alliance's leader, as high
-- as the upper of their two. Returns how much room it took, in the layout's units.
local function DrawLevelSync(member)
    local radius = nameFont * 0.19
    local right = math.floor(itemX + (single and single.nameRight or lineWidth) * scale)
    local down = member.isAllianceLeader and 0.26 or 0.52
    Circle(right - radius - 1, math.floor(itemY + namePlace.y * scale) + nameFont * down, radius, colors.LevelSync)
    return (2 * radius + 1 + nameFont * 0.22) / scale
end

-- The Enemy List's Show Aggro (line.aggro): a mark before the name for who the enemy last acted on, a
-- red square for you ('you'), a yellow triangle for one of yours ('ally'), a green circle for anyone
-- else or no one yet ('other'); distinct shapes, so it does not hang on the colour alone. Each is
-- filled over a dark edge of at least a pixel (the theme's Text Outline where thicker), so it reads
-- over the game whatever the outline setting. Its box is aggroMark.size of the names' font, in the
-- name's middle, gap after it. Returns how much room it took, in the layout's units.
local aggroMark = { size = 0.56, gap = 0.28 } -- of the names' font size
local aggroColors = { you = { 0.93, 0.2, 0.2, 1 }, ally = { 1, 0.8, 0.15, 1 }, other = { 0.3, 0.85, 0.35, 1 } }
local function DrawAggro(aggro, x, y)
    local color = aggroColors[aggro]
    if color == nil then return 0 end
    local side = math.max(5, math.floor(nameFont * aggroMark.size + 0.5))
    local edge = outlineEdge
    local left = math.floor(itemX + x * scale) + edge
    local top = math.floor(itemY + y * scale + (nameFont - side) * 0.55)
    local right, bottom = left + side, top + side
    local dark, fill = draw.Packed(outlinedText.EdgeColor(), 1), draw.Packed(color, 1)
    if aggro == 'you' then
        draw.Rect(left - edge, top - edge, right + edge, bottom + edge, dark)
        draw.Rect(left, top, right, bottom, fill)
    elseif aggro == 'ally' then
        -- pointing up; its edge the triangle grown about its incentre, edge further out on every side
        local middle = left + side / 2
        local inner = side * 0.309 -- the inradius of a triangle as wide as it is tall
        local grow = (inner + edge) / inner
        local cy = bottom - inner
        draw.Triangle(middle, cy + (top - cy) * grow, middle + (right - middle) * grow, cy + (bottom - cy) * grow,
            middle + (left - middle) * grow, cy + (bottom - cy) * grow, dark)
        draw.Triangle(middle, top, right, bottom, left, bottom, fill)
    else
        local radius = side / 2
        draw.Circle(left + radius, top + radius, radius + edge, dark, 16)
        draw.Circle(left + radius, top + radius, radius, fill, 16)
    end
    return (side + 2 * edge + math.max(2, math.floor(nameFont * aggroMark.gap + 0.5))) / scale
end

-- A member's name after their leader's mark and the game's animated DAT cursor when selected.
-- Names retain blue/green selection colours. Text markers are the fallback if the DAT cannot load.
-- The theme's Cursor Style: a picture of winxi's in the cursor's place, in its Cursor Palette tinted
-- Cursor Color for the target, and its plain art tinted Subtarget Color for a subtarget or the party
-- cursor; Corners, no cursor but the corners
-- round the member's row (frames.Draw); Game Default, the game's.
local function DrawName(member, state)
    local name = namePlace
    -- a cast's spell in place of the name, unless Show Spell Name is off or the cast is beside the window
    local cast = member.cast
    local spell = cast and activeStyle.castName ~= false and activeStyle.castPlace ~= 'beside' and cast.name
    local full = Trimmed(spell or member.name or '???', nameChars)
    local x = name.x
    if member.isPartyLeader or member.isAllianceLeader then
        x = x + DrawLeaderMarks(member)
    end
    -- the name's room: up to the HP bar's right end, or on one line its own column, less the level
    -- sync circle's there
    local hpFrame = layout.hp.frame
    local right = single and single.nameRight or hpFrame.x + hpFrame.width
    if member.isLevelSync then
        local taken = DrawLevelSync(member)
        if single then right = right - taken end
    end
    if member.isInZone and member.hpp and member.hpp <= (activeStyle.lowHp or 0) and (activeStyle.lowHp or 0) > 0 then
        Write('!', x, name.y, hpRed)
        x = x + TextSize('! ') / scale
    end
    -- the Enemy List's aggro mark, before the name: the cursor stays where it was, before the mark
    local before = x
    if member.aggro then x = x + DrawAggro(member.aggro, x, name.y) end

    local mark, color = nil, nil
    if member.isSubTarget or member.isPartyTarget then
        mark, color = '> ', colors.Green
    elseif member.isTarget then
        mark, color = '>> ', colors.Blue
    end

    if mark and cursor.Style() ~= 'corners' then
        -- the height it is drawn at given, so a picture's size nearest it is the one drawn (smooth, not rough);
        -- a subtarget's or the party cursor's drawn from the plain art, so Subtarget Color reads true
        local sub = member.isSubTarget or member.isPartyTarget
        local handle, uv, picture = cursor.Get(nil, nil, nil, nameFont * cursor.Scale(), sub)
        if handle then
            -- Use the horizontal anc_s sprite, preserving the DAT's colours and aspect ratio.
            -- Cursor Size: grown about the middle of its right end, which stays by the name
            local height = nameFont * cursor.Scale()
            local width = height * uv[5] / uv[6]
            local left = math.floor(itemX + before * scale - width - 3 * scale)
            local top = math.floor(itemY + name.y * scale + (nameFont - height) / 2)
            local tint = picture and cursor.Tint(sub) or white
            draw.Image(handle, left, top, left + width, top + height, draw.Packed(tint, 1),
                uv[1], uv[2], uv[3], uv[4])
        else
            -- Text fallback overlays in the same place; selection never shifts the name.
            Write(mark, before, name.y, color, TextSize(mark))
        end
    end

    -- as much of the name as fits between where it starts and the end of its room, worked out
    -- again only when the name, its room, its mark or its font has changed
    local room = math.floor((right - x) * scale + 0.5)
    local letter = member.letter
    if letter then room = room - LetterBadge(state, letter) end
    if state.fitFrom ~= full or state.fitRoom ~= room or state.fitFont ~= nameFont or state.fitFace ~= nameFontFile then
        state.fitFrom, state.fitRoom, state.fitFont, state.fitFace = full, room, nameFont, nameFontFile
        state.fitted = Fitted(full, room)
        state.fittedWidth = nil
    end
    Write(state.fitted, x, name.y, color or member.nameColor)
    -- what follows the name and its letter (tail: who an enemy is on), in the room they leave, or left
    -- out where that is too little for it to be read; never in a spell's place
    local tail = not spell and member.tail or nil
    if letter or tail then
        state.fittedWidth = state.fittedWidth or TextSize(state.fitted)
    end
    local taken = state.fittedWidth
    if letter then
        taken = taken + LetterBadge(state, letter, math.floor(itemX + x * scale) + state.fittedWidth, math.floor(itemY + name.y * scale),
            color or member.nameColor or textColor)
    end
    if tail then
        local tailRoom = room - state.fittedWidth
        if tailRoom >= nameFont * 2 then
            if state.tailFrom ~= tail or state.tailRoom ~= tailRoom or state.tailFont ~= nameFont or state.tailFace ~= nameFontFile then
                state.tailFrom, state.tailRoom, state.tailFont, state.tailFace = tail, tailRoom, nameFont, nameFontFile
                state.tailFitted = Fitted(tail, tailRoom)
            end
            Write(state.tailFitted, x + taken / scale, name.y, color or member.nameColor)
        end
    end
end

-- A bar's figure, or for TP, which has no bar, the figure that is all there is of it. fontSize is the
-- size it is written at, which its width goes with. figure is where it goes, if not the bar's usual.
local function DrawFigure(place, member, kept, fontSize, figure)
    local kind = place.value
    local amount = (kind == 'hp' and member.hp) or (kind == 'mp' and member.mp) or (kind == 'tp' and member.tp) or -1

    -- kept.castOn: the line's cast is on this bar (the state loop in frames.Draw), its timer the figure
    local castOn = kept.castOn
    local color = nil
    if amount >= 0 then
        if kind == 'hp' and (member.plainHp or castOn) then
            color = nil
        elseif kind == 'hp' then
            color = frames.HpColor(member.hpp or 0)
        elseif kind == 'tp' and amount >= 1000 and not member.tpText then
            color = tpPulse
        end
    end

    -- a line may give a figure in its own words: a pet's HP is known only as a percentage
    local words = (castOn and member.cast.timer) or (kind == 'hp' and member.hpText) or (kind == 'mp' and member.mpText) or (kind == 'tp' and member.tpText)
    if not words then
        if kept.amount ~= amount then
            kept.amount = amount
            kept.words = amount < 0 and '?' or tostring(amount)
        end
        words = kept.words
    end

    figure = figure or place.figure
    local x, y = figure.x, figure.y
    local offset = valueOffsets[kind]
    if offset ~= nil then
        x, y = x + (tonumber(offset[1]) or 0), y + (tonumber(offset[2]) or 0)
    end

    local width = nil
    if figure.alignRight then
        if kept.measured ~= words or kept.fontSize ~= fontSize or kept.font ~= valueFontFile then
            kept.measured, kept.fontSize, kept.font, kept.width = words, fontSize, valueFontFile, TextSize(words)
        end
        width = kept.width
    end
    Write(words, x, y, color, width)
end

-- The durations under the icons: the width of each label in their font, measured once
local durationWidths, durationWidthsFont, durationWidthsFace = { }, nil, nil
local function DurationWidth(text, font, face)
    if durationWidthsFont ~= font or durationWidthsFace ~= face then
        durationWidths, durationWidthsFont, durationWidthsFace = { }, font, face
    end
    local width = durationWidths[text]
    if width == nil then
        width = TextSize(text)
        durationWidths[text] = width
    end
    return width
end
-- what a made-up member's icons have under them, whether each is an estimate, whether one you cast,
-- and its seconds: the third running out, to be seen blinking
local SAMPLE_TEXT = { '25m', '2m', '8', statustimes.Unknown }
local SAMPLE_ESTIMATE = { true, true, false, true }
local SAMPLE_MINE = { false, true, false, false }
local SAMPLE_SECONDS = { 1500, 120, 8, nil }
local cleanse = require('winxi.cleanse')
-- A mark in an icon's top right, for what can take its status off: a small dot of the kind's colour with
-- a dark border, the whole of it inside the icon
local function Mark(x, y, width, size, color)
    local radius = math.max(1, size * 0.065) * scale
    local border = math.max(0.75, size * 0.03) * scale
    local inset = math.max(1, size * 0.06) * scale
    local outer = radius + border
    local cx, cy = itemX + (x + width) * scale - inset - outer, itemY + y * scale + inset + outer
    draw.Circle(cx, cy, outer, draw.Packed(outlinedText.EdgeColor(), 1), 12)
    draw.Circle(cx, cy, radius, draw.Packed(color, 1), 12)
end
local seenOfId = { } -- how many of each status this member has had drawn, for the player's own repeats

-- A member's buffs, running leftwards: the first has its right edge at x; shift pixels further out
-- from the window either way (past a cast's bar beside it on their side)
local function DrawBuffs(member, x, StatusTexture, shift)
    if member.statusIds == nil or StatusTexture == nil then return end
    local ids = statuses.Select(member.statusIds, activeStyle)
    local buffs = layout.buffs
    local room = buffs.size * buffScale
    local y = buffs.y + (buffs.size - room) / 2
    if single then
        -- on one line: in a single row of icons, no taller than the row leaves them and in its middle;
        -- in two, from near its top, the row grown for them (RowHeight)
        if (activeStyle.buffRows or 1) <= 1 then
            room = math.min(room, single.rowHeight - 2 * oneLineIconMargin)
            y = (single.rowHeight - room) / 2
        else
            y = oneLineIconMargin
        end
    elseif lay ~= layout and (activeStyle.buffRows or 1) <= 1 then
        -- a compact two-line row (Bar Height, Text Height): a single row of icons no taller than it,
        -- kept inside it
        room = math.min(room, lay.rowHeight - 2 * oneLineIconMargin)
        y = math.min(buffs.y + (buffs.size - room) / 2, lay.rowHeight - oneLineIconMargin - room)
    end
    -- the icon and the duration under it share the room an icon has without one
    local size, textTall = DurationSplit(activeStyle, room)
    local windowLeft = imgui.GetWindowPos()
    local windowWidth = imgui.GetWindowSize()
    local distance = buffs.gap + (tonumber(activeStyle.buffDistance) or 0) * scale
    local direction, anchor, columns, capacity = statuses.Plan(activeStyle,
        itemX + x * scale - shift, windowLeft + windowWidth + distance + shift, displayWidth, size * scale, buffSpacing * scale)
    local start = (anchor - itemX) / scale
    x = start
    local shown = 0
    local iconCapacity = capacity
    if activeStyle.buffOverflow ~= false and #ids > capacity then iconCapacity = math.max(0, capacity - 1) end
    -- the durations under the icons, in Duration Font, as tall as Duration Text Size says
    local durationFont = textTall > 0 and FontSize(textTall) or nil
    local serverId = member.statusServerId or member.serverId
    local sample = type(serverId) == 'number' and serverId < 0
    if durationFont then
        -- in Duration Font
        imgui.PushFont(fonts.Get(activeStyle.durationFont), durationFont)
    end
    for seen in pairs(seenOfId) do seenOfId[seen] = nil end
    for _, id in ipairs(ids) do
        if shown >= iconCapacity then break end
        local texture, own = StatusTexture(id, ownIcons)
        if texture ~= nil then
            if shown > 0 and shown % columns == 0 then x = start; y = y + size + textTall + 2 end
            local width = own and size * statusicons.OwnAspect or size
            if direction == 'left' then x = x - width end
            local nth = (seenOfId[id] or 0) + 1
            seenOfId[id] = nth
            local text, estimate, mine, seconds
            if durationFont then
                if sample then
                    local which = shown % #SAMPLE_TEXT + 1
                    text, estimate, mine, seconds = SAMPLE_TEXT[which], SAMPLE_ESTIMATE[which], SAMPLE_MINE[which], SAMPLE_SECONDS[which]
                else
                    text, estimate, mine, seconds = statustimes.Text(serverId, id, nth)
                end
            end
            -- running out: the icon fades out and in, Low Time Warning's seconds from its end
            local low = tonumber(activeStyle.lowTime) or 0
            local alpha = (seconds ~= nil and low > 0 and seconds <= low) and statustimes.Blink() or nil
            Image(texture, x, y, width, size, nil, alpha, own and statusicons.OwnRight or nil, own and statusicons.OwnLeft or nil)
            -- what the player can take off: on a monster its buffs Dispel removes, on anyone else their
            -- debuffs Erase, a -na spell or a waltz removes
            -- With Only What You Can Remove, only where a spell the player can cast now does
            if activeStyle.removableMarks then
                local kind = cleanse.Kind(id)
                local wanted = member.isMonster and 'dispel' or 'cure'
                if kind == wanted and (not activeStyle.removableOnlyMine or cleanse.Can(id)) then
                    Mark(x, y, width, size, kind == 'dispel' and (activeStyle.dispelMarkColor or white) or (activeStyle.cureMarkColor or white))
                end
            end
            if text then
                -- its middle under the icon's: yours in Your Color, then an estimate in Estimate Color
                local color = textColor
                if mine then color = activeStyle.mineColor or textColor
                elseif estimate then color = activeStyle.estimateColor or textColor end
                Write(text, x + width / 2, y + size, color,
                    DurationWidth(text, durationFont, activeStyle.durationFont) / 2)
            end
            if details.Hover(itemX + x * scale, itemY + y * scale,
                itemX + (x + width) * scale, itemY + (y + size) * scale) then
                details.Status(id, (not sample and type(serverId) == 'number' and serverId > 0) and serverId or nil, nth)
            end
            x = direction == 'left' and x - buffSpacing or x + width + buffSpacing
            shown = shown + 1
        end
    end
    if activeStyle.buffOverflow ~= false and #ids > shown then
        -- Reserve the last status slot for the badge rather than covering HP/name text.
        if capacity > 0 then
            if shown > 0 and shown % columns == 0 then x = start; y = y + size + textTall + 2 end
            if direction == 'left' then x = x - size end
        else
            -- No external room at all: a compact badge in the otherwise empty lower-left corner.
            x, y = 0, single and single.figureY or lay.tp.figure.y
        end
        imgui.PushFont(nil, math.min(14, size * 0.6) * scale)
        Write('+' .. (#ids - shown), x, y, textColor)
        imgui.PopFont()
    end
    if durationFont then imgui.PopFont() end
end

-- How far down its row the lowest thing on a line is, in the layout's units: the line's height when
-- it is the last in its window. Never more than a row.
local function LineHeight(member, kind, showMp, showTp)
    local name = namePlace
    local bottom = name.y + name.size * nameScale

    if single then
        -- one line: the name, the bar and its shadow, the figures in the set's columns, or for a
        -- member elsewhere the area's name after the name's column
        if not member.isInZone then
            bottom = math.max(bottom, single.figureY + oneLine.zoneSize)
        else
            bottom = math.max(bottom, single.hp.body.bottom + barShadowReach)
            local columns = single.columns
            if columns then
                local valueHeight = layout.valueSize * valueScale
                local figures = single.figures
                local offset = valueOffsets.hp
                bottom = math.max(bottom, figures.hp.y + (offset and tonumber(offset[2]) or 0) + valueHeight)
                if columns.mp and showMp and member.mpp ~= nil and not member.noMp then
                    offset = valueOffsets.mp
                    bottom = math.max(bottom, figures.mp.y + (offset and tonumber(offset[2]) or 0) + valueHeight)
                end
                if columns.tp and showTp and member.tp ~= nil then
                    offset = valueOffsets.tp
                    bottom = math.max(bottom, figures.tp.y + (offset and tonumber(offset[2]) or 0) + valueHeight)
                end
            end
        end
    elseif not member.isInZone then
        -- the area's name is all there is under the member's own
        local zone = layout.zone
        bottom = math.max(bottom, zone.y + zone.size)
    else
        local valueHeight = layout.valueSize * valueScale
        local tpOffset = valueOffsets.tp
        local tpOffsetY = tpOffset and tonumber(tpOffset[2]) or 0

        local hp = lay.hp
        bottom = math.max(bottom, hp.body.bottom + barShadowReach)
        local offset = valueOffsets.hp
        local hpFigure = kind == 'target' and lay.targetHpFigure or hp.figure
        bottom = math.max(bottom, hpFigure.y + (offset and tonumber(offset[2]) or 0) + valueHeight)

        if member.mpp ~= nil then
            local mp = layout.mp
            bottom = math.max(bottom, mp.body.bottom + barShadowReach)
            if showMp and not member.noMp then
                local offset = valueOffsets.mp
                bottom = math.max(bottom, mp.figure.y + (offset and tonumber(offset[2]) or 0) + valueHeight)
            end
        end

        if showTp and member.tp ~= nil then
            local tp = lay.tp
            bottom = math.max(bottom, tp.figure.y + tpOffsetY + valueHeight)
        end
    end

    if kind == 'party' or kind == 'target' or kind == 'pets' then bottom = math.max(bottom, rowHeight > BaseRow() and rowHeight - 1.2 or 0) end
    return math.min(rowHeight, bottom + 1.2)
end

local room = { 0, 0 }
local clipMin, clipMax = { 0, 0 }, { 0, 0 }

-- A percentage as a multiplier: 1 where there is none, or none that makes sense
local function Percent(value)
    return (type(value) == 'number' and value > 0) and value / 100 or 1
end

local usual = { }

-- How much larger or smaller than the layout a style draws: for whatever else is drawn at the frames' size
function frames.Scale(style)
    return Percent((style or usual).scale)
end

local fullLine = { }

-- The figures' offsets: a target's own for its HP percentage and its distance (written where TP is),
-- the party's for every other list
local function UseOffsets(style, kind)
    if kind == 'target' then
        valueOffsets.hp, valueOffsets.mp, valueOffsets.tp = style.targetHpOffset, style.mpOffset, style.distanceOffset
    else
        valueOffsets.hp, valueOffsets.mp, valueOffsets.tp = style.hpOffset, style.mpOffset, style.tpOffset
    end
end

-- Maximum configured line geometry for a fully populated list, independent of current membership.
-- Used to reserve a stable alliance block above the fully expanded main party.
function frames.FullSize(count, kind, style)
    style = style or usual
    UseLine(style, kind)
    rowHeight = RowHeight(style, kind)
    nameScale, valueScale = Percent(style.nameSize) * rowText, Percent(style.valueSize) * rowText
    UseOffsets(style, kind)
    local full = fullLine
    full.isInZone, full.mpp, full.tp = true, 100, 1000
    -- The owner's pet is first; other members' pets have HP only and are always in-zone.
    if kind == 'pets' and count > 1 then full.mpp, full.tp = nil, nil end
    local last = LineHeight(full, kind, style.showMp ~= false, style.showTp ~= false)
    if kind ~= 'pets' then
        full.isInZone = false
        last = math.max(last, LineHeight(full, kind, style.showMp ~= false, style.showTp ~= false))
    end
    if style.trimLast == false then last = rowHeight end
    local factor = Percent(style.scale)
    return math.ceil(lineWidth * factor), math.ceil(((count - 1) * rowHeight + last) * factor)
end

local function ConfigureExtras(style, kind)
    activeStyle = style
    UseLine(style, kind)
    rowHeight = RowHeight(style, kind)
    castRange = style.castRange or 20.79
    targetRange = math.max(castRange, style.targetRange or 50)
    beyondCastOpacity, beyondTargetOpacity = style.nearOpacity or 0.7, style.farOpacity or 0.45
end

-- The compact places' HP bars (Compact), whose images follow the bar texture with the others'
local compactPlaces = { }

-- The bars' look: their texture, the caps at their ends, the light at a fill's end and the backdrop
local function ConfigureBars(style)
    bookendAlpha = math.max(0, math.min(100, tonumber(style.bookendOpacity) or 100)) / 100
    bookends = style.bookends ~= false and bookendAlpha > 0
    local capStyle = style.bookendStyle == 'match' and style.borderStyle or style.bookendStyle
    bookendFile = bookendFiles[capStyle]
    roundedCaps = roundedStyles[capStyle] == true
    glowAlpha = math.max(0, math.min(100, tonumber(style.barGlow) or 0)) / 100
    backdropColor = style.barBackdrop
    capsuleFrame = capsuleFrames[style.barFrame]
    frameAlpha = math.max(0, math.min(100, tonumber(style.barFrameOpacity) or 100)) / 100
    -- Only known sets can select asset paths; the original remains the fallback. The paths are made
    -- again only when the set changes.
    local textureSet = style.barTexture
    if textureSet ~= barTextureSet then
        barTextureSet = textureSet
        local textureRoot = barTextureSets[textureSet]
            and ('bars/' .. textureSet .. '/') or 'bars/'
        for _, kind in ipairs(barKinds) do
            local place = layout[kind]
            place.back = textureRoot .. kind .. '_back.png'
            place.fillImage = textureRoot .. kind .. '_fill.png'
            place.front = textureRoot .. kind .. '_front.png'
        end
        local hp = layout.hp
        for _, set in ipairs(oneLineSets) do
            set.hp.back, set.hp.fillImage, set.hp.front = hp.back, hp.fillImage, hp.front
        end
        sidePlace.back, sidePlace.fillImage, sidePlace.front = hp.back, hp.fillImage, hp.front
        for _, place in ipairs(compactPlaces) do
            place.back, place.fillImage, place.front = hp.back, hp.fillImage, hp.front
        end
    end
end

local function HoverMembers(members)
    for index, member in ipairs(members) do
        if details.Hover(itemX, lineY[index], itemX + room[1], lineY[index] + rowHeight * scale) then
            details.Member(member)
            break
        end
    end
end

-- The lock-on brackets: a [ at the left of the window and a ] at its right, wholly outside its frame
-- (the window's own rectangle, which its background and border fill): each a bar beside it, standing
-- out from it as far above and below as to the side, with a tick in along its top and bottom, so the
-- two enclose the frame without touching it. Over the theme's dark edge where text is outlined.
local bracket = { gap = 3, thick = 2, tick = 6 } -- in units of the frames, before scale
local function Bracket(x, top, bottom, inward, thick, tick, packed, grow)
    local outer = x - grow * inward
    local inner = x + (thick + grow) * inward
    local reach = x + (tick + grow) * inward
    draw.Rect(math.min(outer, inner), top - grow, math.max(outer, inner), bottom + grow, packed)
    draw.Rect(math.min(outer, reach), top - grow, math.max(outer, reach), top + thick + grow, packed)
    draw.Rect(math.min(outer, reach), bottom - thick - grow, math.max(outer, reach), bottom + grow, packed)
end
local function DrawBrackets(x, y, width, height, scale, color)
    local gap = math.floor(bracket.gap * scale + 0.5)
    local thick = math.max(1, math.floor(bracket.thick * scale + 0.5))
    local tick = math.max(thick + 1, math.floor(bracket.tick * scale + 0.5))
    local left, right = math.floor(x) - gap - thick, math.floor(x + width) + gap + thick
    local top, bottom = math.floor(y) - gap - thick, math.floor(y + height) + gap + thick
    for pass = 1, outlined and 2 or 1 do
        local edge = (outlined and pass == 1) and outlineEdge or 0
        local packed = edge > 0 and outlinePacked or draw.Packed(color, 1)
        Bracket(left, top, bottom, 1, thick, tick, packed, edge)
        Bracket(right, top, bottom, -1, thick, tick, packed, edge)
    end
end

-- The colour of TP of 1000 and over, blend of the way from the light shade to the TP ready colour,
-- or the colour itself without Flash TP When Ready
local function PulseColor(style, blend, into)
    local full = style.tpColor or tpFull
    local blue = math.abs(full[1] - tpFull[1]) + math.abs(full[2] - tpFull[2]) + math.abs(full[3] - tpFull[3]) < 0.002
    blend = style.tpFlash ~= false and blend or 1
    for channel = 1, 3 do
        local light = blue and tpFullLight[channel] or full[channel] + (1 - full[channel]) * tpLightShare
        into[channel] = light + (full[channel] - light) * blend
    end
    into[4] = 1
    return into
end

function frames.TpColor(style, into)
    local phase = (os.clock() % tpPulsePeriod) / tpPulsePeriod
    return PulseColor(style or usual, 0.5 - 0.5 * math.cos(phase * 2 * math.pi), into)
end

-- The HP art's measures, in its own pixels: 28 high, its inside rows 6 to 22 and 6 in from each end, the
-- fill 8 in from each end; the back 220 wide, the front 226 (its last six the cap). Each end keeps its
-- shape for 12 of them.
local art = { height = 28, top = 6, bottom = 22, side = 6, fillIn = 8, ends = 12, back = 220, front = 226 }

function frames.BarPlace(place, x, y, width, inside)
    local k = inside / (art.bottom - art.top)
    local frame, fill, body = place.frame or { }, place.fill or { }, place.body or { }
    place.frame, place.fill, place.body = frame, fill, body
    frame.x, frame.y, frame.width, frame.height = x, y, width, art.height * k
    fill.x, fill.width = x + art.fillIn * k, math.max(0, width - 2 * art.fillIn * k)
    body.left, body.top, body.right, body.bottom = x + art.side * k, y + art.top * k, x + width - art.side * k, y + art.bottom * k
    place.ends = art.ends * k
    place.backCut, place.frontCut = art.ends / art.back, art.ends / art.front
    place.frontPart, place.cap, place.color = layout.hp.frontPart, layout.hp.cap, hpColor
    return place
end

-- Each one-line set's places, made once: its name at the row's top, moved down by half of how much
-- taller than the shortest its row is; the HP bar about the name's middle; and its figures' places,
-- level with the name, their right ends set by Columns
for _, set in ipairs(oneLineSets) do
    local down = (set.rowHeight - 21.6) / 2
    local middle = oneLine.middle + down
    set.name = { x = 0, y = down, size = layout.name.size }
    local frameTop = middle - oneLine.inside / 2 - art.top * oneLine.inside / (art.bottom - art.top)
    set.hp = frames.BarPlace({ value = 'hp' }, set.bar[1], frameTop, set.bar[2], oneLine.inside)
    set.figureY = middle - oneLine.figureUp
    set.figures = { }
    for _, kind in ipairs(figureKinds) do
        local nudge = set.nudge and set.nudge[kind]
        set.figures[kind] = { x = 0, y = set.figureY + (nudge and nudge[2] or 0), alignRight = true }
    end
    Columns(set, true, true)
end
sidePlace = frames.BarPlace({ value = 'hp' }, 0, 0, sideCast.width, sideCast.inside)
sideFrameHeight = sidePlace.frame.height

-- Bar Height and Text Height (style.barHeight, style.textHeight; the Enemy List's): the places of a
-- 'target' list with the HP bar bar times as tall and the text text times as large, each row only as
-- tall as what is on it needs. Widths are left as they are. Made once for each set and pair of
-- factors, and kept: what a slider has been set to, a few dozen at most.
--
-- Two lines: the name at the top; the bar's inside starting as far up the name as before, in
-- proportion to the text, and bar times as tall; the figures under it as before, in proportion; the
-- row ending as far below them as before, in proportion. So a row is 28.8 * text + 9.6 * bar high.
local function CompactLines(bar, text)
    local hp, figure = layout.hp, layout.targetHpFigure
    local frame, body = hp.frame, hp.body
    local top = body.top * text
    local bottom = top + (body.bottom - body.top) * bar
    local figureY = bottom - (body.bottom - figure.y) * text
    local place = { value = 'hp', color = hp.color, back = hp.back, fillImage = hp.fillImage, front = hp.front,
        frame = { x = frame.x, y = top - (body.top - frame.y) * bar, width = frame.width, height = frame.height * bar },
        fill = hp.fill, frontPart = hp.frontPart, cap = hp.cap,
        body = { left = body.left, top = top, right = body.right, bottom = bottom },
        figure = { x = hp.figure.x, y = hp.figure.y * text, alignRight = true } }
    local compact = setmetatable({
        rowHeight = figureY + (layout.rowHeight - figure.y) * text,
        hp = place,
        targetHpFigure = { x = figure.x, y = figureY, alignRight = true },
        tp = { value = 'tp', figure = { x = layout.tp.figure.x, y = figureY, alignRight = true } },
    }, { __index = layout })
    return compact, place
end

-- One line: everything about the row's middle as before, in proportion to the text, and the bar's
-- inside bar times as tall; lower, the row taller, where the bar's frame would rise above the row's
-- top or its foot and shadow pass the row's
local function CompactRow(set, bar, text)
    local inside = oneLine.inside * bar
    local k = inside / (art.bottom - art.top)
    local middle = math.max((oneLine.middle + (set.rowHeight - 21.6) / 2) * text, art.height * k / 2)
    local compact = { nameRight = set.nameRight, bar = set.bar, columns = set.columns, nudge = set.nudge,
        rowHeight = math.max(set.rowHeight * text, middle + inside / 2 + barShadowReach + 1.2) }
    compact.name = { x = 0, y = middle - oneLine.middle * text, size = layout.name.size }
    local hp = layout.hp
    compact.hp = frames.BarPlace({ value = 'hp', back = hp.back, fillImage = hp.fillImage, front = hp.front },
        set.bar[1], middle - inside / 2 - art.top * k, set.bar[2], inside)
    compact.figureY = middle - oneLine.figureUp * text
    compact.figures = { }
    for _, kind in ipairs(figureKinds) do
        local nudge = set.nudge and set.nudge[kind]
        compact.figures[kind] = { x = 0, y = compact.figureY + (nudge and nudge[2] or 0) * text, alignRight = true }
    end
    Columns(compact, true, true)
    return compact, compact.hp
end

local compactMade, compactCount = { }, 0
Compact = function(base, bar, text)
    local made = compactMade[base]
    if made == nil then
        made = { }
        compactMade[base] = made
    end
    local key = bar * 1000 + text -- bar a hundredth at least, text under 10: one key a pair
    local compact = made[key]
    if compact == nil then
        if compactCount >= 64 then
            -- a slider dragged through many values: start afresh rather than keep them all
            compactMade, compactCount = { [base] = { } }, 0
            made = compactMade[base]
            for i = #compactPlaces, 1, -1 do compactPlaces[i] = nil end
        end
        local place
        if base == layout then compact, place = CompactLines(bar, text) else compact, place = CompactRow(base, bar, text) end
        made[key] = compact
        compactCount = compactCount + 1
        compactPlaces[#compactPlaces + 1] = place
    end
    return compact
end
frames.Compact = Compact -- for the checks: the places Bar Height and Text Height give

-- On the draw list draw.Use was last given; x, y the places' origin on screen, factor their scale
function frames.Bars(places, bars, count, style, x, y, factor)
    style = style or usual
    activeStyle = style
    scale = factor or 1
    ConfigureBars(style)
    local hp = layout.hp
    for index = 1, count do
        local place = places[index]
        place.back, place.fillImage, place.front = hp.back, hp.fillImage, hp.front
    end
    alonePlaces, aloneBars = places, bars
    itemX, itemY = math.floor(x), math.floor(y)
    Layers(AloneLayer, count, nil, nil)
    alonePlaces, aloneBars = nil, nil
end

-- A member in another area has that area's name where the bars would be: on one line after the
-- name's column, as much of it as fits before the line's end, fitted again only when it changes
local function Zones(members, count)
    if not single then
        local zone = layout.zone
        imgui.PushFont(nameFace, FontSize(zone.size))
        for index = 1, count do
            local member = members[index]
            local text = not member.isInZone and ZoneText(member.zoneId, zone.maxChars)
            if text then
                itemY = lineY[index]
                Write(text, zone.x, zone.y, nil, TextSize(text))
            end
        end
        imgui.PopFont()
        return
    end
    local size = FontSize(oneLine.zoneSize)
    local left = single.bar[1]
    local zoneRoom = math.floor((lineWidth - left) * scale + 0.5)
    imgui.PushFont(nameFace, size)
    for index = 1, count do
        local member = members[index]
        local text = not member.isInZone and ZoneText(member.zoneId, layout.zone.maxChars)
        if text then
            local state = lineStates[index]
            if state.zoneFrom ~= text or state.zoneRoom ~= zoneRoom or state.zoneFont ~= size or state.zoneFace ~= nameFontFile then
                state.zoneFrom, state.zoneRoom, state.zoneFont, state.zoneFace = text, zoneRoom, size, nameFontFile
                state.zoneFitted = Fitted(text, zoneRoom)
            end
            itemY = lineY[index]
            Write(state.zoneFitted, left, single.figureY)
        end
    end
    imgui.PopFont()
end

-- The figures, in the values' font pushed: where each place has it, a target's HP figure under its
-- bar; on one line each in its column, where the set has columns at all
local function Figures(members, count, kind, valueFont, showMp, showTp)
    if not single then
        local hpFigure = kind == 'target' and lay.targetHpFigure or nil
        for index = 1, count do
            local member, state = members[index], lineStates[index]
            if state.inZone then
                itemY = lineY[index]
                DrawFigure(lay.hp, member, state.hp, valueFont, hpFigure)
                -- a member with no MP has no MP figure, but the time left of a cast on their bar
                if state.hasMp and showMp and (not member.noMp or state.mp.castOn) then
                    DrawFigure(layout.mp, member, state.mp, valueFont)
                end
                if showTp and member.tp ~= nil then
                    DrawFigure(lay.tp, member, state.tp, valueFont)
                end
            end
        end
        return
    end
    local columns = single.columns
    if columns == nil then return end
    local figures = single.figures
    for index = 1, count do
        local member, state = members[index], lineStates[index]
        if state.inZone then
            itemY = lineY[index]
            DrawFigure(single.hp, member, state.hp, valueFont, figures.hp)
            if columns.mp and state.hasMp and showMp and not member.noMp then
                DrawFigure(layout.mp, member, state.mp, valueFont, figures.mp)
            end
            if columns.tp and showTp and member.tp ~= nil then
                DrawFigure(layout.tp, member, state.tp, valueFont, figures.tp)
            end
        end
    end
end

-- A line's bars, how full and in what colour, and where its cast goes (state.castAt, returned): place,
-- Cast Bar Place, but on the HP bar for a line with no MP bar to put it on (one line, or no MP at all).
-- kept.castOn says a figure is the cast's timer; side is the cast for a line or a bar of its own.
local function RowBars(member, state, place)
    local cast = member.cast
    local at = cast and place or nil
    if at == 'mp' and (single or not state.hasMp) then at = 'hp' end
    state.castAt = at
    state.hp.castOn, state.mp.castOn = at == 'hp', at == 'mp'
    local progress = cast and math.max(0, math.min(1, cast.progress or 0)) or 0
    if at == 'hp' then
        state.hp.fraction, state.hp.color = progress, CastColor(cast)
    else
        state.hp.fraction, state.hp.color = math.max(0, math.min(1, (member.hpp or 0) / 100)), nil
    end
    if state.hasMp then
        if at == 'mp' then
            -- a member with no MP has the cast on their grey bar all the same
            state.mp.fraction, state.mp.color = progress, CastColor(cast)
        elseif member.noMp then
            -- no MP to have is not an empty bar: it is a grey one, full
            state.mp.fraction, state.mp.color = 1, noMpGrey
        else
            state.mp.fraction, state.mp.color = math.max(0, math.min(1, (member.mpp or 0) / 100)), nil
        end
    end
    if at == 'line' or at == 'beside' then
        state.side.fraction, state.side.color = progress, CastColor(cast)
    end
    return at
end

-- Each line: where it is, how full its bars are, and where its cast goes (Cast Bar Place, place).
-- Returns whether any line is in another area, any cast a line, any a bar beside the window.
local function Rows(members, count, originY, place)
    local anyElsewhere, anyLine, anyBeside = false, false, false
    place = castPlaces[place] and place or 'hp'
    for index = 1, count do
        local member = members[index]
        local state = Animation(member, index)
        lineStates[index] = state
        lineY[index] = math.floor(originY + (index - 1) * rowHeight * scale)

        state.inZone = member.isInZone
        state.hasMp = member.mpp ~= nil
        state.iconShift = 0
        if state.inZone then
            state.opacity = RangeOpacity(member)
            local at = RowBars(member, state, place)
            anyLine = anyLine or at == 'line'
            anyBeside = anyBeside or at == 'beside'
        else
            state.castAt, state.hp.castOn, state.mp.castOn = nil, false, false
            anyElsewhere = true
        end
    end
    return anyElsewhere, anyLine, anyBeside
end

-- Line Under HP Bar: along the foot of the HP bar's inside, over the bar, a dark track the bar's length
-- and over it the cast's progress in its colour, castLine.thick pixels at a scale of 100 (2 at least)
local function CastLines(count)
    local body = (single and single.hp or lay.hp).body
    local thick = math.max(castLine.minimum, math.floor(castLine.thick * scale + 0.5))
    local left = math.floor(itemX + body.left * scale + 0.5)
    local right = math.floor(itemX + body.right * scale + 0.5)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and state.castAt == 'line' then
            local bottom = math.floor(lineY[index] + body.bottom * scale + 0.5)
            local side = state.side
            draw.Rect(left, bottom - thick, right, bottom, draw.Packed(black, 0.5 * state.opacity))
            local reach = left + math.floor((right - left) * side.fraction + 0.5)
            if reach > left then
                draw.Rect(left, bottom - thick, reach, bottom, draw.Packed(side.color, state.opacity))
            end
        end
    end
end

-- Beside The Window: the side the status icons grow from, for the list being drawn: Status Growth, as
-- DrawBuffs resolves it, or left where the jobs are written in their place; nil where there are none
local function IconSide(kind, StatusTexture, windowLeft, windowRight)
    if activeStyle.showJobs and (kind == 'party' or kind == 'alliance') then return 'left' end
    if StatusTexture == nil or (kind ~= 'party' and kind ~= 'pets' and kind ~= 'target') then return nil end
    local distance = layout.buffs.gap + (tonumber(activeStyle.buffDistance) or 0) * scale
    return statuses.Side(activeStyle, windowLeft - distance, windowRight + distance, displayWidth)
end

-- The beside bars' left on screen and how far below its line's top each frame's top is, in pixels
local sideX, sideTop = 0, 0
local function SideLayer(count, _, place, paint)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and state.castAt == 'beside' then
            itemY = lineY[index] + sideTop
            paint(place, state.side, state.opacity)
        end
    end
end

-- Each such cast a bar of its own (sideCast), drawn as the list's are, outside the window level with
-- its line's HP bar: on Cast Bar Side's side, Opposite Status Icons the one the icons are not on (the
-- right where there are none), the other where the screen has no room for it. On the icons' side it is
-- nearest the window and that line's icons start beyond it (state.iconShift). Over it the spell's name
-- from its left and the time left at its right, outlined as text over the game is.
local function SideCasts(members, count, kind, StatusTexture, valueFace)
    local windowLeft = imgui.GetWindowPos()
    local windowRight = windowLeft + imgui.GetWindowSize()
    local icons = IconSide(kind, StatusTexture, windowLeft, windowRight)
    local side = activeStyle.castSide
    if side ~= 'left' and side ~= 'right' then side = icons == 'left' and 'right' or (icons == 'right' and 'left' or 'right') end
    local width = sideCast.width * scale
    local gap = math.floor(sideCast.gap * scale + 0.5)
    if side == 'left' and windowLeft - gap - width < 0 and windowRight + gap + width <= displayWidth then
        side = 'right'
    elseif side == 'right' and windowRight + gap + width > displayWidth and windowLeft - gap - width >= 0 then
        side = 'left'
    end
    local shift = side == icons and gap + width or 0
    local hp = (single and single.hp or lay.hp).frame
    sideX = math.floor(side == 'right' and windowRight + gap or windowLeft - gap - width)
    sideTop = math.floor((hp.y + hp.height / 2 - sideFrameHeight / 2) * scale + 0.5)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and state.castAt == 'beside' then state.iconShift = shift end
    end

    local windowX = itemX
    itemX = sideX
    Layers(SideLayer, count, nil, sidePlace)
    itemX = windowX

    -- the time at the right end, in the values' font, then the name in the room left before it
    local body = sidePlace.body
    local size = FontSize(sideCast.text)
    local textDown = math.floor((sideFrameHeight - sideCast.text) / 2 * scale + 0.5)
    local dark = draw.Packed(outlinedText.EdgeColor(), 1)
    local light = draw.Packed(textColor, 1)
    local timeRight = math.floor(sideX + (body.right - sideCast.pad) * scale + 0.5)
    imgui.PushFont(valueFace, size)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and state.castAt == 'beside' then
            local kept, timer = state.side, members[index].cast.timer or ''
            if kept.timerOf ~= timer or kept.timerSize ~= size or kept.timerFace ~= valueFontFile then
                kept.timerOf, kept.timerSize, kept.timerFace = timer, size, valueFontFile
                kept.timerWidth = timer ~= '' and TextSize(timer) or 0
            end
            if timer ~= '' then
                draw.Text(timeRight - math.floor(kept.timerWidth + 0.5), lineY[index] + sideTop + textDown, light, timer, outlineEdge, dark)
            end
        end
    end
    imgui.PopFont()
    local nameLeft = math.floor(sideX + (body.left + sideCast.pad) * scale + 0.5)
    imgui.PushFont(nameFace, size)
    for index = 1, count do
        local state = lineStates[index]
        if state.inZone and state.castAt == 'beside' then
            local kept, name = state.side, members[index].cast.name or ''
            local room = timeRight - nameLeft - math.floor(kept.timerWidth + 0.5) - (kept.timerWidth > 0 and gap or 0)
            if kept.nameOf ~= name or kept.nameRoom ~= room or kept.nameSize ~= size or kept.nameFace ~= nameFontFile then
                kept.nameOf, kept.nameRoom, kept.nameSize, kept.nameFace = name, room, size, nameFontFile
                kept.fitted = name ~= '' and Fitted(name, room) or ''
            end
            draw.Text(nameLeft, lineY[index] + sideTop + textDown, light, kept.fitted, outlineEdge, dark)
        end
    end
    imgui.PopFont()
end

function frames.Draw(members, kind, StatusTexture, style)
    local count = #members
    if count == 0 then
        return
    end

    style = style or usual
    ConfigureExtras(style, kind)
    scale = Percent(style.scale)
    -- (Text Height, rowText, is 1 but for the Enemy List's)
    valueScale = Percent(style.valueSize) * rowText
    nameScale = Percent(style.nameSize) * rowText
    buffScale = Percent(style.buffSize)
    buffSpacing = tonumber(style.buffSpacing) or 0
    ownIcons = style.ffxivIcons ~= false
    ConfigureBars(style)
    UseOffsets(style, kind)
    outlined = outlinedText.Edge() > 0 -- the theme's Text Outline
    nameChars = style.nameChars
    local showMp, showTp = style.showMp ~= false, style.showTp ~= false
    textColor = theme.Get().TextColor


    -- once a frame, whichever list is drawn first: the others are drawn a moment later in the same one
    local now = os.clock()
    if now - lastFrame >= 0.004 or displayWidth == nil then
        lastFrame = now
        local display = imgui.GetIO().DisplaySize
        displayWidth, displayHeight = display.x, display.y

        -- where the pulse of a TP figure at 1000 and over has got to: 0 at the light blue, 1 at the
        -- deeper one, moving smoothly from one to the other and back
        local phase = (now % tpPulsePeriod) / tpPulsePeriod
        tpPulseBlend = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
    end

    -- the colour of such a figure for this list: pulsing, or kept at the TP ready colour
    PulseColor(style, tpPulseBlend, tpPulse)

    -- the room the list itself needs. The buffs go beyond it, beside the window.
    local windowX, windowY = imgui.GetCursorScreenPos()
    room[1] = math.ceil(lineWidth * scale)
    local lastHeight = rowHeight
    if style.trimLast then
        lastHeight = LineHeight(members[count], kind, showMp, showTp)
    end
    room[2] = math.ceil(((count - 1) * rowHeight + lastHeight) * scale)
    imgui.Dummy(room)

    -- a list laid out off screen to be measured needs its room and nothing else
    if windowX + room[1] < 0 or windowY + room[2] < 0 or windowX > displayWidth or windowY > displayHeight then
        return
    end

    -- the window's own list, so the list sits with the window among the others and fades with it,
    -- opened up to the whole screen (and no further) for what goes beside the window
    local drawList = imgui.GetWindowDrawList()
    clipMax[1], clipMax[2] = displayWidth, displayHeight
    drawList:PushClipRect(clipMin, clipMax, false)
    draw.Use(drawList)

    -- the theme's Text Outline, scaled with the frames; at least a pixel where anything is outlined
    outlineEdge = math.max(1, math.floor(outlinedText.Edge() * scale + 0.5))
    if outlined then
        outlinePacked = draw.Packed(outlinedText.EdgeColor(), 1)
    end

    itemX = math.floor(windowX)
    local originY = math.floor(windowY)

    local anyElsewhere, anyLine, anyBeside = Rows(members, count, originY, style.castPlace)

    -- from the bottom up: the bars, the names, and last the figures, which stay readable where a long
    -- or large name runs into them
    ListBars(count)
    if anyLine then CastLines(count) end

    -- each written in its own font where one is chosen, or the theme's (nil keeps the one in use)
    nameFace = fonts.Get(style.nameFont)
    local valueFace = fonts.Get(style.valueFont)
    nameFont = FontSize(layout.name.size * nameScale)
    imgui.PushFont(nameFace, nameFont)
    nameFontFile = nameFace or theme.Get().FontFile or ''
    for index = 1, count do
        itemY = lineY[index]
        DrawName(members[index], lineStates[index])
    end
    imgui.PopFont()

    -- Cursor Style Corners: the corners round the row of the member targeted, subtargeted or under the
    -- party cursor, in place of the cursor before the name
    if cursor.Style() == 'corners' then
        local right = itemX + math.floor(lineWidth * scale + 0.5)
        for index = 1, count do
            local member = members[index]
            local sub = member.isSubTarget or member.isPartyTarget
            if sub or member.isTarget then
                local height = (index == count) and lastHeight or rowHeight
                cursor.Corners(itemX, lineY[index], right, lineY[index] + math.floor(height * scale + 0.5),
                    cursor.Tint(sub), 1, drawList, scale)
            end
        end
    end

    if anyElsewhere then Zones(members, count) end

    local valueFont = FontSize(layout.valueSize * valueScale)
    imgui.PushFont(valueFace, valueFont)
    valueFontFile = valueFace or theme.Get().FontFile or ''
    Figures(members, count, kind, valueFont, showMp, showTp)
    imgui.PopFont()

    -- Beside The Window: each cast's own bar outside the window, before the icons, which it may move
    if anyBeside then SideCasts(members, count, kind, StatusTexture, valueFace) end

    -- Native party-order rearrangement replaces the buff area with job information,
    -- including alliance members and members in another zone. Always outline these labels.
    if style.showJobs and (kind == 'party' or kind == 'alliance') then
        local right = imgui.GetWindowPos() - layout.buffs.gap - (tonumber(style.buffDistance) or 0) * scale
        local dark = draw.Packed(outlinedText.EdgeColor(), 1)
        imgui.PushFont(nameFace, nameFont)
        for index, member in ipairs(members) do
            local words = member.jobText or '[---/---]'
            local width = TextSize(words)
            draw.Text(math.floor(right - lineStates[index].iconShift - width), math.floor(lineY[index] + jobsY * scale),
                draw.Packed(textColor, 1), words, outlineEdge, dark)
        end
        imgui.PopFont()
    -- Otherwise only the player's own party shows buffs, targets their debuff icons, and pets what was
    -- seen to land on them.
    elseif kind == 'party' or kind == 'target' or kind == 'pets' then
        local buffsX = (imgui.GetWindowPos() - layout.buffs.gap - itemX) / scale - (tonumber(style.buffDistance) or 0)
        for index = 1, count do
            if lineStates[index].inZone then
                itemY = lineY[index]
                DrawBuffs(members[index], buffsX, StatusTexture, lineStates[index].iconShift)
            end
        end
    end

    if kind == 'target' and members[1].lockedOn then
        local frameX, frameY = imgui.GetWindowPos()
        local frameWidth, frameHeight = imgui.GetWindowSize()
        DrawBrackets(frameX, frameY, frameWidth, frameHeight, scale, style.bracketColor or white)
    end

    if style.hoverDetails then HoverMembers(members) end
    drawList:PopClipRect()
    drawn.left, drawn.top, drawn.step, drawn.width, drawn.count = itemX, originY, rowHeight * scale, room[1], count
end

-- Where the list last drawn put its lines, on screen: its left, the first line's top, the step from
-- one line to the next, its width and how many there are (the Enemy List's Click To Target)
function frames.Lines()
    return drawn.left, drawn.top, drawn.step, drawn.width, drawn.count
end

return frames
