-- Preferred Name defaults, taken from the author's own settings.
-- Existing character settings take precedence. A table of named keys is merged into the defaults'
-- own; a list (a setting's T{ value }) takes their place whole. The statuses ticked to begin with
-- are statuses.lua's, as a default list is filled into a shorter saved one.
require('common');

return T{
    font = 'trebucbi.ttf',
    fontBold = T{ false },
    fontSize = T{ 30 },
    minSize = T{ 10 },
    subtargetScale = T{ 125 },
    outline = T{ 1 },
    iconSize = T{ 90 },
    iconSpacing = T{ 4 },
    showStars = T{ false },
    showCheckDetails = T{ true },
    checkSize = T{ 90 },
    statusAlign = T{ 'left' },
    statusSize = T{ 100 },
    statusOffsetX = T{ 2 },
    statusOffsetY = T{ -5 },
    healthBarWidth = T{ 120 },
    barHeightPercent = T{ 23 }, -- 6.9 px at 30 px: the 7 px bar it was in pixels
    abbreviateDifficulty = T{ true },
    checkDetailsInWords = T{ false },
    nameFormat = T{ '[party: space=2][icons: space=4][name]' },
    npcFormat = T{ '[vendor: space=4][name]' },
    monsterFormat = T{ '[aggro] [name] [letters]' },
    showSelf = T{ false },
    showParty = T{ true },
    showAlliance = T{ true },
    showPlayers = T{ true },
    showMyPet = T{ true },
    showPets = T{ true },
    showNpcs = T{ true },
    showMonsters = T{ true },
    alwaysTarget = T{ false },
    -- only the states given here; the others keep name_colours' own
    nameColours = T{
        playerNames = T{
            normal = T{ enabled = T{ true }, color = T{ 0.759, 0.898, 0.962, 1 } },
            alliance = T{ enabled = T{ true }, color = T{ 0.907, 0.757, 0.524, 1 } },
        },
    },
    hide = T{
        UnderChat = true, WhileLoading = true, DuringEvent = true,
        UnderMap = true, WithInterface = true,
    },
};
