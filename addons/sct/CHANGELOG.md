# Changelog

## 0.18.1

- Fixed: coming into an area could send every item in your Inventory down the box. The items the server sends again on arrival are no longer taken as received, however long they take to come.

## 0.18

- Your automaton's skill ups show with your own: `Automaton Melee 0.3`, `Automaton Magic Level 120`. They follow Skill Ups, Skill Levels Only and Skill And Level Color. A pet with skills of its own has its lines the same way; another player's pet has none.

## 0.17

- Simpler: fewer options, less code.
- Every line is drawn one way, `[icon] + Name`, as Plain was. **Line Style** is taken out, with Title Italic, Slot And Caption, Theme Ribbon and Bar Capsule. A style you had chosen is drawn as Plain.
- The reward line (`360 EXP  120 LP  1,200 Gil`) is one colour, **Reward Color**, in place of Gil Color, Experience Color and Limit Point Color. It starts as the Experience Color you had.
- Skill ups and level ups share **Skill And Level Color**, in place of Skill Up Color and Level Up Color. It keeps the Skill Up Color you had.
- **Skill Levels Only**, under Skill Ups: a skill shows only as it reaches a new level (`Sword Level 120`), not as it rises in tenths. Off to start.
- When many lines are waiting, the box runs faster, up to three times its speed, and slows smoothly back as it catches up. The lines keep their spacing. Requires winxi 98.
- The settings are in tabs: **Settings** (General, Statuses, Items, Gains), **Look** (Box, Text, Colors, all open now), **Ignore Lists**, and Visibility.

## 0.16.1

- The settings window has no Winxi Theme tab. The theme is set in wxi, for every addon.

## 0.16

- A line is `[icon] + Name`: the icon first, then the sign, then the name, where it was `+ [icon] Name`. In Plain and Theme Ribbon; the other Line Styles had the icon first already.
- A burst of statuses is its icons, then the sign, and past eight icons how many more after it: `[icons] - 3 More`.

## 0.15

- A kill's experience, limit points and gil are one line, `360 EXP  120 LP  1,200 Gil`, where they were up to three. The words are shorter: `EXP` and `LP` in place of Experience Points and Limit Points. Another kill while the line has not begun to fade adds to it. Each part keeps its own switch, and in Plain its own colour.
- Three or more statuses of one kind gained or lost at once are one line of their icons, with no names: `- [icon][icon][icon]`. Up to eight icons show, and the rest are counted after them (`+3`). Lost, buffs gained and enfeebles gained are kept apart. Fewer than three are a line each, as before. `/sct testburst` sends a sample.
- An item you win from the treasure pool no longer shows a second time as it reaches your Inventory, when its pool line was shown.
- **Item Box** is on for a new install: items and gains scroll in a box of their own. A setting you had saved is kept.

## 0.14

- The settings window is shorter. What shows is in four sections open to start (General, Statuses, Items, Gains); Ignore Lists and how it looks (Box, Text, Colors) are closed until you click their titles.
- Every colour is in Colors, and a colour is listed only while what it colours is switched on.
- One **Test** in General sends sample statuses, items and gains, in place of Test Lines, Test Drop and Test Gains. `/sct test`, `/sct testdrop` and `/sct testgains` are as before.
- **Lost Opacity** alone says how faint a lost status's line is; at 100% it is as solid as the others. Fade Lost, if you had it off, becomes 100%.
- Taken out of the window: Position and Drop Position (drag the box, or use Organize), Show Outline (the edge always shows while a box is unlocked), Fade In and Line Spacing (kept as you had them).
- Renamed: Separate Popup is **Item Box**, Lock Drops **Lock Item Box**, Drop Color **Item Color**, and the Gains switches are **Gil**, **Experience**, **Limit Points**, **Skill Ups** and **Level Ups**.

## 0.13.2

- Nothing looks different. The scrolling box is winxi's now (`winxi.scroll`), shared with windamage's Scrolling List, and so is the way a name is written as a title (`winxi.statuses`). Requires winxi 97.

## 0.13.1

- Every name shown is written as a title. A status the game keeps in small letters (`weakness`, `level restriction`) shows as `Weakness`, `Level Restriction`, and an item's name is given the same capitals a key item's already was. Capitals already there stay (`KO`, `STR Boost`), and the small words inside a name (of, the, to) stay small.

## 0.13

- **Fade Lost** and **Lost Opacity** in the Lines section: the line of a status lost is drawn fainter than the others, its words, icon, edge and background alike, in every Line Style. Fade Lost is on to begin with and Lost Opacity is 70%; it goes from 10% to 100%. Items and gains are not changed.

## 0.12

- Theme Ribbon: the strip takes three quarters of the box's width, from the side the line sits, where it took all of it, so a long line runs on past where the strip fades.
- Theme Ribbon: the strip's background is a little more see-through, and each line begins with `+` or `-` in the kind's colour, before the icon.
- A moving line keeps to whole pixels, so its text, icon and background step together. The text stepped on its own before, a pixel out of time with the rest, which looked like it jumping.

## 0.11

- Organize, on wxi's Organize tab, shows the box with sample lines held still in it (Haste, Paralysis, Protect lost, gil and experience), and the item box with sample items when Separate Popup is on, each labelled, so they can be dragged into place whatever Visible and Lock Window say. The sample lines are never queued, so nothing of them stays once Organize is switched off. Requires winxi 91.

## 0.10

- **Line Style** in the Lines section, how each line is drawn. Requires winxi 42.
  - **Plain** (the default): `+ [icon] Name` in the kind's colour, as before.
  - **Title Italic**: `[icon] Name` in Winxi Theme's Title Font, in the kind's colour, with a small arrow after the name, up for a gain and down for a loss, in place of the sign. A lost status's icon is dimmed.
  - **Slot And Caption**: the icon in a slot like an inventory square; beside it the name in Winxi Theme's text colour, and under it a small caption in the kind's colour: Gained, Afflicted, Wore Off or Obtained.
  - **Theme Ribbon**: each line on a strip of Winxi Theme's background across the box, edged top and bottom in its border colour, solid on the side the line sits and fading out towards the other. The name in the text colour, the caption after it in the kind's colour.
  - **Bar Capsule**: the name on a short bar in Winxi Theme's Bar Texture, tinted the kind's colour (a lost status's darker), with the sign at the bar's end.
- Each style follows Align and fades out at the bottom as a whole; the taller ones (Slot And Caption, Theme Ribbon) space the lines by their own height. The item box uses the same style.
- **Key Item Color** in the Received Items section: key items are written in a colour of their own, blue by default, where they were in Drop Color.
- A key item's name is written as a title, as an item's is: `Letter to the Consuls`, where it was `letter to the consuls` as the game keeps it. The small words inside a name (of, the, to) stay small.
- A key item shows with a key beside its name, the game's picture of a coffer key, in place of the words `Key Item:` before it. In Slot And Caption and Theme Ribbon its caption is Key Item.
- Test Drop and `/sct testdrop` send a sample key item after the item.
- **Scroll Direction** in the Window section: Down (the default) is as before; Up starts each line at the bottom of the box and moves it up, fading near the top. **Fade In** (on to begin with): a line comes in over 0.15 seconds rather than at full strength. Both boxes follow them.
- The same item received again while its line is still waiting or has yet to begin fading is added to that line (`Fire Crystal x5`) rather than making another. Key items still get a line each.
- **Show Treasure Pool** and **Pool Color** in the Received Items section: an item entering the treasure pool shows as `Pool: Name` with its picture, in a dimmer gold. The pool sent again as you enter an area does not show. Nor does a drop while nobody of your party is in the area, which the server hands to you at once and shows as received. Test Drop and `/sct testdrop` send a sample pool item too.
- A **Gains** section: gil (from an enemy or a training regime), experience points, limit points, skill ups (`Sword 0.3`, `Sword Level 120`) and level ups (`Level 31`), each with its own switch (on to begin with) and colour, from the server's messages, your own only. They go where items go. Gil, experience, limit points and the same skill rising again are added to a line still moving, as items are. **Test Gains** and `/sct testgains` send a sample of each.
- An **Ignore Lists** section: statuses, and items and key items, named there never make a line. Type a name and press Add; each has a Remove button. `/sct ignore <name>` puts a name on the status list if a status has it, the item list if not (`status` or `item` before the name chooses); `/sct unignore <name>` takes it off. Capitals do not matter.
- Lighter on the game. Your statuses are read twenty times a second, not every frame. Your bags and key items are read once after a run of item packets (a bag being sorted, a zone's sync) has gone quiet for a tenth of a second, not once for each packet, so a received item shows that much later. A frame with nothing to show makes nothing new.

## 0.9.2

- `/sct` opens or closes the settings. `/sct show` shows the text and `/sct hide` hides it; `/sct` alone no longer does. `/sct config` still opens the settings.

## 0.9.1

- An enfeeble is what winxi's one list of harmful statuses says (`winxi.statuses.Harmful`, the server's flags and the harms that cannot be cancelled), as party and simplelog have it. Level Restriction, SJ Restriction, Medicine, Provoke and Penalty are drawn in the buff colour now, as statuses the server has no harm in; the numbers it has no status for are gone from it.

## 0.9

- The settings are described rows (winxi 65): each setting's name, a plain sentence under it saying what it does, and its control at the right, in Window, Received Items and Lines sections; the rules for hiding and Fade In And Out are on a Visibility tab of their own. The rows under Separate Popup are greyed while it is off. Requires winxi 65.

## 0.8 — first release

- Scrolling text for your own statuses: `+ [icon] Name` as you gain one, `- [icon] Name` as you lose one, down a box and fading out. Buffs blue, enfeebles purple, anything lost grey, each colour your own.
- Items received into your Inventory, with their pictures and quantities, and key items gained. Items moved in from your other bags, and what you already had at load or on zoning, are not shown.
- The icons are winxi's: your Custom Icons set where it has one for the status, the game's own otherwise.
- Text Only or Full Background, the box's size, speed, spacing and alignment. `/sct test` and `/sct testdrop` send samples down the box.
