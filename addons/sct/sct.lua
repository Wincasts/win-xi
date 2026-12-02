addon.name    = 'sct';
addon.author  = 'win';
addon.version = '0.18.1';
addon.desc    = 'Scrolling text for statuses, received items, key items, gil, experience and skill ups.';
addon.link    = 'https://github.com/Wincasts/win-xi';

-- Scrolling combat text for the player's own statuses: as one is gained, "[icon] + Name" starts at
-- the top of a box and moves down it, fading out just before it reaches the bottom (or from the
-- bottom up, with Scroll Direction Up); as one is lost, "[icon] - Name" does the same. A buff gained
-- is blue, an enfeeble gained purple (enfeebles.lua), an item gold, a key item a deeper blue, anything
-- lost grey.
-- The icons are winxi's choice (winxi.statusicons): the theme's set where Custom Icons is on and the
-- set has one, the game's (from its DATs, as pivot has them) otherwise.
--
-- Items in the treasure pool, and the gil, experience, limit points, skill ups and level ups the
-- server tells the player of in its messages, have lines of their own, which go where items go. An
-- item, gil or points received again while its line has yet to fade are added to that line. The
-- experience, limit points and gil of a kill come in messages of their own and share one line, the
-- reward line ("360 EXP  120 Gil"). Three or more statuses of one kind gained or lost at once are one
-- line of their icons. An item whose pool line was shown makes no received line as the player wins it.
-- While many lines wait to come in, a box runs faster until they have (winxi.scroll's Tick).
--
--   /sct                  opens or closes the settings
--   /sct show             shows the text
--   /sct hide             hides it
--   /sct test             sends a buff, an enfeeble and a loss down the box, to see where it is
--   /sct testdrop         sends an item, a key item and a treasure pool item
--   /sct testgains        sends gil, experience, limit points, a skill up and a level up
--   /sct testburst        sends a burst of statuses gained and one lost
--   /sct ignore <name>    a status of that name, or else an item, never makes a line
--   /sct unignore <name>  takes the name off the ignore lists
--
-- What the player is under is read from the game each frame and set beside the last frame's. On
-- coming into an area, or logging in, the game fills the list again: what it holds for the first
-- moments there is taken as it is, not as gained.

-- The winxi this addon was made with, or a newer one (winxi.version)
local winxiNeeded = 98; -- scroll.Tick, catching up (98); winxi.scroll, statuses.TitleCase and TitleName (97); Organize from wxi (91); widgets.FontFile, FontSize (25)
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
local imgui = require('imgui');
local widgets = require('winxi.widgets');
local shell = require('winxi.shell');
local theme = require('winxi.theme');
local text = require('winxi.text');
local icons = require('winxi.statusicons');
local itemicons = require('winxi.itemicons');
local organize = require('winxi.organize');
local scroll = require('winxi.scroll');
local statuses = require('winxi.statuses');
local enfeebles = require('enfeebles');

local windowName = 'winxi.sct';
local SETTLE = 2;      -- seconds after coming into an area in which statuses are taken as they are
local READ_EVERY = 0.05; -- seconds between one reading of the player's statuses and the next
local MOST_LINES = 40; -- lines waiting or moving at once: past this the oldest are dropped
local FADE_FROM = scroll.FADE_FROM; -- how far down the box a line begins to fade
local FADE_IN = 0.15;  -- seconds a line takes to come in, with Fade In
local iconGap = 4;     -- between the sign, the icon and the name
local BURST_FROM = 3;  -- statuses of one group changed in one reading that make one line of their icons
local BURST_MOST = 8;  -- icons in such a line: the rest are counted after the sign ("3 More")
local ROW_GAP = 2;     -- between one icon and the next in such a line
local WON_FOR = 5;     -- seconds a pool item the player has won waits to reach the Inventory unshown

local defaults = T{
    isVisible = T{ true },
    pos = T{ 100, 300 },
    locked = T{ false },
    boxStyle = 'text',     -- 'text': the lines alone; 'background': the theme's window behind them
    width = T{ 260 },
    height = T{ 300 },
    speed = T{ 90 },       -- pixels a second a line moves down the box
    scrollDirection = 'down', -- 'down': a line starts at the top and moves down; 'up': from the bottom up
    fadeIn = T{ true },    -- a line comes in over FADE_IN seconds, not at full strength
    spacing = T{ 2 },      -- pixels between one line and the next
    iconSize = T{ 24 },
    align = 'left',        -- 'left', 'center' or 'right'
    fontFile = '',         -- empty inherits the Winxi theme font
    fontSize = T{ 0 },     -- zero inherits the theme size
    showGained = T{ true },
    showLost = T{ true },
    fadeLost = T{ true },    -- a lost status's line is drawn less solid than the others
    lostOpacity = T{ 70 },   -- how solid, in percent, with Fade Lost
    showDrops = T{ true },
    dropsSeparate = T{ true }, -- Item Box (on since 0.15; a saved setting is kept as it is)
    dropsPos = T{ 380, 300 },
    dropsLocked = T{ false },
    dropColor = T{ 1.00, 0.82, 0.35, 1.00 },
    keyItemColor = T{ 0.35, 0.60, 1.00, 1.00 },
    showPool = T{ true },
    poolColor = T{ 0.78, 0.64, 0.34, 1.00 },
    showGil = T{ true },
    showExp = T{ true },
    showLimit = T{ true },
    rewardColor = T{ 0.55, 0.90, 0.50, 1.00 }, -- the reward line's: gil, experience and limit points
    rewardFromExp = false, -- whether Reward Color has been taken from a saved Experience Color (onSettings)
    showSkill = T{ true },
    skillLevelOnly = T{ false }, -- a skill makes a line only as it reaches a new level
    skillColor = T{ 0.90, 0.78, 0.60, 1.00 }, -- skill ups and level ups
    showLevel = T{ true },
    ignoreStatuses = T{ }, -- names: these statuses never make a line
    ignoreItems = T{ },    -- names: nor do these items and key items
    buffColor = T{ 0.40, 0.68, 1.00, 1.00 },
    enfeebleColor = T{ 0.76, 0.50, 1.00, 1.00 },
    lostColor = T{ 0.62, 0.62, 0.62, 1.00 },
};

local boxStyles, aligns = scroll.BoxStyles, scroll.Aligns;
local directions = { { key = 'down', label = 'Down' }, { key = 'up', label = 'Up' } };

-- What the player was under last frame, by status: how many of each (some can be on twice)
local last = {};
local counts = {};
local ready = false;     -- whether there is a player, out of the way between areas
local settleUntil = nil; -- until when what is read is taken as it is

-- The lines: each { id, gained, words, start }, start when it leaves the top (later than now while
-- it waits for the line before it to move out of the way), oldest first (winxi.scroll's streams). A
-- line that is not a status's has kind (one of kindColors) and amount, and name for those that have one.
-- A reward line (kind 'reward') has exp, limit and gil, those it has of them (RewardWords). A burst line
-- (burst true) has ids, the statuses of one group changed at once; its icons are drawn in a row (DrawRow),
-- and its words are how many more there are than the row shows ("3 More"), or none. Each stream keeps a
-- clock of its own (scroll.Tick), which runs faster while many lines wait: what is compared with a
-- line's start is that clock (Clock), not the real one.
local statusStream = scroll.Stream(MOST_LINES);
local dropStream = scroll.Stream(MOST_LINES);

-- While organizing (wxi's Organize) the boxes show these instead, held still down the box (their start
-- set each frame): made once, never queued, so nothing of them is kept, logged or played
local sampleStatus = { nextStart = 0, lines = {
    { id = 33, gained = true, words = 'Haste' },
    { id = 4, gained = true, words = 'Paralysis' },
    { id = 40, gained = false, words = 'Protect' },
    { kind = 'reward', id = 0, gained = true, exp = 360, gil = 1200 },
} };
-- with Item Box on, the gains are in the item box's sample instead
local sampleStatusOnly = { nextStart = 0, lines = { sampleStatus.lines[1], sampleStatus.lines[2], sampleStatus.lines[3] } };
local sampleDrops = { nextStart = 0, lines = {
    { kind = 'item', id = 4096, amount = 2, gained = true, drop = true, keyItem = false, picture = 4096, words = 'Fire Crystal x2' },
    { kind = 'key', id = 1, amount = 1, gained = true, drop = true, keyItem = true, picture = 1044, words = 'Key Item' },
    { kind = 'pool', id = 4096, amount = 1, gained = true, drop = true, keyItem = false, picture = 4096, words = 'Pool: Fire Crystal' },
    { kind = 'reward', id = 0, gained = true, exp = 360, gil = 1200 },
} };
-- every stream whose lines are measured, to be measured again when the font changes
local everyStream = { statusStream, dropStream, sampleStatus, sampleDrops };

-- Names are written as titles (winxi.statuses' TitleCase): "weakness" as "Weakness", "letter to the
-- consuls" as "Letter to the Consuls"
local TitleCase = statuses.TitleCase;
local function Name(id)
    return statuses.TitleName(id) or ('Status %d'):format(id);
end

local app;

-- The height of the line's font, as last measured (DrawLines); until then a guess
local textHeight = 24;

-- How tall a line is: its icon or its words, the taller
local function LineHeight(options)
    return math.max(options.iconSize[1], textHeight);
end

-- How far a line moves, from the top of the box until its foot reaches the bottom
local function Travel(options)
    return scroll.Travel(options.height[1], LineHeight(options));
end

-- The seconds a line takes from the top to the bottom, at the speed set
local function Duration(options)
    return scroll.Duration(options.height[1], LineHeight(options), options.speed[1]);
end

-- A stream's clock: the time its lines are put in, moved and pruned by (scroll.Tick)
local function Clock(stream)
    return scroll.Now(stream, os.clock());
end

-- A line put in the box: it waits behind the one before it as long as that takes to move a line's
-- height, and the spacing, down the box
local function Enqueue(stream, line)
    local options = app.options;
    scroll.Enqueue(stream, line, Clock(stream), scroll.Spacing(LineHeight(options), options.spacing[1], options.speed[1]));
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

-- The kinds of line that are not a status's: the colour each is written in, the switch that shows it
-- (beside Show Received Items, which every item kind needs), and which of them a later one of the same
-- is added to
local kindColors = { item = 'dropColor', key = 'keyItemColor', pool = 'poolColor', reward = 'rewardColor',
    skill = 'skillColor', skillLevel = 'skillColor', level = 'skillColor' };
local kindSwitches = { pool = 'showPool', gil = 'showGil', exp = 'showExp', limit = 'showLimit', skill = 'showSkill',
    skillLevel = 'showSkill', level = 'showLevel' };
local stacking = { item = true, pool = true, skill = true };
-- Gil, experience and limit points share a reward line, its parts in rewardOrder, each with its unit
local rewardKinds = { gil = true, exp = true, limit = true };
local rewardOrder = { 'exp', 'limit', 'gil' };
local rewardUnits = { exp = ' EXP', limit = ' LP', gil = ' Gil' };

-- 12345 -> 12,345
local function Commas(n)
    local digits = tostring(math.floor(n));
    return (digits:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''));
end

-- A reward line's words: each part it has ("360 EXP", "120 LP", "1,200 Gil"), two spaces apart
local function RewardWords(line)
    local words = nil;
    for _, kind in ipairs(rewardOrder) do
        local amount = line[kind];
        if amount ~= nil then
            local part = Commas(amount) .. rewardUnits[kind];
            words = words and words .. '  ' .. part or part;
        end
    end
    return words or '';
end

-- The words of a line that is not a status's, from its kind, its name and its amount
local function KindWords(line)
    local kind, amount, name = line.kind, line.amount, line.name;
    if kind == 'reward' then
        return RewardWords(line);
    elseif kind == 'item' or kind == 'pool' then
        local words = amount > 1 and ('%s x%d'):format(name, amount) or name;
        return kind == 'pool' and 'Pool: ' .. words or words;
    elseif kind == 'key' then
        return name; -- the key beside it and its colour say what it is
    elseif kind == 'skill' then
        return ('%s %.1f'):format(name, amount / 10); -- the server counts a skill in tenths
    elseif kind == 'skillLevel' then
        return ('%s Level %d'):format(name, amount);
    end
    return ('Level %d'):format(amount);
end

-- Sends a line of a kind that is not a status's where items go: the item box with Item Box on, the
-- one box otherwise. One of a kind that stacks is added to a line of the same in that box, if there is
-- one still waiting or yet to begin fading. Gil, experience and limit points join the newest reward line
-- in that box still waiting or yet to begin fading: their part added to it, or summed with the part of
-- the same there; with none, they start one.
-- Key items have no pictures: each is shown with the one key, the game's picture of a coffer key (an
-- item, Ozt. Coffer Key)
local KEY_PICTURE = 1044;

local function Send(kind, id, amount, name)
    local options = app.options;
    local stream = (options.showDrops[1] and options.dropsSeparate[1]) and dropStream or statusStream;
    local reward = rewardKinds[kind];
    if stacking[kind] or reward then
        local lines, now, duration = stream.lines, Clock(stream), Duration(options);
        for index = #lines, 1, -1 do
            local line = lines[index];
            if (now - line.start) / duration < FADE_FROM then
                if reward and line.kind == 'reward' then
                    line[kind] = (line[kind] or 0) + amount;
                    line.words, line.width = KindWords(line), nil; -- measured again
                    return;
                elseif line.kind == kind and line.id == id then
                    line.amount = line.amount + amount;
                    line.words, line.width = KindWords(line), nil;
                    return;
                end
            end
        end
    end
    if reward then
        local line = { kind = 'reward', id = 0, gained = true };
        line[kind] = amount;
        line.words = KindWords(line);
        Enqueue(stream, line);
        return;
    end
    local item = kind == 'item' or kind == 'key' or kind == 'pool';
    local line = { kind = kind, id = id, amount = amount, name = name, gained = true,
        drop = item or nil, keyItem = kind == 'key', picture = (kind == 'item' or kind == 'pool') and id or (kind == 'key' and KEY_PICTURE or nil) };
    line.words = KindWords(line);
    Enqueue(stream, line);
end

sampleStatus.lines[4].words = KindWords(sampleStatus.lines[4]);
sampleDrops.lines[4].words = KindWords(sampleDrops.lines[4]);

-- The treasure pool's places whose pool line was shown, by place, each with its item (OnTreasure); and
-- the items the player has won from such a place (OnTrophySolution), by item: how many of each are not
-- to show as received, and until when (WON_FOR after the win). Leaving the area forgets them.
local poolShown, wonCount, wonUntil = {}, {}, {};
local function ForgetPool()
    for key in pairs(poolShown) do poolShown[key] = nil; end
    for key in pairs(wonCount) do wonCount[key] = nil; end
    for key in pairs(wonUntil) do wonUntil[key] = nil; end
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
    -- won from the pool, its pool line shown: not shown again (a key item never is)
    local owed = not keyItem and wonCount[id] or nil;
    if owed ~= nil then
        if os.clock() > wonUntil[id] then
            wonCount[id], wonUntil[id] = nil, nil;
        else
            local skipped = math.min(owed, quantity);
            owed, quantity = owed - skipped, quantity - skipped;
            if owed > 0 then wonCount[id] = owed; else wonCount[id], wonUntil[id] = nil, nil; end
            if quantity <= 0 then return; end
        end
    end
    local name = ItemName(id, keyItem);
    if Ignored(name, false) then return; end
    Send(keyItem and 'key' or 'item', id, quantity, name);
end

-- An item come into the treasure pool; true if its line was sent
local function AddPool(id, quantity)
    local options = app.options;
    if not options.showDrops[1] or not options.showPool[1] then return false; end
    local name = ItemName(id, false);
    if Ignored(name, false) then return false; end
    Send('pool', id, quantity, name);
    return true;
end

-- Gil, experience, limit points, a skill up or a level up of the player's. With Skill Levels Only, a
-- skill's tenths make no line, only its new levels.
local function AddGain(kind, id, amount, name)
    local options = app.options;
    if not options[kindSwitches[kind]][1] or amount <= 0 then return; end
    if kind == 'skill' and options.skillLevelOnly[1] then return; end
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

-- A status's name, if a line is wanted for it gained (or lost): nil if that is switched off or it is ignored
local function Wanted(id, gained)
    local options = app.options;
    if (gained and not options.showGained[1]) or (not gained and not options.showLost[1]) then
        return nil;
    end
    local name = Name(id);
    if Ignored(name, true) then return nil; end
    return name;
end

local function Add(id, gained)
    local name = Wanted(id, gained);
    if name == nil then return; end
    Enqueue(statusStream, { id = id, gained = gained, words = name });
end

-- A burst: the statuses of one group (lost; buffs gained; enfeebles gained) changed in one reading, each
-- one wanted. BURST_FROM or more are one line of their icons (its words made as it is drawn: RowWidth);
-- fewer are a line each. The group is emptied, to be filled again.
local function SendGroup(group, gained)
    local count = #group;
    if count >= BURST_FROM then
        local ids = {};
        for index = 1, count do ids[index] = group[index]; end
        Enqueue(statusStream, { burst = true, id = ids[1], ids = ids, gained = gained, words = '' });
    else
        for index = 1, count do Add(group[index], gained); end
    end
    for index = count, 1, -1 do group[index] = nil; end
end
local burstLost, burstBuffs, burstEnfeebles = {}, {}, {};

-- Statuses gained (or lost) together, as Track sends them: the ones wanted, in their groups
local function Changed(id, times, gained)
    if times <= 0 or Wanted(id, gained) == nil then return; end
    local group = not gained and burstLost or (enfeebles[id] and burstEnfeebles or burstBuffs);
    for _ = 1, times do group[#group + 1] = id; end
end
local function SendChanged()
    SendGroup(burstLost, false);
    SendGroup(burstBuffs, true);
    SendGroup(burstEnfeebles, true);
end

-- /sct testburst: ten buffs gained at once (eight icons and "2 More"), then four of them lost
local burstSample = { 33, 40, 41, 42, 43, 39, 37, 36, 34, 116 };
local function TestBurst()
    for _, id in ipairs(burstSample) do Changed(id, 1, true); end
    SendChanged();
    for index = 1, 4 do Changed(burstSample[index], 1, false); end
    SendChanged();
end

-- The server's skills, by its number for each (as its weapons, spells and augments number them)
local skillNames = { [1] = 'Hand-to-Hand', [2] = 'Dagger', [3] = 'Sword', [4] = 'Great Sword', [5] = 'Axe',
    [6] = 'Great Axe', [7] = 'Scythe', [8] = 'Polearm', [9] = 'Katana', [10] = 'Great Katana', [11] = 'Club',
    [12] = 'Staff', [22] = 'Automaton Melee', [23] = 'Automaton Ranged', [24] = 'Automaton Magic', [25] = 'Archery', [26] = 'Marksmanship', [27] = 'Throwing', [28] = 'Guard', [29] = 'Evasion',
    [30] = 'Shield', [31] = 'Parrying', [32] = 'Divine Magic', [33] = 'Healing Magic', [34] = 'Enhancing Magic',
    [35] = 'Enfeebling Magic', [36] = 'Elemental Magic', [37] = 'Dark Magic', [38] = 'Summoning Magic',
    [39] = 'Ninjutsu', [40] = 'Singing', [41] = 'String Instrument', [42] = 'Wind Instrument', [43] = 'Blue Magic',
    [44] = 'Geomancy', [45] = 'Handbell', [48] = 'Fishing', [49] = 'Woodworking', [50] = 'Smithing',
    [51] = 'Goldsmithing', [52] = 'Clothcraft', [53] = 'Leathercraft', [54] = 'Bonecraft', [55] = 'Alchemy',
    [56] = 'Cooking', [57] = 'Synergy' };
local function SkillName(id)
    return skillNames[id] or ('Skill %d'):format(id);
end

-- A sample of each gain, to see where they go and their colours (with Skill Levels Only, a skill's level)
local function TestGains()
    AddGain('gil', 0, 1200);
    AddGain('exp', 0, 360);
    AddGain('limit', 0, 120);
    if app.options.skillLevelOnly[1] then
        AddGain('skillLevel', 3, 120, SkillName(3));
    else
        AddGain('skill', 3, 3, SkillName(3));
    end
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

-- The player's pet's server id, or 0 with none: an automaton's skills are its own (Automaton Melee, Ranged and
-- Magic), and the server tells its master alone of them rising, the message about the automaton
-- (puppetutils.cpp, TrySkillUP)
local function PetId()
    local ok, id = pcall(function()
        local memory = AshitaCore:GetMemoryManager();
        local me = memory:GetParty():GetMemberTargetIndex(0);
        if me == nil or me <= 0 then return 0; end
        local entities = memory:GetEntity();
        local pet = entities:GetPetTargetIndex(me);
        if pet == nil or pet <= 0 then return 0; end
        return entities:GetServerId(pet);
    end);
    return ok and type(id) == 'number' and id or 0;
end

local function OnBattleMessage(raw)
    local message = Bits(raw, 0x18 * 8, 15);
    if message ~= MESSAGE_GIL and message ~= MESSAGE_SKILL_RISES and message ~= MESSAGE_SKILL_LEVEL then return; end
    local own = OwnId();
    if own == 0 then return; end
    local about = Bits(raw, 0x08 * 8, 32);
    if about ~= own then
        -- a skill of the player's pet rising is the player's gain too; anyone else's is not
        if message == MESSAGE_GIL or about == 0 or about ~= PetId() then return; end
    end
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

-- The pool's place is at 0x14; whether that place's line was shown is kept (poolShown).
local function OnTreasure(raw)
    if Bits(raw, 0x15 * 8, 8) ~= 0 then return; end
    local place = Bits(raw, 0x14 * 8, 8);
    poolShown[place] = nil;
    local id = Bits(raw, 0x10 * 8, 16);
    if id == 0 or id == 0xFFFF or Bits(raw, 0x0C * 8, 16) ~= 0 or Alone() then return; end
    if AddPool(id, math.max(1, Bits(raw, 0x04 * 8, 8))) then poolShown[place] = id; end
end

-- 0x0D3, a pool item lotted on, passed or given out (src/map/packets/s2c/0x0d3_trophy_solution.h, sent
-- by treasure_pool.cpp): the one it went to at 0x04, the place at 0x14, and at 0x15 what became of it:
-- 1 won (treasureWon, once the item is in the winner's Inventory), 2 not given (no room, or lost), 0 a
-- lot or a pass. Won by the player from a place whose pool line was shown: the item, as it reaches the
-- Inventory, makes no received line.
local function OnTrophySolution(raw)
    local judged = Bits(raw, 0x15 * 8, 8);
    if judged == 0 then return; end
    local place = Bits(raw, 0x14 * 8, 8);
    local id = poolShown[place];
    poolShown[place] = nil;
    if id == nil or judged ~= 1 then return; end
    local own = OwnId();
    if own == 0 or Bits(raw, 0x04 * 8, 32) ~= own then return; end
    wonCount[id], wonUntil[id] = (wonCount[id] or 0) + 1, os.clock() + WON_FOR;
end

local gainReaders = { [0x029] = OnBattleMessage, [0x02D] = OnSecondMessage, [0x0D2] = OnTreasure, [0x0D3] = OnTrophySolution };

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
-- change, or one for each group of BURST_FROM or more (SendGroup). The statuses are read READ_EVERY seconds apart, not each frame: a line is no later for it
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
        for id, count in pairs(last) do Changed(id, count - (counts[id] or 0), false); end
        for id, count in pairs(counts) do Changed(id, count - (last[id] or 0), true); end
        SendChanged();
    end
    for id in pairs(last) do last[id] = nil; end
    for id, count in pairs(counts) do last[id] = count; end
end

-- Drawing

local cornerA, cornerB = { 0, 0 }, { 0, 0 };
local uvA, uvB = { 0, 0 }, { 1, 1 };
local tint = { 1, 1, 1, 1 };
local shade = { 0, 0, 0, 0 };
local signWidths, measuredFont, measuredSize = {}, nil, nil;
local itemSheet, itemFramed;

-- (a status's by whether it was gained, and whether it is harmful)
local function Color(line, options)
    if line.kind ~= nil then return options[kindColors[line.kind]]; end
    if not line.gained then return options.lostColor; end
    return enfeebles[line.id] and options.enfeebleColor or options.buffColor;
end

-- What the line being drawn is drawn with: set by DrawLines
local list, edge, dark, alpha;
local iconHandle, iconOwn, iconUV, iconWidth, iconHeight;

-- The line's icon with its top left corner at left, top
local function DrawImage(left, top)
    if iconHandle == nil then return; end
    cornerA[1], cornerA[2], cornerB[1], cornerB[2] = left, top, left + iconWidth, top + iconHeight;
    if iconUV ~= nil then
        uvA[1], uvA[2], uvB[1], uvB[2] = iconUV[1], iconUV[2], iconUV[3], iconUV[4];
    elseif iconOwn then
        uvA[1], uvA[2], uvB[1], uvB[2] = icons.OwnLeft, 0, icons.OwnRight, 1;
    else
        uvA[1], uvA[2], uvB[1], uvB[2] = 0, 0, 1, 1;
    end
    tint[1], tint[2], tint[3], tint[4] = 1, 1, 1, alpha;
    list:AddImage(iconHandle, cornerA, cornerB, uvA, uvB, imgui.GetColorU32(tint));
end

-- The colour given, faded with the line, as imgui takes it
local function Packed(color)
    tint[1], tint[2], tint[3], tint[4] = color[1], color[2], color[3], color[4] * alpha;
    return imgui.GetColorU32(tint);
end

-- How wide a status's icon is, Icon Size tall: the custom set's (own) are wider
local function IconWidth(own)
    return own and math.floor(iconHeight * icons.OwnAspect + 0.5) or iconHeight;
end

-- The burst line being drawn (nil for any other), and whose icons it shows: set by RowWidth
local row = { line = nil, useOwn = false };

-- A burst line's row: the icons of its first BURST_MOST statuses that have one, ROW_GAP apart. Its width;
-- the line's words are how many of its statuses the row leaves out ("3 More", after the sign), made
-- again (and measured) only as that changes.
local function RowWidth(line, useOwn)
    row.line, row.useOwn = line, useOwn;
    local ids, width, shown = line.ids, 0, 0;
    for index = 1, #ids do
        if shown >= BURST_MOST then break; end
        local handle, own = icons.Get(ids[index], useOwn);
        if handle ~= nil then
            width = width + (shown > 0 and ROW_GAP or 0) + IconWidth(own);
            shown = shown + 1;
        end
    end
    local extra = #ids - shown;
    if extra ~= line.extra then
        line.extra, line.width = extra, nil;
        line.words = extra > 0 and ('%d More'):format(extra) or '';
    end
    return width;
end

-- The row drawn from left, its icons' tops at top
local function DrawRow(left, top)
    local line, whole = row.line, iconWidth;
    local ids, shown = line.ids, 0;
    for index = 1, #ids do
        if shown >= BURST_MOST then break; end
        local handle, own = icons.Get(ids[index], row.useOwn);
        if handle ~= nil then
            if shown > 0 then left = left + ROW_GAP; end
            iconHandle, iconOwn, iconWidth = handle, own, IconWidth(own);
            DrawImage(left, top);
            left = left + iconWidth;
            shown = shown + 1;
        end
    end
    iconHandle, iconOwn, iconWidth = nil, nil, whole;
end

-- The line's icon, or a burst line's row of them
local function DrawIcon(left, top)
    if row.line ~= nil then
        DrawRow(left, top);
    else
        DrawImage(left, top);
    end
end

-- The lines in the box (winxi.scroll's draw, inside its window with the line's font pushed): where each
-- is and how solid is winxi.scroll's. Each is "[icon] + Name" in its colour, its left end where
-- scroll.Left puts it for its whole width. A line's width is measured once, and again only once its
-- words or the font change (width set to nil).
local function DrawLines(box, x, y, now, lines)
    local options = box.options;
    list = imgui.GetWindowDrawList();
    local width, align = options.width[1], options.align;
    iconHeight = options.iconSize[1];
    edge = text.Edge(); -- the theme's Text Outline
    local useOwn = theme.Get().StatusIcons;

    local font, size = imgui.GetFont(), imgui.GetFontSize();
    if font ~= measuredFont or size ~= measuredSize then
        measuredFont, measuredSize = font, size;
        signWidths['+'], signWidths['-'] = imgui.CalcTextSize('+'), imgui.CalcTextSize('-');
        local _;
        _, textHeight = imgui.CalcTextSize('A');
        for _, source in ipairs(everyStream) do
            for _, line in ipairs(source.lines) do line.width = nil; end
        end
    end
    local lineHeight = LineHeight(options);
    box.lineHeight = lineHeight;
    scroll.Timing(box);

    local edgeColor = text.EdgeColor();
    local showDrops = options.showDrops[1];
    local lostFade = options.fadeLost[1] and math.max(0, math.min(100, options.lostOpacity[1])) / 100 or 1;
    for index = 1, #lines do
        local line = lines[index];
        -- Up: from the bottom of the box to the top, fading as it nears the top; on a whole pixel
        local top, faded;
        if not line.drop or showDrops then top, faded = scroll.At(box, line, now, y); end
        if top ~= nil then
            alpha = faded;
            -- Fade Lost: a lost status's whole line (words, icon and edge) less solid
            if lostFade < 1 and line.kind == nil and not line.gained then alpha = alpha * lostFade; end

            iconHandle, iconOwn, iconUV, row.line = nil, nil, nil, nil;
            if line.burst then
                -- a burst's row of icons stands for the icon (DrawIcon draws it)
                iconWidth = RowWidth(line, useOwn);
            else
                if line.kind == nil then
                    iconHandle, iconOwn = icons.Get(line.id, useOwn);
                elseif line.picture then
                    if not itemFramed then
                        itemSheet, itemFramed = itemicons.Frame(), true;
                    end
                    if itemSheet ~= nil then iconUV = itemicons.Place(line.picture); end
                    if iconUV ~= nil then iconHandle = itemSheet; end
                end
                iconWidth = iconHandle == nil and 0 or IconWidth(iconOwn);
            end
            if line.width == nil then line.width = imgui.CalcTextSize(line.words); end
            local sign = line.gained and '+' or '-';
            local iconRoom = iconWidth > 0 and iconWidth + iconGap or 0;
            -- after the sign, the name where there is one
            local nameRoom = line.words ~= '' and iconGap + line.width or 0;

            local packed = Packed(Color(line, options));
            shade[1], shade[2], shade[3], shade[4] = edgeColor[1], edgeColor[2], edgeColor[3], edgeColor[4] * alpha;
            dark = imgui.GetColorU32(shade);
            local left = scroll.Left(align, x, width, iconRoom + signWidths[sign] + nameRoom);
            local textTop = top + (lineHeight - textHeight) / 2;
            DrawIcon(left, top + (lineHeight - iconHeight) / 2);
            left = left + iconRoom;
            text.Packed(list, left, textTop, packed, sign, edge, dark);
            if nameRoom > 0 then
                text.Packed(list, left + signWidths[sign] + iconGap, textTop, packed, line.words, edge, dark);
            end
        end
    end
end

local place = true; -- the windows are put where the settings say, next frame

-- Settings

local speedSpec = { format = '%d px/s' };
local lockSpec = { description = 'Keeps the box where it is, and lets clicks through it.' };
local dropsLockSpec = { label = 'Lock Item Box', description = 'Keeps the item box where it is, and lets clicks through it.' };
local dropsDependent = {};
local skillDependent = {};
local percentSpec = { format = '%d%%' };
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

-- The sample lines of the one Test row: a status gained, a harmful one and a status lost, then items and gains
local function TestAll()
    Add(33, true); Add(4, true); Add(33, false);
    TestDrop();
    TestGains();
end

-- The window's tabs: Settings (what shows), Look (Box, Text, Colors), Ignore Lists, then the shell's
-- Visibility. A colour's row shows only while what it colours is switched on.
local function DrawSettings(options)
    dropsDependent.parent = options.showDrops;
    dropsLockSpec.parent = options.showDrops;
    skillDependent.parent = options.showSkill;

    if widgets.Header('General', true) then
        widgets.Check('Visible', 'Shows the scrolling text.', options.isVisible, '##sct.visible');
        widgets.Lock(options.locked, '##sct.locked', lockSpec);
        if widgets.Action('Test', 'Sends sample statuses, items and gains down the box.', 'Test##sct.test') then TestAll(); end
    end

    if widgets.Header('Statuses') then
        widgets.Check('Show Gained', 'Shows a line as you gain a status.', options.showGained, '##sct.showGained');
        widgets.Check('Show Lost', 'Shows a line as you lose one.', options.showLost, '##sct.showLost');
        widgets.Slider('Lost Opacity', 'How solid the line of a status lost is; at 100% it is as solid as the others.', options.lostOpacity, 10, 100, '##sct.lostOpacity', percentSpec);
    end

    if widgets.Header('Items') then
        widgets.Check('Show Received Items', 'Shows a line with its picture when you get an item or key item.', options.showDrops, '##sct.showDrops');
        widgets.Check('Show Treasure Pool', 'Shows a line with its picture when an item enters the treasure pool you share with your party.', options.showPool, '##sct.showPool', dropsDependent);
        if widgets.Check('Item Box', 'Items get their own box instead of scrolling with the statuses.', options.dropsSeparate, '##sct.dropsSeparate', dropsDependent) then place = true; end
        if options.dropsSeparate[1] then
            widgets.Lock(options.dropsLocked, '##sct.dropsLocked', dropsLockSpec);
        end
    end

    if widgets.Header('Gains') then
        widgets.Check('Gil', 'Shows the gil an enemy or a training regime gives you, on one line with the experience and limit points.', options.showGil, '##sct.showGil');
        widgets.Check('Experience', 'Shows the experience points you gain, on one line with the limit points and gil.', options.showExp, '##sct.showExp');
        widgets.Check('Limit Points', 'Shows the limit points you gain, on one line with the experience and gil.', options.showLimit, '##sct.showLimit');
        widgets.Check('Skill Ups', 'Shows a line as one of your skills rises, and as it reaches a new level.', options.showSkill, '##sct.showSkill');
        widgets.Check('Skill Levels Only', 'Shows a skill only as it reaches a new level.', options.skillLevelOnly, '##sct.skillLevelOnly', skillDependent);
        widgets.Check('Level Ups', 'Shows a line as you reach a new level.', options.showLevel, '##sct.showLevel');
    end
end

local function DrawLook(options)
    if widgets.Header('Box', true) then
        local chosen = widgets.Dropdown('Box Style', 'Text Only is the lines alone. Full Background puts a window behind them while they move.', boxStyles, options.boxStyle, '##sct.boxStyle');
        if chosen ~= nil then options.boxStyle = chosen; end
        widgets.Slider('Box Width', 'How wide the box is.', options.width, 80, 800, '##sct.width', widgets.Pixels);
        widgets.Slider('Box Height', 'How tall the box is.', options.height, 60, 1000, '##sct.height', widgets.Pixels);
        chosen = widgets.Dropdown('Align', 'Where the lines sit across the box.', aligns, options.align, '##sct.align');
        if chosen ~= nil then options.align = chosen; end
        chosen = widgets.Dropdown('Scroll Direction', 'Down starts each line at the top of the box and moves it down; Up starts it at the bottom and moves it up.', directions, options.scrollDirection, '##sct.scrollDirection');
        if chosen ~= nil then options.scrollDirection = chosen; end
        widgets.Slider('Scroll Speed', 'How fast a line moves along the box.', options.speed, 10, 600, '##sct.speed', speedSpec);
    end

    if widgets.Header('Text') then
        widgets.FontFile(options, 'fontFile', '##sct.fontFile');
        widgets.FontSize(options, 'fontSize', '##sct.fontSize');
        widgets.Slider('Icon Size', 'How tall the icons are.', options.iconSize, 12, 64, '##sct.iconSize', widgets.Pixels);
    end

    if widgets.Header('Colors') then
        widgets.Color('Buff Color', 'The colour of a helpful status gained.', options.buffColor, '##sct.buffColor');
        widgets.Color('Enfeeble Color', 'The colour of a harmful status gained.', options.enfeebleColor, '##sct.enfeebleColor');
        widgets.Color('Lost Color', 'The colour of a status lost.', options.lostColor, '##sct.lostColor');
        if options.showDrops[1] then
            widgets.Color('Item Color', 'The colour items are written in.', options.dropColor, '##sct.dropColor');
            widgets.Color('Key Item Color', 'The colour key items are written in.', options.keyItemColor, '##sct.keyItemColor');
            if options.showPool[1] then
                widgets.Color('Pool Color', 'The colour items in the treasure pool are written in.', options.poolColor, '##sct.poolColor');
            end
        end
        if options.showGil[1] or options.showExp[1] or options.showLimit[1] then
            widgets.Color('Reward Color', 'The colour of the line of gil, experience and limit points.', options.rewardColor, '##sct.rewardColor');
        end
        if options.showSkill[1] or options.showLevel[1] then
            widgets.Color('Skill And Level Color', 'The colour skill ups and level ups are written in.', options.skillColor, '##sct.skillColor');
        end
    end
end

local function DrawIgnoreLists(options)
    if widgets.Header('Ignore Lists', true) then
        IgnoreRows('Ignore Statuses', 'A status named here never makes a line, gained or lost.', options.ignoreStatuses, ignoreFields.status);
        IgnoreRows('Ignore Items', 'An item or key item named here never makes a line, received or in the treasure pool.', options.ignoreItems, ignoreFields.item);
    end
end

app = shell.New({
    defaults = defaults,
    window = windowName,
    configTitle = 'SCT Settings',
    command = '/sct',
    help = '/sct opens or closes the settings; /sct show and /sct hide show or hide the text; /sct test sends status lines; /sct testdrop sends a sample item, key item and pool item; /sct testgains sends sample gains; /sct testburst sends a burst of statuses gained and one lost; /sct ignore <name> and /sct unignore <name> put a status or item on the ignore lists and take it off.',
    bareOpensConfig = true,
    hideAppearance = true, -- no Winxi Theme tab: the theme is set in wxi
    drawSettings = DrawSettings,
    tabs = { { label = 'Look', draw = DrawLook }, { label = 'Ignore Lists', draw = DrawIgnoreLists } },
    commands = {
        show = function(options) options.isVisible[1] = true; end,
        hide = function(options) options.isVisible[1] = false; end,
        test = function() Add(33, true); Add(4, true); Add(33, false); end,
        testdrop = TestDrop,
        testgains = TestGains,
        testburst = TestBurst,
        ignore = function(options, args) IgnoreCommand(options, args, true); end,
        unignore = function(options, args) IgnoreCommand(options, args, false); end,
    },
    onSettings = function(options)
        place = true;
        ignoredOf = nil;
        if type(options.ignoreStatuses) ~= 'table' then options.ignoreStatuses = T{ }; end
        if type(options.ignoreItems) ~= 'table' then options.ignoreItems = T{ }; end
        -- Reward Color, before which gil, experience and limit points had a colour each: once, Experience
        -- Color as it was saved (the colour a kill's line was mostly in), where there is one
        if not options.rewardFromExp then
            options.rewardFromExp = true;
            local from = options.expColor;
            if type(from) == 'table' and #from >= 4 then
                options.rewardColor = T{ from[1], from[2], from[3], from[4] };
            end
        end
        -- Fade Lost, before Lost Opacity said it alone: off is 100%
        if type(options.fadeLost) == 'table' and options.fadeLost[1] == false then
            options.fadeLost[1], options.lostOpacity[1] = true, 100;
        end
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
        if id == 0x00A or id == 0x00B then ForgetPool(); end -- leaving the area, or coming into one
        acquisitions:Packet(id, e.data);
    end
end);

ashita.events.register('packet_out', 'sct_item_moves', function(e)
    if e.blocked then return; end
    acquisitions:Outgoing(e.id, e.data, AshitaCore:GetMemoryManager());
end);

-- The two boxes (winxi.scroll's), made once: the item box has the main box's settings, but for its own
-- place and lock
local dropsName = windowName .. '.drops';
local statusBox, dropBox = scroll.Box(windowName, DrawLines), scroll.Box(dropsName, DrawLines);
statusBox.round, dropBox.round = true, true;

local function Draw(box, options, now, lines, pos, locked)
    box.options = options;
    box.width, box.height, box.speed = options.width[1], options.height[1], options.speed[1];
    box.pos, box.locked = pos, locked[1];
    box.background = options.boxStyle == 'background'; -- (the edge always shows while unlocked: scroll.Box's outline)
    box.shown, box.fade, box.config, box.place = options.isVisible[1], options.fadeInOut[1], app.showConfig[1], place;
    box.up, box.fadeIn = options.scrollDirection == 'up', options.fadeIn[1] and FADE_IN or false;
    box.fontFile, box.textSize = options.fontFile, options.fontSize[1];
    scroll.Draw(box, lines, now);
end

organize.SetLabels({ [windowName] = 'Scrolling Text', [dropsName] = 'Items' });

ashita.events.register('d3d_present', 'sct_present', function()
    local now = os.clock();
    -- each stream's clock moved on, faster while many of its lines wait (winxi.scroll's Tick)
    local statusNow, dropNow = scroll.Tick(statusStream, now), scroll.Tick(dropStream, now);
    Track(now);
    -- Initial bag/key-item snapshots and zone refreshes are baselines, not gains.
    if not ready or settleUntil ~= nil then
        acquisitions:Reset();
    else
        acquisitions:Update(AshitaCore:GetMemoryManager());
    end
    local options = app.options;
    local duration = Duration(options);
    scroll.Prune(statusStream, statusNow, duration);
    scroll.Prune(dropStream, dropNow, duration);
    if not app:BeginFrame() then return; end
    itemFramed = false;
    if organize.IsActive() then
        -- the sample lines, in each box there is: the item box only with Item Box on, and the gains in it then
        local separate = options.showDrops[1] and options.dropsSeparate[1];
        local statusSample = separate and sampleStatusOnly.lines or sampleStatus.lines;
        scroll.Hold(statusSample, statusNow, duration);
        Draw(statusBox, options, statusNow, statusSample, options.pos, options.locked);
        if separate then
            scroll.Hold(sampleDrops.lines, dropNow, duration);
            Draw(dropBox, options, dropNow, sampleDrops.lines, options.dropsPos, options.dropsLocked);
        end
    else
        Draw(statusBox, options, statusNow, statusStream.lines, options.pos, options.locked);
        if options.showDrops[1] and (options.dropsSeparate[1] or #dropStream.lines > 0) then
            Draw(dropBox, options, dropNow, dropStream.lines, options.dropsPos, options.dropsLocked);
        end
    end
    place = false;
end);
