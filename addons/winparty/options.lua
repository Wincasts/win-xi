-- options: the addon's settings, set out once. Each setting is an entry in a list: where it is kept,
-- what it is called, what kind of control it has and what it starts as. From the lists come the
-- defaults, whatever a saved file lacks, and the controls of the settings window's tabs (config.lua
-- draws them), so that a new setting is one more entry.
--
--     options.Defaults()           a whole set of settings, as they start
--     options.Complete(saved)      brings saved settings up to date and gives them whatever they lack
--     options.Tabs                 the tabs of entries, in order: { name, entries }
--     options.Style(saved)         how the frames are to be drawn, as frames.Draw takes it
--
-- A setting is kept in a table of one value where a checkbox or a slider has to change it in place
-- (enabled[1]), and in a table of two for a place or an offset.
--
-- The settings are kept by section: style (how every frame is drawn), party, target, pets and player, and
-- beside those what the addon keeps for winxi (the theme, the rules for hiding, fading, links). The
-- window border, the bars' texture and bookends and the custom status icons are winxi's theme's.
require('common')
local settings = require('settings')
local legacy = require('winxi.legacy')
local theme = require('winxi.theme')
local notices = require('notices')
local debuffs = require('debuffs')

local options = { }

options.Version = 2

-- How far a figure can be moved: across, from one side of a frame (136 units wide) to the other whichever
-- end it starts at; down, past the top and bottom of a line (32 units high)
local valueReach = { 140, 40 }

-- A distance in the settings is in units of this many pixels at a scale of 100: what the frames were
-- laid out in when the settings were first kept, so that what was set then still means what it did.
-- Everything that draws works in pixels: options.Style, and whoever else reads a distance from the
-- settings, turns units into them.
options.Unit = 1.2

-- The kinds of entry:
--   check     a checkbox                        default true or false
--   slider    a whole number between two        default, min, max, format
--   offset    two sliders, across and down      default { x, y }, reach: how far either way, or
--                                               { across, down } where the two differ; sentences
--                                               { across, down }, one for each slider
--   choice    one of several, as a dropdown     default, choices: { key, label }
--   dropdown  one of several, as a dropdown     default, choices: { key, label }
--   font      a font of C:\Windows\Fonts, as a dropdown   default '': the theme's font
--   place     where a window is, as two numbers default { x, y }, window: its key in windows.List
--   statuslist  statuses picked from the game's list, kept as their numbers separated by commas
--   gap       a little room between two families of settings
--   header    a collapsible Winxi section heading (no saved value)
-- Each setting's sentence says what it does when on, or what the number is (config.lua writes it under
-- the name). when, if given, says whether the entry is shown at all, from the settings; under, if
-- given, says whether the setting means anything now (it is greyed otherwise), from the settings.
options.Tabs = {
    { name = 'Style', entries = {
        { kind = 'slider', section = 'style', key = 'scale', label = 'Frame Scale', default = 100, min = 50, max = 200, format = '%d%%',
          sentence = 'How big the party lists and the target windows are drawn, bars, text and icons together.' },
        { kind = 'slider', section = 'style', key = 'nameSize', label = 'Name Text Size', default = 110, min = 50, max = 200, format = '%d%%',
          sentence = 'How big the names are written, apart from everything else.' },
        { kind = 'font', section = 'style', key = 'nameFont', label = 'Name Font', default = 'trebucbi.ttf',
          sentence = 'The font the names are written in. Theme Font follows the Winxi Theme.' },
        { kind = 'slider', section = 'style', key = 'buffSize', label = 'Buff Icon Size', default = 120, min = 50, max = 200, format = '%d%%',
          sentence = 'How big the buff and debuff icons beside your party are, apart from everything else.' },
        { kind = 'slider', section = 'style', key = 'buffSpacing', label = 'Buff Spacing', default = 2, min = -5, max = 20,
          sentence = 'How much room there is between one status icon and the next. Below 0 they overlap.' },
        { kind = 'slider', section = 'style', key = 'buffDistance', label = 'Buff Distance', default = 4, min = -60, max = 200,
          sentence = 'How far the status icons start from the window\'s edge. Below 0 they overlap the window.' },
        { kind = 'slider', section = 'style', key = 'valueSize', label = 'Value Text Size', default = 130, min = 50, max = 200, format = '%d%%',
          sentence = 'How big the HP, MP and TP values are written, apart from everything else.' },
        { kind = 'font', section = 'style', key = 'valueFont', label = 'Value Font', default = 'ubuntu-bi.ttf',
          sentence = 'The font the HP, MP and TP values, and a target\'s distance and HP percentage, are written in. Theme Font follows the Winxi Theme.' },
        { kind = 'check', section = 'style', key = 'showMp', label = 'Show MP Values', default = true,
          sentence = 'Writes each member\'s MP beside their MP bar. Off, the bar stands alone.' },
        { kind = 'check', section = 'style', key = 'showTp', label = 'Show TP Values', default = true,
          sentence = 'Writes each member\'s TP on their line. Off, TP is left out altogether.' },
        { kind = 'check', section = 'style', key = 'tpFlash', label = 'Flash TP When Ready', default = true,
          sentence = 'TP of 1000 or more pulses between the TP Ready Color and a lighter shade of it. Off, it is simply that colour.' },
        { kind = 'color', section = 'style', key = 'tpColor', label = 'TP Ready Color', default = { 0x50 / 255, 0xB4 / 255, 0xFA / 255, 1 },
          sentence = 'The colour TP of 1000 or more is written in.' },
        { kind = 'check', section = 'style', key = 'zoneAbbr', label = 'Short Zone Names', default = true,
          sentence = 'A member in another area has it written in the game\'s short form where their bars would be. Off, its whole name, cut short where it does not fit.' },
    } },
    { name = 'Party', entries = {
        { kind = 'check', section = 'party', key = 'enabled', label = 'Visible', default = true,
          sentence = 'Shows your party\'s list, and the alliance\'s two other parties.' },
        { kind = 'gap' },
        { kind = 'check', section = 'party', key = 'hideWhenSolo', label = 'Hide When Solo', default = false,
          sentence = 'Hides the list while you are in no party.' },
        { kind = 'check', section = 'party', key = 'showInvites', label = 'Show Invites', default = true,
          sentence = 'Shows the invitation icon beside your party\'s list while an invite waits for your answer. With Hide When Solo on, the list shows while one waits.' },
        { kind = 'check', section = 'party', key = 'showTreasure', label = 'Show Treasure Pool', default = true,
          sentence = 'Shows the treasure chest icon beside your party\'s list while the treasure pool holds anything.' },
        { kind = 'choice', section = 'party', key = 'iconCorner', label = 'Icon Corner', default = 'TopRight', choices = notices.Corners,
          under = function(saved) return saved.party.showInvites[1] or saved.party.showTreasure[1] end,
          sentence = 'The corner of your party\'s list the invite and treasure icons go beside, above a top corner or below a bottom one.' },
        { kind = 'offset', section = 'party', key = 'iconOffset', label = 'Icon Offset', default = { -5, 21 }, reach = 300,
          under = function(saved) return saved.party.showInvites[1] or saved.party.showTreasure[1] end,
          sentences = { 'Moves the invite and treasure icons from their corner, to the right. Below 0, to the left.',
                        'Moves them down. Below 0, up.' } },
        { kind = 'check', section = 'party', key = 'castBars', label = 'Show Cast Bars', default = true,
          sentence = 'While a member casts a spell, a bar fills as the cast goes, where Cast Bar Place says.' },
        { kind = 'dropdown', section = 'party', key = 'castPlace', label = 'Cast Bar Place', default = 'hp', choices = {
            { key = 'hp', label = 'On HP Bar' }, { key = 'mp', label = 'On MP Bar' },
            { key = 'line', label = 'Line Under HP Bar' }, { key = 'beside', label = 'Beside The Window' } },
          under = function(saved) return saved.party.castBars[1] end,
          sentence = 'Where a member\'s cast is drawn: on their HP or MP bar with the time left in place of its value, as a line along their HP bar, or as a bar of its own beside the window.' },
        { kind = 'dropdown', section = 'party', key = 'castSide', label = 'Cast Bar Side', default = 'opposite', choices = {
            { key = 'left', label = 'Left' }, { key = 'right', label = 'Right' }, { key = 'opposite', label = 'Opposite Status Icons' } },
          under = function(saved) return saved.party.castBars[1] and saved.party.castPlace == 'beside' end,
          sentence = 'Which side of the window a cast beside it goes, the other side where the screen has no room.' },
        { kind = 'check', section = 'party', key = 'castName', label = 'Show Spell Name', default = true,
          under = function(saved) return saved.party.castBars[1] and saved.party.castPlace ~= 'beside' end,
          sentence = 'Writes the spell\'s name in place of the member\'s while they cast. Off, their name stays.' },
        { kind = 'check', section = 'party', key = 'sortByRole', label = 'Sort By Role', default = false,
          when = function() return false end, -- hide the control without changing saved behavior
          sentence = 'Lists you first, then tanks, melee, ranged, support, mages and healers. Off, the game default order.' },
        { kind = 'slider', section = 'party', key = 'allianceScale', label = 'Alliance Scale', default = 80, min = 50, max = 200, format = '%d%%',
          sentence = 'How big the alliance\'s other two parties are drawn, on top of Frame Scale. Your own party is unchanged.' },
        { kind = 'dropdown', section = 'party', key = 'growth', label = 'Party Growth', default = 'up', choices = {
            { key = 'up', label = 'Up' }, { key = 'down', label = 'Down' } },
          under = function(saved) return not saved.automaticPositioning[1] end,
          sentence = 'Which way your party\'s list grows as members join: Up keeps its bottom edge where it is, Down its top edge.' },
        { kind = 'check', section = 'party', key = 'partyOneLine', label = 'One-Line Party Rows', default = false,
          sentence = 'Draws each member of your party and each pet on one line, the name, the HP bar and the HP, MP and TP values side by side, so the list is shorter and wider.' },
        { kind = 'check', section = 'party', key = 'allianceOneLine', label = 'One-Line Alliance Rows', default = false,
          sentence = 'Draws each member of the alliance\'s other two parties on one line, the name and the HP bar alone, so those lists are about half as tall.' },
        { kind = 'gap' },
        -- kept in style, as they were when they were on the Style tab
        { kind = 'offset', section = 'style', key = 'hpOffset', label = 'HP Value Offset', default = { -6, 0 }, reach = valueReach,
          sentences = { 'Moves the HP value of your party, the alliance and pets to the right of its usual place. Below 0, to the left.',
                        'Moves it down. Below 0, up.' } },
        { kind = 'offset', section = 'style', key = 'mpOffset', label = 'MP Value Offset', default = { -2, 0 }, reach = valueReach,
          sentences = { 'Moves the MP value of your party, the alliance and pets to the right of its usual place. Below 0, to the left.',
                        'Moves it down. Below 0, up.' } },
        { kind = 'offset', section = 'style', key = 'tpOffset', label = 'TP Value Offset', default = { -3, -2 }, reach = valueReach,
          sentences = { 'Moves the TP value of your party and the alliance to the right of its usual place. Below 0, to the left.',
                        'Moves it down. Below 0, up.' } },
        { kind = 'place', section = 'party', key = 'pos1', label = 'Alliance 1 Position', default = { 2098, 1215 }, window = 'party1',
          sentence = 'Where your party\'s list is on the screen. Dragging the list sets it too.' },
        { kind = 'place', section = 'party', key = 'pos2', label = 'Alliance 2 Position', default = { 2098, 333 }, window = 'party2',
          sentence = 'Where the alliance\'s second party is on the screen.' },
        { kind = 'place', section = 'party', key = 'pos3', label = 'Alliance 3 Position', default = { 2098, 593 }, window = 'party3',
          sentence = 'Where the alliance\'s third party is on the screen.' },
    } },
    { name = 'Target', entries = {
        { kind = 'check', section = 'target', key = 'enabled', label = 'Visible', default = true,
          sentence = 'Shows the target windows chosen below.' },
        { kind = 'check', section = 'target', key = 'showMain', label = 'Show Target', default = true,
          under = function(saved) return saved.target.enabled[1] end,
          sentence = 'A window for whatever you have targeted.' },
        { kind = 'check', section = 'target', key = 'mainDebuffs', label = 'Target Debuffs', default = false,
          under = function(saved) return saved.target.enabled[1] and saved.target.showMain[1] end,
          sentence = 'Shows the target\'s debuffs with its window.' },
        { kind = 'check', section = 'target', key = 'showSub', label = 'Show Sub-Target', default = false,
          under = function(saved) return saved.target.enabled[1] end,
          sentence = 'A window for the sub-target while you are choosing one.' },
        { kind = 'check', section = 'target', key = 'subDebuffs', label = 'Sub-Target Debuffs', default = false,
          under = function(saved) return saved.target.enabled[1] and saved.target.showSub[1] end,
          sentence = 'Shows the sub-target\'s debuffs with its window.' },
        { kind = 'check', section = 'target', key = 'showTot', label = 'Show Target Of Target', default = false,
          under = function(saved) return saved.target.enabled[1] end,
          sentence = 'A window for whatever your target is targeting.' },
        { kind = 'check', section = 'target', key = 'totDebuffs', label = 'Target Of Target Debuffs', default = false,
          under = function(saved) return saved.target.enabled[1] and saved.target.showTot[1] end,
          sentence = 'Shows that target\'s debuffs with its window.' },
        { kind = 'check', section = 'target', key = 'debuffList', label = 'Debuff List', default = false,
          sentence = 'A box listing every debuff seen to land on your target, with the time each has left. Drag it where you like.' },
        { kind = 'check', section = 'target', key = 'debuffListTheme', label = 'Winxi Theme', default = false,
          under = function(saved) return saved.target.debuffList[1] end,
          sentence = 'Draws the list as a window of the Winxi Theme, with its border, background and font, moved and faded as the target windows are. Off, a plain box.' },
        { kind = 'place', section = 'target', key = 'debuffListPos', label = 'Debuff List Position', default = { 34, 400 }, window = 'debuffs',
          sentence = 'Where the debuff list is on the screen. Dragging it sets this too.' },
        { kind = 'check', section = 'target', key = 'gameNameColors', label = 'Game Name Colors', default = false,
          when = function() return false end, -- retired in 0.14.0: names always have their nameplate's colour; kept so saved settings load
          sentence = 'Writes the name in the colour the game gives it over the head, yellow for an unclaimed enemy, red once claimed, blue for a party member.' },
        { kind = 'check', section = 'target', key = 'monsterLetters', label = 'Monster Letters', default = true,
          sentence = 'The monster\'s spawn letter after its name, in a small box in the name\'s colour. The same letter on every player\'s screen.' },
        { kind = 'check', section = 'target', key = 'lockBrackets', label = 'Lock-On Brackets', default = true,
          sentence = 'Brackets at the left and right of the target window while you are locked on.' },
        { kind = 'color', section = 'target', key = 'bracketColor', label = 'Bracket Color', default = { 1, 1, 1, 1 },
          under = function(saved) return saved.target.lockBrackets[1] end,
          sentence = 'The colour of the lock-on brackets, edged with the Text Outline of the Winxi Theme.' },
        { kind = 'choice', section = 'target', key = 'debuffStyle', label = 'Debuff Style', default = 'icons', choices = debuffs.Styles,
          under = function(saved) return saved.target.enabled[1] and ((saved.target.showMain[1] and saved.target.mainDebuffs[1])
              or (saved.target.showSub[1] and saved.target.subDebuffs[1]) or (saved.target.showTot[1] and saved.target.totDebuffs[1])) end,
          sentence = 'Letters lights a letter under the window for each usual debuff. Icons puts an icon beside the window for every status seen to land.' },
        { kind = 'gap' },
        -- defaults as the target's figures were drawn when they followed the party's TP offset (-3, -2)
        { kind = 'offset', section = 'target', key = 'hpOffset', label = 'HP Percentage Offset', default = { 0, -2 }, reach = valueReach,
          sentences = { 'Moves the target\'s HP percentage to the right of its usual place. Below 0, to the left.',
                        'Moves it down. Below 0, up.' } },
        { kind = 'offset', section = 'target', key = 'distanceOffset', label = 'Distance Offset', default = { -3, -2 }, reach = valueReach,
          sentences = { 'Moves the target\'s distance to the right of its usual place. Below 0, to the left.',
                        'Moves it down. Below 0, up.' } },
        { kind = 'place', section = 'target', key = 'mainPos', label = 'Target Position', default = { 2098, 865 }, window = 'main',
          sentence = 'Where the target window is on the screen. Dragging it sets this too.' },
        { kind = 'place', section = 'target', key = 'subPos', label = 'Sub-Target Position', default = { 34, 296 }, window = 'sub',
          sentence = 'Where the sub-target window is on the screen.' },
        { kind = 'place', section = 'target', key = 'totPos', label = 'Target Of Target Position', default = { 34, 223 }, window = 'tot',
          sentence = 'Where the target of target window is on the screen.' },
    } },
    { name = 'Pets', entries = {
        { kind = 'check', section = 'pets', key = 'enabled', label = 'Visible', default = true,
          sentence = 'Lists the pets under your party, below a line.' },
        { kind = 'gap' },
        { kind = 'check', section = 'pets', key = 'showParty', label = 'Show Party Members\' Pets', default = true,
          sentence = 'Lists the other members\' pets under your own, with their owner\'s name. Only their HP is shown.' },
        { kind = 'check', section = 'pets', key = 'exactAutomaton', label = 'Exact Automaton HP And MP', default = true,
          sentence = 'Your automaton\'s HP and MP as numbers instead of percentages. Other pets always show percentages.' },
    } },
    -- the Player panel (player.lua): your own HP, MP and TP, never anyone else's
    { name = 'Player', entries = {
        { kind = 'check', section = 'player', key = 'enabled', label = 'Show Player Panel', default = true,
          sentence = 'Shows your job, HP, MP and TP as three bars side by side, with no window round them.' },
        { kind = 'check', section = 'player', key = 'hideInParty', label = 'Hide When In A Party', default = false,
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'Hides the panel while you are in a party or an alliance, where your party\'s list shows you.' },
        { kind = 'check', section = 'player', key = 'showJob', label = 'Show Job And Level', default = true,
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'Writes your job and level to the left of the HP bar, your support job smaller after it.' },
        { kind = 'dropdown', section = 'player', key = 'jobLayout', label = 'Job Layout', default = 'row', choices = {
            { key = 'row', label = 'In A Row' }, { key = 'stacked', label = 'Stacked' } },
          under = function(saved) return saved.player.enabled[1] and saved.player.showJob[1] end,
          sentence = 'In A Row writes PUP75/WAR37 on one line. Stacked puts the support job under the job, for a narrower panel.' },
        { kind = 'check', section = 'player', key = 'showSubJob', label = 'Show Support Job', default = true,
          under = function(saved) return saved.player.enabled[1] and saved.player.showJob[1] end,
          sentence = 'Writes your support job with your job. Off, your job alone.' },
        { kind = 'check', section = 'player', key = 'showLevels', label = 'Show Job Levels', default = true,
          under = function(saved) return saved.player.enabled[1] and saved.player.showJob[1] end,
          sentence = 'Writes each job\'s level after it. Off, PUP/WAR with no numbers.' },
        { kind = 'check', section = 'player', key = 'showLabels', label = 'Show Bar Labels', default = true,
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'Writes HP, MP and TP at the left end of each bar.' },
        { kind = 'dropdown', section = 'player', key = 'numberPlace', label = 'Number Position', default = 'under', choices = {
            { key = 'under', label = 'Under The Bar' }, { key = 'on', label = 'On The Bar' } },
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'On The Bar writes the numbers inside the bars, which grow as tall as the numbers need, for a shorter panel.' },
        { kind = 'slider', section = 'player', key = 'barGap', label = 'Bar Spacing', default = 12, min = 0, max = 60, format = '%d px',
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'How much room there is between one bar and the next.' },
        { kind = 'dropdown', section = 'player', key = 'showMp', label = 'Show MP Bar', default = 'withMp', choices = {
            { key = 'withMp', label = 'Only With MP' }, { key = 'always', label = 'Always' } },
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'Only With MP leaves the MP bar out while neither of your jobs has MP. Always keeps it, grey when there is none.' },
        { kind = 'slider', section = 'player', key = 'barWidth', label = 'Bar Width', default = 160, min = 60, max = 400, format = '%d px',
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'How long each of the three bars is, before Frame Scale and Player Scale.' },
        { kind = 'slider', section = 'player', key = 'barHeight', label = 'Bar Height', default = 8, min = 3, max = 30, format = '%d px',
          under = function(saved) return saved.player.enabled[1] end,
          sentence = 'How tall the inside of each bar is, before Frame Scale and Player Scale.' },
        { kind = 'slider', section = 'player', key = 'scale', label = 'Player Scale', default = 100, min = 50, max = 200, format = '%d%%',
          under = function(saved) return saved.player.enabled[1] or saved.player.castBar[1] end,
          sentence = 'How big the panel and the cast bar are drawn, bars and text together, on top of Frame Scale.' },
        -- the cast bar (owncast.lua, player.DrawCast): the player's own casts, never another's
        { kind = 'check', section = 'player', key = 'castBar', label = 'Show Cast Bar', default = true,
          sentence = 'Shows a bar while you cast, with the spell\'s name and the time left. It works with the panel off.' },
        { kind = 'check', section = 'player', key = 'castItems', label = 'Show Items', default = true,
          under = function(saved) return saved.player.castBar[1] end,
          sentence = 'Shows the bar while you use an item, such as a potion.' },
        { kind = 'check', section = 'player', key = 'castRanged', label = 'Show Ranged Attacks', default = true,
          under = function(saved) return saved.player.castBar[1] end,
          sentence = 'Shows the bar while you aim a ranged attack.' },
        { kind = 'check', section = 'player', key = 'castTime', label = 'Show Cast Time', default = true,
          under = function(saved) return saved.player.castBar[1] end,
          sentence = 'Writes the time left under the bar\'s right end. A first cast is timed by its base time, marked ~.' },
        { kind = 'slider', section = 'player', key = 'castWidth', label = 'Cast Bar Width', default = 320, min = 100, max = 800, format = '%d px',
          under = function(saved) return saved.player.castBar[1] end,
          sentence = 'How long the cast bar is, before Frame Scale and Player Scale.' },
        { kind = 'slider', section = 'player', key = 'castHeight', label = 'Cast Bar Height', default = 8, min = 3, max = 30, format = '%d px',
          under = function(saved) return saved.player.castBar[1] end,
          sentence = 'How tall the inside of the cast bar is, before Frame Scale and Player Scale.' },
        { kind = 'place', section = 'player', key = 'castPos', label = 'Cast Bar Position', default = { -1, -1 }, window = 'cast',
          sentence = 'Where the cast bar is on the screen. Dragging it sets this too. At first it sits just above the panel.' },
        { kind = 'place', section = 'player', key = 'pos', label = 'Player Panel Position', default = { -1, -1 }, window = 'player',
          sentence = 'Where the panel is on the screen. Dragging it sets this too. At first it sits low in the middle.' },
    } },
    -- the Enemy List (enemies.lua, enemylist.lua): the monsters fighting you or your party
    { name = 'Enemies', entries = {
        { kind = 'check', section = 'enemies', key = 'enabled', label = 'Show Enemy List', default = true,
          sentence = 'Lists the monsters fighting you or your party, one line each, as the party list is drawn.' },
        { kind = 'slider', section = 'enemies', key = 'maxRows', label = 'Max Enemies', default = 8, min = 1, max = 16, format = '%d',
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'How many enemies are listed at most. The first to join are kept.' },
        { kind = 'check', section = 'enemies', key = 'oneLine', label = 'One-Line Rows', default = false,
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'Draws each enemy on one line, the name, the HP bar and its percentage side by side, so the list is about half as tall.' },
        { kind = 'check', section = 'enemies', key = 'showTarget', label = 'Show Enemy Target', default = true,
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'Writes who each enemy last acted on after its name, as Goblin > Tester.' },
        { kind = 'check', section = 'enemies', key = 'showAggro', label = 'Show Aggro', default = true,
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'Marks each enemy by who it last acted on, as the server does not send enmity: a red square for you, a yellow triangle for your party, alliance or their pets, a green circle for anyone else or no one yet.' },
        { kind = 'check', section = 'enemies', key = 'showCasts', label = 'Show Enemy Casts', default = true,
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'While an enemy casts, its line shows the spell and the bar fills as the cast goes.' },
        { kind = 'check', section = 'enemies', key = 'showDebuffs', label = 'Show Debuffs', default = true,
          under = function(saved) return saved.enemies.enabled[1] and saved.style.showStatuses[1] end,
          sentence = 'Shows the debuffs seen landing on each enemy as icons beside its line.' },
        { kind = 'dropdown', section = 'enemies', key = 'debuffSide', label = 'Debuff Side', default = 'party', choices = {
            { key = 'party', label = 'Same As Party' }, { key = 'left', label = 'Left' }, { key = 'right', label = 'Right' },
            { key = 'auto', label = 'Most Available Space' } },
          under = function(saved) return saved.enemies.enabled[1] and saved.enemies.showDebuffs[1] and saved.style.showStatuses[1] end,
          sentence = 'Which side of the Enemy List its debuff icons grow out from. Same As Party follows Status Growth.' },
        { kind = 'check', section = 'enemies', key = 'showDistance', label = 'Show Distance', default = false,
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'Writes how far away each enemy is, in yalms, under its bar, or after its percentage with One-Line Rows.' },
        { kind = 'check', section = 'enemies', key = 'clickTarget', label = 'Click To Target', default = true,
          under = function(saved) return saved.enemies.enabled[1] and not saved.clickThrough[1] end,
          sentence = 'Clicking a line targets that enemy. It does nothing while Lock Windows is on.' },
        { kind = 'slider', section = 'enemies', key = 'scale', label = 'Enemy List Scale', default = 100, min = 50, max = 200, format = '%d%%',
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'How big the list is drawn, on top of Frame Scale.' },
        { kind = 'slider', section = 'enemies', key = 'barHeight', label = 'Bar Height', default = 100, min = 25, max = 150, format = '%d%%',
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'How tall the enemies\' HP bars are, on top of Enemy List Scale, each line only as tall as its bar and words need.' },
        { kind = 'slider', section = 'enemies', key = 'nameSize', label = 'Name Size', default = 100, min = 50, max = 150, format = '%d%%',
          under = function(saved) return saved.enemies.enabled[1] end,
          sentence = 'How big the enemies\' names, percentages and distances are written, on top of the Style tab\'s sizes, each line only as tall as they need.' },
        { kind = 'place', section = 'enemies', key = 'pos', label = 'Enemy List Position', default = { -1, -1 }, window = 'enemies',
          sentence = 'Where the list is on the screen. Dragging it sets this too. At first it sits at the right, a third of the way down.' },
    } },
}

-- Additional controls share the same default/validation/reset machinery.
local extra = {
    Style = {
        { kind = 'dropdown', key = 'barShadows', label = 'Bar Shadows', default = 'full', choices = {
            { key = 'off', label = 'Off' }, { key = 'simple', label = 'Simple' }, { key = 'full', label = 'Full' } },
          sentence = 'A shadow under each bar. Simple is a close shadow, Full a softer one farther out as well.' },
        { kind = 'slider', key = 'castRange', label = 'Near Range', default = 2079, min = 100, max = 5000, displayDivisor = 100,
          sentence = 'Members farther away than this are dimmed to Beyond Near Range Opacity. A rough guide to casting range.' },
        { kind = 'slider', key = 'targetRange', label = 'Far Range', default = 50, min = 1, max = 100, format = '%d m',
          sentence = 'Members farther away than this are dimmed to Beyond Far Range Opacity.' },
        { kind = 'slider', key = 'nearOpacity', label = 'Beyond Near Range Opacity', default = 70, min = 0, max = 100, format = '%d%%',
          sentence = 'How much of a member beyond Near Range still shows.' },
        { kind = 'slider', key = 'farOpacity', label = 'Beyond Far Range Opacity', default = 45, min = 0, max = 100, format = '%d%%',
          sentence = 'How much of a member beyond Far Range still shows.' },
        { kind = 'slider', key = 'lowHp', label = 'Low HP Warning', default = 0, min = 0, max = 100, format = '%d%%',
          sentence = 'A ! before the name of a member at or below this much HP. At 0 there is none.' },
        { kind = 'check', key = 'hoverDetails', label = 'Show Tooltips', default = false,
          when = function() return false end, -- drawn beside Lock Windows in Behavior; storage stays compatible
          sentence = 'Hovering a window shows full names, jobs and pet owners, and each buff and debuff with its time left.' },
        { kind = 'check', key = 'showStatuses', label = 'Show Statuses', default = true,
          sentence = 'The buff and debuff icons beside your party, alliance and pets. A target\'s follow the Target tab.' },
        { kind = 'check', key = 'debuffsFirst', label = 'Debuffs First', default = false,
          sentence = 'Puts the debuffs nearest the window, before every buff. Priority Effects still orders each kind.' },
        { kind = 'statuslist', key = 'priorityStatuses', label = 'Priority Effects', default = '', ordered = true,
          sentence = 'Statuses shown first, in this order. One that is also in Hidden Effects stays hidden.' },
        { kind = 'statuslist', key = 'hiddenStatuses', label = 'Hidden Effects', default = '',
          sentence = 'Statuses never shown beside the party.' },
        { kind = 'slider', key = 'buffLimit', label = 'Maximum Status Icons', default = 16, min = 1, max = 32,
          sentence = 'How many status icons a member has beside them at most.' },
        { kind = 'slider', key = 'buffRows', label = 'Status Rows', default = 1, min = 1, max = 2,
          sentence = 'How many rows the status icons are laid out in.' },
        { kind = 'check', key = 'buffOverflow', label = 'Status Overflow Count', default = true,
          sentence = 'When more statuses than fit are on a member, the last icon gives way to a count of the rest.' },
        { kind = 'dropdown', key = 'buffDirection', label = 'Status Growth', default = 'left', choices = {
            { key = 'left', label = 'Left' }, { key = 'right', label = 'Right' }, { key = 'auto', label = 'Most Available Space' } },
          sentence = 'Which side of the window the status icons grow out from.' },
        { kind = 'check', key = 'buffFitScreen', label = 'Fit Status Icons To Screen', default = true,
          sentence = 'Draws fewer status icons where they would run off the screen.' },
        { kind = 'check', key = 'showDurations', label = 'Show Durations', default = false,
          sentence = 'Writes the time left under each icon. Yours are exact, and anyone else\'s are estimates, or - when not known.' },
        { kind = 'slider', key = 'durationSize', label = 'Duration Text Size', default = 45, min = 30, max = 100, format = '%d%%',
          under = function(saved) return saved.style.showDurations[1] end,
          sentence = 'How tall the times are, compared with the icons. The icons shrink to make room, and the windows stay the same size.' },
        { kind = 'font', key = 'durationFont', label = 'Duration Font', default = 'ubuntu-bi.ttf',
          under = function(saved) return saved.style.showDurations[1] end,
          sentence = 'The font the times are written in. Theme Font follows the Winxi Theme.' },
        { kind = 'color', key = 'estimateColor', label = 'Estimate Color', default = { 1, 0.82, 0.35, 1 },
          under = function(saved) return saved.style.showDurations[1] end,
          sentence = 'The colour of estimated times, and of -.' },
        { kind = 'color', key = 'mineColor', label = 'Your Color', default = { 0.45, 1, 0.55, 1 },
          under = function(saved) return saved.style.showDurations[1] end,
          sentence = 'The colour of times on statuses you cast, so you can see when someone else\'s replaces yours.' },
        { kind = 'slider', key = 'lowTime', label = 'Low Time Warning', default = 10, min = 0, max = 60, format = '%d s',
          under = function(saved) return saved.style.showDurations[1] end,
          sentence = 'Below this many seconds left, the icon fades in and out. At 0 there is no warning.' },
        { kind = 'check', key = 'removableMarks', label = 'Removable Marks', default = false,
          sentence = 'Marks what you can take off: a friend\'s curable debuffs and a monster\'s dispellable buffs.' },
        { kind = 'check', key = 'removableOnlyMine', label = 'Only What You Can Remove', default = false,
          under = function(saved) return saved.style.removableMarks[1] end,
          sentence = 'Marks only what a spell you know and can cast at your level now takes off, level sync included.' },
        { kind = 'color', key = 'cureMarkColor', label = 'Curable Mark Color', default = { 0.35, 0.85, 1, 1 },
          under = function(saved) return saved.style.removableMarks[1] end,
          sentence = 'The mark on a friend\'s debuffs that Erase, a -na spell or a waltz removes.' },
        { kind = 'color', key = 'dispelMarkColor', label = 'Dispellable Mark Color', default = { 1, 0.75, 0.2, 1 },
          under = function(saved) return saved.style.removableMarks[1] end,
          sentence = 'The mark on a monster\'s buffs that Dispel removes.' },
    },
    Pets = {
        { kind = 'slider', key = 'reserve', label = 'Reserved Pet Rows', default = 2, min = 1, max = 6,
          under = function(saved) return saved.automaticPositioning[1] and saved.pets.enabled[1] and saved.pets.showParty[1] end,
          sentence = 'How many pet rows Automatic Positioning leaves room for under the party, at least. Six keeps the windows still however many pets come and go.' },
        { kind = 'dropdown', key = 'nameFormat', label = 'Pet Names', default = 'ownerPet', choices = {
            { key = 'pet', label = 'Pet' }, { key = 'ownerPet', label = 'Owner: Pet' }, { key = 'petOwner', label = 'Pet (Owner)' } },
          sentence = 'How a pet is named in the list, with or without its owner.' },
    },
}
for _, tab in ipairs(options.Tabs) do
    for _, entry in ipairs(extra[tab.name] or {}) do
        entry.section = tab.name:lower()
        tab.entries[#tab.entries + 1] = entry
    end
end

-- Presentation order is separate from the setting definitions so regrouping never changes defaults.
local groups = {
    Style = {
        { 'Appearance', 'scale', 'barShadows' },
        { 'Names', 'nameFont', 'nameSize', 'zoneAbbr' },
        { 'Values', 'valueFont', 'valueSize', 'showMp', 'showTp' },
        { 'Status Display', 'showStatuses', 'buffSize', 'buffSpacing', 'buffDistance', 'buffLimit', 'buffRows', 'buffDirection', 'buffFitScreen', 'buffOverflow', statuses = true },
        { 'Status Durations', 'showDurations', 'durationSize', 'durationFont', 'estimateColor', 'mineColor', 'lowTime', statuses = true },
        { 'Removable Marks', 'removableMarks', 'removableOnlyMine', 'cureMarkColor', 'dispelMarkColor', statuses = true },
        { 'Status Filtering', 'debuffsFirst', 'priorityStatuses', 'hiddenStatuses', statuses = true },
        { 'Warnings', 'lowHp', 'tpFlash', 'tpColor' },
        { 'Advanced: Range Indicators', 'castRange', 'targetRange', 'nearOpacity', 'farOpacity', collapsed = true },
        { 'Advanced: Status IDs', collapsed = true, statuses = true },
        -- Retained in the schema for existing settings, presented in Behavior instead.
        { 'hoverDetails', hiddenGroup = true },
    },
    Party = {
        { 'Visibility', 'enabled', 'hideWhenSolo', 'sortByRole' },
        { 'Notifications', 'showInvites', 'showTreasure', 'iconCorner', 'iconOffset' },
        { 'Casting', 'castBars', 'castPlace', 'castSide', 'castName' },
        { 'Rows', 'partyOneLine', 'allianceOneLine' },
        { 'Alliance', 'allianceScale' },
        { 'Positioning', 'growth', 'pos1', 'pos2', 'pos3' },
        { 'Advanced: Value Positioning', 'hpOffset', 'mpOffset', 'tpOffset', collapsed = true },
    },
    Target = {
        { 'Frames', 'enabled', 'showMain', 'mainDebuffs', 'showSub', 'subDebuffs', 'showTot', 'totDebuffs', 'debuffStyle' },
        { 'Debuff List', 'debuffList', 'debuffListTheme', 'debuffListPos' },
        { 'Names', 'gameNameColors', 'monsterLetters' },
        { 'Lock-On', 'lockBrackets', 'bracketColor' },
        { 'Positioning', 'mainPos', 'subPos', 'totPos' },
        { 'Advanced: Value Positioning', 'hpOffset', 'distanceOffset', collapsed = true },
    },
    Pets = {
        { 'Visibility', 'enabled', 'showParty' },
        { 'Automaton', 'exactAutomaton' },
        { 'Layout', 'reserve', 'nameFormat' },
    },
    Player = {
        { 'Visibility', 'enabled', 'hideInParty' },
        { 'Job', 'showJob', 'jobLayout', 'showSubJob', 'showLevels' },
        { 'Bars', 'showMp', 'showLabels', 'numberPlace', 'barGap' },
        { 'Size', 'barWidth', 'barHeight', 'scale' },
        { 'Cast Bar', 'castBar', 'castItems', 'castRanged', 'castTime', 'castWidth', 'castHeight', 'castPos' },
        { 'Positioning', 'pos' },
    },
    Enemies = {
        { 'Visibility', 'enabled', 'maxRows' },
        { 'Lines', 'oneLine', 'showTarget', 'showAggro', 'showCasts', 'showDebuffs', 'debuffSide', 'showDistance' },
        { 'Mouse', 'clickTarget' },
        { 'Size', 'scale', 'barHeight', 'nameSize' },
        { 'Positioning', 'pos' },
    },
}
for _, tab in ipairs(options.Tabs) do
    local entries, byKey = {}, {}
    for _, entry in ipairs(tab.entries) do
        if entry.key then byKey[entry.key] = entry end
    end
    for _, group in ipairs(groups[tab.name]) do
        if not group.hiddenGroup then
            entries[#entries + 1] = { kind = 'header', label = group[1], defaultCollapsed = group.collapsed, statuses = group.statuses }
        end
        for index = group.hiddenGroup and 1 or 2, #group do
            local key = group[index]
            local entry = assert(byKey[key], 'Unknown setting: ' .. key)
            -- greyed while Show Statuses is off; the toggle itself never is
            entry.statuses = group.statuses and key ~= 'showStatuses' or nil
            entries[#entries + 1] = entry
            byKey[key] = nil
        end
    end
    assert(next(byKey) == nil, 'Ungrouped settings in ' .. tab.name)
    tab.entries = entries
end

-- What an entry's setting starts as, made afresh each time: nothing for an entry with no setting
local function Start(entry)
    if entry.kind == 'text' or entry.kind == 'statuslist' then
        return T{ entry.default }
    elseif entry.kind == 'check' or entry.kind == 'slider' then
        return T{ entry.default }
    elseif entry.kind == 'offset' or entry.kind == 'place' then
        return T{ entry.default[1], entry.default[2] }
    elseif entry.kind == 'color' then
        return T{ entry.default[1], entry.default[2], entry.default[3], entry.default[4] }
    elseif entry.kind == 'choice' or entry.kind == 'dropdown' or entry.kind == 'font' then
        return entry.default
    end
    return nil
end

-- Whether a value is of the kind an entry keeps
local function Fits(entry, value)
    if entry.kind == 'text' or entry.kind == 'statuslist' then
        return type(value) == 'table' and type(value[1]) == 'string'
    elseif entry.kind == 'check' then
        return type(value) == 'table' and type(value[1]) == 'boolean'
    elseif entry.kind == 'slider' then
        return type(value) == 'table' and type(value[1]) == 'number'
    elseif entry.kind == 'offset' or entry.kind == 'place' then
        return type(value) == 'table' and type(value[1]) == 'number' and type(value[2]) == 'number'
    elseif entry.kind == 'color' then
        return type(value) == 'table' and type(value[1]) == 'number' and type(value[2]) == 'number'
            and type(value[3]) == 'number' and type(value[4]) == 'number'
    elseif entry.kind == 'choice' or entry.kind == 'dropdown' then
        return type(value) == 'string'
    elseif entry.kind == 'font' then
        -- a file's name alone, not a path, or '' for the theme's
        return type(value) == 'string' and (value == '' or (value:lower():match('%.ttf$') ~= nil and not value:find('[\\/]')))
    end
    return true
end

local sections = { 'style', 'party', 'target', 'pets', 'player', 'enemies' }

-- Gives settings whatever the entries call for that they lack, or have as the wrong kind of thing
local function CompleteEntries(saved)
    for _, section in ipairs(sections) do
        if type(saved[section]) ~= 'table' then
            saved[section] = T{ }
        end
    end
    for _, tab in ipairs(options.Tabs) do
        for _, entry in ipairs(tab.entries) do
            if entry.key ~= nil and not Fits(entry, saved[entry.section][entry.key]) then
                saved[entry.section][entry.key] = Start(entry)
            end
            if entry.kind == 'slider' then
                local value = saved[entry.section][entry.key]
                if value[1] ~= value[1] then value[1] = entry.default end
                value[1] = math.max(entry.min, math.min(entry.max, value[1]))
            elseif entry.kind == 'choice' or entry.kind == 'dropdown' then
                local valid = false
                for _, choice in ipairs(entry.choices) do
                    if saved[entry.section][entry.key] == choice.key then valid = true end
                end
                if not valid then saved[entry.section][entry.key] = Start(entry) end
            end
        end
    end
end

-- What settings start as is how the addon's author has it set up, places on screen and all: those
-- suit a screen 2560 by 1440, and want moving on any other.
--
-- Ashita gives saved settings whatever the defaults have that they lack, each time they are loaded.
-- So what may be taken out again is not among the defaults, or it would come back: which window is
-- held against which, and the corner the party's window is held by. Those are given once, to
-- settings that are new (StartNew). Nor is the version: settings without one are new, or old.
function options.Defaults()
    local defaults = T{
        showConfig = T{ false },
        -- for winxi: when the windows get out of the way, whether the mouse goes through them, the
        -- theme (the shared one, or this addon's own), and fading while idle and which groups of
        -- windows it applies to
        hide = T{ DuringEvent = true, UnderChat = true, UnderMap = true, WhileLoading = true, WithInterface = true },
        clickThrough = T{ true },
        automaticPositioning = T{ false },
        nativeHook = T{ false }, -- uihook used at all; Party and Target below choose what it draws
        nativeParty = T{ false }, -- experimental uihook rendering; never enabled by migration
        nativeTarget = T{ false }, -- independent opt-in
        nativePositioning = T{ false }, -- parked/hidden; forcibly disabled during settings completion
        nativeBehavior = T{ false }, -- native draw visibility/order, without addon idle/presence fading
        nativeAlliance2 = T{ true },
        nativeAlliance3 = T{ true },
        useSharedTheme = true,
        theme = T{ }, -- filled from the shared theme if the addon leaves it (winxi.theme's Configure)
        fade = T{
            Enabled = true, Delay = 8, Duration = 1, Opacity = 0, Transition = 0.08,
            Combat = true, MissingHp = true, Moving = true, Party = true, Resting = true, Target = true,
            windows = T{ party = T{ true }, target = T{ true }, player = T{ true }, enemies = T{ true } },
        },
    }
    CompleteEntries(defaults)
    defaults.player.castTimes = T{ } -- the cast bar's learned spell times: spell id -> seconds (owncast)
    return defaults
end

-- What new settings are given once: the party's window held by its bottom left corner, so that it
-- grows upward from there, the target's window above it, and the alliance's second party over its third
local function StartNew(saved)
    saved.party.corner1 = T{ 2098, 1278 }
    saved.links = T{
        T{ child = 'xiframes.tgt.sub', parent = 'xiframes.tgt.tot', side = 'below' },
        T{ child = 'xiframes.tgt.main', parent = 'xiframes.us.1', side = 'above' },
        T{ child = 'xiframes.us.3', parent = 'xiframes.us.2', side = 'below' },
    }
end

-- Settings from before they were set out by section had everything under tools (us, tgt and pet, from
-- the addon's days as three of xitools' tools) and globals. What was set there is carried over, and
-- the old tables dropped.
local styleKeys = {
    scale = 'xivScale', nameSize = 'xivNameSize', valueSize = 'xivValueSize', buffSize = 'xivBuffSize',
    buffSpacing = 'xivBuffSpacing', buffDistance = 'xivBuffDistance', hpOffset = 'xivHpOffset', mpOffset = 'xivMpOffset',
    tpOffset = 'xivTpOffset', bookends = 'xivBookends', showMp = 'xivShowMp', showTp = 'xivShowTp',
    tpFlash = 'xivTpFlash',
}
local partyKeys = {
    enabled = 'isEnabled', hideWhenSolo = 'hideWhenSolo', sortByRole = 'sortByRole', showInvites = 'showInvite',
    showTreasure = 'showTreasure', iconCorner = 'inviteCorner', iconOffset = 'inviteOffset',
}
local targetKeys = { enabled = 'isEnabled', showMain = 'showMain', showSub = 'showSub', showTot = 'showTot' }
local petKeys = { enabled = 'isEnabled', showParty = 'showParty', exactAutomaton = 'exactAutomaton' }

local function Carry(into, from, keys)
    if type(from) ~= 'table' then
        return
    end
    for new, old in pairs(keys) do
        if from[old] ~= nil then
            into[new] = from[old]
        end
    end
end

local function FromTools(saved)
    local tools, globals = saved.tools, saved.globals
    if type(tools) == 'table' then
        local us, tgt = tools.us, tools.tgt
        Carry(saved.style, us, styleKeys)
        Carry(saved.party, us, partyKeys)
        if type(us) == 'table' then
            for list = 1, 3 do
                local old = us['alliance' .. list]
                if type(old) == 'table' then
                    saved.party['pos' .. list] = old.pos
                    if list == 1 then
                        saved.party.corner1 = old.corner
                    end
                end
            end
        end
        Carry(saved.target, tgt, targetKeys)
        if type(tgt) == 'table' then
            for key, old in pairs({ main = tgt.mainWindow, sub = tgt.subWindow, tot = tgt.totWindow }) do
                if type(old) == 'table' then
                    saved.target[key .. 'Pos'] = old.pos
                    saved.target[key .. 'Debuffs'] = old.showStatus
                end
            end
        end
        Carry(saved.pets, tools.pet, petKeys)
    end

    if type(globals) == 'table' then
        saved.hide = globals.hide
        saved.clickThrough = globals.isClickThru
        saved.useSharedTheme = globals.useSharedTheme
        saved.theme = globals.theme
        saved.links = globals.links
        if type(globals.fade) == 'table' then
            -- which tools fade was by the tool's name; the windows that fade are by their group's
            local faded = globals.fade.tools
            globals.fade.tools = nil
            saved.fade = globals.fade
            if type(faded) == 'table' then
                saved.fade.windows = T{ party = faded.us, target = faded.tgt }
            end
        end
    end

    saved.tools, saved.globals, saved.importedFromXilite = nil, nil, nil
end

-- The addon was called xiframes, and kept each character's settings under that name. Once for each
-- character, when it is known, what xiframes kept is taken as the settings, and brought up to date as
-- any other; the flag says it has been looked for, whether or not anything was found.
local function FromXiframes(saved)
    if saved.fromXiframes or not settings.logged_in then
        return
    end
    local old = legacy.ReadSettings('xiframes')
    if old ~= nil then
        for key, value in pairs(old) do
            saved[key] = value
        end
    end
    saved.fromXiframes = true
end

-- Up to 0.4 the addon was called party, and before that xiframes. What party kept is taken in the same way,
-- first: party had already taken up xiframes', and says so.
local function FromParty(saved)
    if saved.fromParty or not settings.logged_in then
        return
    end
    local old = legacy.ReadSettings('party')
    if old ~= nil then
        for key, value in pairs(old) do
            saved[key] = value
        end
        print('[winparty] Settings brought over from party.')
    end
    saved.fromParty = true
end

-- The styles that were the addon's own before they were winxi's theme's. What was set is carried into
-- the addon's own theme, and what was set other than as the theme starts is kept aside as carriedTheme,
-- for winparty.lua to hand to the shared theme if the addon follows it.
local themeKeys = { borderStyle = 'BorderStyle', barTexture = 'BarTexture', bookends = 'Bookends', bookendStyle = 'BookendStyle', ffxivIcons = 'StatusIcons' }

local function ToTheme(saved)
    for old, new in pairs(themeKeys) do
        local value = saved.style[old]
        if type(value) == 'table' then
            value = value[1]
        end
        saved.style[old] = nil
        if value ~= nil then
            saved.theme[new] = value
            if value ~= theme.Defaults[new] then
                saved.carriedTheme = saved.carriedTheme or T{ }
                saved.carriedTheme[new] = value
            end
        end
    end
end

function options.Complete(saved)
    FromParty(saved)
    FromXiframes(saved)
    saved.profiles = nil -- the profiles of earlier versions, gone with them
    for _, section in ipairs(sections) do
        if type(saved[section]) ~= 'table' then
            saved[section] = T{ }
        end
    end
    if saved.tools ~= nil or saved.globals ~= nil then
        FromTools(saved)
    elseif saved.version == nil then
        StartNew(saved)
    end
    saved.version = options.Version

    CompleteEntries(saved)
    -- A target's HP percentage and distance went with the party's TP offset before they had offsets of
    -- their own: they take it once, so they stay where they were. ownOffsets marks it, kept out of the
    -- defaults so that Ashita does not give it to settings that have not had it done.
    if saved.target.ownOffsets == nil then
        local tp = saved.style.tpOffset
        saved.target.hpOffset = T{ 0, tp[2] }
        saved.target.distanceOffset = T{ tp[1], tp[2] }
        saved.target.ownOffsets = true
    end
    if type(saved.showConfig) ~= 'table' then saved.showConfig = T{ false } end
    if type(saved.clickThrough) ~= 'table' then saved.clickThrough = T{ false } end
    if type(saved.nativeParty) ~= 'table' or type(saved.nativeParty[1]) ~= 'boolean' then
        saved.nativeParty = T{ false }
    end
    if type(saved.nativeTarget) ~= 'table' or type(saved.nativeTarget[1]) ~= 'boolean' then
        saved.nativeTarget = T{ false }
    end
    -- Settings from before the toggle keep their hooked windows hooked
    if type(saved.nativeHook) ~= 'table' or type(saved.nativeHook[1]) ~= 'boolean' then
        saved.nativeHook = T{ saved.nativeParty[1] or saved.nativeTarget[1] }
    end
    for key, default in pairs({ nativePositioning=false, nativeBehavior=false, nativeAlliance2=true, nativeAlliance3=true }) do
        if type(saved[key]) ~= 'table' or type(saved[key][1]) ~= 'boolean' then saved[key]=T{ default } end
    end
    if type(saved.style) == 'table' then saved.style.tpReady = nil end -- TP is ready at 1000, as in the game
    saved.nativePositioning[1]=false -- paused for testing, including previously enabled settings
    if type(saved.automaticPositioning) ~= 'table' or type(saved.automaticPositioning[1]) ~= 'boolean' then
        saved.automaticPositioning = T{ false }
    end
    if saved.useSharedTheme == nil then saved.useSharedTheme = true end
    for _, key in ipairs({ 'hide', 'theme', 'links', 'fade' }) do
        if type(saved[key]) ~= 'table' then
            saved[key] = T{ }
        end
    end
    ToTheme(saved)
    if type(saved.fade.windows) ~= 'table' then
        saved.fade.windows = T{ }
    end
    if type(saved.player.castTimes) ~= 'table' then saved.player.castTimes = T{ } end
    return saved
end

-- How the frames are to be drawn, from the settings and winxi's theme: one table, filled in afresh each time it is
-- asked for, to be used at once. Whoever asks may set what is their own on it: nameChars and trimLast
-- are left out here, and whether TP is shown may be overruled.
local style = { hpOffset = { 0, 0 }, mpOffset = { 0, 0 }, tpOffset = { 0, 0 }, targetHpOffset = { 0, 0 }, distanceOffset = { 0, 0 } }

local function Pixels(into, offset)
    into[1], into[2] = (tonumber(offset[1]) or 0) * options.Unit, (tonumber(offset[2]) or 0) * options.Unit
end

function options.Style(saved)
    local kept = saved.style
    style.scale, style.nameSize, style.valueSize, style.buffSize = kept.scale[1], kept.nameSize[1], kept.valueSize[1], kept.buffSize[1]
    style.buffSpacing, style.buffDistance = kept.buffSpacing[1] * options.Unit, kept.buffDistance[1] * options.Unit
    local look = theme.Get()
    style.ffxivIcons, style.bookends, style.bookendOpacity = look.StatusIcons, look.Bookends, look.BookendOpacity
    style.barTexture, style.bookendStyle, style.borderStyle = look.BarTexture, look.BookendStyle, look.BorderStyle
    style.barFrame, style.barFrameOpacity = look.BarFrame, look.BarFrameOpacity
    style.barGlow, style.barBackdrop = look.BarGlow, look.BarBackdrop and look.BarBackdropColor or nil
    Pixels(style.hpOffset, kept.hpOffset)
    Pixels(style.mpOffset, kept.mpOffset)
    Pixels(style.tpOffset, kept.tpOffset)
    Pixels(style.targetHpOffset, saved.target.hpOffset)
    Pixels(style.distanceOffset, saved.target.distanceOffset)
    style.tpFlash, style.tpColor = kept.tpFlash[1], kept.tpColor
    style.bracketColor = saved.target.bracketColor
    style.zoneAbbr = kept.zoneAbbr[1]
    style.showMp, style.showTp = kept.showMp[1], kept.showTp[1]
    style.nameFont, style.valueFont = kept.nameFont, kept.valueFont
    style.barShadows = kept.barShadows
    style.castRange, style.targetRange = kept.castRange[1] / 100, kept.targetRange[1]
    style.nearOpacity, style.farOpacity = kept.nearOpacity[1] / 100, kept.farOpacity[1] / 100
    style.lowHp = kept.lowHp[1]
    style.hoverDetails = kept.hoverDetails[1]
    style.debuffsFirst = kept.debuffsFirst[1]
    style.priorityStatuses, style.hiddenStatuses = kept.priorityStatuses[1], kept.hiddenStatuses[1]
    style.buffLimit, style.buffRows = kept.buffLimit[1], kept.buffRows[1]
    style.buffOverflow, style.buffFitScreen = kept.buffOverflow[1], kept.buffFitScreen[1]
    style.buffDirection = kept.buffDirection
    style.showDurations = kept.showDurations[1] == true
    style.durationSize, style.estimateColor = kept.durationSize[1], kept.estimateColor
    style.durationFont = kept.durationFont
    style.mineColor = kept.mineColor
    style.lowTime = kept.lowTime[1]
    style.removableMarks = kept.removableMarks[1] == true
    style.removableOnlyMine = kept.removableOnlyMine[1] == true
    style.cureMarkColor, style.dispelMarkColor = kept.cureMarkColor, kept.dispelMarkColor
    style.nameChars, style.trimLast, style.showJobs, style.oneLine = nil, nil, false, nil
    -- the party lists' own (winparty.lua sets them): every other list keeps its cast on the HP bar
    style.castPlace, style.castSide, style.castName = nil, nil, nil
    -- the Enemy List's (enemylist.lua sets them): every other list at its usual size
    style.barHeight, style.textHeight = nil, nil
    return style
end

return options
