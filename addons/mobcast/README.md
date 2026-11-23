# mobcast

Shows the actions of nearby enemies in a compact on-screen window. Each spell, weaponskill and
ability appears as it begins, worded as in the chat log and colour-coded by type.

## Highlights

- Follow enemy spells, weaponskills and abilities without reading the chat log.
- Each entry updates as the action progresses: cast, used or interrupted.
- Show only your current target, and only the kinds of action you choose.

It needs only the `winxi` library (`addons/libs/winxi`).

Example lines:

    Mad Sheep readies Sheep Song on Tester.
    Goblin Smithy starts casting Fire on Tester.
    Orcish Fighter uses Mighty Strikes.

## Commands

- `/mobcast` opens or closes the settings.
- `/mobcast test` shows one line of each kind, so you can see how the box looks.

Organize, on wxi's Organize tab, shows the box with sample lines so it can be dragged into place,
whatever its hiding rules and Lock Window say. Nothing of the sample is said or kept. Revert, on the
Organize bar, puts it back where it was when Organize was switched on.

## What it shows

mobcast takes trigger's indicator further. trigger shows a line only for the spells and moves you have
made triggers for. mobcast shows a line for everything an enemy does.

A line changes as the action goes on:

| The line starts as | It can become |
|---|---|
| `starts casting` (a spell) | `casts` when the spell lands; `'s casting is interrupted` when it is broken off; `is paralyzed and stops casting` (or `is intimidated`) when that stops it at the end |
| `readies` (a weaponskill) | `uses`, or `is interrupted` |

An ability is used at once, with no warning first, so its line stands alone. If the same line comes
again while it is still on screen, it stays up longer instead of showing twice.

An enemy here is a monster that is nobody's pet. Players, NPCs and pets are left out.

When a spell or weaponskill is aimed at someone else, the line names them as the chat log does. A
party member is named from the party list. Anyone else is named from the people and monsters in the
area.

## Settings

Type `/mobcast` to open them. Each setting is a row: its name, a sentence saying what it does, and its
control on the right. The sections fold open and shut with their [-] and [+]. While the settings are
open and nothing is happening, the box shows a sample line of each kind. This lets you drag it where
you want it.

### Settings tab

**Window**

- **Lock Window** holds the box in place and lets the mouse click through it to the game. When it is
  off, you can drag the box.
- **Position** is where the top of the box is on the screen, on the side it grows from. Dragging the
  box sets it too. On a fresh install the box starts high and centred: in the middle of the game
  window, a sixth of the way down (1720, 240 at 3440x1440). A position you have already saved is kept.
- **Grow From** is the side that stays in place as lines get longer or shorter: Left, Center (the
  default) or Right.
- **Align Lines** is the side of the box the lines are set to: Left, Center or Right. It starts as
  the side the box grows from. A box that grows from the centre can have its lines set to the left.
- **Font Size** is the size of the lines in pixels. Theme Size uses the size set in Winxi Theme.

**Enemies**

- **Show Spells**, **Show Weaponskills** and **Show Abilities** turn each kind of line on and off.
- **Show Targets** names who a spell or weaponskill is aimed at. When it is off, the lines say only
  what is coming.
- **Only My Target** shows only the enemy you have targeted. When it is off, it shows every enemy near
  you.

**Lines**

- **Line Style** is how each line is drawn:
  - **Sentence** (the default): the line as the chat log words it, in the kind's colour.
  - **Action First**: three columns. The enemy's name (small and dimmed), the action's name (larger,
    in the theme's Title Font and the kind's colour), and what has come of it: `readying`, `casting`,
    `used`, `cast`, `interrupted`, `paralyzed` or `intimidated`, followed by `on Tester` when Show
    Targets names someone. An action broken off is greyed and struck through, with what stopped it in
    red.
  - **Cast Bars**: the enemy's name, then a bar in the theme's Bar Texture tinted the kind's colour.
    The action's name is on the bar at the left and the seconds left at the right, and the bar fills
    as the cast goes. The seconds are an estimate of the base cast time (`~1.5s`); where none is known
    the bar is full and dimmer, with no number. Cast or used, the bar is full and says so; an ability
    is a full bar saying `used`. Broken off, the bar turns grey and stops where it was, saying
    `interrupted` in red.
  - **Slot And Caption**: a small glyph of the kind (a diamond for a spell, a triangle for a
    weaponskill, a disc for an ability) in a slot edged in the kind's colour, the action's name beside
    it, and under the name who does it and at whom (`Goblin Smithy on Tester`, or `Goblin Smithy` alone)
    in the kind's colour.
    Broken off, the name is greyed and struck through, the glyph crossed and the caption red.

  With Show Enemy Name off, the styles other than Sentence leave out the enemy's name. While the
  settings are open, the sample in those styles also shows a spell broken off, and the spell's bar
  fills over and over.
- **Show Enemy Name** names the enemy on each line. It is on to begin with. The Sentence style
  always names the enemy.
- **Show Timer** shows the seconds a cast or a readied move has left, as `~1.5s`: at the end of a
  bar in Cast Bars, after `casting` or `readying` in Action First, and in Slot And Caption beside the
  words, as big as the action's name and in its colour, in the middle of the row. The seconds are an estimate, and where none is known nothing is shown. It is on to begin
  with. The Sentence style has no timer.
- **Duration** is how long a line stays: 1 to 30 seconds. A line that comes again starts its time
  over.
- **Max Lines** is how many lines the box holds at once: 1 to 10. Past that, the oldest line goes.
- **Newest Line** is where a new line goes:
  - **Bottom**: lines are in the order they came, the oldest at the top.
  - **Top**: the newest line is always at the top, just under the box's edge, and older ones move down.

  A line that changes (for example `starts casting` becoming `casts`) keeps its place.
- **Spell Color**, **Weaponskill Color** and **Ability Color** are the colours of each kind of line.
- **Test** shows a line of each kind, as `/mobcast test` does (and a spell broken off, in the styles
  other than Sentence).

### Visibility tab

- **Fade In And Out** fades the box in as it appears and out as it goes.
- The hiding rules every winxi addon has: hide while the map is open, while the chat log is opened
  out, while changing area, during events (cutscenes), and while the game's interface is hidden.

### Look

The box uses the game-window look set in wxi: theme, border, background, frame title and font. Its
lines use the theme's Text Outline (the dark edge round the text). The settings window uses winxi's
settings-window look.

## Limits

mobcast reads the same messages from the server that trigger reads: the ones the game gets about each
action.

- A spell or move the game does not announce (no message when it begins) is not shown here either.
- An attack, an ability or an item stopped by paralysis or intimidation names nothing, so it is not
  shown.
- The name of a move is the game's own name for it. Where the game has no name, the line says
  `Spell 999`, `Weaponskill 999` or `Ability 999`.
