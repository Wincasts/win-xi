-- winxi.audio: sounds played without holding up the game.
--
-- ashita.misc.play_sound (PlaySound) opens the sound device for every sound, and under Wine that open
-- holds the game's thread for some 20 ms: a frame shown twice each time a sound plays (found with
-- /lens profile on 2026-11-04: the long frames' time in WINMM, from the addons). Here a few voices are
-- opened once, each wav is read and made 22050 Hz mono 16-bit once, and a sound is handed to a voice
-- already open: no device opened, no file read, as it plays.
--
--     local audio = require('winxi.audio');
--     audio.Prepare();               -- at load, where sounds are wanted: the voices opened then
--     audio.Play(path);              -- true when it plays; false, why when it does not
--
-- Where no voice can be opened (or the file is not a wav it can read) Play falls back to Ashita's own,
-- so a sound is never lost for it. Sounds overlap, up to as many voices as were opened; one more cuts
-- the oldest short. The voices are closed when the addon unloads.
local audio = {};

local ffi = require('ffi');

local RATE, VOICES, MAX_BYTES = 22050, 4, 16 * 1024 * 1024;
local WHDR_DONE, WAVE_MAPPER = 1, 0xFFFFFFFF;

local winmm = nil;
local tried, problem = false, nil;
local voices = {};     -- { handle, header, prepared, started, sound }
local sounds = {};     -- path -> { buffer, samples } or false where it cannot be read
local closed = false;

local function Load()
    if tried then return problem == nil; end
    tried = true;
    local ok, err = pcall(function ()
        ffi.cdef[[
            typedef struct { uint16_t tag, channels; uint32_t rate, bytesPerSecond;
                uint16_t alignment, bits, extra; } WinxiWaveFormat;
            typedef struct WinxiWaveHeader { char *data; uint32_t length, recorded;
                uintptr_t user; uint32_t flags, loops; struct WinxiWaveHeader *next;
                uintptr_t reserved; } WinxiWaveHeader;
            uint32_t __stdcall waveOutOpen(void **, uint32_t, const WinxiWaveFormat *, uintptr_t, uintptr_t, uint32_t);
            uint32_t __stdcall waveOutPrepareHeader(void *, WinxiWaveHeader *, uint32_t);
            uint32_t __stdcall waveOutWrite(void *, WinxiWaveHeader *, uint32_t);
            uint32_t __stdcall waveOutUnprepareHeader(void *, WinxiWaveHeader *, uint32_t);
            uint32_t __stdcall waveOutReset(void *);
            uint32_t __stdcall waveOutClose(void *);
        ]];
        winmm = ffi.load('winmm');
    end);
    if not ok then problem = tostring(err); end
    return problem == nil;
end

-- The voices, opened once: what holds the game up is this, so it is done at load (Prepare) or the first sound
local function Open()
    if #voices > 0 or closed then return #voices > 0; end
    if not Load() then return false; end
    local format = ffi.new('WinxiWaveFormat', { 1, 1, RATE, RATE * 2, 2, 16, 0 });
    for _ = 1, VOICES do
        local handle = ffi.new('void *[1]');
        if winmm.waveOutOpen(handle, WAVE_MAPPER, format, 0, 0, 0) ~= 0 then break; end
        voices[#voices + 1] = { handle = handle[0], header = ffi.new('WinxiWaveHeader[1]'), prepared = false, started = 0, sound = nil };
    end
    if #voices == 0 then problem = 'no sound device could be opened'; end
    return #voices > 0;
end

local function Close()
    for _, v in ipairs(voices) do
        winmm.waveOutReset(v.handle);
        if v.prepared then winmm.waveOutUnprepareHeader(v.handle, v.header, ffi.sizeof('WinxiWaveHeader')); end
        winmm.waveOutClose(v.handle);
    end
    voices = {};
    closed = true;
end

local function Number(s, at, count)
    local n = 0;
    for i = count - 1, 0, -1 do n = n * 256 + s:byte(at + i); end
    return n;
end

-- A wav's samples as the voices play them: 22050 Hz, mono, 16-bit (mixed down, resampled by the nearest
-- two, 8, 24 and 32-bit integer PCM made 16), once; nil, why where it is not a wav that can be read.
function audio.Decode(s)
    if not s or #s < 12 or s:sub(1, 4) ~= 'RIFF' or s:sub(9, 12) ~= 'WAVE' then return nil, 'not a wav'; end
    local ending = math.min(Number(s, 5, 4) + 8, #s);
    local at, fmt, data = 13, nil, nil;
    while at + 7 <= ending do
        local kind, size = s:sub(at, at + 3), Number(s, at + 4, 4);
        if kind == 'fmt ' and size >= 16 then fmt = s:sub(at + 8, at + 23); end
        if kind == 'data' then data = s:sub(at + 8, math.min(at + 7 + size, ending)); end
        at = at + 8 + size + size % 2;
    end
    if not fmt or not data or #data == 0 then return nil, 'no format or samples'; end
    local tag, channels, rate, bits = Number(fmt, 1, 2), Number(fmt, 3, 2), Number(fmt, 5, 4), Number(fmt, 15, 2);
    if tag ~= 1 or channels < 1 or channels > 2 or rate == 0 or (bits ~= 8 and bits ~= 16 and bits ~= 24 and bits ~= 32) then
        return nil, 'not integer PCM, mono or stereo';
    end
    local width = bits / 8;
    local frames = math.floor(#data / (width * channels));
    if frames == 0 then return nil, 'no samples'; end
    local raw = ffi.cast('const uint8_t *', data);
    -- 16-bit, the usual: straight through where it is already the voices', else read as int16 (no per-byte work)
    if bits == 16 then
        local pcm = ffi.cast('const int16_t *', data);
        if rate == RATE and channels == 1 then
            local buffer = ffi.new('int16_t[?]', frames);
            ffi.copy(buffer, data, frames * 2);
            return { buffer = buffer, samples = frames };
        end
        local out = math.max(1, math.floor(frames * RATE / rate));
        local buffer = ffi.new('int16_t[?]', out);
        local step = rate / RATE;
        if channels == 2 then
            for i = 0, out - 1 do local a = math.floor(i * step) * 2; buffer[i] = math.floor((pcm[a] + pcm[a + 1]) / 2); end
        else
            for i = 0, out - 1 do buffer[i] = pcm[math.floor(i * step)]; end
        end
        return { buffer = buffer, samples = out };
    end
    local function sample(frame, channel)   -- -32768 to 32767
        local o = (frame * channels + channel) * width;
        if bits == 8 then return (raw[o] - 128) * 256; end
        local hi = raw[o + width - 1];
        local v = raw[o + width - 2] + hi * 256;
        if hi >= 128 then v = v - 65536; end
        return v;
    end
    local out = math.max(1, math.floor(frames * RATE / rate));
    local buffer = ffi.new('int16_t[?]', out);
    local step = rate / RATE;
    for i = 0, out - 1 do
        local x = i * step;
        local a = math.floor(x);
        local t = x - a;
        local b = a + 1 < frames and a + 1 or a;
        local va, vb = sample(a, 0), sample(b, 0);
        if channels == 2 then va = (va + sample(a, 1)) / 2; vb = (vb + sample(b, 1)) / 2; end
        local v = va + (vb - va) * t;
        buffer[i] = v < -32768 and -32768 or (v > 32767 and 32767 or math.floor(v + 0.5));
    end
    return { buffer = buffer, samples = out };
end

local function Sound(path)
    local known = sounds[path];
    if known ~= nil then return known; end
    local decoded = false;
    local f = io.open(path, 'rb');
    if f then
        local s = f:read(MAX_BYTES + 1);
        f:close();
        if s and #s <= MAX_BYTES then decoded = audio.Decode(s) or false; end
    end
    sounds[path] = decoded;
    return decoded;
end

-- The voices opened now (at load), where sounds are wanted: so the first sound does not open them. Any
-- paths given are read and made ready too, so their first play does not read them either.
function audio.Prepare(...)
    local opened = Open();
    for _, path in ipairs({ ... }) do
        if type(path) == 'string' then Sound(path); end
    end
    return opened;
end

-- How long a file plays, in seconds (0 where it cannot be read)
function audio.Length(path)
    local s = Sound(path);
    return s and s.samples / RATE or 0;
end

-- Forgets the files read, for when they have been changed while the addon was loaded
function audio.Refresh()
    sounds = {};
end

-- Plays a wav file. True when a voice plays it; false and why when it fell to Ashita's own.
function audio.Play(path)
    local s = Open() and Sound(path) or nil;
    if not s then
        ashita.misc.play_sound(path);
        return false, problem or 'not a wav it can read';
    end
    -- a voice that is free (never used, or done), else the one playing longest, cut short
    local chosen, oldest = nil, nil;
    for _, v in ipairs(voices) do
        if not v.prepared or bit.band(v.header[0].flags, WHDR_DONE) ~= 0 then chosen = v; break; end
        if oldest == nil or v.started < oldest.started then oldest = v; end
    end
    if chosen == nil then
        chosen = oldest;
        winmm.waveOutReset(chosen.handle);
    end
    local size = ffi.sizeof('WinxiWaveHeader');
    if chosen.prepared then
        winmm.waveOutUnprepareHeader(chosen.handle, chosen.header, size);
        chosen.prepared = false;
    end
    local h = chosen.header[0];
    h.data = ffi.cast('char *', s.buffer);
    h.length = s.samples * 2;
    h.recorded, h.user, h.flags, h.loops, h.next, h.reserved = 0, 0, 0, 0, nil, 0;
    chosen.sound = s;   -- held while it plays
    if winmm.waveOutPrepareHeader(chosen.handle, chosen.header, size) ~= 0 then
        ashita.misc.play_sound(path);
        return false, 'the voice would not take it';
    end
    chosen.prepared = true;
    chosen.started = os.clock();
    if winmm.waveOutWrite(chosen.handle, chosen.header, size) ~= 0 then
        ashita.misc.play_sound(path);
        return false, 'the voice would not play it';
    end
    return true;
end

-- Stops whatever is playing
function audio.Stop()
    for _, v in ipairs(voices) do winmm.waveOutReset(v.handle); end
end

ashita.events.register('unload', 'winxi_audio_unload', function ()
    if #voices > 0 then Close(); end
end);

return audio;
