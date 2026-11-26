-- Text diagnostics, not executable Lua. Every data record carries its resolved identity
-- snapshot so offline replay does not depend on the client's current memory or roster.
-- Version 3 adds K records (a mob reported defeated, for fights); versions 1 and 2 have none and replay
-- as before, their fights closing by timeout alone. Version 4 adds T records (the wall clock at a time
-- of the record clock, written where a log begins), which replay passes over, and the log's own records:
-- E (the log was closed here), G (a gap: nothing was read between two times, which replay leaves out
-- of the clock), Z (the zone the player was in from here) and P (a packet other than an action, kept
-- as it came: the experience messages). Replay passes over E, Z and P; captures hold none of them.
-- A D record's identities are id,key,kind,name,owner,owner key,owner name, and since parse 0.10.0 two
-- numbers after them, the main and support job ids (0 where none is known): the version is unchanged, as
-- Read takes both shapes.
local M = { Header = 'winxi-parse\t4\n' }
function M.Hex(text)
    return (text:gsub('.', function(c) return ('%02x'):format(c:byte()) end))
end
function M.Unhex(text)
    assert(#text % 2 == 0 and not text:find('[^%x]'), 'invalid hexadecimal field')
    return (text:gsub('%x%x', function(pair) return string.char(tonumber(pair, 16)) end))
end
function M.Data(now, data, identities)
    local actors = {}
    for _, info in pairs(identities) do
        actors[#actors + 1] = table.concat({ tostring(info.id), M.Hex(info.key), info.kind,
            M.Hex(info.name), tostring(info.owner_id or 0), M.Hex(info.owner_key or ''), M.Hex(info.owner_name or ''),
            ('%.0f'):format(tonumber(info.job) or 0), ('%.0f'):format(tonumber(info.sub) or 0) }, ',')
    end
    table.sort(actors)
    return ('D\t%.6f\t%s\t%s\n'):format(now, M.Hex(data), table.concat(actors, ';'))
end
function M.Control(kind, now) return ('%s\t%.6f\n'):format(kind, now) end
-- K<tab>time<tab>server id: a defeat (0x029 messages 6, 20, 97), the id the one defeated
function M.Defeat(now, id) return ('K\t%.6f\t%.0f\n'):format(now, id) end
-- T<tab>time<tab>seconds since 1970: what the wall clock said at this time of the record clock
function M.Wall(now, wall) return ('T\t%.6f\t%.0f\n'):format(now, wall) end
-- E<tab>time: the log was closed here (an unload, or Keep A Log turned off)
function M.End(now) return ('E\t%.6f\n'):format(now) end
-- G<tab>to<tab>from: nothing was read between from and to (a reload); its time is to, so a file's times
-- never go backwards
function M.Gap(from, to) return ('G\t%.6f\t%.6f\n'):format(to, from) end
-- Z<tab>time<tab>zone id: the zone the player is in from here
function M.Zone(now, id) return ('Z\t%.6f\t%.0f\n'):format(now, id) end
-- P<tab>time<tab>packet id<tab>hex data: a packet other than an action, as it came
function M.Packet(now, id, data) return ('P\t%.6f\t%.0f\t%s\n'):format(now, id, M.Hex(data)) end
function M.WS(now, result)
    local p = result.profile or {}
    return table.concat({ 'W', ('%.6f'):format(now), M.Hex(result.actor.key), M.Hex(result.target.key),
        tostring(result.ability), tostring(result.tp or -1), tostring(p.base or 0), tostring(p.store or 0),
        tostring(p.attempts or 0), tostring(result.hits or -1), tostring(result.misses or -1), M.Hex(result.reason or 'accepted') }, '\t') .. '\n'
end
function M.Read(line)
    local ok, record = pcall(function()
        assert(#line <= 65536, 'capture record too large')
        local kind, stamp, tail = line:match('^(%u)\t([%d%.]+)(.*)$')
        local now = tonumber(stamp)
        assert(now and now >= 0 and now < math.huge, 'invalid capture timestamp')
        if kind == 'W' then
            local fields = {}
            for field in (tail:sub(2) .. '\t'):gmatch('(.-)\t') do fields[#fields + 1] = field end
            assert(tail:sub(1,1) == '\t' and #fields == 10, 'invalid WS result record')
            local record = { kind = kind, time = now, actor_key = M.Unhex(fields[1]), target_key = M.Unhex(fields[2]) }
            local keys = { 'ability', 'tp', 'base', 'store', 'attempts', 'hits', 'misses' }
            for i, key in ipairs(keys) do
                local n = tonumber(fields[i + 2])
                assert(n and n == math.floor(n) and n >= -1 and n <= 65535, 'invalid WS numeric field')
                record[key] = n
            end
            record.reason = M.Unhex(fields[10])
            if record.reason == 'accepted' then record.reason = '' end
            assert(#record.actor_key > 0 and #record.target_key > 0, 'missing WS identity')
            return record
        end
        if kind == 'K' then
            local id = tonumber(tail:match('^\t(%d+)$'))
            assert(id and id > 0 and id < 2^32, 'invalid defeat record')
            return { kind = kind, time = now, id = id }
        end
        if kind == 'T' then
            local wall = tonumber(tail:match('^\t(%d+)$'))
            assert(wall and wall < 2^53, 'invalid wall clock record')
            return { kind = kind, time = now, wall = wall }
        end
        if kind == 'G' then
            local from = tonumber(tail:match('^\t([%d%.]+)$'))
            assert(from and from >= 0 and from <= now, 'invalid gap record')
            return { kind = kind, time = now, from = from }
        end
        if kind == 'Z' then
            local id = tonumber(tail:match('^\t(%d+)$'))
            assert(id and id < 65536, 'invalid zone record')
            return { kind = kind, time = now, id = id }
        end
        if kind == 'P' then
            local id, hex = tail:match('^\t(%d+)\t(%x+)$')
            id = tonumber(id)
            assert(id and id < 512 and hex and #hex <= 1024, 'invalid packet record')
            return { kind = kind, time = now, id = id, data = M.Unhex(hex) }
        end
        if kind ~= 'D' then
            assert((kind == 'R' or kind == 'S' or kind == 'U' or kind == 'E') and tail == '', 'invalid control record')
            return { kind = kind, time = now }
        end
        local hex, actors = tail:match('^\t(%x+)\t(.*)$')
        assert(hex and #hex <= 1024, 'invalid packet field')
        local identities = {}
        for actor in actors:gmatch('[^;]+') do
            -- with the jobs (0.10.0 on), or without (older logs and captures)
            local id, key, entityKind, name, owner, ownerKey, ownerName, job, sub = actor:match('^(%d+),(%x+),(%a+),(%x*),(%d+),(%x*),(%x*),(%d+),(%d+)$')
            if not id then id, key, entityKind, name, owner, ownerKey, ownerName = actor:match('^(%d+),(%x+),(%a+),(%x*),(%d+),(%x*),(%x*)$') end
            id, owner, job, sub = tonumber(id), tonumber(owner), tonumber(job), tonumber(sub)
            assert(id and id > 0 and id < 2^32 and owner and owner < 2^32, 'invalid actor identity')
            assert((job == nil or job < 256) and (sub == nil or sub < 256), 'invalid job')
            assert(entityKind == 'mob' or entityKind == 'other' or entityKind == 'me' or entityKind == 'party'
                or entityKind == 'alliance' or entityKind == 'trust' or entityKind == 'pet' or entityKind == 'fellow', 'invalid entity kind')
            identities[id] = { id = id, key = M.Unhex(key), kind = entityKind, name = M.Unhex(name),
                owner_id = owner ~= 0 and owner or nil,
                owner_key = ownerKey ~= '' and M.Unhex(ownerKey) or nil,
                owner_name = ownerName ~= '' and M.Unhex(ownerName) or nil,
                job = job ~= 0 and job or nil, sub = sub ~= 0 and sub or nil }
        end
        return { kind = kind, time = now, data = M.Unhex(hex), identities = identities }
    end)
    if not ok then return nil, tostring(record) end
    return record
end
return M
