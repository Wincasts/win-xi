-- winxi.namecolours: the colour a name over a character's head is drawn in, by winplates' Colour
-- Overrides, for winplates and for any other addon that writes the same names (winparty's target windows
-- and Enemy List). One rule, here, used by both.
--
-- The rule (Resolve): an override colour for the state the name is in, or nil where the state's override is
-- off and the game default colour stands. Dead comes first (a corpse never keeps a live state's colour); a
-- monster's Notorious Monster and Placeholder next, before Call For Help and its claim; a player's Looking
-- For Party (by its icon) before Party, Alliance and Normal; an NPC Normal or Dead. Pick then puts the
-- override before the name format's own colour for [name], and the game default colour after both, as a
-- nameplate's name is drawn.
--
--     namecolours.States                    each kind of name's states: { key, label, starting colour }
--     namecolours.Key(category)             'playerNames', 'enemyNames' or 'npcNames' for a nameplates.Category
--     namecolours.HandlePacket(e)           every incoming packet: help called for (0x0E), the area (0x0A)
--     namecolours.CalledFor(serverId)       whether help was called for on that monster
--     namecolours.Valid(name, entities)     whether the entity at name.EntityIndex is still name.ServerId's
--     namecolours.InCombat(name, entities)  alive and engaged
--     namecolours.Prepare(choices, memory)  the frame's packed colours and party ids (one table, reused)
--     namecolours.Context(choices, memory)  the party's and alliance's server ids, where a claim override wants them
--     namecolours.Resolve(choices, name, entities, context, corpse, icons, hunt)
--                                           the override (0xAARRGGBB) or nil. name: { Category, EntityIndex,
--                                           ServerId }; icons: the name's icon bytes; hunt: 'notorious',
--                                           'placeholder' or nil
--     namecolours.Pick(override, dead, token, own)  the colour the name is drawn in
--     namecolours.Category(index, serverId, spawnFlags, memory)  a nameplates.Category worked out as namehook
--                                           works it out, for an entity with no namehook record
--     namecolours.HuntSets(tables, lots), IsNotorious(sets, name, index), IsPlaceholder(sets, index),
--     namecolours.LotSets(lots)             the area's notorious monsters and placeholders (winxi.mobs' tables)
--     namecolours.Hunt(name, index)         'notorious', 'placeholder' or nil, by the area this addon is in
--
-- Shared copy. winplates keeps the choices in its own settings, and edits them there; while it is loaded it
-- also writes the choices in effect to config\addons\winxi\namecolours.lua and raises
-- winxi_namecolours_changed, which every addon that follows them answers by loading the file again:
--
--     namecolours.Publish(choices, tokens, drawing, now)  winplates, every frame: written at once the first
--                                           time, then after a change has been still for QUIET seconds
--     namecolours.Follow()                  another addon: load the copy now and again on the event
--     namecolours.Followed(memory)          the copy's prepared colours for this frame, or nil where there is
--                                           nothing to follow (no file, winplates not loaded, or its names
--                                           drawn by the game)
--     namecolours.FollowedToken(key)        the copy's [name] format colour for that kind of name, or nil
--     namecolours.BeginFrame()              once a frame, before Followed or Category
--
-- winplates is known to be loaded by winxi.presence (a mutex Windows drops with the Lua state or the game):
-- a copy left by an earlier session, or by a winplates since unloaded, is not followed.
local bit = require('bit');

local namecolours = {};

namecolours.States = {
    playerNames = { { 'normal', 'Normal', 0xFFFFFF }, { 'party', 'Party', 0x80D0FF }, { 'alliance', 'Alliance', 0xB0E0FF }, { 'seeking', 'Looking For Party', 0xFFC060 }, { 'dead', 'Dead', 0x808080 } },
    enemyNames = { { 'unclaimed', 'Unclaimed', 0xFFFF40 }, { 'claimedParty', 'Claimed: You / Party / Alliance', 0xFF4040 }, { 'claimedOther', 'Claimed: Others', 0xC080FF }, { 'callForHelp', 'Call For Help', 0xFFA040 },
        { 'notorious', 'Notorious Monster', 0xFFC830 }, { 'placeholder', 'Placeholder', 0x40E0D0 }, { 'dead', 'Dead', 0x808080 } },
    npcNames = { { 'normal', 'Normal', 0x80FF80 }, { 'dead', 'Dead', 0x808080 } },
};
namecolours.Keys = { 'playerNames', 'enemyNames', 'npcNames' };

-- nameplates.Category's values (winxi.nameplates is not loaded for them: it is the plugin's reader)
local SELF, PARTY, ALLIANCE, PLAYER, MY_PET, PET, NPC, MONSTER = 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80;

function namecolours.Key(category)
    return category == MONSTER and 'enemyNames' or category == NPC and 'npcNames' or 'playerNames';
end

-- Monsters a call for help was made on, by server id: told by the entity update (0x0E), whose flags
-- at 0x21 have 0x20 while it stands, sent with its HP (mask 0x04)
local calledFor = {};
local CALL_FOR_HELP = 0x20;
local area = { zone = nil, subZone = nil, asked = false, sets = nil, loaded = false };
local function u32(data, at)
    local a, b, c, d = data:byte(at + 1, at + 4);
    return a + b * 256 + c * 65536 + d * 16777216;
end
function namecolours.HandlePacket(e)
    if e.id == 0x0A then
        calledFor = {}; -- another area
        local data = e.data;
        if type(data) == 'string' and #data >= 0xA0 then
            area.zone = data:byte(0x31) + data:byte(0x32) * 256;
            area.subZone = data:byte(0x9F) + data:byte(0xA0) * 256;
        else
            area.zone, area.subZone = nil, nil;
        end
        area.asked, area.sets, area.loaded = area.zone ~= nil, nil, false;
        return;
    end
    if e.id ~= 0x0E or e.data == nil or #e.data < 0x25 then return; end
    local id, mask = u32(e.data, 0x04), e.data:byte(0x0A + 1);
    if bit.band(mask, 0x20) ~= 0 then calledFor[id] = nil; return; end -- gone
    if bit.band(mask, 0x04) ~= 0 then
        calledFor[id] = bit.band(e.data:byte(0x21 + 1), CALL_FOR_HELP) ~= 0 or nil;
    end
end
function namecolours.CalledFor(serverId)
    return calledFor[serverId] == true;
end
function namecolours.Valid(name, entities)
    return name.ServerId ~= 0 and entities ~= nil and entities.GetServerId ~= nil
        and entities:GetServerId(name.EntityIndex) == name.ServerId;
end
local function hp(name, entities)
    if not namecolours.Valid(name, entities) or entities.GetHPPercent == nil then return nil; end
    local value = entities:GetHPPercent(name.EntityIndex);
    if type(value) == 'number' and value >= 0 and value <= 100 then return value; end
end
function namecolours.InCombat(name, entities)
    local value = hp(name, entities);
    return value ~= nil and value > 0 and entities.GetStatus ~= nil and entities:GetStatus(name.EntityIndex) == 1;
end

-- An override's colour, packed, or nil while it is off
local function picked(profile, state)
    local entry = profile and profile[state];
    if entry == nil or not entry.enabled[1] then return nil; end
    local c = entry.color;
    return 0xFF000000 + math.floor(c[1]*255+0.5)*65536 + math.floor(c[2]*255+0.5)*256 + math.floor(c[3]*255+0.5);
end

-- The server ids of the party and alliance, for whose claim a monster is under: one table, filled
-- again each time it is wanted, and good until then
local ids = {};
local function partyIds(enemy, memory, into)
    if enemy == nil or not (enemy.claimedParty or enemy.claimedOther) then return nil; end
    for id in pairs(into) do into[id] = nil; end
    local party = memory ~= nil and memory.GetParty ~= nil and memory:GetParty() or nil;
    if party ~= nil and party.GetMemberServerId ~= nil then
        for slot = 0, 17 do
            local active = party.GetMemberIsActive == nil or party:GetMemberIsActive(slot);
            if active == true or active == 1 then
                local id = party:GetMemberServerId(slot);
                if type(id) == 'number' and id > 0 and id <= 0xFFFFFFFF and id == math.floor(id) then into[id] = true; end
            end
        end
    end
    return next(into) ~= nil and into or nil;
end

-- choices: winplates' options.nameColours, or a table shaped as it is
local function Pack(profile, key, into)
    local active = false;
    for _, state in ipairs(namecolours.States[key]) do
        local value = picked(profile, state[1]);
        into[state[1]] = value;
        active = active or value ~= nil;
    end
    into.active = active;
    return into;
end
local enemyProbe = {};
function namecolours.Context(choices, memory)
    local profile = choices and choices.enemyNames;
    if profile == nil then return nil; end
    enemyProbe.claimedParty, enemyProbe.claimedOther = picked(profile, 'claimedParty'), picked(profile, 'claimedOther');
    return partyIds(enemyProbe, memory, ids);
end
-- Reused snapshots, rebuilt once per frame so in-place picker edits, enable switches and settings
-- swapped for another character's need no revision tracking. No per-name tables.
local prepared = { profiles = { playerNames = {}, enemyNames = {}, npcNames = {} } };
local direct = { playerNames = {}, enemyNames = {}, npcNames = {} };
function namecolours.Prepare(choices, memory)
    for _, key in ipairs(namecolours.Keys) do
        Pack(choices and choices[key], key, prepared.profiles[key]);
    end
    prepared.partyIds = partyIds(prepared.profiles.enemyNames, memory, ids);
    return prepared;
end

local function dead(key, name, entities, corpse)
    if corpse then return true; end
    if not namecolours.Valid(name, entities) then return false; end
    if key == 'npcNames' then -- an NPC's HP is always 100: its status says
        local status = entities.GetStatus ~= nil and entities:GetStatus(name.EntityIndex) or nil;
        return status == 2 or status == 3;
    end
    return hp(name, entities) == 0;
end
-- Whether a player's icons say they are looking for a party: the icon alone, or with its star
local SEEKING, SEEKING_STAR = 0x91, 0xAC;
local function seeking(icons)
    if icons == nil then return false; end
    for index = 1, #icons do
        if icons[index] == SEEKING or icons[index] == SEEKING_STAR then return true; end
    end
    return false;
end
-- context: Prepare's (good until the next Prepare), or the party ids alone, or nil for a single name
-- resolved outside the frame loop (the choices are packed then and there)
function namecolours.Resolve(choices, name, entities, context, corpse, icons, hunt)
    local key = namecolours.Key(name.Category);
    local profile, ids = nil, context;
    if context ~= nil and context.profiles ~= nil then
        profile, ids = context.profiles[key], context.partyIds;
    else
        profile = Pack(choices and choices[key], key, direct[key]);
    end
    if not profile.active then return nil; end
    if dead(key, name, entities, corpse) then return profile.dead; end
    if key == 'enemyNames' then
        if hunt ~= nil then
            local colour = profile[hunt];
            if colour ~= nil then return colour; end
        end
        if namecolours.CalledFor(name.ServerId) then return profile.callForHelp; end
        if not (profile.unclaimed or profile.claimedParty or profile.claimedOther) then return nil; end
        if not namecolours.Valid(name, entities) or entities.GetClaimStatus == nil then return nil; end
        local claim = entities:GetClaimStatus(name.EntityIndex);
        if type(claim) ~= 'number' or claim < 0 or claim > 0xFFFFFFFF or claim ~= math.floor(claim) then return nil; end
        if claim == 0 then return profile.unclaimed; end
        if ids == nil then return nil; end -- unknown party data is not proof of an outside claim
        return profile[ids[claim] and 'claimedParty' or 'claimedOther'];
    end
    if key == 'playerNames' then
        -- the game has no colour for it: off, the name is coloured as its other state would be
        if profile.seeking and seeking(icons) then return profile.seeking; end
        if name.Category == PARTY then return profile.party; end
        if name.Category == ALLIANCE then return profile.alliance; end
    end
    return profile.normal;
end

-- The colour a name is drawn in: the override, else a corpse's grey, else the format's colour for
-- [name] (token), else the game default colour (own)
function namecolours.Pick(override, dead, token, own)
    return override or (dead and own) or token or own;
end

-- The category namehook gives an entity (Nameplate.cpp's Classify), for one it has no record of:
-- the player, their pet, the party and alliance (trusts among them), players, pets of the party's and
-- alliance's members and trusts, monsters, NPCs. Two of namehook's it cannot tell: a charmed player
-- (a monster to namehook) is a player here, and the pet of a player outside the party is an NPC.
local frameFollowed = nil; -- Followed's answer this frame: the copy, false for none, nil not yet asked
local frameParty = { read = false, self = 0, party = {}, alliance = {}, pets = {} };
function namecolours.BeginFrame()
    frameParty.read = false;
    frameFollowed = nil;
end
local function readParty(memory)
    frameParty.read = true;
    local p = frameParty;
    for id in pairs(p.party) do p.party[id] = nil; end
    for id in pairs(p.alliance) do p.alliance[id] = nil; end
    for index in pairs(p.pets) do p.pets[index] = nil; end
    p.self = 0;
    local party = memory:GetParty();
    local entities = memory:GetEntity();
    if party == nil then return; end
    for slot = 0, 17 do
        if party:GetMemberIsActive(slot) == 1 then
            local id, at = party:GetMemberServerId(slot), party:GetMemberTargetIndex(slot);
            if slot == 0 then p.self = at or 0; end
            if type(id) == 'number' and id > 0 then
                if slot < 6 then p.party[id] = true; else p.alliance[id] = true; end
            end
            if entities ~= nil and type(at) == 'number' and at > 0 and entities.GetPetTargetIndex ~= nil then
                local pet = entities:GetPetTargetIndex(at);
                if type(pet) == 'number' and pet > 0 then p.pets[pet] = slot == 0 and MY_PET or PET; end
            end
        end
    end
end
function namecolours.Category(index, serverId, spawnFlags, memory)
    if not frameParty.read then readParty(memory); end
    local p = frameParty;
    if index == p.self then return SELF; end
    local isPlayer = serverId < 0x1000000;
    if not isPlayer and p.pets[index] == MY_PET then return MY_PET; end
    if p.party[serverId] then return PARTY; end
    if p.alliance[serverId] then return ALLIANCE; end
    if isPlayer then return PLAYER; end
    if p.pets[index] ~= nil then return PET; end
    local entities = memory:GetEntity();
    if entities ~= nil and entities.GetTrustOwnerTargetIndex ~= nil then
        local owner = entities:GetTrustOwnerTargetIndex(index);
        if type(owner) == 'number' and owner ~= 0 then return PET; end
    end
    if type(spawnFlags) == 'number' and bit.band(spawnFlags, 0x10) ~= 0 then return MONSTER; end
    return NPC;
end

-- The area's notorious monsters and their placeholders. lots: { [name] = { index, ... } } as winxi.mobs
-- gives it; LotSets makes each list a set, { [name] = { [index] = true } }.
function namecolours.LotSets(lots)
    local sets = {};
    for name, indices in pairs(lots or {}) do
        local set = {};
        for _, index in ipairs(indices) do set[index] = true; end
        sets[name] = set;
    end
    return sets;
end
-- tables: winxi.mobs.Zone's; placeholders: LotSets'. list: the notorious monsters' names in order
-- (their tables say so, or they are drawn by lot); names: the same as a set; lots: every placeholder's index
function namecolours.HuntSets(tables, placeholders)
    local seen, list = {}, {};
    local function add(name)
        if type(name) == 'string' and name ~= '' and not seen[name] then
            seen[name] = true;
            list[#list + 1] = name;
        end
    end
    for _, part in ipairs({ 'Names', 'Indices' }) do
        for key, monster in pairs(tables ~= nil and tables[part] or {}) do
            if type(monster) == 'table' and monster.Notorious then
                add(monster.Name or (type(key) == 'string' and key or nil));
            end
        end
    end
    -- one the server draws by lot is to be found though its table does not call it notorious
    for name in pairs(placeholders or {}) do add(name); end
    table.sort(list, function (a, b) return a:lower() < b:lower(); end);
    local lots = {};
    for _, indices in pairs(placeholders or {}) do
        for each in pairs(indices) do lots[each] = true; end
    end
    return { list = list, names = seen, lots = lots, tables = tables };
end
local mobs = nil;
function namecolours.IsNotorious(sets, name, index)
    if sets.names[name] then return true; end
    -- one listed by its index alone, with no name in its table
    mobs = mobs or require('winxi.mobs');
    local monster = index ~= nil and mobs.Find(sets.tables, index, nil) or nil;
    return monster ~= nil and monster.Notorious and true or false;
end
function namecolours.IsPlaceholder(sets, index)
    return sets.lots[index] == true;
end
function namecolours.Hunt(name, index)
    if not area.asked then
        area.asked = true;
        local ok, zone = pcall(function () return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0); end);
        area.zone = ok and type(zone) == 'number' and zone > 0 and zone or nil;
    end
    if not area.loaded then
        area.loaded = true;
        if area.zone ~= nil then
            mobs = mobs or require('winxi.mobs');
            area.sets = namecolours.HuntSets(mobs.Zone(area.zone, area.subZone), namecolours.LotSets(mobs.Placeholders(area.zone)));
        end
    end
    local sets = area.sets;
    if sets == nil then return nil; end
    if namecolours.IsNotorious(sets, name, index) then return 'notorious'; end
    return namecolours.IsPlaceholder(sets, index) and 'placeholder' or nil;
end

-- The shared copy
local EVENT = 'winxi_namecolours_changed';
local QUIET = 0.5; -- seconds a change is left still before it is written (a colour being dragged)
namecolours.Event = EVENT;
local function Directory()
    return ('%sconfig\\addons\\winxi\\'):format(AshitaCore:GetInstallPath());
end
local function Path()
    return Directory() .. 'namecolours.lua';
end
namecolours.Path = Path;

-- What is written, as a row of numbers: each state's packed colour (0 off), each kind's format colour
-- (0 none), then 1 while winplates draws the names. Compared without making anything.
local SLOTS = 0;
for _, key in ipairs(namecolours.Keys) do SLOTS = SLOTS + #namecolours.States[key] + 1; end
SLOTS = SLOTS + 1;
local current, written, pending = {}, {}, {};
for i = 1, SLOTS do current[i], written[i], pending[i] = -1, -1, -1; end
local publishedOnce, changedAt = false, nil;

local function Fill(choices, tokens, drawing)
    local at = 0;
    for _, key in ipairs(namecolours.Keys) do
        local profile = choices and choices[key];
        for _, state in ipairs(namecolours.States[key]) do
            at = at + 1;
            current[at] = picked(profile, state[1]) or 0;
        end
        at = at + 1;
        current[at] = tokens and tokens[key] or 0;
    end
    current[at + 1] = drawing and 1 or 0;
end
local function Same(a, b)
    for i = 1, SLOTS do if a[i] ~= b[i] then return false; end end
    return true;
end
local function Write()
    local directory = Directory();
    for position = 1, #directory do
        if directory:sub(position, position) == '\\' then
            ashita.fs.create_directory(directory:sub(1, position));
        end
    end
    local file = io.open(Path(), 'w');
    if not file then return false; end
    file:write('-- winplates\' Colour Overrides, for other winxi addons to colour names as the nameplates are. Written by winplates: change them there.\n');
    file:write('return {\n');
    file:write(('    drawing = %s,\n'):format(tostring(current[SLOTS] == 1)));
    local at = 0;
    for _, key in ipairs(namecolours.Keys) do
        file:write(('    %s = {\n'):format(key));
        for _, state in ipairs(namecolours.States[key]) do
            at = at + 1;
            if current[at] ~= 0 then file:write(('        %s = 0x%08X,\n'):format(state[1], current[at])); end
        end
        at = at + 1;
        if current[at] ~= 0 then file:write(('        token = 0x%08X,\n'):format(current[at])); end
        file:write('    },\n');
    end
    file:write('};\n');
    file:close();
    for i = 1, SLOTS do written[i] = current[i]; end
    local plugins = AshitaCore:GetPluginManager();
    if plugins ~= nil and plugins.RaiseEvent ~= nil then plugins:RaiseEvent(EVENT, {}); end
    return true;
end
-- choices: winplates' options.nameColours (the character's in effect); tokens: { [key] = 0xAARRGGBB }
-- for each kind's [name] colour in its format, or nil; drawing: whether winplates draws the names
function namecolours.Publish(choices, tokens, drawing, now)
    Fill(choices, tokens, drawing);
    if not publishedOnce then
        publishedOnce = true;
        return Write();
    end
    if Same(current, written) then changedAt = nil; return false; end
    if changedAt == nil or not Same(current, pending) then
        for i = 1, SLOTS do pending[i] = current[i]; end
        changedAt = now;
        return false;
    end
    if now - changedAt < QUIET then return false; end
    changedAt = nil;
    return Write();
end

-- The copy as loaded: each kind's packed colours as Prepare packs them, its format colour, and whether
-- winplates draws the names. Loaded in place; nothing when there is no file.
local followed = { profiles = { playerNames = {}, enemyNames = {}, npcNames = {} }, tokens = {}, drawing = false, present = false };
local followedIds = {};
local following = false;
function namecolours.Load()
    followed.present = false;
    local chunk = loadfile(Path());
    if not chunk then return false; end
    local ok, saved = pcall(chunk);
    if not ok or type(saved) ~= 'table' then return false; end
    for _, key in ipairs(namecolours.Keys) do
        local from, into = type(saved[key]) == 'table' and saved[key] or {}, followed.profiles[key];
        local active = false;
        for _, state in ipairs(namecolours.States[key]) do
            local value = from[state[1]];
            if type(value) ~= 'number' or value ~= value or value < 0 or value > 0xFFFFFFFF then value = nil; end
            into[state[1]] = value and math.floor(value) or nil;
            active = active or value ~= nil;
        end
        into.active = active;
        local token = from.token;
        followed.tokens[key] = type(token) == 'number' and token == token and token >= 0 and token <= 0xFFFFFFFF and math.floor(token) or nil;
    end
    followed.drawing = saved.drawing == true;
    followed.present = true;
    return true;
end
function namecolours.Follow()
    if following then return; end
    following = true;
    namecolours.Load();
    ashita.events.register('plugin_event', 'winxi_namecolours_plugin_event', function (e)
        if e.name == EVENT then namecolours.Load(); end
    end);
end
-- Whether winplates is loaded in this game: winxi.presence, asked of Windows at most once a second.
-- Replaceable by a check.
namecolours.Present = function ()
    return require('winxi.presence').Present('winplates');
end
-- The copy's prepared colours for this frame (its party ids read at the first ask), or nil
function namecolours.Followed(memory)
    if frameFollowed ~= nil then return frameFollowed or nil; end
    local use = followed.present and followed.drawing and namecolours.Present();
    if use then
        followed.partyIds = partyIds(followed.profiles.enemyNames, memory, followedIds);
        frameFollowed = followed;
        return followed;
    end
    frameFollowed = false;
    return nil;
end
function namecolours.FollowedToken(key)
    return followed.tokens[key];
end

return namecolours;
