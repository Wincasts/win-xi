-- Marks: a number 1 to 8 a party's leader puts on a target, shown on that name for everyone in the
-- party or alliance who runs winplates. The marks travel as one line of party chat, a readable half
-- for those without winplates and a machine half after it:
--
--   Mark 1: Goblin Smithy {wp1 1=0102B00F}
--   Marks: 1 Goblin Smithy, 2 Goblin Tinkerer {wp1 1=0102B00F 2=0102B011}
--   Mark 3 cleared {wp1 3=0}            Marks cleared {wp1 clear}
--
-- wp1 is the tag and its format's version; each pair is a mark and the server id it sits on (8 hex
-- digits, or 0 for none). Every pair is absolute: a mark sits on one entity, an entity holds one mark,
-- and the newest line wins. A line with another version, or a body that is not all good, is ignored.
--
--   marks.Defaults(defaults)        its settings' defaults put into winplates' defaults
--   marks.Settle(options)           each setting made good, every mark dropped
--   marks.DrawSettings(options, save)  the Marks section of the Behaviour tab
--   marks.HandlePacket(e, options, now)  party chat (0x017) read for a line of marks
--   marks.Frame(options, now)       from winplates' present handler: a batch sent, the marks kept right
--   marks.Command(options, args, say, now)  /winplates mark [1-8|clear|send]
--   marks.Begin(options)            once a frame, before the names: whether digits are wanted
--   marks.Of(index, serverId)       the mark's digit on this name, or nil; makes nothing
--   marks.Color(digit)              the colour a mark is drawn in
--   marks.Parse(text)               a line's marks: clear, then count pairs in marks.Parsed; nil if none
--   marks.Apply(clear, pairs, count, now)  a line's marks made so, by the sender and every reader alike
--   marks.Lines(list, count)        the chat lines that say these marks
--   marks.Reset()                   every mark and the batch dropped
local bit = require('bit');
local controls = require('controls');
local info = require('target_info');
local marks = {
    Gap = 3,              -- screen pixels at the name's largest between a mark before the line and the rest
    Size = nil,           -- the digit's square, a share of the name's height, while marks are drawn; else nil
    Parsed = {},          -- marks.Parse's pairs: mark, id, mark, id...
    Limit = 100,          -- bytes of a chat line's text (the server keeps 127, packets/c2s/0x0b5_chat_std.h)
};

local TAG_VERSION = '1';
local MARKS = 8;
local LASTS = 600;        -- seconds a mark is kept: a stale one cannot land on the respawn that reuses its id
local BATCH = 0.5;        -- seconds marks made together wait to go out as one line
local CHECK_EVERY = 0.25; -- seconds between looks at whether a marked one is dead or gone
local PARTY = 4;          -- 0x017's kind for party chat, which an alliance's is too (chat_message_type.h)
local DIGITS = { '1', '2', '3', '4', '5', '6', '7', '8' };
local COLORS = { ['1'] = 0xFFE53935, ['2'] = 0xFFFB8C00, ['3'] = 0xFFFDD835, ['4'] = 0xFF43A047,
    ['5'] = 0xFF00ACC1, ['6'] = 0xFF1E88E5, ['7'] = 0xFF8E24AA, ['8'] = 0xFFD81B60 };

local settings = {
    showMarks = function () return T{ true }; end,
    markSize  = function () return T{ 100 }; end,  -- the digit's square, a percentage of the name's height
};
local settled = { { 'showMarks', 'boolean' }, { 'markSize', 'number', 50, 150 } };

-- The marks, by number: the server id each sits on (0: none), its entity's index once found, the
-- name it was given here, and when it was set
local ids, indexes, names, setAt = {}, {}, {}, {};
for n = 1, MARKS do ids[n] = 0; end
-- by entity index, for the names: the digit and the server id it is for
local digitAt, idAt = {}, {};
local shown, wanted = true, false;
local pending, pendingAt, before = false, 0, {};
local nextCheck = 0;

function marks.Defaults(defaults)
    for key, make in pairs(settings) do defaults[key] = make(); end
    return defaults;
end

local function Unindex(n)
    local index = indexes[n];
    if (index ~= nil and digitAt[index] == DIGITS[n]) then digitAt[index], idAt[index] = nil, nil; end
    indexes[n] = nil;
end

local function Index(n, index)
    Unindex(n);
    indexes[n], digitAt[index], idAt[index] = index, DIGITS[n], ids[n];
end

local function Drop(n)
    Unindex(n);
    ids[n], names[n], setAt[n] = 0, nil, nil;
end

function marks.Reset()
    for n = 1, MARKS do Drop(n); end
    pending, nextCheck = false, 0;
end

function marks.Settle(options)
    for _, spec in ipairs(settled) do
        local key, kind = spec[1], spec[2];
        local value = options[key];
        if (type(value) ~= 'table' or type(value[1]) ~= kind or value[1] ~= value[1]) then
            options[key] = settings[key]();
        elseif (kind == 'number') then
            value[1] = math.max(spec[3], math.min(spec[4], math.floor(value[1])));
        end
    end
    marks.Reset();
end

local function Entities()
    local memory = AshitaCore:GetMemoryManager();
    return memory ~= nil and memory.GetEntity ~= nil and memory:GetEntity() or nil;
end

-- Whether this one is there and alive: the same id in its slot, and HP above 0
local function Alive(entities, index, id)
    return entities ~= nil and entities:GetServerId(index) == id and (entities:GetHPPercent(index) or 0) > 0;
end

-- Mark n put on id (0: taken off): an entity holds one mark, so another on the same id is taken off
local function Set(n, id, now, entities)
    if (id ~= 0) then
        for m = 1, MARKS do
            if (m ~= n and ids[m] == id) then Drop(m); end
        end
    end
    Drop(n);
    if (id == 0) then return; end
    ids[n], setAt[n] = id, now;
    local index = info.Resolve(id, now);
    if (index ~= nil and Alive(entities, index, id)) then Index(n, index); end
end

-- A line's marks made so: every mark taken off for clear, then each pair in order. The sender's own
-- marks come here too, as they are sent: its line does not come back to it.
function marks.Apply(clear, pairs, count, now)
    local entities = Entities();
    if (clear) then
        for n = 1, MARKS do Drop(n); end
    end
    for i = 1, count or 0 do
        Set(pairs[2 * i - 1], pairs[2 * i], now, entities);
    end
end

-- A line's marks: whether all are cleared, and how many pairs are in marks.Parsed; nil for a line
-- with no marks, another version of them, or a body that is not all good
function marks.Parse(text)
    if (type(text) ~= 'string') then return nil; end
    local version, body = text:match('{wp(%d+) ([^{}]*)}%s*$');
    if (version == nil) then return nil; end
    if (version ~= TAG_VERSION or select(2, text:gsub('{wp', '')) ~= 1) then return nil; end
    if (body == 'clear') then return true, 0; end
    local parsed, count, seen = marks.Parsed, 0, 0;
    for word in body:gmatch('%S+') do
        local mark, hex = word:match('^([1-8])=(%x+)$');
        if (mark == nil or (hex ~= '0' and #hex ~= 8) or count == MARKS) then return nil; end
        local n, id = tonumber(mark), tonumber(hex, 16);
        if (bit.band(seen, bit.lshift(1, n)) ~= 0) then return nil; end
        seen = bit.bor(seen, bit.lshift(1, n));
        for i = 1, count do
            if (id ~= 0 and parsed[2 * i] == id) then return nil; end
        end
        count = count + 1;
        parsed[2 * count - 1], parsed[2 * count] = n, id;
    end
    if (count == 0) then return nil; end
    return false, count;
end

-- The party: the player's own server id; whether an alliance is made (a second or third party has
-- members); how many others are in it; and the leaders' ids
local function Party()
    local memory = AshitaCore:GetMemoryManager();
    local party = memory ~= nil and memory.GetParty ~= nil and memory:GetParty() or nil;
    return party;
end

local function Read(party, method, ...)
    local read = party[method];
    local value = read ~= nil and read(party, ...) or 0;
    return type(value) == 'number' and value or 0;
end

local function Active(party, slot)
    if (party.GetMemberIsActive == nil) then return true; end
    local active = party:GetMemberIsActive(slot);
    return active == true or active == 1;
end

local function InAlliance(party)
    if (party.GetAlliancePartyMemberCount2 ~= nil or party.GetAlliancePartyMemberCount3 ~= nil) then
        return Read(party, 'GetAlliancePartyMemberCount2') > 0 or Read(party, 'GetAlliancePartyMemberCount3') > 0;
    end
    for slot = 6, 17 do
        if (Active(party, slot) and Read(party, 'GetMemberServerId', slot) ~= 0) then return true; end
    end
    return false;
end

local function Others(party)
    local count = 0;
    for slot = 1, 17 do
        if (Active(party, slot) and Read(party, 'GetMemberServerId', slot) ~= 0) then count = count + 1; end
    end
    return count;
end

local function Leads(party, id)
    return id ~= 0 and (id == Read(party, 'GetAllianceLeaderServerId') or id == Read(party, 'GetAlliancePartyLeaderServerId1')
        or id == Read(party, 'GetAlliancePartyLeaderServerId2') or id == Read(party, 'GetAlliancePartyLeaderServerId3'));
end

-- Whether a line from this name is believed: a member of the party or alliance, and in an alliance
-- the alliance's leader or a party's
function marks.Believed(sender)
    local party = Party();
    if (party == nil or party.GetMemberName == nil or type(sender) ~= 'string' or sender == '') then return false; end
    for slot = 1, 17 do
        if (Active(party, slot) and party:GetMemberName(slot) == sender) then
            local id = Read(party, 'GetMemberServerId', slot);
            if (id == 0) then return false; end
            return not InAlliance(party) or Leads(party, id);
        end
    end
    return false;
end

function marks.HandlePacket(e, options, now)
    if (e.id ~= 0x017) then return; end
    local data = e.data;
    if (type(data) ~= 'string' or #data < 0x18 or data:byte(0x04 + 1) ~= PARTY) then return; end
    -- who said it at 0x08 (15 bytes), what they said from 0x17 (GP_SERV_COMMAND_CHAT_STD)
    local sender = data:sub(0x08 + 1, 0x08 + 15):match('^[^%z]*');
    local text = data:sub(0x17 + 1):match('^[^%z]*');
    if (not text:find('{wp', 1, true)) then return; end
    local clear, count = marks.Parse(text);
    if (clear == nil or not marks.Believed(sender)) then return; end
    marks.Apply(clear, marks.Parsed, count, now);
end

-- The words for a mark on a line: its name, plain letters only, as the game writes it
local function Plain(name)
    if (type(name) ~= 'string') then return nil; end
    name = name:gsub('[^%w %-\'%.]', '');
    return name ~= '' and name or nil;
end

-- One line of marks, from list's pairs first to last, with the names or without
local function Line(list, first, last, named)
    local words, codes = {}, {};
    for i = first, last do
        local n, id = list[2 * i - 1], list[2 * i];
        local name = named and id ~= 0 and Plain(names[n]) or nil;
        if (id == 0) then
            words[#words + 1] = DIGITS[n] .. ' cleared';
        elseif (name ~= nil) then
            words[#words + 1] = (first == last and DIGITS[n] .. ': ' or DIGITS[n] .. ' ') .. name;
        else
            words[#words + 1] = DIGITS[n];
        end
        codes[#codes + 1] = id == 0 and DIGITS[n] .. '=0' or ('%s=%08X'):format(DIGITS[n], id);
    end
    local lead = first == last and 'Mark ' or 'Marks: ';
    return lead .. table.concat(words, ', ') .. ' {wp' .. TAG_VERSION .. ' ' .. table.concat(codes, ' ') .. '}';
end

-- The chat lines that say these marks (list: mark, id, mark, id...): one line with the names; one
-- without them where the names make it too long; and split in two, and again, where even that is
local function Split(list, first, last, into)
    local line = Line(list, first, last, true);
    if (#line > marks.Limit) then line = Line(list, first, last, false); end
    if (#line > marks.Limit and last > first) then
        local middle = math.floor((first + last) / 2);
        Split(list, first, middle, into);
        Split(list, middle + 1, last, into);
        return into;
    end
    into[#into + 1] = line;
    return into;
end

function marks.Lines(list, count)
    if (count == nil) then return { 'Marks cleared {wp' .. TAG_VERSION .. ' clear}' }; end
    if (count == 0) then return {}; end
    return Split(list, 1, count, {});
end

local function Send(lines)
    local chat = AshitaCore:GetChatManager();
    for _, line in ipairs(lines) do chat:QueueCommand(1, '/p ' .. line); end
end

-- The batch sent: each mark that differs from what it was as the batch began, those taken off first.
-- What every reader then makes of it is what the sender has, whatever was made and unmade between.
local function Flush()
    pending = false;
    local list, count = {}, 0;
    -- a mark taken off because its entity took another goes without saying: that pair takes it off
    local moved = {};
    for n = 1, MARKS do
        for m = 1, MARKS do
            if (before[n] ~= 0 and m ~= n and ids[m] == before[n]) then moved[n] = true; end
        end
    end
    for pass = 1, 2 do
        for n = 1, MARKS do
            if (ids[n] ~= before[n] and (ids[n] == 0) == (pass == 1) and not (ids[n] == 0 and moved[n])) then
                count = count + 1;
                list[2 * count - 1], list[2 * count] = n, ids[n];
            end
        end
    end
    if (count > 0) then Send(marks.Lines(list, count)); end
end

function marks.Frame(options, now)
    if (pending and now >= pendingAt + BATCH) then Flush(); end
    if (now < nextCheck and now >= nextCheck - CHECK_EVERY) then return; end
    nextCheck = now + CHECK_EVERY;
    local entities = nil;
    for n = 1, MARKS do
        local id = ids[n];
        if (id ~= 0) then
            entities = entities or Entities();
            if (now - setAt[n] >= LASTS or now < setAt[n]) then
                Drop(n);
            elseif (indexes[n] ~= nil) then
                -- seen here: dropped as it dies. Out of sight (its slot empty, or another's) it is
                -- kept, as those still by it keep it, and looked for again until it lapses
                if (entities ~= nil) then
                    if (entities:GetServerId(indexes[n]) ~= id) then
                        Unindex(n);
                    elseif ((entities:GetHPPercent(indexes[n]) or 0) <= 0) then
                        Drop(n);
                    end
                end
            elseif (entities ~= nil) then
                local index = info.Resolve(id, now);
                if (index ~= nil) then
                    if (Alive(entities, index, id)) then Index(n, index); else Drop(n); end
                end
            end
        end
    end
end

-- Once a frame, before the names: whether digits are wanted (Show Marks on, and a mark seen since),
-- with marks.Size the digit's square
function marks.Begin(options)
    shown = options.showMarks == nil or options.showMarks[1] == true;
    if (not shown) then wanted = false; marks.Size = nil; return false; end
    if (not wanted) then
        for n = 1, MARKS do wanted = wanted or ids[n] ~= 0; end
    end
    marks.Size = wanted and (options.markSize ~= nil and options.markSize[1] or 100) / 100 or nil;
    return wanted;
end

function marks.Of(index, serverId)
    if (not shown) then return nil; end
    local digit = digitAt[index];
    if (digit ~= nil and idAt[index] == serverId) then return digit; end
    return nil;
end

function marks.Color(digit)
    return COLORS[digit] or 0xFFFFFFFF;
end

-- The game's target: with a sub target out, the second of its two
local function Target()
    local memory = AshitaCore:GetMemoryManager();
    local targets = memory ~= nil and memory.GetTarget ~= nil and memory:GetTarget() or nil;
    if (targets == nil) then return 0; end
    local slot = targets.GetIsSubTargetActive ~= nil and targets:GetIsSubTargetActive() == 1 and 1 or 0;
    return targets:GetTargetIndex(slot) or 0;
end

local USAGE = '/winplates mark puts the next free mark on your target, or takes off the one it has; /winplates mark 1 to 8 puts that one on; /winplates mark clear takes them all off; /winplates mark send says them again.';

function marks.Command(options, args, say, now)
    local what = args[3] and args[3]:lower() or nil;
    local number = what ~= nil and tonumber(what) or nil;
    if (what ~= nil and what ~= 'clear' and what ~= 'send' and not (number ~= nil and number >= 1 and number <= MARKS and number == math.floor(number))) then
        say(USAGE);
        return;
    end
    local party = Party();
    local alone = party == nil or Others(party) == 0;
    if (not alone and InAlliance(party) and not Leads(party, Read(party, 'GetMemberServerId', 0))) then
        say('In an alliance only the alliance\'s leader and the parties\' leaders can mark.');
        return;
    end
    if (what == 'send') then
        local list, count = {}, 0;
        for n = 1, MARKS do
            if (ids[n] ~= 0) then count = count + 1; list[2 * count - 1], list[2 * count] = n, ids[n]; end
        end
        if (count == 0) then say('Nothing is marked.'); return; end
        if (alone) then say('You are not in a party: the marks are yours alone.'); return; end
        Send(marks.Lines(list, count));
        return;
    end
    if (what == 'clear') then
        marks.Apply(true, nil, 0, now);
        pending = false;
        if (not alone) then Send(marks.Lines(nil, nil)); end
        return;
    end
    local index = Target();
    local entities = Entities();
    local id = index ~= 0 and entities ~= nil and entities:GetServerId(index) or 0;
    if (id == 0) then say('You have no target to mark.'); return; end
    if (number == nil) then
        -- the mark the target has taken off, or else the first that is free
        for n = 1, MARKS do
            if (ids[n] == id) then number, id = n, 0; break; end
        end
        if (number == nil) then
            for n = 1, MARKS do
                if (ids[n] == 0) then number = n; break; end
            end
        end
        if (number == nil) then say('All eight marks are in use: /winplates mark clear takes them off.'); return; end
    end
    if (not alone and not pending) then
        pending, pendingAt = true, now;
        for n = 1, MARKS do before[n] = ids[n]; end
    end
    local one = marks.Parsed;
    one[1], one[2] = number, id;
    marks.Apply(false, one, 1, now);
    if (id ~= 0) then
        names[number] = entities.GetName ~= nil and entities:GetName(index) or nil;
        if (indexes[number] == nil and ids[number] == id) then Index(number, index); end
    end
end

-- The Marks section of the Behaviour tab
local sizeSpec = {};
function marks.DrawSettings(options, save)
    if (controls.Section('Marks')) then
        local changed = false;
        if (controls.Checkbox('Show Marks', '##name.showMarks', options.showMarks,
                'Shows the number put on a target with /winplates mark, in front of its name.')) then changed = true; end
        sizeSpec.parent = options.showMarks;
        if (controls.Slider('Mark Size', '##name.markSize', options.markSize, 50, 150, '%d%%',
                'How tall the mark is, as a share of the name\'s height.', sizeSpec)) then changed = true; end
        if (changed and save ~= nil) then save(); end
    end
end

return marks;
