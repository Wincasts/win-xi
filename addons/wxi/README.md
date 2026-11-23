# wxi

One settings window for the look of every addon that draws its windows with the `winxi` library
(`addons/libs/winxi`). You set colours, fonts, borders, tooltips and icons here once, and every
winxi addon uses them. The window opens when the addon loads.

## Why use it

- You set the look of all your winxi addons in one place, instead of in each addon.
- You can arrange the windows of every winxi addon at once, with sample data in them.
- You can keep a different set of addon settings for each screen resolution, and switch between them.
- You can choose which server's game data the winxi addons read.

This addon was called winxisettings before. Load `wxi` in its place, and remove the old
`addons\winxisettings` folder.

## Opening the window

- `/winxi` or `/wxi` opens or closes the window.
- `/wxi organize` switches Organize on or off, and opens the window. You can close the window while you
  organize: the Organize bar stays.

## The tabs

There are nine tabs, in this order:

| Tab | What you set there |
|---|---|
| **Game Windows** | The windows on the game screen (see below). |
| **Icons** | Which status icons to use. |
| **Tooltips** | Every tooltip, in every addon. |
| **Widgets** | The shade behind every widget, in every addon. |
| **Settings Windows** | Every addon's settings windows. |
| **Cursor** | The game's cursor: its style, colours and size. |
| **Organize** | Every winxi addon's windows, shown with sample data to drag into place, and which addons show. |
| **Layouts** | Addon settings kept for each screen resolution. |
| **Server Data** | Which server's game data every winxi addon reads. |

### Game Windows

The windows on the game screen. Here you set:

- their background, border, text and highlight colours;
- padding (the space inside a window's edge), drop shadow, font and font size;
- the text outline and its colour. The text outline is the dark edge round text written over a bar or
  over the game, in every addon;
- the styles: window border and background, border opacity, frame titles (style, colour, all caps,
  font, size, position and shadow), bar texture and bar bookends (the end pieces of a bar).

### Icons

Under the **Icons** section, **Custom Icons** chooses the status icons. Choose **None** for the
game's own icons, or choose a set of custom icons. Each set is a folder in `libs\winxi\statusicons`.
**FFXIV** is the set you start with. Add a folder of your own and it is listed too. In an addon's own
Winxi Theme tab, this setting is under Styles.

### Tooltips

These settings apply to every tooltip drawn with `winxi.tooltip`, in every addon:

- **Show Tooltips**, and the delay before a tooltip shows;
- background, border and text colours, padding, max width and font size;
- a sample tooltip to hover over.

Tooltips always use the shared theme's values, even in an addon that keeps a theme of its own.

### Widgets

A widget is a window drawn straight over the game, with no background, border or shadow, such as
puppet's or cooldowns' window with **Transparent** on. Its words have the dark text outline, and
behind them is a soft dark shade that fades out past the widget's edges, so they read over snow or
sand. Here you set, for every widget in every addon:

- **Shade Opacity**: how dark the shade is (30% to start). 0 leaves it out;
- **Shade Fade**: how many pixels the shade fades out past the widget's edges (10 to start).

Widgets always use the shared theme's values, even in an addon that keeps a theme of its own.

### Settings Windows

Every addon's settings windows. They are kept apart from the windows on the game screen. So what you
change there does not change the window you are changing it in. Here you set:

- background, border, text and highlight colours;
- **Sub-Category Color**: the colour of the section titles that fold open and shut with [-] and [+]
  (orange to start);
- the colour of the Winxi Theme tab;
- padding, font and font size;
- how big a settings window is when it opens (**Minimum Width** and **Starting Height**).

### Cursor

The pointer in the game's menus, on the party list and over your target. Here you set:

- **Cursor Style**: **Game Default** is the game's. **Fang**, **Cascade**, **Lance** and **Crystal** are
  pictures of winxi's, each with a slow light moving over it. **Corners** draws corners round your
  target's name and a party member's row instead of an arrow, and Fang in the menus;
- **Cursor Palette**: the picture's colours on your target and in the menus, shown for a style that
  has them. Fang has Bone and Gold, Lance Bronze, and Crystal Fire, Ice, Wind, Earth, Lightning,
  Water, Light and Dark. **White** is the plain picture, which Cursor Color colours. The sub-target's
  cursor is always the plain picture;
- **Cursor Gem**: the colour of the stone set in the cursor, shown for Lance: Topaz or Sapphire, in
  either palette. **White** is the stone as the picture has it;
- **Cursor Color**: the cursor on your target;
- **Subtarget Color**: the cursor while you pick a sub-target in range. The game's red and yellow
  range colours are kept;
- **Cursor Size**: how big the cursor is on the party list (winparty) and over your target, from 50%
  to 200% of the game's size. It works with every style, Game Default too. The cursor in the game's
  menus keeps its size.

The game's cursors change through the uihook plugin, so it must be loaded. wxi, winparty and winplates
each tell it the cursor as they load and whenever it changes. winparty draws the party list's cursor
and winplates the corners round a name.

### Organize

Arranges the windows of every winxi addon at once.

- **Organize** shows every winxi addon's windows with sample data, so you can drag them into place.
  Windows show even when their own settings or the hiding rules would hide them. Each is labelled
  with its addon's name, for example "winparty: Party".
- Dropping one window on another of the same addon links them. The dropped window is held against
  the side it was dropped towards. A small **Unlink** button beside it breaks the link.
- **Alignment Grid** (on to start) draws a grid over the screen while you organize, with bold lines
  through the centre.
- **Snap** (on to start) lines a window you drag up with the screen's edges and centre, the grid's
  lines while the grid shows, and the edges and centres of the other windows, of every addon. A thin
  line shows what it is lined up with. Hold Alt to drag freely.
- **Revert** puts every window back where it was when Organize was switched on, and the links as they
  were.

While you organize, a small **Organize bar** sits at the top centre of the screen. It has **Done**,
**Alignment Grid**, **Snap**, **Revert** and **Settings**, which opens this window at the Organize tab.
You can drag the bar anywhere on the screen; where you leave it is saved.

Organize ends when you press **Done**, untick it, type `/wxi organize` again, or log out. Closing this
window does not end it. It is not saved.
An addon only fills its windows with sample data once it has been made to; until then it shows them
as they are.

Under **Addons** you choose which addons show their windows while you organize. Each addon that has
windows to arrange is listed once Organize has been switched on with it loaded, and stays listed.
Untick an addon to leave it out; **Show All** and **Show None** change them all. The choice takes
effect at once and is saved.

### Layouts

Every addon's settings, kept for each screen resolution. The tab shows:

- the resolution you are using now;
- **Switch With Resolution** (on to start);
- **Save Layout**, to save a layout for this resolution;
- the saved layouts, each with **Use** and **Remove**.

See [How layouts work](#how-layouts-work) below.

### Server Data

Choose which server's data every winxi addon reads: its monsters, spells, statuses and rules. The tab
also shows what the data was made from, and when.

## Resetting and sharing

Each appearance tab has a reset button for its own values.

Every change goes to the shared theme, saved in `config\addons\winxi\theme.lua`. So it reaches every
addon that follows the shared theme. An addon that keeps a theme of its own is not changed. (That is
an addon with **Use Shared Theme** turned off, in its Winxi Theme tab.)

## How layouts work

A layout is a copy of:

- every addon's `settings.lua` for every character
  (`config\addons\<addon>\<name>_<server>\settings.lua`);
- the shared Winxi Theme.

It is kept in `config\addons\winxi\layouts\<width>x<height>\`. An addon's other files are the same at
every resolution, for example tCrossBar's bindings and simplelog's filters.

Each addon saves its settings when it closes or when a character logs out. So a layout can only be put
in place while no character is logged in:

- **Use** at the title screen or character select puts the layout in place at once.
- **Use** with a character logged in puts it in place the next time the game starts.

With **Switch With Resolution** on, starting the game at a different resolution from last time does
two things:

1. It saves every addon's settings as the layout for the old resolution.
2. It uses the layout saved for the new resolution, if there is one. If there is none, your settings
   stay as they were, so you can move your windows to suit the new resolution.

For this to work, wxi must be loaded when the game starts. Put `/addon load wxi` in
`scripts\default.txt`.

To try another resolution:

1. Press **Save Layout** for this resolution.
2. Close the game, change the resolution and start the game again.

When you go back to the first resolution later, the settings you saved come back. The new
resolution's layout is saved as you leave it.
