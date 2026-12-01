-- Bounded message history and a UTF-8-safe tail layout (ten rows in compact mode). No Ashita/ImGui dependency.
local M = { Rows = 10, Capacity = 256, MaxBytes = 8192 }
local npcModes = { [142] = true, [144] = true, [150] = true, [151] = true, [210] = true }
local rich = require('richtext')

-- Remove FFXI formatting before CP932 conversion, without eating Shift-JIS trail bytes.
-- With icons enabled, return CP932 text runs interleaved with UTF-8 icon records.
-- Icons must bypass Windows' CP932 decoder: EF 27/28 are game codes, not SJIS.
function M.Clean(raw, icons, colors)
    local out, runs, i, preview = {}, {}, 1, false
    local function icon(text)
        if #out > 0 then runs[#runs + 1] = table.concat(out); out = {} end
        runs[#runs + 1] = { text = text }
    end
    while i <= #raw do
        local b, nextByte = raw:byte(i), raw:byte(i + 1)
        if icons and b == 0xef and (nextByte == 0x27 or nextByte == 0x28) then
            icon(nextByte == 0x27 and '❮' or '❯'); i = i + 2
        elseif icons and b == 0xef and nextByte and nextByte >= 0x1f and nextByte <= 0x26 then
            local elements = {'fire','ice','wind','earth','lightning','water','light','dark'}
            icon('[' .. elements[nextByte - 0x1e] .. ']'); i = i + 2
        elseif b == 0xef and nextByte and nextByte >= 0x1f and nextByte <= 0x4d then
            i = i + 2 -- the game's other pictographs, drawn from its table, not the font: nothing to show
        elseif icons and b == 0x7f and (nextByte == 0x66 or nextByte == 0x69 or nextByte == 0x64) then
            local opening = nextByte == 0x69 or (nextByte == 0x66 and not preview)
            icon(opening and '❮' or '❯')
            if nextByte == 0x66 then preview = not preview end
            i = i + 2
        elseif b == 0x1e or b == 0x1f then
            if colors and nextByte then
                if #out > 0 then runs[#runs + 1] = table.concat(out); out = {} end
                runs[#runs + 1] = { bank = b, slot = nextByte }
            end
            i = i + 2 -- palette escape + slot (the slot may itself be a control byte)
        elseif b == 0x7f then
            local third = raw:byte(i + 2)
            i = i + ((nextByte and nextByte >= 0x31 and nextByte <= 0x37
                and third and third >= 1 and third <= 6) and 3 or 2)
        elseif b == 0x81 and (nextByte == 0x3f or nextByte == 0x40) then
            -- Live combat capture: FFXI uses 81 3F between enemy-name words.
            -- It is not valid CP932: dropping only 81 would leak a literal '?'.
            -- Also normalise the SJIS ideographic space (81 40). Recognise both
            -- at character boundaries, never inside another SJIS character.
            out[#out + 1] = ' '; i = i + 2
        elseif (b >= 0x81 and b <= 0x9f) or (b >= 0xe0 and b <= 0xfc) then
            if nextByte and nextByte >= 0x40 and nextByte <= 0xfc and nextByte ~= 0x7f then
                out[#out + 1] = raw:sub(i, i + 1); i = i + 2
            else i = i + 1 end
        elseif b == 7 or b == 13 then
            -- NPC paragraph separator / carriage return, not a printable glyph.
            if not (b == 13 and nextByte == 10) then out[#out + 1] = '\n' end
            i = i + 1
        elseif b == 10 then
            out[#out + 1] = '\n'; i = i + 1
        elseif b == 9 then
            out[#out + 1] = ' '; i = i + 1
        elseif b >= 0x20 and b ~= 0x7f then
            out[#out + 1] = raw:sub(i, i); i = i + 1
        else i = i + 1 end
    end
    if not icons then return table.concat(out) end
    if #out > 0 then runs[#runs + 1] = table.concat(out) end
    return runs
end

function M.New() return { messages = {}, revision = 0 } end
-- One fixed-size ring per budget (global plus routed windows). Reference counts
-- retain their chronological union; each new message is routed just once. Sequence
-- numbers locate expirations by binary search, without rescanning/rerouting history.
-- Removing from the public dense array still shifts its tail, but allocates no copy.
local function Budget(state, queue, message)
    if queue.count == state.capacity then
        local old = queue[queue.first]
        queue.first = queue.first % state.capacity + 1
        queue.count = queue.count - 1
        local refs = state.refs[old] - 1
        state.refs[old] = refs > 0 and refs or nil
        if refs == 0 and not state.rebuilding then state.expired[#state.expired + 1] = old end
    end
    local at = (queue.first + queue.count - 1) % state.capacity + 1
    queue[at], queue.count = message, queue.count + 1
    state.refs[message] = (state.refs[message] or 0) + 1
end
local function Retain(state, message)
    state.serial = state.serial + 1
    state.sequence[message] = state.serial
    Budget(state, state.queues[1], message)
    if state.filters then
        for n, filter in ipairs(state.filters) do
            if filter(message) then Budget(state, state.queues[n + 1], message) end
        end
    end
end
local function Forget(log, message)
    if log.wraps then
        for _, layout in ipairs(log.wraps) do layout.messages[message] = nil end
    end
end
-- Bulk rebuild only for imports, routing/capacity changes, or replaced message arrays.
local function Prune(log)
    local state = { capacity = M.Capacity, filters = log.retention, messages = log.messages,
        queues = { { first = 1, count = 0 } }, refs = {}, sequence = {}, serial = 0, expired = {}, rebuilding = true }
    if state.filters then
        for n in ipairs(state.filters) do state.queues[n + 1] = { first = 1, count = 0 } end
    end
    for _, message in ipairs(log.messages) do Retain(state, message) end
    local messages, nextIndex = log.messages, 1
    for i = 1, #messages do
        local message = messages[i]
        if state.refs[message] then messages[nextIndex], nextIndex = message, nextIndex + 1
        else state.sequence[message] = nil; Forget(log, message) end
    end
    for i = #messages, nextIndex, -1 do messages[i] = nil end
    state.rebuilding, state.length = nil, #messages
    log.retained = state
end
local function Append(log, message)
    local state = log.retained
    if not state or state.capacity ~= M.Capacity or state.filters ~= log.retention
        or state.messages ~= log.messages or state.length ~= #log.messages then
        Prune(log); state = log.retained
    end
    local messages = log.messages
    messages[#messages + 1] = message
    Retain(state, message)
    for i = 1, #state.expired do
        local old = state.expired[i]
        local sequence = state.sequence[old]
        local low, high = 1, #messages
        while low <= high do
            local mid = math.floor((low + high) / 2)
            if state.sequence[messages[mid]] < sequence then low = mid + 1 else high = mid - 1 end
        end
        if messages[low] == old then table.remove(messages, low) end
        state.sequence[old], state.expired[i] = nil, nil
        Forget(log, old)
    end
    state.length = #messages
end
function M.SetRetention(log, filters)
    if log.retention == filters then return end
    log.retention = filters
    Prune(log)
    log.revision = log.revision + 1
end
function M.Clear(log)
    log.messages, log.cache, log.lastNpc, log.metrics, log.wraps = {}, nil, nil, nil, nil
    log.retained, log.fill = nil, nil
    log.revision = log.revision + 1
end
-- raw: the chat mode as the game gave it, whole (its low byte is mode; its bit 15 the game's own routing mark).
-- tokens (optional): the line's links (its auto-translate phrases, items and key items) in the order of its bracket
-- pairs, kept on the message for the chat's tooltips.
function M.Add(log, text, mode, now, originalMode, spans, raw, tokens)
    if type(text) ~= 'string' or #text > M.MaxBytes or not text:find('%S') then return false end
    if npcModes[mode] or npcModes[originalMode] then
        local stamp = M.Stamp(text) or ''
        local body = text:sub(#stamp + 1)
        -- Only label a named speaker, never anonymous dialogue or continuation lines.
        local name, separator, rest = body:match('^([^:\n]+)(:%s*)(.*)$')
        if not name then name, separator, rest = body:match('^([^\n]-)(：%s*)(.*)$') end
        if name and #name <= 96 then
            local tagStart, tagEnd = name:find('%[[Nn][Pp][Cc]%]')
            local first
            if tagStart then
                -- Normalise pre-existing tags without duplicating them or shifting their spans.
                text = stamp .. name:sub(1,tagStart-1) .. '[NPC]' .. name:sub(tagEnd+1) .. separator .. rest
                first = #stamp + tagStart + 1
            else
                local prefix = stamp .. name:gsub('%s+$', '')
                local oldEnd = #stamp + #name
                spans = rich.Insert(spans, oldEnd, #prefix + 6 - oldEnd)
                text = prefix .. ' [NPC]' .. separator .. rest
                first = #prefix + 3
            end
            -- Only the letters are yellow; brackets and surrounding text keep their source colour.
            spans = rich.Paint(spans, first, first+2, 31, 50)
        end
    end
    -- NPC dialogue can reach text_in more than once, including a 150/151
    -- channel change. Compare decoded text, not palette/prompt control bytes.
    -- Keep this scoped to dialogue: repeated player/combat/system lines are real.
    if mode == 150 or mode == 151 or originalMode == 150 or originalMode == 151 then
        now = now or os.clock()
        local previous = log.lastNpc
        if previous and previous.text == text and now >= previous.time and now - previous.time < 1 then
            return false
        end
        log.lastNpc = { text = text, time = now }
    end
    Append(log, { text = text, mode = mode, originalMode = originalMode,
        time = now or os.clock(), spans = spans, raw = tonumber(raw) or mode, tokens = type(tokens) == 'table' and tokens or nil })
    log.revision = log.revision + 1
    return true
end

-- Older messages put before the ones kept (the game's history, read as winchat starts): entries oldest first, each
-- { text, mode, originalMode, spans, raw, tokens }; as many of the newest as fit beside what is kept. Returns how many.
function M.Prepend(log, entries)
    local room = log.retention and M.Capacity or M.Capacity - #log.messages
    if room <= 0 or #entries == 0 then return 0 end
    local merged = {}
    for i = math.max(1, #entries - room + 1), #entries do
        local e = entries[i]
        if type(e.text) == 'string' and #e.text <= M.MaxBytes and e.text:find('%S') then
            merged[#merged + 1] = { text = e.text, mode = e.mode, originalMode = e.originalMode or e.mode, time = 0,
                spans = e.spans, raw = tonumber(e.raw) or e.mode, imported = true, tokens = type(e.tokens) == 'table' and e.tokens or nil }
        end
    end
    local added = #merged
    for _, message in ipairs(log.messages) do merged[#merged + 1] = message end
    log.messages, log.cache, log.metrics = merged, nil, nil
    Prune(log)
    local retained = {}
    for _, message in ipairs(log.messages) do retained[message] = true end
    local kept = 0
    for i = 1, added do if retained[merged[i]] then kept = kept + 1 end end
    log.revision = log.revision + 1
    return kept
end

-- The history handed over a reload of the addon: written to a file as the addon unloads (HandOver) and taken up
-- as it loads again (TakeOver), the file removed once it is taken, so a reload does not leave the log with only
-- the game's ring of 100 lines. key names the run of the game and the character; a file with another key, or one
-- that cannot be read, is left as it is (the caller removes what is at its own place). The file says when it was
-- written (time), for HandOverStale: the game closing writes one too, which nothing takes up.
-- The messages come back as imported ones (Prepend): no time of their own.
M.HandOverKept = 600 -- seconds a hand-over waits for its reload before it counts as left behind
local function Written(value, out, depth)
    local kind = type(value)
    if kind == 'string' then out[#out + 1] = ('%q'):format(value)
    elseif kind == 'number' then out[#out + 1] = ('%.17g'):format(value)
    elseif kind == 'boolean' then out[#out + 1] = tostring(value)
    elseif kind == 'table' and depth < 6 then
        out[#out + 1] = '{'
        for k, v in pairs(value) do
            local t = type(v)
            if (type(k) == 'number' or type(k) == 'string') and (t == 'string' or t == 'number' or t == 'boolean' or t == 'table') then
                out[#out + 1] = '['; Written(k, out, depth); out[#out + 1] = ']='
                Written(v, out, depth + 1); out[#out + 1] = ','
            end
        end
        out[#out + 1] = '}'
    else out[#out + 1] = 'nil' end
end
function M.HandOver(log, path, key, now)
    if type(path) ~= 'string' or type(key) ~= 'string' or #log.messages == 0 then return false end
    local out = { 'return {key=', ('%q'):format(key), (',time=%d'):format(now or os.time()), ',messages={\n' }
    for _, m in ipairs(log.messages) do
        Written({ text = m.text, mode = m.mode, originalMode = m.originalMode, spans = m.spans, raw = m.raw, tokens = m.tokens }, out, 0)
        out[#out + 1] = ',\n'
    end
    out[#out + 1] = '}}\n'
    local file = io.open(path, 'wb')
    if not file then return false end
    file:write(table.concat(out))
    file:close()
    return true
end
function M.TakeOver(log, path, key)
    if type(path) ~= 'string' or type(key) ~= 'string' then return 0 end
    local file = io.open(path, 'rb')
    if not file then return 0 end
    local source = file:read(32 * 1024 * 1024 + 1)
    file:close()
    if type(source) ~= 'string' or #source > 32 * 1024 * 1024 then return 0 end
    local chunk = loadstring(source, 'winchat hand-over')
    if not chunk then return 0 end
    setfenv(chunk, {})
    local ok, kept = pcall(chunk)
    if not ok or type(kept) ~= 'table' or kept.key ~= key or type(kept.messages) ~= 'table' then return 0 end
    local entries = {}
    for _, m in ipairs(kept.messages) do
        if type(m) == 'table' and type(m.text) == 'string' and type(m.mode) == 'number' then
            entries[#entries + 1] = { text = m.text, mode = m.mode, originalMode = tonumber(m.originalMode), raw = tonumber(m.raw),
                spans = type(m.spans) == 'table' and m.spans or nil, tokens = type(m.tokens) == 'table' and m.tokens or nil }
        end
    end
    local added = M.Prepend(log, entries)
    os.remove(path) -- the key its own and the messages taken
    return added
end
-- Whether the hand-over at path was left behind: written more than HandOverKept seconds from now (os.time()), or
-- saying no time at all (one of before 0.25, or not a hand-over). Only its first line is read. false with no file.
function M.HandOverStale(path, now)
    local file = type(path) == 'string' and io.open(path, 'rb')
    if not file then return false end
    local head = file:read(256) or ''
    file:close()
    local time = tonumber(head:match('^return {key="[^"\n]*",time=(%d+),'))
    return not time or math.abs((now or os.time()) - time) > M.HandOverKept
end

-- Each boundary is a whole UTF-8 code point. Incoming text has already been decoded by Windows.
local function Boundaries(text)
    local at, boundaries = 1, { 0 }
    while at <= #text do
        local b = text:byte(at)
        at = at + (b < 0x80 and 1 or b < 0xe0 and 2 or b < 0xf0 and 3 or 4)
        boundaries[#boundaries + 1] = math.min(at - 1, #text)
    end
    return boundaries
end
-- hang (Indent Wrapped Lines): a paragraph that starts with a timestamp has its later rows wrapped narrower by the
-- stamp and a space, to be drawn that far in, and a paragraph with no stamp after one that had it (the rest of the
-- same message) all its rows; none where that is half the width or more. Returns the rows and, where any is drawn
-- in, how far each is (0 for the others).
function M.Wrap(text, width, measure, hang)
    local rows, indents, carried = {}, nil, 0
    for paragraph in (text .. '\n'):gmatch('(.-)\n') do
        paragraph = paragraph:gsub('\r', '')
        if paragraph == '' then rows[#rows + 1] = '' end
        local boundaries, first = Boundaries(paragraph), 1
        local indent, full = 0, width
        if hang then
            local stamp = M.Stamp(paragraph)
            if stamp then
                carried = measure(stamp .. ' ')
                if carried * 2 >= full then carried = 0 end
            else
                indent = carried
            end
        end
        while first < #boundaries do
            local width = full - indent
            local low, high, best = first + 1, #boundaries, first + 1
            while low <= high do
                local mid = math.floor((low + high) / 2)
                if measure(paragraph:sub(boundaries[first] + 1, boundaries[mid])) <= width then
                    best, low = mid, mid + 1
                else high = mid - 1 end
            end
            -- Prefer a word boundary. A word wider than the window still advances one glyph at least.
            local stop = boundaries[best]
            local piece = paragraph:sub(boundaries[first] + 1, stop)
            if best < #boundaries and not paragraph:sub(stop + 1, boundaries[best + 1]):match('^%s$') then
                local space = piece:match('^.*()%s')
                if space and space > 1 then
                    stop = boundaries[first] + space
                    while best > first + 1 and boundaries[best] > stop do best = best - 1 end
                    piece = paragraph:sub(boundaries[first] + 1, boundaries[best])
                end
            end
            rows[#rows + 1] = piece:gsub('%s+$', '')
            if indent > 0 then
                indents = indents or {}
                indents[#rows] = indent
            end
            indent = carried
            first = best
            while first < #boundaries and paragraph:sub(boundaries[first] + 1, boundaries[first + 1]):match('^%s$') do
                first = first + 1
            end
        end
    end
    if indents then
        for i = 1, #rows do indents[i] = indents[i] or 0 end
    end
    return rows, indents
end
-- Each box drawn a frame (two with the game's second log window) uses its full width and its scrollbar-reserved
-- width: the caches hold that many layouts and metrics, and a tail view per box, so the boxes do not evict each
-- other every frame.
local LAYOUTS, VIEWS = 4, 2
-- Up to LAYOUTS layouts (width, font, size). Wrapping is independent of channel filters and viewport offsets;
-- retain it per message, not per rendered viewport. Eviction in Add and reset in Clear bound storage to
-- retained messages in these layouts.
local function Wrapped(log, width, font, size, measure)
    local layouts = log.wraps or {}
    log.wraps = layouts
    for i, layout in ipairs(layouts) do
        if layout.width == width and layout.font == font and layout.size == size then
            if i > 1 then table.remove(layouts, i); table.insert(layouts, 1, layout) end
            return layout.messages
        end
    end
    local messages = {}
    table.insert(layouts, 1, { width = width, font = font, size = size, messages = messages })
    if #layouts > LAYOUTS then table.remove(layouts) end
    return messages
end
local function Lines(cache, message, text, width, measure, hang)
    local wrapped = cache[message]
    if not wrapped then
        local lines, indents = M.Wrap(text, width, measure, hang)
        wrapped = { lines = lines, indents = indents }
        cache[message] = wrapped
    end
    return wrapped
end
-- A message's text and spans without the timestamp at the start of each of its lines (and the spaces after it),
-- the spans moved up by as much; the same text and spans back where there is none, or nothing but stamps.
function M.Unstamp(text, spans)
    if type(text) ~= 'string' or not text:find('[', 1, true) then return text, spans end
    local out, moved, length, at, changed = {}, {}, 0, 1, false
    repeat
        local stop = text:find('\n', at, true)
        local last = stop or #text
        local paragraph = text:sub(at, last)
        local stamp = M.Stamp(paragraph)
        local cut = stamp and (#stamp + #paragraph:match('^[ \t]*', #stamp + 1)) or 0
        if cut > 0 then changed = true end
        local piece = paragraph:sub(cut + 1)
        if #piece > 0 then
            out[#out + 1] = piece
            for _, span in ipairs(rich.Slice(spans, at + cut, #piece) or {}) do
                moved[#moved + 1] = { first = span.first + length, last = span.last + length, bank = span.bank, slot = span.slot }
            end
            length = length + #piece
        end
        at = last + 1
    until not stop
    if not changed then return text, spans end
    local body = table.concat(out)
    if not body:find('%S') then return text, spans end
    return body, #moved > 0 and moved or nil
end
-- Whether the timestamps at the start of lines are shown (they are to begin with). A change forgets the layouts
-- and views, which hold each message as it is shown; the messages keep their stamps throughout.
function M.ShowStamps(log, shown)
    local hide = shown == false
    if (log.hideStamps == true) == hide then return end
    log.hideStamps = hide
    log.cache, log.metrics, log.wraps = nil, nil, nil
    log.revision = log.revision + 1
end
-- Whether wrapped rows are drawn in from the timestamp (Indent Wrapped Lines; not to begin with). A change forgets
-- the layouts and views, as ShowStamps.
function M.Hang(log, on)
    on = on == true
    if (log.hang == true) == on then return end
    log.hang = on
    log.cache, log.metrics, log.wraps = nil, nil, nil
    log.revision = log.revision + 1
end
-- Whether a row's timestamp is marked to be drawn dimmed (Dim Timestamps; not to begin with): a span over it with
-- dim set, in place of the colours its writer gave it. A change forgets the views, which hold the rows' spans.
function M.DimStamps(log, on)
    on = on == true
    if (log.dimStamps == true) == on then return end
    log.dimStamps = on
    log.cache = nil
    log.revision = log.revision + 1
end
-- Dim Timestamps and Indent Wrapped Lines, told to the two logs drawn
function M.StampLook(log, sample, dim, hang)
    M.DimStamps(log, dim); M.Hang(log, hang)
    M.DimStamps(sample, dim); M.Hang(sample, hang)
end
-- A row's spans with one over the timestamp it starts with, dim set; the same spans where it starts with none
function M.Dimmed(text, spans)
    local stamp = M.Stamp(text)
    if not stamp then return spans end
    local painted = rich.Paint(spans, 1, #stamp, 0, 0)
    for _, span in ipairs(painted) do
        if span.first == 1 and span.last == #stamp then span.dim = true end
    end
    return painted
end
-- A message's text and spans as they are shown: without their stamps while those are hidden (worked out once
-- for each message, and kept on it)
local function Shown(log, message)
    if not log.hideStamps then return message.text, message.spans end
    local shown = message.shown
    if not shown then
        local text, spans = M.Unstamp(message.text, message.spans)
        shown = { text = text, spans = spans }
        message.shown = shown
    end
    return shown.text, shown.spans
end
M.Shown = Shown
local function Offsets(wrapped, text)
    if wrapped.offsets then return wrapped.offsets end
    local offsets, at = {}, 1
    for n, line in ipairs(wrapped.lines) do
        offsets[n] = text:find(line, at, true) or at
        at = offsets[n] + #line
        if text:sub(at, at) == '\n' then at = at + 1 end
    end
    wrapped.offsets = offsets
    return offsets
end

-- modes, where given, chooses the messages shown: a set of chat modes (a channel of the full log), or a
-- function of the message (the game's routing between its two log windows). The same value (the same
-- table or function) keeps the caches; nil shows them all.
local function Shows(modes, message)
    if not modes then return true end
    if type(modes) == 'function' then return modes(message) == true end
    return modes[message.mode] == true
end
-- Total wrapped rows plus cumulative row counts by newest-message index. Used by the scrollbar
-- and keyboard browser to describe the same viewport. Cached separately from the tail layout.
function M.Metrics(log, width, font, size, measure, modes)
    local cache = log.metrics or {}
    for _, cached in ipairs(cache) do
        if cached.width == width and cached.font == font and cached.size == size and cached.modes == modes then
            if cached.revision == log.revision then return cached end
        end
    end
    local wrapped = Wrapped(log, width, font, size, measure)
    local metrics = {revision=log.revision,width=width,font=font,size=size,modes=modes,total=0,newer={[0]=0},counts={}}
    local index = 0
    for i=#log.messages,1,-1 do
        local message = log.messages[i]
        if Shows(modes, message) then
            index = index+1
            local count = #Lines(wrapped, message, (Shown(log, message)), width, measure, log.hang).lines
            metrics.counts[message] = count
            metrics.total = metrics.total + count
            metrics.newer[index] = metrics.total
        end
    end
    table.insert(cache,1,metrics)
    if #cache > LAYOUTS then table.remove(cache) end
    log.metrics = cache
    return metrics
end

-- modes, if given, chooses the messages shown (a set of chat modes, or a function of the message, as above);
-- nil shows them all. newer: how many of the newest of those to leave out, to look further back (0 for the newest).
-- Each row has its message: index, its place counting back from the newest shown by modes (1 the
-- newest), and message itself (text and mode); offset, where the row's text starts in the message's text as shown
-- (M.Shown: without its stamps while they are hidden), 1-based in bytes.
function M.Tail(log, width, font, size, measure, rowCount, modes, newer, rowOffset)
    rowCount = math.max(1, math.min(2048, math.floor(tonumber(rowCount) or M.Rows)))
    newer = math.max(0, math.floor(tonumber(newer) or 0))
    rowOffset = math.max(0, math.min(M.Capacity*(M.MaxBytes+1), math.floor(tonumber(rowOffset) or 0)))
    local requestedOffset = rowOffset
    local views = log.cache or {}
    for _, cache in ipairs(views) do
        if cache.revision == log.revision and cache.width == width and cache.font == font and cache.size == size
            and cache.rowCount == rowCount and cache.modes == modes and cache.newer == newer and cache.rowOffset == rowOffset then
            return cache.rows, cache.actualOffset, cache.overflow
        end
    end
    local wrapped = Wrapped(log, width, font, size, measure)
    local groups, count, index, remaining = {}, 0, 0, false
    for i = #log.messages, 1, -1 do
        local message = log.messages[i]
        if Shows(modes, message) then
            index = index + 1
            if index > newer then
                local text, spans = Shown(log, message)
                local entry = Lines(wrapped, message, text, width, measure, log.hang)
                local lines, offsets = entry.lines, Offsets(entry, text)
                groups[#groups + 1] = { lines = lines, offsets = offsets, indents = entry.indents, spans = spans, mode = message.mode, index = index, message = message }
                count = count + #lines
                if count >= rowCount + rowOffset then
                    for j = i - 1, 1, -1 do
                        if Shows(modes, log.messages[j]) then remaining = true; break end
                    end
                    break
                end
            end
        end
    end
    local rows = {}
    rowOffset = math.min(rowOffset, math.max(0, count - rowCount))
    local skip = math.max(0, count - rowCount - rowOffset)
    for i = #groups, 1, -1 do
        local group = groups[i]
        for line, text in ipairs(group.lines) do
            -- first: the message's first row, where a timestamp would be
            if skip > 0 then skip = skip - 1
            elseif #rows < rowCount then
                local spans = rich.Slice(group.spans, group.offsets[line], #text)
                if log.dimStamps then spans = M.Dimmed(text, spans) end
                rows[#rows + 1] = { text = text, mode = group.mode, first = line == 1, index = group.index, message = group.message,
                    offset = group.offsets[line], spans = spans, indent = group.indents and group.indents[line] or 0 }
            end
        end
    end
    local overflow = remaining or count > rowCount
    table.insert(views, 1, { revision = log.revision, width = width, font = font, size = size, rowCount = rowCount, modes = modes,
        newer = newer, rowOffset = requestedOffset, actualOffset = rowOffset, overflow = overflow, rows = rows })
    if #views > VIEWS then table.remove(views) end
    log.cache = views
    return rows, rowOffset, overflow
end
-- The expanded log's fill: the game gives a page of its own rows, fewer than fit the box at the chat's Font Size, and
-- the room above them is filled with older lines from this history.
-- Whether the rows after the first (texts, the game's rows as shown, oldest first, each trimmed) follow in the
-- history from message j's byte pos on: each next row the next text there, past any space, in that message or the
-- next ones modes shows
local function Follows(log, modes, j, pos, texts)
    local messages = log.messages
    local text = Shown(log, messages[j])
    for r = 2, #texts do
        local want = texts[r]
        if want ~= '' then
            local s = text:find('%S', pos)
            while not s do
                repeat j = j + 1 until j > #messages or Shows(modes, messages[j])
                if j > #messages then return false end
                text = Shown(log, messages[j])
                s = text:find('%S')
            end
            if text:sub(s, s + #want - 1) ~= want then return false end
            pos = s + #want
        end
    end
    return true
end
-- Where the game's topmost row is in the history: the newest message modes shows whose shown text holds texts[1]
-- with the rows after it following (Follows). Returns the message's index and the byte the row starts at, or nil
-- (a row the history never kept, or kept in other words: nothing is filled).
function M.Anchor(log, texts, modes)
    local first = texts[1]
    if type(first) ~= 'string' or first == '' then return nil end
    local messages = log.messages
    for j = #messages, 1, -1 do
        if Shows(modes, messages[j]) then
            local text = Shown(log, messages[j])
            local at = text:find(first, 1, true)
            while at do
                if Follows(log, modes, j, at + #first, texts) then return j, at end
                at = text:find(first, at + 1, true)
            end
        end
    end
    return nil
end
-- Up to count rows older than byte offset of message index, the newest first: what that message has before the
-- offset, then the messages before it that modes shows, each wrapped to width as the compact log wraps (Indent
-- Wrapped Lines and Dim Timestamps with it). Each row: text, spans, mode, indent.
function M.Older(log, index, offset, width, measure, count, modes)
    local rows = {}
    local function Push(message, text, spans)
        if not text:find('%S') then return end
        local lines, indents = M.Wrap(text, width, measure, log.hang)
        local offsets = Offsets({ lines = lines }, text)
        for n = #lines, 1, -1 do
            if #rows >= count then return end
            local row = rich.Slice(spans, offsets[n], #lines[n])
            if log.dimStamps then row = M.Dimmed(lines[n], row) end
            rows[#rows + 1] = { text = lines[n], spans = row, mode = message.mode, indent = indents and indents[n] or 0 }
        end
    end
    local message = log.messages[index]
    if not message then return rows end
    local text, spans = Shown(log, message)
    Push(message, text:sub(1, math.max(0, offset - 1)), spans)
    for i = index - 1, 1, -1 do
        if #rows >= count then break end
        message = log.messages[i]
        if Shows(modes, message) then Push(message, Shown(log, message)) end
    end
    return rows
end
-- How many messages modes shows (all of them for nil).
function M.Count(log, modes)
    if not modes then return #log.messages end
    local count = 0
    for _, message in ipairs(log.messages) do
        if Shows(modes, message) then count = count + 1 end
    end
    return count
end
-- A timestamp at the start of a line, as Ashita's timestamps write it ([23:55:59], [11:55 PM]), or nil.
function M.Stamp(text)
    return type(text) == 'string' and text:match('^(%[%d%d?:%d%d[%d:]*%s?[AaPp]?[Mm]?%])') or nil
end
return M
