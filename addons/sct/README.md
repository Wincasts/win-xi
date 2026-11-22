# sct

Scrolling text for changes to your status and for items you receive. Buffs and enfeebles gained or
lost, and items and key items obtained, scroll through an on-screen panel with their icons.

## Highlights

- See every buff and enfeeble you gain or lose at a glance.
- Items and key items appear as you receive them, so no drop goes unnoticed.
- Separate, customisable colours for buffs, enfeebles and lost statuses.

## Commands

- `/sct` opens or closes the settings.
- `/sct show` shows the text, and `/sct hide` hides it.
- `/sct test` sends a buff gained, an enfeeble gained and a buff lost down the box.
- `/sct testdrop` sends a sample item drop (two fire crystals) and a sample key item.

## How the lines look

- A buff gained is blue, an enfeeble gained is purple, and anything lost is grey. You can change each
  colour. **Line Style** (under Lines) chooses how a line is drawn; Plain is `+ [icon] Name` in that
  colour.
- The icons come from winxi. If **Custom Icons** (in Winxi Theme) is on and the chosen set has an icon
  for the status, that icon is used. If not, the game's own icon is used (read from the game's files,
  including ones changed by Pivot, a tool that adds replacement game files).
- The game does not say which statuses are enfeebles. So sct uses a list in `enfeebles.lua` (the one
  from Windower, as simplelog has it).
- Statuses you already have when the addon loads, or when you enter an area, are not shown as gained.

## Settings

Type `/sct` to open the settings.

### Window

- **Visible**: whether the text shows.
- **Lock Window**: when unlocked, you can drag the box. Its edge is drawn if Box Style is Text Only
  and Show Outline is on. When locked, clicks go through it to the game. It starts unlocked, so you can
  place it.
- **Position**: where the box's top left corner is.
- **Box Style**:
  - **Text Only** (the default): only the scrolling lines. No background, border or shadow.
  - **Full Background**: draws the theme's window behind the lines while any are moving.

  An older **Show Box** setting is brought over: on becomes Full Background, off becomes Text Only.
- **Show Outline** (Text Only only): draws the box's edge while it is unlocked, never while locked. If
  it is off, you can still drag the unlocked box, but you cannot see it.
- **Box Width**, **Box Height**: the box's size in pixels.
- **Scroll Speed**: how fast a line moves down the box, in pixels a second (90 to start).
- **Line Spacing**: the gap in pixels between one line and the next when they come together.
- **Align**: puts the lines at the box's left, centre or right.

### Received Items

- **Show Received Items** (on by default): shows new items added to your main **Inventory**, with
  their names and quantities.
  - New key items show too, with **Key Item:** before the name. The name is written as a title
    (`Letter to the Consuls`), as an item's is.
  - Items that only go into the treasure pool do not show.
  - Items you get outside combat count too.
- A received item shows as `+ [item picture] Name` (in the Plain Line Style). The picture is the item's picture from your
  inventory. It uses the same **Icon Size** as status icons, and scrolls and fades the same way. If
  there is no picture, the name still shows. Key items show as text only, because they have no
  inventory picture.
- Changes to your wardrobes, storage, sack, satchel and other bags outside Inventory never show.
  sct reads those bags only to ignore items you move from them into Inventory. Such a move is
  ignored, even when the two bags are updated at slightly different times.
- The items and key items you already have when the addon loads, or when you change zone, are not
  shown as new. The first two seconds after loading or changing zone stay quiet. If your bags take
  longer to load, that is not shown as new either.
- **Separate Popup** (off by default): when off, items scroll in the same box as statuses. When on,
  items and key items use a scrolling box of their own.
- **Lock Drops** and **Drop Position** (with Separate Popup on): unlock to drag the item box, or type
  its position. It starts unlocked, so you can place it. Lock it to let clicks through, and to hide it
  when it is empty. Both boxes follow `/sct show` and `/sct hide`, and they share box size, style,
  speed, spacing and font.
- **Drop Color**: the colour of the item text (gold by default).
- **Key Item Color**: the colour of the key item text (blue by default).
- **Test Drop**: shows a sample item and a sample key item in the chosen box, as `/sct testdrop`
  does. Changing Separate Popup changes only new drops. Lines already moving finish in the box they started in.

### Lines

- **Line Style**: how each line is drawn. The item box uses the same style.
  - **Plain** (the default): `+ [icon] Name`, all in the line's colour.
  - **Title Italic**: `[icon] Name` in Winxi Theme's **Title Font**, with a small arrow after it that
    points up for a gain and down for a loss.
  - **Slot And Caption**: the icon in a slot like an inventory square. Beside it is the name, and under
    the name a small caption in the line's colour: Gained, Afflicted, Wore Off or Obtained.
  - **Theme Ribbon**: the line sits on a strip of Winxi Theme's background, with the border colour
    along its top and bottom. The strip fades out towards the side away from the text. The caption
    follows the name.
  - **Bar Capsule**: the name sits on a short bar in Winxi Theme's **Bar Texture**, tinted the line's
    colour, with `+` or `-` at the bar's end.

  In the styles other than Plain, a lost status's icon is dimmed. In Slot And Caption and Theme Ribbon
  the name is in Winxi Theme's text colour and the line's colour goes to the caption.
- **Show Gained**, **Show Lost**: which changes scroll.
- **Buff Color**, **Enfeeble Color**, **Lost Color**: the colour of each kind of line (its name, caption,
  arrow or bar, by Line Style).
- **Icon Size**: how tall the icon is.
- **Font**, **Font Size**: the font of the lines. Theme Font and 0 (Theme Size) use the font and size
  set in Winxi Theme.
- **Test Lines**: sends sample lines down the box, as `/sct test` does.
- The dark edge round the text is Winxi Theme's **Text Outline**. You set it in wxi, for every addon.

Lines that come at the same time wait until the line before has moved down by its own height plus the
Line Spacing. So lines never overlap. Slot And Caption and Theme Ribbon lines are taller, and are
spaced by their own height.

An older **Scroll Time** setting (from before Scroll Speed existed) is brought over as the speed that
takes the same time.
