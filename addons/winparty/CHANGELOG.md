# Changelog

## 0.14.2

- The Organize samples are in their nameplates' colours: each made-up enemy in the Enemy List and each made-up target has a state (unclaimed, claimed by your party, claimed by others) and its name is written as a real one in that state is, winplates' Colour Overrides included while winplates is loaded. The sample targets were in the theme's text colour before. Not yet tried in game.

## 0.14.1

- The Enemy List no longer marks the enemy you have targeted: no cursor before its name, and its name keeps its nameplate's colour in place of the target's. The aggro mark and the letter are where they were. The Organize samples have no targeted enemy. Not yet tried in game.

## 0.14.0

- Names are in the colour of their nameplates, by the same rules, in the target, sub-target and target of target windows and in the Enemy List. While winplates is loaded and drawing the names, its **Colour Overrides** come first, chosen as winplates chooses them (dead, then Notorious Monster and Placeholder, then Call For Help, then the claim; Looking For Party, Party, Alliance or Normal for players; Normal or Dead for NPCs), and then a colour its name format gives `[name]`; a state with no override keeps the game default colour, as before. winplates writes its choices to `config\addons\winxi\namecolours.lua`, and winparty reads them again whenever they change. Without winplates loaded, none are used.
- The target windows always colour the name. **Game Name Colors** (Target tab) is gone; a saved value is kept in the settings and ignored.
- Requires winxi 111. Not yet tried in game.

## 0.13.0

- The Enemy List's names are in the colour each has over the monster's head, as the target windows' **Game Name Colors** writes it (the game's where it gives one, help called for, the claim's), with no setting: before, only the claim was looked at.
- Each enemy's **spawn letter** is always shown after its name, in a small box of the name's colour, the same letter the target window and the nameplates show. The name is cut short to keep the letter in view. Who the enemy last acted on comes after the letter (`Goblin [B] > Tester`), cut short or left out where the row has too little room, as on One-Line Rows with long names. The Organize samples have letters A to E. Not yet tried in game.

## 0.12.0

- **Bar Height** (Enemies tab, **Size**, 100% by default, 25 to 150): how tall the Enemy List's HP bars are, on top of Enemy List Scale. **Name Size** (100%, 50 to 150): how big the enemies' names, percentages and distances are written, on top of the Style tab's sizes. Each line is only as tall as its bar and words need, so a smaller bar or smaller words make a shorter list: two-line rows are 38.4 high at 100/100 (at Frame Scale 100, as before), 31.2 with the bar at 25, 24 with the words at 50, 16.8 with both at their least; one-line rows are 21.6, and 10.8 with the words at 50 (on one line a shorter bar alone leaves the row as tall as the name). The list keeps its width. Debuff icons shrink to fit a shorter row, Click To Target follows the rows, and the party, alliance, pet and target windows are unchanged. At 100/100 the list is drawn exactly as before.
- **Show Aggro** (Enemies tab, **Lines**, on by default): a mark before each enemy's name for who it last acted on, after FFXIV's enemy list: a red square for you, a yellow triangle for someone in your party or alliance or one of their pets (yours too), a green circle for anyone else or when it has not acted yet. Each shape is filled over a dark edge so it reads over the game, sized from the name. The server sends no enmity and no monster's battle target, so this goes by the enemy's last action seen (the target its last action packet named first): it changes at the monster's next swing or spell, not when it turns. The cursor on the enemy you target stays before the mark. While organizing, the sample enemies show all three marks. Not yet tried in game.

## 0.11.1

- While organizing, a party list whose places are all taken by real members, none of them casting, shows the sample cast (Cure IV) on its last member in the area, so Cast Bar Place can be seen with a full party. Before, the sample was only on a made-up fifth member. Not yet tried in game.

## 0.10.1

- While you organize, the game's party and target frames stay hidden where winparty draws in their place through uihook: they were given back for as long as Organize was on, and showed beside the sample windows. Not yet tried in game.

## 0.11.0

- **Cast Bar Place** (Party tab, **Casting**, under Show Cast Bars): where a party or alliance member's cast is drawn, so their HP can stay readable. **On HP Bar** (the default, as before): the HP bar fills with the cast and the time left is where their HP was. **On MP Bar**: the MP bar fills with the cast, in the cast colour, and the time left is where their MP was; the HP bar, value and colours stay as they are. A member with no MP has the cast on their grey bar, with the time; with Show MP Values off no time is written; rows with no MP bar (One-Line Party Rows, One-Line Alliance Rows, pets without MP) have it on the HP bar instead. **Line Under HP Bar**: a thin line (about 3 pixels at Frame Scale 100, 2 at least) along the bottom of the HP bar's inside fills with the cast over a dark track; the bar and the value stay as they are and no time is written; on every kind of row. **Beside The Window**: a small bar of its own outside the window, level with the member's HP bar, drawn with the bar texture, caps and frame of the others (about two thirds as long as the HP bar and a little taller), the spell's name from its left and the time at its right, outlined; the member's row is left as it is, their name included. Automatic Positioning reserves no room for it, as for the status icons.
- **Cast Bar Side** (Casting, for Beside The Window): **Left**, **Right**, or **Opposite Status Icons** (the default): the side the status icons are not on as Status Growth resolves it, Most Available Space included, or the right where there are none (Show Statuses off, the alliance's other two parties). Where the screen has no room for the bar on that side, it goes on the other. On the icons' side the bar sits next to the window and that member's icons start beyond it while they cast.
- **Show Spell Name** (Casting, on by default): the spell's name in place of the member's while they cast, as before. Off, their name stays. Greyed for Beside The Window, which always keeps the member's name.
- The Enemy List and the target windows keep their casts on the HP bar whatever is chosen. While you organize, the sample member's Cure IV is drawn where Cast Bar Place says. Not yet tried in game.

## 0.10.1

- **Party Growth** (Party tab, **Positioning**): which way your own party's list grows as members join and leave. **Up** (the default, as before) keeps its bottom edge where it is; **Down** keeps its top edge, so the list grows downwards and the pets under it move with its bottom. Changing it leaves the list where it is on screen at that moment. It is greyed with Automatic Positioning on, which always grows the list up from the bottom right; a window drawn by uihook is not changed either. Not yet tried in game.

## 0.10.0

- **One-Line Party Rows** (Party tab, new **Rows** section, off by default): each member of your party on one line, about 30% shorter: the name in a column of its own, the HP bar, and the HP, MP and TP values each in a column of its own to the right of the bar, right-aligned so they line up down the list. There is no MP bar. The HP value keeps its colours as HP falls, TP from 1000 its TP Ready Color and flash, and a member with no MP has an empty MP column; with **Show MP Values** or **Show TP Values** off that column is left out and the window is narrower. The HP, MP and TP Value Offsets move them from their columns. Casts (the spell's name in place of the member's, the bar filling, the time left in the HP column), the leader and level sync circles (the level sync circle at the end of the name column), the cursors, members in another area (their name, then the area's), distance dimming, tooltips, Low HP Warning and the status icons all work as before; the icons fit the row, and with **Status Rows** at 2 the row grows to hold two rows of them. The pets under the party follow it, so the window keeps one width, and Automatic Positioning reserves rows of the new height. The window is wider than with two lines.
- **One-Line Alliance Rows** (Party tab, **Rows**, off by default): each member of the alliance's other two parties on one line, the name and the HP bar alone, with no MP bar and no values, so those lists are about half as tall. A cast puts the spell's name in place of the member's and fills the bar, as before; leader and level sync circles, cursors, members in another area, distance dimming and **Alliance Scale** are kept. Automatic Positioning reserves the shorter lists. Your own party is not changed by it.
- **One-Line Rows** (Enemies tab, **Lines**, off by default): each enemy on one line, about half as tall: the name (with `> who it is on`) in a column, the HP bar, then its percentage level with the bar, and with **Show Distance** the distance after it. A cast's name, progress and time take the line over as before; the debuff icons fit the shorter row; Click To Target, Max Enemies, Enemy List Scale and the Organize sample follow it.
- **Debuff Side** (Enemies tab, **Lines**, under Show Debuffs): which side of the Enemy List its debuff icons grow out from: **Same As Party** (the default, following Status Growth as before), **Left**, **Right** or **Most Available Space**. The target windows and the party keep Status Growth. Not yet tried in game.

## 0.9.0

- **Enemy List** (the new Enemies tab, on by default): the monsters fighting you or your party, in a window like the party list's, one line each drawn as a target's line is (Frame Scale, fonts, bar art and all): the name in the claim's colour, the HP bar with its percentage under it, the cursor before the one you have targeted. A monster joins when it is claimed by you, your party or alliance, when it acts on one of you or your pets, or when one of you or your pets acts on it; it leaves when it dies, when it is out of sight for a moment, when you change area, or after five seconds unclaimed and not fighting. Only monsters: not players, NPCs or players' pets; at most 32 are followed. It is a guess from what the game shows, not the server's threat list, which is never sent. Lines keep the order they joined in, new ones at the bottom. **Show Enemy Target** (on) writes who it last acted on after its name (`Goblin > Tester`); **Show Enemy Casts** (on) has its cast take the line over, as a member's does; **Show Debuffs** (on) shows the debuffs seen landing on it as icons beside the line, as a target's are; **Show Distance** (off) writes how far away it is. **Click To Target** (on, never under Lock Windows) targets the enemy clicked. **Max Enemies** (8, 1 to 16), **Enemy List Scale**, **Enemy List Position** (at first at the right, a third of the way down). It fades as Enemy List under Fading, follows the hiding rules, and shows five made-up enemies while organizing. With it on and Show Debuffs on, what lands on enemies is tracked whatever the target windows show. Not yet tried in game.

## 0.8.0

- **Cast bar** (the Player tab's new **Cast Bar** section, on by default): a bar for your own casts, never anyone else's, drawn as the Player panel is, with no window round it. One bar in the party's cast colour fills as the cast goes, the spell's name under its left end and the time left under its right, every word with the theme's dark edge and the widgets' shade behind. The server never says how long a cast will take, so it is measured: the first cast of a spell is timed by its base time, marked `~`, and each later one by how long the last one took, written plain (`1.8s`). Learned spell times are kept with each character's settings, written only when one moves by 0.05 s or more. Items (a potion's cast time, `~`, where it has one) and ranged attacks (counted up, `+1.2s`, the first time) are measured for the session. An interruption, paralysis included, shows **Interrupted** in red for a moment and teaches nothing; a completed cast holds the full bar a quarter second, then fades out. A change of area drops a cast in progress, and a cast whose finish never comes is dropped ten seconds after its time; neither is learned from. It shows only while there is a cast, with a sample while organizing, and works with the Player panel off. It never fades with idling. Settings: **Show Cast Bar**, **Show Items**, **Show Ranged Attacks**, **Show Cast Time** (all on), **Cast Bar Width** (320 px), **Cast Bar Height** (8 px) and **Cast Bar Position**; at first it sits in the middle just above the Player panel. **Player Scale** sizes it too. The party's Show Cast Bars is unchanged. Not yet tried in game.

## 0.7.1

- The Player panel is a winxi widget: the widgets' soft dark shade is drawn behind it, close round the job and the bars, as dark and fading as far as wxi's **Widgets** tab says (the shared theme's, whatever theme winparty follows), and fading with the panel. Requires winxi 92.
- Ways to make the Player panel smaller, on the Player tab, now in **Job** and **Bars** sections: **Job Layout** (In A Row, or Stacked: the support job under the job, no slash, both made smaller where they would not fit beside the bars), **Show Support Job** and **Show Job Levels** (both on), **Show Bar Labels** (on), **Number Position** (Under The Bar, or On The Bar: the numbers and labels inside the bars, which grow as tall as the numbers need, and the panel only as tall as the bars and the job) and **Bar Spacing** (12 px). The room kept for the job follows them. The look as it was is the default. Not yet tried in game.

## 0.7.0

- **Player panel** (the new Player tab, on by default): your own job and level, then your HP, MP and TP as three bars side by side, after FFXIV's parameter bar. Under each bar a small label at its left and the number, larger, at its right, over the bar's lower edge; the job to the left of the HP bar, the support job smaller after it (`PUP75/WAR37`). There is no window round it: the bars are drawn as the party's are (Bar Texture, bookends, frame, glow, Bar Shadows and colours) and every word has the theme's dark edge, at least a pixel. The HP number takes the party's colours as HP falls; the TP bar fills to 3000 and from 1000 is in the TP Ready Color, its number flashing as the party's. Where the game's most HP or MP does not give the server's percentage (an old figure after a level, a level sync or gear), the bars are measured by the percentage. It hides while zoning, with no job, and by the Visibility rules, fades as Player under Fading, and shows sample data while organizing. Settings: **Show Player Panel**, **Hide When In A Party**, **Show Job And Level**, **Show MP Bar** (Only With MP, or Always), **Bar Width**, **Bar Height**, **Player Scale** and **Player Panel Position**; at first it sits low in the middle of the screen. Not yet tried in game.

## 0.6.5

- **Organize** has moved to wxi: `/wxi`, the **Organize** tab (or `/wxi organize`) switches it on for every winxi addon at once, with **Alignment Grid** beside it. winparty's settings window no longer has the Organize button, and closing it no longer ends Organize; closing wxi's window does. While organizing, the windows show even where the hiding rules would hide them, and each label carries the addon's name ("winparty: Party"). Links, labels, Unlink and the sample data work as before. Requires winxi 91. Not yet tried in game.

## 0.6.4

- The cursor before a selected member's name follows the theme's **Cursor Palette** (`/wxi`'s Cursor tab, winxi 89) on your target, and plays the pictures' longer loop of 24 frames. A sub-target's or the party cursor's is drawn from the plain picture, so **Subtarget Color** looks as chosen. Ink Brush is gone; a theme kept with it gives the game's cursor. Requires winxi 89. Not yet tried in game.

## 0.6.3

- A cursor picture is drawn from the size of it nearest the size it is drawn at (winxi 88 has each at four), where it was always the largest, shrunk three or four times and rough at the edges. Requires winxi 88. Not yet tried in game.

## 0.6.2

- **Cursor Size** (`/wxi`'s Cursor tab, winxi 87) is followed: the cursor before a selected member's name is that share of its size, grown about the middle of its right end, so it stays by the name. Requires winxi 87. Not yet tried in game.

## 0.6.1

- **Cursor Style** (`/wxi`'s Cursor tab, winxi 86) is followed before a selected member's name. Game Default draws the game's cursor, as before. Fang, Cascade, Lance, Crystal and Ink Brush draw winxi's picture of that name in its place, at the same size and moving in the same steps, in **Cursor Color** on your target and **Subtarget Color** on a sub-target or a party-cursor selection; where the picture cannot be loaded the game's cursor is drawn. Corners draws no cursor but corners round the member's row, a light line over a dark one that slowly brightens and dims, in the same colours. With uihook loaded, winparty tells it the theme's cursor as it loads and whenever the theme changes, so the game's own menus and the arrows over your target match. Requires winxi 85. Not yet tried in game.

## 0.6.0

- `/winparty help` no longer lists `/winparty perf`, a developer's measure; the command still works.
- Your pet's MP bar is grey and full, with no MP figure, when it has no MP to have (a jug pet, a wyvern), as a party member's is. The game gives such a pet 0%: one not seen with any MP since it was called counts as having none. An automaton or an avatar keeps its bar however low it runs.
- The status settings are in three groups of the Style tab: **Status Display** (Show Statuses and the icons' layout), **Status Durations** (Show Durations and the times' size, font, colours and Low Time Warning) and **Removable Marks**, then Status Filtering. The settings say times rather than durations, the marks are marks, and Show Statuses names the pets.
- **Low Time Warning** (Style → Status Durations, 10 seconds by default, 0 for none): an icon with that little time left fades out and in, smoothly; its time keeps its colour. **Removable Marks** (off by default): a small dot in a dark border, inside the top right corner of each status a spell can take off, as the server flags it, **Curable Mark Color** (light blue) on a friend's debuffs Erase, a -na spell or a waltz removes and **Dispellable Mark Color** (amber) on a monster's buffs Dispel removes (a friend's buffs and a monster's debuffs unmarked; a target window knows a monster by its spawn flags). A status's tooltip shows its time left (estimated or not), the spell or monster's move that put it there and who cast it where that was seen, and what removes it, for party members as well as targets and pets. While arranging, the third sample time is low. **Only What You Can Remove** (under Removable Marks, off): only what a spell the player has learned and can cast now takes off, by the main job's level or the support job's while not restricted, so a level sync is followed (winxi.cleanse; abilities not yet, blue magic when learned). Petrification, Doom and Curse II, which only Stona or Cursna take off, are marked curable as well. The tooltip names the spells that take a status off, and says when the player can cast one. Requires winxi 78.
- **Show Durations** (Style → Status Durations, off by default): the time left under each status icon beside the party and the target windows, in the value font, outlined as the rest. Your own are exact, read from the game. Your party's and a target's are estimates in **Estimate Color** (yellow by default): a status seen to land lasts its spell's or monster move's usual time on the server, one seen to appear on a member its status's usual time from then, and `-` is written where neither is known or the estimate has run out while the status is still on. Statuses you cast are written in **Your Color** (green by default) until someone else's is seen to land over them, so you can see when yours is replaced. **Duration Text Size** (30–100% of the icons, 45 by default) and **Duration Font** (the Value Font's, ubuntu-bi, by default). The party, alliance and target windows stay the same size: each icon and its time share the room the icon had, so the icons are smaller while durations are shown. While organizing, the sample members show sample times. What lands is counted while durations are shown, whether or not a target window shows debuffs. The party is watched every frame, so what lands on them while the windows are hidden or faded is timed from when it does, and what was seen to land, and whose it was, is kept through a change of area. The estimates are winxi's `winxi.statustimes`. Requires winxi 76.
- **Pet statuses**: with Show Statuses on, each pet row has the statuses seen to land on the pet beside it, as the party's are, and with Show Durations on an estimated time under each, yours in Your Color. The game keeps none for a pet, so they are what winxi.debuffs saw in the battle messages; a monster's debuff wearing off a pet is told to nobody, so it stays until its usual time runs out. Made-up pets show sample statuses while the windows are arranged. What lands is followed while a pet is listed with statuses shown.

## 0.5.1

- **Debuff List** (Target → Debuff List, off to begin with): a box of its own listing every debuff seen to land on your target, with the time each has left, the soonest to run out first, under the target's name; no box while nothing is on the target. A plain imgui box dragged by its body, held still by Lock Windows, placed by **Debuff List Position** (a drag sets it too); **Winxi Theme** (off to begin with) draws it as a window of the theme instead, moved, faded and organized as the target windows are. While organizing it lists the sample statuses. The debuffs are counted while the list is on, whether or not a target window shows them.

## 0.5.0

- Renamed winparty: the addon is `winparty` (`addons\winparty`, `/addon load winparty`), its settings window winparty Settings, and `/winparty` opens it as `/pt` and `/xif` still do. Each character's settings are brought over from `config\addons\party` the first time it logs in, as xiframes' once were; its messages say `[winparty]`. Remove the old `addons\party` folder.

## 0.4.0

- **Show Cast Bars** (Party → Casting, on to begin with): while a member of the party or the alliance casts a spell, their HP bar is a cast bar, filling as the cast goes, their name is the spell's, and the time left is where their HP was; the spell finishing, being interrupted, the member dying or the area changing gives them their HP bar back. The casts are winxi 67's `winxi.castbar`, which name's cast bars use. While organizing, a sample member casts. Requires winxi 67.
- Your own statuses show again. Since 0.3.5 they were read only when the game handed over a Lua table, and Ashita hands over its own array, so your row had none (winxi.partystatus).
- The settings are described rows (winxi 65): each setting's name, a plain sentence under it saying what it does, and its control at the right, on every tab; the tooltips and (?) marks are gone, each folded into its sentence. The tabs and sections are as they were (Behavior, Style, Party, Target, Pets, Visibility). Icon Corner and Debuff Style are dropdowns instead of radio buttons; an offset is two sliders, X and Y, a row each; the target's Show and Debuffs checkboxes are rows under Visible, the debuffs greyed while their window is off; a setting that means nothing while another is off (the status settings under Show Statuses, Icon Corner and Icon Offset under the notification icons, Bracket Color under Lock-On Brackets, Reserved Pet Rows under Automatic Positioning, uihook's Party, Target and Follow Default UI Behavior under Use uihook, a window placed by Automatic Positioning) is greyed rather than hidden. Enabled is Visible on the Party, Target and Pets tabs, Clickthrough is Lock Windows, and the units are in the values (Frame Scale, Near Range, Low HP Warning and the rest). Affected Windows is a sub-section of Fading. The window is fitted to its rows by winxi.window rather than held at 780 pixels. Requires winxi 65.

## 0.3.6

- Debuffs First orders by winxi's one list of harmful statuses (`winxi.statuses.Harmful`: what Erase or a waltz removes on the server, and the harms that cannot be cancelled), which sct and simplelog read too. Drain, Aspir and Haste Daze count now.
- A target's debuffs: Sleep, bind, paralysis, blindness, silence, poison, gravity and flash wear off when the server says so: their message is 204, which only Dia, Bio and Slow's 206 was listened for. Bind ends with a blow, weapon skill, spell or additional effect that does damage, as sleep does, unless you cast it: the server tells the caster when it breaks, and one hit in twenty does not.

## 0.3.5

- The player's and the party's buffs are read by winxi 64's `winxi.partystatus`, which name reads them through too, so the two show the same. The player's own are now the game's status icons (as buff and name show them) rather than its list of buffs, and none are read while changing areas. Requires winxi 64.

## 0.3.4

- The settings' tooltips reread for plain words: each says what its setting does, in a line or two. Far Range has one now. Priority Effects and Hidden Effects describe the picker, not a list of numbers; Near Range says what it dims; Automatic Positioning says where the windows go, not the pixel counts; the uihook section's say what the windows do in the game's place.

## 0.3.3

- uihook's party block is read as plugins/ABI.md promises (winxi 57's `winxi.abi`): the same Version and at least the size this knows, so a newer uihook that adds to the block is still read. Requires winxi 57.
- Native windows are refused while hideparty is loaded, which hides the very frames they replace: the windows are given back to the game and `/pt native status` says to unload hideparty. hideparty 1.3 says it is loaded through winxi 56's `winxi.presence`. Requires winxi 56.
- uihook alone: the retired partyhook plugin is no longer looked for.
- hideparty is no longer packaged with party.
- Requires winxi 55. Where namehook was unloaded and loaded again between two of its looks (party asks only while it has a target), what it had found in the old DLL was read: party's crash on 2026-10-26, an access violation in d3d_present. winxi 55's nameplates.Hook checks namehook's DLL is still the one its block was found in.

## 0.3.2

- A new **Visibility** tab, the last, holds the hiding rules (Hide Windows, formerly Behavior → Visibility)
  and Fading, moved out of Behavior. The settings are the same and are kept.
- Behavior's sections are Positioning, uihook (while it is loaded), then Mouse Interaction.
- **Advanced: Value Positioning** moves from Style to the Party tab: the HP, MP and TP Value Offsets, as they were.
  The Target tab has one of its own, **HP % Offset** and **Distance Offset**: a target's HP percentage and
  distance no longer go with the party's TP offset. Settings from before give them that offset once, so they
  stay where they were.
- **Game Name Colors** (Target tab → Names): the target's name in the game's colour for it, by claim, call for
  help, party and alliance, NPC and death. Off to begin with. With namehook loaded and the name on screen it is
  the game's own colour, read from the plugin and held steady through the target's pulse.
- Leader marks: the party leader's dot is yellow and the alliance leader's white (it was red). The **level sync
  designee** has a red dot at the right end of their line, as high as the party leader's (the upper of an alliance leader's two), (the party's flag 0x100, as the server sends it).
- **Monster Letters** (Target tab → Names, on to begin with): a monster's spawn letter after its name in a
  small box in the name's colour, the same letter name writes over it. Needs winxi 52, which now holds name's
  letters and its reading of the game's lists of names.
- **Lock-On Brackets** (Target tab → Lock-On, on to begin with): while you are locked on to your target, a
  [ and a ] stand outside the left and right of its window, enclosing the frame without touching it, in the **Bracket Color** (white to begin with),
  edged with the theme's Text Outline. The sample target shows them while the settings are open.
- **Fishing**: while a fish is on the line, uihook lets through what the game's party list draws outside the
  list, as the game draws the fish's stamina gauge with it (in the middle of the screen): the gauge shows, the
  rest of the game's list stays hidden and Party's windows stay. Needs uihook 1.65; with an older one the game's
  whole party list is given back for the fight and Party's party windows step aside.
- **TP Ready Color** (Style → Warnings): the colour TP of 1000 or more is written in, blue to begin with.
  Flash TP When Ready pulses it toward a lighter shade of the chosen colour.
- The value offsets reach further: 140 either way across, enough to put a figure anywhere along a frame from
  either end, and 40 up or down, past a line's top and bottom (40 both ways before).
- Behavior → uihook: Hook Into uihook is **Use uihook**, no longer marked experimental. The title is followed in
  green by the plugin found and its version, e.g. [uihook 1.60 found]. The explanations of Use uihook, Party,
  Target and Follow Default UI Behavior are in a (?) after each, not the control's own tooltip. The native
  rendering status line under them is gone; `/pt native status` still gives it, no longer called experimental.
- **Shift+drag** moves a window while Clickthrough is off: Shift held as it is clicked, the drag kept until the
  mouse is let go. Without Shift the windows no longer move when clicked. Not with Clickthrough on, nor for a
  window placed by Automatic Positioning or uihook or linked to another; organizing drags as before.
- Tooltips show with **Clickthrough** on: it lets clicks and drags through to the game, no longer hovering. Hover
  Details is no longer greyed with Clickthrough on, and a target's debuff letters are hovered by their place, as
  the icons and names already were.
- Hover Details is **Show Tooltips**, and is the one setting for every tooltip on the windows: the members' (full
  name, job and pet owner) and the buffs' and debuffs'. Off, as it begins, there are none; before, a member's job
  and the status icons had tooltips without it.

## 0.3.1

- A window placed by Automatic Positioning cannot be dragged, as the README says: it was, and imgui laid it
  out where the drag took it while it was drawn back in its place, so its background seemed to slide under it.
- Titles no longer stretch across the whole screen (winxi 51, below).

## 0.3

- Six smooth bar textures (winxisettings → Styles → Bar Texture), shaded from top to foot with nothing along the bar, so the fill looks the same at any HP: Enamel, Enamel (Lit Rim), Enamel (Gradient), Glass Tube, Glass Tube (Deep) and Glass Enamel.
- Fill End Glow (%): a soft light at the end of each HP and MP fill, 35 to begin with; 0 for none.
- Custom Bar Backdrop and Bar Backdrop Color: the empty part of the bars in a colour of your own.
- Bar Frame (winxisettings → Styles): Capsule Outline and Capsule Outline (Silver), a thin rim in the Rounded bookends' colours in place of the texture's frame, so that the bar and its caps are one capsule being filled. Bar Texture keeps the texture's own. Bar Frame Opacity (%) makes either see-through, down to none at 0.
- Bookend Style adds Rounded and Rounded Silver, round ends after the game's own gauges that sit beyond the bar's ends.

- Show Statuses (Style → Status Display, on to begin with) turns the party's and alliance's buff and debuff icons on and off; off, the status settings are greyed and kept. A target's debuffs follow the Target tab as before.
- TP Ready Threshold is gone: TP is ready, and flashes with Flash TP When Ready, at 1000. A saved threshold is dropped.
- uihook is the last section of Behavior.

- Debuffs First puts every debuff before every buff, nearest the frame in the Status Growth direction. Defense Down, Evasion Down, Magic Defense/Accuracy/Attack Down, Max TP Down, Threnody, Nocturne, Magic Evasion Down, the Geo downs, dazes and others were counted as buffs; the debuffs are now those Erase or a waltz removes in Phoenix's status data, and the harmful ones that cannot be cancelled. A Priority Effect that is a buff no longer goes ahead of the debuffs; the priorities order each kind.

- Profiles are gone: the Profiles [Experimental] tab, its four presets and the named profiles. Profiles saved by earlier versions are dropped from the settings.

- Hover Details no longer list a member's statuses: the tooltip has their name, job and pet owner, and each status icon keeps its own tooltip. The +N badge of statuses that did not fit no longer has one. The uihook section of Behavior is shown only while uihook (or partyhook) is loaded.

- Behavior's Native HUD Replacement section is now **uihook**: it says whether uihook (or the older partyhook) is loaded, and **Hook Into uihook** turns the hooking on or off as a whole. While it is on, **Party** and **Target** choose which windows it draws in the game's place, with Follow Default UI Behavior beside them; pets are rows of the Party windows and go with them. Greyed while the plugin is not loaded, the choices kept. Settings that had Party or Target hooked begin with Hook Into uihook on; `/pt native on` turns it on.

- Sleep on an enemy, or on a player the target window shows, is taken off when they are hit, hurt by a spell, weapon skill, ability or additional effect, or cured, as the server wakes them then and tells only the one who put the sleep there. One with Poison, Dia, Bio, an elemental debuff or Requiem on them is woken by the server's next regen tick, so their sleep is given three seconds at most (winxi.debuffs).

- Short Zone Names (Style → Names, on to begin with): a member in another zone has the game's own short form of the zone's name where their bars would be, as Ashita's `zones.names_abbr` reads it from the game, or the whole name where there is none. Off, the whole name as before, cut short where it does not fit.

- The Kingdom bar texture is plainer: one dark line, one bright rail and one shade line, with nothing drawn inside the frame, over a flat dark back without the other styles' highlight. At the party frames' scale the earlier four alternating rails smeared into a second frame inside the empty part of the bar.

- Name Font and Value Font are winxi's own control (widgets.FontFile), Clickthrough too (widgets.Lock), and the settings' tooltips are winxi.tooltip's, so winxisettings' Tooltips tab applies. Outline Text is gone: the names' and values' dark edge is Winxi Theme's Text Outline, scaled with the frames, and its colour the theme's Outline Color. Needs winxi 25.

## 0.2 — first release

- Restore outer window shadows for native-rendered party/alliance and target windows. Capture the exterior shadow on the window's own draw list rather than leaking it onto ImGui's background list; preserve theme opacity/offset/blur, disabled shadows and ordinary/Organize rendering. Update Party and Winxi's shadow module only; no uihook/legacy partyhook DLL or ABI change. Offline geometry/routing checks pass; live appearance/layering still needs validation.

- Testing-build cleanup: hide cumulative native-hook counters/geometry diagnostics in settings and `/pt native status`, retaining concise mode/readiness/errors. Hide Use Default UI Positioning and its alliance-location controls, clear saved opt-ins and gate anchoring off at runtime. Preserve manual positions/corners/links and ordinary Automatic Positioning. Native replacement and the independent behavior option remain available. Addon-only change; ABI 3/DLL unchanged.

- Fix Solo/Party classification after everyone else leaves: the remaining leader is still in a one-member party, using the same native leader flag as the leadership badge. Keep the Party header and do not apply Hide When Solo until the player actually leaves/disbands. Preserve Alliance labeling/visibility and guard absent-player state. Add regression coverage for the party→one-member leader→true solo transition.

- Optimization check: keep existing 10 Hz roster/pet caches, zero-allocation layout/status/debuff paths and hidden/faded work skipping. Avoid unused manual-layout display queries, main-entity lookup with ToT disabled, all target-memory polling when all target windows are disabled, repeated idle hook shutdowns and unchanged mode-diagnostic formatting. Extend isolated allocation, target/subtarget semantics and hook cleanup tests; partyhook also fast-paths clipping and merges compatible texture runs. Offline measurements are not live FPS results.

- Add default-off **Use Default UI Positioning** and **Follow Default UI Behavior** under experimental native replacement. Requires the new **partyhook 0.3 / ABI 3** DLL alongside this addon. Independent stock rectangles anchor main party/target bottom-right and each alliance top-right without overwriting manual positions/corners/links or changing styling. Alliance 2/3 can each opt out for manual placement even with automatic layout enabled; unlink Alliance 3 from Alliance 2 in Organize to move all lists independently. Optional native behavior keeps native member order/solo visibility/lifecycle and skips addon idle/presence fades, while retaining loading/UI-hide/cutscene guards and leaving ordinary groups unchanged. Offline geometry/scaling, placement, independence and behavior tests pass; new options have not been live-tested.

- New independent target opt-in: `/pt native target on|off` (Behavior → Native HUD Replacement). Requires partyhook 0.2 / ABI 2 DLL update. Main/sub/target-of-target frames replay together at the stock target-box stage, preserving the client's own overhead main/subtarget arrows via two verified native call sites. No Lua cursor replacement. Hidden target frames renew empty submissions; party mode is unaffected by target mode changes. User reports target rendering/arrows, menu overlap, subtarget range colours, switching/despawns/doors, cutscenes, UI hiding and independent toggles working. Zoning and font/device-reset recovery remain untested.

- Native replacement: hiding Party for expanded chat, maps or other visibility rules renews empty replacements instead of releasing the hook and allowing stock lists to reappear. Disabling native mode/Party, unloading or organizing still restores stock lists.

- Experimental, default off: `partyhook` native party/alliance rendering (`/pt native on|off|status`, or Behavior). Captures existing styled windows in C++ and replays at the native window render boundary while retaining native logic. Separate plugin build/install; unload hideparty first. Target replacement has its own opt-in. Initial party/rearranging and chat-hiding feedback is positive; broader navigation, layering and reset validation remains pending. See the plugin README.

- Party, alliance, target and pet frames in winxi's windows, with bars and a layout after XivParty's compact one.
- Buffs and debuffs beside your party, with limits, rows, growth, Debuffs First, and effects to put first or hide.
- Frame Scale, Alliance Scale, name and value fonts and sizes, bar shadows, range dimming, a low-HP warning and the TP-ready flash.
- Automatic Positioning lays the frames out from the screen's edges.
- Experimental: Profiles, with four presets and up to 20 of your own.
- Comes with hideparty, to hide the game's own party frames: `/addon load hideparty`, then `/hideparty`.
