addon.name = 'parse'
addon.author = 'win'
addon.version = '0.10.0'
addon.desc = 'Packet-based combat damage, damage taken and healing, observed hit rates, fights and DPS.'
local winxiNeeded = 91 -- Organize, switched on in wxi (91)
do
    local ok, version = pcall(require, 'winxi.version')
    local number = ok and type(version) == 'table' and version.Number or 0
    if number < winxiNeeded then
        local message = ('parse needs winxi %d or newer, and addons/libs/winxi is %d: install the newest release of any winxi addon.'):format(winxiNeeded, number)
        print('[parse] ' .. message)
        error(message, 0)
    end
end
require('common')
local imgui = require('imgui')
local ffi = require('ffi')
local bit = require('bit')
local previewData = require('parse_preview')
local columns = require('parse_columns')
local controls = require('parse_controls')
local minimal = require('parse_minimal')
local looks = require('parse_looks')
local jobIcons = require('parse_jobicons')
local views = require('parse_view')
local ws = require('parse_ws')
local wsLive = require('parse_ws_live')
local shell = require('winxi.shell')
local widgets = require('winxi.widgets')
local organize = require('winxi.organize')
local identity = require('parse_identity')
local share = require('parse_share')
local export = require('parse_export')
local names = require('parse_names')
local namesLive = require('parse_names_live')
local detail = require('parse_detail')
local hoverDetails = require('parse_hover')
local tooltip = require('winxi.tooltip')
local fonts = require('winxi.fonts')
local session = require('parse_session').New()
local restore = require('parse_restore')
local historyData = require('parse_history')
local core = require('parse_core')
local dedupe = require('parse_dedupe').New()
local exp = require('winxi.infopanel.exp')
local frequency = tonumber(ashita.time.qpf().q)
local function Now() return tonumber(ashita.time.qpc().q) / frequency end
local chunkSupport = false
if ashita.addons_version and ashita.addons_version >= 4.3 and addon_feature and addon_feature.use_packet_chunks then
    addon.instance:enable_feature(addon_feature.use_packet_chunks)
    chunkSupport = true
end
local app, snapshot, nextRefresh = nil, nil, 0
local resizePending = true
local duplicates = 0
local preview
-- While organizing (wxi's Organize) the windows show the test preview's made-up people, six of them,
-- made the first time it is wanted and kept; only drawn, never reported, recorded or captured.
-- shownSample: whether the snapshot drawn is the test preview's or this sample, not the live encounter.
local organizeSample, shownSample = nil, false
local organizeCount = 6
-- A fight chosen by its number (Showing, /parse fight): this session's only, never saved; nil follows
-- the Showing setting (Overall or Current Fight)
local shownFight = nil
-- The Breakdown window: open, and whose (the row's key, and the name to find them again by)
local detailOpen, detailKey, detailName, detailData = { false }, nil, nil, nil
-- A line waiting for /parse send confirm: { command, line, at }
local pending = nil
local SendWait = 30
-- The full window's row under the mouse this frame (Hover Details)
local fullHover = nil
-- Abilities' names from the game's resources, each looked up once
local labeler = nil
local function Labeler()
    if not labeler then labeler = names.Cache(namesLive.Resolvers(AshitaCore:GetResourceManager())) end
    return labeler
end
local lastWS
local wsTracker = ws.New(function(result, now)
    lastWS = result
    session:WSResult(result, now)
    nextRefresh = 0
end)
local function CancelWS(reason)
    wsTracker.now = Now()
    wsTracker:Finish(reason)
    wsTracker:Clear()
end
local function WSContext()
    return wsLive.Context(AshitaCore:GetMemoryManager(), AshitaCore:GetResourceManager())
end
-- A log looked back at (the History tab, /parse history <n>): shown instead of the live session as the test
-- preview is, never both. { session (parse_history.Load's, every fight of the file), clock (the time it is
-- looked at, its last record's), file, label (when it began, and where), mineSuffix (whose log it is, as
-- a row key's ending) }, or nil for live.
local looking = nil
-- What is drawn from: the test preview, a log looked back at, the organizing sample (drawing, while
-- organizing), or the live session. The samples answer as the session does (parse_preview.Preview), and a
-- log's is a session. Second: whether it is a sample (made-up people).
local function Source(drawing)
    if looking and not preview then return looking.session, false end
    local source = preview
    if source == nil and drawing and organize.IsActive() then
        organizeSample = organizeSample or previewData.Preview(organizeCount)
        source = organizeSample
    end
    return source or session, source ~= nil
end
-- The clock what is shown is looked at by: the preview's end, a log's last record, or now
local function SourceClock(now)
    if preview then return previewData.Duration end
    if looking then return looking.clock end
    return now or Now()
end
-- The fight shown: its number, nil for the overall figures, or false for Current Fight with no fight yet.
-- A fight chosen by number that is no longer kept goes back to Overall.
local function ShownFight(source, sample, now)
    if shownFight then
        local fight = source:Fight(shownFight)
        if fight then return fight.number end
        if not sample then shownFight = nil end
        return nil
    end
    if app.options.showing == 'current' then
        local fight = source:CurrentFight(now)
        return fight and fight.number or false
    end
    return nil
end
local snapshotOptions = {}
local function PrepareDetail()
    detailData = detail.Prepare(snapshot, detailKey, detailName, Labeler(), shownSample)
    detailKey, detailName = detailData.key, detailData.name
end
-- drawing: for a window, which shows the organizing sample while organizing; a report never does
local function Refresh(drawing)
    local options = app.options
    local now = Now()
    session:Tick(now)
    if pending and now - pending.at > SendWait then
        pending = nil
        app:Say('Nothing was sent: 30 seconds went by without /parse send confirm.')
    end
    local source, sample = Source(drawing)
    shownSample = sample
    local history = looking ~= nil and source == looking.session
    local clock = sample and previewData.Duration or history and looking.clock or now
    local measure = views.Measure(options.measure)
    local number = ShownFight(source, sample, clock)
    local o = snapshotOptions
    o.combinePets = options.combinePets[1]
    o.includeSkillchains = measure.key == 'chains' or options.includeSkillchains[1]
    o.ledger, o.categories, o.fight = measure.ledger, measure.categories, number or nil
    if number == false then
        snapshot = { rows = {}, total = 0, duration = 0, running = (history and source or session).core.running, ledger = measure.ledger }
        snapshot.fightLabel, snapshot.fightTitle = views.NoFight, views.NoFight
    else
        snapshot = source:Snapshot(clock, o)
        if number then
            snapshot.fightLabel = views.FightTag(number, snapshot.name)
            snapshot.fightTitle = views.FightTitle(number, snapshot.name)
        end
    end
    snapshot.measure = measure.key
    -- Job Shown, where the Job setting shows jobs (the Breakdown's summary and Hover Details write them)
    snapshot.jobShown = options.job ~= 'off' and options.jobShown or nil
    -- a log looked back at: HISTORY where TEST shows for the preview, and whose row is the player's
    if history then snapshot.marker, snapshot.mineSuffix = 'HISTORY', looking.mineSuffix end
    nextRefresh = now + 0.25
    if detailOpen[1] then PrepareDetail() end
end
-- For a window: the snapshot made afresh every quarter second, and at once as organizing begins or ends
local function RefreshForDrawing()
    local sample = preview ~= nil or (looking == nil and organize.IsActive())
    if not snapshot or Now() >= nextRefresh or sample ~= shownSample then Refresh(true) end
end
-- Exp Per Hour: the minimal view's foot, the level, what is left to the next, and experience and limit
-- points an hour over the last hour, from the
-- server's messages of gains (winxi.infopanel.exp), whatever the encounter is doing. Its words are made
-- afresh once a second (os.clock, as the tracker's own), at once on a gain, and shown only once a gain
-- has been counted; the test preview and the organizing sample show a made-up figure, never recorded.
-- Before the rate: the level and what is left to the next ("Lv 62  /  8,560 to next"), or with limit points
-- being earned what is left to the next merit point; what is left is left out where it cannot be read.
local function ExpLine(figures)
    local words = 'Lv ' .. figures.level
    local left
    if figures.limit then
        left = exp.PointsPerMerit - figures.points
        if left > 0 then words = words .. '  /  ' .. exp.Commas(left) .. ' to merit' end
    else
        left = figures.needed - figures.current
        if figures.needed > 0 and left > 0 then words = words .. '  /  ' .. exp.Commas(left) .. ' to next' end
    end
    return words .. '  /  ' .. exp.Commas(figures.rate) .. ' EXP/h'
end
local expSample = ExpLine({ level = 62, current = 18640, needed = 27200, rate = 7280 })
local expWords, expAt = nil, nil
local function ExpWords(sample)
    if not app.options.minimalExpRate[1] then return nil end
    if sample then return expSample end
    if looking then return nil end -- the live rate is not the log's
    local now = os.clock()
    if expAt == nil or now - expAt >= 1 or now < expAt then
        expAt = now
        local _, counted = exp.Since()
        local figures = counted > 0 and exp.Snapshot(now, 3600) or nil
        expWords = figures and ExpLine(figures) or nil
    end
    return expWords
end
local function ExpCommand(options, args)
    local value = args[3] and args[3]:lower()
    if value == 'reset' then
        exp.Reset()
        expAt = nil
        app:Say('Exp Per Hour begins again from now.')
        return
    end
    if value and value ~= 'on' and value ~= 'off' then app:Say('Use /parse exp [on|off|reset].'); return end
    if value then options.minimalExpRate[1] = value == 'on' else options.minimalExpRate[1] = not options.minimalExpRate[1] end
    app.save()
    app:Say(options.minimalExpRate[1] and 'Exp Per Hour on: shown under the minimal view once you gain experience.' or 'Exp Per Hour off.')
end
local function Test(_, args)
    local value = args[3] and args[3]:lower()
    if value == 'off' or (not value and preview) then
        preview = nil
    else
        local count = value == 'on' and 18 or tonumber(value or '18')
        if not count or count ~= math.floor(count) or count < 1 or count > 18 then
            app:Say('Use /parse test [on|off|1-18].'); return
        end
        if looking then looking, shownFight = nil, nil end -- the preview and a log looked back at never both
        preview = previewData.Preview(count)
        app.options.isVisible[1] = true
    end
    Refresh()
    app:Say(preview and 'TEST preview on. Live recording continues separately.' or 'Test preview off; showing live observations.')
end
local function Change(kind)
    if preview then app:Say('Turn the test preview off before changing the live encounter: /parse test off.'); return end
    if looking then app:Say('Go back to live before changing the live encounter: /parse history off.'); return end
    local now = Now()
    CancelWS('parser control changed')
    if kind == 'reset' then session:Reset(now); duplicates = 0; lastWS = nil; shownFight = nil; pending = nil
    elseif kind == 'pause' then session:Pause(now)
    else session:Resume(now) end
    Refresh()
end
local function UnknownCount()
    local count = 0
    for _, value in pairs(session.core.unknown) do count = count + value end
    return count
end
local function Rate(stat)
    local value = stat and core.Rate(stat)
    return value and ('%.1f%%'):format(value) or '--'
end
-- The report is the overall damage dealt, whatever the windows show
local function Report(_, args)
    local source = preview and preview.core or looking and looking.session.core or session.core
    local snapshot = source:Snapshot(SourceClock(), {
        combinePets = app.options.combinePets[1], includeSkillchains = app.options.includeSkillchains[1] })
    if looking and not preview then app:Say('[HISTORY] The log of ' .. looking.label .. '.') end
    app:Say(('%sObserved damage %d; active encounter %.1fs (%s).'):format(preview and '[TEST] ' or looking and '[HISTORY] ' or '',
        snapshot.total, snapshot.duration, snapshot.running and 'running' or 'paused'))
    for _, row in ipairs(snapshot.rows) do
        app:Say(('%s [%s]: %d, %s DPS, melee %s, ranged %s'):format(row.name, row.key, row.damage,
            row.dps and ('%.1f'):format(row.dps) or '--', columns.Value('melee', row), Rate(row.categories.ranged)))
        app:Say(('  WS count %s; TP-inferred WS hit rate %s; WS unknown %s; magic land %s; resists %s'):format(
            columns.Value('ws_count', row), columns.Value('ws_accuracy', row), columns.Value('ws_unknown', row),
            columns.Value('magic_accuracy', row), columns.Value('magic_resists', row)))
        if args and args[3] == 'detail' then
            local names = {}
            for category in pairs(row.categories) do names[#names + 1] = category end
            table.sort(names)
            for _, category in ipairs(names) do
                local stat = row.categories[category]
                app:Say(('  %s: %d damage, %d hits, %d misses, %d excluded, %d crits'):format(
                    category, stat.damage, stat.hits, stat.misses, stat.excluded, stat.criticals))
            end
        end
    end
    if not preview and not looking then
        app:Say(('Decoded actions %d; unclassified %d; unresolved identities %d; malformed %d; duplicate packets %d.'):format(
            session.diagnostics.packets, UnknownCount(), session.diagnostics.unresolved, session.diagnostics.malformed, duplicates))
        if not session.core.running then app:Say('Recording paused. Use /parse resume, or /parse clear for a new encounter.'); end
        if session.error then app:Say('Last parser error: ' .. session.error) end
        if session.logError then app:Say('The log stopped: ' .. session.logError) end
    end
end
-- A name in one of the addon's folders (made if it is not there) that no file has yet
local function FreshPath(folder, base, extension)
    local directory = addon.path .. folder .. '\\'
    ashita.fs.create_directory(directory)
    local path = directory .. base .. '.' .. extension
    local n = 1
    while true do
        local existing = io.open(path, 'rb')
        if not existing then return path end
        existing:close()
        n = n + 1
        path = ('%s%s-%d.%s'):format(directory, base, n, extension)
    end
end
-- The player's name and zone from memory, or nil where they cannot be read
local function MyName()
    local ok, name = pcall(function() return AshitaCore:GetMemoryManager():GetParty():GetMemberName(0) end)
    return ok and type(name) == 'string' and name ~= '' and name or nil
end
local function MyZone()
    local ok, zone = pcall(function() return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0) end)
    zone = ok and tonumber(zone) or nil
    return zone and zone > 0 and zone or nil
end
-- The zone arrived in, from a zone-in packet (0x00A): ZoneNo at 0x30, after the position head (the
-- server's s2c/0x00a_login.h); nil where the packet is too short
local function PacketZone(data)
    local zone = wsLive.U32(data, 0x30)
    return zone and zone > 0 and zone < 65536 and zone or nil
end
-- Keep A Log: the session asks for the file at the first packet it records (parse_session, The log).
-- Its name says when it began and whose it is (parse_restore.LogBase); the zone it begins with is
-- read afresh as it is made.
-- ownLogs: the logs made or carried on since parse loaded (their names), which a restore never reads
-- and Keep Logs For never removes
local ownLogs = {}
local logsFolder = addon.path .. 'logs\\'
local function OpenLog()
    local path = FreshPath('logs', restore.LogBase(os.date('%Y%m%d-%H%M%S'), MyName()), 'txt')
    local file, why = io.open(path, 'wb')
    if file then file:setvbuf('full', 65536); ownLogs[path:sub(#logsFolder + 1)] = true end
    session.zone = MyZone() or session.zone
    return file, why
end
local function KeepLog(on)
    if on then
        session.logError = nil
        session.logOpen = OpenLog
    else
        session:EndLog(Now())
        session.logOpen = nil
    end
end
local function LogCommand(options, args)
    local word = args[3] and args[3]:lower()
    if word == 'on' or word == 'off' then options.keepLog[1] = word == 'on'
    elseif word == nil then options.keepLog[1] = not options.keepLog[1]
    else app:Say('Use /parse log [on|off].'); return end
    KeepLog(options.keepLog[1]); app.save()
    app:Say(options.keepLog[1] and 'Keeping a log of what is read, in the logs folder.' or 'No log is kept.')
end
-- The names of the files in the logs folder
local function LogFiles()
    local ok, files = pcall(ashita.fs.get_directory, logsFolder, '.*\\.txt')
    return ok and type(files) == 'table' and files or {}
end
-- The newest log not of this load's making and not, by its name, another character's, or nil
local function NewestLog()
    local name = restore.Newest(LogFiles(), MyName(), ownLogs)
    return name and logsFolder .. name or nil
end
-- Keep Logs For: the logs older than the choice removed (never one of this load's)
local function RemoveOldLogs()
    for _, name in ipairs(restore.TooOld(LogFiles(), app.options.keepLogsFor, os.time(), ownLogs)) do
        os.remove(logsFolder .. name)
    end
end
-- Exp Per Hour carried on after a restore: the log's gains of the last hour (P records of 0x02D, on
-- the record clock as it is now) counted again at their times on the tracker's clock (os.clock), its
-- start the log's first gain; only where nothing has been counted since parse loaded
local function RestoreExp(packets, now)
    local _, counted = exp.Since()
    if counted > 0 then return end
    local offset, begun = os.clock() - now, false
    for _, record in ipairs(packets) do
        if record.id == 0x02D then
            if not begun then exp.Reset(record.time + offset); begun = true end
            if now - record.time < 3600 then exp.Packet(record.id, record.data, record.time + offset) end
        end
    end
    expAt = nil
end
local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds >= 3600 then return ('%d:%02d:%02d'):format(seconds / 3600, seconds / 60 % 60, seconds % 60) end
    return ('%d:%02d'):format(seconds / 60, seconds % 60)
end
-- Restore: the totals, fights and clock as the last log left them (parse_restore). auto: at load, on
-- its own, which does it only for a log of this character's that ended a short while ago, and says
-- nothing where there is none; /parse restore takes the last log however old. Once for each load.
local restored, restoreDue = false, true
local function Restore(auto)
    local function say(text) if not auto then app:Say(text) end end
    if restored then say('Already restored since parse loaded.'); return end
    if preview then say('Turn the test preview off before restoring: /parse test off.'); return end
    if looking then say('Go back to live before restoring: /parse history off.'); return end
    if session.file then say('Close the capture before restoring: /parse capture off.'); return end
    local path = NewestLog()
    if not path then say('There is no log to restore from.'); return end
    local source = io.open(path, 'rb')
    local text = source and source:read('*a')
    if source then source:close() end
    local data, why = restore.Read(text)
    if not data then say('The last log cannot be restored: ' .. tostring(why) .. '.'); return end
    local mine = MyName()
    if data.me and mine and data.me ~= mine then say(('The last log is %s\'s.'):format(data.me)); return end
    local now, wall = Now(), os.time()
    local age = restore.Age(data, wall)
    if auto and (age > restore.Recent or age < -restore.ClockSlack) then return end
    local shift, same = restore.Shift(data, now, wall)
    -- The log is carried on in its own file where its clock is still the one running
    session:EndLog(now)
    local file
    if same and data.whole and app.options.keepLog[1] then
        file = io.open(path, 'ab')
        if file then file:setvbuf('full', 65536); ownLogs[path:sub(#logsFolder + 1)] = true end
    end
    CancelWS('restored from a log')
    session.zone = MyZone() or session.zone
    restore.Apply(session, data, now, shift, file)
    RestoreExp(data.packets, now)
    restored, duplicates, lastWS, shownFight, pending = true, 0, nil, nil, nil
    Refresh()
    app:Say(('Restored %s of fighting from the log that ended %s ago%s /parse clear starts afresh.'):format(
        Clock(session.core:Duration(now)), Clock(age), session.core.running and '.' or '; recording is paused, as it was (/parse resume).'))
end
-- At load: tried at the first frame your character is known, and only before anything is recorded
local function RestoreAtLoad()
    local mine = AshitaCore:GetMemoryManager():GetParty():GetMemberName(0)
    if not mine or mine == '' then return end
    restoreDue = false
    session.zone = MyZone() or session.zone
    RemoveOldLogs()
    if session.core.event_count > 0 or session.core.other_count > 0 or session.log then return end
    Restore(true)
end
local function Capture(_, args)
    local name = args[3]
    if not name or name == 'off' then
        CancelWS('capture ended before TP observation')
        session:EndCapture(Now()); app:Say('Capture off.'); return
    end
    if preview then app:Say('Turn the test preview off before starting a capture: /parse test off.'); return end
    if looking then app:Say('Go back to live before starting a capture: /parse history off.'); return end
    if not name:match('^[%w_-]+$') or #name > 64 then app:Say('Use a capture name of 1-64 letters, numbers, underscores or hyphens.'); return end
    local directory = addon.path .. 'captures\\'
    ashita.fs.create_directory(directory)
    local path = directory .. name .. '.txt'
    local existing = io.open(path, 'rb')
    if existing then existing:close(); app:Say('That capture exists; choose another name.'); return end
    local file, err = io.open(path, 'wb')
    if not file then app:Say('Cannot capture: ' .. tostring(err)); return end
    CancelWS('new capture')
    session:StartCapture(file, Now())
    duplicates = 0; Refresh()
    app:Say(session.file and ('New encounter; capturing packets and identities to ' .. path) or ('Capture failed: ' .. tostring(session.error)))
end
local function WSProfile(options, args)
    if args[3] == 'off' then options.wsProfiles = {}; CancelWS('profiles disabled'); app.save(); app:Say('WS TP profiles cleared.'); return end
    local id = tonumber(args[3])
    local profile = { base = tonumber(args[4]), store = tonumber(args[5]), attempts = tonumber(args[6]) }
    if not id or id ~= math.floor(id) or id < 1 or id > 191 or not ws.Valid(profile) then
        app:Say('Usage: /parse wsprofile <WS ID 1-191> <first-hit TP after Store TP> <total Store TP %> <known attempts 1-8>, or wsprofile off.'); return
    end
    options.wsProfiles[tostring(id)] = profile
    CancelWS('profile changed'); app.save()
    app:Say('Experimental WS TP profile saved. Single weapon only; assumes the exact attempt count, no multi-attacks, no Save/Conserve TP. Invalid samples stay unknown.')
end
-----------------------------------------------------------------------------------------------------
-- Measures, fights, the Breakdown window, sending and export
-----------------------------------------------------------------------------------------------------
local function SetMeasure(options, key)
    options.measure = key
    app.save()
    Refresh()
end
-- The fight a word names, from what is shown (the preview's while it is on): 'current', 'last' or a
-- number. Returns the fight, or nil and why not.
local function NamedFight(word)
    local source = Source(false)
    local now = SourceClock()
    if word == 'current' then
        local fight = source:CurrentFight(now)
        if not fight then return nil, 'There has been no fight since the last clear.' end
        return fight
    end
    if word == 'last' then
        local fight = source:LastFight(now)
        if not fight then return nil, 'No fight has ended since the last clear.' end
        return fight
    end
    local number = tonumber(word)
    if not number or number ~= math.floor(number) then return nil, nil end
    local fight = source:Fight(number)
    if not fight then return nil, ('Fight %d is not kept: /parse fights lists those that are.'):format(number) end
    return fight
end
local function ShowFight(options, word)
    word = word and word:lower()
    if word == 'overall' or word == 'current' then
        options.showing, shownFight = word, nil
        app.save()
        Refresh()
        return
    end
    local fight, why = NamedFight(word)
    if not fight then
        app:Say(why or 'Use /parse fight overall, current, last or a fight\'s number.')
        return
    end
    -- one fight is for now only; the setting goes back to Overall for when it is gone
    options.showing, shownFight = 'overall', fight.number
    app.save()
    Refresh()
end
local function FightLine(fight)
    return ('%d  %s  %s  %s%s'):format(fight.number, fight.name, views.Time(fight.duration),
        views.Thousands(fight.damage), fight.open and '  (going on)' or '')
end
local function ListFights()
    local source = Source(false)
    local list = source:Fights(SourceClock())
    if #list == 0 then app:Say('No fights since the last clear.'); return end
    app:Say(('%s%d fight%s kept (number, name, length, damage dealt):'):format(preview and '[TEST] ' or looking and '[HISTORY] ' or '', #list, #list == 1 and '' or 's'))
    for _, fight in ipairs(list) do app:Say('  ' .. FightLine(fight)) end
end
-- The Showing dropdown's choices: Overall, Current Fight, then the fights kept, newest first. Made again
-- at most four times a second, and as the list opens.
local fightChoices, fightChoicesAt = nil, -1
local function FightChoices()
    local now = Now()
    if fightChoices and now - fightChoicesAt < 0.25 then return fightChoices end
    local choices = { { key = 'overall', label = 'Overall' }, { key = 'current', label = 'Current Fight' } }
    local list = Source(false):Fights(SourceClock(now))
    for i = #list, 1, -1 do choices[#choices + 1] = { key = list[i].number, label = FightLine(list[i]) } end
    fightChoices, fightChoicesAt = choices, now
    return choices
end
local function FreshChoices() fightChoicesAt = -1; return FightChoices() end
-- The row of the player (the preview's stand-in for them) in what is shown
local function MyRow()
    if not snapshot then Refresh() end
    if shownSample then return snapshot.rows[views.PreviewMine] end
    local suffix = snapshot.mineSuffix or views.MineSuffix(AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0))
    for _, row in ipairs(snapshot.rows) do
        if views.IsMine(row.key, suffix) then return row end
    end
    return nil
end
-- A row by name: the whole name, or the start of only one
local function FindRow(query)
    query = query:lower()
    local found = {}
    for _, row in ipairs(snapshot.rows) do
        local name = tostring(row.name):lower()
        if name == query then return row end
        if name:sub(1, #query) == query then found[#found + 1] = row end
    end
    if #found == 1 then return found[1] end
    if #found == 0 then return nil, ('No one in what is shown is called %s.'):format(query) end
    local list = {}
    for i = 1, math.min(#found, 6) do list[i] = found[i].name end
    return nil, ('%s could be %s.'):format(query, table.concat(list, ', '))
end
local function OpenDetail(key, name)
    detailKey, detailName = key, name
    detailOpen[1] = true
    Refresh()
end
local function Detail(_, args)
    Refresh()
    local query = table.concat(args, ' ', 3)
    local row, why
    if query == '' then
        row = MyRow()
        why = 'You are not in what is shown: give a name, /parse detail <name>.'
    else
        row, why = FindRow(query)
    end
    if not row then app:Say(why); return end
    if detailOpen[1] and detailKey == row.key then detailOpen[1] = false; return end
    OpenDetail(row.key, row.name)
end
local channels = { party = { '/p', 'the party' }, ls = { '/l', 'the linkshell' }, ls2 = { '/l2', 'linkshell 2' } }
local function Queue(command, line)
    AshitaCore:GetChatManager():QueueCommand(1, command .. ' ' .. line)
end
local function Send(options, args)
    local word = args[3] and args[3]:lower()
    if word == 'confirm' then
        if not pending then app:Say('There is nothing waiting to be sent.'); return end
        local waiting = pending
        pending = nil
        if Now() - waiting.at > SendWait then app:Say('Nothing was sent: that was more than 30 seconds ago.'); return end
        Queue(waiting.command, waiting.line)
        app:Say('Sent to ' .. waiting.to .. '.')
        return
    end
    local channel = channels[word]
    if not channel then app:Say('Use /parse send party, ls or ls2, then /parse send confirm.'); return end
    if preview then app:Say('The test preview is never sent: /parse test off first.'); return end
    if looking then app:Say('A log looked back at is never sent: /parse history off first.'); return end
    Refresh()
    if #snapshot.rows == 0 or snapshot.total <= 0 then app:Say('Nothing is recorded in what is shown, so nothing was sent.'); return end
    local label = snapshot.name or 'overall'
    if snapshot.measure == 'chains' then label = label .. ' chains' end
    local line = share.Line(snapshot, label, 'dps')
    app:Say(('To %s: %s'):format(channel[2], line))
    if options.askBeforeSending[1] then
        pending = { command = channel[1], line = line, at = Now(), to = channel[2] }
        app:Say('Type /parse send confirm within 30 seconds to send it. Any other /parse command cancels it.')
    else
        Queue(channel[1], line)
    end
end
-- The exports folder, and a name in it not yet taken
local function ExportPath(which, extension)
    return FreshPath('exports', ('parse-%s-%s'):format(os.date('%Y%m%d-%H%M%S'), which), extension)
end
local function Export(options, args)
    if preview then app:Say('The test preview is never exported: /parse test off first.'); return end
    local format, which = 'csv', nil
    for i = 3, 4 do
        local word = args[i] and args[i]:lower()
        if word == 'csv' or word == 'json' then format = word
        elseif word then which = word end
    end
    local number
    if which == nil then
        Refresh()
        number = snapshot.fight
        if snapshot.fightLabel == views.NoFight then app:Say('There has been no fight since the last clear.'); return end
    elseif which ~= 'overall' then
        local fight, why = NamedFight(which)
        if not fight then app:Say(why or 'Use /parse export [csv|json] [overall|current|last|<fight number>].'); return end
        number = fight.number
    end
    local data = export.Data(looking and looking.session or session, SourceClock(), { fight = number, combinePets = options.combinePets[1],
        includeSkillchains = options.includeSkillchains[1], resolvers = namesLive.Resolvers(AshitaCore:GetResourceManager()) })
    if not data then app:Say('That fight is no longer kept.'); return end
    local text = format == 'json' and export.JSON(data) or export.CSV(data)
    local path = ExportPath((looking and 'history-' or '') .. (number and ('fight' .. number) or 'overall'), format)
    local file, err = io.open(path, 'wb')
    if not file then app:Say('Cannot export: ' .. tostring(err)); return end
    local ok, writeErr = file:write(text)
    file:close()
    if not ok then app:Say('Cannot export: ' .. tostring(writeErr)); return end
    app:Say(('Exported %s to %s'):format(number and views.FightTitle(number, data.name) or 'the overall figures', path))
end
-----------------------------------------------------------------------------------------------------
-- History: the logs listed, compared and looked back at (parse_history). The summaries are kept in
-- logs/history.idx; the folder is listed and the sizes read when the History section opens and on
-- Refresh, never at other times, and the logs not yet summarised are read one a frame while it is open.
-----------------------------------------------------------------------------------------------------
local historyIndexPath = logsFolder .. historyData.IndexName
-- index: { [file] = entry } (nil until first wanted); queue: { name, order } to summarise, newest first;
-- changed: not yet written since it changed; list: the entries listed, and characters: whose logs there
-- are and the Character dropdown's choices (made again when list is nil); done: summarised since the last scan; picked: the files ticked
-- to compare (two at most)
local history = { index = nil, queue = {}, changed = false, list = nil, characters = {}, done = 0, picked = {} }
-- the frame number, and the last frame the History section was drawn (to know when it opens)
local frameNumber, historyDrawn = 0, -10
local zoneNames = {}
local function ZoneName(id)
    local name = zoneNames[id]
    if name == nil then
        local ok, found = pcall(function() return AshitaCore:GetResourceManager():GetString('zones.names', id) end)
        name = ok and type(found) == 'string' and found ~= '' and found or ('Zone %d'):format(id)
        zoneNames[id] = name
    end
    return name
end
local function ReadText(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local text = file:read('*a')
    file:close()
    return text
end
local function HistoryIndex()
    if not history.index then history.index = historyData.Decode(ReadText(historyIndexPath)) end
    return history.index
end
local function WriteHistoryIndex()
    if not history.changed then return end
    history.changed = false
    ashita.fs.create_directory(logsFolder)
    local file = io.open(historyIndexPath, 'wb')
    if not file then return end
    file:write(historyData.Encode(history.index))
    file:close()
end
local function FileSize(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local size = file:seek('end')
    file:close()
    return size
end
-- The folder listed afresh: entries whose file is gone dropped, and the logs not summarised as they are now
-- (the one being written too, written out first) queued
local function ScanHistory()
    local index = HistoryIndex()
    session:FlushLog(Now())
    local files, queue = {}, {}
    for _, name in ipairs(LogFiles()) do
        local log = restore.LogName(name)
        if log then
            files[#files + 1] = name
            local size = FileSize(logsFolder .. name)
            if size and not historyData.Fresh(index, name, size) then queue[#queue + 1] = { name = name, order = log.order } end
        end
    end
    table.sort(queue, function(a, b) return a.order > b.order end)
    if historyData.Prune(index, files) > 0 then history.changed = true end
    history.queue, history.list, history.done = queue, nil, 0
    if #queue == 0 then WriteHistoryIndex() end
end
-- One log of the queue summarised; the index written when the queue is empty, and every 20 on the way
local function HistoryStep()
    local item = table.remove(history.queue, 1)
    if not item then return end
    local text = ReadText(logsFolder .. item.name)
    local entry, why
    if text then entry, why = historyData.Summary(text, item.name) end
    entry = entry or historyData.Failed(item.name, text and #text or 0, why)
    entry.size = text and #text or 0
    history.index[item.name] = entry
    history.changed, history.list, history.done = true, nil, history.done + 1
    if #history.queue == 0 or history.done % 20 == 0 then WriteHistoryIndex() end
end
-- The character the list is for: nil for all (and while only one has logs)
local function HistoryCharacter(characters)
    local chosen = app.options.historyCharacter
    if #characters < 2 or chosen == '' then return nil end
    return chosen
end
local function HistoryList()
    if not history.list then
        local index = HistoryIndex()
        history.characters = historyData.Characters(index)
        history.choices = { { key = '', label = 'All' } }
        for _, name in ipairs(history.characters) do history.choices[#history.choices + 1] = { key = name, label = name } end
        history.list = historyData.List(index, HistoryCharacter(history.characters))
    end
    return history.list
end
-- An entry's cells, made once (an entry is made afresh when its log is summarised again); drawn: as imgui
-- writes them, a percent sign doubled (imgui.Text takes a format)
local function Escaped(text) return (text:gsub('%%', '%%%%')) end
local function HistoryCells(entry, drawn)
    if not entry.cells then
        entry.cells = historyData.Cells(entry, ZoneName)
        entry.drawn = {}
        for i, cell in ipairs(entry.cells) do entry.drawn[i] = Escaped(cell) end
    end
    return drawn and entry.drawn or entry.cells
end
local function HistoryLabel(entry)
    return ('%s, %s'):format(os.date('%Y-%m-%d %H:%M', entry.began), historyData.Zone(entry, ZoneName))
end
local function BackToLive(quiet)
    if not looking then return end
    looking, shownFight = nil, nil
    Refresh()
    if not quiet then app:Say('Showing live observations again.') end
end
-- A log looked back at, in place of the live session (and the test preview, which it ends)
local function ShowHistory(entry)
    session:FlushLog(Now())
    local data, why = historyData.Load(ReadText(logsFolder .. entry.file))
    if not data then app:Say(('The log %s cannot be shown: %s.'):format(entry.file, tostring(why or 'it cannot be read'))); return end
    preview = nil
    looking = { session = data.session, clock = data.clock, file = entry.file, label = HistoryLabel(entry),
        mineSuffix = views.MineSuffix(data.meId) }
    shownFight = nil
    app.options.isVisible[1] = true
    Refresh()
    app:Say(('HISTORY: showing the log of %s. Live recording continues separately; /parse history off goes back to live.'):format(looking.label))
end
-- /parse history: lists the logs (every one summarised first, which may take a moment), shows one by its
-- number in the list, or goes back to live
local function HistoryCommand(_, args)
    local word = args[3] and args[3]:lower()
    if word == 'off' or word == 'live' then
        if not looking then app:Say('Live observations are showing.') else BackToLive() end
        return
    end
    local number = tonumber(word)
    if word and (not number or number ~= math.floor(number) or number < 1) then app:Say('Use /parse history [<number>|off].'); return end
    ScanHistory()
    while #history.queue > 0 do HistoryStep() end
    local list = HistoryList()
    if number then
        local entry = list[number]
        if not entry then app:Say(('There is no log %d: /parse history lists them.'):format(number)); return end
        ShowHistory(entry)
        return
    end
    if #list == 0 then app:Say('There are no logs to look back at.'); return end
    app:Say(('%d log%s, newest first (number, began, job, zone, length, fights, party damage, my DPS):'):format(#list, #list == 1 and '' or 's'))
    for i, entry in ipairs(list) do
        local cells = HistoryCells(entry)
        app:Say(('  %d  %s  %s%s  %s  %s  %s  %s%s'):format(i, cells[1], cells[2] ~= '' and (cells[2] .. '  ') or '', cells[3], cells[4], cells[5], cells[6], cells[7],
            looking and looking.file == entry.file and '  (shown)' or ''))
    end
    app:Say('/parse history <number> shows one in place of live; /parse history off goes back.')
end
local historyFlags = nil
local function DrawHistoryTable(list)
    local fontSize = imgui.GetFontSize()
    historyFlags = historyFlags or bit.bor(ImGuiTableFlags_ScrollY, ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg,
        ImGuiTableFlags_BordersInnerV, ImGuiTableFlags_BordersOuterV)
    local height = (math.min(#list, 12) + 1) * (fontSize + 6) + 4
    local clicked = nil
    if imgui.BeginTable('##parse.history.list', #historyData.Columns + 1, historyFlags, { 0, height }) then
        imgui.TableSetupScrollFreeze(0, 1)
        imgui.TableSetupColumn('Compare', ImGuiTableColumnFlags_WidthFixed)
        for _, column in ipairs(historyData.Columns) do imgui.TableSetupColumn(column.label, ImGuiTableColumnFlags_WidthFixed) end
        imgui.TableHeadersRow()
        local picked = history.picked
        for i, entry in ipairs(list) do
            imgui.TableNextRow()
            imgui.TableSetColumnIndex(0)
            local ticked = picked[1] == entry.file or picked[2] == entry.file
            imgui.BeginDisabled(not ticked and #picked >= 2)
            local box = { ticked }
            if imgui.Checkbox('##parse.history.pick.' .. i, box) then
                if box[1] then picked[#picked + 1] = entry.file
                else for j = #picked, 1, -1 do if picked[j] == entry.file then table.remove(picked, j) end end end
            end
            imgui.EndDisabled()
            local shown = looking and looking.file == entry.file
            for index, cell in ipairs(HistoryCells(entry, true)) do
                imgui.TableSetColumnIndex(index)
                if shown then imgui.TextColored(app.options.minimalMineColor, cell) else imgui.Text(cell) end
                if not clicked and imgui.IsItemClicked and imgui.IsItemClicked(0) then clicked = entry end
            end
        end
        imgui.EndTable()
    end
    return clicked
end
local function DrawCompare()
    local index = HistoryIndex()
    local a, b = index[history.picked[1] or ''], index[history.picked[2] or '']
    if not a or not b or a.error or b.error then
        widgets.Note('Tick two logs in the list to compare them.')
        return
    end
    -- the older on the left, so the difference is what changed since; worked out once for the pair
    if a.began > b.began then a, b = b, a end
    local compared = history.compared
    if not compared or compared.a ~= a or compared.b ~= b then
        compared = { a = a, b = b, rows = historyData.Compare(a, b),
            aLabel = 'A: ' .. os.date('%Y-%m-%d %H:%M', a.began), bLabel = 'B: ' .. os.date('%Y-%m-%d %H:%M', b.began) }
        for _, row in ipairs(compared.rows) do
            row.aText, row.bText, row.differenceText = Escaped(row.aText), Escaped(row.bText), Escaped(row.differenceText)
        end
        history.compared = compared
    end
    if imgui.BeginTable('##parse.history.compare', 4, bit.bor(ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg, ImGuiTableFlags_BordersInnerV)) then
        imgui.TableSetupColumn('Figure', ImGuiTableColumnFlags_WidthFixed)
        imgui.TableSetupColumn(compared.aLabel, ImGuiTableColumnFlags_WidthFixed)
        imgui.TableSetupColumn(compared.bLabel, ImGuiTableColumnFlags_WidthFixed)
        imgui.TableSetupColumn('Difference', ImGuiTableColumnFlags_WidthFixed)
        imgui.TableHeadersRow()
        for _, row in ipairs(compared.rows) do
            imgui.TableNextRow()
            imgui.TableSetColumnIndex(0); imgui.Text(row.label)
            imgui.TableSetColumnIndex(1); imgui.Text(row.aText)
            imgui.TableSetColumnIndex(2); imgui.Text(row.bText)
            imgui.TableSetColumnIndex(3); imgui.Text(row.differenceText)
        end
        imgui.EndTable()
    end
end
local function DrawHistory(options)
    if widgets.Header('Logs', true) then
        -- opened (the tab chosen, the section opened, or the settings opened): the folder read afresh
        if historyDrawn < frameNumber - 1 then ScanHistory() end
        historyDrawn = frameNumber
        HistoryStep()
        if widgets.Action('Refresh', 'Reads the logs folder again, the log being written too.', 'Refresh##parse.history.refresh') then ScanHistory() end
        if looking and widgets.Action('Back To Live', 'Shows what is being recorded now in place of the log.', 'Back To Live##parse.history.live') then BackToLive() end
        local list = HistoryList()
        local characters = history.characters
        if #characters > 1 then
            local choices = history.choices
            local chosen = widgets.Dropdown('Character', 'Whose logs are listed.', choices, options.historyCharacter, '##parse.history.character',
                { onOpen = function() return choices end })
            if chosen then options.historyCharacter = chosen; history.list = nil; app.save() end
        end
        if #history.queue > 0 then widgets.Note(('Reading logs: %d left.'):format(#history.queue)) end
        list = HistoryList()
        if #list == 0 then
            if #history.queue == 0 then widgets.Note('There are no logs yet: Keep A Log, in the Fights tab, writes one each time you play.') end
        else
            local clicked = DrawHistoryTable(list)
            if clicked then
                if looking and looking.file == clicked.file then BackToLive() else ShowHistory(clicked) end
            end
        end
    else
        historyDrawn = -10
    end
    if widgets.Header('Compare') then DrawCompare() end
    if looking then
        widgets.Status('Showing the log of ' .. looking.label .. ' (HISTORY); live recording continues behind it.')
    else
        widgets.Status('Showing live observations. Click a log to look back at it.')
    end
end
local measureSentence = 'What the lists count: damage dealt, damage taken, healing, or skillchains and magic bursts alone. /parse measure switches it too.'
local function DrawMeasure(options, id)
    local chosen = widgets.Dropdown('Measure', measureSentence, views.Measures, options.measure, id)
    if chosen then SetMeasure(options, chosen) end
end
local function DrawFights(options)
    if widgets.Header('Fights', true) then
        DrawMeasure(options, '##parse.fights.measure')
        local choices = FightChoices()
        local chosen = widgets.Dropdown('Showing', 'Everything since the last clear, the fight going on (or the last one), or one fight kept. /parse fight switches it too.',
            choices, shownFight or options.showing, '##parse.fights.showing', { onOpen = FreshChoices })
        if chosen then ShowFight(options, tostring(chosen)) end
        if widgets.Slider('Fight Ends After', 'A fight ends when no one has fought for this long, or when every enemy in it is defeated.',
            options.fightTimeout, 10, 120, '##parse.fights.timeout', widgets.Seconds) then
            session.fightTimeout = options.fightTimeout[1]; app.save()
        end
        if widgets.Slider('Fights Kept', 'How many ended fights are kept to look back at.', options.fightsKept, 5, 50, '##parse.fights.kept') then
            session.fightsKept = options.fightsKept[1]; app.save()
        end
    end
    if widgets.Header('Sharing') then
        if widgets.Check('Ask Before Sending', 'Shows the line in your log first; /parse send confirm then sends it.', options.askBeforeSending, '##parse.fights.ask') then app.save() end
        if widgets.Action('Export CSV', 'Writes what is shown to a spreadsheet file in the exports folder. /parse export does it too.', 'Export##parse.fights.csv') then
            Export(options, { '/parse', 'export', 'csv' })
        end
        if widgets.Action('Export JSON', 'Writes what is shown to a JSON file in the exports folder. /parse export json does it too.', 'Export##parse.fights.json') then
            Export(options, { '/parse', 'export', 'json' })
        end
        if widgets.Check('Keep A Log', 'Writes every combat message read to a file in the logs folder, one for each time you play.', options.keepLog, '##parse.fights.log') then
            KeepLog(options.keepLog[1]); app.save()
        end
        local keep = widgets.Dropdown('Keep Logs For', 'Older logs are removed when parse loads.', restore.KeepChoices,
            options.keepLogsFor, '##parse.fights.keeplogs')
        if keep then options.keepLogsFor = keep; app.save() end
        if session.logError then widgets.Status('The log stopped: ' .. session.logError) end
    end
    local open = session:OpenFight()
    widgets.Status(('%d ended fight%s kept%s.'):format(#session.fights, #session.fights == 1 and '' or 's',
        open and ('; fight %d going on'):format(open.number) or ''))
end
local function DrawColumnEditor(options)
    imgui.TextDisabled('Top to bottom here = left to right in the table.')
    for index, key in ipairs(options.columnOrder) do
        local shown = { options.columnShown[key] }
        if imgui.Checkbox(columns.Definitions[key].label .. '##parse.column.' .. key, shown) then
            options.columnShown[key] = shown[1]
            app.save()
        end
        imgui.SameLine()
        imgui.BeginDisabled(index == 1)
        local up = imgui.SmallButton('Up##parse.column.' .. key)
        imgui.EndDisabled()
        imgui.SameLine()
        imgui.BeginDisabled(index == #options.columnOrder)
        local down = imgui.SmallButton('Down##parse.column.' .. key)
        imgui.EndDisabled()
        if (up and columns.Move(options, index, -1)) or (down and columns.Move(options, index, 1)) then
            app.save()
            break -- render the new order on the next frame
        end
    end
    if imgui.SmallButton('Reset columns##parse.columns.reset') then
        options.columnOrder, options.columnShown = columns.DefaultOrder(), columns.DefaultShown()
        app.save()
    end
end
-- The look chosen: view, and lastMinimal for /parse minimal to go back to
local function SetView(options, view)
    options.view = view
    if view ~= 'full' then options.lastMinimal = view end
    app.save()
end
-- The Job setting and Job Shown (either may be nil, to keep it as it is)
local function SetJob(options, display, shown)
    if display then options.job = display end
    if shown then options.jobShown = shown end
    app.save()
    Refresh()
end
local jobSaid = { off = 'Jobs are not shown.', icon = 'Jobs are shown as icons.', text = 'Jobs are shown as words.',
    both = 'Jobs are shown as icons and words.' }
local function JobCommand(options, args)
    local word = args[3] and args[3]:lower()
    if views.ValidJob(word) then SetJob(options, word); app:Say(jobSaid[word]); return end
    if word == 'main' or word == 'sub' then
        SetJob(options, nil, word == 'main' and 'main' or 'both')
        app:Say(word == 'main' and 'The main job alone is shown.' or 'The main and support jobs are shown.')
        return
    end
    app:Say('Use /parse job off, icon, text or both, or /parse job main or sub.')
end
local themeSentence = 'How the damage list looks: a minimal look, or Full Window, the table. /parse theme switches it too.'
local function DrawTheme(options, id)
    local chosen = widgets.Dropdown('Theme', themeSentence, views.Views, options.view, id)
    if chosen then SetView(options, chosen) end
end
local function DrawMinimalSettings(options)
    if widgets.Header('Look', true) then
        DrawTheme(options, '##parse.minimal.view')
        if options.view ~= 'plain' and options.view ~= 'full' then
            if widgets.Color('Your Row Colour', 'The colour of your own name, DPS and bar, so you can find yourself.', options.minimalMineColor, '##parse.minimal.mineColor') then app.save() end
        end
        if options.view == 'bars' then
            if widgets.Slider('Bar Opacity', 'How dark the bar behind each name is.', options.minimalBarOpacity, 20, 80, '##parse.minimal.barOpacity', widgets.Percent) then app.save() end
        end
    end
    if widgets.Header('Minimal overlay') then
        if imgui.SliderFloat('Text opacity##parse.minimal', options.minimalOpacity, 0.2, 1, '%.2f') then app.save() end
        if imgui.SliderInt('Rows##parse.minimal', options.minimalRows, 1, 18) then app.save() end
        if widgets.FontFile(options, 'minimalFontFile', '##parse.minimal.fontFile', { tooltip = 'The overlay\'s font: Theme Font follows Winxi Theme, or one of C:\\Windows\\Fonts.' }) then app.save() end
        if widgets.FontSize(options, 'minimalFontSize', '##parse.minimal.fontSize', { min = 10, max = 18, tooltip = 'How large the overlay\'s text is, in pixels.' }) then app.save() end
        imgui.TextDisabled('The dark edge round the text is Winxi Theme\'s Text Outline, in wxi.')
        if widgets.Lock(options.minimalLocked, '##parse.minimal.locked') then app.save() end
        local growFrom = widgets.GrowFrom(options.minimalGrowFrom)
        if growFrom then options.minimalGrowFrom = growFrom; app.save() end
        if imgui.SliderInt('Name width##parse.minimal', options.minimalNameWidth, 60, 220) then app.save() end
        if imgui.SliderInt('Row spacing##parse.minimal', options.minimalRowSpacing, 0, 6) then app.save() end
        imgui.TextDisabled('Stats (left to right; independent of Full View)')
        for _, stat in ipairs(minimal.Stats) do
            if imgui.Checkbox(columns.Definitions[stat.key].label .. '##parse.minimal', options[stat.option]) then app.save() end
        end
        imgui.TextWrapped('Melee and Ranged are hit rates. WS Hit % (TP) is experimental and requires a WS TP profile; unavailable rates show --.')
        for _, item in ipairs({
            { 'Encounter summary', 'minimalSummary' },
            { 'Rank numbers', 'minimalRanks' }, { 'Compact numbers (K / M)', 'minimalCompact' },
            { 'Show remaining actor count', 'minimalMore' }, { 'Exp Per Hour', 'minimalExpRate' },
            { 'Hide when empty', 'minimalHideEmpty' },
        }) do
            if imgui.Checkbox(item[1] .. '##parse.minimal', options[item[2]]) then app.save() end
        end
        imgui.TextWrapped('No background, border, title or grid. Drag the text to move while unlocked. Unlock here to move a click-through overlay. Full View settings are independent.')
    end
end
local function DrawSettings(options)
    if widgets.Header('Encounter', true) then
        DrawTheme(options, '##parse.view')
        DrawMeasure(options, '##parse.measure')
        if widgets.Check('Hover Details', 'Shows a person\'s full figures when the mouse rests on their name.', options.hoverDetails, '##parse.hoverDetails') then app.save() end
        local job = widgets.Dropdown('Job', 'Shows each person\'s job beside their name. /parse job switches it too.', views.JobDisplays, options.job, '##parse.job')
        if job then SetJob(options, job) end
        if options.job ~= 'off' then
            local shown = widgets.Dropdown('Job Shown', 'The main job alone, or with the support job after it.', views.JobShownChoices, options.jobShown, '##parse.jobShown')
            if shown then SetJob(options, nil, shown) end
        end
        widgets.Label('Combine Pets')
        if imgui.Checkbox('##parse.pets', options.combinePets) then app.save(); Refresh() end
        widgets.Label('Include Skillchains')
        if imgui.Checkbox('##parse.sc', options.includeSkillchains) then app.save(); Refresh() end
        if imgui.SmallButton(preview and 'Stop test preview' or 'Test 18 people') then Test(nil, {}) end
        imgui.TextWrapped('Grouping changes the view, not the observations. DPS uses one shared encounter clock; pauses are excluded. Zoning pauses recording.')
        if imgui.Checkbox('Fade in / out##parse.fade', options.fadeInOut) then app.save() end
    end
end
local function DrawFullSettings(options)
    if widgets.Header('Window', true) then
        widgets.Label('Visible Rows (preset)')
        if imgui.SliderInt('##parse.rows', options.maxRows, 1, 18) then
            options.size[2] = (options.maxRows[1] + 1) * (imgui.GetFontSize() + 6) + 110
            resizePending = true
            app.save()
        end
        imgui.TextWrapped('Drag an edge or the bottom-right corner to resize. The table fills the window; scroll to see everyone. The row preset adjusts its height.')
    end
    if widgets.Header('Columns', true) then DrawColumnEditor(options) end
end
local function DrawAccuracySettings(options)
    if widgets.Header('Accuracy / experimental WS TP', true) then
        imgui.TextWrapped('Melee includes auto-attack outcomes plus accepted TP-inferred WS strikes. WS Hit % uses inferred strikes only. WS Count counts recognized WS actions. Unknown samples never add guessed misses.')
        imgui.TextWrapped('Magic Land % counts recognized successful spell outcomes versus explicit resists, including enfeebles. Partial damage resists count as landed; no-effect results are excluded. This is not the Magic Accuracy stat.')
        imgui.TextWrapped('WS TP inference is opt-in, for your own character and controlled single-weapon physical WS only. Configure /parse wsprofile <WS ID> <first-hit TP after Store TP> <total Store TP %> <known attempts>. Do not use with multi-attack, Conserve/Save TP or hidden TP sources. WAR/THF/BLU/RNG/DRG/DNC main/sub are conservatively excluded. Hypothetical example: /parse wsprofile 80 120 0 3')
        if lastWS then
            imgui.TextWrapped(('Last local WS %d: %s (TP %s)'):format(lastWS.ability,
                lastWS.reason or ('estimated %d hits, %d misses'):format(lastWS.hits, lastWS.misses), tostring(lastWS.tp or '--')))
        end
        local ids = {}
        for id in pairs(options.wsProfiles) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local p = options.wsProfiles[id]
            imgui.Text(('WS %s: base %d, Store TP %d%%, attempts %d'):format(id, p.base, p.store, p.attempts))
            imgui.SameLine()
            if imgui.SmallButton('Remove##parse.wsprofile.' .. id) then options.wsProfiles[id] = nil; CancelWS('profile removed'); app.save(); break end
        end
    end
end
local function DrawDiagnostics()
    if widgets.Header('Diagnostics', true) then
        imgui.TextWrapped('Unknown messages may be harmless utility actions or unsupported damage. Periodic damage and defensive rates are not measured.')
        if imgui.SmallButton('Print status') then Report() end
        if session.error then imgui.TextWrapped(session.error) end
        local keys = {}
        for key in pairs(session.core.unknown) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do imgui.Text(('%s: %d'):format(key, session.core.unknown[key])) end
    end
end
app = shell.New({
    defaults = T{ isVisible = T{ true }, pos = T{ 500, 200 }, size = T{ 800, 400 }, combinePets = T{ true },
        includeSkillchains = T{ true }, maxRows = T{ 12 },
        columnOrder = columns.DefaultOrder(), columnShown = columns.DefaultShown(), wsProfiles = T{},
        view = '', lastMinimal = 'hierarchy', minimal = T{ true }, -- minimal: read once, from settings saved before Theme
        minimalMineColor = T{ 0.949, 0.812, 0.420, 1 }, minimalBarOpacity = T{ 50 }, minimalPos = T{ 500, 200 }, minimalGrowFrom = 'TopLeft', minimalCorner = T{ 0, 0 }, minimalCornerOf = '', minimalOpacity = T{ 0.75 },
        minimalRows = T{ 6 }, minimalFontSize = T{ 12 }, minimalLocked = T{ false },
        minimalFontFile = '',
        minimalNameWidth = T{ 112 }, minimalRowSpacing = T{ 0 }, minimalSummary = T{ true },
        minimalShare = T{ true }, minimalDamage = T{ true }, minimalDPS = T{ true },
        minimalMelee = T{ false }, minimalRanged = T{ false }, minimalMagic = T{ false },
        minimalWSCount = T{ false }, minimalWSAccuracy = T{ false }, minimalWSUnknown = T{ false },
        minimalMagicAccuracy = T{ false }, minimalMagicResists = T{ false },
        minimalRanks = T{ true }, minimalCompact = T{ false }, minimalMore = T{ true }, minimalHideEmpty = T{ false },
        minimalExpRate = T{ true },
        measure = 'damage', showing = 'overall', fightTimeout = T{ 30 }, fightsKept = T{ 20 }, askBeforeSending = T{ true },
        detailPos = T{ 560, 240 }, hoverDetails = T{ true }, job = 'off', jobShown = 'both', keepLog = T{ true }, keepLogsFor = 'always', historyCharacter = '' },
    window = 'winxi.parse', title = 'Parse', resizable = true, configTitle = 'Parse Settings', command = '/parse',
    help = '/parse opens the settings. /parse: show, hide, theme <hierarchy|underline|bars|ticker|plain|full>, minimal [on|off], measure <damage|taken|healing|chains>, fight <overall|current|last|number>, fights, detail [name], send <party|ls|ls2|confirm>, export [csv|json] [overall|current|last|number], clear, pause (toggle), resume, test [on|off|1-18], config, wsprofile <id> <base TP> <Store TP %> <attempts>|off, report [detail], capture <name|off>, log [on|off], restore, history [number|off], exp [on|off|reset], job <off|icon|text|both|main|sub>.',
    bareOpensConfig = true, -- /parse opens the settings; show and hide are the window's
    drawSettings = DrawSettings, settingsLabel = 'General', hideAppearance = true,
    tabs = {
        { label = 'Full View', draw = DrawFullSettings },
        { label = 'Minimal', draw = DrawMinimalSettings },
        { label = 'Fights', draw = DrawFights },
        { label = 'History', draw = DrawHistory },
        { label = 'Accuracy', draw = DrawAccuracySettings },
        { label = 'Diagnostics', draw = DrawDiagnostics },
    },
    commands = {
        minimal = function(options, args)
            local value = args[3] and args[3]:lower()
            if value and value ~= 'on' and value ~= 'off' then app:Say('Use /parse minimal [on|off].'); return end
            local on = value == 'on' or (not value and options.view == 'full')
            options.isVisible[1] = true
            SetView(options, on and options.lastMinimal or 'full')
        end,
        theme = function(options, args)
            local value = args[3] and args[3]:lower()
            if not views.Valid(value) then app:Say('Use /parse theme ' .. views.Names .. '.'); return end
            options.isVisible[1] = true
            SetView(options, value)
        end,
        show = function(options) options.isVisible[1] = true; app.save() end,
        hide = function(options) options.isVisible[1] = false; app.save() end,
        test = Test,
        wsprofile = WSProfile,
        clear = function() Change('reset') end,
        reset = function() Change('reset') end,
        start = function() Change('reset') end,
        pause = function() Change(session.core.running and 'pause' or 'resume') end,
        resume = function() Change('resume') end,
        report = Report,
        status = Report,
        capture = Capture,
        log = LogCommand,
        restore = function() Restore(false) end,
        history = HistoryCommand,
        measure = function(options, args)
            local value = args[3] and args[3]:lower()
            if not views.ValidMeasure(value) then app:Say('Use /parse measure ' .. views.MeasureNames .. '.'); return end
            SetMeasure(options, value)
        end,
        fight = function(options, args) ShowFight(options, args[3]) end,
        fights = ListFights,
        detail = Detail,
        send = Send,
        export = Export,
        exp = ExpCommand,
        job = JobCommand,
    },
    onSettings = function(options)
        columns.Normalize(options)
        views.Settle(options)
        options.minimalBarOpacity[1] = math.max(20, math.min(80, math.floor(tonumber(options.minimalBarOpacity[1]) or 50)))
        if type(options.minimalMineColor) ~= 'table' then options.minimalMineColor = T{} end
        for i, value in ipairs({ 0.949, 0.812, 0.420, 1 }) do
            local channel = tonumber(options.minimalMineColor[i])
            options.minimalMineColor[i] = channel and math.max(0, math.min(1, channel)) or value
        end
        if type(options.minimalFontFile) ~= 'string' or options.minimalFontFile:find('[/\\:]') then options.minimalFontFile = '' end
        options.minimalNameWidth[1] = math.max(60, math.min(220, math.floor(tonumber(options.minimalNameWidth[1]) or 112)))
        options.minimalRowSpacing[1] = math.max(0, math.min(6, math.floor(tonumber(options.minimalRowSpacing[1]) or 0)))
        options.minimalOpacity[1] = math.max(0.2, math.min(1, tonumber(options.minimalOpacity[1]) or 0.75))
        options.minimalRows[1] = math.max(1, math.min(18, math.floor(tonumber(options.minimalRows[1]) or 6)))
        options.minimalFontSize[1] = math.max(10, math.min(18, math.floor(tonumber(options.minimalFontSize[1]) or 12)))
        if not views.ValidMeasure(options.measure) then options.measure = 'damage' end
        if not views.ValidJob(options.job) then options.job = 'off' end
        if not views.ValidJobShown(options.jobShown) then options.jobShown = 'both' end
        if options.showing ~= 'overall' and options.showing ~= 'current' then options.showing = 'overall' end
        options.fightTimeout[1] = math.max(10, math.min(120, math.floor(tonumber(options.fightTimeout[1]) or 30)))
        options.fightsKept[1] = math.max(5, math.min(50, math.floor(tonumber(options.fightsKept[1]) or 20)))
        session.fightTimeout, session.fightsKept = options.fightTimeout[1], options.fightsKept[1]
        if type(options.keepLog) ~= 'table' then options.keepLog = T{ true } end
        options.keepLog[1] = options.keepLog[1] ~= false
        if options.keepLog[1] ~= (session.logOpen ~= nil) and not (options.keepLog[1] and session.logError) then KeepLog(options.keepLog[1]) end
        if not restore.ValidKeep(options.keepLogsFor) then options.keepLogsFor = 'always' end
        if type(options.historyCharacter) ~= 'string' or options.historyCharacter:find('[^%a]') then options.historyCharacter = '' end
        history.list = nil
        if type(options.detailPos) ~= 'table' or not tonumber(options.detailPos[1]) or not tonumber(options.detailPos[2]) then options.detailPos = T{ 560, 240 } end
        if type(options.wsProfiles) ~= 'table' then options.wsProfiles = {} end
        for id, p in pairs(options.wsProfiles) do
            local n = tonumber(id)
            if type(id) ~= 'string' or not n or n ~= math.floor(n) or n < 1 or n > 191 or not ws.Valid(p) then options.wsProfiles[id] = nil end
        end
        CancelWS('settings changed')
        options.maxRows[1] = math.max(1, math.min(18, math.floor(tonumber(options.maxRows[1]) or 12)))
        options.size[1] = math.max(480, math.min(10000, tonumber(options.size[1]) or 800))
        options.size[2] = math.max(200, math.min(10000, tonumber(options.size[2]) or 400))
        resizePending = true
        nextRefresh = 0
    end,
})
-- A line waiting to be sent goes with any other /parse command
for verb, handler in pairs(app.spec.commands) do
    if verb ~= 'send' then
        app.spec.commands[verb] = function(...)
            if pending then pending = nil; app:Say('The line waiting was not sent.') end
            return handler(...)
        end
    end
end
-- The full window's Job cell: as the Job setting says (icons, words or both), words where it is Off, as the
-- column is chosen on its own
local jobCell, jobRoom, white = {}, { 0, 0 }, { 1, 1, 1, 1 }
local function JobCell(row, size)
    local options = app.options
    local r = jobCell
    looks.JobParts(r, row, options.job == 'off' and 'text' or options.job, options.jobShown)
    if r.jobIcon then
        local x, y = imgui.GetCursorScreenPos()
        if type(x) == 'table' then x, y = x.x or x[1], x.y or x[2] end
        local sub = math.floor(size * 0.7 + 0.5)
        jobRoom[1], jobRoom[2] = size + (r.subIcon and 3 + sub or 0), size
        imgui.Dummy(jobRoom)
        local list, tint = imgui.GetWindowDrawList(), imgui.GetColorU32(white)
        jobIcons.Draw(list, r.jobIcon, x, y, size, tint)
        if r.subIcon then jobIcons.Draw(list, r.subIcon, x + size + 3, y + size - sub, sub, tint) end
        if not r.jobText then return end
        imgui.SameLine(0, 3)
    end
    imgui.Text(r.jobText or '')
end
local function Draw()
    fullHover = nil
    local width, height = imgui.GetWindowSize()
    app.options.size[1], app.options.size[2] = width, height
    resizePending = false
    RefreshForDrawing()
    local headerRight = imgui.GetCursorPosX() + imgui.GetContentRegionAvail()
    local measure = views.Measure(snapshot.measure)
    local history = snapshot.marker and looking
    imgui.Text(('%s%s%d %s | %.1fs | %s'):format(shownSample and '[TEST] ' or history and '[HISTORY] ' or '', snapshot.fightTitle and (snapshot.fightTitle .. ' | ') or '',
        snapshot.total, measure.lower, snapshot.duration,
        shownSample and 'Dummy data' or history and ('Log of ' .. looking.label) or snapshot.running and 'Recording' or 'Paused'))
    imgui.SameLine()
    imgui.SetCursorPosX(headerRight - controls.GearSize())
    if controls.GearButton() then imgui.OpenPopup('##parse.columnEditor') end
    if preview then
        if imgui.SmallButton('Stop test preview') then Test(nil, { [3] = 'off' }) end
        imgui.SameLine(); imgui.TextDisabled('Live recording continues separately.')
    elseif looking then
        if imgui.SmallButton('Back To Live') then BackToLive() end
        imgui.SameLine(); imgui.TextDisabled('Live recording continues separately.')
    end
    if imgui.BeginPopup('##parse.columnEditor') then
        DrawColumnEditor(app.options)
        imgui.EndPopup()
    end
    local visible = columns.ForMeasure(columns.Visible(app.options), measure.key)
    local fontSize = imgui.GetFontSize()
    local availableWidth, availableHeight = imgui.GetContentRegionAvail()
    local spacing = imgui.GetStyle().ItemSpacing
    local gap = spacing and spacing.y or 4
    local footerLines = (#snapshot.rows == 0 and 1 or 0) + ((not preview and not looking) and 1 or 0)
        + (not chunkSupport and 1 or 0) + (session.file and 1 or 0)
    local tableSize = { math.max(1, availableWidth), math.max(fontSize + 8, availableHeight - footerLines * (fontSize + gap) - gap) }
    -- Keep the window/table IDs stable and leave NoSavedSettings unset: Ashita's
    -- config/imgui.ini retains the user-resized widths across addon and game loads.
    -- Fixed widths + ScrollX prevent a narrow window from squeezing saved columns.
    local tableFlags = bit.bor(ImGuiTableFlags_ScrollY, ImGuiTableFlags_ScrollX,
        ImGuiTableFlags_Resizable, ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg,
        ImGuiTableFlags_BordersInnerV, ImGuiTableFlags_BordersOuterV)
    imgui.PushStyleVar(ImGuiStyleVar_CellPadding, { 6, 3 })
    if #visible > 0 and imgui.BeginTable(columns.TableId(visible), #visible, tableFlags, tableSize) then
        imgui.TableSetupScrollFreeze(0, 1)
        -- These are initial defaults only; ImGui's loaded/user widths take precedence.
        for _, key in ipairs(visible) do
            local column = columns.Definitions[key]
            imgui.TableSetupColumn(columns.Label(key, measure.key), ImGuiTableColumnFlags_WidthFixed, column.width * fontSize / 14, column.id)
        end
        imgui.TableHeadersRow()
        local clicked = nil
        fullHover = nil
        for _, row in ipairs(snapshot.rows) do
            imgui.TableNextRow()
            for index, key in ipairs(visible) do
                imgui.TableSetColumnIndex(index - 1)
                if key == 'job' then JobCell(row, fontSize) else imgui.Text(columns.Value(key, row)) end
                -- a click on a row opens its Breakdown
                if not clicked and imgui.IsItemClicked and imgui.IsItemClicked(0) then clicked = row end
                if not fullHover and imgui.IsItemHovered() then fullHover = row.key end
            end
        end
        imgui.EndTable()
        if clicked then OpenDetail(clicked.key, clicked.name) end
    end
    imgui.PopStyleVar()
    if #visible == 0 then imgui.TextDisabled('No columns selected. Use the cog to show columns.') end
    if #snapshot.rows == 0 then
        imgui.TextDisabled(measure.key == 'damage' and 'Waiting for recognized party damage.' or (measure.waiting .. '.'))
    end
    if not preview and not looking then
        imgui.TextDisabled(('Unknown %d | Unresolved %d | Bad packets %d'):format(UnknownCount(), session.diagnostics.unresolved, session.diagnostics.malformed))
    end
    if not chunkSupport then imgui.TextDisabled('Chunk deduplication unavailable (Ashita 4.3+).') end
    if session.file then imgui.TextDisabled('Diagnostic capture recording') end
end
ashita.events.register('packet_in', 'parse_packet', function(e)
    if e.injected then return end
    if chunkSupport and e.data_raw and e.chunk_data_raw then
        if ffi.cast('const void*', e.data_raw) == ffi.cast('const void*', e.chunk_data_raw) then dedupe.Boundary() end
    end
    -- Exp Per Hour: every gain, paused, cleared or hidden as the encounter may be; a message sent twice
    -- is counted once, as the combat messages are
    -- (and, with Keep A Log, written to the log as it came, to be counted again after a restore)
    if e.id == 0x02D then
        if type(e.data) == 'string' and (not chunkSupport or dedupe.Accept(e.data)) and exp.Packet(e.id, e.data) then
            expAt = nil
            session:LogPacket(Now(), e.id, e.data)
        end
        return
    end
    if e.id == 0x00A then CancelWS('zoning'); session:Zone(Now(), PacketZone(e.data)); dedupe.Clear(); nextRefresh = 0; return end
    if e.id == 0x00B then CancelWS('logout/zoning'); session:Pause(Now()); dedupe.Clear(); nextRefresh = 0; return end
    if e.id ~= 0x028 and e.id ~= 0x0DF and e.id ~= 0x029 then return end
    -- Decode the original server packet even if another addon blocks its display.
    local data = e.data
    if type(data) ~= 'string' then return end
    if chunkSupport and not dedupe.Accept(data) then duplicates = duplicates + 1; return end
    if not session.core.running then return end
    local now = Now()
    if e.id == 0x0DF then
        local id, tp, hp = wsLive.TP(data)
        if id then wsTracker:TP(id, tp, hp, now) end
        return
    end
    if e.id == 0x029 then
        if #data >= 26 then
            local message = (data:byte(25) + data:byte(26) * 256) % 32768
            -- 6 defeats, 20 falls to the ground, 97 a player defeated: the one defeated is the target id
            -- (the server's mob_entity.cpp and char_entity.cpp Die). The WS tracker hears first, so a
            -- killing blow's WS result lands in the fight before the defeat closes it.
            if message == 6 or message == 20 or message == 97 then
                local id = wsLive.U32(data, 8)
                wsTracker:Death(id, now)
                session:Defeated(id, now)
            end
        end
        return
    end
    local memory = AshitaCore:GetMemoryManager()
    local resolve = identity.Resolver(memory, session.epoch)
    local accepted, action, events = session:Process(data, now, resolve)
    if accepted then
        local context = { id = memory:GetParty():GetMemberServerId(0) }
        if action.actor == context.id and (action.category == 3 or action.category == 7) then context = WSContext() end
        wsTracker:Action(action, events, now, context, app.options.wsProfiles)
    end
end)
-- Hover Details: the person the mouse rests on, since when, and their lines, made again only when the
-- person or the snapshot (four times a second) changes
local hover = { key = nil, since = 0, data = nil, snapshot = nil }
local function BuildHover(key)
    local options = app.options
    local source = Source(true)
    local data = source:CoreFor(snapshot.fight)
    if not data then return nil end
    local row, index
    for i, candidate in ipairs(snapshot.rows) do
        if candidate.key == key then row, index = candidate, i; break end
    end
    if not row then return nil end
    local mine
    if shownSample then mine = index == views.PreviewMine
    else mine = views.IsMine(key, snapshot.mineSuffix or views.MineSuffix(AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0))) end
    local person = data:Person(key, { combinePets = options.combinePets[1], includeSkillchains = options.includeSkillchains[1] })
    local job = snapshot.jobShown and views.JobWords(row.job, row.sub, snapshot.jobShown) or nil
    return hoverDetails.Lines(person, { name = row.name, job = job, mine = mine, duration = snapshot.duration, label = Labeler(),
        fightLabel = snapshot.fight and snapshot.fightLabel or nil, sample = shownSample, marker = snapshot.marker })
end
-- key: the row the mouse is over this frame, or nil; overMinimal: in a minimal view (its font and size)
local function DrawHover(key, overMinimal)
    local options = app.options
    if not key or not options.hoverDetails[1] or organize.IsActive() or imgui.IsMouseDown(0) then hover.key = nil; return end
    local now = Now()
    if key ~= hover.key then
        hover.key, hover.since, hover.data, hover.snapshot = key, now, nil, nil
        return
    end
    if now - hover.since < hoverDetails.Rest then return end
    if hover.snapshot ~= snapshot then
        hover.data, hover.snapshot = BuildHover(key), snapshot
    end
    local font, size
    if overMinimal then font, size = fonts.Get(options.minimalFontFile), options.minimalFontSize[1] end
    hoverDetails.Draw(hover.data, tooltip, font, size, options.minimalMineColor)
end
-- The Breakdown window, while it is open: what it holds is made with the snapshot, four times a second
local function DrawDetail()
    if not detailOpen[1] then return end
    if not detailData then PrepareDetail() end
    local action = detail.Draw(app.options.detailPos, detailOpen, detailData)
    if action == 'close' then
        detailOpen[1] = false
    elseif type(action) == 'table' then
        detailKey, detailName = action.key, action.label
        PrepareDetail()
    end
end
local mainConstraints = { { 480, 200 }, { 10000, 10000 } }
local mainExtra = { constraints = mainConstraints }
ashita.events.register('d3d_present', 'parse_present', function()
    frameNumber = frameNumber + 1
    if wsTracker.pending then wsTracker:Tick(Now(), WSContext()) end
    if restoreDue then RestoreAtLoad() end
    if app:BeginFrame() then
        if app.options.view ~= 'full' then
            RefreshForDrawing()
            local clicked, hovered = minimal.Draw(app.options, snapshot, shownSample, ExpWords(shownSample))
            DrawHover(hovered, true)
            if clicked then
                for _, row in ipairs(snapshot.rows) do
                    if row.key == clicked then OpenDetail(row.key, row.name); break end
                end
            end
        else
            mainExtra.size = resizePending and app.options.size or nil
            if not app:Window(app.options.isVisible, Draw, mainExtra) then fullHover = nil end
            DrawHover(fullHover, false)
        end
        DrawDetail()
    end
end)
-- The wheel over a minimal view with more people than it shows scrolls through them, and is kept from
-- the game (the camera) there; the mouse is where imgui has it, as the view's place is
ashita.events.register('mouse', 'parse_mouse', function(e)
    if e.message ~= 0x020A or e.blocked or app.options.view == 'full' then return end
    local delta = tonumber(e.delta)
    if not delta and e.wparam then delta = bit.arshift(tonumber(e.wparam), 16) end
    if delta and delta ~= 0 and minimal.Wheel(delta) then e.blocked = true end
end)
ashita.events.register('unload', 'parse_unload', function()
    CancelWS('unloaded before TP observation')
    session:EndCapture(Now())
    session:EndLog(Now())
    if history.index then WriteHistoryIndex() end
end)
