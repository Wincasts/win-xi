# Changelog

## 2.13

- **List Width** (shown with Ticker off; 0 to start): how wide the list is, in pixels. The names stay
  at the left and the times at the right, with more room between them. It is never narrower than the
  timers need, and 0 fits them as before.

## 2.12

- With **Show pet cooldowns** on, a puppetmaster's own Overdrive, Activate and Deactivate recasts are
  listed with the automaton's cooldowns, before them, whether the automaton is out or not and with
  **Show Player Cooldowns** on or off. They are no longer in your own list then. Activate and
  Deactivate do so with puppetmaster as the support job too; Overdrive only as the main job. With Show
  pet cooldowns off they stay in your list as before.

## 2.11

- Transparent has a soft black backdrop, as tcrossbar's: black in the middle of the window, fading
  smoothly to nothing towards its edge, an ellipse the window's shape with no edge to see. It takes the
  place of the shade every widget has, which was as dark right across the window. **Backdrop Opacity**
  (50% to start; 0 for none) is how dark its middle is, and **Backdrop Size** (130% to start, 50 to 300)
  how far it reaches. wxi's Widgets tab no longer changes cooldowns.

## 2.10

- **Grow From** for the ticker (Left to start): the side of the ticker that stays put as timers come and
  go and their times change length. Left grows to the right as before; Middle grows to both sides alike;
  Right grows to the left. With Middle or Right, Window Position is that point, the middle or the right
  of the top edge. Choosing another side leaves the ticker where it is.

## 2.9

- **Ticker** in the settings (off to start): the timers go in a row across, each name with its time beside
  it, your cooldowns first and the pet's after a wider gap. **Ticker Width** is the pixels a row may take
  before the next begins; 0, as it starts, keeps one row. Transparent, the colours and sorting work as
  they do in the list.

## 2.8

- Revert, on wxi's Organize bar (winxi 94): the window goes back where it was when Organize was switched
  on, and its Window Position is saved. While dragged it lines up with the screen, the grid and the other
  windows, as every organized window does.

## 2.7

- Transparent makes the window a widget (winxi 92): no backdrop, border, shadow or title, over the soft
  shade that every widget has. Its own **Shade Opacity** is gone: how dark the shade is and how far it
  fades are set once for every widget, in wxi's **Widgets** tab. A Shade Opacity kept from 2.5 or 2.6 is
  not read.

## 2.6

- Organize, on wxi's Organize tab (winxi 91): the window shows the sample timers (your job's one-hour
  ability, a Maneuver and Cure IV, and the pet's), labelled, whatever hides it otherwise and with no recast
  running, so it can be dragged into place; its Window Position is kept and saved as a drag keeps it. With
  both your cooldowns and the pet's switched off it stays hidden. Nothing of the sample is saved.

## 2.5

- **Shade Opacity** in the settings (30% to start): with Transparent, a soft dark shade lies behind the
  names and times, darkest behind them and fading to nothing just past them, so that they read
  over snow, sand or sky. 0 leaves it out.

## 2.4

- **Transparent** in the settings: the window has no backdrop, border, shadow or title, and its names
  and times are written straight over the game with the theme's dark outline, as puppet's Transparent
  does. The line between your cooldowns and the pet's becomes a gap.

## 2.3

- **Window Position** in the settings: the window's top left corner in pixels, to place it by number.
  Dragging the window still works, and the fields follow it.

## 2.2 — first release

cooldowns is atom0s's, Thorny's, RZN's and lin's imrecast, with changes. It takes imrecast's place.

- Your ability and spell recasts in a winxi window titled **Cooldowns**, in the shared look, and, for
  a puppetmaster, the automaton's cooldowns below them.
- **Show Player Cooldowns** (on to start): off, the window lists only the pet's cooldowns.
- Each job's one-hour ability is named as the server has it, and a scholar's Stratagems are counted
  from the server's charges.
