# sct

Scrolling text for changes to your status and for what you receive. Buffs and enfeebles gained or
lost, items and key items obtained, items entering the treasure pool, and gil, experience, limit
points, skill ups and level ups scroll through an on-screen panel, with icons where they have them.

## Highlights

- See every buff and enfeeble you gain or lose at a glance.
- Items and key items appear as you receive them, so no drop goes unnoticed.
- Separate, customisable colours for buffs, enfeebles and lost statuses, and for each kind of gain.
- The same item, gil or points received again while its line is still moving add up on that line
  (`Fire Crystal x3`) rather than making another.
- A kill's experience, limit points and gil share one line (`360 EXP  120 LP  1,200 Gil`), and many
  statuses changing at once are one line of their icons.
- Ignore lists keep the statuses and items you do not care about off the screen.

## Commands

- `/sct` opens or closes the settings.
- `/sct show` shows the text, and `/sct hide` hides it.
- `/sct test` sends a buff gained, an enfeeble gained and a buff lost down the box.
- `/sct testdrop` sends a sample item drop (two fire crystals), a sample key item and a sample
  treasure pool item.
- `/sct testgains` sends sample gil, experience, limit points, a skill up and a level up.
- `/sct testburst` sends a burst of ten statuses gained (eight icons and `2 More`) and a burst of four
  lost.
- `/sct ignore <name>` puts a name on an ignore list: on the status list if a status has that name,
  on the item list if not. Put `status` or `item` before the name to choose the list
  (`/sct ignore item Protect`). Capitals do not matter.
- `/sct unignore <name>` takes the name off whichever ignore list has it.

## How the lines look

- A buff gained is blue, an enfeeble gained is purple, and anything lost is grey. You can change each
  colour. **Line Style** (under Lines) chooses how a line is drawn; Plain is `[icon] + Name` in that
  colour.
- The icons come from winxi. If **Custom Icons** (in Winxi Theme) is on and the chosen set has an icon
  for the status, that icon is used. If not, the game's own icon is used (read from the game's files,
  including ones changed by Pivot, a tool that adds replacement game files).
- The game does not say which statuses are enfeebles. So sct uses a list in `enfeebles.lua` (the one
  from Windower, as simplelog has it).
- Statuses you already have when the addon loads, or when you enter an area, are not shown as gained.

## Settings

Type `/sct` to open the settings. General, Statuses, Items and Gains are open to start; Ignore Lists,
Box, Text and Colors are closed until you click their titles.

### General

- **Visible**: whether the text shows. `/sct show` and `/sct hide` switch it too.
- **Lock Window**: when unlocked, you can drag the box, and its edge is drawn if Box Style is Text
  Only. When locked, clicks go through it to the game. It starts unlocked, so you can place it.
- Organize, on wxi's Organize tab, shows the box (and the item box, with Item Box on) with sample
  lines, so it can be dragged into place even while locked.
- **Line Style**: how each line is drawn. The item box uses the same style.
  - **Plain** (the default): `[icon] + Name`, all in the line's colour.
  - **Title Italic**: `[icon] Name` in Winxi Theme's **Title Font**, with a small arrow after it that
    points up for a gain and down for a loss.
  - **Slot And Caption**: the icon in a slot like an inventory square. Beside it is the name, and under
    the name a small caption in the line's colour: Gained, Afflicted, Wore Off or Obtained (and
    those under Gains).
  - **Theme Ribbon**: the line sits on a strip of Winxi Theme's background, with the border colour
    along its top and bottom. The strip takes three quarters of the box's width and fades out towards
    the side away from the text, so a long line runs on past it. After the icon comes `+` or `-`
    in its colour, and the caption follows the name.
  - **Bar Capsule**: the name sits on a short bar in Winxi Theme's **Bar Texture**, tinted the line's
    colour, with `+` or `-` at the bar's end.

  In the styles other than Plain, a lost status's icon is dimmed. In Slot And Caption and Theme Ribbon
  the name is in Winxi Theme's text colour and the line's colour goes to the caption.
- **Test**: sends sample statuses, items and gains down the box. `/sct test`, `/sct testdrop` and
  `/sct testgains` send each kind alone.

### Statuses

- **Show Gained**, **Show Lost**: which changes scroll.
- When three or more statuses of one kind change at once (lost; buffs gained; enfeebles gained), they
  make one line of their icons in a row, with no names: `[icon][icon][icon][icon] -`. Up to eight
  icons show; the rest are counted after them (`+3`, or `3 More` after the sign), and so is a status with no icon. Fewer than
  three make a line each, as before. Ignored statuses, and Show Gained and Show Lost, count first: an
  ignored status is never in the row. How the row looks in each Line Style:
  - **Plain**: the row, then the sign, in the line's colour; past eight icons, how many more after it
    (`3 More`), here and in Theme Ribbon.
  - **Title Italic**: the row, then the arrow.
  - **Slot And Caption**: the row in one long slot, with the caption beside it.
  - **Theme Ribbon**: the row, the sign and the caption on the strip.
  - **Bar Capsule**: the row, then the bar with the count on it (`4 Gained`, `4 Afflicted`, `4 Lost`).
  Lost Opacity and the dimmed icons of a status lost apply to the row as to a single line.
- **Lost Opacity** (70%): how solid the line of a status lost is, all of it, in every Line Style,
  from 10% to 100%. At 100% it is as solid as the others. An older **Fade Lost** setting that was off
  is brought over as 100%.

### Items

- **Show Received Items** (on by default): shows new items added to your main **Inventory**, with
  their names and quantities.
  - New key items show too, with a key beside the name where an item has its picture, in Key Item
    Color.
  - Every name is written as a title, whatever capitals the game keeps it in: `Weakness`,
    `Letter to the Consuls`. The small words inside a name (of, the, to) stay small.
  - An item that goes into the treasure pool shows as a pool line (see Show Treasure Pool). When you
    win it, it does not show again as it reaches your Inventory. If no pool line was shown for it
    (Show Treasure Pool off, the item ignored, or nobody else of your party in the area), it shows
    as received.
  - Items you get outside combat count too.
- A received item shows as `[item picture] + Name` (in the Plain Line Style). The picture is the item's picture from your
  inventory. It uses the same **Icon Size** as status icons, and scrolls and fades the same way. If
  there is no picture, the name still shows. Key items have no pictures of
  their own, so each shows the same key.
- Changes to your wardrobes, storage, sack, satchel and other bags outside Inventory never show.
  sct reads those bags only to ignore items you move from them into Inventory. Such a move is
  ignored, even when the two bags are updated at slightly different times.
- The items and key items you already have when the addon loads, or when you change zone, are not
  shown as new. The first two seconds after loading or changing zone stay quiet. If your bags take
  longer to load, that is not shown as new either.
- **Show Treasure Pool** (on by default): when an item enters the treasure pool, a line
  `Pool: Name` with the item's picture. The pool the server sends again as you enter an area is not
  shown.
  - With nobody of your party or alliance in the area, the server hands a drop to you at once, and it
    shows as a received item: no pool line is made, so it does not show twice.
- **Item Box** (on by default since 0.15): when on, items, key items and gains use a scrolling box of
  their own, to the right of the status box. When off, they scroll in the same box as statuses.
  Changing it changes only new lines: those already moving finish in the box they started in. A
  setting you saved before 0.15 is kept as it was.
- **Lock Item Box** (with Item Box on): unlock to drag the item box. It starts unlocked, so you can
  place it. Lock it to let clicks through, and to hide it when it is empty. Both boxes follow
  `/sct show` and `/sct hide`, and they share box size, style, speed and font.
- An item received again while its line is still waiting or has not begun to fade is added to that
  line: `Fire Crystal x2` becomes `Fire Crystal x5`. The same goes for treasure pool lines. Key items
  always get a line each.

### Gains

These lines come from the server's messages to you, and only your own gains show. They have no icon,
and go where items go: the item box when Item Box is on.

- The experience, limit points and gil of a kill come as separate messages, and share one reward
  line, in that order with two spaces between: `360 EXP  120 LP  1,200 Gil`. Another reward that
  comes while that line is still waiting or has not begun to fade joins it: its part is added, or
  summed with the part already there (`720 EXP  240 Gil` after two kills). After that, a new line
  starts. In the Plain Line Style each part is in its own colour; in the others the line takes the
  colour of its first part.
- **Gil**: `1,200 Gil` when an enemy or a training regime gives you gil. Gil handed over by an NPC (a
  quest reward) is not shown.
- **Experience**: `360 EXP`, chains included.
- **Limit Points**: `120 LP`, chains included.
- **Skill Ups**: `Sword 0.3` as a skill rises, and `Sword Level 120` as it reaches a new level.
  Crafting and fishing skills count too.
- **Level Ups**: `Level 31` as you reach a new level.
- Skill ups and level ups have lines of their own. A rise of the same skill received again while the
  line is still moving is added to it, as items are.

In Slot And Caption and Theme Ribbon, a reward line has the caption Earned (Obtained when it is gil
alone), skill ups Skill Up, level ups Level Up, and treasure pool lines In Pool.

### Ignore Lists

- **Ignore Statuses**: type a status's name and press **Add** (or Enter). It never makes a line,
  gained or lost. Each name on the list has a **Remove** button.
- **Ignore Items**: the same for items and key items. An ignored item makes no received line and no
  treasure pool line.
- Names are matched without regard to capitals. `/sct ignore` and `/sct unignore` change the same
  lists.

### Box

- **Box Style**:
  - **Text Only** (the default): only the scrolling lines. No background, border or shadow.
  - **Full Background**: draws the theme's window behind the lines while any are moving.
- **Box Width**, **Box Height**: the box's size in pixels.
- **Align**: puts the lines at the box's left, centre or right.
- **Scroll Direction**: **Down** (the default) starts each line at the top of the box, moves it down
  and fades it near the bottom. **Up** starts it at the bottom, moves it up and fades it near the top.
  The item box follows it too.
- **Scroll Speed**: how fast a line moves along the box, in pixels a second (90 to start).

Lines that come at the same time wait until the line before has moved on by its own height and a
small gap. So lines never overlap. Slot And Caption and Theme Ribbon lines are taller, and are spaced
by their own height.

### Text

- **Font**, **Font Size**: the font of the lines. Theme Font and 0 (Theme Size) use the font and size
  set in Winxi Theme.
- **Icon Size**: how tall the icons are, a status's and an item's picture alike.
- The dark edge round the text is Winxi Theme's **Text Outline**. You set it in wxi, for every addon.

### Colors

- **Buff Color**, **Enfeeble Color**, **Lost Color**: the colour of each kind of status line (its
  name, caption, arrow or bar, by Line Style).
- **Item Color** (gold by default), **Key Item Color** (blue), **Pool Color** (a dimmer gold).
- **Gil Color**, **Experience Color**, **Limit Point Color**, **Skill Up Color**, **Level Up Color**.
- A colour is listed only while what it colours is switched on.

### Settings from older versions

- Position, Drop Position, Show Outline, Fade In and Line Spacing have no rows since 0.14. The boxes
  are placed by dragging them or with Organize, and the edge always shows while a box is unlocked.
  A Fade In or Line Spacing you had changed is kept as you set it.
- An older **Show Box** setting is brought over: on becomes Full Background, off becomes Text Only.
- An older **Scroll Time** setting (from before Scroll Speed existed) is brought over as the speed
  that takes the same time.
