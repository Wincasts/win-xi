addon.name    = 'wxi'
addon.author  = 'win'
addon.version = '1.10'
addon.desc    = 'The look shared by every winxi addon, in one settings window of its own.'
addon.link    = 'https://github.com/Wincasts/win-xi'

-- winxi's appearance options, its layouts and whose game data it reads, in a window drawn with winxi
-- itself. Nine tabs:
--   Game Windows       the windows on the game screen: their colours, padding, drop shadow, font, and
--                      the styles (borders, backgrounds, frame titles, bars, bookends)
--   Icons              whether statuses have FFXIV's icons
--   Tooltips           every tooltip's colours, padding, size, width and delay, and whether they show
--   Widgets            every widget's soft shade (winxi.window's Widget kind, drawn straight over the
--                      game): how dark it is and how far past the widget it fades
--   Settings Windows   the settings windows' own colours, padding and font, every addon's
--   Cursor             the game's cursor: its style, palette, colours and size (winxi.cursor, changed in the game by uihook)
--   Organize           every winxi addon's windows shown with sample data, to be dragged into place, the
--                      alignment grid, snapping, Revert, and which addons show (winxi.organize: wxi is its
--                      host, and tells every addon; the addons heard and those left out are kept in its
--                      settings). While organizing a small Organize bar of its own holds Done, Alignment
--                      Grid, Snap, Revert and Settings; where it is dragged to is kept in the settings
--   Layouts            every addon's settings kept for each screen resolution (winxi.layouts)
--   Server Data        which server's data every winxi addon reads (winxi.gamedata's datasets), and what
--                      it was made from
-- Every change is to the shared theme, and so to every addon that follows it.
--
--   /winxi or /wxi   opens or closes the window
--   /wxi organize    switches Organize on or off (opening the window). Done on the Organize bar ends it
--                    too, as do logging out and unloading wxi; closing the window does not

-- The winxi this addon was made with, or a newer one: each addon is released with its own copy, so an
-- older one may have been put over it (winxi.version)
local winxiNeeded = 94 -- organize.HostRevert, Host's snap, shell's app:ShowTab (94), organize.HostSetAddons and the Addons section (93), widgets.WidgetAppearance, the Widgets tab (92), organize.Host (91), Cursor Palette (89), Cursor Size (87), widgets.CursorAppearance, the Cursor tab (86)
do
    local ok, found = pcall(require, 'winxi.version')
    local number = ok and type(found) == 'table' and found.Number or 0
    if number < winxiNeeded then
        local text = ('%s needs winxi %d or newer, and addons/libs/winxi is %d: install the newest release of any winxi addon.'):format(addon.name, winxiNeeded, number)
        print(('\30\68[%s]\30\01 %s'):format(addon.name, text))
        error(text, 0)
    end
end

require('common')
local imgui = require('imgui')
local shell = require('winxi.shell')
local widgets = require('winxi.widgets')
local layouts = require('winxi.layouts')
local gamedata = require('winxi.gamedata')
local cursor = require('winxi.cursor')
local organize = require('winxi.organize')
local window = require('winxi.window')
local bit = require('bit')

local function Say(text)
    print(('\30\68[%s]\30\01 %s'):format(addon.name, text))
end

-- The Layouts tab. The layouts kept are looked for again after one is saved or removed.
local kept = nil
local automatic = { true }
local removing = nil

local saveSentences = {} -- resolution -> the Save Layout row's sentence
local rowIds = {} -- a layout's name -> its buttons' labels

local function DrawLayouts()
    kept = kept or layouts.List()
    local resolution = layouts.Resolution() or '?'
    widgets.BeginLabels('wxi.layouts')

    if widgets.Header('Layouts', true) then
        widgets.BeginRow('Resolution', 'The size of the game window now. Each layout is kept for one resolution.')
        imgui.AlignTextToFramePadding()
        imgui.Text(resolution)
        widgets.EndRow()

        automatic[1] = layouts.IsAutomatic()
        if widgets.Check('Switch With Resolution', 'Starting the game at another resolution loads the layout kept for it, if there is one.', automatic, '##wxi.automatic') then
            layouts.SetAutomatic(automatic[1])
        end

        local pending = layouts.Pending()
        if pending ~= nil then
            widgets.BeginRow('Next Start', 'Uses this layout the next time the game starts, before a character logs in.')
            imgui.AlignTextToFramePadding()
            imgui.Text(pending)
            imgui.SameLine()
            if imgui.Button('Cancel##wxi.cancelPending') then
                layouts.CancelPending()
            end
            widgets.EndRow()
        end

        widgets.Gap()
        local sentence = saveSentences[resolution]
        if sentence == nil then
            sentence = ('Saves every addon\'s settings and the Winxi Theme as they are now, as the layout for %s.'):format(resolution)
            saveSentences[resolution] = sentence
        end
        if widgets.Action('Save Layout', sentence, 'Save Layout##wxi.save') and resolution ~= '?' then
            Say(('Kept %d settings files as the layout for %s.'):format(layouts.Save(resolution), resolution))
            kept = nil
        end
    end

    if widgets.Header('Saved Layouts') then
        if #(kept or {}) == 0 then
            widgets.Note('None yet.')
        end
        for _, name in ipairs(kept or {}) do
            local ids = rowIds[name]
            if ids == nil then
                ids = { name .. ' (this resolution)', 'Use##wxi.use.' .. name, 'Remove##wxi.remove.' .. name }
                rowIds[name] = ids
            end
            widgets.BeginRow(name == resolution and ids[1] or name, nil)
            if imgui.Button(ids[2]) then
                if layouts.Use(name) == 'now' then
                    Say(('Using the layout for %s.'):format(name))
                else
                    Say(('The layout for %s is used the next time the game starts.'):format(name))
                end
            end
            imgui.SameLine()
            if imgui.Button(ids[3]) then
                removing = name
                imgui.OpenPopup('Remove Layout?##wxi.remove')
            end
            widgets.EndRow()
        end

        if imgui.BeginPopup('Remove Layout?##wxi.remove') then
            imgui.Text(('Remove the layout kept for %s?'):format(removing or '?'))
            imgui.Separator()
            if imgui.Button('Remove##wxi.remove.confirm') then
                if removing then layouts.Delete(removing) end
                removing, kept = nil, nil
                imgui.CloseCurrentPopup()
            end
            imgui.SameLine()
            if imgui.Button('Cancel##wxi.remove.cancel') then
                removing = nil
                imgui.CloseCurrentPopup()
            end
            imgui.EndPopup()
        end
    end
end

-- The Organize tab: every winxi addon's windows, with sample data, to be dragged into place. Organize
-- lasts until Done on the Organize bar, /wxi organize, logging out or unloading wxi; it is not kept, nor
-- are Alignment Grid and Snap. Which addons show is kept: the settings' organizeAddons, addon name ->
-- shown (false: left out), every addon heard taking part (winxi.organize's host adds them).
local organizing = { false }
local gridOn = { true }
local snapOn = { true }
local addonShown = { true }
local addonRows = {} -- an addon's name -> its row's sentence and checkbox id: made once

local function ShowEvery(shown)
    local names = organize.HostAddons()
    for index = 1, #names do
        organize.HostSetShown(names[index], shown)
    end
end

local function DrawOrganize()
    widgets.BeginLabels('wxi.organize')
    if widgets.Header('Organize', true) then
        widgets.Check('Organize', 'Shows every winxi addon\'s windows with sample data so you can drag them into place, until you press Done on the Organize bar; dropping one window on another of the same addon links them.', organizing, '##wxi.organize')
        widgets.Check('Alignment Grid', 'Draws a grid over the screen while organizing, with bold lines through the centre.', gridOn, '##wxi.grid')
        widgets.Check('Snap', 'Lines a dragged window up with the screen\'s edges and centre, the grid and other windows; hold Alt to drag freely.', snapOn, '##wxi.snap')
        if widgets.Action('Revert', 'Puts every window back where it was when Organize was switched on.', 'Revert##wxi.revert') then
            organize.HostRevert()
        end
    end

    if widgets.Header('Addons') then
        local names = organize.HostAddons()
        if #names == 0 then
            widgets.Note('Addons are listed here once Organize has been switched on with them loaded.')
        else
            if widgets.Action('Show All', 'Shows every addon\'s windows while organizing.', 'Show All##wxi.organizeAll') then
                ShowEvery(true)
            end
            if widgets.Action('Show None', 'Shows no addon\'s windows while organizing.', 'Show None##wxi.organizeNone') then
                ShowEvery(false)
            end
            for index = 1, #names do
                local name = names[index]
                local row = addonRows[name]
                if row == nil then
                    row = { ('Shows %s\'s windows while organizing.'):format(name), '##wxi.organize.' .. name }
                    addonRows[name] = row
                end
                addonShown[1] = organize.HostShown(name)
                if widgets.Check(name, row[1], addonShown, row[2]) then
                    organize.HostSetShown(name, addonShown[1])
                end
            end
        end
    end
end

-- The Server Data tab: the servers there is data for, the one every addon reads, and what it was made from
local function DrawServerData()
    widgets.BeginLabels('wxi.server')
    if widgets.Header('Server Data', true) then
        local choices = {}
        for _, dataset in ipairs(gamedata.Datasets()) do
            choices[#choices + 1] = { key = dataset.Key, label = dataset.Name or dataset.Key }
        end
        if #choices == 0 then
            widgets.BeginRow('Server', 'There is no server data installed: install winxi with an addon that comes with it.')
            imgui.TextDisabled('None')
            widgets.EndRow()
        else
            local chosen = widgets.Dropdown('Server', 'Whose data every winxi addon reads: its monsters, spells, statuses and rules, as that server has them.',
                choices, gamedata.Dataset(), '##wxi.dataset')
            if chosen ~= nil and chosen ~= gamedata.Dataset() and gamedata.UseDataset(chosen) then
                Say(('Every winxi addon now reads %s\'s data.'):format(chosen))
            end
            local made = gamedata.Manifest().Source or {}
            widgets.BeginRow('Made From', 'The server\'s source the data was made from, and when.')
            imgui.AlignTextToFramePadding()
            imgui.Text(('%s %s %s'):format(made.Branch or '?', (made.Commit or '?'):sub(1, 9), (made.Committed or ''):sub(1, 10)))
            widgets.EndRow()
        end
    end
end

local app -- the commands below open its window
app = shell.New({
    -- organizeBar: where the Organize bar was dragged to ({ -1, -1 }: the top centre of the screen)
    defaults = T{ organizeAddons = T{ }, organizeBar = T{ -1, -1 } },
    configTitle = 'winxi Appearance',
    command = '/winxi',
    aliases = { '/wxi' },
    help = '/winxi or /wxi opens or closes the window; /wxi organize switches Organize on or off, as Done on the Organize bar ends it.',
    settingsLabel = 'Game Windows',
    -- no hooks: no Use Shared Theme checkbox, the shared theme is what this addon is for
    drawSettings = function() widgets.Appearance(nil, { icons = false }) end,
    tabs = {
        { label = 'Icons', draw = function() widgets.IconAppearance() end },
        { label = 'Tooltips', draw = function() widgets.TooltipAppearance() end },
        { label = 'Widgets', draw = function() widgets.WidgetAppearance() end },
        { label = 'Settings Windows', draw = function() widgets.SettingsAppearance() end },
        { label = 'Cursor', draw = function() widgets.CursorAppearance() end },
        { label = 'Organize', draw = DrawOrganize },
        { label = 'Layouts', draw = DrawLayouts },
        { label = 'Server Data', draw = DrawServerData },
    },
    hideAppearance = true,
    commands = {
        organize = function()
            organizing[1] = not organizing[1]
            if organizing[1] then
                app.showConfig[1] = true
                Say('Organize is on: drag the windows into place. Done on the Organize bar, or /wxi organize again, ends it.')
            else
                Say('Organize is off.')
            end
        end,
    },
})

-- loaded to be used: the window is open from the start
app.showConfig[1] = true

-- The Organize bar: drawn while organizing, a window of wxi's own (never organized itself, nor lined up
-- with): Done, Alignment Grid, Snap, Revert and Settings. It starts at the top centre of the screen; once
-- dragged it is kept where it was let go (the settings' organizeBar), and it is always kept on the screen.
local barName = 'wxi.organizeBar'
local barOpen = { true }
local barFlags = nil
local barStyle = { }
local barPlace = true      -- put where the settings say, the first time it is drawn
local barHeld = false      -- the mouse went down on it and is still down
local barMoved = false     -- dragged since the mouse went down
local barAt = { 0, 0 }
local barTop = { 0, 8 }    -- its default place: the middle of its top edge
local barPivot = { 0.5, 0 }

local function BarSaved(pos)
    return type(pos) == 'table' and (tonumber(pos[1]) or -1) >= 0 and (tonumber(pos[2]) or -1) >= 0
end

local function DrawBarContent()
    if imgui.Button('Done##wxi.bar.done') then
        organizing[1] = false
        Say('Organize is off.')
    end
    imgui.SameLine()
    imgui.Checkbox('Alignment Grid##wxi.bar.grid', gridOn)
    imgui.SameLine()
    imgui.Checkbox('Snap##wxi.bar.snap', snapOn)
    imgui.SameLine()
    if imgui.Button('Revert##wxi.bar.revert') then
        organize.HostRevert()
    end
    imgui.SameLine()
    if imgui.Button('Settings##wxi.bar.settings') then
        app:ShowTab('Organize')
    end

    -- kept on the screen
    local x, y = imgui.GetWindowPos()
    local w, h = imgui.GetWindowSize()
    local display = imgui.GetIO().DisplaySize
    local inX = math.max(0, math.min(x, (display.x or 0) - w))
    local inY = math.max(0, math.min(y, (display.y or 0) - h))
    if inX ~= x or inY ~= y then
        barAt[1], barAt[2] = inX, inY
        imgui.SetWindowPos(barName, barAt)
    end

    -- where it is dragged to, kept, and saved as the mouse lets go
    local pos = app.options.organizeBar
    if not barHeld and imgui.IsWindowHovered() and imgui.IsMouseClicked(0) then
        barHeld, barMoved = true, false
    end
    if type(pos) == 'table' and (barHeld or BarSaved(pos)) and (pos[1] ~= inX or pos[2] ~= inY) then
        pos[1], pos[2] = inX, inY
        barMoved = barMoved or barHeld
    end
    if barHeld and not imgui.IsMouseDown(0) then
        barHeld = false
        if barMoved then
            app.save()
        end
    end
end

local function DrawBar()
    barFlags = barFlags or bit.bor(ImGuiWindowFlags_NoDecoration, ImGuiWindowFlags_AlwaysAutoResize,
        ImGuiWindowFlags_NoSavedSettings, ImGuiWindowFlags_NoFocusOnAppearing or 0)
    if not barHeld then
        local pos = app.options.organizeBar
        if BarSaved(pos) then
            if barPlace then
                imgui.SetNextWindowPos(pos, ImGuiCond_Always)
            end
        else
            -- not dragged yet: the top centre, whatever its size
            barTop[1] = (imgui.GetIO().DisplaySize.x or 0) / 2
            imgui.SetNextWindowPos(barTop, ImGuiCond_Always, barPivot)
        end
        barPlace = false
    end
    barOpen[1] = true
    window.Full(barName, barOpen, barFlags, DrawBarContent, barStyle)
end

ashita.events.register('d3d_present', 'wxi_present', function()
    local said = layouts.Start()
    if said then
        Say(said)
    end
    cursor.Apply() -- uihook is told the theme's cursor, as it is by winparty and winplates
    app:BeginFrame()
    -- Organize ends with Done, /wxi organize, logging out or unloading wxi (not with the window closed);
    -- every addon is told, on or off, every frame
    if app.loggedOut then
        organizing[1] = false
    end
    -- the addons heard and those left out, kept: saved whenever one is heard or chosen
    organize.HostSetAddons(app.options.organizeAddons, app.save)
    organize.Host(organizing[1], gridOn[1], snapOn[1])
    if organizing[1] then
        DrawBar()
    else
        barPlace, barHeld = true, false -- put where it was kept, the next time Organize starts
    end
end)

ashita.events.register('unload', 'wxi_organize_unload', function()
    organize.HostOff()
end)
