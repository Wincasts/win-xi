addon.name    = 'zone';
addon.author  = 'win';
addon.version = '2.16';
addon.desc    = 'Zone, region, sub-zone and weather banners, music popups, a location line and a music line, and an all-map experimental boundary editor.';

require('common');

local chat    = require('chat');
local regions = require('data.regions');
local gamedata = require('winxi.gamedata');
local region_flags = require('data.region_flags');
local zone_names_ja = require('data.zone_names_ja');
local zone_kinds = gamedata.Lookup('zonekinds'); -- the chosen server's: each zone's kind
local map_position = require('map_position');
local debug_view   = require('debug_view');
local presentation = require('presentation');
local music        = require('music');
local tracking     = require('area_tracking').new(map_position.new(ashita.memory));
local catalog      = require('map_catalog');
local editor       = require('boundary_editor').new(catalog, addon.path .. 'data/boundary_overrides.txt');
editor.reader = tracking.reader;
local editor_revision = 0;
local next_render_error = 0;

local ZONE_IN_PACKET = 0x00A;
-- The weather in memory can still be the last zone's just after zoning: a change this soon after
-- is taken as the banner catching up, not as the weather turning.
local WEATHER_SETTLE = 10.0;
-- The music is left alone this long after the zone-in packet, so the zone's banner comes first.
local MUSIC_SETTLE = 3.0;

local state = {
    last_zone = nil,
    weather_ptr = 0,
    visible_until = 0,
    started_at = nil,
    next_sample = 0,
    title = '',
    zone_title = '',
    banner_is_area = false,
    region = '',
    weather = '',
    weather_id = nil,
    weather_quiet_until = 0,
    weather_pending = false,
    next_weather = 0,
    banner_is_weather = false,
    banner_is_music = false,
    music_details = nil,
    music_announced = nil, -- the track last named in a popup (or playing when the addon loaded)
    music_playing = nil,   -- the track playing, for the music line: nil when none is, or the music is at 0
    music_quiet_until = 0,
    next_music = 0,
    flag = nil,
    zone_ja = nil,
    region_ja = nil,
    kind = nil,
    style_override = nil,
};

local weather_fallback = {
    [0] = 'Clear',
    [1] = 'Sunshine',
    [2] = 'Clouds',
    [3] = 'Fog',
    [4] = 'Fire',
    [5] = 'Fire x2',
    [6] = 'Water',
    [7] = 'Water x2',
    [8] = 'Earth',
    [9] = 'Earth x2',
    [10] = 'Wind',
    [11] = 'Wind x2',
    [12] = 'Ice',
    [13] = 'Ice x2',
    [14] = 'Thunder',
    [15] = 'Thunder x2',
    [16] = 'Light',
    [17] = 'Light x2',
    [18] = 'Dark',
    [19] = 'Dark x2',
};

local zone_to_region = {};
local region_names = {};
local region_names_ja = {};

local function build_region_lookup()
    for _, r in ipairs(regions) do
        region_names[r.id] = r.en;
        region_names_ja[r.id] = r.ja;
    end

    zone_to_region = {};
    -- each region's zones, as the chosen server places them (its regions set)
    local rz = gamedata.Read('regions', 'index') or {};
    for region_id, zones in pairs(rz.map or {}) do
        for _, zone_id in ipairs(zones) do
            zone_to_region[zone_id] = region_id;
        end
    end
end
gamedata.OnChange(function () build_region_lookup(); end); -- another server's data chosen

-- Read every frame: made once, so no function is made each time.
local function read_zone()
    return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0);
end

local function get_zone_id()
    local ok, zone = pcall(read_zone);

    if (ok and zone ~= nil and zone > 0) then
        return zone;
    end

    return 0;
end

local function get_zone_name(zone)
    if (zone == nil or zone <= 0) then
        return 'Unknown Zone';
    end

    local ok, name = pcall(function()
        return AshitaCore:GetResourceManager():GetString('zones.names', zone);
    end);

    if (ok and name ~= nil and name ~= '') then
        return name;
    end

    return ('Zone %d'):format(zone);
end

local function get_region_name(zone)
    local region_id = zone_to_region[zone or 0];
    return region_id ~= nil and (region_names[region_id] or ('Region %d'):format(region_id)) or 'Unknown Region';
end

local function get_weather_id()
    if (state.weather_ptr == 0) then
        return nil;
    end

    local ok, ptr = pcall(function()
        return ashita.memory.read_uint32(state.weather_ptr + 0x02);
    end);

    if (not ok or ptr == nil or ptr == 0) then
        return nil;
    end

    ok, ptr = pcall(function()
        return ashita.memory.read_uint8(ptr + 0);
    end);

    return ok and ptr or nil;
end

local function get_weather_name()
    local id = get_weather_id();
    if (id == nil) then
        return 'Unknown';
    end

    local ok, name = pcall(function()
        return AshitaCore:GetResourceManager():GetString('weather', id);
    end);

    if (ok and name ~= nil and name ~= '') then
        return name;
    end

    return weather_fallback[id] or ('Weather %d'):format(id);
end

-- The flag of the nation a zone's region belongs to, if it is one's own: see data/region_flags.lua.
local function get_flag(zone)
    return region_flags[zone_to_region[zone or 0] or -1];
end

-- The zone's and its region's names in the Japanese client, for the Kanji Watermark, the zone's kind
-- (city, outdoors or dungeon) for Kind Frames, and no /zone test style carried over: set for every banner.
local function set_banner_names(zone)
    state.zone_ja = zone_names_ja[zone or 0];
    state.kind = zone_kinds[zone or 0];
    state.region_ja = region_names_ja[zone_to_region[zone or 0] or -1];
    state.style_override = nil;
end

-- previous: the zone just left, which the Edge Toast names.
local function show_zone(zone, previous)
    state.last_zone = zone;
    state.left_title = (previous and previous > 0 and previous ~= zone) and get_zone_name(previous) or nil;
    state.discovery = nil;
    state.title = get_zone_name(zone);
    state.zone_title = state.title;
    state.banner_is_area, state.banner_is_weather, state.banner_is_music, state.area_preview = false, false, false, false;
    state.region = get_region_name(zone);
    state.weather_id, state.weather = get_weather_id(), get_weather_name();
    state.weather_pending, state.weather_quiet_until = false, os.clock() + WEATHER_SETTLE;
    state.flag = get_flag(zone);
    set_banner_names(zone);
    presentation.start(state, os.clock());
    tracking.announce_after = state.visible_until;
    if (presentation.chat_enabled()) then
        print(chat.header(addon.name):append(chat.message(('%s - %s - %s'):format(state.region, state.title, state.weather))));
    end
end

-- The map chosen for live detection is kept for each zone, in the character's settings.
local function apply_live_map(zone)
    local key = presentation.display().liveMaps['z' .. tostring(zone)];
    local map = key and catalog.maps[key];
    tracking.reader.live_map = map and map.zone_id == zone and key or nil;
end

local function save_live_map(zone)
    if (zone == nil or zone <= 0) then return; end
    local map = tracking.reader.live_map and catalog.maps[tracking.reader.live_map];
    presentation.display().liveMaps['z' .. tostring(zone)] = map and map.zone_id == zone and map.key or nil;
    presentation.save();
end

-- The approach distances (field, town, dungeon) and the entrances (dungeons', towns') are settings: the sliders, the
-- command and another character's settings all arrive here, and membership starts afresh with them.
local APPROACH_KEYS = { outdoors = 'fieldApproach', city = 'townApproach', dungeon = 'dungeonApproach' };
local function sync_approach()
    local d, s = presentation.display(), tracking.state;
    local e = s.entrances;
    local same = e.enabled == d.entrancesEnabled[1] and e.yalms == d.entranceYalms[1]
        and e.towns == d.townEntrancesEnabled[1] and e.town_yalms == d.townEntranceYalms[1];
    for kind, key in pairs(APPROACH_KEYS) do same = same and s.approach[kind] == d[key][1]; end
    if (same) then return; end
    for kind, key in pairs(APPROACH_KEYS) do s.approach[kind] = d[key][1]; end
    e.enabled, e.yalms = d.entrancesEnabled[1], d.entranceYalms[1];
    e.towns, e.town_yalms = d.townEntrancesEnabled[1], d.townEntranceYalms[1];
    local quiet_until = tracking.quiet_until;
    tracking:reset(os.clock());
    tracking.quiet_until = math.max(tracking.quiet_until, quiet_until);
    state.next_sample = 0;
    if (state.banner_is_area) then state.visible_until = 0; end
end

-- Re-announce After changes nothing about where you are, so membership is kept.
local function sync_reannounce()
    tracking.state.reannounce = presentation.display().reannounceSeconds[1];
end

local function check_zone_changed(force)
    local zone = get_zone_id();
    if (zone <= 0) then
        if (state.last_zone ~= nil) then
            state.last_zone, state.visible_until = nil, 0;
            tracking:set_zone(0, os.clock());
        end
        return;
    end

    if (zone ~= state.last_zone) then
        local previous = state.last_zone;
        tracking:set_zone(zone, os.clock());
        apply_live_map(zone);
        state.next_sample = 0;
        show_zone(zone, previous);
    elseif (force) then
        show_zone(zone);
    end
end

presentation.on_preview = function() check_zone_changed(true); end;

presentation.on_settings = function()
    state.visible_until, state.started_at, state.banner_timing, state.line_timing = 0, nil, nil, nil; -- Never show a previous character's banner.
    apply_live_map(get_zone_id());
end;

local function message(text, is_error)
    print(chat.header(addon.name):append(is_error and chat.error(text) or chat.message(text)));
end

-- An area come to for the first time on this character: kept, and how many of the map's areas are
-- found, for Discovery. Entrances are not counted; a preview finds nothing.
local discovery = { count = 0, total = 0 };
local function discover(area)
    local map, key = tracking.state.definition, tracking.state.map_key;
    if (area.entrance or not map or not key or not area.id) then return nil; end
    local found = presentation.display().discovered;
    local id = key .. ':' .. area.id;
    if (found[id]) then return nil; end
    found[id] = true;
    presentation.save();
    discovery.count, discovery.total = 0, 0;
    for _, each in ipairs(map.areas) do
        if (each.enabled ~= false and each.id ~= 'draft_area') then
            discovery.total = discovery.total + 1;
            if (found[key .. ':' .. each.id]) then discovery.count = discovery.count + 1; end
        end
    end
    return discovery;
end

local function show_area(area, preview)
    state.title = area.name;
    state.left_title = (not preview and tracking.state.left) and tracking.state.left.name or nil;
    state.discovery = (not preview) and discover(area) or nil;
    state.zone_title = get_zone_name(state.last_zone);
    state.banner_is_area, state.banner_is_weather, state.banner_is_music, state.area_preview = true, false, false, false;
    state.region, state.weather = get_region_name(state.last_zone), get_weather_name();
    state.flag = get_flag(state.last_zone);
    set_banner_names(state.last_zone);
    presentation.start(state, os.clock());
    if (presentation.chat_enabled()) then
        message(('Sub-zone: %s - %s - %s - %s'):format(state.title, state.zone_title, state.region, state.weather));
    end
end

presentation.on_area_preview = function()
    state.last_zone = get_zone_id();
    show_area(tracking.state.area or { name = 'Example Sub-zone' }, true);
    state.area_preview = true;
end;

local function show_weather()
    state.title = 'Weather: ' .. state.weather;
    state.left_title, state.discovery = nil, nil;
    state.zone_title = get_zone_name(state.last_zone);
    state.banner_is_area, state.banner_is_weather, state.banner_is_music, state.area_preview = false, true, false, false;
    state.region = get_region_name(state.last_zone);
    state.flag = get_flag(state.last_zone);
    set_banner_names(state.last_zone);
    presentation.start(state, os.clock());
    if (presentation.chat_enabled()) then
        message(('Weather: %s - %s'):format(state.weather, state.zone_title));
    end
end

presentation.on_weather_preview = function()
    state.last_zone = get_zone_id();
    state.weather = get_weather_name();
    show_weather();
end;

-- Once a second: a change of weather inside a zone is shown in the banner that is up, and gets a
-- popup of its own once that banner has gone.
local function poll_weather(now)
    if (now < state.next_weather) then return; end
    state.next_weather = now + 1.0;
    if (state.last_zone == nil) then return; end
    local id = get_weather_id();
    if (id ~= nil and id ~= state.weather_id) then
        local seeded = state.weather_id ~= nil;
        state.weather_id, state.weather = id, get_weather_name();
        if (state.banner_is_weather) then state.title = 'Weather: ' .. state.weather; end
        -- The first reading, and one just after zoning, only bring the banner up to date.
        state.weather_pending = seeded and now >= state.weather_quiet_until;
    end
    if (not state.weather_pending) then return; end
    if (not presentation.weather_enabled()) then state.weather_pending = false; return; end
    if (state.started_at ~= nil and state.visible_until > now) then return; end
    state.weather_pending = false;
    show_weather();
end

-- 'Ronfaure - Nobuo Uematsu - Final Fantasy XI (2002)' for the chat log.
local function song_words(song)
    local words = song.title;
    if (song.composer) then words = words .. ' - ' .. song.composer; end
    if (song.release) then
        words = words .. ' - ' .. (song.year and ('%s (%d)'):format(song.release, song.year) or song.release);
    end
    return words;
end

-- In Corner Chip and Liner Notes the popup is apart from the banner: one that is up stays, and the
-- popup is not put off by it. In Banner it is the sub-zone banner, as before.
local function show_music(id)
    local song = music.describe(id);
    if (presentation.music_style() ~= 'banner') then
        presentation.start_music(song, os.clock());
        if (presentation.chat_enabled()) then message('Music: ' .. song_words(song)); end
        return;
    end
    state.title, state.music_details = song.title, song.details;
    state.left_title, state.discovery = nil, nil;
    state.zone_title = get_zone_name(state.last_zone);
    state.banner_is_area, state.banner_is_weather, state.banner_is_music, state.area_preview = false, false, true, false;
    state.region = get_region_name(state.last_zone);
    state.flag = nil;
    set_banner_names(state.last_zone);
    presentation.start(state, os.clock());
    if (presentation.chat_enabled()) then message('Music: ' .. song_words(song)); end
end

presentation.on_music_preview = function()
    state.last_zone = get_zone_id();
    -- With no music playing (or none readable), the preview is of Ronfaure's.
    show_music(music.current() or 109);
end;

-- Twice a second: a song other than the one last named gets a popup (in Banner, once any banner that
-- is up has gone). The same song carrying on into the next zone gets none; nor does battle music, unless Battle
-- Music is on, so the zone's song coming back after a fight gets none either. With the game's
-- Background Music at 0 there is nothing to hear, and no popup: the song playing is named once it is
-- turned up.
local function poll_music(now)
    if (now < state.next_music) then return; end
    state.next_music = now + 0.5;
    local id = music.current();
    local muted = id ~= nil and music.muted();
    -- The music line names whatever is playing, battle music too, and nothing with the music at 0.
    state.music_playing = (not muted) and id or nil;
    if (state.last_zone == nil or now < state.music_quiet_until) then return; end
    if (id == nil or id == state.music_announced or muted) then return; end
    if (not presentation.music_enabled()) then state.music_announced = id; return; end
    if (not presentation.music_battle() and music.is_battle(id)) then return; end
    if (presentation.music_style() == 'banner' and state.started_at ~= nil and state.visible_until > now) then return; end
    state.music_announced = id;
    show_music(id);
end

local function poll_areas(force)
    local now = os.clock();
    if (not force and now < state.next_sample) then return; end
    state.next_sample = now + 0.25;
    local area_popups = (not force and presentation.area_enabled());
    -- The location line names the sub-zone, so it samples as the debug window does: without announcing.
    local location = (not force and presentation.location_enabled());
    if (not force and not area_popups and not location and not tracking.state.debug) then return; end
    local was_debug, was_enabled = tracking.state.debug, tracking.state.enabled;
    if (force or location) then tracking.state.debug = true; end
    if (area_popups) then tracking.state.enabled = true; end
    local position = map_position.player_position();
    local area = tracking:sample(state.last_zone or 0, position, now);
    tracking.state.debug, tracking.state.enabled = was_debug, was_enabled;
    if (area) then show_area(area); end
    if (state.banner_is_area and not state.area_preview and not tracking.state.area) then state.visible_until = 0; end
end

-- 'Zone - Sub-zone' for the location line, made again only when either changes; and for its
-- Breadcrumb look the region, zone, sub-zone, kind of zone and weather apart.
local location = { zone = nil, area = nil, words = '', info = {} };
local function location_words()
    local zone, area = state.last_zone, tracking.state.area and tracking.state.area.name or nil;
    if (zone == nil or zone <= 0) then return nil; end
    if (location.zone ~= zone or location.area ~= area) then
        location.zone, location.area = zone, area;
        location.words = area and ('%s - %s'):format(get_zone_name(zone), area) or get_zone_name(zone);
        local info = location.info;
        info.zone, info.area, info.region = get_zone_name(zone), area, get_region_name(zone);
        info.kind = zone_kinds[zone];
    end
    location.info.weather, location.info.weather_id = state.weather ~= '' and state.weather or nil, state.weather_id;
    return location.words;
end

local function sample_report()
    check_zone_changed(false);
    poll_areas(true);
    local s = tracking.state;
    message(('Sample zone=%d | map=%s | approach=%.0f yalms | %s'):format(s.zone, s.map_key or 'unresolved', s.approach_yalms, s.error or 'experimental alignment'));
    if (s.position) then
        message(('World X=%.3f Y=%.3f Z(height)=%.3f'):format(s.position.x, s.position.y, s.position.z));
    end
    if (s.entry and s.map_x) then
        message(('Map floor=%d scale=%.3f offset=(%.3f, %.3f) pixel512=(%.3f, %.3f)'):format(
            s.entry.floor_id, s.entry.scale, s.entry.offset_x, s.entry.offset_y, s.map_x, s.map_y));
        message(('Candidate=%s | stable=%s | %s'):format(s.raw_area and s.raw_area.name or 'unlabelled',
            s.area and s.area.name or 'unlabelled', s.entry.source));
    end
end

ashita.events.register('load', 'zone_load', function()
    local loaded, err = editor:load();
    if (not loaded) then message('Boundary overrides not loaded: ' .. tostring(err), true); end
    editor_revision = editor.revision;
    build_region_lookup();

    state.weather_ptr = ashita.memory.find('FFXiMain.dll', 0, '66A1????????663D????72', 0, 0);
    if (state.weather_ptr == 0) then
        print(chat.header(addon.name):append(chat.error('Weather signature scan failed; weather will show as Unknown.')));
    end

    -- The song playing as the addon loads gets no popup. The game's code not found: no music popups.
    if (music.find(ashita.memory)) then
        state.music_announced = music.current();
    else
        print(chat.header(addon.name):append(chat.error('Music signature scan failed; there will be no music popups.')));
    end

    -- Seed the current zone without popping the banner on addon load.
    state.last_zone = get_zone_id();
    tracking:set_zone(state.last_zone, os.clock(), 0);
    sync_approach();
    sync_reannounce();
    apply_live_map(state.last_zone);
    message('/zone opens the settings; /zone debug the map browser and editor.');
end);

ashita.events.register('packet_in', 'zone_packet_in', function(e)
    if (e.id == ZONE_IN_PACKET) then
        -- Do not classify stale coordinates during zone-in, including same-zone reloads.
        -- The frame poll remains responsible for reading the updated zone ID and its banner.
        tracking:set_zone(state.last_zone or 0, os.clock(), 1.25);
        state.visible_until, state.next_sample = 0, 0;
        state.weather_pending, state.weather_quiet_until = false, os.clock() + WEATHER_SETTLE;
        state.music_quiet_until = os.clock() + MUSIC_SETTLE;
    end
end);

-- The banner, the location line and the music popup and line, drawn each frame inside xpcall: made once.
local function draw_banners()
    presentation.draw(state, tracking.state, os.clock());
    local words = location_words();
    presentation.draw_location(words, location.info, os.clock());
    presentation.draw_music(state.music_playing, os.clock());
end

ashita.events.register('d3d_present', 'zone_present', function()
    presentation.begin_frame();
    check_zone_changed(false);
    sync_approach();
    sync_reannounce();
    poll_weather(os.clock());
    poll_music(os.clock());
    poll_areas(false);
    debug_view.draw(tracking.state, editor);
    local edited = editor.revision ~= editor_revision;
    editor_revision = editor.revision;
    local live_key = tracking.state.map_key or (catalog[state.last_zone] and catalog[state.last_zone].key);
    if (editor.live_map_changed or (edited and editor.changed_map == live_key)) then
        if (editor.live_map_changed) then save_live_map(state.last_zone); end
        editor.live_map_changed = false;
        local quiet_until = tracking.quiet_until;
        tracking:reset(os.clock());
        tracking.quiet_until = math.max(quiet_until, tracking.quiet_until);
        state.next_sample = 0;
        if (state.banner_is_area) then state.visible_until = 0; end
    end

    local ok, err = xpcall(draw_banners, debug.traceback);
    if (not ok and os.clock() >= next_render_error) then
        next_render_error = os.clock() + 10;
        message('Banner render failed: ' .. tostring(err), true);
    end
end);

ashita.events.register('command', 'zone_command', function(e)
    local args = e.command:args();
    if (#args == 0 or args[1]:lower() ~= '/zone') then return; end
    e.blocked = true;
    local command = args[2] and args[2]:lower() or '';
    if (command == '') then
        presentation.toggle_config();
    elseif (command == 'test') then
        local style = args[3] and args[3]:lower();
        if (style and not presentation.valid_style(style)) then
            message('Usage: /zone test [' .. table.concat(presentation.style_ids(), '|') .. ']', true);
            return;
        end
        check_zone_changed(true);
        state.style_override = style;
    elseif (command == 'reload' or command == 'rl') then
        if (presentation.reload()) then
            message('Display settings reloaded.'); check_zone_changed(true);
        else message('Settings reload is unavailable in this environment.', true); end
    elseif (command == 'subzones' or command == 'poc' or command == 'debug') then
        -- /zone subzones is Show Sub-zone Popups (poc, its old name, still works); /zone debug opens and
        -- closes the debug window, the map browser and editor.
        local mode = args[3] and args[3]:lower();
        if (mode and mode ~= 'on' and mode ~= 'off') then
            message(('Usage: /zone %s [on|off]'):format(command), true);
            return;
        end
        if (command == 'subzones' or command == 'poc') then
            local shown = presentation.display().areaEnabled;
            shown[1] = mode == 'on' or (not mode and not shown[1]);
            presentation.save();
            if (not shown[1] and state.banner_is_area) then state.visible_until = 0; end
            message(('Sub-zone popups: %s (saved).'):format(shown[1] and 'ON' or 'OFF'));
        else
            tracking.state.debug = mode == 'on' or (not mode and not tracking.state.debug);
            state.next_sample = 0;
            message(('Debug: %s.'):format(tracking.state.debug and 'ON' or 'OFF'));
        end
    elseif (command == 'approach') then
        -- /zone approach <yalms> is open country's; /zone approach town|dungeon|field <yalms> any kind's.
        local kinds = { field = 'outdoors', town = 'city', dungeon = 'dungeon' };
        local kind = args[3] and kinds[args[3]:lower()];
        local distance = tonumber(args[kind and 4 or 3]);
        if (not distance or distance ~= distance or distance < 0 or distance > 100) then
            message('Usage: /zone approach [field|town|dungeon] <0..100 yalms> (0 announces only inside a feature).', true);
            return;
        end
        kind = kind or 'outdoors';
        presentation.display()[APPROACH_KEYS[kind]][1] = distance;
        sync_approach();
        presentation.save();
        local words = { outdoors = 'open country', city = 'towns', dungeon = 'dungeons' };
        message(('Approach buffer in %s: %.0f yalms around each feature (saved).'):format(words[kind], distance));
    elseif (command == 'music' or command == 'song') then
        local id = music.current();
        if (id == nil) then
            message('No music is playing.');
        elseif (music.muted()) then
            message('The game\'s Background Music is set to 0.');
        else
            local song = music.describe(id);
            message(('Music: %s%s'):format(song_words(song), song.known and '' or ' (not in the song list)'));
        end
    elseif (command == 'sample' or command == 'status') then
        sample_report();
    elseif (command == 'livemap') then
        local key = args[3];
        if (key == 'auto') then
            tracking.reader.live_map = nil;
        elseif (key and catalog.maps[key] and catalog.maps[key].zone_id == get_zone_id()) then
            tracking.reader.live_map = key;
        else
            message('Use the debug window live-map button, or /zone livemap auto. A live override must belong to the current zone.', true);
            return;
        end
        save_live_map(get_zone_id());
        tracking:reset(os.clock());
        state.next_sample = 0;
        message('Live map selection updated and saved for this zone; browsing remains independent.');
    elseif (command == 'transform') then
        local zone = get_zone_id();
        local forced = tracking.reader.live_map and catalog.maps[tracking.reader.live_map];
        local map_key = forced and forced.zone_id == zone and forced.key or nil;
        map_key = map_key or (tracking.state.zone == zone and tracking.state.map_key) or (catalog[zone] and catalog[zone].key);
        if (args[3] == 'reset') then
            tracking.reader.overrides[map_key or ''] = nil;
            tracking.reader:refresh();
            tracking:reset(os.clock());
            state.next_sample = 0;
            message('Transform override cleared; retrying the client map table.');
        else
            local scale, ox, oy = tonumber(args[3]), tonumber(args[4]), tonumber(args[5]);
            if (not tracking.reader:set_override(zone, scale, ox, oy, map_key)) then
                message('Usage in a mapped zone: /zone transform <scale> <offset_x> <offset_y> (or transform reset).', true);
                return;
            end
            tracking:reset(os.clock());
            state.next_sample = 0;
            message('Session-only manual transform set; verify alignment at several separated landmarks.');
        end
    else
        message('/zone [test [style]|reload] | subzones [on|off] | debug [on|off] | music | approach [field|town|dungeon] <0..100 yalms> | sample | livemap auto | transform <scale> <offset_x> <offset_y> | transform reset');
    end
end);

ashita.events.register('unload', 'zone_unload', function()
    presentation.shutdown();
    editor:cancel();
    if (editor:dirty()) then message('Unsaved boundary edits discarded. Use Save Boundaries in the debug window to persist them.'); end
    debug_view.clear();
end);
