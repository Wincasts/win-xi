# Changelog

## 0.8.1

- `/parse` opens or closes the settings, as `/parse config` does. `/parse show` and `/parse hide` show and hide the parser (`/parse toggle` goes between them); recording goes on while it is hidden.

## 0.8.0

- The minimal view is the default, in a look of your choosing: **Theme** (General, and the Minimal tab) chooses **Hierarchy**, **Underline Bars**, **Smoke Bars**, **Ticker** or **Plain** (the minimal view as it was), or **Full Window**, the table window as it was. `/parse theme <hierarchy|underline|bars|ticker|plain|full>` chooses one too, and `/parse minimal` goes between Full Window and the minimal look last chosen.
- The four new looks put names and DPS first: the other figures are smaller and quieter, DPS is last with a small "/s", rank numbers sit small in their own column, numbers have thousands separators (131,480) and the time is minutes and seconds (3:00). The header is the total, "DAMAGE" and the time; TEST and PAUSED still show with the summary off. Hierarchy has a line under the header; Underline Bars a thin bar under each person as long as their damage against the top; Smoke Bars a soft dark bar behind each (**Bar Opacity**); Ticker everyone on one line, each with one figure (Share, else DPS, else Damage).
- Your own row is in **Your Row Colour** (gold to start), with your pet in it when pets are combined. In the test preview and while organizing, the fourth person stands in for you.
- Settings saved before 0.8 keep the window they had: the full view stays Full Window, the minimal view becomes Hierarchy. A new install starts on Hierarchy with rank numbers on.

## 0.7.0

- Organize, on wxi's Organize tab (winxi 91): the view in use, full or minimal, shows six of the test preview's made-up people, marked TEST, so it can be dragged into place. The minimal view shows while organizing whatever its switch, Hide When Empty and Lock Window say, labelled "parse: Minimal", and is saved where it is dropped. The sample is only drawn: `/parse report`, the encounter and any capture stay live.

## 0.6.0

- The minimal view shows the stats you choose: besides Share, Damage and DPS, the Minimal tab can show Melee and Ranged hit rates, Magic Damage, WS Count, WS Hit % (TP), WS TP Unknown, Magic Land % and Magic Resists, each on or off on its own and saved apart from the full view's columns. They are the full view's figures with its formatting; Compact K/M applies to magic damage too.
- The weapon skill TP inference takes the server's rules through winxi.rules (the TP each extra hit returns before Store TP) and leaves out every job the server's traits give Double Attack, Triple Attack or Conserve TP, and BLU; its own figures stay where winxi's data is not installed.

## 0.5.0 — first release

- A combat parser of its own for Ashita v4, read from the action packets: damage by actor and by kind (melee, ranged, weapon skills, spells, abilities, skillchains, additional effects), observed hit and critical rates, and DPS over an encounter you start and pause yourself (`/parse clear`, `/parse pause`, `/parse resume`). Zoning pauses the encounter.
- The full view, with columns of your choosing, and `/parse minimal`, a quiet overlay of the top actors with no window round it.
- `/parse report` and `/parse report detail` print the totals to your own chat log.
- `/parse test` previews the overlay with up to 18 made-up people.
- Ashita 4.3 or newer is recommended: its packet chunks let parse leave out retransmitted packets, which would otherwise count twice.
