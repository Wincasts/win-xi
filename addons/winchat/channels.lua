-- Channel names and tabs, by the game's chat mode (text_in's mode, low byte). Outgoing and incoming
-- lines have their own modes: 4 a tell sent, 12 one received, and so on. The game is asked only inside the
-- functions that read it (GameMode, Process, Started, the hand-over's place, Title).
local M = {}

local function Set(list)
    local set = {}
    for _, mode in ipairs(list) do set[mode] = true end
    return set
end

-- Sent and received modes: 1 a line said, 9 one heard, and so on (received is sent + 8). Yell, Phoenix's
-- cross-zone shout, is 3 and 11.
local say, shout, yell, tell, party = Set{ 1, 9 }, Set{ 2, 10 }, Set{ 3, 11 }, Set{ 4, 12 }, Set{ 5, 13 }
local linkshell, linkshell2 = Set{ 6, 14, 205 }, Set{ 213, 214, 217 }
local unity = Set{ 211, 212 }

-- The game's full log has a tab for each channel, Square moving between them left to right. Its filter
-- is the channel's number, not the tab's place: as seen in the game (Square through every tab, the
-- title each showed), Window 0, Party 1, Linkshell 2, Say 3, Tell 4, Shout 5, Unity 6, Linkshell 2 7,
-- Window 2 8, Assist J 9, Assist E 10. The order is the client's own table (032F8700, the pairs at
-- 0352F940 of a filter and its tab's art): Window, Window 2 (only while the game's second log window
-- setting, config B4, is on), Say, Tell, Party, Linkshell 1, Linkshell 2, Assist (E) and Assist (J)
-- (Assist (J) first in a Japanese client), Unity and Shout; place is that, for the title, and name what
-- the tab says (tab, where given, what winchat's tab says, short). Each shows the modes of its channel, sent and received; Window shows everything. Which
-- Assist channel has modes 220/221 and which 222/223 is a guess, FancyChat listing 220 and 222 as
-- assist without saying which is which.
M.Filters = {
    [0] = { name = 'Window', tab = 'Win 1', place = 1 },
    [8] = { name = 'Window 2', tab = 'Win 2', place = 2 },
    [3] = { name = 'Say', place = 3, modes = say },
    [4] = { name = 'Tell', place = 4, modes = tell },
    [1] = { name = 'Party', place = 5, modes = party },
    [2] = { name = 'Linkshell 1', tab = 'LS 1', place = 6, modes = linkshell },
    [7] = { name = 'Linkshell 2', tab = 'LS 2', place = 7, modes = linkshell2 },
    [10] = { name = 'Assist (E)', tab = 'A (E)', place = 8, modes = Set{ 220, 221 } },
    [9] = { name = 'Assist (J)', tab = 'A (J)', place = 9, modes = Set{ 222, 223 } },
    [6] = { name = 'Unity', place = 10, modes = unity },
    [5] = { name = 'Shout', place = 11, modes = Set{ 2, 10, 3, 11 } }, -- yells too: the game has no Yell tab
}
local tabCount = 0
for _ in pairs(M.Filters) do tabCount = tabCount + 1 end
-- Each tab's art (the owner's sprites at +80 + art * 8, which uihook names a measured tab by) to its filter,
-- as the client's table pairs them: whatever order the game draws them in, a tab is named by its art.
M.Art = { [0] = 0, [1] = 8, [2] = 3, [3] = 4, [4] = 1, [5] = 2, [6] = 7, [7] = 9, [8] = 10, [9] = 6, [10] = 5 }

-- The expanded title: the tab's name and its place along the top, 'Window 1/10'; made once each.
local titles = {}
function M.FilterTitle(filterValue)
    local filter = M.Filters[filterValue]
    if not filter then return nil end
    titles[filterValue] = titles[filterValue] or ('%s %d/%d'):format(filter.name, filter.place, tabCount)
    return titles[filterValue]
end

-- The channel a line the player sent went out on, by its mode; nil for anything else.
local sent = { [1] = 'Say', [2] = 'Shout', [3] = 'Yell', [4] = 'Tell', [5] = 'Party', [6] = 'Linkshell',
    [213] = 'Linkshell 2' }
function M.Sent(mode) return sent[mode] end

-- The channel a typed line names with its command (/p hello), or nil where it names none.
local commands = { s = 'Say', say = 'Say', sh = 'Shout', shout = 'Shout', y = 'Yell', yell = 'Yell',
    p = 'Party', party = 'Party', l = 'Linkshell', linkshell = 'Linkshell', l2 = 'Linkshell 2',
    linkshell2 = 'Linkshell 2', t = 'Tell', tell = 'Tell', u = 'Unity', unity = 'Unity' }
function M.Typed(text)
    if type(text) ~= 'string' then return nil end
    local command = text:match('^%s*/(%w+)%s') or text:match('^%s*/(%w+)$')
    return command and commands[command:lower()] or nil
end

-- Observe /cm without consuming it: FFXI still changes the actual input mode.
function M.ModeCommand(text)
    if type(text) ~= 'string' then return nil end
    local command, mode = text:lower():match('^%s*/(%w+)%s+(%w+)%s*$')
    if command == 'cm' or command == 'chatmode' then return commands[mode] end
end

-- The game's own chat mode, read from the client: its /cm command keeps an object (the pointer its handler loads,
-- found by that code's bytes) with the mode's command at +8 as text ('/party ', '/tell Name '; +0x108 is its number,
-- +0x88 and +0x10C the mode before). The channel's name, or nil where the client is not read (the tests, another
-- client build): then what /cm was seen to choose stands in.
local modeGlobal, modeText, modeName
function M.GameMode()
    local memory = ashita and ashita.memory
    if not memory then return nil end
    if modeGlobal == nil then
        local ok, at = pcall(memory.find, 'FFXiMain.dll', 0, '8B0D????????5685C975088B4424105EF7D8C3833D', 2, 0)
        modeGlobal = ok and type(at) == 'number' and at ~= 0 and memory.read_uint32(at) or false
    end
    if not modeGlobal or modeGlobal == 0 then return nil end
    local object = memory.read_uint32(modeGlobal)
    if not object or object == 0 then return nil end
    local text = memory.read_string(object + 8, 16)
    if text ~= modeText then modeText, modeName = text, M.Typed(text) end
    return modeName
end

-- The mode /cm chose, kept through a reload of the addon: saved with the game's process, and given back once, as
-- the addon's settings are first loaded, only in that same process (a game started again speaks in Say). The game
-- does not tell its mode; this is what was last seen chosen.
local process, restored
function M.Process()
    if process == nil then
        local ok, presence = pcall(require, 'winxi.presence')
        local found, id = pcall(function() return tonumber(presence.Kernel.winxi_presence_GetCurrentProcessId()) end)
        process = ok and found and id or false
    end
    return process or nil
end
-- When this run of the game began (the process's creation time, as text), or nil where it cannot be read (the
-- tests). Wine gives a game started again the same few process ids, so the id alone does not name a run.
local started
function M.Started()
    if started == nil then
        local ok, value = pcall(function()
            local ffi = require('ffi')
            pcall(ffi.cdef, [[
                void* __stdcall winchat_GetCurrentProcess(void) __asm__("GetCurrentProcess");
                int __stdcall winchat_GetProcessTimes(void*, uint32_t*, uint32_t*, uint32_t*, uint32_t*) __asm__("GetProcessTimes");
            ]])
            local kernel = ffi.load('kernel32')
            local times = ffi.new('uint32_t[8]')
            if kernel.winchat_GetProcessTimes(kernel.winchat_GetCurrentProcess(), times, times + 2, times + 4, times + 6) == 0 then return nil end
            return ('%08x%08x'):format(tonumber(times[1]), tonumber(times[0]))
        end)
        started = ok and value or false
    end
    return started or nil
end
local function HandOverFolder()
    return (AshitaCore:GetInstallPath():gsub('[\\/]+$', '')) .. '\\config\\addons\\winchat\\'
end
-- Where the history is handed over a reload, and the key that names this run of the game and this character
-- (log.HandOver): the process, when it began and the character; nil where the process or the character is not known.
-- Each process and character has a file of its own, so two clients of one install do not take each other's.
function M.HandOverPlace()
    local pid = M.Process()
    local ok, folder, id = pcall(function()
        return HandOverFolder(), AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0)
    end)
    if not pid or not ok or type(folder) ~= 'string' or type(id) ~= 'number' or id == 0 then return nil end
    local began = M.Started()
    return folder .. ('handover_%d_%d.lua'):format(pid, id), began and ('%d:%s:%d'):format(pid, began, id) or ('%d:%d'):format(pid, id)
end
-- The hand-overs no reload will take up, removed: a game that closes writes one as winchat unloads, and nothing
-- loads again to read it. Every hand-over in the folder but own (this run's) that stale(path) says is old, the
-- single handover.lua of before 0.25 with them. Returns how many were removed.
function M.SweepHandOvers(own, stale)
    local ok, folder, names = pcall(function()
        local folder = HandOverFolder()
        return folder, ashita.fs.get_directory(folder, 'handover.*\\.lua')
    end)
    if not ok or type(names) ~= 'table' then return 0 end
    local removed = 0
    for _, name in ipairs(names) do
        name = tostring(name)
        local path = folder .. name
        if path ~= own and name:match('^handover[_%d]*%.lua$') and stale(path) and os.remove(path) then removed = removed + 1 end
    end
    return removed
end
-- Whether two sets of pearls as RememberPearls gives them are the same (two of nothing are)
function M.SamePearls(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return a == nil and b == nil end
    for _, key in ipairs({ 'pid', 'bag1', 'index1', 'bag2', 'index2' }) do
        if a[key] ~= b[key] then return false end
    end
    return true
end
-- What to save for a mode chosen (nil without the process known)
function M.Remember(name, pid)
    if type(name) ~= 'string' or not pid then return nil end
    return { name = name, pid = pid }
end
-- The mode saved, the first time asked and in the process that saved it; nil otherwise
function M.Restore(saved, pid)
    local first = not restored
    restored = true
    if not first or type(saved) ~= 'table' or not pid or saved.pid ~= pid then return nil end
    for _, name in pairs(commands) do if name == saved.name then return name end end
    return nil
end

-- The 0x0E0 equipped-linkshell packet identifies the bag/slot for each pearl.
-- These are NOT equipment slots in Ashita's inventory API (which has only 16).
local pearls = {}
-- Each pearl's title as last read: the inventory is read again when its pearl changes, and otherwise once a second
-- (its item may not be loaded yet, or be changed in its place), not every frame the log is titled with it
local pearlTitles = {}
function M.ResetLinkshells() pearls, pearlTitles = {}, {} end
function M.LinkshellPacket(data)
    if type(data) ~= 'string' or #data < 7 then return end
    local number, index, bag = data:byte(5, 7)
    if number == 1 or number == 2 then
        pearls[number] = index ~= 0 and { bag = bag, index = index } or nil
        pearlTitles[number] = nil
    end
end

-- The pearls kept through a reload of the addon, as the chat mode is: the server names them only as they are
-- equipped and on entering an area, so an addon loaded again would not know them until then, and the title would
-- say Linkshell 1 without its name. Remembered with the game's process; given back in that same process, for the
-- pearls not heard of since.
function M.RememberPearls(pid)
    if not pid then return nil end
    local saved = { pid = pid }
    for number = 1, 2 do
        local entry = pearls[number]
        if entry then saved['bag' .. number], saved['index' .. number] = entry.bag, entry.index end
    end
    return saved
end
function M.RestorePearls(saved, pid)
    if type(saved) ~= 'table' or not pid or saved.pid ~= pid then return end
    for number = 1, 2 do
        local bag, index = tonumber(saved['bag' .. number]), tonumber(saved['index' .. number])
        if not pearls[number] and bag and index and index ~= 0 then
            pearls[number] = { bag = bag, index = index }
            pearlTitles[number] = nil
        end
    end
end

-- Extra data stores six-bit letters MSB-first from byte offset 9: a (1) to z, A to Z, 0 to 9 (62).
-- Ignore trailing zero bytes and incomplete six-bit groups: padding with ones to a byte boundary
-- must not be combined with the next zero byte and mistaken for another letter. A full 63 ends it.
function M.LinkshellName(inventory, number)
    local bit = require('bit')
    local entry = pearls[number]
    if not entry then return nil end
    local item = inventory:GetContainerItem(entry.bag, entry.index)
    if not item or not item.Extra or not item.Id or item.Id == 0 or item.Id == 65535 then return nil end
    local extra = item.Extra
    local function byte(offset)
        if type(extra) == 'string' then return extra:byte(offset + 1) or 0 end
        return tonumber(extra[offset]) or 0
    end
    local last = 23 -- at most twenty letters (fifteen bytes)
    while last >= 9 and byte(last) == 0 do last = last - 1 end
    local alphabet, name = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789', {}
    for i = 0, math.min(20, math.floor((last - 8) * 8 / 6)) - 1 do
        local offset, shift = 9 + math.floor(i * 6 / 8), (i * 6) % 8
        local code = bit.band(bit.rshift(byte(offset) * 256 + byte(offset + 1), 10 - shift), 63)
        if code == 63 or code == 0 then break end
        name[#name + 1] = alphabet:sub(code, code)
    end
    local value = table.concat(name)
    return value ~= '' and value or nil
end

function M.Title(channel)
    local number = channel == 'Linkshell' and 1 or channel == 'Linkshell 2' and 2
    if not number then return channel end
    local known, now = pearlTitles[number], os.clock()
    if not known or now - known.time >= 1 or now < known.time then
        local ok, name = pcall(function()
            return M.LinkshellName(AshitaCore:GetMemoryManager():GetInventory(), number)
        end)
        known = { title = ('Linkshell %d'):format(number) .. (ok and name and (': ' .. name) or ''), time = now }
        pearlTitles[number] = known
    end
    return known.title
end

return M
