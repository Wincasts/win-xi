# Changelog

## 1.99

- **Marks**: a leader puts a number from 1 to 8 on their target with `/winplates mark 1` to `/winplates mark 8` (or `/winplates mark`, the next free number, or the target's own taken off), and everyone in the party or alliance who runs winplates sees it on that target's name, in front of the whole line: the number cut out of a square in its own colour, with the names' outline. `/winplates mark clear` takes them all off; `/winplates mark send` says them again for someone who joined late. They travel as one line of party chat, readable without winplates (`Mark 1: Goblin Smithy {wp1 1=0102B00F}`); marks made within half a second go out together, and a line too long for the chat drops the names, then splits in two. In a party anyone can mark; in an alliance only the alliance's leader and the parties' leaders; alone, marks are shown to you and nothing is sent. A mark goes when you see its monster die, and after ten minutes; out of your sight it is kept. **Show Marks** (on to begin with) and **Mark Size** (50% to 150% of the name's height, 100% to begin with) are in a new Marks section of the Behaviour tab; `[mark]` in a format draws it there instead. Not yet tried in game.
- Fixed: the cast bar's target could read past the end of the game's entity list when a mob cast on a pet or a summoned monster (an access violation in `packet_in`). The server numbers each one it makes as it goes by the low bits of its id less 0x100, and those run up to 0x9FF, past the end of the game's list of an area's entities (0x900 long); in an area that had made 256 or more since the server started, an action by or on one read past the list's end.
- Fixed: **Guess Before It Acts** made no guess in game. It asked where an enemy stands, how it faces and what it is of the names' own copy of the frame's answers, which keeps only what the names ask, and so found it could not guess; it now asks the game. A guess whose enemy first acts on itself or on a monster is counted right or wrong by its next action on a character, where it was counted as neither. Not yet tried in game.
- Fixed: with **Selected Enemy Only** on, Target Info's caption (and Show Test Info) left your target for whatever the sub-target cursor was on while you chose a target for a spell or an ability. Not yet tried in game.
- Fixed: the `[aggro]` signs, and the signs of the first check's details, were not drawn for the frame their picture was loaded in.
- Fixed: with a **Duration Font** chosen, the names' letters could be wrong for a frame the first time a status's duration was written at a new size.
- Fixed: statuses seen on a player were kept through a change of area made while **Show Statuses** was off, and shown again once it was on.
- Fixed: the game's player icons (**Player Icon Source**, Game DATs) were read into their texture through a lock whose answer could be freed before it was used, an access violation while they loaded.
- A setting the file has as the wrong kind of thing (a word where a number is kept) is its default again when the settings are loaded, for the settings that were read unchecked: Text Outline, the icons' size and spacing, Check Details, the statuses' and the kinds of name shown.

- **Target Info**, a tab of its own after Statuses, on to begin with: when an enemy acts on someone new, a small outlined `>>` and the name of whoever it turned to (yours and your pet's as any other) appear after its name for two seconds, on the name's own line past the end of the whole nameplate, in the name's colour and standing on its baseline, with a quick fade-in as it comes out from the name. More actions on the same target do not show it again, however long after; turning to someone else and back does. **Selected Enemy Only** (on to begin with) keeps it to the enemy you have selected. It tells the target of each action, not ranked enmity. It hides early if either of them dies, the enemy stops fighting or either leaves; zoning, turning it off, another character's settings and unloading forget what was seen. The name, its bars and its statuses do not move for it. Needs Enable winplates and namehook.
- [Experimental] **Guess Before It Acts** (Target Info, on to begin with): an enemy that has just engaged is given a target before its first action. The server names a monster's target only in its actions, so until then the caption goes by what made it engage, the surest first. **Pulled**: a character's or pet's attack, shot, spell, weapon skill or ability landed on it as it engaged or since, and that one is named at once. **Linked**: a fighting monster of its link party has a known target, and it is given the same one at once. **Aggro**, with neither: the only character or pet within 20 yalms of it; or, of several, the one it has stopped in front of, or the one it clearly faces (within 12 degrees, the next 12 further off), three looks running (about a third of a second). Its first action bears the guess out without showing it again, or puts it right. `/winplates guesses` says, for each of the three, how many were guessed, borne out and wrong.
- **Show Test Info** and **Test Target** (You, Pet or Other) preview it over any NPC or character you select, with no fight needed, for two seconds in every three; neither is kept. **Target Info Font** (Same as Names to begin with, Default or an installed font; one that fails to load falls back to the names'), **Target Label Size** (80% to begin with), **Info Opacity** (100%), **Target Label Gap** (under Advanced, 35% of the name's height after it) and **Reset Appearance**. The `>>` is made by `assets/make_target_chevron.py` and packed in unused space on the special sheet; without it the caption is still written.
- **Behaviour**, a tab of its own after Target Info and before Visibility: how a name reacts to being targeted, to overlapping another, to a crowd and to distance. **Target And Subtarget** has Keep Target Name Clear first, then Target Size and Subtarget Size (from Names → Appearance → Size) and Target Emphasis and Target Bar Size (from Bars → Shared Bar Settings; greyed as before until a bar is on); then **Overlapping Names** and **Crowd Decluttering** (from Visibility); then **Distance**: Solid Far Outlines (from Names → Appearance → Outlines) and the distance colours (from Names → Distance Thresholds, a section no more). Visibility keeps Names Shown and Always Show Target. Only the menu changed: the settings, their defaults and what they do are as they were, and saved settings carry over.
- **Overlapping Names** (Behaviour tab; off to begin with): two distant names in line with the camera were drawn on the same pixels, their letters mixed, neither readable. **Separate Overlapping Names** lifts a name that would overlap a nearer one straight up onto a line of its own, just above the nearer name's whole plate with a small gap, a line at a time, up to **Most Lines** (1 to 6, 3 to begin with). **Dim Covered Names** fades a name that still overlaps a nearer one to **Covered Opacity** (10% to 45%, 30% to begin with: under half, so a faded name never hides the one in front). With either on, your sub-target and then your target are placed before every other name, so the others make room for them (Keep Target Name Clear, below). The nearer name keeps its place, by its distance from the camera; two at about the same distance keep their order until one is clearly farther. Names move and fade smoothly, over about an eighth of a second at any frame rate, and go back only once their own place is clear by a few pixels, so turning the camera does not make them jump. Each name is measured as it was drawn the frame before; turned off, lifted and faded names ease back first, and then nothing is measured or placed. `/winplates report` has a line saying how many names are lifted and faded.
- **Keep Target Name Clear** (Behaviour → Target And Subtarget, its first row; on to begin with): a name drawn over your target's or sub-target's name is lifted straight up off it, just clear of its whole plate (and of the other of the two, if it then meets that), so your target can be read whatever else overlaps. It works by itself, with Separate Overlapping Names and Dim Covered Names off: names not touching the two are left where they are, over each other as before, the lifted ones do not make room for each other, and nothing is faded. Lifted names ease up and back as above, with the same margin before they go back, and ease back down when the target is dropped. With neither your target nor your sub-target drawn, nothing is placed. With either of the other two on it is what Target Names In Front was: your sub-target and then your target first in their placing. Not yet tried in game. Requires winxi 106 (`nameplates.SetOffset`, `Measure` and `Bounds`). Not yet tried in game.
- **Solid Far Outlines** (Behaviour → Distance, off to begin with): a distant name keeps the dark edge round its text, icons and bars as solid as a near one's instead of fading it. The whole name's fade at the end of its distance is unchanged. Not yet tried in game.
- **Target Size** (Behaviour → Target And Subtarget, before Subtarget Size; 100% to 200%, 100% to begin with): your target's name that much larger than the others at every distance, grown and shrunk back over about a tenth of a second. A name that is both your target and under the sub-target cursor takes the larger of the two sizes. Its bars grow with it, with Target Bar Size on top. Not yet tried in game.
- **Link Warning** counts the groups monsters' scripts and battlefields make, which come all at once from any distance: the Fomor parties of Lufaise Meadows, Misareaux Coast, Phomiuna Aqueducts and the Sacrarium; the Jailers and Ix'aerns at sea with the monsters that come with them; the dobsonflies, Heliodromos and goblins of Riverne; and each battlefield's groups, arena by arena (BCNMs, KSNMs, ENMs, mission and quest fights, Limbus). While one of a group is your target, every other one the game shows has the link sign, wherever it stands and whichever way it faces. Monsters whose scripts keep them from linking (Sabotenders, Chary Apkallu, the Jacks of Outer Horutoto, QuBia's pots, the Spire of Vahzl's and others) no longer show it, and none shows while your target is one that brings no one (Cactrot Rapido). From winxi 96's `links` set, which now has what the monsters' scripts set as they appear and the battlefields' groups; groups the server decides only while it runs (the moblins that call others, groups made mid-fight, monsters that sleep by night) are still not counted. Requires winxi 96. Not yet tried in game.

## 1.98

- No steps along the bars' outline where Lens turns a bar. **Bar Outline** was the plugin's halo round a hard-edged frame, hard copies of it, whose top and foot showed steps against the world wherever a bar was not level. It is now the bar's shape again in the name's dark edge colour, larger by the outline's thickness all round, under the frame, with the faint shadow a name's edge has under that: soft-edged, as the backdrop and the fill already were. The frame is soft-edged in its own colour (Frame Colour, Target Emphasis's white) whatever it is. Thickness, opacity and fading with distance are as they were; the outline's corners are square where the halo's were cut.

## 1.97

- **Cursor Style** Corners (`/wxi`'s Cursor tab, winxi 86): the arrow over your target gives way to corners round your target's whole line, a light line in **Cursor Color** over a dark one, slowly brightening and dimming, a few pixels clear of it, drawn into the name as the rest of it is, so they go with it under Lens. While you pick a sub-target, the line under the sub-target cursor has them too, in **Subtarget Color**; when uihook says the game has coloured its arrow red or yellow for range, in that colour instead. uihook leaves out the game's arrows while Corners is chosen; without uihook the arrows stay, and the corners are drawn as well. The other styles change the arrows themselves, through uihook, and draw nothing here. winplates tells uihook the theme's cursor as it loads and whenever the theme changes. Requires winxi 85. Not yet tried in game.

## 1.96

- **Link Warning** (Names → Enemy Names → Links, on to begin with): while your target is a living monster, the link sign from the check line shows beside each other monster that would join the fight if you attacked it. It goes just before the aggro sign, as large, a little apart; where the format has no `[aggro]` or the monster no aggro sign, just before the name (and before a placeholder's hunt sign). The line stays centred, and the bars' Fit To measures it with the sign.
- What it goes by, as the server decides a link: the same linking group as the target, built as the server builds them when the area loads (by family, by the links between families, and every monster in Dynamis, in the server's order, so a monster can link through a third); within link range of the target (10 yalms unless the data says otherwise); facing the target, within 45 degrees, for a monster that notices by sight alone; and not already fighting, claimed or dead. Of the target's own family, only a family that links.
- What it cannot know: walls (the server asks for a clear line between them), and groups a monster's script makes (Fomor parties, the Jailers' groups at sea, battlefields), not counted yet.
- From WinXI's new `links` set (each area's monsters with the server's family, links between families, link range and senses), read once an area. Requires winxi 84.
## 1.95

- **Fit To** (Bars → Shared Bar Settings) takes the place of the switch Fit To Name: **Off** (to begin with), the bars Bar Width, centred under the whole line as before; **Name**, as wide as the name and its letter badges and centred under them, as Fit To Name was; **Whole Line**, as wide as everything the line writes (icons, party and vendor signs, the aggro or hunt sign, the name, letter badges, level, distance, the checked sign and the spaces between), the width the line is centred by, and centred under it.
- **Fit Padding** (-10 to 20 px, 0 to begin with): screen pixels at the name's largest added to each end of a fitted bar, shrinking with the name as the bar does; below 0, taken off. **Maximum Bar Width** (12–600 px, 600 to begin with): the widest a fitted bar grows, never less than Bar Width, which stays the least; dragging Bar Width above it takes it up too. A bar held at either stays centred on what it is fitted to. Both greyed while Fit To is Off.
- **Bar Height** is a percentage of the name's size at its largest, Maximum Name Size: 10% to 100%, where it was 3–40 px. It still shrinks with the name, and Cast Bar Height and HP Percent Inside work from it as before. 40% is the plain default's 6 px at 15 px; the preferred defaults' 7 px at 30 px is 23% (6.9 px).
- For the bars, a `[distance]` or `[level]` is measured with every digit as wide as the font's widest, so that under Whole Line the bars do not change width, and under Off and Whole Line do not move, as the distance changes, while its number of digits stays the same. The line is drawn as it is. Kept with the words' measure: nothing more is done each frame.
- An older settings file is brought over once as it loads: Fit To Name on becomes Fit To's Name, off its Off; a Bar Height in pixels becomes the percentage of its Maximum Name Size nearest the same height. The old settings are let go of.

## 1.94

- **Fill Shading** (Bars → Shared Bar Settings, None to begin with): Soft or Strong shades the filled part of health and cast bars in bands, lighter at the top, the fill's colour in the middle and darker at the bottom; Soft is three bands, Strong four, each a whole number of pixels tall.
- **Bar Shape** (Square to begin with): **Rounded**, round ends on the frame, the empty part and the fill, or **Slanted**, a parallelogram leaning 24°. The fill is cut straight where it ends. The ends are drawn from the last cell of the signs' picture, `assets/special.png` (`assets/make_special_sheet.py` makes them, at 32, 16 and 8 px, since the plugin samples without mipmaps); while it cannot be loaded the bars are Square.
- **Backdrop Colour** and **Frame Colour** (Shared Bar Settings) and **Cast Backdrop Colour** (Cast Bars): colour pickers with opacity for a health bar's empty part, both bars' border and a cast bar's empty part, the colours they always had to begin with. The two backdrops are apart because the bars always had different ones.
- **Target Emphasis** (off) and **Target Bar Size** (100–150%, 125 to begin with): your target's health and cast bars larger, in a white frame, still centred under the name.
- **Damage Trail** (Health Bars, off): the HP just lost stays pale on the bar for 0.4 s and drains to the new HP over 0.6 s; a blow while it shows holds it again from where it is. None on a name first seen or when HP rises. Kept for up to 256 characters by server ID.
- **HP Percent** (Health Bars, None to begin with): **Beside**, the HP left right of the bar in the names' font with their outline, as large as the cast's timer, the bar staying centred under the name; **Inside**, centred in the bar, which grows to fit the text while it is too thin.
- **Cast Bar Height** (Cast Bars, 25–100% of Bar Height, 100 to begin with): a thinner cast bar, as wide as the health bar.
- **Interrupted And Completed** (Cast Bars, off): an interrupted spell or move stays 0.6 s as a full red bar with Interrupted in place of its name; a completed spell flashes white for a quarter of a second. From winxi 83's `castbar.Endings`, which other addons do not switch on. Requires winxi 83.
- **Show Cast Target** (Cast Text, off): the action's target after its name, `Bomb Toss > Tester`, when it is known and is not the caster. The arrow is `>`: the names' letters are read a byte at a time, so no arrow outside plain ASCII would draw. The target's name is looked up once a cast.
- The **Preview** shows all of it: the shading, the shape, the percent, a damage trail (its HP falls in four blows while Damage Trail is on), and a completed and an interrupted sample cast.
- With every new setting at its default the bars are drawn exactly as in 1.93, quad for quad. Each new setting is kept to its choices or bounds as the settings load.

## 1.93

- **Notorious Monsters**, a sub-section of Enemy Names (Names tab): nothing is picked, as NM Tracking had a monster picked until 1.90. Its settings apply to every notorious monster of the area and every placeholder, a monster one can spawn in place of, from the monster data; a monster is notorious when its table says so or the data lists placeholders for it. **Placeholder Icons** (off): every placeholder has the hunt sign, in the aggro sign's place where Enemy Format has `[aggro]`, or else just before its name, as large as at `[aggro]`, a little apart, with the line still centred. **Rename Placeholders** (off): a placeholder's name is written Placeholder, with or without the sign. **NM Name Size** (100% to 120%, 100 to begin with): a notorious monster's name that much larger at every distance. Notorious monsters have no hunt sign. Notorious monsters and placeholders keep every detail under Crowd Decluttering.
- Two colour overrides for enemies, each a tick and a colour, off to begin with: **Notorious Monster** (gold) and **Placeholder** (teal). They colour the name, its letters and the health bar's fill as the others do, after Dead and before Call For Help and the claims.
- The settings NM Tracking left in a settings file (Tracked NM, Label Placeholders and its size) are let go of as it loads: an old Label Placeholders does not switch Rename Placeholders on.

## 1.92

- The Statuses tab has three sections where Display had them all: **Display** (Enabled, the row's icons and place, Only Yours On Enemies, Preview), **Durations** (Show Durations and the times' size, font, colours and Low Time Warning) and **Removable Marks**, then Entity Types and Selected Statuses. Each section's rows are greyed under its switch whichever is open.
- **Preview** (Statuses → Display) shows sample statuses for what each name is, ticked or not: over a character mostly buffs you cast (Protect, Shell, Haste) and one debuff running out (Paralysis), over a monster mostly debuffs (your Dia and Slow, a Paralysis) and one buff Dispel removes (Attack Boost), each with a sample time in its colour.
- **Low Time Warning** (Statuses → Durations, 10 seconds to begin with, 0 for none): an icon with that little time left fades out and in, smoothly; its time keeps its colour. The preview's first icon is running out. **Only Yours On Enemies** (off): a monster's row has only the statuses you put there. **Removable Marks** (off): a small square in a dark border, inside the top right corner of each status a spell can take off, **Curable Mark Colour** (light blue) on a character's debuffs Erase, a -na spell or a waltz removes and **Dispellable Mark Colour** (amber) on a monster's buffs Dispel removes (a character's buffs and a monster's debuffs unmarked), from the server's flags. **Only What You Can Remove** (under Removable Marks, off): only what a spell the player has learned and can cast now takes off, by job and level, a level sync included (winxi.cleanse). Petrification, Doom and Curse II are marked curable as well. Requires winxi 78.
- **Show Durations** (Statuses → Durations, off to begin with): the time left under each status icon, in the names' letters and outlined as they are. Your own are exact, read from the game. Everyone else's are estimates in **Estimate Colour** (yellow to begin with): a status seen to land lasts its spell's or monster move's usual time on the server, one seen to appear on a party member its status's usual time from then, and `-` is written where neither is known or the estimate has run out while the status is still on. Statuses you cast are written in **Your Colour** (green to begin with) until someone else's is seen to land over them, so you can see when yours is replaced. **Duration Size** (30–100% of the icon, 50 to begin with) and **Duration Font**: Same as Names (to begin with), Default, or a font file, drawn as the cast's own font is. Above a name the row is raised to make room. The estimates are winxi's `winxi.statustimes`: what was seen to land on you and your party, and whose it was, is kept through a change of area. The server's durations set now has the enhancing spells', songs' and ninjutsu's base times as well. Requires winxi 76.

## 1.91

- A name the game hides is not drawn: a Chigoe's until it is engaged (and again once it disengages), or an NPC's the server keeps hidden. The game gives such a name no text, and since 1.69 the entity's name was written in its place, so Chigoes had names before they were aggroed. Only your own name is written from the entity when the text is empty, as 1.69 meant.

## 1.90

- `/winplates dev` and the NM Tracking tab it showed are gone, for the beta: Tracked NM, Target Size and Label Placeholders are no longer settings, and a monster tracked before is let go of as the settings load, so nothing is marked with the hunt sign. `/winplates diag` and `/winplates report` are as they were.

## 1.89

- Vertical Offset (Appearance → Size): moves every name up or down from the point over the character the game draws it at, -200 to 200 screen pixels at the name's largest, shrinking with the name as it goes further off; 0, where the game puts it, to begin with. Below 0 is up. Mastery stars, health and cast bars, check details and the status row go with the name.

## 1.88

- No crash logging a second character in. After one character had logged out, the next one's login could end in an EXCEPTION_ACCESS_VIOLATION: the letter badges and Smooth Font read imgui's font texture back by the address namehook gave, which a namehook before 1.52 gives only as it draws a name, so while the loading screen drew none it was still the first character's, and once this character's font and sizes had imgui make the texture again, a freed one. With namehook 1.52, which gives this frame's every frame, the address is read as before; with an older one only in a frame names were drawn in. Requires winxi 74.

## 1.87

- Renamed winplates: the addon is `winplates` (`addons\winplates`, `/addon load winplates`), its settings window winplates Settings and its command `/winplates`, with `/name` kept as another way in. Each character's settings are brought over from `config\addons\name` the first time it logs in (winxi.shell's formerName). Logs and support reports go to `config\addons\winplates\logs` as `winplates-…txt`, and Enable Name is Enable winplates. Remove the old `addons\name` folder.

## 1.86

- A distant name's outline fades rather than thins. Text, icon and bar outlines stepped from one whole pixel thickness to the next as a name went further off (2 px close to 1 px far), so the edge popped; now each keeps its chosen thickness at every distance and grows fainter instead, as solid as the thinner edge would have been.
- The cast bars' watch on the action packets is winxi 67's `winxi.castbar`, so party can show casts too; name's cast bars are as they were. Requires winxi 67.
- Health and cast bars have an outline: Bar Outline (Bars → Shared Bar Settings, None to 3 px, 1 to begin with) sets how thick it is and Text Outline Opacity how solid, in the text's dark colour and fading with the name as the letters' edge does, whatever Text Outline is; None leaves the bars as they were, their soft edge and all.
- Your own statuses show again: winxi.partystatus read them only from a Lua table, and Ashita gives its own array.
- The settings are described rows (winxi 65): every setting a name, a sentence under it saying what it does, and its control at the right; the (?) marks and their tooltips are gone, as are the radio buttons (Text Outline and Icon Outline are dropdowns, None to 3 px) and the tree nodes (Colour Overrides is a sub-section of each kind of name, collapsed to start, each state's tick and colour on one row; Format Tokens, under it, holds the token reference the (?) had). The Names tab's Appearance is three sub-sections, Font, Size and Outlines; each format's Reset is the row after it; sizes and distances are sliders with their unit. In Bars, Entity Types is a sub-section of Health Bars, Show Weaponskills and Cast Text are greyed under Enabled instead of hidden; in Statuses, Display's rows are greyed under Enabled too. Visibility is one section, Names Shown, with Players, Pets and NPCs & Monsters as sub-sections and Always Show Target after them, then Crowd Decluttering; NM Tracking's Label Placeholders is a row of Tracked Monster. Diagnostics stays a section of General, collapsed to start, its reports action rows. `tooltips/name.md` now feeds only the token reference.

## 1.85

- The statuses over enemies: Sleep, bind, paralysis, blindness, silence, poison, gravity and flash wear off when the server says so: their message is 204, which only Dia, Bio and Slow's 206 was listened for. Bind ends with a blow, weapon skill, spell or additional effect that does damage, as sleep does, unless you cast it: the server tells the caster when it breaks, and one hit in twenty does not.
- Monsters' ready times are Phoenix's as live loads them: a lizard's Baleful Gaze readies in 1.8 s (a Phoenix module's), and the 1,375 moves commented out of the server's table, which it never loads, are no longer in it.
- The Statuses tab lists the statuses Phoenix has (`winxi.statuses`), up to 813, where it stopped at 635 and kept its own list of numbers to leave out; without winxi's data it lists what the game names, as before.
- Vendors: Taza in Lower Jeuno, whose shop the era module adds, is one; the vendor list is read from Phoenix's NPCs as its modules patch them.

## 1.84

- The player's and the party's statuses over names are read by winxi 64's `winxi.partystatus`, which party reads them through too, so the two show the same. Nothing drawn changes. Requires winxi 64.

## 1.83

- Every tooltip in the settings reread for plain words: each says what its setting does and what it leaves alone, no longer how it is done, which plugin version it needs or what it costs. The format editors keep their token reference. Tracked NM no longer asks for a Show Aggro Icons setting that is gone. `tooltips/name.md` is the source, as before.

## 1.82

- The diagnostics report says what did not make it: the names namehook's list had no room for last frame and the drawings it refused since loading (namehook 1.42), and the names and quads Name could not hand over since it was loaded, the buffer or a name being full. Requires winxi 58.

## 1.81

- Requires winxi 55: where namehook is unloaded and loaded again between two frames, at another address or as another build, the block found in the old DLL is let go of, never read or written.

## 1.80

- Bar Texture is gone from Health Bars and Cast Bars: the bars were not drawing in WinXI's art, and every bar is now the plain one. `bar_art.lua` is removed, the signs (special.png) have their slot to themselves again, and a saved `healthBarTexture` or `castBarTexture` is dropped when settings load.

## 1.79

- Unloading Name now invalidates its published drawing buffer and relinquishes its claim before releasing owned textures, including a texture submitted before the plugin's first scene consumes it. Cleanup remains idempotent.
- Textured-bar cleanup runs only after cached DLL writers have been discarded: losing/unloading namehook cannot leave bar teardown writing into its old draw buffer. WinXI's shared name lookup also forgets its entity-to-slot cache on observed plugin unload/rebinding, even when the DLL reuses the same address and sequence.
- Remove a temporary table from target-colour pulse checks. Formats, sizes, colours and rendering order are unchanged.
- Regression tests cover textured-bar teardown ordering, addon unload/claim release, lookup ownership across reload, and stale writer invalidation. The minimum-WinXI test no longer embeds an outdated version string.

## 1.78

- A name over someone under Invisible is never drawn, whatever Visibility, the whitelist or Always Show Target would have; nor is it counted toward Crowd Decluttering. Who is invisible is the server's word: the flag Phoenix sends for Invisible in another player's update (0x0D, the u32 at 0x20, bit 29, with the general update) and in your own status (0x37, the u32 at 0x2C, bit 15), sent again each time a status effect comes or goes. It is forgotten when the player leaves your area or you change areas. Someone already invisible when Name is loaded is known from their next update. With Enable Name off, the game's own names are left to the game.
- Tests: name_check, a targeted party member set out, not while invisible, by either packet; a position update leaving it as it was; forgotten when the player goes and in another area.

## 1.77

- The spawn letters (`mob_letters.lua`) and the reading of the area's names from the game's files (`zone_names.lua`) are winxi's now, shared with party, which letters its target the same way. Nothing changes in what is written; name needs winxi 52.
- Health Bars and Cast Bars are one tab, **Bars**: **Shared Bar Settings** first (Bar Width, Bar Height, Fit to Name and Preview, waiting until either kind is enabled), then **Health Bars** (Enabled, Combat Only, Bar Texture), **Health Bar Entity Types**, **Cast Bars** (Enabled, Show Weaponskills, Text Only for Weaponskills, Bar Texture) and **Cast Text**. The tabs after it move up one.
- **Fit to Name** (was Auto-scale to Name, the same saved setting) widens health bars too, with or without a cast; the saved width is still the least.
- One **Preview** for both: every enabled bar is shown, the health bars emptying and filling and the sample cast under the names; the two previews of 1.76 are gone.
- Tests: the tab's sections, places and what waits for what; one preview driving both; Fit to Name on a health bar alone; the tabs after it renumbered.

## 1.76

- Bar Texture for health bars (Health Bars → Health Bars) and for cast bars (Cast Bars → Cast Bars), each its own: Plain (the bar as it was, and to begin with) or one of WinXI's Bar Textures, the art party's HP bars are drawn in, tinted the name's colour and drawn as WinXI draws it (the back and front in three, their ends kept to the bar's height, the fill squeezed to how far it goes). The plugin's eight textures are all taken, so the sets in use are packed with Name's own signs (special.png) into one sheet of the addon's own (`bar_art.lua`), at their own size and at a half and a quarter of it, and a bar is drawn from the copy nearest its height: the plugin samples without mipmaps. The fill's end is softened as the plain bar's is with namehook 1.37. Art that will not load leaves the bar Plain.
- Health Bars → Preview: while it is on and its section is open, every name that can have a health bar has one, emptying and filling again, each name a little apart, at full health and out of combat too (Combat Only is set aside, Entity Types are not). Session-only, as the cast bars' Preview.
- Cast Bars → Cast Text → Font: the action name and timer in a font of their own: Same as Names (to begin with), Default, or a .ttf of `C:\Windows\Fonts`. Its letters are kept at the names' sizes and drawn from imgui's texture as it is, not the Smooth Font sheet; Bold follows the names'. A font that will not load is the names' own. Size and colour were already there (Cast Name Size, Timer Size, Text Colour).
- Needs WinXI 49 (namehook 1.37 for the softened fill).
- Tests: the textures settled, the sheet made once from the signs and the set's art and let go, the signs remapped into it, seven quads from the shared sheet in the plain bar's place, the copy by height, plain where the set is not in the sheet, no retry every frame after a failure; the preview over time, per name, gone once its control is not drawn; the cast text in its own font, Default and a missing one; a textured cast bar through the whole frame.

## 1.75

- `[space]`, a gap of its own in a format: `[space]` is 4 px, `[space: N]` (or `size=N`) N screen pixels, 0 to 64, scaled as `space=` is. It is only put between two things written: never at either end of the line, nor beside a token that writes nothing, so `[icons][space: 4][name]` leaves no gap for a player with no icons. Two together are their sizes added. An `[icons]`, `[party]` or `[vendor]` without its own `space=` followed by a `[space]` gives up its own spacing, so `[icons][space: 4][name]` lays out as `[icons: space=4][name]`. `space=` on a token works as before; saved and default formats are unchanged.
- The format tips list `[space]`.
- Tests: parsed, clamped and written back; the gap between icon and name, centred; as `space=` would; 4 px without a size; two summed; none without icons, at the end, or before what writes nothing.

## 1.74

- Text Outline Opacity (%), under General Name Appearance after Text Outline: the outline round text alone (names, levels, distances, check details and cast text) from 0% to 100%, as Icon Outline Opacity is for icons. 100% to begin with, the outline as it was.
- Tests: the letters' edge at the setting's opacity and as it was at 100%, the icon's edge left to its own; kept within 0 to 100; the menu has it.

## 1.73

- `size=25`–`300` on `[aggro]` (the sign's height as a percentage of the name's, 125 without it; the hunt sign too) and `[checked]` (the magnifying glass as a percentage of the letters, 70 without it), as `[icons]`, `[party]` and `[vendor]` have it.
- The format editors' (?) tips list the options again, between the tokens and the example: what any token takes (`color`, `space`, `when`, `within`) and each token's own (`spacing`, `size`, `gap`, `replace`, `decimals`, `exact`, `nocombat`, `type`), only those of the tokens that format has.
- Tests: `size=` parsed, clamped and written back, only where it belongs; the aggro sign sized and the name moved on; each format tip lists its options.

## 1.72

- Linkshell pearls are as bright as the game's. The game draws a pearl's colour doubled, 0x80 being the icon as it is and more brightening it, and a pearl's colour goes above 0x80; Name capped it at the icon's own brightness, so pearls of bright colours were darker than the game's (by about an eighth on a channel of 0x8F, by nearly half at 0xF0). With namehook 1.36 the pearl is given its colour as the game has it and drawn doubled, its outline not; with an older namehook it is drawn as before. A colour of the format's own (`[icons: color=…]`) is not doubled. Needs winxi 48 (`nameplates.Feature.Doubled`).
- Tests: the pearl's colour and flag with namehook 1.36 and an older one, and a format's colour not doubled.

## 1.71

- `[level: nocombat]`: the level is left out while the monster is in combat (engaged and alive, as Combat Only health bars have it), and written again once it is not, its corpse included. Typed text round it stays. `nocombat=false` is the same as leaving it off.
- Tests: the option parsed, only on `[level]`, written back; the level left out in combat, back out of it and on the corpse.

## 1.70

- Letter Spacing (px), under General Name Appearance after Subtarget Size: extra space between the letters of every name, 0 to 10 px at the name's largest, shrinking with the name as it goes further off. 0, the font's own spacing, to begin with. Everything in the format line is spaced, typed text included; icons, signs, letter badges, check details and cast text are not.
- `spacing=0`–`10` on `[name]`, `[level]` and `[distance]`: that token's own letter spacing in place of the setting, e.g. `[name: spacing=2]`.
- Tests: the option parsed, kept within bounds and written back; letters moved apart by the setting and still centred; a token's own spacing.

## 1.69

- Fix the player's own name vanishing while they are their own target: choosing themselves as a sub target (a spell, an item) and the confirm after it. The game gives that name line no text then; what was written for the character before is kept, icons and all, and with nothing before the entity's name is written.
- Tests: the own name given no text, drawn as it was, and the entity's name with nothing before. The report check expects 1.69 (it was left at 1.67 by 1.68).

## 1.68

- Keep a checked monster's level after it dies, while its body is there with grey health, in place of going back to the range. The check is forgotten once the client stops showing the body, or once its place is seen alive again (respawned out of sight). The defeat message only notes the death, as the health may not yet read 0.
- Tests: the level kept on the corpse, forgotten at despawn, the respawn showing the range, a corpse respawned out of sight, the defeat message before the health reaches 0.

## 1.67

- Move Diagnostics from Names into General, under the General section; it works while Enable Name is off. Distance Thresholds moves to the bottom of Names.
- Make the vendor coin a token: `[vendor]` draws it where it is in a format for an NPC that sells, with `size` and `space` as `[icons]` has, and nothing (no space either) for any other. The Vendor Icons setting goes; if it was on, `[vendor: space=N]` (N the old icon spacing) goes before the NPC format once.
- Make the party and alliance signs a token: `[party]`, with `size` and `space`, and `replace` to leave out the game's icons for a member who has a sign. The Party Icons setting goes; Beside becomes `[party: space=2]` before `[icons]` (the icons' gap), Replace `[party: replace, space=…]` with the icons' spacing, Off nothing, once.
- New and preset formats: players `[party: space=2][icons: space=4][name]`, NPCs `[vendor: space=4][name]` (Minimal stays `[name]`). The format tooltips list `[party]` and `[vendor]`.
- Tests: the migration for each Party Icons mode and Vendor Icons, once only; a sign's width; the coin after the name; `[party: replace]`; Diagnostics in General, Distance Thresholds last, the two settings gone.

## 1.66

- Move Crowd Decluttering from Names to the bottom of the Visibility tab; Distance Thresholds stays under Names.
- Put each format's Reset button on the same row as its editor, the two together as wide as the other controls.
- The format (?) lists every token that kind of name can have (players and NPCs: [name], [icons], [distance]; enemies: [name], [level], [aggro], [checked], [letters], [distance]) with an example, and no longer has the options section.
- Remove the Help / Examples dropdowns (letters, check details, statuses); what they said is now in the (?) of the settings they were about.
- Extend the menu check: Reset beside each editor, the tokens each tooltip lists, no options section, no Help / Examples anywhere, Crowd Decluttering in Visibility.

## 1.65

- Give Cast Bars and Check Details tabs of their own, after Health Bars: Cast Bars holds what was Health Bars → Cast Bars and Cast Text, with the Shared Bar Size there too; Check Details holds what was under Names → Enemy Names → Check Details, the rest greyed out while Enabled is off. Saved settings are unchanged.
- Each part a name has is turned on and off in its own tab: the Health Bars and Status Icons switches leave General, which keeps Enable Name and Preset. Presets still set them.
- Update the menu, statuses, report and visibility checks for the new tabs.

## 1.64

- Add Health Bars → Cast Text: Show Action Name, Show Timer, Text Colour (White, Name Colour or Custom, with a colour picker) and the Cast Name Size and Timer Size sliders, moved here from Cast Bars. White stays the default.
- Add Text Only for Weaponskills under Show Weaponskills, on by default: weaponskills and monster TP moves show their name and timer with no bar, starting where the bar would. Spells keep their bar.
- Extend actual-quad tests for each text colour, hidden name/timer rows and text-only TP moves, and the menu check for the new controls and their settling.

## 1.63

- Make spell/skill/preview cast-bar fills inherit the resolved entity-name colour, including explicit name-token tint and normal text fading, instead of fixed blue/orange fills.
- Add opt-in Auto-scale to Name: extend from the saved minimum shared width to the rendered entity-name/visible-letter span in either token order. Exclude surrounding icons/details, honour visibility conditions, centre under the measured span, and keep an eligible HP row aligned with the cast row. Ordinary HP-only geometry, name placement and bar height are unchanged.
- Extend actual-quad tests for resolved tint, measured width, letter ordering, saved minimum width, unrelated format text and shared HP/cast alignment.

## 1.62

- Add independent Cast Name Size and Timer Size controls (25–200% of nameplate font, default 75% to preserve the existing appearance). Keep bar dimensions unchanged and account for resized captions in below-name status placement.
- Add a session-only animated in-world cast-bar preview. Clearly label samples, alternate spell/TP styles when weaponskills are enabled, prefer real actions, and create no fake actor records or packets. Stop after leaving the visible controls; reset on disable/profile changes. Do not save preview state.
- Extend actual-quad, scaling, preview lifecycle, real-action precedence and settings validation checks. Native and WinXI requirements are unchanged.

## 1.61

- Add opt-in packet-observed cast bars with action name and timer below the bar. Reuse the HP bar's origin, font-atlas white pixel, scaling and saved width/height. Move the dimension controls to Shared Bar Size without renaming saved keys. An eligible enabled HP row sits above cast, including full HP while casting, so damage cannot shift the cast row.
- Add Show Weaponskills under enabled Cast Bars: display readied TP moves with estimated base preparation times; briefly show completed/instant weaponskills as Used, without inventing a ready phase.
- Clearly mark base-time estimates (~), use Waiting after a predicted end, and show elapsed (+) without fabricated fill for unknown timings. Real matching finish/interrupt packets take precedence. Validate first-result packet bounds, deduplicate events, check live server identity, bound actors/timeouts, and clear on death/despawn/zone/profile/disable/plugin loss.
- Include cast tracking counts (no action/actor names) in support reports. Keep active casters detailed under crowd decluttering; place below-name statuses after cast labels/timer.
- Add generated Phoenix base mob ready times and a reproducible builder, with packet/lifecycle/actual-quad/shared-size/stacking/capacity and generator tests. No new native ABI or DLL beyond namehook 1.35 is required; WinXI minimum stays 47.

## 1.60

- Add opt-in Crowd Decluttering: after sustained on-screen crowding, keep ordinary plates' core names/letters/aggro cues and omit secondary details, icons, stars, check lines, HP bars and status rows. Keep targets/subtargets, party/alliance/self/own pet, whitelisted/charmed players and tracked NM/placeholders fully detailed. Never move anchors or rewrite saved formats. Default 20 anchors / 750 ms, with a three-name exit margin.
- Add opt-in distance-token warning/danger colours and hysteresis. Defaults 20/25 yalms and a 1-yalm exit margin; colours are editable, explicit token colours win, and normal fading is retained. Invalid distances no longer retain stale text. These are distance thresholds, not action-range guarantees.
- Add one-click Write Report and `/name report`, independent of diagnostic recording. Include versions/capabilities, display/draw counts, generated atlas sizes, artwork source/fallback and recorded failure counts. Omit character names, chat, paths, formats, raw errors and history. Keep detailed diagnostic logs separate.
- Require WinXI 47 for copied public namehook capability metadata; renderer remains namehook 1.35 / ABI 3. No new native build required beyond 1.35.
- Add policy, actual-quad, privacy/redaction, file-write failure and UI regression checks. Presentation state resets on deactivation/profile and zone changes.

## 1.59

- Added editable tooltip catalogues, Enable Name gating, filtered Smooth Font, guarded supersampled letter badges, selectable Game DATs/Bundled/Custom player icons, and independent icon outline width/opacity. Game DATs honour Pivot's fopen redirection; missing/unsupported sources retain a bundled fallback.
- Require WinXI 46 and namehook's optional capability sidecar (1.35) for custom rendering. An older ABI-compatible plugin now leaves native names intact and reports an update warning instead of silently ignoring independent icon width. Visibility remains usable.
- Release generated text, badge, active DAT and owned PNG textures on deactivation/settings changes. Badge rebuilds explicitly release old GPU textures, and disabling letters drops the badge atlas. ImGui's shared font allocation is not forcibly cleared.
- Skip player-atlas work when icons and stars are both disabled, party-role gathering when no format uses icons, and the redundant filtered-text rung pass when Smooth Font is off. Keep warming the native font rungs to avoid atlas churn.
- Regression coverage includes lifecycle/compatibility, bounded capability scans, deterministic release, and existing layouts/rendering fallbacks.

## 1.58

- **Party Icons**, under Player Names: a sign of each party and alliance member's place, drawn where `[icons]` is in Player Format: Alliance Leader, Party Leader, another party's leader, Alliance Member and Party Member. **Beside Game Icons** (to begin with) puts it before the game's icons, **Replace Game Icons** in their place, and **Off** leaves the game's alone. The game writes nothing of it over a name: it is read each frame from the party's memory, its 18 members' server ids and the leaders' (`roles.lua`). Players outside the party and alliance keep the game's icons; alone, there is none.
- The tracked notorious monster's sign, the vendor coin and the five party signs are one sheet, `assets/special.png`, four to a row (`special.lua`, `assets/make_special_sheet.py`), loaded while any is wanted.

## 1.57

- **Vendor Icons**, under NPC Names and on to begin with: a coin before the name of every NPC that sells, as large as a player's icons and Icon Spacing from the name. Which do is `vendor_list.lua`, 325 names in 62 areas, made by `tools/build_name_vendors.py` from the Phoenix server's live branch: every NPC whose script opens a gil shop, a guild shop or a conquest outpost's, or whose era override does. The plugin's eight textures are all taken, so the coin and the tracked notorious monster's sign share one sheet, `assets/special.png` (`assets/make_special_sheet.py`), loaded while either is wanted.

## 1.56

- Sleep over a name is taken off when its owner is hit, hurt by a spell, weapon skill, ability or additional effect, or cured, as the server wakes them then and tells only the one who put the sleep there; it stayed its whole length before. One with Poison, Dia, Bio, an elemental debuff or Requiem on them is woken by the server's next regen tick, so their sleep is given three seconds at most (winxi.debuffs).

## 1.55

- What the Experimental Builder alone could make, which went in 1.38, is gone with it: a saved check line (`checkFormat`) is let go of as the settings are loaded, and the original check line is drawn; its tokens `[mob]`, `[difficulty]`, `[checklevel]`, `[senses]`, `[links]` and `[text: value=]` are written as typed, like any other brackets; `mob_fields.lua` and `mob_readable.lua` are gone. `when=` and `within=` on a format's own tokens stay as they were.
- Tidied, with nothing drawn differently: functions nothing called are gone (`format.Mob`, `icons.Find`, `icons.Has`, `icons.Draw`, `custom.Find` and the load event that called it, `levels.IsChecked`); the three packet handlers are one, in name.lua, handing each packet to levels, diag, the colours and the statuses; the diagnostics are set up once as the settings load, not twice; custom.Settle makes its settings good from one table of them; the letters are let go of by one function wherever they are; `name_defaults.lua` no longer repeats the shell's own fade and theme defaults. The Names, Health Bars and NM Tracking tabs are `custom_settings.lua`, leaving `custom.lua` the drawing; the two passes over a line's parts, measuring and writing, share what a part writes and its colour (`partWords`, `partColor`).
- Less asked of the game each frame, with nothing drawn differently. A name's id, HP, status, claim and distance are read once a frame however many parts ask (the steady colour, the overrides, the health bar and Combat Only each did); the party's statuses are read a member at a time where Ashita can read a block (`ashita.memory.read_array`), and a byte at a time as before where it cannot; the font's white pixel, for the bars, is asked of imgui once a frame; the party's ids for the claim colours fill one table rather than a new one each frame; and `winxi.nameplates` works out the room for quads once a frame, not once a quad.
- Colour Overrides with no state ticked ask nothing of the entity. The colour was the game's either way, but the name's HP, and an enemy's claim, were read first for every name every frame.
- Tests: three checks had been failing unnoticed, as `tests/run.sh` does not stop at a name check. `name_letters_check` runs on its own again (since 1.50 it needs winxi on its path, and an install path for winxi.mobs to look under); `name_healthbar_render_check` follows the shared bars (it set per-type tables the defaults have not had since 1.53) and no longer counts an HP read with bars off that the overrides made; `name_check` colours its enemy by Unclaimed, Targeted having gone in 1.47.

## 1.54

- Timed, not counted, so that 144 frames a second is as 60: a leap in a name's size is believed once it has lasted a tenth of a second (it was 4 frames), which is longer than the game's own frame of a 30th under TrueFPS, where the game's full size for a target that has just been taken lasts five frames at 144; the sub target's size is held for half a second after (it was 30 frames); and Diagnostics sees a pause after half a second, as namehook 1.28 does. Needs namehook 1.28 for the game's names to be back after half a second at every frame rate.

## 1.53

- Settings nothing reads any more are no longer kept. Show Mob Level and Show Aggro Icons are gone, as is an unused one for status icons. Show Icons, Mob Letters and Double Letters, and the per-type health bar tables, are read once more from a file saved before the formats and shared bars took their place, brought over as before, and then let go of. A new character's settings, and a settled character's, are otherwise as they were.
- Functions nothing called are gone: `custom.PreviewFont`, `block_rules.Set`, `entity_types.Has`, `name_types.Get` and `Maximum`, and the badge image's `set`.

## 1.52

- Statuses taken off the list no longer come back. Ashita fills each place a saved list lacks from the default list, so a list saved shorter than the default came back with the default's tail on it, statuses unticked among them, some twice; a list emptied came back full. The default list is empty now, and a new character's ticked statuses are given once, as the settings are loaded (`statusListVersion`). A list saved before is kept with each status once, in order: what the merge had already added to it cannot be told from what was ticked, and stays until taken off again.

## 1.51

- The preferred defaults, those a new character starts with, are the author's settings as they are now: names 30 px at most and 10 at least, the sub-target's at 125%; health bars, while off, 120 × 7 px; statuses at 100%, 2 px right and 5 up, with 9, 14, 15 and 128–131 no longer ticked; Other Players and Other Pets shown, Always Show Target off; players' Normal and Alliance Colour Overrides on, pale blue and amber. A character's saved settings still come first.
- `name_defaults.lua` can give part of a table of named keys, as it does `nameColours`: the rest keeps the addon's own defaults. A list, or a setting's `T{ value }`, still takes their place whole.

## 1.50

- The monster tables and notorious monsters' placeholders are winxi's now (`libs/winxi/data`, read through `winxi.mobs`), where any addon can use them; the addon's own `data` and `placeholders` folders are gone. Name needs winxi 27.
- Both are made again from the Phoenix server's live branch as it is on GitHub (commit 9a4494d, 18 October): 27 monsters' level ranges in 14 areas are new, and 8 notorious monsters have more placeholders. Sea Horror on the ferries has none now, the ferries choosing their deck's monsters another way.
- Placeholders are read from the server's lottery slots in each area's data, where the server now keeps them, as well as from the scripts that still list theirs.

## 1.49

- Player Colour Overrides have **Looking For Party**: a player whose icons show they are seeking a party, with or without the star. After Dead, before Party and Alliance. The game has no colour of its own for it, so with it off the name keeps the colour its other state gives it.

## 1.48

- `[level]` takes **exact**: `[level: exact]` writes the monster's level only once a check has told it, and nothing before then or for one impossible to gauge, where plain `[level]` writes the database's range. Text around it, such as `Lv `, stays.

## 1.47

- Colour Overrides follow the states the game colours names by. Players: Normal, **Party**, **Alliance** and Dead. Enemies: Unclaimed, Claimed: You / Party / Alliance, Claimed: Others, **Call For Help** and Dead. NPCs: Normal and **Dead**. In Combat and Targeted are gone, and saved overrides for them are dropped.
- A state left off keeps the game's colour for it, where it fell to another override before: a monster called for help on is not coloured as Unclaimed, nor an alliance member as Normal.
- Call For Help is read from the entity update packet (0x0E): its flags have 0x20 while the call stands.

## 1.46

- Statuses' list leaves out the game's stand-ins, whose names are wholly in brackets — (None), (N/A) and the five (Imagery) — and the numbers the server has no status for (24–27, 224–226, 372–374, 514, 520, 521, and everything past 635). They were at the top of the list, and nothing is ever under them.

## 1.45

- The mob letter is smaller: its badge is about 68% of the name's height, where it was 78%, still sitting on the name's baseline. The plain letter drawn while the badges are not ready shrinks with it.

## 1.44

- Health Bars and Statuses each have **Entity Types**: which kinds of name have a bar, or a row of statuses — Yourself, Party Members, Alliance Members, Other Players, My Pet, Other Pets, NPCs and Monsters, all ticked to begin with. Status Preview keeps to them too.

## 1.43

- The presets are Default, Minimal, **Robust** and **Immersive**. Robust has everything: enemy aggro, level, spawn letters and distance, health bars at all times, status icons and check details. Immersive is near the game's own: names with player icons, health bars only in combat, and no levels, letters, status icons or check details. Hunter and Retail-Like are gone.
- Statuses → Display has **X Offset** and **Y Offset**, in screen pixels from -200 to 200, moving the row from where Position and Alignment put it.
- Statuses' Timers is gone, with the time written under the icons; a saved Timers setting is dropped.

## 1.42

- The Default preset's enemy format is `[aggro] [name] [letters]`: no level range, and the spawn letter at the end. Reset Format and a new character's settings give the same; saved formats are kept.

## 1.41

- A **General** tab, first. **Preset** gives the settings a premade look, Default, Minimal, Hunter or Retail-Like: the formats, the check line, health bars, status icons and check details, leaving font, sizes, colours, visibility and the chosen statuses; it says Custom when they are none of them. **Custom Nameplates** (on) is Name drawing the names: off, it lets them go at once and the game draws its own as namehook sizes them, Visibility still applying. **Health Bars** and **Status Icons** are there too. Diagnostics take Custom Nameplates off as chosen, with no log.

## 1.40

- Statuses → Display has **Icons**: Winxi Theme, to begin with, follows Custom Icons in `/wxi` as before; Game Icons and Custom Icons draw the game's or the custom set's whatever the theme has. The set is still the one chosen in `/wxi`.

## 1.39

- Health Bars is a tab of its own, second, with Enabled (the Health Bars switch that was under General Name Appearance), Combat Only and Health Bar Width and Height. The tabs are Names, Health Bars, Statuses and Visibility, and NM Tracking after `/name dev`.

## 1.38

- NM Tracking is a tab only after `/name dev`, for the session; `/name dev` again hides it. Tracking a monster chosen before goes on as it was.
- The Experimental Builder is gone. Enemy and check formats it saved are kept and drawn as before; Restore Original Check Line, under Enemy Names → Check Details, still takes a saved check format away.

## 1.37

- A target's name no longer pulses. The game takes the targeted name's colour toward white or dark and dips its opacity; the name, its outline and its spawn letters now keep the colour the pulse starts from at full opacity, as the icons already did. A change of colour that is no pulse, such as a monster turning red as it is claimed, shows at once.

## 1.36

- The health bar scales with its name. Health Bar Width and Height are the bar's size under a name at its largest, and the bar shrinks with the name as it goes further away, and grows with a hunted or sub-targeted one, where it had stayed one size at every distance.

## 1.35

- Health bars now use one shared enable toggle and width/height under **General Name Appearance**, for every entity type. One-time migration enables them if any old category enabled bars, taking dimensions from the first enabled Enemy → Player → NPC (Enemy if all were off). Old per-type tables remain archived, not active.
- Added **Combat Only** (off by default): each entity must have valid live identity/HP data, HP above zero and Engaged status 1. Targeting/claiming alone is not combat; unknown status hides bars, and the same filter applies to all types.
- Added optional per-category/state RGB overrides, applying jointly to name text, spawn letters and HP fill, including explicit name/letter token tints while enabled. Players: Normal/Combat/Targeted/Dead; enemies: Unclaimed/You-Party-Alliance Claim/Other Claim/Targeted/Dead; NPCs: Normal/Targeted. All default off. Dead takes precedence over target/live states; disabled live states fall back to underlying state/game colours. Claim classification uses active party/alliance server IDs, without guessing missing ownership data. Opacity, fading, independent icons and builder Apply ownership are unchanged.

- Added a roughly 0.2-second whole-nameplate fade once a monster is no longer rendered or its entity is removed, without timing out visible corpses. Preserves the disappearance deadline through late name calls/drawing gaps and lost entity data; respawn clears it, and a different entity reusing the index suppresses the stale label immediately.
- Restored spawn letters inheriting the displayed name colour and text opacity, including an explicitly coloured `[name]` before or after the letter. Explicit letter colours still override ordinary inheritance unless a state colour override is enabled. Plain fallback letters now share the prepared badge's name-font baseline to avoid a vertical jump when the atlas becomes ready; saved token ordering/spacing remain unchanged.

- Dead monsters now turn grey immediately instead of retaining their last live claim colour. Adopt the client's corpse grey when available, ignore subsequent stale red/white samples, and preserve the actual corpse fade. Default corpse grey overrides live `[name]` token colours unless a Dead state colour is enabled and resets on respawn, server-ID reuse or a break in drawing.
- Separated target text pulsing from icon opacity. Name glyphs follow the client's current RGB/alpha, with glyph alpha also fading their outlines; icons, overlays and mastery stars retain steady target opacity with their explicit/default icon colours. Spawn letters follow the name text instead. Distance and corpse fading still apply; the opacity hold resets when targeting ends, on respawn/reuse, or after a drawing gap.

- Removed Preview Health Bar from all three entity sections and retired session preview state. Health bars now always use validated live HP; shared dimensions are disabled while Health Bars is off.
- Removed the three Tokens & Examples dropdowns. Each format editor's (?) now lists its tokens/options and a complete example format with sample output, including Player Format's name/status-icon/distance tokens.

- Maximum/Minimum Name Size are back in **General Name Appearance**, shared by all entity types. Removed category and enemy-builder size overrides; the builder preview follows General immediately, and Apply leaves shared sizes untouched. Existing General values remain authoritative, with health-bar controls shared across every type.

- Fixed the composite seeking-party status icon drawing a full-size star over its base. Exported font-shape overlay geometry now preserves the game's half-size badge and small upper-left offset instead of drawing the next icon byte at full size. Ordinary seeking-party status has no badge; this is separate from the three job-mastery stars. Existing status visibility and mastery preferences are unchanged.

- Extended the enemy builder with a current-zone mobdb preview selector, including per-index variants, checked/targeted/distant-size toggles and a distance control. Preview /check results are explicitly simulated; source database entries and saved settings are never modified.
- Added readable mobdb values (`display=names` or `both`): resource-backed item/spell names with ID fallbacks, job abbreviations, verified immunity-mask labels (unknown bits retained) and readable respawn times. Resource names are cached with zone resets. Existing formats remain raw; newly added builder mobdb blocks use names.
- Added per-block AND conditions (`when=target+checked+nm+relevant`) and distance limits (`within=20`) for both rows, including literal labels. Conditions update dynamically in native rendering and preview, with hidden spacing suppressed. Relevant hides false/empty/zero data and neutral modifiers. Ordinary text stays unchanged; conditional Text blocks use generated, encoded text tokens. Expanded format-editor buffers to preserve long generated layouts.

- Added an **Experimental Builder** tab for enemy nameplates, ordered **Example → Builder → Blocks**. Both the name and check-information rows support draggable, reorderable blocks with colours, spacing and a selected-block inspector. All bundled mobdb fields, including drop/steal/despoil/spell IDs, immunity masks, detection, jobs, respawn and individual damage modifiers, are available as check items. Applied check formats use the normal /check duration/fade; an empty `checkFormat` preserves the original renderer. Health bars remain exclusively in regular settings and are never overwritten by builder Apply. Drafts are isolated until explicit Apply, with Reload/conflict protection. This builds two ordered lines, not arbitrary free-position rendering.

- Enemy formats now directly control level, aggro and letter visibility. Removed Show Level / Range, Show Aggro Icons, Mob Letters and Double Letters controls. `[letters: type=double]` continues AA, AB, etc. after Z; `[letters]` / `type=single` repeats A–Z. `[letter]` remains an alias, and single/double tokens can coexist. Old automatic/double-letter preferences migrate once into explicit tokens.

- Player icons are now an inline `[icons]` format token instead of a Show Icons checkbox. The default player format is `[icons: space=4][name]`; move or omit the token to position/hide icons. Existing icon visibility, size and spacing migrate into the player format once.
- Added per-token `space=` and `color=` options, icon `size=`/`gap=` options, and distance `decimals=`. For example: `[icons: size=90, gap=2, space=4][name] ([distance: decimals=2, color=yellow]y)`. Old colour shorthand remains supported; invalid options remain literal and numeric values are bounded.

- The Names tab now groups Font through Outline under General Name Appearance, followed by Player Names, Enemy Names and NPC Names. Each category exposes its own format editor, reset button and token examples. Player icons and enemy check options live in their matching categories; shared health-bar controls remain separate.
- Player formats now use saved character settings in production rather than a fixed baseline. Added a separately saved NPC format, defaulting to `[name]`; existing player/enemy format strings remain intact.

- Reorganized menus into Appearance, Visibility, Statuses and NM Tracking without changing saved settings. Appearance separates Text, Player Icons, Health Bars, Monster Names and Check Details; Diagnostics is a collapsed section there instead of part of visibility.
- Standardized labels and px/% units. Health-bar dimensions stay visible but disabled until shared Health Bars is on. Check Details uses an Icons & Text / Text Only dropdown backed by the existing setting.
- Moved monster formatting into collapsed Advanced Formatting with Reset Format and token examples. Long caveats/examples use expandable help; Statuses and NM Tracking have focused Display/Selected Statuses and Placeholder Options sections.

- Added saved Health Bar Width and Height controls under Name Appearance, defaulting to 60 × 6 screen pixels. Bars now use that fixed size rather than following name width/font height.

- Health-bar fill now matches the name's displayed colour rather than always being green.


- Added an opt-in Health Bar toggle in Names → Name Appearance. Damaged mob and player nameplates show a basic HP bar below check details, with below-name statuses moved beneath it. Full-health nameplates stay unchanged.


## 1.34

- Subtarget Scale, under Name Appearance: the name under the sub-target cursor (`<st>`, `<stpc>` and the like) can be drawn from 50% to 200% of the size of the others while you choose. 100% to begin with, as before.
- The name being chosen as a sub target keeps its own size against the game's: the game shrinks it and enlarges it to full size as a choice begins and ends, and these are no longer shown, at any Subtarget Scale. Only a walk's change of distance and Subtarget Scale change its size then.

## 1.33

- The names' letters are drawn from imgui's font texture as the namehook plugin reads it, and Name no longer asks imgui for it. Its id is 64 bits and a Lua integer in this game 32: once the texture was above 2 GB, as it can be after a while on Windows, Ashita could not hand it to Name at all, and the names were the game's for the rest of the session. Needs namehook 1.25, which comes with it, and winxi 4.
- Letters for monsters of the same name cut their badges from the font's texture the plugin drew from, which it holds while it draws; until it has drawn, the letters are plain. Never anything that is not a texture's address is given to Direct3D to read.
- Diagnostics say whether imgui has the font texture ready and what it says of it, and the log the texture the plugin drew from; the history notes each time imgui makes the texture again.

## 1.32 — first release

- Shows and hides the names over characters' heads by what they are (self, party, alliance, other players, pets, NPCs, monsters), through the namehook plugin, which comes with it.
- Draws the names in winxi's style: font, size near and far, outline, player icons, and monsters' level and aggro signs, written by a format of your own.
- What a check shows under a checked monster's name, and the statuses over a name.
- Experimental: a tracked notorious monster, and letters for monsters of the same name.
