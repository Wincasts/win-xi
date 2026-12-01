-- winxi.theme: the look shared by every addon that draws with winxi.
--
-- There is one theme for the whole client: the background, border and text colours, the padding, the
-- drop shadow, the font every window is written in (winxi.fonts), the dark edge round text written over
-- a bar or the game (winxi.text), and the styles: the window border's art, window titles, its tabs' texture, the bars' texture and their bookends,
-- the custom status icons (which set, if any), and the cursor (winxi.cursor) and its colours. Tooltips (winxi.tooltip) have values of their own, the Tooltip
-- keys, and they are always the shared theme's: theme.Shared(). So are the Widget keys: how dark the
-- soft shade behind every widget (winxi.window's Widget kind) is, and how far past it it fades.
--
-- It is in two parts, for winxi.window's game and settings windows (a widget, its third kind, is a game
-- window with its shade from the Widget keys). Most of it is for the game's windows, what is drawn on
-- the screen as the game is played. A settings window has values of its own, each
-- named for the game window's it stands in place of with Settings before it (theme.SettingsKeys):
-- its colours, padding, font and font size. A settings window has none of the styles, and no shadow.
-- theme.For(key, settingsKind) is the value for either kind. It is kept in config\addons\winxi\theme.lua. Each addon runs on its own, so they
-- cannot share the theme in memory; instead each loads the file, and whichever addon changes it saves
-- the file and raises an event that tells the others to load it again.
--
-- An addon need not follow the shared theme. theme.Configure(useShared, own) says whether this addon
-- does, and gives a table of the addon's own to hold its values when it does not: the same values as
-- the shared theme, kept wherever the addon keeps its settings. Everything that draws asks theme.Get(),
-- so it follows whichever is in use.
--
-- theme.Get() hands back the theme in use. Its colour tables are changed in place, never replaced, so
-- they can be given straight to imgui and to colour pickers. After changing anything in it call
-- theme.Touch() (so that what is worked out from it is worked out again); when the change is final,
-- theme.Save() if it is the shared theme, or the addon's own save if it is the addon's.
local theme = {};

theme.MaxPadding = 40;

theme.Defaults = {
    BackgroundColor = { 0.153, 0.153, 0.263, 0.8 },
    BorderColor     = { 0.47, 0.469, 0.485, 1.0 },
    TextColor       = { 1.00, 1.00, 1.00, 1.0 },
    ThemeTabColor   = { 0.387, 0.274, 0.439, 1.0 }, -- the Winxi Theme tab, set apart from an addon's own tabs
    HighlightColor  = { 0.271, 0.421, 0.814, 0.624 }, -- the chosen tab, and the line under its tab bar
    Padding         = 12,  -- space between a window's border and its content, the same on every side
    ShadowEnabled   = true,
    ShadowOffset    = 2,   -- pixels down and to the right
    ShadowBlur      = 3,   -- pixels of soft edge
    ShadowOpacity   = 30,  -- percent
    BorderOpacity   = 40,  -- percent: a game window's border, plain or art
    FontFile        = '',     -- a font of C:\Windows\Fonts, or '' for imgui's own
    FontSize        = 0,      -- pixels, or 0 for the base size
    TextOutline     = 1,      -- pixels: the dark edge round text written over a bar, an image or the game (winxi.text); 0 for none
    TextOutlineColor = { 0, 0, 0, 0.9 },
    BorderStyle     = 'ffxi',     -- one of theme.BorderStyles: 'theme' is the plain border in BorderColor
    BackgroundStyle = 'ffxi',     -- one of theme.BackgroundStyles: 'plain' is the flat BackgroundColor
    TabStyle        = 'glass',    -- one of theme.TabStyles, over the tabs of a window (winxi.tabs): 'plain' is imgui's own
    SelectionStyle  = 'bevel',    -- one of theme.SelectionStyles: the box round what a controller's highlight is on (winxi.selection)
    SelectionColor  = { 1.00, 0.93, 0.72, 1.0 }, -- its colour, a pale gold
    CursorStyle     = 'game',     -- one of theme.CursorStyles: the pointer in menus, on the party list and over the target (winxi.cursor)
    CursorGem       = 'white',    -- one of theme.CursorGems[CursorStyle]: the colour of the picture's set stone ('white' as the art has it, as any not offered)
    CursorPalette   = 'white',    -- one of theme.CursorPalettes[CursorStyle]: the picture's colours ('white' its plain art, as any not offered)
    CursorColor     = { 1.00, 1.00, 1.00, 1.0 }, -- the pointer on the target, as seen: every style but Game Default
    CursorScale     = 100,        -- percent: how big the pointer is on the party list and over the target, whatever its style
    CursorSubColor  = { 0.50, 0.50, 1.00, 1.0 }, -- the pointer while a subtarget in range is picked: the game's blue, as seen
    BarTexture      = 'chrome',   -- one of theme.BarTextures, for an addon that draws HP and MP bars
    BarFrame        = 'texture',  -- one of theme.BarFrames: the frame round those bars, or the Bar Texture's own
    BarFrameOpacity = 100,        -- percent: how solid that frame is
    Bookends        = true,       -- a small cap at each end of those bars
    BookendStyle    = 'texture',  -- one of theme.BookendStyles
    BookendOpacity  = 65,         -- percent: how solid those caps are
    BarGlow         = 35,         -- percent: how bright the light at the end of a bar's fill is; 0 for none
    BarBackdrop     = false,      -- the empty part of those bars in BarBackdropColor, not their own colour darkened
    BarBackdropColor = { 0.08, 0.08, 0.11, 0.9 },
    StatusIcons     = true,       -- custom icons (winxi.statusicons) for buffs and debuffs, where the set has one
    StatusIconSet   = 'ffxiv',    -- which set: a folder of libs\winxi\statusicons
    FrameTitles     = true,       -- a window's title on its top edge (winxi.titles), for a window that has one
    TitleStyle      = 'break',    -- one of theme.TitleStyles
    TitleColor      = { 0.979, 0.979, 0.979, 1.0 },
    TitleSize       = 14,         -- pixels, or 0 for the window's own size
    TitleFontFile   = 'trebucbi.ttf', -- a font of C:\Windows\Fonts, or '' for the window's own
    TitleOffsetX    = 24,         -- pixels from the window's right edge to the end of the words
    TitleOffsetY    = 0,          -- pixels down from sitting across the top edge; less than 0 is up
    TitleShadow     = true,       -- a soft dark copy of the words, down and to the right of them
    TitleShadowOffset  = 2,       -- pixels
    TitleShadowOpacity = 50,      -- percent
    TitleAllCaps    = false,      -- every title written in capitals

    -- a settings window's own (winxi.window's kinds)
    SettingsBackgroundColor = { 0.155, 0.155, 0.241, 0.8 },
    SettingsBorderColor     = { 0.47, 0.469, 0.485, 1.0 },
    SettingsTextColor       = { 1.00, 1.00, 1.00, 1.0 },
    SettingsHighlightColor  = { 0.271, 0.421, 0.814, 0.624 },
    SettingsHeaderColor     = { 0.469, 0.459, 0.667, 1.0 }, -- the titles of its sections (widgets.Header)
    SettingsPadding         = 10,
    SettingsWindowHeight    = 0,    -- pixels a settings window is tall as it opens, or 0 to fit its content
    SettingsMinWidth        = 0,    -- pixels a settings window is at least wide, or 0 to fit its content
    SettingsFontFile        = '',
    SettingsFontSize        = 0,
    SettingsHeaderFontFile  = '',   -- the section titles' font (widgets.Header), or '' for the window's
    SettingsHeaderFontSize  = 0,    -- their size in pixels, or 0 for the window's

    -- every tooltip's (winxi.tooltip), over either kind of window
    TooltipsEnabled         = true,
    TooltipDelay            = 0,    -- milliseconds the mouse rests before one shows
    TooltipMaxWidth         = 400,  -- pixels of text before it goes on to another line
    TooltipPadding          = 8,
    TooltipFontSize         = 0,    -- pixels, or 0 for the size of the window it is over
    TooltipBackgroundColor  = { 0.201, 0.205, 0.287, 0.95 },
    TooltipBorderColor      = { 0.69, 0.68, 0.78, 1.0 },
    TooltipTextColor        = { 1.00, 1.00, 1.00, 1.0 },

    -- every widget's (winxi.window's Widget kind: drawn straight over the game, with no backdrop)
    WidgetShadeOpacity      = 30,   -- percent: how dark the soft shade behind it is (winxi.shade); 0 for none
    WidgetShadeFade         = 10,   -- pixels the shade fades out over past its edges
};

-- A game window's value, and the settings window's own in its place
theme.SettingsKeys = {
    BackgroundColor = 'SettingsBackgroundColor', BorderColor = 'SettingsBorderColor', TextColor = 'SettingsTextColor',
    HighlightColor = 'SettingsHighlightColor', Padding = 'SettingsPadding', FontFile = 'SettingsFontFile', FontSize = 'SettingsFontSize',
};
-- Every value that is a settings window's alone, and every value that is the game windows', for theme.Reset
theme.SettingsWindowKeys = { 'ThemeTabColor', 'SettingsHeaderColor', 'SettingsWindowHeight', 'SettingsMinWidth', 'SettingsHeaderFontFile', 'SettingsHeaderFontSize' };
for _, key in pairs(theme.SettingsKeys) do
    theme.SettingsWindowKeys[#theme.SettingsWindowKeys + 1] = key;
end
table.sort(theme.SettingsWindowKeys);
-- The icons' values, which wxi has on a tab of their own
theme.IconKeys = { 'StatusIcons', 'StatusIconSet' };
theme.TooltipKeys = {};
for key in pairs(theme.Defaults) do
    if key:find('^Tooltip') then theme.TooltipKeys[#theme.TooltipKeys + 1] = key; end
end
table.sort(theme.TooltipKeys);
-- The widgets' values, which wxi has on a tab of their own: always the shared theme's
theme.WidgetKeys = {};
for key in pairs(theme.Defaults) do
    if key:find('^Widget') then theme.WidgetKeys[#theme.WidgetKeys + 1] = key; end
end
table.sort(theme.WidgetKeys);
theme.MaxWidgetShadeFade = 40;
-- The cursor's values, which wxi has on a tab of their own: always the shared theme's
theme.CursorKeys = { 'CursorColor', 'CursorGem', 'CursorPalette', 'CursorScale', 'CursorStyle', 'CursorSubColor' };
theme.MinCursorScale, theme.MaxCursorScale = 50, 200;
theme.GameWindowKeys = {};
do
    local settingsOnly = {};
    for _, key in ipairs(theme.SettingsWindowKeys) do settingsOnly[key] = true; end
    for _, key in ipairs(theme.TooltipKeys) do settingsOnly[key] = true; end
    for _, key in ipairs(theme.WidgetKeys) do settingsOnly[key] = true; end
    for _, key in ipairs(theme.CursorKeys) do settingsOnly[key] = true; end
    for key in pairs(theme.Defaults) do
        if not settingsOnly[key] then theme.GameWindowKeys[#theme.GameWindowKeys + 1] = key; end
    end
    table.sort(theme.GameWindowKeys);
end
theme.MaxSettingsPadding = 20;
theme.MaxSettingsWindowHeight = 2000;
theme.MaxSettingsMinWidth = 2000;
theme.MaxTitleOffsetX = 300;
theme.MaxTitleOffsetY = 30;
theme.MaxTooltipDelay = 2000;
theme.MaxTooltipPadding = 20;
theme.MinTooltipWidth, theme.MaxTooltipWidth = 150, 1000;

-- The choices of each style, as { key, label }: the key is what is kept
theme.BorderStyles = {
    { key = 'theme', label = 'Theme' }, { key = 'silver', label = 'Brushed Silver' },
    { key = 'bronze', label = 'Bronze' }, { key = 'ffxi', label = 'FFXI-inspired' },
    { key = 'crystal', label = 'Crystal' }, { key = 'royal', label = 'Royal Gold' },
    { key = 'obsidian', label = 'Obsidian' }, { key = 'obsidian_plain', label = 'Plain Obsidian' },
    { key = 'royal_silver', label = 'Royal Silver' },
    { key = 'royal_platinum', label = 'Royal Platinum' }, { key = 'mythril', label = 'Mythril' },
    { key = 'adaman', label = 'Adaman' }, { key = 'jade', label = 'Jade' }, { key = 'amethyst', label = 'Amethyst' },
    -- the Window Types' frames: finer, with rounded corners drawn at their real size (winxi.borders)
    { key = 'steel', label = 'Steel' }, { key = 'gunmetal', label = 'Gunmetal' }, { key = 'slate', label = 'Slate' },
    { key = 'antique', label = 'Antique Gold' }, { key = 'teal', label = 'Tidepool' },
};
theme.BackgroundStyles = {
    { key = 'plain', label = 'Plain' }, { key = 'gradient', label = 'Gradient' },
    { key = 'ffxi', label = 'FFXI-inspired' }, { key = 'grain', label = 'Grain' },
    { key = 'marble', label = 'Marble' }, { key = 'weave', label = 'Weave' },
    { key = 'brushed', label = 'Brushed Metal' },
    -- the Window Types': lit from the top (winxi.backgrounds)
    { key = 'bands', label = 'Wide Lines' }, { key = 'slate', label = 'Slate' }, { key = 'steel', label = 'Steel' },
    { key = 'hide', label = 'Hide' }, { key = 'depths', label = 'Deep Water' }, { key = 'paper', label = 'Parchment' },
    { key = 'caustics', label = 'Tidepool' },
};
-- Window Types: eight looks, each a background, its colour, a border and its opacity, set together by
-- theme.ApplyWindowType (Window Type, at the head of Styles). The first is the theme's defaults.
local function Rgb(r, g, b, a) return { math.floor(r / 255 * 1000 + 0.5) / 1000, math.floor(g / 255 * 1000 + 0.5) / 1000, math.floor(b / 255 * 1000 + 0.5) / 1000, a }; end
theme.WindowTypes = {
    { name = 'Fine Lines', BackgroundStyle = 'ffxi', BackgroundColor = { 0.153, 0.153, 0.263, 0.8 }, BorderStyle = 'ffxi', BorderOpacity = 40 },
    { name = 'Brushed Steel', BackgroundStyle = 'steel', BackgroundColor = Rgb(82, 88, 116, 0.84), BorderStyle = 'steel', BorderOpacity = 90 },
    { name = 'Wide Lines', BackgroundStyle = 'bands', BackgroundColor = Rgb(36, 40, 84, 0.8), BorderStyle = 'ffxi', BorderOpacity = 40 },
    { name = 'Dark Hide', BackgroundStyle = 'hide', BackgroundColor = Rgb(70, 70, 80, 0.86), BorderStyle = 'gunmetal', BorderOpacity = 90 },
    { name = 'Slate', BackgroundStyle = 'slate', BackgroundColor = Rgb(86, 88, 98, 0.8), BorderStyle = 'slate', BorderOpacity = 80 },
    { name = 'Deep Blue', BackgroundStyle = 'depths', BackgroundColor = Rgb(30, 46, 92, 0.86), BorderStyle = 'ffxi', BorderOpacity = 40 },
    { name = 'Parchment', BackgroundStyle = 'paper', BackgroundColor = Rgb(216, 198, 148, 0.88), BorderStyle = 'antique', BorderOpacity = 95 },
    { name = 'Tidepool', BackgroundStyle = 'caustics', BackgroundColor = Rgb(70, 168, 176, 0.86), BorderStyle = 'teal', BorderOpacity = 90 },
};
theme.TabStyles = {
    { key = 'plain', label = 'Plain' }, { key = 'sheen', label = 'Sheen' }, { key = 'glass', label = 'Glass' },
    { key = 'bevel', label = 'Bevel' }, { key = 'brushed', label = 'Brushed Metal' }, { key = 'grain', label = 'Grain' },
    { key = 'lined', label = 'FFXI-inspired' }, { key = 'satin', label = 'Satin' },
};
theme.SelectionStyles = {
    { key = 'outline', label = 'Outline' }, { key = 'glow', label = 'Glow' }, { key = 'bevel', label = 'Bevel' },
    { key = 'glass', label = 'Glass' }, { key = 'satin', label = 'Satin' }, { key = 'brushed', label = 'Brushed Metal' },
};
-- Game Default is the game's pointer as it is; the pictures are white art in assets\cursors, coloured
-- Cursor Color and Subtarget Color; Corners has no pointer over a model, but corners round the name
theme.CursorStyles = {
    { key = 'game', label = 'Game Default' }, { key = 'fang', label = 'Fang' }, { key = 'cascade', label = 'Cascade' },
    { key = 'lance', label = 'Lance' }, { key = 'crystal', label = 'Crystal' }, { key = 'corners', label = 'Corners' },
};
-- The palettes a picture style comes in besides White, its plain art: the picture coloured, its greys taken from
-- a dark ink through shadow and mid to light (colors, as RRGGBB), each a picture of its own,
-- <style>-<key> (tools/generate_cursors.py's PALETTES, by the same keys). A style not here has White alone.
local function Palette(key, label, shadow, mid, light) return { key = key, label = label, colors = { shadow, mid, light } }; end
local plainPalette = { key = 'white', label = 'White' };
theme.CursorPalettes = {
    fang = { plainPalette, Palette('bone', 'Bone', 0x6b5843, 0xd2bf9c, 0xfff7e2), Palette('gold', 'Gold', 0x7a4a10, 0xe2aa3c, 0xfff4b4) },
    lance = { plainPalette, Palette('bronze', 'Bronze', 0x5a3418, 0xc98b4b, 0xffe7ba) },
    crystal = { plainPalette,
        Palette('fire', 'Fire', 0x7c1a12, 0xee5a2e, 0xffd9a0), Palette('ice', 'Ice', 0x1f5f86, 0x7fd2f2, 0xf2fdff),
        Palette('wind', 'Wind', 0x1f6a3a, 0x62d07a, 0xe9ffe2), Palette('earth', 'Earth', 0x6a4a14, 0xd9a63c, 0xfff0b8),
        Palette('lightning', 'Lightning', 0x4a2a80, 0xb07cf2, 0xf6e8ff), Palette('water', 'Water', 0x172f86, 0x4f7df0, 0xdfe9ff),
        Palette('light', 'Light', 0x8a836a, 0xeee8d2, 0xffffff), Palette('dark', 'Dark', 0x1a1626, 0x4a3d6a, 0xc9b8f2) },
};
-- The stones a picture style's set gem comes in besides White, the stone as the art has it: the stone alone
-- coloured, in any palette. Each with its palette is a picture set of its own beside the plain one,
-- <style>[-<palette>]-<key> (tools/generate_cursors.py's GEMS, by the same keys). A style not here has no gem.
theme.CursorGems = {
    lance = { plainPalette, Palette('topaz', 'Topaz', 0x6a3a08, 0xf0a020, 0xfff0b0), Palette('sapphire', 'Sapphire', 0x10206a, 0x2f5fe0, 0xd0e0ff) },
};
-- every choice of every style, once each: what a kept CursorPalette or CursorGem may be
local function AllChoices(byStyle)
    local all, seen = { plainPalette }, { white = true };
    for _, style in ipairs(theme.CursorStyles) do
        for _, choice in ipairs(byStyle[style.key] or {}) do
            if not seen[choice.key] then
                seen[choice.key] = true;
                all[#all + 1] = choice;
            end
        end
    end
    return all;
end
local allCursorPalettes, allCursorGems = AllChoices(theme.CursorPalettes), AllChoices(theme.CursorGems);
local function ChoiceOf(byStyle, look, key)
    local choices = look and byStyle[look.CursorStyle];
    if choices then
        for _, choice in ipairs(choices) do
            if choice.key == look[key] then return choice.key; end
        end
    end
    return 'white';
end
-- The palette a look's cursor is drawn in: its CursorPalette where its CursorStyle offers it, else 'white'
function theme.CursorPaletteOf(look) return ChoiceOf(theme.CursorPalettes, look, 'CursorPalette'); end
-- The stone a look's cursor is set with: its CursorGem where its CursorStyle offers it, else 'white'
function theme.CursorGemOf(look) return ChoiceOf(theme.CursorGems, look, 'CursorGem'); end
theme.BarTextures = {
    { key = 'original', label = 'Original' }, { key = 'glass', label = 'Glass' }, { key = 'detailed', label = 'Detailed' },
    { key = 'crystal', label = 'Crystal' }, { key = 'satin', label = 'Satin' },
    { key = 'runic', label = 'Runic' }, { key = 'classic', label = 'Classic FF' },
    { key = 'radiant', label = 'Radiant (Bright)' }, { key = 'chrome', label = 'Chrome' },
    { key = 'flat', label = 'Flat' }, { key = 'segmented', label = 'Segmented' }, { key = 'ember', label = 'Ember' },
    { key = 'kingdom', label = 'Kingdom' }, { key = 'magitek', label = 'Magitek' },
    { key = 'aether', label = 'Aether' }, { key = 'elven', label = 'Elven' }, { key = 'gothic', label = 'Gothic' },
    -- smooth: shaded from top to foot only, so the fill looks the same however much of it there is
    { key = 'enamel', label = 'Enamel' }, { key = 'enamel_rim', label = 'Enamel (Lit Rim)' },
    { key = 'enamel_gradient', label = 'Enamel (Gradient)' }, { key = 'tube', label = 'Glass Tube' },
    { key = 'tube_deep', label = 'Glass Tube (Deep)' }, { key = 'glass_enamel', label = 'Glass Enamel' },
};
-- a frame of its own in place of the Bar Texture's: a thin rim in the colour of the rounded bookends,
-- so that the bar and its caps are one capsule being filled
theme.BarFrames = {
    { key = 'texture', label = 'Bar Texture' }, { key = 'capsule', label = 'Capsule Outline' },
    { key = 'capsule_silver', label = 'Capsule Outline (Silver)' },
};
theme.TitleStyles = {
    { key = 'outline', label = 'Outlined Text' }, { key = 'break', label = 'Break In Border' },
    { key = 'breakshadow', label = 'Break With Shadow' }, { key = 'plate', label = 'Plate' },
};
-- after Bar Texture and Match Border, one for each border but the theme's own, by the same key; Plain
-- Obsidian has none of its own (Match Border gives it Obsidian's), and the Window Types' frames none
-- (Match Border gives them the Bar Texture's)
local noBookends = { obsidian_plain = true, steel = true, gunmetal = true, slate = true, antique = true, teal = true };
theme.BookendStyles = { { key = 'texture', label = 'Bar Texture' }, { key = 'match', label = 'Match Border' } };
for index = 2, #theme.BorderStyles do
    if not noBookends[theme.BorderStyles[index].key] then
        theme.BookendStyles[#theme.BookendStyles + 1] = theme.BorderStyles[index];
    end
end

for _, style in ipairs({ 'kingdom', 'magitek', 'aether', 'elven', 'gothic' }) do
    theme.BookendStyles[#theme.BookendStyles + 1] = { key = style, label = style:sub(1, 1):upper() .. style:sub(2) };
end
-- rounded caps after the game's own, carrying the bar on past its ends
theme.BookendStyles[#theme.BookendStyles + 1] = { key = 'rounded', label = 'Rounded' };
theme.BookendStyles[#theme.BookendStyles + 1] = { key = 'rounded_silver', label = 'Rounded Silver' };

local colorKeys = { 'BackgroundColor', 'BorderColor', 'TextColor', 'ThemeTabColor', 'HighlightColor', 'TitleColor', 'TextOutlineColor',
    'SettingsBackgroundColor', 'SettingsBorderColor', 'SettingsTextColor', 'SettingsHighlightColor', 'SettingsHeaderColor',
    'TooltipBackgroundColor', 'TooltipBorderColor', 'TooltipTextColor', 'BarBackdropColor', 'SelectionColor',
    'CursorColor', 'CursorSubColor' };
theme.MaxFontSize = 40;
theme.MaxTextOutline = 4;

local numberKeys = { CursorScale = { theme.MinCursorScale, theme.MaxCursorScale }, FontSize = { 0, theme.MaxFontSize }, TextOutline = { 0, theme.MaxTextOutline }, Padding = { 0, theme.MaxPadding }, ShadowOffset = { 0, 20 }, ShadowBlur = { 0, 20 }, ShadowOpacity = { 0, 100 }, BorderOpacity = { 0, 100 }, BookendOpacity = { 0, 100 }, BarGlow = { 0, 100 }, BarFrameOpacity = { 0, 100 }, TitleSize = { 0, theme.MaxFontSize },
    TitleOffsetX = { -50, theme.MaxTitleOffsetX }, TitleOffsetY = { -theme.MaxTitleOffsetY, theme.MaxTitleOffsetY },
    TitleShadowOffset = { 1, 6 }, TitleShadowOpacity = { 0, 100 },
    SettingsPadding = { 0, theme.MaxSettingsPadding }, SettingsWindowHeight = { 0, theme.MaxSettingsWindowHeight }, SettingsMinWidth = { 0, theme.MaxSettingsMinWidth }, SettingsFontSize = { 0, theme.MaxFontSize }, SettingsHeaderFontSize = { 0, theme.MaxFontSize },
    TooltipDelay = { 0, theme.MaxTooltipDelay }, TooltipMaxWidth = { theme.MinTooltipWidth, theme.MaxTooltipWidth },
    TooltipPadding = { 0, theme.MaxTooltipPadding }, TooltipFontSize = { 0, theme.MaxFontSize },
    WidgetShadeOpacity = { 0, 100 }, WidgetShadeFade = { 0, theme.MaxWidgetShadeFade } };
local booleanKeys = { 'ShadowEnabled', 'Bookends', 'BarBackdrop', 'StatusIcons', 'FrameTitles', 'TitleShadow', 'TitleAllCaps', 'TooltipsEnabled' };
local choiceKeys = { BorderStyle = theme.BorderStyles, BackgroundStyle = theme.BackgroundStyles, TabStyle = theme.TabStyles, SelectionStyle = theme.SelectionStyles, CursorStyle = theme.CursorStyles, CursorPalette = allCursorPalettes, CursorGem = allCursorGems, BarTexture = theme.BarTextures, BarFrame = theme.BarFrames, BookendStyle = theme.BookendStyles, TitleStyle = theme.TitleStyles };

-- Whether a value is one of a style's choices
local function IsChoice(choices, value)
    for _, choice in ipairs(choices) do
        if choice.key == value then
            return true;
        end
    end
    return false;
end

local eventName = 'winxi_theme_changed';
local current = {};      -- the shared theme
local own = nil;         -- this addon's own theme, if it has given one
local useShared = true;
local active = current;  -- whichever of the two is in use
local version = 0;

local function IsColor(value)
    return type(value) == 'table'
        and type(value[1]) == 'number' and type(value[2]) == 'number'
        and type(value[3]) == 'number' and type(value[4]) == 'number';
end

-- A font file's name alone, not a path; or '' for imgui's own
local function IsFontFile(file)
    return type(file) == 'string' and (file == '' or (file:lower():match('%.ttf$') and not file:find('[\\/]')));
end

-- A theme kept before settings windows had values of their own: they had the game windows' colours
-- and font, and those they keep. Anything else is handed back as it is.
local function Migrated(saved)
    if saved.SettingsBackgroundColor ~= nil or saved.BackgroundColor == nil then
        return saved;
    end
    local moved = {};
    for key, value in pairs(saved) do moved[key] = value; end
    for _, key in ipairs({ 'BackgroundColor', 'BorderColor', 'TextColor', 'HighlightColor', 'FontFile' }) do
        moved[theme.SettingsKeys[key]] = saved[key];
    end
    return moved;
end

-- Copies what is usable from source into a theme, keeping that theme's tables
local function Apply(target, source)
    for _, key in ipairs(colorKeys) do
        local from = IsColor(source[key]) and source[key] or nil;
        if from then
            local to = target[key];
            if type(to) ~= 'table' then
                to = {};
                target[key] = to;
            end
            to[1], to[2], to[3], to[4] = from[1], from[2], from[3], from[4];
        end
    end

    for key, range in pairs(numberKeys) do
        local value = tonumber(source[key]);
        if value then
            target[key] = math.max(range[1], math.min(range[2], value));
        end
    end

    for _, key in ipairs(booleanKeys) do
        if type(source[key]) == 'boolean' then
            target[key] = source[key];
        end
    end

    for key, choices in pairs(choiceKeys) do
        if IsChoice(choices, source[key]) then
            target[key] = source[key];
        end
    end

    for _, key in ipairs({ 'FontFile', 'SettingsFontFile', 'TitleFontFile', 'SettingsHeaderFontFile' }) do
        if IsFontFile(source[key]) then
            target[key] = source[key];
        end
    end

    -- a folder's name, not a path
    local set = source.StatusIconSet;
    if type(set) == 'string' and set ~= '' and not set:find('[\\/:]') then
        target.StatusIconSet = set;
    end

    version = version + 1;
end

-- Makes a table an addon has handed over into a whole theme: whatever it already holds is kept (if it
-- is usable), and the rest starts as the shared theme has it, so that leaving the shared theme does
-- not change how anything looks until something is changed.
local function Complete(target)
    local held = {};
    Apply(held, Migrated(target));

    for key in pairs(target) do
        if theme.Defaults[key] ~= nil then
            target[key] = nil;
        end
    end
    Apply(target, current);
    Apply(target, held);
end

local function Directory()
    return string.format('%sconfig\\addons\\winxi\\', AshitaCore:GetInstallPath());
end

local function Path()
    return Directory() .. 'theme.lua';
end

-- The theme in use: the shared one, or this addon's own
function theme.Get()
    return active;
end

-- The shared theme, whether or not this addon follows it: for what is everyone's alike, the tooltips
-- and the widgets' shade
function theme.Shared()
    return current;
end

-- Whether this addon follows the shared theme
function theme.IsShared()
    return useShared;
end

-- Says whether this addon follows the shared theme, and gives the table that holds its own values for
-- when it does not. Cheap to call every frame: nothing happens unless one of the two has changed, which
-- matters to an addon whose settings tables are replaced when its settings are loaded again.
-- Without a table of its own an addon always follows the shared theme.
function theme.Configure(shared, ownTheme)
    if type(ownTheme) ~= 'table' then
        ownTheme = nil;
    end
    shared = (shared ~= false) or (ownTheme == nil);

    if shared == useShared and ownTheme == own then
        return;
    end

    if ownTheme ~= nil and ownTheme ~= own then
        Complete(ownTheme);
    end

    own, useShared = ownTheme, shared;
    active = useShared and current or own;
    version = version + 1;
end

-- Goes up whenever the theme changes; for knowing when something worked out from it is out of date
function theme.Version()
    return version;
end

-- Say that the live theme has been changed in place
function theme.Touch()
    version = version + 1;
end

function theme.GetPadding()
    return active.Padding;
end

-- The value of a game window's key (BackgroundColor, Padding and the rest), or the settings window's
-- own in its place
function theme.For(key, settingsKind)
    return active[settingsKind and theme.SettingsKeys[key] or key];
end

-- Puts every value of the theme in use, or just the named ones, back to its default
function theme.Reset(keys)
    if keys == nil then
        Apply(active, theme.Defaults);
        return;
    end

    local subset = {};
    for _, key in ipairs(keys) do
        subset[key] = theme.Defaults[key];
    end
    Apply(active, subset);
end

-- Loads the theme file over the shared theme. A missing or broken file leaves the theme as it is.
function theme.Load()
    local chunk = loadfile(Path());
    if not chunk then
        return false;
    end

    local ok, saved = pcall(chunk);
    if not ok or type(saved) ~= 'table' then
        return false;
    end

    Apply(current, Migrated(saved));
    return true;
end

-- Writes the shared theme to its file and tells every other addon using winxi to load it
function theme.Save()
    local directory = Directory();
    for position = 1, #directory do
        if directory:sub(position, position) == '\\' then
            ashita.fs.create_directory(directory:sub(1, position));
        end
    end

    local file = io.open(Path(), 'w');
    if not file then
        return false;
    end

    file:write('-- The look shared by every addon that draws with winxi. Written by winxi: edit it in game.\n');
    file:write('return {\n');
    for _, key in ipairs(colorKeys) do
        local color = current[key];
        file:write(string.format('    %s = { %f, %f, %f, %f },\n', key, color[1], color[2], color[3], color[4]));
    end
    for _, key in ipairs({ 'CursorScale', 'FontSize', 'TextOutline', 'Padding', 'ShadowOffset', 'ShadowBlur', 'ShadowOpacity', 'BorderOpacity', 'BookendOpacity', 'BarGlow', 'BarFrameOpacity', 'TitleSize', 'TitleOffsetX', 'TitleOffsetY', 'TitleShadowOffset', 'TitleShadowOpacity', 'SettingsPadding', 'SettingsFontSize', 'TooltipDelay', 'TooltipMaxWidth', 'TooltipPadding', 'TooltipFontSize', 'WidgetShadeOpacity', 'WidgetShadeFade' }) do
        file:write(string.format('    %s = %d,\n', key, math.floor(current[key] + 0.5)));
    end
    for _, key in ipairs(booleanKeys) do
        file:write(string.format('    %s = %s,\n', key, tostring(current[key])));
    end
    for _, key in ipairs({ 'FontFile', 'SettingsFontFile', 'TitleFontFile', 'BorderStyle', 'BackgroundStyle', 'TabStyle', 'SelectionStyle', 'CursorStyle', 'CursorPalette', 'CursorGem', 'BarTexture', 'BarFrame', 'BookendStyle', 'TitleStyle', 'StatusIconSet' }) do
        file:write(string.format('    %s = %q,\n', key, current[key]));
    end
    file:write('};\n');
    file:close();

    AshitaCore:GetPluginManager():RaiseEvent(eventName, {});
    return true;
end

-- The colours of everything inside a window that is tinted from the border colour: each slot, and how
-- strong the border colour is there (or a colour of its own, or the theme colour of that name).
-- There are two: a game window's, from its colours, and a settings window's, from its own.
local palettes = {};          -- kind ('game' or 'settings') -> { slot, colour } for each, made once and recoloured in place
local paletteStrengths = {};  -- by place in the palette; false where the colour is the slot's own
local paletteKeys = {};       -- by place in the palette: the theme colour it is, where it is one
local paletteVersions = {};   -- kind -> the theme's version it was coloured for

local function BuildPalette(kind)
    local palette = palettes[kind];
    if palette == nil then
        -- made here rather than as the file loads, by which point imgui's slots are certain to be defined;
        -- slots this build of imgui does not have are left out
        local slots = {
            { ImGuiCol_Tab,                  0.18 },
            { ImGuiCol_TabHovered,           0.55 },
            -- the chosen tab: imgui draws the line under the tab bar in the same colour. Named as imgui
            -- 1.90.9 and later name them (Ashita's is 1.92), or as before that.
            { ImGuiCol_TabSelected or ImGuiCol_TabActive,                0.40, 'HighlightColor' },
            { ImGuiCol_TabSelectedOverline,                              0.40, 'HighlightColor' },
            { ImGuiCol_TabDimmed or ImGuiCol_TabUnfocused,               0.18 },
            { ImGuiCol_TabDimmedSelected or ImGuiCol_TabUnfocusedActive, 0.40, 'HighlightColor' },
            { ImGuiCol_TabDimmedSelectedOverline,                        0.40, 'HighlightColor' },
            { ImGuiCol_Separator,            0.50 },
            { ImGuiCol_TableHeaderBg,        0.22 },
            { ImGuiCol_TableBorderStrong,    0.60 },
            { ImGuiCol_TableBorderLight,     0.30 },
            { ImGuiCol_TableRowBg,           0.00 },
            { ImGuiCol_TableRowBgAlt,        0.00, { 1.00, 1.00, 1.00, 0.04 } },
            { ImGuiCol_Button,               0.25 },
            { ImGuiCol_ButtonHovered,        0.45 },
            { ImGuiCol_ButtonActive,         0.60 },
            { ImGuiCol_FrameBg,              0.15 },
            { ImGuiCol_FrameBgHovered,       0.30 },
            { ImGuiCol_FrameBgActive,        0.42 },
            { ImGuiCol_CheckMark,            1.00 },
            { ImGuiCol_SliderGrab,           0.60 },
            { ImGuiCol_SliderGrabActive,     0.90 },
            { ImGuiCol_TitleBg,              0.20 },
            { ImGuiCol_TitleBgActive,        0.32 },
            { ImGuiCol_TitleBgCollapsed,     0.15 },
            { ImGuiCol_TextSelectedBg,       0.35 },
            { ImGuiCol_Header,               0.25 },
            { ImGuiCol_HeaderHovered,        0.38 },
            { ImGuiCol_HeaderActive,         0.50 },
            { ImGuiCol_ScrollbarBg,          0.00 },
            { ImGuiCol_ScrollbarGrab,        0.40 },
            { ImGuiCol_ScrollbarGrabHovered, 0.60 },
            { ImGuiCol_ScrollbarGrabActive,  0.80 },
        };
        palette = {};
        palettes[kind] = palette;
        for _, slot in ipairs(slots) do
            if slot[1] ~= nil then
                local index = #palette + 1;
                local fixed = type(slot[3]) == 'table' and slot[3] or nil;
                palette[index] = { slot[1], fixed or { 0, 0, 0, 0 } };
                paletteStrengths[index] = (fixed == nil) and slot[2];
                paletteKeys[index] = type(slot[3]) == 'string' and slot[3] or nil;
            end
        end
    end

    local settingsKind = kind == 'settings';
    local border = theme.For('BorderColor', settingsKind);
    for index = 1, #palette do
        local strength, key = paletteStrengths[index], paletteKeys[index];
        local color = palette[index][2];
        if key then
            local from = theme.For(key, settingsKind);
            color[1], color[2], color[3], color[4] = from[1], from[2], from[3], from[4];
        elseif strength then
            color[1], color[2], color[3], color[4] = border[1], border[2], border[3], border[4] * strength;
        end
    end
end

-- The border colour of a game window: BorderColor, faded by BorderOpacity. The same table each time,
-- recoloured only when the theme has changed.
local gameBorder, gameBorderVersion = { 0, 0, 0, 0 }, -1;
function theme.GameBorderColor()
    if gameBorderVersion ~= version then
        local border = active.BorderColor;
        gameBorder[1], gameBorder[2], gameBorder[3] = border[1], border[2], border[3];
        gameBorder[4] = border[4] * (tonumber(active.BorderOpacity) or 100) / 100;
        gameBorderVersion = version;
    end
    return gameBorder;
end

-- A list of { slot, colour } for imgui.PushStyleColor, worked out again only when the theme has changed:
-- a game window's, or with settingsKind true a settings window's. The same list and the same colour
-- tables each time: they are recoloured, never replaced.
function theme.Palette(settingsKind)
    local kind = settingsKind and 'settings' or 'game';
    if paletteVersions[kind] ~= version then
        BuildPalette(kind);
        paletteVersions[kind] = version;
    end
    return palettes[kind];
end

-- Window Types (theme.WindowTypes): the one numbered index written into target (the theme in use if not
-- given), its four values, the colour table changed in place. Returns whether there is such a type. The
-- caller saves, as after any other change.
function theme.ApplyWindowType(index, target)
    local kind = theme.WindowTypes[index];
    if kind == nil then
        return false;
    end
    target = target or active;
    target.BackgroundStyle, target.BorderStyle, target.BorderOpacity = kind.BackgroundStyle, kind.BorderStyle, kind.BorderOpacity;
    local from, to = kind.BackgroundColor, target.BackgroundColor;
    if type(to) ~= 'table' then
        to = {};
        target.BackgroundColor = to;
    end
    to[1], to[2], to[3], to[4] = from[1], from[2], from[3], from[4];
    theme.Touch();
    return true;
end

-- The Window Type whose four values target (the theme in use if not given) has, by its number, or nil
local function Near(a, b) return math.abs(a - b) < 0.002; end

function theme.WindowType(target)
    target = target or active;
    local color = target.BackgroundColor;
    if type(color) ~= 'table' then
        return nil;
    end
    for index, kind in ipairs(theme.WindowTypes) do
        local want = kind.BackgroundColor;
        if target.BackgroundStyle == kind.BackgroundStyle and target.BorderStyle == kind.BorderStyle
            and tonumber(target.BorderOpacity) == kind.BorderOpacity
            and Near(color[1], want[1]) and Near(color[2], want[2]) and Near(color[3], want[3]) and Near(color[4], want[4]) then
            return index;
        end
    end
    return nil;
end

-- Start from the defaults, then whatever has been saved, and listen for other addons' changes
Apply(current, theme.Defaults);
theme.Load();

ashita.events.register('plugin_event', 'winxi_theme_plugin_event', function(e)
    if e.name == eventName then
        theme.Load();
    end
end);

return theme;
