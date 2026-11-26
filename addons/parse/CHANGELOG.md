# Changelog

## 0.10.0

- **Exp Per Hour** (Minimal tab, on to start): a line at the very bottom of the minimal view, in every look, gives your level, the experience left to the next and the experience and limit points you have gained an hour over the last hour ("Lv 62", "8,560 to next", "12,400 EXP/h"), the three spread over the view's width with the level at the left and the rate at the right, small and quiet like the "+N more" line; in Ticker it is a second line under the ticker. While limit points are being earned, what is left is to the next merit point ("3,200 to merit"). It shows once you have gained something since parse was loaded, so nothing new shows for anyone not gaining; it is counted from the server's messages of your gains, whether parse is paused, cleared or hidden, and the first gains are taken over a minute at least, so one kill does not read as a great rate. It never keeps an empty view showing with **Hide when empty** on. The test preview and organizing show a made-up line so it can be seen.
- **Grow From** (Minimal tab, Top Left to start): the corner of the minimal view that stays where it is as people come and go. **Bottom Left** or **Bottom Right** holds the bottom edge still, so the view grows upwards from where you put it; the right corners hold the right edge. Choosing another corner leaves the view where it is, and the corner is kept for each character, so the view is in the same place after a reload whatever is in it.
- `/parse exp` turns it on or off (`/parse exp on|off` too), and `/parse exp reset` starts the rate again from nothing.
- **Keep A Log** (Fights tab, under Sharing, on to start; `/parse log [on|off]`): every combat message parse reads is written as it came, with who was in it, to a file in the `logs` folder, `parse-<date>-<time>-<name>.txt`, a new one each time you play and none where nothing was fought. Nothing in it is worked out: it is the same record a diagnostic capture holds, so `tools/parse_replay.lua` reads it, and it says what the clock was when it began, the zones you were in, and your experience and limit point gains. The files hold character names.
- **Keep Logs For** (Fights tab, under Keep A Log; Always to start, or 1 Week, 1 Month, 3 Months, 1 Year): logs older than that are removed the next time parse loads, never at the moment it is chosen. Only parse's own logs are removed, and never the one being written.
- **Restoring after a reload**: when parse loads and your last log ended within ten minutes, the totals, the fights kept and the clock come back as they were (from the last clear on), and a line in your chat log says so; the time between is left out of the clock, and the fight going on at the reload carries on as one fight where its last blow was less than **Fight Ends After** before (the time away left out of its length), and otherwise ends at its last blow. It works the same after the game closed without warning. The experience-per-hour line carries on too, from the last hour's gains in the log. The log is carried on in the same file. `/parse restore` does it for your last log however old, once for each load, and `/parse clear` starts afresh as ever. Another character's log is never restored.
- **History** (a new settings tab): your logs listed, newest first, one row for each time you played, with the date, zone, length, fights, party damage, your DPS, hit rate and weaponskill average, and experience an hour. Opening it reads the logs one a frame the first time, and keeps what it works out in `logs/history.idx`, so later only new or longer logs are read; **Refresh** reads the folder again. Each log is read whole, so a clear in it no longer hides what came before. With logs of more than one character, **Character** chooses whose are listed.
- **Looking back**: click a row (or `/parse history <number>`, the numbers from `/parse history`) and every view shows that log in place of the live figures, marked HISTORY, with all its fights, the measures, the Breakdown window, Hover Details, report and export. **Back To Live** or `/parse history off` goes back. Live recording goes on behind it; clearing, pausing, captures, restoring and sending refuse it, as with the test preview, and the two never show together.
- **Compare**: tick two rows and the Compare section sets them side by side with the difference: length, party damage, your damage and DPS, hit rate, weaponskill count and average, highest hit, damage taken and experience an hour.
- Diagnostic captures and logs are version 4: a `T` record holds the wall clock, and logs alone hold where they were closed, the time away at a reload, the zones and the experience messages; older captures replay as before.

## 0.9.1

- **Hover Details** (General, on to start): rest the mouse on a person's row, in the full window or any minimal look, and after a quarter second a small tooltip in Winxi Theme's tooltip look gives everything recorded for them in what is shown: damage, share, per second and their highest hit; melee and ranged with hit and critical rates, weapon skills, magic with its land rate and resists, bursts, skillchains, abilities and their pets' part; their biggest abilities by name; damage taken with what missed them and what they avoided; healing with the biggest heal. Nothing that is zero is listed; a fight shown and test data are said at the foot. It works on a locked (click-through) minimal view too, and a click still opens the Breakdown window.

## 0.9.0

- What is shown by default is as before: everything since the last clear, damage dealt. Beside it, parse now splits what it records into fights on its own: a fight starts with the first blow between your side and a monster, and ends when no one has fought for **Fight Ends After** seconds (30), when every monster in it is defeated, or on a pause, a zone change or a clear. Each is numbered and named after the monster that took the most damage ("Greater Colibri +2"), and the last **Fights Kept** (20) are kept. **Showing** (the new Fights tab) or `/parse fight overall|current|last|<number>` chooses Overall, Current Fight or one fight, and every view then says which; `/parse fights` lists them.
- **Measure** (`/parse measure damage|taken|healing|chains`): every view can count **Damage Taken** (with the monster's misses and what was avoided in the full window), **Healing** (the HP actually restored, so overcure cannot be shown; potions are not seen), or **Skillchains And Bursts** alone. The looks' header word follows it (TAKEN, HEALING, CHAINS); hit rates and the WS and magic figures show for Damage alone.
- The **Breakdown** window: one person's abilities by name, with amount, part of their total, count, average, highest, misses and critical hits, and a dropdown to choose someone else. `/parse detail [name]`, or click a row of the full window, or of a minimal look while it is not locked.
- `/parse send party|ls|ls2` makes one line of what is shown ("parse Greater Colibri 3:00 546.8K: Aldric 24% 730/s, ...") and shows it to you first; `/parse send confirm` sends it within 30 seconds, or at once with **Ask Before Sending** off. The test preview is never sent.
- `/parse export [csv|json] [overall|current|last|<number>]`, and the Fights tab's Export buttons, write damage dealt, damage taken and healing by person and ability to a file in the `exports` folder, never over another.
- The test preview has damage taken, healing and three fights to choose, its damage figures as before.
- Diagnostic captures are version 3: they keep the defeats, so replay ends fights as they ended.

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
