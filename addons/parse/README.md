# parse (experimental)

A combat parser for you, your party and your alliance. It reads the server's combat messages as they
arrive and reports damage totals, damage per second and hit rates for each participant. It is a new
addon, not a port of the older Parse addon, and needs none of its files. This first version has been
tested against sample data only and has not yet been verified in live play.

## Highlights

- Each participant's damage, share of the total and DPS, over everything since you last cleared it or
  over one fight.
- Damage taken, healing, and skillchains and magic bursts alone, at the choice of a setting.
- Each person's breakdown by ability: how much, how often, the average and the highest.
- Observed hit rates for melee, ranged attacks and spells.
- One line of results sent to your party or linkshell, and files to open in a spreadsheet.
- A compact, see-through overlay that can stay on screen without getting in the way, in a look of your
  choosing.

## Install

1. Copy `addons/parse` and `addons/libs/winxi` into Ashita's `addons` folder, merging the folders.
   parse needs **winxi 91 or newer**, so copy the updated winxi library too.
2. Load it with `/addon load parse`.

- Do not also load the older Parse addon. Both use the `/parse` command and the same addon name.
- No plugin is needed.
- Ashita **4.3 or newer** is recommended. It lets parse drop messages the server sent twice. Older
  versions can still record, but show a warning, because repeated messages may make the totals too
  high.

## Commands

| Command | What it does |
|---|---|
| `/parse` | Opens or closes the settings: General, Full View, Minimal, Fights, History, Accuracy and Diagnostics. |
| `/parse config` | The same as `/parse`. |
| `/parse show` or `/parse hide` | Shows or hides the parser. Recording goes on while it is hidden. |
| `/parse theme <name>` | Chooses the look: `hierarchy`, `underline`, `bars`, `ticker`, `plain` or `full` (see [Themes](#themes)). |
| `/parse minimal` | Switches between Full Window and the minimal look you used last. |
| `/parse minimal on` or `/parse minimal off` | Chooses the minimal look you used last, or Full Window. |
| `/parse measure <name>` | Chooses what the lists count: `damage` (the default), `taken`, `healing` or `chains` (skillchains and magic bursts). See [Measures](#measures). |
| `/parse fight overall` | Shows everything since the last clear (the default). |
| `/parse fight current` | Shows the fight going on, or the last one when none is. |
| `/parse fight last` or `/parse fight <number>` | Shows the last fight that ended, or one fight by its number, until you choose again or it is no longer kept. |
| `/parse fights` | Lists the fights kept in your chat log: number, name, length and damage dealt. |
| `/parse detail` | Opens the Breakdown window on yourself, or closes it. |
| `/parse detail <name>` | Opens it on someone else. The start of a name is enough when only one person's name starts that way. |
| `/parse send party`, `/parse send ls` or `/parse send ls2` | Shows one line of results in your log, to send to your party or linkshell. See [Sending to chat](#sending-to-chat). |
| `/parse send confirm` | Sends that line. It must follow within 30 seconds. |
| `/parse export [csv\|json] [overall\|current\|last\|<number>]` | Writes the results to a file. CSV and what is shown unless you say otherwise. See [Export](#export). |
| `/parse test` | Turns a preview with 18 made-up people on or off. |
| `/parse test on` or `/parse test off` | Turns the preview on or off. |
| `/parse test 6` | Previews a chosen number of people (1–18). |
| `/parse clear` | Clears what was recorded and gets ready for a new fight. Also starts recording again. |
| `/parse start` or `/parse reset` | The same as clear. |
| `/parse pause` | Pauses recording and the fight clock, or starts them again. |
| `/parse resume` | Carries on the fight, leaving out the time spent paused. |
| `/parse report` | Prints totals, DPS and observed hit rates in your own chat log. |
| `/parse report detail` | Also prints each person's damage by kind. |
| `/parse status` | The same as report, with technical details. |
| `/parse capture <name>` | Starts a **new fight** and a diagnostic capture (see [Diagnostic capture](#diagnostic-capture)). |
| `/parse capture off` | Closes the capture. Live recording goes on. |
| `/parse restore` | Brings back the totals and fights of your last log. See [The log](#the-log). |
| `/parse history` | Lists your logs in your chat log, newest first, numbered. See [History](#history). |
| `/parse history <number>` | Shows that log in place of the live figures, marked HISTORY. |
| `/parse history off` | Goes back to the live figures. |
| `/parse log` | Turns **Keep A Log** on or off. `/parse log on` and `/parse log off` choose. See [The log](#the-log). |
| `/parse wsprofile <id> <base TP> <Store TP %> <attempts>` | Saves a TP profile for a physical weaponskill (ID 1–191), for a controlled test. See [Weaponskill hits from TP](#weaponskill-hits-from-tp-experimental). |
| `/parse wsprofile off` | Removes the TP profiles, without clearing recorded combat. |
| `/parse exp` | Turns the experience-per-hour line under the minimal view on or off. `/parse exp on` and `/parse exp off` choose. See [Experience per hour](#experience-per-hour). |
| `/parse exp reset` | Starts the experience-per-hour rate again from nothing. |
| `/parse job off`, `icon`, `text` or `both` | Chooses how each person's job is shown beside their name (see [Jobs](#jobs)). `both` is Icon And Text. |
| `/parse job main` or `/parse job sub` | Shows the main job alone, or the main and support jobs. |

### Fights

What the windows show by default is **everything since you last cleared** (`/parse clear`), as before:
the overall totals. Changing zone or logging out pauses recording; use `/parse start` for a fresh start,
or `/parse resume` to keep adding across zones on purpose.

Beside that, parse splits what it records into **fights** on its own, so you can look at one:

- A fight starts with the first damage between your side and a monster while none is going on.
  Healing alone does not start one, but healing during a fight belongs to it.
- It ends when no one has fought for **Fight Ends After** seconds (30 to start with), when every
  monster in it has been reported defeated, or when recording is paused, you change zone, or you clear.
- Each fight is named after the monster that took the most damage, with "+2" when two others were in
  it too ("Greater Colibri +2"), and numbered from 1 after each clear.
- Its length runs from its first blow to its last, so its DPS is over the fighting alone.
- The last **Fights Kept** fights that have ended (20 to start with) are kept, the oldest dropped.
- **Showing** (the Fights tab), or `/parse fight`, chooses what the windows show: Overall, Current
  Fight (the one going on, or the last one when none is), or one fight by its number. Overall and
  Current Fight are saved; a fight chosen by number is only until you choose again, and goes back to
  Overall when it is no longer kept or you clear. When a fight is shown, every view says which (its
  number and name), so it is never taken for the overall totals.
- Splitting into fights never changes the overall totals.

### Measures

**Measure** (the Fights tab, General, or `/parse measure`) chooses what every view counts:

| Measure | What it counts |
|---|---|
| **Damage** | Damage dealt to monsters by your side, as always. The default. |
| **Damage Taken** | Recognised damage monsters did to you, your party and alliance, trusts, pets and fellows: melee, ranged, weaponskills and TP moves, spells, additional effects, and a monster's counters, spikes and retaliation when you hit it. Each person's row is the one who was hit. The full window also shows the monster's misses and what was avoided (shadows, parries, anticipation, dodges, counters, resisted spells), which are not damage. |
| **Healing** | HP your side restored to your side: cures, curaga, waltzes, chakra, blue magic heals, and pets' healing such as Healing Breath and Healing Ruby, each target of an area heal counted. Each person's row is the healer. A cure counts the HP **actually restored**: the server sends that, not the cure's full power, so overcure cannot be shown. Potions and other items are not seen, and nor are Regen and other HP over time. |
| **Skillchains And Bursts** | Skillchain and magic burst damage alone, the share and DPS over those alone. Skillchains are counted here whatever Include Skillchains says. |

Share and per second mean the same for every measure. Hit rates and the weaponskill and magic columns
mean something for Damage alone, so the other measures leave them out. The Unknown count in the full
window is always about damage dealt.

## The full view

The full view is the **Full Window** theme: a window with a table. Choose it with **Theme** in the
settings, or `/parse theme full`.

- You can resize it: drag an edge or its bottom-right corner. Its size is saved for your character.
- The results table fills the window. It has a fixed header row and a scroll bar. Use the mouse wheel
  over it, or drag the scroll bar.
- The window has no "New encounter" or "Pause" buttons. Use `/parse clear` and `/parse pause`.
- Click a row to open that person's [Breakdown](#the-breakdown-window).

### Choosing columns

Click the **cog icon at the top right** of the Parse window to choose your columns.

- Tick or untick **Actor, Damage, Share, DPS, Melee, Ranged, Magic Damage, WS Count, WS Hit % (TP),
  WS TP Unknown, Magic Land %, Magic Resists, Job**. Job is last and hidden to start; it shows each
  person's job as the **Job** setting says, and as words while that is Off (see [Jobs](#jobs)).
- Use **Up/Down** to set their order from left to right.
- Changes show at once, and are saved for your character, including across reloads.
- Hidden columns stay in the list, so you can bring them back or move them.
- **Reset columns** goes back to the original six columns, with the other columns hidden.
- The same list is under **Full View → Columns** in `/parse config`.
- If every column is hidden, the cog button stays, so you can bring them back.
- The live view and the test preview use the same choices.
- These settings never change the recorded combat or the reports.

### Column widths

**Every column can be resized**: drag the lines between the column headings (including the right
edge of the last column).

- Widths are kept across addon reloads and game restarts, in Ashita's `config/imgui.ini`. They are
  shared window settings, not part of a capture or of your character's Parse settings.
- The starting widths apply only when no layout has been saved yet.
- Turning the preview on or off, or starting a new fight, does not reset them.
- Each order of visible columns keeps its own widths, so a width cannot end up on a different column
  after you change the order. A new order starts with the default widths. Going back to an order you
  used before brings back its widths.
- If the columns are wider than the window, a scroll bar across the bottom lets you reach them.

### Height

In `/parse config` → **Full View**, **Visible Rows (preset)** (1–18, default 12) changes the height
quickly. You can then resize freely. Neither resizing nor the preset leaves out lower-ranked people:
you can scroll to every row, including separate pets. There is also a test-preview button in the
settings.

## The minimal view

The minimal view is the default. It has **no background, border, shadow, title, column headings, grid or
buttons**: only words over the game, with a dark edge round them so you can read them.

- It shows the top six people by damage recorded, with rank numbers.
- The default figures are **share / damage / DPS**.
- A summary at the top shows the total damage, the fight's length (minutes and seconds) and whether it
  is paused.
- A `+N more` line counts the people not shown. Turn the mouse wheel over the view to scroll through
  them a row at a time (on a locked view too; the camera does not zoom while the mouse is over it);
  scrolled, the line counts those above as well: `+2 above  /  +10 more`. Shares are still of the whole fight, not just the rows
  shown.
- Your own row is in **Your Row Colour** (gold to start), so you can find yourself. With **Combine Pets**
  on, your pet's damage is in your row; with it off, only your row is coloured, not your pet's.
- Once you gain experience, a last line gives your level, what is left to the next and how much you
  are gaining an hour (see [Experience per hour](#experience-per-hour)).

### Experience per hour

At the very bottom of the minimal view, in every look but Full Window, a small, quiet line like
`Lv 62`, `8,560 to next`, `12,400 EXP/h` gives your level, the experience left to the next, and the
experience and limit points you have gained an hour, over the last hour. The three are spread over the
view's width: the level at the left, the rate at the right. While limit points are being
earned, what is left is to the next merit point (`3,200 to merit`). In Ticker it is a second line under
the ticker.

- It shows only once you have gained something since parse was loaded, so nothing new shows when you
  are not gaining experience. After a reload it carries on from the log (see
  [Restoring after a reload](#restoring-after-a-reload)).
- It is counted from the server's messages of your own gains, whatever the recording is doing: paused,
  cleared or hidden, the rate goes on. `/parse clear` does not start it again; `/parse exp reset` does.
- Until a minute has gone by since the first gain, the gains are taken over a minute, so one kill does
  not read as a great rate. Gains more than an hour old drop out.
- It never keeps an empty view on screen when **Hide when empty** is on.
- The test preview and organizing show a made-up line, so you can see where it goes.
- **Exp Per Hour** on the Minimal tab (on to start), or `/parse exp`, turns it on or off.

### Themes

**Theme**, at the top of the General tab (and on the Minimal tab), chooses how the list looks.
`/parse theme <name>` chooses one too.

| Theme | Name for `/parse theme` | What it looks like |
|---|---|---|
| **Hierarchy** | `hierarchy` | The default. A header with the total, "DAMAGE" and the time, a thin line under it, then a row for each person. |
| **Underline Bars** | `underline` | The same rows with a thin bar under each, as long as that person's damage against the top person's. No line under the header. |
| **Smoke Bars** | `bars` | A soft dark bar behind each row, as long as that person's damage against the top person's. **Bar Opacity** sets how dark. Yours is dark gold. |
| **Ticker** | `ticker` | Everyone on one line: the total and the time, then each name with one figure. |
| **Plain** | `plain` | The minimal view as it was before themes: every figure the same size and colour. |
| **Full Window** | `full` | The full view: a window with a table (see [The full view](#the-full-view)). |

In Hierarchy, Underline Bars and Smoke Bars:

- Names and DPS are the main figures, in full-size bright text. The other figures are a little smaller
  and quieter. DPS is always the last column, with a small "/s".
- Rank numbers are small and dim, in a column of their own.
- Numbers have thousands separators (131,480), unless **Compact Numbers** is on.
- Your name, DPS and bar are in Your Row Colour.

In Ticker:

- The total is always short (546.8K).
- Each name has one figure after it: Share if it is on, otherwise DPS, otherwise Damage, otherwise none.
- Names take the room they need; Name Width does not apply.

`/parse minimal` goes between Full Window and the minimal look you used last. If you used the minimal
view before themes came in (version 0.8), it is now Hierarchy; if you used the full view, it stays Full
Window.

### Minimal settings

In `/parse config` → **Minimal** you can change:

- the theme, **Your Row Colour** and, with Smoke Bars, **Bar Opacity** (20–80%, 50% to start);
- the text opacity (20–100%), the number of rows (1–18), the font size (10–18 pixels), the name
  column's width (60–220 at 12 pixels) and the space between rows (0–6 pixels);
- the font: choose one from **Windows Fonts**, or keep **Theme Font**. If a font is missing or cannot
  be loaded, the theme font is used. The font choice is saved for your character. It does not change
  the full view or the settings window;
- what shows: the fight summary, damage share, damage total, DPS, rank numbers, short K/M numbers, the
  count of people not shown, the experience per hour, and hiding when empty;
- extra columns: **Melee** and **Ranged** hit rates, **Magic Damage**, **WS Count**, **WS Hit % (TP)**,
  **WS TP Unknown**, **Magic Land %** and **Magic Resists**. These are the same numbers as in the full
  view, but which ones show is saved separately.

More about the minimal view:

- The dark edge round all the text is Winxi Theme's **Text Outline** (set in wxi, Game Windows), shared
  by every addon. It fades with the text opacity.
- Widths grow and shrink with the font size.
- WS Hit % (TP) still needs the experimental weaponskill TP profile.
- A rate that cannot be worked out shows `--`.
- Short K/M numbers apply to magic damage too.
- People stay sorted by total damage. Names always show. Each number column can be hidden on its own.
- The TEST and PAUSED labels stay even with the summary off.
- In the test preview, and while organizing, the fourth person stands in for you, so you can see Your
  Row Colour.

### Moving it

- While it is unlocked, drag the text to move it.
- **Lock Window** lets the mouse click through to the game. Unlock it in the settings to move it again.
- **Grow From** chooses the corner that stays where it is as people come and go: Top Left (to start)
  grows down and to the right; Bottom Left or Bottom Right holds the bottom edge still, so the view
  grows upwards.
- The minimal view keeps its own position and saves its settings for each character.
- It follows the same hiding rules as the full window, and never changes the recording.
- Every theme but Full Window keeps the same position, settings and lock.
- Diagnostics and column editing stay in the settings or the full view.

## The Breakdown window

One person's results by ability, for the measure and fight shown: each ability by name, how much,
its part of that person's total, how many times, the average of those that landed, the highest, the
misses and the critical hits (and for Damage Taken, what was avoided). A line above gives their total,
share and per second; a dropdown at the top chooses someone else.

Open it with `/parse detail` (yourself) or `/parse detail <name>`, by clicking a row of the full
window, or by clicking a row of a minimal look while it is not locked (locked, clicks go through to the
game). It follows the live figures, and keeps its place for each character. With Combine Pets on, a
pet's abilities are in its owner's list, and the same ability of owner and pet is one line.

## Jobs

**Job** (General, Off to start; `/parse job`) shows each person's job beside their name, in every view:
**Icon**, **Text**, or **Icon And Text**. **Job Shown** (General, shown once Job is on) chooses **Main And
Sub** ("WAR/NIN", the default) or **Main Only** ("WAR").

- In the minimal looks and Plain the job sits between the rank and the name, small and dim like the rank
  numbers; the names stay in a column. The Ticker puts it before each name. The full window has its own
  **Job** column (see [Choosing columns](#choosing-columns)). Hover Details and the Breakdown window write
  it after the name.
- With Icon and Main And Sub the support job's icon is drawn smaller after the main one.
- Only you, your party and alliance, and trusts have a job: the game says theirs. Pets, monsters and
  people outside your party show none. A job not yet known (someone in another zone, or just joined) is
  shown once it is, and a job change shows at the next blow.
- **Icons do not come with parse.** It looks for PNG files named after each job (`war.png`, `mnk.png`,
  ...) in `addons/parse/assets/jobs/`, then in `addons/phxpresence/assets/jobs/`, if you have that addon;
  the first folder with any is used. A job with no icon is written in words instead, so Icon never leaves
  it blank.
- The History tab's **Job** column gives your job in each log (logs from before 0.10.0 show none).

## Hover Details

Rest the mouse on a person's row, in the full window or any minimal look, and after a quarter second a
small tooltip lists everything recorded for them in what is shown (overall or the fight shown),
whatever the Measure: their damage, share, per second and highest hit with its name; melee and ranged
with hit and critical rates; weapon skills (damage, count, average, highest); magic with its land rate
and resists; magic bursts and skillchains; abilities and, with Combine Pets, their pets' part; their
biggest abilities by name; damage taken, with what missed them and what they avoided; and healing, with
the biggest heal. Anything that is zero is left out. A fight shown, and test data, are named at the
foot. It follows Winxi Theme's tooltip look (and its switch), in the Minimal font over a minimal view.

It works on a locked minimal view too, where the mouse otherwise goes through to the game. It does not
show while a mouse button is held or another window is under the mouse. Turn it off with **Hover
Details** in General.

## Sending to chat

`/parse send party` (or `ls`, `ls2`) makes one line of what is shown, for the measure and the fight or
overall, and shows it in your own log first:

```text
parse Greater Colibri 3:00 546.8K: Aldric 24% 730/s, Brigid 22% 661/s, Caelum 18% 547/s
```

It holds the name of the fight (or "overall"), its length, the total, and the top five people with
their share and per second, as many as fit in 100 characters, in plain letters only. With **Ask Before
Sending** on (the start), it is sent only by `/parse send confirm` within 30 seconds; any other `/parse`
command, or the time passing, drops it. With it off, it is sent at once. The test preview is never sent.

## Export

`/parse export` writes what is shown (overall or the fight shown) to a file in the addon's `exports`
folder, named like `parse-20261123-201500-overall.csv` or `...-fight3.csv`, and says where in your log.
`/parse export json` writes JSON instead, and a last word chooses another than what is shown:
`overall`, `current`, `last` or a fight's number. A file is never written over. The Fights tab has an
Export button for each. The test preview is never exported.

The file holds damage dealt, damage taken and healing alike, one row for each person and ability, with
the columns `fight, ledger, person, category, ability, damage, count, hits, misses, criticals,
highest`. ledger is `dealt`, `taken` or `healing`; Combine Pets and Include Skillchains are as you
have them set. The JSON has the same, grouped by ledger and person, with the fight's number, name and
length.

## Preview (test data)

Use `/parse test` to open the window with **18 made-up people**, with varied damage, hit rates, spells,
weaponskills and skillchains. `/parse test 6` shows a smaller party.

- The header clearly says **TEST / Dummy data**. The preview is labelled TEST in either view.
- The preview is the same every time. It uses a sample fight of 180 seconds, and is not saved between
  reloads.
- **Live recording, and any capture, go on unchanged** behind the preview. Turn the preview off to see
  your live totals again.
- Clear, reset, pause, resume and starting a new capture do not work while the preview is on. Turn the
  preview off first.
- Reports made during the preview are marked `[TEST]`.
- The pet and skillchain settings work on the sample data too. Showing pets separately adds pet rows
  without reducing the number of people.
- It has damage taken and healing too, and three made-up fights to choose with Showing or
  `/parse fight`, so the measures, the fights and the Breakdown window can be tried without fighting.
  Sending and export refuse it.

To preview the themes without fighting:

```text
/parse test 6
/parse theme hierarchy
/parse theme ticker
```

Go back to live data with `/parse test off`, and to the full view with `/parse theme full` (or
`/parse minimal off`).

Organize, on wxi's Organize tab, shows the window in use (the full view, or the minimal view in its
theme) with six of the preview's made-up people, marked TEST, so it can be dragged into place. It
is only drawn: reports, the encounter and captures stay live.

## Settings tabs

- **General**: the theme, the measure, Hover Details, Job and Job Shown, pet grouping, skillchains, test preview, fading and
  hiding rules.
- **Full View**: the window's row-height preset, and which columns the full table shows, and in what
  order.
- **Minimal**: the theme, Your Row Colour and Bar Opacity, and the minimal view's layout, text, which
  numbers show, and the click-through lock.
- **Fights**: Measure, Showing, Fight Ends After, Fights Kept, Ask Before Sending, Export CSV and
  Export JSON, Keep A Log and Keep Logs For.
- **History**: your logs listed and compared, and a log shown in place of the live figures (see
  [History](#history)).
- **Accuracy**: what the magic and weaponskill accuracy numbers mean, how to use the experimental TP
  profile, and the saved profiles.
- **Diagnostics**: a status report, the last error, and counts of messages parse did not recognise.

There is no Winxi Theme tab in Parse's settings. The full view still follows the Winxi theme you have
set, and your theme settings are not changed. The minimal view keeps its own see-through look.

## What the numbers mean

"Recognised" below means parse knows what that kind of server message is. parse only counts what it
recognises.

| Number | What it is |
|---|---|
| **Damage** | Recognised damage dealt to monsters by you, your current party or alliance, trusts, pets and fellows. Players outside your party and alliance are not counted. |
| **Share** | Each person's share of the damage recorded. It does not claim to cover all the damage actually dealt. |
| **DPS** | Damage divided by the **same fight time for everyone**. The clock starts at the first recognised event, includes idle time after it, and leaves out pauses. A new fight has no time until the first event. With no time yet, DPS is `--`. |
| **Melee** | Hit rate of auto-attacks, plus accepted weaponskill hits worked out from TP (see below). |
| **Ranged** | Recognised ranged hits divided by hits plus misses. |
| **Magic Damage** | (optional column) Recognised spell damage plus magic burst damage. |
| **WS Count** | The number of recognised weaponskills used. |
| **WS Hit % (TP)** | Estimated weaponskill hits that landed, out of the attempts set in the profile. |
| **WS TP Unknown** | Your weaponskills that the TP tracker could not use. |
| **Magic Land %** | Spells that landed, out of spells that landed plus spells reported as resisted. |
| **Magic Resists** | The count of resists the server reported. |

More detail on each:

- **Damage sources** counted: melee, ranged, weaponskill, spell, magic burst, ability, pet ability,
  skillchain, additional effect, counter, spikes and retaliation. Each one is listed on purpose, rather
  than counting every number as damage. Healing, statuses, interrupted or started actions and unknown
  results must not add to damage.
- **Magic Damage**: turn it on with **cog → Magic Damage**. It is part of total damage, not extra
  damage added on top. It leaves out normal weaponskill, skillchain, additional effect and pet ability
  damage. It is not a full list of every kind of magic damage in FFXI.
- **Melee**: `(auto-attack hits + accepted TP-inferred WS hits) / (auto-attack hits and misses +
  accepted TP-inferred WS hits and misses)`. Critical hits count as hits.
  - With weaponskill TP profiles on, this is a **mix of seen and estimated hits**.
  - A missing or rejected weaponskill never adds guessed misses.
  - A weaponskill's damage is not also counted as an extra melee hit.
  - For an auto-attack-only test, turn off the profiles and clear the parser. Turning off the
    profiles alone keeps the earlier estimates.
- **Ranged**: no weaponskill estimates are added.
- Melee and Ranged are not the game's own Accuracy stat. Shadows, parries and anticipation are left
  out of both. `0%` means there were attacks but no hits. `--` means there were no attacks to count.
- **WS Count**: one weaponskill counts once, however many targets it hits (area of effect) or however
  many strikes are worked out. It includes recognised misses of the whole weaponskill. Cancelled or
  unrecognised actions are not guessed as attempts.
- **WS Hit % (TP)**: only for your own weaponskills with an accepted TP reading. It is **not** the
  percentage of weaponskills that did damage.
- **WS TP Unknown**: includes missing profiles, missing or out-of-date TP, unclear TP returns, and
  readings spoiled by other events. Other players' TP is not tracked.
- **Magic Land %**: spells that landed divided by landed plus resisted, including the enfeebling
  results parse supports.
  - Damage spells and magic bursts count as landed even if partly resisted.
  - Normal, complete and Immunobreak resist messages count as resists.
  - "No effect" messages are left out.
  - Healing and unsupported support spells are not counted.
  - This is the **seen land rate of spells**, not the Magic Accuracy stat and not the rate of
    unresisted damage.
- **Magic Resists**: the count of resists the server reported, not estimates from low damage.

### Grouping and names

- **Grouping**: in the settings you can combine pets with their owners, and include or leave out
  skillchain damage. A skillchain belongs to the person who closed it. No made-up short names are
  created. These settings change only the view, not what was recorded.
- **Names**: names are only labels. Behind them, parse tells people and monsters apart by the zone
  visit and the server's ID for them, shown as `zone-epoch:server-ID`. ("Zone epoch" means one visit to
  a zone.)
  - Monsters with the same name are still counted as separate targets.
  - An owner and a pet with the same name are not mixed up.
  - If the server reuses the *same ID within one zone visit*, parse does not see it as a new monster.
    Start a new fight when this matters.

Each person's damage by ability, by name, is in the [Breakdown window](#the-breakdown-window), and by
kind with `/parse report detail`. Filtering by target is not shown yet. An area-of-effect action counts
each target it hits, so event counts are **not counts of casts**.

## Weaponskill hits from TP (experimental)

This feature is **off unless you set it up, and only for your own character**. It is not a hit counter
for the whole alliance. Turn on the optional **WS Count**, **WS Hit % (TP)** and **WS TP Unknown**
columns with the cog. The test preview includes made-up weaponskill and spell-land numbers, without
touching your live records.

The idea: after a weaponskill, the TP you get back depends on how many of its hits landed. If you tell
parse exactly how much TP each hit gives back, it can work out how many hits landed.

Set up each physical weaponskill with:

```text
/parse wsprofile <WS ID> <first-hit TP after Store TP> <total Store TP percent> <known attempted hits>
```

For example, **if** a controlled setup really gives 120 TP back for the first hit, has no Store TP and
four hits, `/parse wsprofile 80 120 0 4` describes it. These are made-up values, not defaults for
weaponskill 80.

- Measure the first-hit TP with a known single-hit weaponskill, using the same weapon, delay and
  weaponskill gear, with no extra attacks.
- Include every source of Store TP in the percentage.
- Do not guess this profile from average damage.
- Profiles are saved for each character. You can see and remove them in `/parse config` →
  **Accuracy / experimental WS TP**.

For one full-TP strike and N−1 more attempts, parse checks **both** the case where the first hit lands
and the case where it misses. It matches the whole-number TP you get back to:

```text
(first hit landed ? calibrated first-hit TP : 0)
  + floor(additional landed hits × 10 × (1 + Store TP / 100))
```

A reading is accepted only when exactly one number of landed hits fits. In the example, 140 TP means
three hits landed and one missed. That reading **depends on the profile being right**:

- The attempt count must be exact. There must be **no Double, Triple or Quadruple Attack or other extra
  attacks**, and no Save TP, Conserve TP, kept TP, weaponskill bonus TP or hidden TP source. parse
  cannot read every one of these from the game, so it cannot check them all itself.
- Only one known melee weapon is supported. Dual wield, hand-to-hand, ranged weaponskills and unknown
  weapons are left out. A grip (weapon skill 0) is allowed. WAR, THF, BLU, RNG, DRG and DNC, as main or
  support job, are left out to be safe, because they can give extra attacks or Conserve TP, even at
  levels where the trait may not apply yet.
- The weaponskill must have started within the last five seconds. Your gear must not change from the
  start until the TP reading. So swapping gear back at once can make a sample be rejected.
- Known buffs that change TP or extra attacks are left out. These include Sekkanoki, Meikyo Shisui,
  Regain, the rolls that matter, aftermath, and charge or flourish effects. Hidden or unsupported
  effects are still up to you to avoid when you set up a controlled test.
- A new TP update must arrive after the weaponskill, within two seconds. It must then stay the same
  for 0.4 seconds, with no other action involving you, HP change, gear change or death that would
  spoil it. Missing, old, unclear or off-profile TP is counted as **unknown**.
- Area-of-effect and multi-target weaponskills, and hits that did zero or absorbed damage, are left
  out. If a death message comes just before the result, or while waiting, the killing blow is
  rejected, so strikes that never happened are not called misses. This matching is still a best guess:
  late or missing messages can hide problems.
- Pausing, clearing, changing zone, changing a profile or setting, and starting or closing a capture
  all cancel a reading in progress. A paused parser does not add estimated hits. Clear also resets the
  estimates.

**This does not guess damage.** Spell resists are counted only from the server's resist messages.
Partial resists are not guessed from low damage. Before you compare estimated weaponskill hit rates,
record controlled samples and compare known TP returns.

## Accuracy and limits

This first version has been tested only against made-up data. It is **not proven accurate in live
play**. Compare a short live capture against combat results you know before you use it to test gear.

- Damage comes from the server's action messages. The TP feature also reads TP updates and death
  messages.
- Not done yet: damage over time ticks, HP over time (Regen), defence rates beyond the misses and
  avoided outcomes in Damage Taken, buff-based test sorting, enmity, and matching kills and overkill. The damage shown is what the server
  reported, not the monster HP actually removed.
- Extra HP or MP drain effects are not added to a hit's damage, because they may already be part of
  that hit. Recognised HP-drain spells and abilities are included.
- Only what the server sends to your game can be measured. Events that were missing, out of range, or
  about characters that could not be identified cannot be rebuilt.
- parse is careful about what it counts. Unknown messages show as `category:part:message` counts in
  the Diagnostics tab. Many are harmless support effects. Some may point to damage parse does not
  support yet.
- Your party and who owns which pet are checked at each action. Members who have left, and pets whose
  owner cannot be found at that moment, are not credited later. If a pet changes owner during a fight,
  it is not split. Start a new fight for tests with charm or changes of owner.
- Messages the server sent twice are dropped by comparing each one with the batch of messages just
  before it. This does not catch every repeat.
- Totals and fights are kept in memory; with **Keep A Log** on they come back after a reload (see
  [The log](#the-log)), and every earlier time you played can be looked back at in the History tab
  (see [History](#history)). `/parse export` keeps a copy to read elsewhere.

## The log

With **Keep A Log** on (Fights tab, under Sharing; on to start; `/parse log on|off`), parse writes
every combat message it reads to a file, as it came from the server:

- The files are in `addons/parse/logs`, named `parse-<date>-<time>-<name>.txt` after when the first
  fight of that time playing began and whose it is (`parse-20261126-201500-Aldric.txt`). Each time
  parse loads makes a new one; nothing fought, no file.
- Nothing in a log is worked out. Each line is one message with the time it came and the name and
  kind of everyone in it, and the pauses, clears, defeats and zone changes between; totals, fights and
  rates are made from it afterwards. It is the format of a diagnostic capture, so the same tools read
  it.
- Your experience and limit point gains are written to it too, so the experience-per-hour line can
  carry on after a reload.
- What has been read reaches the file within five seconds, and at once on a pause or a zone change.
- Combat messages received while paused are left out, as they are from the totals; gains are not.
- **Keep Logs For** (under Keep A Log: Always, 1 Week, 1 Month, 3 Months or 1 Year; Always to start)
  removes the logs older than that the next time parse loads, never at the moment you choose it. Only files named
  as parse names its logs are removed, and never the one being written. An evening of fighting is a
  few megabytes.

### Restoring after a reload

When parse loads (an addon reload, or the game started again) and your last log ended within ten
minutes, parse reads it back: the totals, the fights kept and the clock are as they were, and a line
in your chat log says so.

- What comes back is what was showing: everything since the last clear.
- The time between the log's end and the reload is left out of the clock and out of the fight's
  length. The fight going on at the reload carries on as one fight if its last blow was less than
  **Fight Ends After** before parse came back; otherwise it ends at its last blow, as it would have.
- If recording was paused when the log ended, it is paused still. If the game closed without warning,
  the log is restored the same way, up to its last line.
- The log is carried on in the same file. After the PC has been restarted, or where the old log's
  last line was cut short, a new file is begun instead.
- `/parse restore` does the same for your last log however old it is. It works once each time parse
  loads, and replaces anything recorded since.
- `/parse clear` starts afresh, as ever. A log of another character's is never restored: only your
  own logs are looked at, by their names.
- The experience-per-hour line carries on with the gains of the last hour in the log, from before the
  last clear too (a clear never started it again). Where you have already gained something since
  parse loaded, it is left as it is.

Logs contain **character names and the raw combat data from the server**. Keep them private.

## History

The **History** tab lists your logs, one row for each time you played, newest first:

| Column | What it is |
|---|---|
| **Compare** | Tick two rows to compare them (see below). |
| **Date** | When the log began. |
| **Job** | Your job (main and support) in it, the last it gave; empty in a log from before jobs were kept. |
| **Zone** | The first zone in it, with "+2" when two others came after. |
| **Length** | The time fought, as the parser's clock counts it: pauses and the time away at a reload left out. |
| **Fights** | How many fights it holds. |
| **Party Damage** | Everyone's damage dealt. |
| **My DPS** | Your damage (your pet's in it) over the length. |
| **Hit %** | Your melee hit rate, as the Melee column works it out. |
| **WS Avg** | Your weaponskills' average damage. |
| **Exp/h** | Experience and limit points gained an hour of play (the time the log covers, an hour's rate at least a minute). `--` where nothing was gained. |

- Each log is read whole, clears and all: a clear in it ends the fight going on, and nothing before it
  is lost.
- The first time, the tab reads the logs one each frame, saying how many are left, so opening it never
  holds the game up for long. What it works out is kept in `logs/history.idx`, so later it reads only
  the logs that are new or have grown. **Refresh** reads the folder again, the log being written too.
- With logs of more than one character, **Character** chooses whose are listed.
- **Click a row** to look back at that log: every view shows it in place of the live figures, marked
  **HISTORY** where the preview says TEST, with its totals, all its fights to choose with Showing or
  `/parse fight`, the measures, the Breakdown window, Hover Details, `/parse report` and Export
  (its files are named `...-history-overall.csv`). Click it again, or **Back To Live**, or
  `/parse history off`, to go back.
- **Live recording, the log and any capture go on unchanged** behind it. Clear, pause, resume, a new
  capture and a restore do not work while a log is shown, and it is never sent to chat. The test
  preview and a log shown never go together: turning one on turns the other off.
- `/parse history` lists the logs in your chat log, numbered as in the tab (with the Character chosen
  there), and `/parse history <number>` shows one. Listing reads every log not yet read first, which
  may take a moment the first time.
- **Compare**, under the list, puts the two rows ticked side by side, the older as A, with the
  difference B less A: Length, Party Damage, My Damage, My DPS, Hit % (in points), WS Count, WS Avg,
  Highest Hit, Damage Taken and Exp/h.
- The figures use **Fight Ends After** as it is to start (30 seconds) and pets with their owners,
  whatever the settings say, so every log is counted alike.

## Diagnostic capture

If you are asked to send a capture, make one like this:

- `/parse capture test_01` creates `addons/parse/captures/test_01.txt`. Names may use only letters,
  numbers, underscores and hyphens. Existing files are never overwritten.
- Starting a capture resets the current fight.
- `/parse capture off` (or unloading the addon) closes it. Closing the capture does not pause live
  recording.
- Messages received while paused are left out.

Captures contain **character names and the raw combat data from the server**. Keep them private. Use
them for short diagnostic sessions, not for benchmarks.
