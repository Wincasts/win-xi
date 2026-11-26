-- The minimal views' pure parts: which look is chosen, the numbers as they are written, and whose row is
-- the player's. Nothing here draws, so a check can require it without imgui.
local M = {}
-- The Theme dropdown's choices, in its order. full is the table window; the rest are minimal looks.
M.Views = {
    { key = 'hierarchy', label = 'Hierarchy' },
    { key = 'underline', label = 'Underline Bars' },
    { key = 'bars', label = 'Smoke Bars' },
    { key = 'ticker', label = 'Ticker' },
    { key = 'plain', label = 'Plain' },
    { key = 'full', label = 'Full Window' },
}
M.Default = 'hierarchy'
-- The minimal view's stats, each switched on its own apart from the full view's columns, in the order they
-- are drawn (the new looks draw DPS last). width: the column's at 12 pixels.
M.Stats = {
    { key = 'share', option = 'minimalShare', width = 38 },
    { key = 'damage', option = 'minimalDamage', width = 58 },
    { key = 'dps', option = 'minimalDPS', width = 56 },
    { key = 'melee', option = 'minimalMelee', width = 52 },
    { key = 'ranged', option = 'minimalRanged', width = 52 },
    { key = 'magic', option = 'minimalMagic', width = 58 },
    { key = 'ws_count', option = 'minimalWSCount', width = 48 },
    { key = 'ws_accuracy', option = 'minimalWSAccuracy', width = 52 },
    { key = 'ws_unknown', option = 'minimalWSUnknown', width = 48 },
    { key = 'magic_accuracy', option = 'minimalMagicAccuracy', width = 52 },
    { key = 'magic_resists', option = 'minimalMagicResists', width = 48 },
}
M.DPSWidth = 56
local known = {}
for _, view in ipairs(M.Views) do known[view.key] = true end
M.Names = 'hierarchy, underline, bars, ticker, plain or full'
function M.Valid(view) return type(view) == 'string' and known[view] == true end
-- A minimal look (not the table window)
function M.Minimal(view) return M.Valid(view) and view ~= 'full' end
-- The view a settings file asks for: its own where it has one; a file from before Theme (0.7 and older,
-- with no view) keeps the window it had, the minimal one becoming Hierarchy. A new install's defaults
-- say minimal, so it starts on Hierarchy too.
function M.Resolve(view, minimal)
    if M.Valid(view) then return view end
    return minimal and M.Default or 'full'
end
-- view and lastMinimal made sound in a settings table (parse's onSettings)
function M.Settle(options)
    options.view = M.Resolve(options.view, type(options.minimal) == 'table' and options.minimal[1] == true)
    if not M.Minimal(options.lastMinimal) then options.lastMinimal = M.Default end
    if options.view ~= 'full' then options.lastMinimal = options.view end
end
-- 131480 -> 131,480
function M.Thousands(value)
    local digits = ('%.0f'):format(value)
    local sign = ''
    if digits:sub(1, 1) == '-' then sign, digits = '-', digits:sub(2) end
    local head = #digits % 3
    if head == 0 then head = 3 end
    if #digits <= 3 then return sign .. digits end
    return sign .. digits:sub(1, head) .. digits:sub(head + 1):gsub('(%d%d%d)', ',%1')
end
-- 546800 -> 546.8K, below a thousand as it is
function M.Compact(value)
    if value >= 1000000 then return ('%.1fM'):format(value / 1000000) end
    if value >= 1000 then return ('%.1fK'):format(value / 1000) end
    return ('%.0f'):format(value)
end
-- A number in the new looks: K/M with Compact Numbers, else with thousands separators
function M.Number(value, compact)
    if compact then return M.Compact(value) end
    return M.Thousands(value)
end
-- 180 -> 3:00; an hour or more -> 1:02:03
function M.Time(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if hours > 0 then return ('%d:%02d:%02d'):format(hours, minutes, seconds % 60) end
    return ('%d:%02d'):format(minutes, seconds % 60)
end
-- The one figure the Ticker shows after each name: Share, else DPS, else Damage, as they are switched on
function M.TickerFigure(options)
    if options.minimalShare[1] then return 'share' end
    if options.minimalDPS[1] then return 'dps' end
    if options.minimalDamage[1] then return 'damage' end
    return nil
end
-- The end of a row's key that marks the player's own: rows are keyed '<zone visit>:<server id>', the
-- owner's key where pets are combined, so the player's row (with their pet in it) ends in their id, and
-- a pet's own row, uncombined, ends in the pet's. nil where there is no player.
function M.MineSuffix(id)
    id = tonumber(id)
    if not id or id == 0 then return nil end
    return (':%.0f'):format(id)
end
function M.IsMine(key, suffix)
    return suffix ~= nil and type(key) == 'string' and #key > #suffix
        and key:find(suffix, #key - #suffix + 1, true) ~= nil
end
-- What the lists count (the Measure setting, /parse measure), in the dropdown's order. ledger and
-- categories are the snapshot's; word is the looks' header word, lower the summary lines'; waiting is said
-- while there is nothing yet.
M.Measures = {
    { key = 'damage', label = 'Damage', word = 'DAMAGE', lower = 'damage', ledger = 'dealt', waiting = 'Waiting for damage' },
    { key = 'taken', label = 'Damage Taken', word = 'TAKEN', lower = 'taken', ledger = 'taken', waiting = 'Waiting for damage taken' },
    { key = 'healing', label = 'Healing', word = 'HEALING', lower = 'healing', ledger = 'healing', waiting = 'Waiting for healing' },
    { key = 'chains', label = 'Skillchains And Bursts', word = 'CHAINS', lower = 'chains', ledger = 'dealt',
        categories = { skillchain = true, burst = true }, waiting = 'Waiting for skillchains and bursts' },
}
M.MeasureNames = 'damage, taken, healing or chains'
local measures = {}
for _, measure in ipairs(M.Measures) do measures[measure.key] = measure end
function M.ValidMeasure(key) return type(key) == 'string' and measures[key] ~= nil end
-- The measure of that key, Damage for anything else
function M.Measure(key) return measures[key] or measures.damage end
-- The stats and columns that mean something whatever the measure; the rest (hit rates, WS, magic) only
-- for Damage
M.EveryMeasure = { actor = true, share = true, damage = true, dps = true }
function M.ForMeasure(key, measure) return measure == nil or measure == 'damage' or M.EveryMeasure[key] == true end
-- A fight as the views name it: short in the minimal looks, in full in the full window and the breakdown
function M.FightTag(number, name) return ('#%d %s'):format(number, name or '') end
function M.FightTitle(number, name) return ('Fight %d: %s'):format(number, name or '') end
M.NoFight = 'No fight yet'

-- The made-up people (test preview, organizing) have no player among them: this one stands for "you",
-- so the colour can be seen
M.PreviewMine = 4
-- The foot line's parts ("Lv 62  /  8,560 to next  /  12,400 EXP/h": three), to be spread over a width
function M.Parts(words)
    local parts = {}
    if not words then return parts end
    local from = 1
    while true do
        local a, b = words:find('  /  ', from, true)
        parts[#parts + 1] = words:sub(from, (a or 0) - 1)
        if not a then break end
        from = b + 1
    end
    return parts
end
-- How far in part i starts, the parts (widths, their sum) spread over width: the first at the left, the
-- last ending at the right, the room between them equal; one part alone stays at the left
-- Scrolling the minimal view: of total rows, shown at a time, those from the one after offset. Scroll
-- keeps an offset within what there is; More is the line under the rows, saying how many are out of
-- sight above and below ("+3 more" at the top, "+2 above  /  +1 more", "+3 above" at the bottom), or nil
-- where every row is shown.
function M.Scroll(offset, total, shown)
    return math.max(0, math.min(math.floor(offset or 0), total - shown))
end
function M.More(total, shown, offset)
    local hidden = total - shown
    if hidden <= 0 then return nil end
    local above = M.Scroll(offset, total, shown)
    local below = hidden - above
    if above == 0 then return ('+%d more'):format(below) end
    if below == 0 then return ('+%d above'):format(above) end
    return ('+%d above  /  +%d more'):format(above, below)
end
-- Jobs. The Job setting (options.job): how a person's job is shown beside their name; Job Shown
-- (options.jobShown): the main job alone or with the support job. One pair of settings for every view.
M.JobDisplays = {
    { key = 'off', label = 'Off' }, { key = 'icon', label = 'Icon' }, { key = 'text', label = 'Text' },
    { key = 'both', label = 'Icon And Text' },
}
M.JobShownChoices = { { key = 'both', label = 'Main And Sub' }, { key = 'main', label = 'Main Only' } }
local displays, shownChoices = {}, {}
for _, choice in ipairs(M.JobDisplays) do displays[choice.key] = true end
for _, choice in ipairs(M.JobShownChoices) do shownChoices[choice.key] = true end
function M.ValidJob(key) return type(key) == 'string' and displays[key] == true end
function M.ValidJobShown(key) return type(key) == 'string' and shownChoices[key] == true end
-- A job's abbreviation by its id ('WAR' for 1) from winxi.jobs (the chosen server's data), nil where
-- there is none (0, or no data installed). Kept once found.
local abbreviations = {}
function M.JobAbbr(id)
    id = tonumber(id)
    if not id or id <= 0 then return nil end
    local known = abbreviations[id]
    if known then return known end
    local ok, jobs = pcall(require, 'winxi.jobs')
    local found, record = false, nil
    if ok and type(jobs) == 'table' then found, record = pcall(jobs.Get, id) end
    local words = found and type(record) == 'table' and record.Abbreviation or nil
    if type(words) ~= 'string' or words == '' or words == 'NONE' then return nil end
    abbreviations[id] = words
    return words
end
-- A person's job in words: 'WAR/NIN' for mode 'both', 'WAR' for 'main', or with the support job unknown
-- (or 0); '' where the main job is not known. abbr(id): a job's abbreviation (M.JobAbbr if not given).
-- Kept once made, for the default abbreviations.
local jobWords = { both = {}, main = {} }
function M.JobWords(job, sub, mode, abbr)
    job, sub = tonumber(job) or 0, tonumber(sub) or 0
    if job <= 0 then return '' end
    local kept = not abbr and jobWords[mode == 'main' and 'main' or 'both'] or nil
    local at = job * 256 + (mode == 'main' and 0 or sub)
    if kept and kept[at] then return kept[at] end
    abbr = abbr or M.JobAbbr
    local main = abbr(job)
    if not main then return '' end
    local words = main
    if mode ~= 'main' and sub > 0 then
        local second = abbr(sub)
        if second then words = main .. '/' .. second end
    end
    if kept then kept[at] = words end
    return words
end
function M.Spread(i, widths, sum, width)
    local between = #widths > 1 and math.max(0, width - sum) / (#widths - 1) or 0
    local x = 0
    for k = 1, i - 1 do x = x + widths[k] + between end
    return math.floor(x + 0.5)
end
return M
