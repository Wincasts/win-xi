addon.name    = 'sct';
addon.author  = 'win';
addon.version = '0.13.1';
addon.desc    = 'Scrolling text for statuses, received items, key items, gil, experience and skill ups.';
addon.link    = 'https://github.com/Wincasts/win-xi';

-- Scrolling combat text for the player's own statuses: as one is gained, "+ [icon] Name" starts at
-- the top of a box and moves down it, fading out just before it reaches the bottom (or from the
-- bottom up, with Scroll Direction Up); as one is lost, "- [icon] Name" does the same. A buff gained
-- is blue, an enfeeble gained purple (enfeebles.lua), an item gold, a key item a deeper blue, anything
-- lost grey. That is the Plain Line Style; the others (lineStyles) draw the same line in other ways.
-- The icons are winxi's choice (winxi.statusicons): the theme's set where Custom Icons is on and the
-- set has one, the game's (from its DATs, as pivot has them) otherwise.
--
-- Items in the treasure pool, and the gil, experience, limit points, skill ups and level ups the
-- server tells the player of in its messages, have lines of their own, which go where items go. An
-- item, gil or points received again while its line has yet to fade are added to that line.
--
--   /sct                  opens or closes the settings
--   /sct show             shows the text
--   /sct hide             hides it
--   /sct test             sends a buff, an enfeeble and a loss down the box, to see where it is
--   /sct testdrop         sends an item, a key item and a treasure pool item
--   /sct testgains        sends gil, experience, limit points, a skill up and a level up
--   /sct ignore <name>    a status of that name, or else an item, never makes a line
--   /sct unignore <name>  takes the name off the ignore lists
--
-- What the player is under is read from the game each frame and set beside the last frame's. On
-- coming into an area, or logging in, the game fills the list again: what it holds for the first
-- moments there is taken as it is, not as gained.

-- The winxi this addon was made with, or a newer one (winxi.version)
local winxiNeeded = 91; -- Organize from wxi (91); widgets.FontFile, FontSize (25); bars.Draw, for Bar Capsule (42)
do
    local ok, found = pcall(require, 'winxi.version');
    local number = ok and type(found) == 'table' and found.Number or 0;
    if number < winxiNeeded then
        local text = ('%s needs winxi %d or newer, and addons/libs/winxi is %d: install the newest release of any winxi addon.'):format(addon.name, winxiNeeded, number);
        print(('\30\68[%s]\30\01 %s'):format(addon.name, text));
        error(text, 0);
    end
end

require('common');
local bit = require('bit');
local imgui = require('imgui');
local widgets = require('winxi.widgets');
local shell = require('winxi.shell');
local theme = require('winxi.theme');
local text = require('winxi.text');
local fonts = require('winxi.fonts');
local icons = require('winxi.statusicons');
local itemicons = require('winxi.itemicons');
local window = require('winxi.window');
local fade = require('winxi.fade');
local style = require('winxi.style');
local bars = require('winxi.bars');
local organize = require('winxi.organize');
local enfeebles = require('enfeebles');

local windowName = 'winxi.sct';
local SETTLE = 2;      -- seconds after coming into an area in which statuses are taken as they are
local READ_EVERY = 0.05; -- seconds between one reading of the player's statuses and the next
local MOST_LINES = 40; -- lines waiting or moving at once: past this the oldest waiting are dropped
local FADE_FROM = 0.8; -- how far down the box a line begins to fade
local FADE_IN = 0.15;  -- seconds a line takes to come in, with Fade In
local iconGap = 4;     -- between the sign, the icon and the name

local defaults = T{
    isVisible = T{ true },
    pos = T{ 100, 300 },
    locked = T{ false },
    boxStyle = 'text',     -- 'text': the lines alone; 'background': the theme's window behind them
    showOutline = T{ true }, -- the box's edge, while it is unlocked
    width = T{ 260 },
    height = T{ 300 },
    speed = T{ 90 },       -- pixels a second a line moves down the box
    scrollDirection = 'down', -- 'down': a line starts at the top and moves down; 'up': from the bottom up
    fadeIn = T{ true },    -- a line comes in over FADE_IN seconds, not at full strength
    spacing = T{ 2 },      -- pixels between one line and the next
    iconSize = T{ 24 },
    align = 'left',        -- 'left', 'center' or 'right'
    lineStyle = 'plain',   -- how a line is drawn: one of lineStyles
    fontFile = '',         -- empty inherits the Winxi theme font
    fontSize = T{ 0 },     -- zero inherits the theme size
    showGained = T{ true },
    showLost = T{ true },
    fadeLost = T{ true },    -- a lost status's line is drawn less solid than the others
    lostOpacity = T{ 70 },   -- how solid, in percent, with Fade Lost
    showDrops = T{ true },
    dropsSeparate = T{ false },
    dropsPos = T{ 380, 300 },
    dropsLocked = T{ false },
    dropColor = T{ 1.00, 0.82, 0.35, 1.00 },
    keyItemColor = T{ 0.35, 0.60, 1.00, 1.00 },
    showPool = T{ true },
    poolColor = T{ 0.78, 0.64, 0.34, 1.00 },
    showGil = T{ true },
    gilColor = T{ 1.00, 0.93, 0.55, 1.00 },
    showExp = T{ true },
    expColor = T{ 0.55, 0.90, 0.50, 1.00 },
    showLimit = T{ true },
    limitColor = T{ 0.45, 0.85, 0.85, 1.00 },
    showSkill = T{ true },
    skillColor = T{ 0.90, 0.78, 0.60, 1.00 },
    showLevel = T{ true },
    levelColor = T{ 1.00, 0.60, 0.80, 1.00 },
    ignoreStatuses = T{ }, -- names: these statuses never make a line
    ignoreItems = T{ },    -- names: nor do these items and key items
    buffColor = T{ 0.40, 0.68, 1.00, 1.00 },
    enfeebleColor = T{ 0.76, 0.50, 1.00, 1.00 },
    lostColor = T{ 0.62, 0.62, 0.62, 1.00 },
};

local boxStyles = { { key = 'text', label = 'Text Only' }, { key = 'background', label = 'Full Background' } };
local aligns = { { key = 'left', label = 'Left' }, { key = 'center', label = 'Center' }, { key = 'right', label = 'Right' } };
local directions = { { key = 'down', label = 'Down' }, { key = 'up', label = 'Up' } };
-- Plain: "+ [icon] Name" in the kind's colour. Title Italic: the name in the theme's Title Font with a
-- small arrow after it. Slot And Caption: the icon in a slot, the name and under it a caption saying
-- what happened. Theme Ribbon: the line on a strip of the theme's background. Bar Capsule: the name on
-- a bar in the theme's Bar Texture, tinted the kind's colour.
local lineStyles = {
    { key = 'plain', label = 'Plain' },
    { key = 'italic', label = 'Title Italic' },
    { key = 'slot', label = 'Slot And Caption' },
    { key = 'ribbon', label = 'Theme Ribbon' },
    { key = 'capsule', label = 'Bar Capsule' },
};

-- What the player was under last frame, by status: how many of each (some can be on twice)
local last = {};
local counts = {};
local ready = false;     -- whether there is a player, out of the way between areas
local settleUntil = nil; -- until when what is read is taken as it is

-- The lines: each { id, gained, words, start }, start when it leaves the top (later than now while
-- it waits for the line before it to move out of the way), oldest first. A line that is not a
-- status's has kind (one of kindColors) and amount, and name for those that have one.
local lines = {};
local statusStream = { lines = lines, nextStart = 0 };
local dropStream = { lines = {}, nextStart = 0 };

-- While organizing (wxi's Organize) the boxes show these instead, held still down the box (their start
-- set each frame): made once, never queued, so nothing of them is kept, logged or played
local sampleStatus = { nextStart = 0, lines = {
    { id = 33, gained = true, words = 'Haste' },
    { id = 4, gained = true, words = 'Paralysis' },
    { id = 40, gained = false, words = 'Protect' },
    { kind = 'gil', id = 0, amount = 1200, gained = true, words = '1,200 Gil' },
    { kind = 'exp', id = 0, amount = 360, gained = true, words = '360 Experience Points' },
} };
local sampleDrops = { nextStart = 0, lines = {
    { kind = 'item', id = 4096, amount = 2, gained = true, drop = true, keyItem = false, picture = 4096, words = 'Fire Crystal x2' },
    { kind = 'key', id = 1, amount = 1, gained = true, drop = true, keyItem = true, picture = 1044, words = 'Key Item' },
    { kind = 'pool', id = 4096, amount = 1, gained = true, drop = true, keyItem = false, picture = 4096, words = 'Pool: Fire Crystal' },
} };
-- every stream whose lines are measured, to be measured again when the font changes
local everyStream = { statusStream, dropStream, sampleStatus, sampleDrops };

-- The game keeps some names as they are written in the middle of a sentence (a status's "weakness",
-- a key item's "letter to the consuls") and others as titles ("Haste", "Fire Crystal"). TitleCase
-- gives every name shown the capitals of a title: the first letter of each word, after a space, a
-- hyphen, a quote or a bracket, but for the small words inside the name. Capitals already there stay
-- ("KO", "STR Boost"), and so does a small letter before an apostrophe and a capital ("San d'Oria").
local smallWords = { a = true, an = true, ['and'] = true, at = true, by = true, ['for'] = true, from = true,
    ['in'] = true, of = true, on = true, ['or'] = true, the = true, to = true, with = true };
local function Capital(before, letter)
    return before .. letter:upper();
end
local function TitleWord(at, word)
    if (at > 1 and smallWords[word]) or word:find("^%l'%u") then return nil; end -- "of"; "d'Oria"
    return (word:gsub('^(["(]*)(%l)', Capital));
end
local function TitleCase(name)
    return (name:gsub('()([^ %-]+)', TitleWord));
end

local names = {}; -- status -> its name written as a title, looked up once
local function Name(id)
    local name = names[id];
    if name == nil then
        name = AshitaCore:GetResourceManager():GetString('buffs.names', id);
        if type(name) ~= 'string' or name == '' then
            return ('Status %d'):format(id);
        end
        name = TitleCase(name);
        names[id] = name;
    end
    return name;
end

local app;

-- The heights of the line's font, of the theme's Title Font at that size and of the captions, as last
-- measured (DrawLines); until then a guess
local textHeight, titleHeight, captionHeight = 24, 24, 14;
local SLOT_PAD = 4;   -- round the icon inside its slot (Slot And Caption)
local RIBBON_PAD = 3; -- above and below a line on its strip (Theme Ribbon)

-- How tall a line is in the style chosen
local function LineHeight(options)
    local icon, lineStyle = options.iconSize[1], options.lineStyle;
    if lineStyle == 'italic' or lineStyle == 'capsule' then
        return math.max(icon, titleHeight);
    elseif lineStyle == 'slot' then
        return math.max(icon + 2 * SLOT_PAD, textHeight + captionHeight);
    elseif lineStyle == 'ribbon' then
        return math.max(icon, textHeight) + 2 * RIBBON_PAD;
    end
    return math.max(icon, textHeight);
end

-- How far a line moves, from the top of the box until its foot reaches the bottom
local function Travel(options)
    return math.max(1, options.height[1] - LineHeight(options));
end

-- The seconds a line takes from the top to the bottom, at the speed set
local function Duration(options)
    return Travel(options) / math.max(1, options.speed[1]);
end

-- The seconds a line waits behind the one before it: as long as the line before takes to move a
-- line's height, and the spacing, down the box
local function Spacing(options)
    return (LineHeight(options) + options.spacing[1]) / math.max(1, options.speed[1]);
end

local function Enqueue(stream, line)
    local start = math.max(os.clock(), stream.nextStart);
    stream.nextStart = start + Spacing(app.options);
    line.start = start;
    stream.lines[#stream.lines + 1] = line;
    while #stream.lines > MOST_LINES do table.remove(stream.lines, 1); end
end

-- The ignore lists, by name in small letters: made again from the settings when they are another
-- character's, or once a list has changed (ignoredOf set to nil)
local ignoredStatuses, ignoredItems, ignoredOf = {}, {}, nil;
local function Lookup(list, into)
    for name in pairs(into) do into[name] = nil; end
    for _, name in ipairs(list) do
        if type(name) == 'string' then into[name:lower()] = true; end
    end
end
local function Ignored(name, status)
    local options = app.options;
    if ignoredOf ~= options then
        ignoredOf = options;
        Lookup(options.ignoreStatuses, ignoredStatuses);
        Lookup(options.ignoreItems, ignoredItems);
    end
    local set = status and ignoredStatuses or ignoredItems;
    return next(set) ~= nil and set[name:lower()] == true;
end

-- Puts a name on an ignore list, unless it is there already (in any capitals) or empty; true if it was put
local function IgnoreAdd(list, name)
    name = type(name) == 'string' and name:match('^%s*(.-)%s*$') or '';
    if name == '' then return false; end
    local lower = name:lower();
    for _, entry in ipairs(list) do
        if type(entry) == 'string' and entry:lower() == lower then return false; end
    end
    list[#list + 1] = name;
    ignoredOf = nil;
    return true;
end

-- Takes a name off an ignore list, in any capitals; true if it was there
local function IgnoreRemove(list, name)
    local lower = name:lower();
    for index = #list, 1, -1 do
        if type(list[index]) == 'string' and list[index]:lower() == lower then
            table.remove(list, index);
            ignoredOf = nil;
            return true;
        end
    end
    return false;
end

-- The kinds of line that are not a status's: the colour each is written in, the caption that says
-- what happened (Slot And Caption, Theme Ribbon), the switch that shows it (beside Show Received
-- Items, which every item kind needs), and which of them a later one of the same is added to
local kindColors = { item = 'dropColor', key = 'keyItemColor', pool = 'poolColor', gil = 'gilColor', exp = 'expColor',
    limit = 'limitColor', skill = 'skillColor', skillLevel = 'skillColor', level = 'levelColor' };
local kindCaptions = { item = 'Obtained', key = 'Key Item', pool = 'In Pool', gil = 'Obtained', exp = 'Earned',
    limit = 'Earned', skill = 'Skill Up', skillLevel = 'Skill Up', level = 'Level Up' };
local kindSwitches = { pool = 'showPool', gil = 'showGil', exp = 'showExp', limit = 'showLimit', skill = 'showSkill',
    skillLevel = 'showSkill', level = 'showLevel' };
local stacking = { item = true, pool = true, gil = true, exp = true, limit = true, skill = true };

-- 12345 -> 12,345
local function Commas(n)
    local digits = tostring(math.floor(n));
    return (digits:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''));
end

-- The words of a line that is not a status's, from its kind, its name and its amount
local function KindWords(line)
    local kind, amount, name = line.kind, line.amount, line.name;
    if kind == 'item' or kind == 'pool' then
        local words = amount > 1 and ('%s x%d'):format(name, amount) or name;
        return kind == 'pool' and 'Pool: ' .. words or words;
    elseif kind == 'key' then
        return name; -- the key beside it, its colour and its caption say what it is
    elseif kind == 'gil' then
        return Commas(amount) .. ' Gil';
    elseif kind == 'exp' then
        return Commas(amount) .. ' Experience Points';
    elseif kind == 'limit' then
        return Commas(amount) .. ' Limit Points';
    elseif kind == 'skill' then
        return ('%s %.1f'):format(name, amount / 10); -- the server counts a skill in tenths
    elseif kind == 'skillLevel' then
        return ('%s Level %d'):format(name, amount);
    end
    return ('Level %d'):format(amount);
end

-- Sends a line of a kind that is not a status's where items go: the item box with Separate Popup, the
-- one box otherwise. One of a kind that stacks is added to a line of the same in that box, if there is
-- one still waiting or yet to begin fading.
-- Key items have no pictures: each is shown with the one key, the game's picture of a coffer key (an
-- item, Ozt. Coffer Key)
local KEY_PICTURE = 1044;

local function Send(kind, id, amount, name)
    local options = app.options;
    local stream = (options.showDrops[1] and options.dropsSeparate[1]) and dropStream or statusStream;
    if stacking[kind] then
        local lines, now, duration = stream.lines, os.clock(), Duration(options);
        for index = #lines, 1, -1 do
            local line = lines[index];
            if line.kind == kind and line.id == id and (now - line.start) / duration < FADE_FROM then
                line.amount = line.amount + amount;
                line.words, line.width = KindWords(line), nil;
                return;
            end
        end
    end
    local item = kind == 'item' or kind == 'key' or kind == 'pool';
    local line = { kind = kind, id = id, amount = amount, name = name, gained = true,
        drop = item or nil, keyItem = kind == 'key', picture = (kind == 'item' or kind == 'pool') and id or (kind == 'key' and KEY_PICTURE or nil) };
    line.words = KindWords(line);
    Enqueue(stream, line);
end

-- An item's name or a key item's, written as a title
local function ItemName(id, keyItem)
    local resources = AshitaCore:GetResourceManager();
    local name;
    if keyItem then
        name = resources:GetString('keyitems.names', id);
    else
        local item = resources:GetItemById(id);
        name = item and item.Name and item.Name[1];
    end
    if type(name) ~= 'string' or name == '' then return ('%s %d'):format(keyItem and 'Key Item' or 'Item', id); end
    return TitleCase(name);
end

local function AddDrop(id, quantity, keyItem)
    local options = app.options;
    if not options.showDrops[1] or (id == 0 and not keyItem) then return; end
    local name = ItemName(id, keyItem);
    if Ignored(name, false) then return; end
    Send(keyItem and 'key' or 'item', id, quantity, name);
end

-- An item come into the treasure pool
local function AddPool(id, quantity)
    local options = app.options;
    if not options.showDrops[1] or not options.showPool[1] then return; end
    local name = ItemName(id, false);
    if Ignored(name, false) then return; end
    Send('pool', id, quantity, name);
end

-- Gil, experience, limit points, a skill up or a level up of the player's
local function AddGain(kind, id, amount, name)
    if not app.options[kindSwitches[kind]][1] or amount <= 0 then return; end
    Send(kind, id, amount, name);
end

local acquisitions = require('acquisitions').New(AddDrop);

-- Two fire crystals, the first key item and a fire crystal in the pool, to see where the box is and
-- the colours
local function TestDrop()
    AddDrop(4096, 2);
    AddDrop(1, 1, true);
    AddPool(4096, 1);
end

local function Add(id, gained)
    local options = app.options;
    if (gained and not options.showGained[1]) or (not gained and not options.showLost[1]) then
        return;
    end
    local name = Name(id);
    if Ignored(name, true) then return; end
    Enqueue(statusStream, { id = id, gained = gained, words = name });
end

-- The server's skills, by its number for each (as its weapons, spells and augments number them)
local skillNames = { [1] = 'Hand-to-Hand', [2] = 'Dagger', [3] = 'Sword', [4] = 'Great Sword', [5] = 'Axe',
    [6] = 'Great Axe', [7] = 'Scythe', [8] = 'Polearm', [9] = 'Katana', [10] = 'Great Katana', [11] = 'Club',
    [12] = 'Staff', [25] = 'Archery', [26] = 'Marksmanship', [27] = 'Throwing', [28] = 'Guard', [29] = 'Evasion',
    [30] = 'Shield', [31] = 'Parrying', [32] = 'Divine Magic', [33] = 'Healing Magic', [34] = 'Enhancing Magic',
    [35] = 'Enfeebling Magic', [36] = 'Elemental Magic', [37] = 'Dark Magic', [38] = 'Summoning Magic',
    [39] = 'Ninjutsu', [40] = 'Singing', [41] = 'String Instrument', [42] = 'Wind Instrument', [43] = 'Blue Magic',
    [44] = 'Geomancy', [45] = 'Handbell', [48] = 'Fishing', [49] = 'Woodworking', [50] = 'Smithing',
    [51] = 'Goldsmithing', [52] = 'Clothcraft', [53] = 'Leathercraft', [54] = 'Bonecraft', [55] = 'Alchemy',
    [56] = 'Cooking', [57] = 'Synergy' };
local function SkillName(id)
    return skillNames[id] or ('Skill %d'):format(id);
end

-- A sample of each gain, to see where they go and their colours
local function TestGains()
    AddGain('gil', 0, 1200);
    AddGain('exp', 0, 360);
    AddGain('limit', 0, 120);
    AddGain('skill', 3, 3, SkillName(3));
    AddGain('level', 0, 31);
end

-- The server's messages of what the player has gained (src/map/utils/charutils.cpp, synthutils.cpp,
-- fishingutils.cpp), read where the packet lies (ashita.bits, offsets in bits, as trigger reads them).
--
-- 0x029, a battle message: who it is about at 0x08, its first number at 0x0C, its second at 0x10 and
-- which message at 0x18. 565 is gil obtained, the amount first (an enemy's gil, DistributeGil; a
-- training regime's); 38 a skill rising, the skill then the tenths; 53 a skill reaching a level, the
-- skill then the level. Each is about the player: an automaton's skills rise under its own id.
--
-- 0x02D, the second battle message: who it is from at 0x04, its first number at 0x10, which message
-- at 0x18. 8 and 253 are experience (and an experience chain), 371 and 372 limit points (and a limit
-- chain), the amount first; 9 is a level reached, the level first. A level up is sent to everyone near,
-- from the one who reached it, so it is theirs that is asked after.
local Bits = ashita.bits.unpack_be;
local MESSAGE_GIL, MESSAGE_SKILL_RISES, MESSAGE_SKILL_LEVEL = 565, 38, 53;
local secondMessages = { [8] = 'exp', [253] = 'exp', [371] = 'limit', [372] = 'limit', [9] = 'level' };

local function OwnId()
    local party = AshitaCore:GetMemoryManager():GetParty();
    return party ~= nil and party:GetMemberServerId(0) or 0;
end

local function OnBattleMessage(raw)
    local message = Bits(raw, 0x18 * 8, 15);
    if message ~= MESSAGE_GIL and message ~= MESSAGE_SKILL_RISES and message ~= MESSAGE_SKILL_LEVEL then return; end
    local own = OwnId();
    if own == 0 or Bits(raw, 0x08 * 8, 32) ~= own then return; end
    if message == MESSAGE_GIL then
        AddGain('gil', 0, Bits(raw, 0x0C * 8, 32));
    else
        local skill = Bits(raw, 0x0C * 8, 16);
        AddGain(message == MESSAGE_SKILL_RISES and 'skill' or 'skillLevel', skill, Bits(raw, 0x10 * 8, 16), SkillName(skill));
    end
end

local function OnSecondMessage(raw)
    local kind = secondMessages[Bits(raw, 0x18 * 8, 15)];
    if kind == nil then return; end
    local own = OwnId();
    if own == 0 or Bits(raw, 0x04 * 8, 32) ~= own then return; end
    AddGain(kind, 0, Bits(raw, 0x10 * 8, 32));
end

-- 0x0D2, an item found (src/map/packets/s2c/0x0d2_trophy_list.h): how many at 0x04, gil at 0x0C,
-- which item at 0x10, and at 0x15 whether it was in the pool already, as every place in the pool is
-- told of again on coming into an area (treasure_pool.cpp, updatePool), an empty one as item 0. The
-- server sends no gil this way (its gil goes by message 565), but one that did is not an item.
--
-- A pool of one member's is handed over at once (addItem, memberCount() == 1), and shows as received:
-- with nobody of the party or alliance in the area, no pool line is made, or each drop would show twice.
local function Alone()
    local party = AshitaCore:GetMemoryManager():GetParty();
    if party == nil then return true; end
    local zone = party:GetMemberZone(0);
    for place = 1, 17 do
        if party:GetMemberIsActive(place) == 1 and party:GetMemberZone(place) == zone then return false; end
    end
    return true;
end

local function OnTreasure(raw)
    if Bits(raw, 0x15 * 8, 8) ~= 0 then return; end
    local id = Bits(raw, 0x10 * 8, 16);
    if id == 0 or id == 0xFFFF or Bits(raw, 0x0C * 8, 16) ~= 0 or Alone() then return; end
    AddPool(id, math.max(1, Bits(raw, 0x04 * 8, 8)));
end

local gainReaders = { [0x029] = OnBattleMessage, [0x02D] = OnSecondMessage, [0x0D2] = OnTreasure };

-- Reads what the player is under into counts; false while there is no player, or between areas
local function Read()
    for id in pairs(counts) do counts[id] = nil; end
    local memory = AshitaCore:GetMemoryManager();
    local party, player = memory:GetParty(), memory:GetPlayer();
    if party == nil or player == nil or party:GetMemberServerId(0) == 0 or player:GetIsZoning() ~= 0 then
        return false;
    end
    local ids = player:GetStatusIcons();
    for slot = 1, 32 do
        local id = ids[slot];
        if id ~= nil and id > 0 and id ~= 255 and id < 0x400 then
            counts[id] = (counts[id] or 0) + 1;
        end
    end
    return true;
end

-- Sets what the player is under beside what it was at the last reading, and sends a line down for each
-- change. The statuses are read READ_EVERY seconds apart, not each frame: a line is no later for it
-- than anyone could see, and the frames between ask the game nothing.
local nextRead = 0;
local function Track(now)
    if now < nextRead then return; end
    nextRead = now + READ_EVERY;
    if not Read() then
        ready = false;
        for id in pairs(last) do last[id] = nil; end
        return;
    end
    if not ready then
        ready, settleUntil = true, now + SETTLE;
    end
    local settling = settleUntil ~= nil and now < settleUntil;
    if not settling then
        settleUntil = nil;
        for id, count in pairs(last) do
            for _ = (counts[id] or 0) + 1, count do Add(id, false); end
        end
        for id, count in pairs(counts) do
            for _ = (last[id] or 0) + 1, count do Add(id, true); end
        end
    end
    for id in pairs(last) do last[id] = nil; end
    for id, count in pairs(counts) do last[id] = count; end
end

-- Drawing

local boxSize = { 0, 0 };
local cornerA, cornerB = { 0, 0 }, { 0, 0 };
local uvA, uvB = { 0, 0 }, { 1, 1 };
local pointA, pointB, pointC = { 0, 0 }, { 0, 0 }, { 0, 0 };
local tint = { 1, 1, 1, 1 };
local shade = { 0, 0, 0, 0 };
local outlineMin, outlineMax = { 0, 0 }, { 0, 0 };
local signWidths, measuredFont, measuredSize = {}, nil, nil;
local measuredStyle, measuredTitle = nil, nil;
local itemSheet, itemFramed;

local LOST_ICON = 0.45;    -- how solid a lost status's icon is, in the styles that dim it
local ARROW_GAP = 6;       -- between the name and its arrow (Title Italic)
local SLOT_GAP = 8;        -- between the slot and the words beside it (Slot And Caption)
-- Theme Ribbon's measures, in one table: DrawLines is at LuaJIT's limit of 60 upvalues
local RIBBON = {
    side = 8,    -- from the strip's end to the line on it
    back = 0.8,  -- how solid the strip's background is, of the theme's own
    span = 0.75, -- how much of the box's width the strip takes, from the side the line sits
};
local CAPTION_GAP = 8;     -- between the name and its caption (Theme Ribbon)
local CAPSULE_GAP = 6;     -- between the icon and the bar (Bar Capsule)
local slotEdge = { 0.78, 0.80, 0.92, 0.45 }; -- the slot's light edge

-- The theme's Title Font (nil: the line's own), the captions' size, and what is measured in them
local titleFace, captionSize = nil, 14;
local titleSigns, captionWidths = {}, {};
local captionWords = { 'Gained', 'Afflicted', 'Wore Off', 'Obtained', 'Key Item', 'In Pool', 'Earned', 'Skill Up', 'Level Up' };

-- The fonts DrawLines has pushed and not yet popped: DrawBox pops any an error leaves behind
local pushes = 0;
local function PushFont(face, size)
    imgui.PushFont(face, size);
    pushes = pushes + 1;
end
local function PopFont()
    imgui.PopFont();
    pushes = pushes - 1;
end

local function Color(line, options)
    if line.kind ~= nil then return options[kindColors[line.kind]]; end
    if not line.gained then return options.lostColor; end
    return enfeebles[line.id] and options.enfeebleColor or options.buffColor;
end

-- What happened, in a word or two, for the styles that say so
local function Caption(line)
    if line.kind ~= nil then return kindCaptions[line.kind]; end
    if not line.gained then return 'Wore Off'; end
    return enfeebles[line.id] and 'Afflicted' or 'Gained';
end

-- The signs, the heights and the captions, in the line's font (pushed by DrawBox) at size and in the
-- theme's Title Font
local function Measure(size, titleFile)
    titleFace = fonts.Get(titleFile);
    signWidths['+'], signWidths['-'] = imgui.CalcTextSize('+'), imgui.CalcTextSize('-');
    local _;
    _, textHeight = imgui.CalcTextSize('A');
    PushFont(titleFace, size);
    titleSigns['+'], titleSigns['-'] = imgui.CalcTextSize('+'), imgui.CalcTextSize('-');
    _, titleHeight = imgui.CalcTextSize('A');
    PopFont();
    captionSize = math.max(8, math.floor(size * 0.6 + 0.5));
    PushFont(titleFace, captionSize);
    for _, words in ipairs(captionWords) do captionWidths[words] = imgui.CalcTextSize(words); end
    _, captionHeight = imgui.CalcTextSize('A');
    PopFont();
end

-- What the line being drawn is drawn with: set by DrawLines before each style's own drawing
local list, edge, dark, alpha;
local iconHandle, iconOwn, iconUV, iconWidth, iconHeight;

-- The line's icon with its top left corner at left, top; dimmed, as a lost status's is in most styles
local function DrawIcon(left, top, dim)
    if iconHandle == nil then return; end
    cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, top, left + iconWidth, top + iconHeight;
    if iconUV ~= nil then
        uvA[1], uvA[2], uvB[1], uvB[2] = iconUV[1], iconUV[2], iconUV[3], iconUV[4];
    elseif iconOwn then
        uvA[1], uvA[2], uvB[1], uvB[2] = icons.OwnLeft, 0, icons.OwnRight, 1;
    else
        uvA[1], uvA[2], uvB[1], uvB[2] = 0, 0, 1, 1;
    end
    tint[1], tint[2], tint[3], tint[4] = 1, 1, 1, alpha * (dim and LOST_ICON or 1);
    list:AddImage(iconHandle, cornerA, cornerB, uvA, uvB, imgui.GetColorU32(tint));
end

-- Words in a font of the size given, with the edge
local function Words(face, size, x, y, packed, words)
    PushFont(face, size);
    text.Packed(list, x, y, packed, words, edge, dark);
    PopFont();
end

-- The colour given, faded with the line, as imgui takes it
local function Packed(color, r, g, b)
    tint[1], tint[2], tint[3], tint[4] = r or color[1], g or color[2], b or color[3], color[4] * alpha;
    return imgui.GetColorU32(tint);
end

-- The theme's Text Color, faded with the line; dimmed towards grey for a lost status
local function NamePacked(line)
    local color = theme.Get().TextColor;
    if line.gained then return Packed(color); end
    return Packed(color, color[1] * 0.5 + 0.3, color[2] * 0.5 + 0.3, color[3] * 0.5 + 0.3);
end

-- A small triangle in the kind's colour with the dark edge round it, centred on cx, cy: pointing up,
-- or down
local function Arrow(cx, cy, size, up, packed)
    for pass = 1, 2 do
        local grow = pass == 1 and edge * 1.8 or 0;
        if pass == 2 or edge > 0 then
            local half, tall = size / 2 + grow, size * 0.87 / 2 + grow;
            -- clockwise on the screen, as imgui smooths a shape's edge
            if up then
                pointA[1], pointA[2] = cx, cy - tall;
                pointB[1], pointB[2] = cx + half, cy + tall;
                pointC[1], pointC[2] = cx - half, cy + tall;
            else
                pointA[1], pointA[2] = cx - half, cy - tall;
                pointB[1], pointB[2] = cx + half, cy - tall;
                pointC[1], pointC[2] = cx, cy + tall;
            end
            list:AddTriangleFilled(pointA, pointB, pointC, pass == 1 and dark or packed);
        end
    end
end

-- A part of a strip, from x1 to x2, solid where its colour is solid and faded where clear
local function Band(x1, y1, x2, y2, leftColor, rightColor)
    if x2 <= x1 then return; end
    cornerA[1], cornerA[2], cornerB[1], cornerB[2] = x1, y1, x2, y2;
    if leftColor == rightColor then
        list:AddRectFilled(cornerA, cornerB, leftColor);
    else
        list:AddRectFilledMultiColor(cornerA, cornerB, leftColor, rightColor, rightColor, leftColor);
    end
end

-- A strip across the box from y1 to y2: solid on the half the line sits to, fading out towards the
-- other end (towards both, centred)
local function Strip(align, x, width, y1, y2, solid, clear)
    if align == 'right' then
        Band(x, y1, x + width / 2, y2, clear, solid);
        Band(x + width / 2, y1, x + width, y2, solid, solid);
    elseif align == 'center' then
        Band(x, y1, x + width / 4, y2, clear, solid);
        Band(x + width / 4, y1, x + width * 3 / 4, y2, solid, solid);
        Band(x + width * 3 / 4, y1, x + width, y2, solid, clear);
    else
        Band(x, y1, x + width / 2, y2, solid, solid);
        Band(x + width / 2, y1, x + width, y2, solid, clear);
    end
end

-- Where the line's left end goes in the box, for its whole width
local function Place(align, x, width, whole)
    if align == 'center' then return x + (width - whole) / 2; end
    if align == 'right' then return x + width - whole; end
    return x;
end

local function DrawLines(options, x, y, now, stream)
    local lines = stream.lines;
    list = imgui.GetWindowDrawList();
    local width = options.width[1];
    iconHeight = options.iconSize[1];
    edge = text.Edge(); -- the theme's Text Outline
    local look = theme.Get();
    local useOwn = look.StatusIcons;
    local lineStyle, align = options.lineStyle, options.align;

    local font, size = imgui.GetFont(), imgui.GetFontSize();
    local titleFile = look.TitleFontFile;
    if font ~= measuredFont or size ~= measuredSize or lineStyle ~= measuredStyle or titleFile ~= measuredTitle then
        measuredFont, measuredSize, measuredStyle, measuredTitle = font, size, lineStyle, titleFile;
        Measure(size, titleFile);
        for _, source in ipairs(everyStream) do
            for _, line in ipairs(source.lines) do line.width = nil; end
        end
    end
    -- the name is in the theme's Title Font in these, and measured in it
    local titled = lineStyle == 'italic' or lineStyle == 'capsule';
    local lineHeight = LineHeight(options);
    local travel = Travel(options);
    local duration = Duration(options);

    local edgeColor = text.EdgeColor();
    local showDrops = options.showDrops[1];
    local up, fadeIn = options.scrollDirection == 'up', options.fadeIn[1];
    local lostFade = options.fadeLost[1] and math.max(0, math.min(100, options.lostOpacity[1])) / 100 or 1;
    for index = 1, #lines do
        local line = lines[index];
        local age = now - line.start;
        local progress = age / duration;
        if progress >= 0 and progress < 1 and (not line.drop or showDrops) then
            alpha = progress < FADE_FROM and 1 or (1 - progress) / (1 - FADE_FROM);
            if fadeIn and age < FADE_IN then alpha = alpha * age / FADE_IN; end
            -- Fade Lost: a lost status's whole line (words, icon, edge and background) less solid
            if lostFade < 1 and line.kind == nil and not line.gained then alpha = alpha * lostFade; end
            -- Up: from the bottom of the box to the top, fading as it nears the top
            -- on a whole pixel: imgui puts text on whole pixels and the strip, the icon and the edges
            -- anywhere, so a line placed between two has its parts step at different moments
            local top = math.floor(y + travel * (up and 1 - progress or progress) + 0.5);
            local sign = line.gained and '+' or '-';
            local lost = not line.gained;

            iconHandle, iconOwn, iconUV = nil, nil, nil;
            if line.kind == nil then
                iconHandle, iconOwn = icons.Get(line.id, useOwn);
            elseif line.picture then
                if not itemFramed then
                    itemSheet, itemFramed = itemicons.Frame(), true;
                end
                if itemSheet ~= nil then iconUV = itemicons.Place(line.picture); end
                if iconUV ~= nil then iconHandle = itemSheet; end
            end
            iconWidth = iconHandle == nil and 0 or (iconOwn and math.floor(iconHeight * icons.OwnAspect + 0.5) or iconHeight);
            local iconRoom = iconWidth > 0 and iconWidth + iconGap or 0;
            if line.width == nil then
                if titled then
                    PushFont(titleFace, size);
                    line.width = imgui.CalcTextSize(line.words);
                    PopFont();
                else
                    line.width = imgui.CalcTextSize(line.words);
                end
            end

            local color = Color(line, options);
            local packed = Packed(color);
            shade[1], shade[2], shade[3], shade[4] = edgeColor[1], edgeColor[2], edgeColor[3], edgeColor[4] * alpha;
            dark = imgui.GetColorU32(shade);
            local iconTop = top + (lineHeight - iconHeight) / 2;

            if lineStyle == 'italic' then
                -- [icon] Name, and an arrow up for gained, down for lost
                local arrow = math.max(5, math.floor(titleHeight * 0.32 + 0.5));
                local left = Place(align, x, width, iconRoom + line.width + ARROW_GAP + arrow);
                DrawIcon(left, iconTop, lost);
                left = left + iconRoom;
                Words(titleFace, size, left, top + (lineHeight - titleHeight) / 2, packed, line.words);
                Arrow(left + line.width + ARROW_GAP + arrow / 2, top + lineHeight / 2, arrow, line.gained, packed);

            elseif lineStyle == 'slot' then
                -- the icon in a slot; beside it the name, and under the name the caption
                local caption = Caption(line);
                local slot = iconHeight + 2 * SLOT_PAD;
                local left = Place(align, x, width, slot + SLOT_GAP + math.max(line.width, captionWidths[caption]));
                local slotTop = top + (lineHeight - slot) / 2;
                cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, slotTop, left + slot, slotTop + slot;
                local back = look.BackgroundColor;
                tint[1], tint[2], tint[3], tint[4] = back[1], back[2], back[3], 0.55 * alpha;
                list:AddRectFilled(cornerA, cornerB, imgui.GetColorU32(tint), 3);
                list:AddRect(cornerA, cornerB, Packed(slotEdge), 3, 0, 1);
                DrawIcon(left + (slot - iconWidth) / 2, slotTop + SLOT_PAD, lost);
                left = left + slot + SLOT_GAP;
                local rowsTop = top + (lineHeight - textHeight - captionHeight) / 2;
                text.Packed(list, left, rowsTop, NamePacked(line), line.words, edge, dark);
                Words(titleFace, captionSize, left, rowsTop + textHeight, packed, caption);

            elseif lineStyle == 'ribbon' then
                -- a strip of the theme's background across the box, edged top and bottom in its border
                -- colour; on it + [icon] Name and the caption
                local back, border = look.BackgroundColor, theme.GameBorderColor();
                tint[1], tint[2], tint[3], tint[4] = back[1], back[2], back[3], back[4] * alpha * RIBBON.back;
                local solid = imgui.GetColorU32(tint);
                tint[4] = 0;
                local clear = imgui.GetColorU32(tint);
                -- the strip is shorter than the box, so a long line runs on past where it fades
                local stripWidth = math.floor(width * RIBBON.span + 0.5);
                local stripX = Place(align, x, width, stripWidth);
                Strip(align, stripX, stripWidth, top, top + lineHeight, solid, clear);
                solid = Packed(border);
                tint[4] = 0;
                clear = imgui.GetColorU32(tint);
                Strip(align, stripX, stripWidth, top, top + 1, solid, clear);
                Strip(align, stripX, stripWidth, top + lineHeight - 1, top + lineHeight, solid, clear);

                local caption = Caption(line);
                local whole = signWidths[sign] + iconGap + iconRoom + line.width + CAPTION_GAP + captionWidths[caption];
                local left = Place(align, x + RIBBON.side, width - 2 * RIBBON.side, whole);
                text.Packed(list, left, top + (lineHeight - textHeight) / 2, packed, sign, edge, dark);
                left = left + signWidths[sign] + iconGap;
                DrawIcon(left, iconTop, lost);
                left = left + iconRoom;
                text.Packed(list, left, top + (lineHeight - textHeight) / 2, NamePacked(line), line.words, edge, dark);
                Words(titleFace, captionSize, left + line.width + CAPTION_GAP, top + (lineHeight - captionHeight) / 2, packed, caption);

            elseif lineStyle == 'capsule' then
                -- [icon], then a bar tinted the kind's colour with the name on it and the sign at its end
                local scale = size / 22;
                local pad, signGap = math.floor(12 * scale + 0.5), math.floor(14 * scale + 0.5);
                local barWidth = math.max(math.floor(200 * scale + 0.5), pad + line.width + signGap + titleSigns[sign] + pad);
                local barHeight = math.max(6, math.floor(lineHeight * 20 / 34 + 0.5));
                local left = Place(align, x, width, (iconWidth > 0 and iconWidth + CAPSULE_GAP or 0) + barWidth);
                DrawIcon(left, iconTop, lost);
                if iconWidth > 0 then left = left + iconWidth + CAPSULE_GAP; end
                local barTop = top + (lineHeight - barHeight) / 2;
                -- a lost status's bar in its colour darkened, a mid grey as it comes
                local darken = lost and 0.6 or 1;
                tint[1], tint[2], tint[3], tint[4] = color[1] * darken, color[2] * darken, color[3] * darken, color[4] * alpha;
                if not bars.Draw(list, left, barTop, barWidth, barHeight, 1, tint) then
                    cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, barTop, left + barWidth, barTop + barHeight;
                    list:AddRectFilled(cornerA, cornerB, imgui.GetColorU32(tint), barHeight / 2);
                end
                local words = Packed(look.TextColor);
                local wordsTop = top + (lineHeight - titleHeight) / 2;
                Words(titleFace, size, left + pad, wordsTop, words, line.words);
                Words(titleFace, size, left + barWidth - pad - titleSigns[sign], wordsTop, words, sign);

            else
                -- Plain: + [icon] Name, all in the kind's colour
                local left = Place(align, x, width, signWidths[sign] + iconGap + iconRoom + line.width);
                local textTop = top + (lineHeight - textHeight) / 2;
                text.Packed(list, left, textTop, packed, sign, edge, dark);
                left = left + signWidths[sign] + iconGap;
                DrawIcon(left, iconTop, false);
                left = left + iconRoom;
                text.Packed(list, left, textTop, packed, line.words, edge, dark);
            end
        end
    end
end

local function DrawBox(options, now, stream, name)
    local x, y = imgui.GetCursorScreenPos();
    boxSize[1], boxSize[2] = options.width[1], options.height[1];
    imgui.Dummy(boxSize);
    local organizing = organize.IsActive();
    -- unlocked (or organizing) with no box to see, its edge shows where it is, to be dragged
    if (organizing or not options.locked[1]) and options.boxStyle ~= 'background' and options.showOutline[1] then
        outlineMin[1], outlineMin[2], outlineMax[1], outlineMax[2] = x, y, x + boxSize[1], y + boxSize[2];
        imgui.GetWindowDrawList():AddRect(outlineMin, outlineMax, imgui.GetColorU32(theme.Get().TextColor), 0, 0, 1);
    end

    local face, size = fonts.Get(options.fontFile), options.fontSize[1];
    local pushed = face ~= nil or size > 0;
    if pushed then imgui.PushFont(face, size > 0 and size or imgui.GetFontSize()); end
    local ok, err = pcall(DrawLines, options, x, y, now, stream);
    while pushes > 0 do PopFont(); end
    if pushed then imgui.PopFont(); end
    if not ok then error(err, 0); end

    if organizing then
        -- where it is, kept as a drag keeps it, and noted for organizing
        organize.Track(name, options.pos);
        options.pos[1], options.pos[2] = math.floor(options.pos[1] + 0.5), math.floor(options.pos[2] + 0.5);
    elseif not options.locked[1] then
        local wx, wy = imgui.GetWindowPos();
        options.pos[1], options.pos[2] = math.floor(wx + 0.5), math.floor(wy + 0.5);
    end
end

local place = true; -- the windows are put where the settings say, next frame
local windowOptions = { alpha = 1 };
local transparent = { 0, 0, 0, 0 };
local open = { true };

-- The box's content, drawn by winxi.window with what Draw has set for it: one function for every frame
-- and both boxes, in place of one made each time
local boxOptions, boxNow, boxStream, boxName;
local function DrawContent()
    organize.Label(boxName);
    DrawBox(boxOptions, boxNow, boxStream, boxName);
end
local plainFlags, boxFlags; -- the window's flags, with no background and with one: worked out once

local function Draw(options, now, stream, name)
    -- organizing: shown whatever its switch and fade, at full opacity, and neither locked nor click-through
    local organizing = organize.IsActive();
    local wanted = options.isVisible[1] or organizing;
    local alpha = wanted and 1 or 0;
    if options.fadeInOut[1] then alpha = fade.Presence(name, wanted); end
    if organizing then alpha = 1; end
    if alpha <= 0.01 then return; end

    -- nothing to show: no window, unless it is there to be placed or set
    local placing = organizing or not options.locked[1] or app.showConfig[1];
    if #stream.lines == 0 and not placing then return; end

    if boxFlags == nil then
        boxFlags = bit.bor(style.TitlelessFlags(), ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoFocusOnAppearing,
            ImGuiWindowFlags_NoNav, ImGuiWindowFlags_NoScrollbar, ImGuiWindowFlags_NoScrollWithMouse);
        plainFlags = bit.bor(boxFlags, ImGuiWindowFlags_NoBackground);
    end
    local box = options.boxStyle == 'background';
    local flags = box and boxFlags or plainFlags;
    windowOptions.alpha = alpha;
    local locked = options.locked[1] and not organizing;
    windowOptions.locked, windowOptions.clickThrough = locked, locked; -- Lock Window
    windowOptions.background = not box and transparent or nil;
    windowOptions.border = not box and transparent or nil;
    windowOptions.padding = not box and 0 or nil;
    if box then windowOptions.shadow = nil; else windowOptions.shadow = false; end

    if organizing and not place then
        organize.Place(name, options.pos);
    else
        imgui.SetNextWindowPos(options.pos, (locked or place) and ImGuiCond_Always or ImGuiCond_FirstUseEver);
    end
    boxOptions, boxNow, boxStream, boxName = options, now, stream, name;
    window.Plain(name, open, flags, DrawContent, windowOptions);
end

-- Lines that have reached the bottom are let go
local function Prune(options, now, stream)
    local lines = stream.lines;
    if #lines == 0 then return; end -- most frames
    local duration = Duration(options);
    local kept = 0;
    for index = 1, #lines do
        local line = lines[index];
        lines[index] = nil;
        if now - line.start < duration then
            kept = kept + 1;
            lines[kept] = line;
        end
    end
    if kept == 0 then stream.nextStart = 0; end
end

-- Settings

local speedSpec = { format = '%d px/s' };
local lockSpec = { description = 'Keeps the box where it is, and lets clicks through it. Off, you can drag it and its edge shows.' };
local dropsLockSpec = { label = 'Lock Drops', description = 'Keeps the item box where it is, and lets clicks through it. Locked, it hides while empty.' };
local dropsDependent, dropsLockDependent, dropsPositionDependent = {}, {}, {};
local lostDependent = { format = '%d%%' };
local poolDependent = {};
-- each kind of gain's colour row's spec, and the hidden labels of its two rows, made once
local gainDependents = {};
for _, key in ipairs({ 'gil', 'exp', 'limit', 'skill', 'level' }) do
    gainDependents[key] = { check = '##sct.' .. kindSwitches[key], color = '##sct.' .. kindColors[key] };
end
local entrySpec = { indent = true };

-- An ignore list's rows: a field to type a name in with Add beside it (Enter adds it too), then a row
-- for each name on the list with Remove beside it. The hidden labels are made once.
local ignoreFields = {
    status = { text = { '' }, field = '##sct.ignoreStatus', add = 'Add##sct.ignoreStatus', remove = {}, prefix = 'Remove##sct.ignoreStatus.' },
    item = { text = { '' }, field = '##sct.ignoreItem', add = 'Add##sct.ignoreItem', remove = {}, prefix = 'Remove##sct.ignoreItem.' },
};
local function IgnoreRows(name, sentence, list, field)
    widgets.BeginRow(name, sentence);
    local addWidth = imgui.CalcTextSize('Add');
    local _, height = imgui.CalcTextSize('A');
    local style = imgui.GetStyle();
    local room = (height or 14) * widgets.RowControlWidth - addWidth - 2 * style.FramePadding.x - style.ItemSpacing.x;
    imgui.SetNextItemWidth(math.max((height or 14) * 4, room));
    local entered = imgui.InputText(field.field, field.text, 64, ImGuiInputTextFlags_EnterReturnsTrue);
    imgui.SameLine();
    if (imgui.Button(field.add) or entered) and IgnoreAdd(list, field.text[1]) then
        field.text[1] = '';
        app:Save();
    end
    widgets.EndRow();
    local removed = nil;
    for index, entry in ipairs(list) do
        local label = field.remove[index];
        if label == nil then
            label = field.prefix .. index;
            field.remove[index] = label;
        end
        widgets.BeginRow(tostring(entry), nil, entrySpec);
        if imgui.Button(label) then removed = index; end
        widgets.EndRow();
    end
    if removed ~= nil then
        table.remove(list, removed);
        ignoredOf = nil;
        app:Save();
    end
end

-- A kind of gain's switch, and its colour under it
local function GainRows(key, show, showSentence, color, colorSentence, options)
    local dependent = gainDependents[key];
    dependent.parent = options[kindSwitches[key]];
    widgets.Check(show, showSentence, options[kindSwitches[key]], dependent.check);
    widgets.Color(color, colorSentence, options[kindColors[key]], dependent.color, dependent);
end

-- Whether a name is a status's, in any capitals: every status's name is looked up the first time
-- this is asked, and kept
local statusNames = nil;
local function IsStatus(name)
    if statusNames == nil then
        statusNames = {};
        local resources = AshitaCore:GetResourceManager();
        for id = 1, 0x3FF do
            local found = resources:GetString('buffs.names', id);
            if type(found) == 'string' and found ~= '' then statusNames[found:lower()] = true; end
        end
    end
    return statusNames[name:lower()] == true;
end

-- /sct ignore <name>: the name goes on the status list if a status has it, on the item list if not;
-- "status" or "item" before the name chooses the list. /sct unignore <name> takes it off either.
local function IgnoreCommand(options, args, adding)
    local name = table.concat(args, ' ', 3):match('^%s*(.-)%s*$');
    local chosen, rest = name:match('^(%a+)%s+(.+)$');
    chosen = chosen and chosen:lower();
    if chosen == 'status' or chosen == 'item' then name = rest; else chosen = nil; end
    if name == '' then
        app:Say(adding and '/sct ignore <name> keeps a status or an item from making a line.' or '/sct unignore <name> takes a name off the ignore lists.');
        return;
    end
    if adding then
        local status = chosen == 'status' or (chosen == nil and IsStatus(name));
        local list = status and options.ignoreStatuses or options.ignoreItems;
        if IgnoreAdd(list, name) then
            app:Say(('%s is on the %s ignore list: it makes no line.'):format(name, status and 'status' or 'item'));
        else
            app:Say(('%s is on the %s ignore list already.'):format(name, status and 'status' or 'item'));
        end
    else
        local removed = IgnoreRemove(options.ignoreStatuses, name);
        removed = IgnoreRemove(options.ignoreItems, name) or removed;
        app:Say(removed and ('%s is off the ignore lists.'):format(name) or ('%s is on neither ignore list.'):format(name));
    end
    app:Save();
end

local function DrawSettings(options)
    -- the rows under Separate Popup depend on it, and it on Show Received Items
    dropsDependent.parent = options.showDrops;
    dropsLockSpec.parent = options.showDrops;
    dropsPositionDependent.parent = options.showDrops;
    poolDependent.parent = options.showDrops[1] and options.showPool[1];

    if widgets.Header('Window', true) then
        widgets.Check('Visible', 'Shows the scrolling text. /sct show and /sct hide switch it too.', options.isVisible, '##sct.visible');
        widgets.Lock(options.locked, '##sct.locked', lockSpec);
        if widgets.Numbers('Position', 'Where the box\'s corner is on the screen.', options.pos, '##sct.position') then place = true; end
        local chosen = widgets.Dropdown('Box Style', 'Text Only is the lines alone. Full Background puts a window behind them while they move.', boxStyles, options.boxStyle, '##sct.boxStyle');
        if chosen ~= nil then options.boxStyle = chosen; end
        if options.boxStyle ~= 'background' then
            widgets.Check('Show Outline', 'Draws the box\'s edge while it is unlocked, so you can see where it is.', options.showOutline, '##sct.showOutline');
        end
        widgets.Slider('Box Width', 'How wide the box is.', options.width, 80, 800, '##sct.width', widgets.Pixels);
        widgets.Slider('Box Height', 'How tall the box is.', options.height, 60, 1000, '##sct.height', widgets.Pixels);
        widgets.Slider('Scroll Speed', 'How fast a line moves down the box.', options.speed, 10, 600, '##sct.speed', speedSpec);
        chosen = widgets.Dropdown('Scroll Direction', 'Down starts each line at the top of the box and moves it down; Up starts it at the bottom and moves it up.', directions, options.scrollDirection, '##sct.scrollDirection');
        if chosen ~= nil then options.scrollDirection = chosen; end
        widgets.Check('Fade In', 'Brings each line in over a moment instead of at full strength.', options.fadeIn, '##sct.fadeIn');
        widgets.Slider('Line Spacing', 'The gap between one line and the next when they come close together.', options.spacing, 0, 40, '##sct.spacing', widgets.Pixels);
        chosen = widgets.Dropdown('Align', 'Where the lines sit across the box.', aligns, options.align, '##sct.align');
        if chosen ~= nil then options.align = chosen; end
    end

    if widgets.Header('Received Items') then
        widgets.Check('Show Received Items', 'Shows a line with its picture when you get an item or key item.', options.showDrops, '##sct.showDrops');
        if widgets.Check('Separate Popup', 'Items get their own box instead of scrolling with the statuses.', options.dropsSeparate, '##sct.dropsSeparate', dropsDependent) then place = true; end
        if options.dropsSeparate[1] then
            widgets.Lock(options.dropsLocked, '##sct.dropsLocked', dropsLockSpec);
            if widgets.Numbers('Drop Position', 'Where the item box\'s corner is on the screen.', options.dropsPos, '##sct.dropsPos', dropsPositionDependent) then place = true; end
        end
        widgets.Color('Drop Color', 'The colour items are written in.', options.dropColor, '##sct.dropColor', dropsDependent);
        widgets.Color('Key Item Color', 'The colour key items are written in.', options.keyItemColor, '##sct.keyItemColor', dropsDependent);
        widgets.Check('Show Treasure Pool', 'Shows a line with its picture when an item enters the treasure pool you share with your party.', options.showPool, '##sct.showPool', dropsDependent);
        widgets.Color('Pool Color', 'The colour items in the treasure pool are written in.', options.poolColor, '##sct.poolColor', poolDependent);
        if widgets.Action('Test Drop', 'Sends a sample item, key item and treasure pool item down the box. /sct testdrop does the same.', 'Test##sct.testDrop') then TestDrop(); end
    end

    if widgets.Header('Gains') then
        GainRows('gil', 'Show Gil', 'Shows a line with the gil an enemy or a training regime gives you.', 'Gil Color', 'The colour gil is written in.', options);
        GainRows('exp', 'Show Experience', 'Shows a line with the experience points you gain.', 'Experience Color', 'The colour experience points are written in.', options);
        GainRows('limit', 'Show Limit Points', 'Shows a line with the limit points you gain.', 'Limit Point Color', 'The colour limit points are written in.', options);
        GainRows('skill', 'Show Skill Ups', 'Shows a line as one of your skills rises, and as it reaches a new level.', 'Skill Up Color', 'The colour skill ups are written in.', options);
        GainRows('level', 'Show Level Ups', 'Shows a line as you reach a new level.', 'Level Up Color', 'The colour level ups are written in.', options);
        if widgets.Action('Test Gains', 'Sends sample gil, experience, limit points, a skill up and a level up down the box. /sct testgains does the same.', 'Test##sct.testGains') then TestGains(); end
    end

    if widgets.Header('Ignore Lists') then
        IgnoreRows('Ignore Statuses', 'A status named here never makes a line, gained or lost.', options.ignoreStatuses, ignoreFields.status);
        IgnoreRows('Ignore Items', 'An item or key item named here never makes a line, received or in the treasure pool.', options.ignoreItems, ignoreFields.item);
    end

    if widgets.Header('Lines') then
        local chosen = widgets.Dropdown('Line Style', 'How each line is drawn: the name alone, in the Title Font with an arrow, beside a slot with a caption, on a strip of the Winxi Theme background, or on a bar.', lineStyles, options.lineStyle, '##sct.lineStyle');
        if chosen ~= nil then options.lineStyle = chosen; end
        widgets.Check('Show Gained', 'Shows a line as you gain a status.', options.showGained, '##sct.showGained');
        widgets.Check('Show Lost', 'Shows a line as you lose one.', options.showLost, '##sct.showLost');
        widgets.Color('Buff Color', 'The colour of a helpful status gained.', options.buffColor, '##sct.buffColor');
        widgets.Color('Enfeeble Color', 'The colour of a harmful status gained.', options.enfeebleColor, '##sct.enfeebleColor');
        widgets.Color('Lost Color', 'The colour of a status lost.', options.lostColor, '##sct.lostColor');
        widgets.Check('Fade Lost', 'Draws the line of a status lost fainter than the others.', options.fadeLost, '##sct.fadeLost');
        lostDependent.parent = options.fadeLost;
        widgets.Slider('Lost Opacity', 'How solid the line of a status lost is.', options.lostOpacity, 10, 100, '##sct.lostOpacity', lostDependent);
        widgets.Slider('Icon Size', 'How tall the status icons are.', options.iconSize, 12, 64, '##sct.iconSize', widgets.Pixels);
        widgets.FontFile(options, 'fontFile', '##sct.fontFile');
        widgets.FontSize(options, 'fontSize', '##sct.fontSize');
        if widgets.Action('Test Lines', 'Sends a status gained, a harmful one and a status lost down the box. /sct test does the same.', 'Test##sct.test') then
            Add(33, true); Add(4, true); Add(33, false);
        end
    end
end

app = shell.New({
    defaults = defaults,
    window = windowName,
    configTitle = 'SCT Settings',
    command = '/sct',
    help = '/sct opens or closes the settings; /sct show and /sct hide show or hide the text; /sct test sends status lines; /sct testdrop sends a sample item, key item and pool item; /sct testgains sends sample gains; /sct ignore <name> and /sct unignore <name> put a status or item on the ignore lists and take it off.',
    bareOpensConfig = true,
    drawSettings = DrawSettings,
    commands = {
        show = function(options) options.isVisible[1] = true; end,
        hide = function(options) options.isVisible[1] = false; end,
        test = function() Add(33, true); Add(4, true); Add(33, false); end,
        testdrop = TestDrop,
        testgains = TestGains,
        ignore = function(options, args) IgnoreCommand(options, args, true); end,
        unignore = function(options, args) IgnoreCommand(options, args, false); end,
    },
    onSettings = function(options)
        place = true;
        ignoredOf = nil;
        if type(options.ignoreStatuses) ~= 'table' then options.ignoreStatuses = T{ }; end
        if type(options.ignoreItems) ~= 'table' then options.ignoreItems = T{ }; end
        -- Show Box, before Box Style
        if options.showBox ~= nil then
            local shown = type(options.showBox) == 'table' and options.showBox[1];
            options.boxStyle = shown and 'background' or 'text';
            options.showBox = nil;
        end
        -- Scroll Time, before Scroll Speed: the speed that took the same time down the box
        if options.duration ~= nil then
            local seconds = type(options.duration) == 'table' and tonumber(options.duration[1]) or nil;
            if seconds ~= nil and seconds > 0 then
                options.speed[1] = math.max(10, math.min(600, math.floor(Travel(options) / seconds + 0.5)));
            end
            options.duration = nil;
        end
    end,
});

-- Every packet the game is sent comes by here, and nearly all are none of these: what a packet is, is
-- asked once and looked up, and its data asked for only by what reads it
ashita.events.register('packet_in', 'sct_items', function(e)
    local id = e.id;
    local read = gainReaders[id];
    if read ~= nil then
        local raw = e.data_raw;
        if raw ~= nil then read(raw); end
    elseif acquisitions.Packets[id] then
        acquisitions:Packet(id, e.data);
    end
end);

ashita.events.register('packet_out', 'sct_item_moves', function(e)
    if e.blocked then return; end
    acquisitions:Outgoing(e.id, e.data, AshitaCore:GetMemoryManager());
end);

-- The item box's settings: the main box's, but for its own place and lock. Made once for each settings
-- table (another character's is another table), not each frame.
local dropsName = windowName .. '.drops';
local dropOptions, dropOptionsOf = nil, nil;
local function DropOptions(options)
    if dropOptionsOf ~= options then
        dropOptionsOf = options;
        dropOptions = setmetatable({}, { __index = options });
    end
    dropOptions.pos, dropOptions.locked = options.dropsPos, options.dropsLocked;
    return dropOptions;
end

-- Holds the sample lines still, spread down the box short of where they fade: their start is set back
-- from now by as far down as each is
local function HoldSamples(options, now, stream)
    local lines = stream.lines;
    local duration = Duration(options);
    for index = 1, #lines do
        lines[index].start = now - duration * FADE_FROM * (index - 0.5) / #lines;
    end
end

organize.SetLabels({ [windowName] = 'Scrolling Text', [dropsName] = 'Items' });

ashita.events.register('d3d_present', 'sct_present', function()
    local now = os.clock();
    Track(now);
    -- Initial bag/key-item snapshots and zone refreshes are baselines, not gains.
    if not ready or settleUntil ~= nil then
        acquisitions:Reset();
    else
        acquisitions:Update(AshitaCore:GetMemoryManager());
    end
    local options = app.options;
    Prune(options, now, statusStream);
    Prune(options, now, dropStream);
    if not app:BeginFrame() then return; end
    itemFramed = false;
    if organize.IsActive() then
        -- the sample lines, in each box there is: the item box only with Separate Popup on
        HoldSamples(options, now, sampleStatus);
        Draw(options, now, sampleStatus, windowName);
        if options.showDrops[1] and options.dropsSeparate[1] then
            HoldSamples(options, now, sampleDrops);
            Draw(DropOptions(options), now, sampleDrops, dropsName);
        end
    else
        Draw(options, now, statusStream, windowName);
        if options.showDrops[1] and (options.dropsSeparate[1] or #dropStream.lines > 0) then
            Draw(DropOptions(options), now, dropStream, dropsName);
        end
    end
    place = false;
end);
