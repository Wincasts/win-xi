-- FFXI's animated cursors, read from the client's menu DAT. Every group draws the same six cells of the
-- `anc` atlas; they differ only in the corners each cell is drawn to around its pivot. anc_s is the
-- right-pointing party/subtarget cursor, anc_l the downward target cursor hung over a model.
-- Uses mapdat's pivot-aware reader; no game-memory writes.
-- Parse(buffer, length, group) -> mapdat-compatible picture buffer, length, frames, or nil, reason.
-- Neutral(image, length) -> a grey copy of a parsed picture, for tinting by multiply, or nil, reason.
-- Get(forceRetry, group, neutral, height, sub) -> texture handle, frame, style; or nil, reason. group
--   defaults to anc_s. With the theme's Cursor Style one of the pictures (Fang, Cascade, Lance, Crystal) and
--   its picture loaded, the handle is that picture's and style its key: art in the theme's Cursor Palette
--   (or with sub, for a cursor drawn in Subtarget Color, the plain white art), tinted by the caller (Tint).
--   Otherwise the game's, and style nil. Either way the frame is the DAT's: a picture is the game's atlas
--   at a whole number of times its size, so the same UVs fall on the same cells. A picture's loop is
--   SHEETS sheets of the game's six cells, played one after another: the frame is the game's cell, and
--   the sheet (and the size nearest height pixels high) picks the file.
-- A frame is { u1, v1, u2, v2, width, height, rect = { left, top, right, bottom } in atlas pixels,
-- corners = { x, y } * 4 for the cell's top-left, top-right, bottom-left and bottom-right, from the pivot }.
--
-- The theme's cursor (theme.CursorStyles, CursorPalettes, CursorColor, CursorSubColor) for the addons and
-- for uihook:
--   Style()                 the Cursor Style of the theme in use ('game' while none other is chosen)
--   Sprite(style)           whether a style is one of the pictures
--   Palette(look)           the Cursor Palette a look's picture is in, with its Cursor Gem: 'white' (the
--                           plain art), <palette>, <gem> or <palette>-<gem>, each only where its style
--                           offers the one kept; look defaults to the theme in use
--   PictureName(style, palette)  a picture's name: <style>, or <style>-<palette> for any but white
--   Tint(sub)               the colour a picture is tinted: Cursor Color, or with sub Subtarget Color
--   SheetName(name, frameHeight, height, sheet)  the file (without .png) of a picture's sheet (1 to
--                           SHEETS) for a frame drawn height pixels high: <name>[.<sheet>][@<size>], the
--                           second to fourth sheets .2 to .4, the atlas at 1 to 3 times @1 to @3 and at 4
--                           times without one
--   Step(now)               which of the loop's cells is shown at now (os.clock()): the game's cell
--                           (1 to 6) and the sheet (1 to SHEETS), at 15 cells a second
--   Scale()                 Cursor Size as a factor of the game's size (1 to begin with)
--   Commands(look)          the uihook commands for a theme's cursor, in order (pure)
--   Apply(send)             sends uihook the commands for the shared theme's cursor, those that differ
--                           from what was last sent, each ending in quiet; call every frame, it is
--                           cheap. send(command) for the checks, or the chat manager's queue
--   Arrows()                the game's two arrows over a model as uihook saw them asked for:
--                           { [1] = main, [2] = sub, hidden, loaded }, each { live, color, x, y }; or nil
--   SubColor(argb, sub)     the colour of the subtarget's cursor for the game's range colour argb
--   Pulse(now)              the corners' slow breathing, 0.7 to 1
--   CornerPieces(l, t, r, b, scale)  the corners round a rectangle as rectangles: the dark ones, then
--                           the light ones, { x1, y1, x2, y2, light } each (one table, refilled)
--   Corners(l, t, r, b, color, alpha, list)  draws them on list, or the window's draw list
local ffi = require('ffi')
local mapdat = require('winxi.mapdat')
local abi = require('winxi.abi')
local cursor = {}
local function U16(b, at) return b[at] + b[at+1]*256 end
local function U32(b, at) return U16(b,at) + U16(b,at+2)*65536 end
local function S16(b, at) local v = U16(b,at) return v >= 32768 and v - 65536 or v end
local function Name(group) return ('anc     %-8s'):format(group) end

function cursor.Parse(buffer, length, group)
    group = group or 'anc_s'
    if length < 16 then return nil, 'short menu DAT' end
    local b = ffi.cast('const uint8_t*', buffer)
    local picture, pictureSize, shapes, shapeSize
    local at = 0
    while at + 16 <= length do
        local meta = U32(b,at+4)
        local kind, size = meta % 128, math.floor(meta/128) % 0x80000 * 16
        if size < 16 or at+size > length then return nil, 'invalid menu DAT chunk' end
        if kind == 0x20 and size >= 85 and ffi.string(b+at+17,16):lower() == 'anc     anc     ' then
            picture, pictureSize = at, size
        elseif kind == 0x31 and size >= 35 and ffi.string(b+at+16,16):lower() == Name(group) then
            shapes, shapeSize = at, size
        end
        at = at + size
    end
    if not picture or not shapes then return nil, 'cursor texture or ' .. group .. ' sprites missing' end
    -- Menu texture headers start at +33; maps use +65. Padding lets the shared loader
    -- validate and upload the image without duplicating Direct3D texture handling.
    local imageLength = pictureSize + 32
    local image = ffi.new('uint8_t[?]',imageLength)
    ffi.copy(image+32,b+picture,pictureSize)
    local header, why = mapdat.Header(image,imageLength)
    if not header then return nil, why end
    -- This cursor atlas is DXT3. Refuse other formats rather than guess alpha semantics.
    if header.kind ~= 0x44585433 then return nil, 'cursor is not a DXT3 atlas' end
    -- FFXI doubles texture alpha. Do the same in each DXT3 alpha nibble, saturating.
    for block = header.at, header.at + header.rows*header.row - 1, 16 do
        for i = 0,7 do
            local a = image[block+i]
            image[block+i] = math.min(15,(a%16)*2) + math.min(15,math.floor(a/16)*2)*16
        end
    end
    local tableAt = shapes + 33 + b[shapes+32]*16
    local finish = shapes+shapeSize
    if tableAt+2 > finish then return nil, 'truncated cursor sprite table' end
    local count = b[tableAt]
    if count < 1 or count > 32 then return nil, 'invalid cursor frame count' end
    local pos, frames = tableAt+2, {}
    for i = 1,count do
        if pos+62 > finish or b[pos] ~= 1 then return nil, 'unsupported cursor sprite' end
        local piece = pos+1
        local w,h,x,y = U16(b,piece+16),U16(b,piece+18),U16(b,piece+20),U16(b,piece+22)
        if b[piece+24] ~= 0 or ffi.string(b+piece+45,16):lower() ~= 'anc     anc     '
            or w == 0 or h == 0 or x+w > header.width or y+h > header.height then
            return nil, 'invalid cursor sprite rectangle'
        end
        local corners = {}
        for c = 0,7 do corners[c+1] = S16(b,piece+c*2) end
        frames[i] = {x/header.width,y/header.height,(x+w)/header.width,(y+h)/header.height,w,h,
            rect = {x,y,x+w,y+h}, corners = corners}
        pos = piece+61
    end
    return image,imageLength,frames
end

-- Each DXT3 block's colours are blends of its two RGB565 end colours, so greying the ends greys every
-- pixel without touching alpha. Brightness is scaled so the brightest end is white, as tints multiply.
function cursor.Neutral(image, length)
    local header, why = mapdat.Header(image,length)
    if not header then return nil, why end
    if header.kind ~= 0x44585433 then return nil, 'cursor is not a DXT3 atlas' end
    local grey = ffi.new('uint8_t[?]',length)
    ffi.copy(grey,image,length)
    local finish = header.at + header.rows*header.row - 1
    local function Luma(at)
        local v = U16(grey,at)
        local r, g, b = math.floor(v/2048)/31, math.floor(v/32)%64/63, v%32/31
        return 0.299*r + 0.587*g + 0.114*b
    end
    local brightest = 0
    for block = header.at, finish, 16 do
        brightest = math.max(brightest, Luma(block+8), Luma(block+10))
    end
    if brightest <= 0 then return grey end
    for block = header.at, finish, 16 do
        for _,at in ipairs({block+8, block+10}) do
            local l = math.min(1, Luma(at)/brightest)
            local v = math.floor(l*31+0.5)*2048 + math.floor(l*63+0.5)*32 + math.floor(l*31+0.5)
            grey[at], grey[at+1] = v%256, math.floor(v/256)
        end
    end
    return grey
end

-- The theme, asked for when first needed: a check that loads this file alone need not have one
local themeModule = nil
local function Theme()
    themeModule = themeModule or require('winxi.theme')
    return themeModule
end

-- The pictures, by Cursor Style (theme.CursorStyles): each a set of files in assets\cursors
local sprites = { fang = true, cascade = true, lance = true, crystal = true }
function cursor.Sprite(style) return sprites[style] == true end

function cursor.Palette(look)
    if look == nil then look = Theme().Get() end
    local palette, gem = Theme().CursorPaletteOf(look), Theme().CursorGemOf(look)
    if gem == 'white' then return palette end
    return palette == 'white' and gem or (palette .. '-' .. gem)
end

function cursor.PictureName(style, palette)
    if palette == nil or palette == 'white' then return style end
    return style .. '-' .. palette
end

function cursor.Style()
    local look = Theme().Get()
    return look and look.CursorStyle or 'game'
end

local white, blue = { 1, 1, 1, 1 }, { 0.5, 0.5, 1, 1 }
function cursor.Tint(sub)
    local look = Theme().Get()
    if sub then return look and look.CursorSubColor or blue end
    return look and look.CursorColor or white
end

-- Where the pictures are: assets\cursors beside this file, in libs\winxi or in the copy of winxi an addon
-- released on its own carries; as winxi.backgrounds finds its own
local folder = nil
function cursor.Folder()
    local info = debug.getinfo(1, 'S')
    local here = info and info.source and info.source:match('^@(.*[\\/])')
    if here then return here .. 'assets\\cursors\\' end
    local own = type(addon) == 'table' and type(addon.path) == 'string' and (addon.path .. 'winxi\\assets\\cursors\\')
    if own and ashita and ashita.fs and ashita.fs.exists(own) then return own end
    return ('%s\\addons\\libs\\winxi\\assets\\cursors\\'):format(AshitaCore:GetInstallPath())
end

-- Loads a picture's sheet: a handle imgui can draw, or nil and why. A field, so the checks can stand in for it.
-- style is the file's name without .png (cursor.SheetName): fang, fang@2, fang-gold.3@1.
local keptSheets = {}
function cursor.LoadSheet(style)
    local d3d8 = require('d3d8')
    local device = d3d8.get_device()
    if not device then return nil, 'Direct3D device unavailable' end
    folder = folder or cursor.Folder()
    local pointer = ffi.new('IDirect3DTexture8*[1]')
    if ffi.C.D3DXCreateTextureFromFileA(device, folder .. style .. '.png', pointer) ~= ffi.C.S_OK then
        return nil, 'no ' .. style .. '.png'
    end
    local texture = d3d8.gc_safe_release(ffi.cast('IDirect3DTexture8*', pointer[0]))
    keptSheets[#keptSheets + 1] = texture
    return tonumber(ffi.cast('uint32_t', texture))
end

-- Each group read from the DAT once, whichever colour asks first; the grey copy is made from the same.
local parsed = {}
local parseFailure = {} -- group -> { retryAt, why } after a read that failed
local function Parsed(group, forceRetry)
    local picture = parsed[group]
    if picture then return picture end
    local failed = parseFailure[group]
    if failed and not forceRetry and os.clock() < failed[1] then return nil, failed[2] end
    local buffer,length = mapdat.Read('ROM/119/51.DAT')
    local why
    if buffer then
        local image,imageLength,frames = cursor.Parse(buffer,length,group)
        if image then
            picture = { image = image, length = imageLength, frames = frames }
            parsed[group] = picture
            parseFailure[group] = nil
            return picture
        end
        why = 'DAT parse: ' .. tostring(imageLength)
    else
        why = 'DAT read: ' .. tostring(length)
    end
    parseFailure[group] = { os.clock() + 10, why }
    return nil, why
end

-- Each sheet once loaded, by its file's name, or why not and when to try again
local sheets = {}
local function Sheet(style, forceRetry)
    local entry = sheets[style]
    if not entry then
        entry = { retryAt = 0 }
        sheets[style] = entry
    end
    if entry.handle then return entry.handle end
    if not forceRetry and os.clock() < entry.retryAt then return nil end
    entry.retryAt = os.clock() + 10
    local ok, handle, why = pcall(cursor.LoadSheet, style)
    if ok and handle then
        entry.handle, entry.failure = handle, nil
        return handle
    end
    entry.failure = ok and why or handle
    return nil
end

-- A picture's loop is SHEETS sheets of the game's six cells, each a file, stepped through in turn at 15
-- cells a second (1.6 seconds round); the game's own cursor is its six, which the same count steps through.
local SHEETS, CELLS = 4, 6
cursor.SHEETS = SHEETS
function cursor.Step(now)
    local index = math.floor((now or os.clock()) * 15) % (CELLS * SHEETS)
    return index % CELLS + 1, math.floor(index / CELLS) + 1
end
local function Frame(frames)
    local cell, sheet = cursor.Step()
    return frames[(cell - 1) % #frames + 1], sheet
end

-- Each sheet comes at four sizes, the game's atlas at 1, 2, 3 and 4 times (<name>@1.png, @2, @3 and <name>.png):
-- imgui draws a picture filtered but without its smaller levels, so one much larger than it is drawn comes out
-- rough. The file for a frame drawn height pixels high: the smallest at least that fine.
local SHEET_SIZES = 4
function cursor.SheetName(name, frameHeight, height, sheet)
    if sheet and sheet > 1 then name = ('%s.%d'):format(name, sheet) end
    if not height or not frameHeight or frameHeight <= 0 then return name end
    local size = math.max(1, math.min(SHEET_SIZES, math.ceil(height / frameHeight - 0.05)))
    return size == SHEET_SIZES and name or ('%s@%d'):format(name, size)
end

-- The sheet for a picture, or the nearest there is: the same sheet at the largest size, then the first sheet,
-- then the plain style's, so a palette, a sheet or a size whose file is not there gives what is
local function PictureSheet(style, palette, sheet, frameHeight, height, forceRetry)
    local last = nil -- a size already the largest, or no height, names the same file twice running
    for pass = 1, palette == 'white' and 1 or 2 do
        local name = pass == 1 and cursor.PictureName(style, palette) or style
        for s = 1, sheet > 1 and 2 or 1 do
            local at = s == 1 and sheet or 1
            for largest = 0, 1 do
                local file = cursor.SheetName(name, frameHeight, largest == 0 and height or nil, at)
                if file ~= last then
                    local handle = Sheet(file, forceRetry)
                    if handle then return handle end
                    last = file
                end
            end
        end
    end
    return nil
end

-- One entry per group and colour: the texture once made, or why it could not be and when to try again.
local loaded = {}
function cursor.Get(forceRetry, group, neutral, height, sub)
    group = group or 'anc_s'
    local style = cursor.Style()
    if sprites[style] then
        local picture = Parsed(group, forceRetry)
        if picture then
            local frame, sheet = Frame(picture.frames)
            -- the subtarget's cursor in its own colour on the plain art, so the colour reads true
            local palette = sub and 'white' or cursor.Palette()
            local handle = PictureSheet(style, palette, sheet, frame[6], height, forceRetry)
            if handle then return handle, frame, style end
        end
    end
    local colours = loaded[group]
    if not colours then
        colours = {}
        loaded[group] = colours
    end
    local which = neutral and 2 or 1
    local entry = colours[which]
    if not entry then
        entry = { retryAt = 0, failure = 'not loaded yet' }
        colours[which] = entry
    end
    local frames = entry.frames
    if entry.handle then return entry.handle,(Frame(frames)) end
    if not forceRetry and os.clock() < entry.retryAt then return nil,entry.failure end
    entry.retryAt = os.clock()+10
    local function Failed(stage, reason)
        entry.failure = stage .. ': ' .. tostring(reason)
        return nil,entry.failure
    end
    local d3d8 = require('d3d8')
    local device = d3d8.get_device()
    if not device then return Failed('device', 'Direct3D device unavailable') end
    local picture, why = Parsed(group, true)
    if not picture then
        entry.failure = why
        return nil, why
    end
    local image = picture.image
    if neutral then
        local grey,whyGrey = cursor.Neutral(image,picture.length)
        if not grey then return Failed('DAT parse', whyGrey) end
        image = grey
    end
    local made,whyMade = mapdat.Texture(device,image,picture.length)
    if not made then return Failed('texture upload', whyMade) end
    entry.texture = d3d8.gc_safe_release(ffi.cast('IDirect3DTexture8*',made))
    entry.handle,entry.frames = tonumber(ffi.cast('uint32_t',entry.texture)),picture.frames
    return entry.handle,(Frame(entry.frames))
end

-- A colour as uihook takes it: RRGGBB, as seen on white art
local function Hex(color)
    local function Byte(v)
        v = tonumber(v) or 1
        return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5)
    end
    return ('%02X%02X%02X'):format(Byte(color and color[1]), Byte(color and color[2]), Byte(color and color[3]))
end

-- The commands for a theme's cursor: the picture, the target's colour, the subtarget's, the arrows, the size.
-- The picture is its name, in the Cursor Palette (uihook draws the subtarget's from the plain style, the
-- part before the '-'). Corners has no pointer over a model (the corners are drawn round the name
-- instead), but the menus still need one: Fang's plain art.
local function Percent(look)
    local value = math.floor((tonumber(look and look.CursorScale) or 100) + 0.5)
    return math.max(50, math.min(200, value))
end

-- How big the cursor is drawn, of the game's size: the shared theme's Cursor Size (1 to begin with)
function cursor.Scale() return Percent(Theme().Shared()) / 100 end

function cursor.Commands(look)
    local style = look and look.CursorStyle or 'game'
    local size = '/uihook cursor scale ' .. Percent(look)
    if style == 'corners' or sprites[style] then
        return {
            '/uihook cursor ' .. (style == 'corners' and 'fang' or cursor.PictureName(style, cursor.Palette(look))),
            '/uihook cursor color target ' .. Hex(look.CursorColor),
            '/uihook cursor color sub ' .. Hex(look.CursorSubColor),
            '/uihook cursor arrows ' .. (style == 'corners' and 'off' or 'on'),
            size,
        }
    end
    return { '/uihook cursor off', '/uihook cursor color target off', '/uihook cursor color sub off', '/uihook cursor arrows on', size }
end

-- What was last sent to the uihook found at sentBase. A uihook newly found starts as the game's own
-- cursor, as if those had been sent: an addon loading with Game Default sends nothing.
local PLUGIN = 'uihook'
local sentBase, sent = nil, nil
local seenVersion, nextLook, lastSend = nil, 0, -math.huge
local SEND_GAP = 0.25 -- seconds at least between two sends, so dragging a colour does not send each frame
-- after each command sent: uihook then says nothing of one that went as asked, as each addon sends them
local QUIET = ' quiet'

local function Queue(command)
    AshitaCore:GetChatManager():QueueCommand(-1, command)
end

function cursor.Apply(send)
    local now = os.clock()
    local version = Theme().Version()
    if version == seenVersion and now < nextLook then return false end
    seenVersion, nextLook = version, now + 1
    if type(AshitaCore) == 'nil' or type(ashita) ~= 'table' or type(ashita.memory) ~= 'table'
        or type(ashita.memory.get_base) ~= 'function' then return false end
    local manager = AshitaCore:GetPluginManager()
    if manager == nil or type(manager.IsLoaded) ~= 'function' or not manager:IsLoaded(PLUGIN) then
        sentBase, sent = nil, nil
        return false
    end
    local base = ashita.memory.get_base(PLUGIN .. '.dll')
    if not base or base == 0 then return false end
    if base ~= sentBase then
        sentBase, sent = base, cursor.Commands(nil)
    end
    local wanted = cursor.Commands(Theme().Shared())
    local differs = false
    for index = 1, #wanted do
        if wanted[index] ~= sent[index] then differs = true; break end
    end
    if not differs then return false end
    if now < lastSend + SEND_GAP then
        nextLook = lastSend + SEND_GAP
        return false
    end
    send = send or Queue
    for index = 1, #wanted do
        if wanted[index] ~= sent[index] then send(wanted[index] .. QUIET) end
    end
    sent, lastSend = wanted, now
    return true
end

-- Forgets what was sent, for the checks
function cursor.ResetApply() sentBase, sent, seenVersion, nextLook, lastSend = nil, nil, nil, 0, -math.huge end

-- uihook's party block with the arrows' fields after Rects (winparty's hook.lua reads the same block
-- under its own name, without them). Declared when first read, so a check's stand-in for ffi need not.
local declared = false
local function Declare()
    if declared then return true end
    declared = pcall(ffi.cdef, [[
    typedef struct { float Left, Top, Right, Bottom; uint32_t Frame; } winxi_partyhook_rect_t;
    typedef struct {
        char Magic[16];
        uint32_t Version, Size, Hooked, SupportedMask, Frame;
        uint32_t DrawnFrame[6];
        uint32_t Submit;
        uint32_t CapturedVertices, BlockedCalls, Replays, Failures;
        uint32_t TargetCursorCalls;
        uint32_t GeometryReady;
        winxi_partyhook_rect_t Rects[4];
        uint32_t ArrowFrame[2];
        int32_t  ArrowX[2], ArrowY[2];
        uint32_t ArrowColor[2];
        uint32_t ArrowsHidden;
        uint32_t CursorLoaded;
    } winxi_partyhook_t;
    ]]) or pcall(ffi.typeof, 'winxi_partyhook_t')
    return declared
end
local BLOCK = 'winxi_partyhook_t'
local block, blockBase, looked = nil, nil, -math.huge
local arrows = { { live = false, color = 0, x = 0, y = 0 }, { live = false, color = 0, x = 0, y = 0 }, hidden = false, loaded = false }

local function Block()
    if type(ashita) ~= 'table' or type(ashita.memory) ~= 'table' then return nil end
    local manager = AshitaCore:GetPluginManager()
    if manager == nil or type(manager.IsLoaded) ~= 'function' or not manager:IsLoaded(PLUGIN) then
        block, blockBase = nil, nil
        return nil
    end
    local base = ashita.memory.get_base(PLUGIN .. '.dll')
    if base ~= blockBase then block, blockBase, looked = nil, base, -math.huge end
    if not base or base == 0 then return nil end
    if block then return block end
    if os.clock() - looked < 1 then return nil end
    looked = os.clock()
    local address = ashita.memory.find(PLUGIN .. '.dll', 0, '5041525459484F4F4B00000000000000', 0, 0)
    if not address or address == 0 then return nil end
    if not Declare() then return nil end
    local found = ffi.cast(BLOCK .. '*', address)
    if not abi.Accepts(found, BLOCK, 3, 'ArrowFrame') or not abi.Has(found, BLOCK, 'CursorLoaded') then return nil end
    block = found
    return block
end

function cursor.Arrows()
    local found = Block()
    if not found then return nil end
    local frame = tonumber(found.Frame)
    for index = 1, 2 do
        local arrow, at = arrows[index], index - 1
        local seen = tonumber(found.ArrowFrame[at])
        arrow.live = seen ~= 0 and (frame - seen) % 4294967296 <= 2
        arrow.color = tonumber(found.ArrowColor[at])
        arrow.x, arrow.y = tonumber(found.ArrowX[at]), tonumber(found.ArrowY[at])
    end
    arrows.hidden, arrows.loaded = found.ArrowsHidden ~= 0, found.CursorLoaded ~= 0
    return arrows
end

-- The game picks the subtarget arrow's colour by range: blue (4040D0) in range, red (D04040) or yellow
-- (D0D040) otherwise, each doubled as it is drawn. Blue is Subtarget Color; the others are kept as seen.
local rangeColor = { 1, 1, 1, 1 }
function cursor.SubColor(argb, sub)
    sub = sub or cursor.Tint(true)
    if argb == nil then return sub end
    local rgb = argb % 0x1000000
    if rgb == 0x4040D0 then return sub end
    local r, g, b = math.floor(rgb / 0x10000), math.floor(rgb / 0x100) % 256, rgb % 256
    rangeColor[1], rangeColor[2], rangeColor[3] = math.min(1, r * 2 / 255), math.min(1, g * 2 / 255), math.min(1, b * 2 / 255)
    rangeColor[4] = sub[4] or 1
    return rangeColor
end

-- The corners' slow breathing: from 0.7 to 1 and back over 2.4 seconds
function cursor.Pulse(now)
    now = now or os.clock()
    return 0.85 + 0.15 * math.sin(now * 2 * math.pi / 2.4)
end

-- The corners round a rectangle: at each, an arm along the top or foot and one down or up the side, a
-- light line 2 px wide over a dark one 5 px wide at a scale of 1; arms a third of the height, 4 to 24 px
-- at 1 and never more than half the width or height. Eight dark pieces, then eight light; the arm down
-- the side starts under the arm across, so no piece lies over another of its colour.
local pieces = {}
for index = 1, 16 do pieces[index] = { 0, 0, 0, 0, index > 8 } end
function cursor.CornerPieces(left, top, right, bottom, scale)
    scale = scale or 1
    local thick = math.max(1, math.floor(2 * scale + 0.5))
    local edge = math.max(1, math.floor(1.5 * scale + 0.5))
    local arm = math.floor(math.max(4 * scale, math.min(24 * scale, (bottom - top) / 3)) + 0.5)
    arm = math.max(thick + 1, math.min(arm, math.floor((right - left) / 2), math.floor((bottom - top) / 2)))
    local n = 0
    local function Put(x1, y1, x2, y2)
        n = n + 1
        local p = pieces[n]
        p[1], p[2], p[3], p[4] = math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2)
    end
    for pass = 0, 1 do
        local g = pass == 0 and edge or 0
        for corner = 0, 3 do
            local sx, sy = corner % 2 == 0 and 1 or -1, corner < 2 and 1 or -1
            local x, y = sx == 1 and left or right, sy == 1 and top or bottom
            -- across: from the corner (and the dark's edge past it) to the arm's end
            Put(x - sx * g, y - sy * g, x + sx * (arm + g), y + sy * (thick + g))
            -- down or up the side, from under the arm across
            Put(x - sx * g, y + sy * (thick + g), x + sx * (thick + g), y + sy * (arm + g))
        end
    end
    return pieces
end

local from, to, tint = { 0, 0 }, { 0, 0 }, { 0, 0, 0, 0 }
local DARK = { 0, 0, 0, 0.85 }
function cursor.Corners(left, top, right, bottom, color, alpha, list, scale)
    local imgui = require('imgui')
    list = list or imgui.GetWindowDrawList()
    if list == nil then return end
    color = color or cursor.Tint(false)
    alpha = (alpha or 1) * cursor.Pulse()
    tint[1], tint[2], tint[3], tint[4] = DARK[1], DARK[2], DARK[3], DARK[4] * alpha
    local dark = imgui.GetColorU32(tint)
    tint[1], tint[2], tint[3], tint[4] = color[1], color[2], color[3], (color[4] or 1) * alpha
    local light = imgui.GetColorU32(tint)
    local all = cursor.CornerPieces(left, top, right, bottom, scale)
    for index = 1, 16 do
        local p = all[index]
        from[1], from[2], to[1], to[2] = p[1], p[2], p[3], p[4]
        list:AddRectFilled(from, to, p[5] and light or dark)
    end
end
return cursor
