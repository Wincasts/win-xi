-- The Names, Bars and Check Details tabs of the settings: how the
-- names are drawn, as custom.lua draws them. Every setting is a described row (controls).
--
--   settings.DrawSettings(options, save)    the Names tab
--   settings.DrawBars(options, save)        the Bars tab: health and cast bars
--   settings.DrawCheck(options, save)       the Check Details tab
local imgui = require('imgui');
local widgets    = require('winxi.widgets');
local nameplates = require('winxi.nameplates');
local controls   = require('controls');
local format     = require('format');
local tips       = require('winxi.tips');
local levels     = require('levels');
local nameColours = require('name_colours');
local nameTypes  = require('name_types');
local entityTypes = require('entity_types');
local icons      = require('icons');
local healthbar  = require('healthbar');

local settings = {};

local SMALLEST     = 6;  -- pixels: the smallest a name can be set to be
local LARGEST      = 48; -- and the largest
local FONT_FOLDER  = 'C:\\Windows\\Fonts\\';
local DEFAULT_FONT = 'Default';

-- The files there are to choose a font from, looked for once
local fontFiles = nil;

local function getFontFiles()
    if (fontFiles == nil) then
        fontFiles = {};
        local ok, files = pcall(ashita.fs.get_directory, FONT_FOLDER, '.*\\.ttf');
        if (ok and type(files) == 'table') then
            for _, file in pairs(files) do
                fontFiles[#fontFiles + 1] = file;
            end
            table.sort(fontFiles, function (a, b) return a:lower() < b:lower(); end);
        end
    end
    return fontFiles;
end

-- The names' fonts as the dropdown takes them: Default, then the files; and the cast's, with Same as
-- Names before. Each made once.
local nameFonts, castFonts = nil, nil;

local function NameFonts()
    if (nameFonts == nil) then
        nameFonts = { { key = '', label = DEFAULT_FONT } };
        for _, file in ipairs(getFontFiles()) do
            nameFonts[#nameFonts + 1] = file;
        end
    end
    return nameFonts;
end

local function CastFonts()
    if (castFonts == nil) then
        castFonts = { { key = '', label = 'Same as Names' }, { key = require('custom').CastDefaultFont, label = DEFAULT_FONT } };
        for _, file in ipairs(getFontFiles()) do
            castFonts[#castFonts + 1] = file;
        end
    end
    return castFonts;
end

-- The same list for the durations under the status icons (statuses.lua)
settings.TextFonts = CastFonts;

-- The rows' specs, made once; a parent is set on each as it is drawn
local castSpec = {};        -- the cast text's rows: while cast bars are on
local weaponskillSpec = {};
local textOnlySpec = {};
local castNameSpec = {};
local castTimerSpec = {};
local castTargetSpec = {};
local sharedSpec = {};      -- what the bars share: while either kind is on
local targetSpec = {};      -- Target Bar Size: while Target Emphasis is on
local fitSpec = {};         -- Fit Padding and Maximum Bar Width: while Fit To is not Off
local healthLookSpec = {};  -- Damage Trail and HP Percent: while health bars are on
local castLookSpec = {};    -- Cast Bar Height, Interrupted And Completed, Cast Backdrop Colour: while cast bars are on
local healthSpec = {};
local checkSpec = {};
local linkLinesSpec = {};   -- Link Lines: while Link Warning is on
local linkChainsSpec = {};  -- Link Chains: while Link Warning and Link Lines are on

local checkStyles = { { key = false, label = 'Icons & Text' }, { key = true, label = 'Text Only' } };

-- The bars under the names, health and cast, in one tab: what they share first (their size, Fit To and
-- the preview of them all), then each kind's own
function settings.DrawBars(options, save)
    local either = options.showHealthBar[1] or options.showCastBar[1];
    if controls.Section('Shared Bar Settings', true) then
        nameTypes.DrawSize(options);
        sharedSpec.parent = either and true or false;
        controls.Choice('Fit To', '##name.barFit', options.barFit, healthbar.Fits,
            'Bars grow to the width of the name and its spawn letter, or of the whole line: Off, Name or Whole Line.', sharedSpec);
        fitSpec.parent = (either and options.barFit[1] ~= 'off') and true or false;
        controls.Slider('Fit Padding', '##name.barFitPadding', options.barFitPadding, -10, 20, '%d px',
            'Room added at each end of a fitted bar, at the name\'s largest, or taken off below 0.', fitSpec);
        controls.Input('Maximum Bar Width', '##name.healthBarMaxWidth', options.healthBarMaxWidth, 12, 600, '%d px',
            'The widest a fitted bar grows, at the name\'s largest. Never less than Bar Width.', fitSpec);
        -- Bar Width is the least: dragged above this, it takes this up with it; this stops at it
        options.healthBarMaxWidth[1] = math.max(options.healthBarMaxWidth[1], options.healthBarWidth[1]);
        controls.Choice('Fill Shading', '##name.barShading', options.barShading, healthbar.Shadings,
            'Shades the filled part, lighter at the top and darker at the bottom: None, Soft or Strong.', sharedSpec);
        controls.Choice('Bar Shape', '##name.barShape', options.barShape, healthbar.Shapes,
            'The bars\' ends: Square, Rounded or Slanted.', sharedSpec);
        controls.Color('Backdrop Colour', '##name.barBackdropColor', options.barBackdropColor,
            'The colour and opacity of a health bar\'s empty part.', sharedSpec);
        controls.Color('Frame Colour', '##name.barFrameColor', options.barFrameColor,
            'The colour and opacity of the border round the health and cast bars.', sharedSpec);
        controls.Checkbox('Target Emphasis', '##name.barTargetEmphasis', options.barTargetEmphasis,
            'Your target\'s bars are larger, in a white frame.', sharedSpec);
        targetSpec.parent = (either and options.barTargetEmphasis[1]) and true or false;
        controls.Slider('Target Bar Size', '##name.barTargetScale', options.barTargetScale, 100, 150, '%d%%',
            'How big your target\'s bars are, compared with the others.', targetSpec);
        controls.Checkbox('Preview', '##name.barPreview', healthbar.Preview,
            'Shows a bar under every name that can have one, emptying and filling, and a sample cast. Not saved.', sharedSpec);
    end
    -- one preview for both kinds, each shown while it is enabled, and only while this is drawn
    local casts = require('castbar');
    casts.Preview[1] = healthbar.Preview[1];
    if options.showHealthBar[1] then healthbar.PreviewVisible(os.clock()); end
    if options.showCastBar[1] then casts.PreviewVisible(os.clock()); end

    if (controls.Section('Health Bars')) then
        nameTypes.Draw(options);
        healthLookSpec.parent = options.showHealthBar;
        controls.Checkbox('Damage Trail', '##name.healthBarTrail', options.healthBarTrail,
            'HP just lost stays pale on the bar for a moment, then drains away.', healthLookSpec);
        controls.Choice('HP Percent', '##name.healthBarPercent', options.healthBarPercent, healthbar.Percents,
            'Writes the HP left: None, Beside the bar, or Inside it, which makes a thin bar taller to fit.', healthLookSpec);
        if (controls.Sub('Entity Types')) then
            healthSpec.parent = options.showHealthBar;
            if (entityTypes.Draw('healthBarTypes', options.healthBarCategories, 'A health bar', healthSpec) and save ~= nil) then
                save();
            end
        end
    end

    if controls.Section('Cast Bars') then
        controls.Checkbox('Enabled', '##name.showCastBar', options.showCastBar,
            'A bar under a name while its owner casts, filling as the cast goes on, in the health bars\' size. A cast time not known is counted up instead.');
        weaponskillSpec.parent = options.showCastBar;
        controls.Checkbox('Show Weaponskills', '##name.castBarWeaponskills', options.castBarWeaponskills,
            'Also shows readied weaponskills and monster moves, with their preparation times where known.', weaponskillSpec);
        textOnlySpec.parent = (options.showCastBar[1] and options.castBarWeaponskills[1]) and true or false;
        controls.Checkbox('Text Only For Weaponskills', '##name.castBarSkillTextOnly', options.castBarSkillTextOnly,
            'Weaponskills and monster moves as name and timer alone, with no bar. Spells keep their bar.', textOnlySpec);
        castLookSpec.parent = options.showCastBar;
        controls.Slider('Cast Bar Height', '##name.castBarHeight', options.castBarHeight, 25, 100, '%d%%',
            'How tall the cast bar is, compared with Bar Height. Its width is the health bar\'s.', castLookSpec);
        controls.Color('Cast Backdrop Colour', '##name.castBackdropColor', options.castBackdropColor,
            'The colour and opacity of a cast bar\'s empty part.', castLookSpec);
        controls.Checkbox('Interrupted And Completed', '##name.castBarEndings', options.castBarEndings,
            'An interrupted cast stays a moment as a red bar saying Interrupted, and a finished one flashes white.', castLookSpec);
    end
    if controls.Section('Cast Text') then
        castSpec.parent = options.showCastBar;
        local castFont = widgets.Dropdown('Font',
            'The font the cast\'s name and timer are written in. Same as Names is the names\' font, Default the font everything else is written in.',
            CastFonts(), options.castFont[1], '##name.castFont', castSpec);
        if (castFont ~= nil) then options.castFont[1] = castFont; end
        controls.Checkbox('Show Action Name', '##name.castShowName', options.castShowName,
            'Writes the spell, weaponskill or monster move\'s name under the cast bar.', castSpec);
        castTargetSpec.parent = (options.showCastBar[1] and options.castShowName[1]) and true or false;
        controls.Checkbox('Show Cast Target', '##name.castShowTarget', options.castShowTarget,
            'Writes who the action is aimed at after its name, as Bomb Toss > Tester, unless it is the caster.', castTargetSpec);
        controls.Checkbox('Show Timer', '##name.castShowTimer', options.castShowTimer,
            'Writes the time left, or the time so far, under the action\'s name.', castSpec);
        controls.Choice('Text Colour', '##name.castTextColour', options.castTextColour, require('custom').CastTextColours,
            'The colour of the action\'s name and timer: White, Name Colour or Custom.', castSpec);
        if options.castTextColour[1] == 'custom' then
            controls.Color('Custom Colour', '##name.castTextColor', options.castTextColor,
                'The colour of the action\'s name and timer while Text Colour is Custom.', castSpec);
        end
        castNameSpec.parent = (options.showCastBar[1] and options.castShowName[1]) and true or false;
        controls.Slider('Cast Name Size', '##name.castNameScale', options.castNameScale, 25, 200, '%d%%',
            'How big the action\'s name is, compared with the name over the head.', castNameSpec);
        castTimerSpec.parent = (options.showCastBar[1] and options.castShowTimer[1]) and true or false;
        controls.Slider('Timer Size', '##name.castTimerScale', options.castTimerScale, 25, 200, '%d%%',
            'How big the timer is, compared with the name over the head.', castTimerSpec);
    end
end

-- What a check of a monster says, on a line under its name: a tab of its own
function settings.DrawCheck(options, save)
    if (controls.Section('Check Details', true)) then
        controls.Checkbox('Enabled', '##name.showCheckDetails', options.showCheckDetails,
            'After you check a monster, its difficulty, what it detects by and what it links with are written under its name for five seconds.');
        checkSpec.parent = options.showCheckDetails;
        controls.Slider('Size', '##name.checkSize', options.checkSize, 50, 125, '%d%%',
            'How big the check text and icons are, compared with the name.', checkSpec);
        controls.Checkbox('Abbreviate Difficulty', '##name.abbreviateDifficulty', options.abbreviateDifficulty,
            'Short difficulty labels, such as EP or VT, when detection or link details are written beside them.', checkSpec);
        controls.Choice('Display Style', '##name.checkDetailsInWords', options.checkDetailsInWords, checkStyles,
            'Icons with the text, or the text alone: Icons & Text or Text Only.', checkSpec);
    end
end

-- The tokens each kind of name can have, with an example, under Format Tokens
local formatHelp = {
    nameFormat = tips.Get('name.format.player'),
    monsterFormat = tips.Get('name.format.enemy'),
    npcFormat = tips.Get('name.format.npc'),
};

-- Each format's row, its Reset after it, and its tokens in a sub-section collapsed to start
local formats = {
    nameFormat = { label = 'Player Format', id = '##name.nameFormat', reset = 'Reset##name.reset.nameFormat', resetLabel = 'Reset Player Format',
        baseline = '[party: space=2][icons: space=4][name]',
        sentence = 'How player names are written, from tokens such as [name], [party] and [icons]. Format Tokens below lists them all.' },
    monsterFormat = { label = 'Enemy Format', id = '##name.monsterFormat', reset = 'Reset##name.resetFormat', resetLabel = 'Reset Enemy Format',
        baseline = '[aggro] [name] [letters]',
        sentence = 'How enemy names are written, from tokens such as [name], [level], [aggro] and [letters]. Format Tokens below lists them all.' },
    npcFormat = { label = 'NPC Format', id = '##name.npcFormat', reset = 'Reset##name.reset.npcFormat', resetLabel = 'Reset NPC Format',
        baseline = '[vendor: space=4][name]',
        sentence = 'How NPC names are written, from tokens such as [name], [vendor] and [distance]. Format Tokens below lists them all.' },
};

local function DrawFormat(key, options, save)
    local row = formats[key];
    controls.Text(row.label, row.id, options[key], math.max(1024, #options[key][1] + 256), row.sentence);
    if (widgets.Action(row.resetLabel, 'Puts back this format\'s default. Nothing else changes.', row.reset)) then
        options[key][1] = row.baseline;
        if (save ~= nil) then save(); end
    end
end

local function DrawTokens(key)
    if (controls.Sub('Format Tokens', false, true)) then
        controls.Note(formatHelp[key]);
    end
end

function settings.DrawSettings(options, save)
    local problem = nameplates.Problem(nameplates.Feature.IconOutline);
    if (problem ~= nil) then
        controls.Note(problem);
    end

    if (controls.Section('Appearance', true)) then
        if (controls.Sub('Font', true)) then
            local font = widgets.Dropdown('Font',
                'The font the names are written in. Default is the font everything else is written in.',
                NameFonts(), options.font, '##name.font');
            if (font ~= nil) then
                options.font = font;
                if (save ~= nil) then save(); end
            end
            controls.Checkbox('Bold', '##name.fontBold', options.fontBold,
                'Writes names and check details heavier. Icons and outlines are unchanged.');
            controls.Checkbox('Smooth Font', '##name.fontSmooth', options.fontSmooth,
                'Draws the letters from a finer copy of the font, so curves look smoother. Very small text may look softer.');
        end
        if (controls.Sub('Size')) then
            if (controls.Input('Maximum Name Size', '##name.fontSize', options.fontSize, SMALLEST, LARGEST, '%d px',
                    'How large a name is when close, for players, enemies and NPCs alike. Bar Height follows it.')
                    and options.minSize[1] > options.fontSize[1]) then
                options.minSize[1] = options.fontSize[1];
            end
            if (controls.Input('Minimum Name Size', '##name.minSize', options.minSize, SMALLEST, LARGEST, '%d px',
                    'The smallest a name shrinks to as it gets farther away.')
                    and options.fontSize[1] < options.minSize[1]) then
                options.fontSize[1] = options.minSize[1];
            end
            controls.Slider('Subtarget Size', '##name.subtargetScale', options.subtargetScale, 50, 200, '%d%%',
                'How big the name under the subtarget cursor is while you choose a target.');
            controls.Slider('Letter Spacing', '##name.letterSpacing', options.letterSpacing, 0, 10, '%d px',
                'Extra room between the letters of every name, at its largest. 0 is the font\'s own spacing.');
            controls.Slider('Vertical Offset', '##name.nameOffsetY', options.nameOffsetY, -200, 200, '%d px',
                'Moves every name down from where the game puts it, at its largest, or up below 0. Its bars and statuses go with it.');
        end
        if (controls.Sub('Outlines')) then
            controls.Outline(options.outline, 'Text Outline', '##name.outline',
                'How thick the dark edge round the text is. Icons and bars have an edge of their own.');
            controls.Slider('Text Outline Opacity', '##name.textOutlineOpacity', options.textOutlineOpacity, 0, 100, '%d%%',
                'How solid the edge round the text and the bars is. 0 hides it.');
            controls.Outline(options.iconOutline, 'Icon Outline', '##name.iconOutline',
                'How thick the dark edge round the icons is. Mastery stars and letter badges have their own.');
            controls.Slider('Icon Outline Opacity', '##name.iconOutlineOpacity', options.iconOutlineOpacity, 0, 100, '%d%%',
                'How solid the edge round the icons is. 0 hides it.');
        end
    end

    if (controls.Section('Player Names')) then
        DrawFormat('nameFormat', options, save);
        controls.Choice('Player Icon Source', '##name.playerIconSource', options.playerIconSource, icons.Sources,
            'Where the player icons and mastery stars come from: Game DATs, Bundled or Custom. A source that cannot be loaded falls back to Bundled.');
        local iconProblem = icons.Problem(options.playerIconSource[1]);
        if iconProblem then
            controls.Note(icons.Texture() and ('The chosen icon source could not be loaded, so the bundled icons are used: ' .. iconProblem)
                or ('Player icons unavailable: ' .. iconProblem));
        end
        DrawTokens('nameFormat');
        nameColours.Draw(options, 'playerNames');
    end
    if (controls.Section('Enemy Names')) then
        DrawFormat('monsterFormat', options, save);
        DrawTokens('monsterFormat');
        if (controls.Sub('Notorious Monsters')) then
            controls.Checkbox('Placeholder Icons', '##name.placeholderIcons', options.placeholderIcons,
                'Shows the hunt sign on every placeholder, a monster a notorious monster can spawn in place of.');
            controls.Checkbox('Rename Placeholders', '##name.placeholderRename', options.placeholderRename,
                'Writes Placeholder as the name of every placeholder.');
            controls.Slider('NM Name Size', '##name.nmScale', options.nmScale, 100, 120, '%d%%',
                'How big a notorious monster\'s name is, compared with other names, at every distance.');
        end
        if (controls.Sub('Links')) then
            controls.Checkbox('Link Warning', '##name.linkWarning', options.linkWarning,
                'Shows the link sign beside a monster that would join the fight if you attacked your target.');
            linkLinesSpec.parent = options.linkWarning;
            controls.Checkbox('Link Lines', '##name.linkLines', options.linkLines,
                'Draws a line, in its name\'s colour, from your target to each such monster every few seconds.', linkLinesSpec);
            linkChainsSpec.parent = (options.linkWarning[1] and options.linkLines[1]) == true;
            controls.Checkbox('Link Chains', '##name.linkChains', options.linkChains,
                'Draws fainter lines on from those monsters to the ones that would join them in turn.', linkChainsSpec);
        end
        nameColours.Draw(options, 'enemyNames');
        local rosterProblem = format.Compile(options.monsterFormat[1]).letter and levels.RosterProblem() or nil;
        if (rosterProblem ~= nil) then
            controls.EndSub();
            controls.Note(rosterProblem);
        end
    end
    if (controls.Section('NPC Names')) then
        DrawFormat('npcFormat', options, save);
        DrawTokens('npcFormat');
        nameColours.Draw(options, 'npcNames');
    end
    require('readability').DrawDistance(options);
end

return settings;
