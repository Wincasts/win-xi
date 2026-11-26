-- Job icons, from PNG files the user has: parse comes with none. Each is <abbreviation>.png in lower case
-- (war.png, mnk.png, ...), looked for in the first of Folders that holds any PNG: parse's own
-- assets\jobs, then phxpresence's assets\jobs (an addon some have, whose icons are named so). The folder is
-- looked for once, the first time an icon is wanted; a job's icon is loaded the first time that job is
-- wanted, made Size pixels square, and kept for as long as parse is loaded. A job with no file (or none
-- that loads) is remembered as having none, so nothing is looked for again each frame.
--
--     icons.Get(job)       a texture handle for imgui's draw lists (list:AddImage), or nil
--     icons.Draw(list, handle, x, y, size, color)   the icon drawn size pixels square at x, y
local ffi = require('ffi')
local view = require('parse_view')
local M = { Size = 32 }
local folder = nil -- the folder the icons are in, false where none has any, nil before it is looked for
local handles, kept = {}, {} -- job -> handle (false: none); the textures themselves, held so they are not let go
-- Where the icons are looked for, in order: parse's own folder, then phxpresence's beside it
function M.Folders()
    local own = type(addon) == 'table' and type(addon.path) == 'string' and addon.path or ''
    if own ~= '' and not own:find('[\\/]$') then own = own .. '\\' end
    local addons = own:match('^(.*[\\/])[^\\/]+[\\/]$')
    local list = { own .. 'assets\\jobs\\' }
    if addons then list[2] = addons .. 'phxpresence\\assets\\jobs\\' end
    return list
end
local function Folder()
    if folder == nil then
        folder = false
        for _, path in ipairs(M.Folders()) do
            local ok, files = pcall(ashita.fs.get_directory, path, '.*\\.png')
            if ok and type(files) == 'table' and #files > 0 then folder = path; break end
        end
    end
    return folder
end
-- One file made a texture: a handle, or false. A field, so a check can stand in for it.
function M.Load(path)
    local d3d = require('d3d8')
    local device = d3d.get_device()
    if device == nil or not ashita.fs.exists(path) then return false end
    local pointer = ffi.new('IDirect3DTexture8*[1]')
    if ffi.C.D3DXCreateTextureFromFileExA(device, path, M.Size, M.Size, 1, 0, ffi.C.D3DFMT_A8R8G8B8, ffi.C.D3DPOOL_MANAGED,
            ffi.C.D3DX_DEFAULT, ffi.C.D3DX_DEFAULT, 0, nil, nil, pointer) ~= ffi.C.S_OK then
        return false
    end
    local texture = d3d.gc_safe_release(ffi.cast('IDirect3DTexture8*', pointer[0]))
    kept[#kept + 1] = texture
    return tonumber(ffi.cast('uint32_t', texture))
end
function M.Get(job)
    if job == nil then return nil end
    local handle = handles[job]
    if handle == nil then
        handle = false
        local abbr = view.JobAbbr(job)
        local where = abbr and Folder()
        if where then
            local ok, made = pcall(M.Load, where .. abbr:lower() .. '.png')
            handle = ok and made or false
        end
        handles[job] = handle
    end
    return handle or nil
end
-- For a check: forget the folder and every icon, so they are looked for again
function M.Forget() folder, handles = nil, {} end
local from, to, uvFrom, uvTo = { 0, 0 }, { 0, 0 }, { 0, 0 }, { 1, 1 }
function M.Draw(list, handle, x, y, size, color)
    from[1], from[2], to[1], to[2] = x, y, x + size, y + size
    list:AddImage(handle, from, to, uvFrom, uvTo, color)
end
return M
