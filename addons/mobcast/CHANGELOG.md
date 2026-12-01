# Changelog

## 0.8

- Fixed: an access violation in `packet_in` (the Ashita log's `EXCEPTION_ACCESS_VIOLATION`) when a pet
  or a summoned monster acted or was acted on. The server numbers each one it makes as it goes by the low bits of its id less 0x100, and those run up to 0x9FF, past the end of the game's list of an area's entities (0x900 long);
  in an area that had made 256 or more since the server started, an action by or on one read past the list's end.
  Only My Target goes by the enemy's place among the entities, where it went by its id's low bits.

## 0.7

- Revert, on wxi's Organize bar (winxi 94): the box goes back where it was when Organize was switched
  on, by the side it grows from, and is kept there. While it is dragged it lines up with the screen,
  the grid and the other windows, as every organized window does.

## 0.6

- Organize, on wxi's Organize tab (winxi 91): the box shows the sample it shows with the settings open,
  a line of each kind, labelled "mobcast", whatever the hiding rules, Lock Window and its fading say, so it
  can be dragged into place; where it is dropped is kept as a drag keeps it, by the side it grows from.

## 0.5

- **Line Style**, first in the Lines section, chooses how each line is drawn. Sentence (the default)
  is the line as it was. Action First puts the enemy, the action and what came of it in three
  columns. Cast Bars puts the action on a bar in the theme's Bar Texture, tinted the kind's colour,
  that fills over the cast's estimated seconds and stops grey where it was broken off. Slot And
  Caption puts a glyph of the kind in a slot, the action beside it and who does it, and at whom, under it. With
  **Show Enemy Name** off (the row under Line Style), the new styles leave out the enemy's name. The sample and `/mobcast test` show a
  spell broken off too in the new styles.
- A fresh install puts the box high and centred: in the middle of the game window, a sixth of the way
  down, growing from the centre. Saved positions are kept.
- **Align Lines**, under Grow From, sets the lines to the left, the centre or the right of the box,
  whichever side it grows from. It starts as the side the box grows from, as the lines were before.
- **Show Timer**, under Show Enemy Name, shows the estimated seconds a cast or a readied move has
  left in each of the new styles, where they are known. In Slot And Caption they stand beside the
  words, as big as the action's name, in the middle of the row.
- Requires winxi 82 (castbar.Seconds).

## 0.4 — first release

- mobcast shows what the enemies near you are casting, readying and using, in a small window, a line
  for each, worded as the chat log says it and coloured by kind. Each line follows the action through:
  begun, cast or used, or interrupted.
- The settings are described rows: each has its name, a sentence saying what it does, and its control.
  The Window section comes first (Lock Window, Position, Grow From), then what is shown.
- **Newest Line** (Bottom or Top) in the Box settings.
- An enemy that is paralyzed no longer shows as casting "Spell 0".
