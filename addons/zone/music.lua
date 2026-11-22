-- The song the game is playing: its number read out of the client, and its title, composer and
-- release from data/music.lua.
--
-- The client keeps the number of the track it is playing (the N of musicN.bgw) in one 16-bit value,
-- and the eight tracks the zone has for each use (day, night, solo battle, party battle, mount,
-- knocked out, Mog House, fishing) in a table beside it: the server sets those in the zone-in packet
-- (0x00A) and one at a time with 0x05F. Both are found from the code that picks a slot's track and
-- compares it with the one playing:
--   66 8B 34 5D <table>     mov si, [ebx*2 + table]
--   8D 3C 5D <table>        lea edi, [ebx*2 + table]
--   66 39 35 <playing>      cmp [playing], si
-- so the table's address is 4 bytes into it and the playing track's 18 (0x12).
--
-- The Background Music setting of the game's Config menu (0 to 100) is entry 10 of the client's table
-- of settings, 44 bytes an entry with its value 8 bytes in. The table hangs off the object the
-- client's own reader of a setting takes (the code Ashita's config addon calls):
--   8B 0D <object>          mov ecx, [object]      ; [[object]] + 4 is the table
local data = require('data.music');

local SIGNATURE = '668B345D????????8D3C5D????????663935';
local SLOT_SOLO, SLOT_PARTY = 2, 3;
local CONFIG_SIGNATURE = '8B0D????????85C974??8B44240450E8????????C383C8FFC3';
local CONFIG_MUSIC_VOLUME, CONFIG_ENTRY_SIZE, CONFIG_VALUE = 10, 44, 8;

local M = { table_ptr = 0, playing_ptr = 0, config_ptr = 0 };

-- memory: ashita.memory. False when the code is not found: no song is ever read then.
function M.find(memory)
    M.memory = memory;
    M.table_ptr, M.playing_ptr, M.config_ptr = 0, 0, 0;
    local found, config = pcall(memory.find, 'FFXiMain.dll', 0, CONFIG_SIGNATURE, 0, 0);
    if found and config ~= nil and config ~= 0 then
        local got, object = pcall(memory.read_uint32, config + 2);
        M.config_ptr = got and object or 0;
    end
    local ok, at = pcall(memory.find, 'FFXiMain.dll', 0, SIGNATURE, 0, 0);
    if not ok or at == nil or at == 0 then return false; end
    local read, slots, playing = pcall(function()
        return memory.read_uint32(at + 0x04), memory.read_uint32(at + 0x12);
    end);
    if not read or not slots or not playing or slots == 0 or playing == 0 then return false; end
    M.table_ptr, M.playing_ptr = slots, playing;
    return true;
end

local function word(address)
    local ok, value = pcall(M.memory.read_uint16, address);
    return ok and value or nil;
end

-- The number of the track playing, or nil when none is (or none can be read).
function M.current()
    if M.playing_ptr == 0 then return nil; end
    local id = word(M.playing_ptr);
    if id == nil or id == 0 or id == 0xFFFF then return nil; end
    return id;
end

-- The game's Background Music setting, 0 to 100, or nil when it cannot be read.
local function read_volume()
    local memory = M.memory;
    local object = memory.read_uint32(M.config_ptr);
    if object == nil or object == 0 then return nil; end
    local entries = memory.read_uint32(object + 4);
    if entries == nil or entries == 0 then return nil; end
    local volume = memory.read_int32(entries + CONFIG_MUSIC_VOLUME * CONFIG_ENTRY_SIZE + CONFIG_VALUE);
    if volume == nil or volume < 0 or volume > 100 then return nil; end
    return volume;
end
function M.volume()
    if M.config_ptr == 0 then return nil; end
    local ok, volume = pcall(read_volume);
    return ok and volume or nil;
end

-- Whether the music is turned off in the game's settings: only when the setting is read, and is 0.
function M.muted() return M.volume() == 0; end

-- Whether a track is the zone's battle music and not also what it plays out of battle (a town's
-- four tracks are all the one song).
function M.is_battle(id)
    if M.table_ptr == 0 or id == nil then return false; end
    local slots = M.table_ptr;
    if id ~= word(slots + SLOT_SOLO * 2) and id ~= word(slots + SLOT_PARTY * 2) then return false; end
    return id ~= word(slots) and id ~= word(slots + 2);
end

-- A track's words, made once for each: title, composer, release ('Final Fantasy XI') and year, any
-- of the last three nil where it is not known, and details, the line under the title:
-- 'Nobuo Uematsu  ·  Final Fantasy XI (2002)'. A track the data does not have is 'Track 123'.
local described = {};
function M.describe(id)
    local song = described[id];
    if song then return song; end
    local track = data.tracks[id] or {};
    local release = track[3] and data.releases[track[3]] or {};
    song = { id = id, title = track[1] or ('Track %d'):format(id), composer = track[2],
        release = release[1], year = release[2], known = track[1] ~= nil };
    local from = song.release;
    if from and song.year then from = ('%s (%d)'):format(from, song.year); end
    song.details = (song.composer and from) and (song.composer .. '  ·  ' .. from) or (song.composer or from or '');
    described[id] = song;
    return song;
end

return M;
