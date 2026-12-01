# Changelog

## 0.25.0

- The info panel's tooltips share one layout: a title, then facts in two columns with the labels dimmed, then sections under a line with a dimmed heading. The day icon reads Firesday, then Element Fire. The weather reads its name, then Element and Strength (Element None for clear skies, sunshine, clouds and fog). Its forecast is a section, Forecast for the zone, with a row for each day and the chances in columns, likeliest first, so the percentages line up; a zone whose weather never changes has one line. The calendar's moon and next day are Moon and Next Day rows. The timetable's title is the zone's name, with Sub-zone under it, then Ships and airships as a section, the nearest port as Nearest or Here above the table. Before, they were lines like Zone: Port Jeuno and Nearest: Jeuno, with blank lines between the parts.
- The timers under the calendar are three columns: the name, what is left, and the day and time it ends, dimmed. Ready is in the theme's tooltip border colour. The Assault Tags show their count after the name, Assault Tags (2 of 3), and the next tag's wait in the column.
- Waits are written in their two largest units, the same in the tooltip and `/winchat timers`: 2d 4h, 1d, 4h 12m, 1h, 12m, under 1m. Before, they read 2d 4:12 and 4:12:30. The next day reads Iceday in 23m, not Iceday in 23 Earth minutes.
- The two Mine Shaft #2716 timers are named like the other ENMs: Mine Shaft #2716 Lever is Mine Shaft #2716 (Lever) ENM, and Mine Shaft #2716 Dial is Mine Shaft #2716 (Dial) ENM. `/winchat timers set lever` and `set dial` find them as before; `set mine` lists both.
- Tests: infopanel_timers_check is in `tests/run.sh`.

- The info panel can have a second panel on the other side of the chat: Second Panel, in Info Panel > Panel, off to begin with. With Anchor at Bottom it sits over the chat; at Top, under it. Its three slots are set in a Second Panel section under Content; everything else is the first panel's. It shows only while Attach To Chat is on, and is left out where the screen has no room for it.
- The settings' sentences are shorter: one plain line each, in both the Settings and Info Panel tabs. No setting is gone and no saved value changes.
- Window Title is called Window 1 Title, beside Window 2 Title and Window 1 Rows.
- Input Over Info Panel is greyed while the info panel is off.
- Info Panel, Size And Place: Horizontal Offset and Vertical Offset are one row, Offset, and Position X and Position Y one row, Position: two numbers you type, across and down, as every winxi addon's Position. They were sliders thousands of pixels long.
- Info Panel, Content: EXP Per Hour's Begin Again is Reset EXP Per Hour, with a Reset button. Add Data is a dropdown like every other, with no tooltips on its fields.
- Info Panel, Icon Placement: Slot lists None, Left, Middle and Right. Hidden and Native did the same thing; a saved one reads None. After The Words and the two offsets are greyed while the icon has no slot.
- Resetting the settings, changing character and `/winchat clear` now also drop the lines winchat was still holding for uihook's copy, and skip what uihook had recorded before then, a half-written line included. A line from before the reset or the clear could come back into the emptied log.
- Auto Resize measures its rows in the font the log is drawn in. With Font at Theme Font, or a font file that failed to load, it measured in whatever font was current, so the box could be a row out.
- The history kept through `/addon reload winchat` (new in 0.24, not released before now) is safer. Each client and character has its own file, `handover_<process>_<character>.lua`, so two clients of one install no longer take or remove each other's. The file names the run of the game by when the process began as well as its id: Wine gives a game started again the same few ids, and a new run could take up an old run's history as its own. Closing the game writes a file that nothing reads; winchat now removes those the next time it loads, once ten minutes old, with the single `handover.lua` of 0.24. A file is read to a limit before it is parsed.
- Less work as messages arrive with two log windows: only the new message is sorted into the windows' kept lists, where every kept message was gone through again each time. The same messages are kept. Follow Game no longer makes a table of Activity defaults every frame.
- The linkshell pearls are saved only when they change, not on every area entered.
- Tests: chatbox_handover_check (the files, the run in the key, the sweep), chatbox_retention_check against a full scan with random messages, and the reset, clear and font cases in chatbox_ui_check. chatbox_links_check and chatbox_handover_check are in `tests/run.sh`.
- The title keeps the linkshell's name through a reload of winchat: Linkshell 1: Omgroom. The server names the pearls only as one is equipped and on entering an area, so after a reload the title said Linkshell 1 alone until then (seen since 0.24.0, whose title follows the game's chat mode from the moment winchat loads). The pearls' places are saved as they are heard of, with the game's process, and taken up again as winchat loads in that same run of the game.
- Window 2 As Tab: the tab not shown has a small gold dot after its name while something sent to it is unread, in place of the count, `(3)`. The tab is as wide with the dot as without, so the tabs no longer move as messages come. `/winchat status` still says how many.
- The timetable, two ports alike near: an airship's or a ferry's port is the nearest alone, over the barge's and the manaclipper's. In West Ronfaure it reads Nearest: San d'Oria, four rows; it named the barge's three landings too. With that port's lines all unticked, the barge or the manaclipper is the nearest.
- A simpler Settings tab, in seven sections that each fold up: General (Enable, Follow Game), Text (Font, Font Size, Timestamps with Dim Timestamps and Indent Wrapped Lines, Horizontal Padding, Vertical Padding), Windows (Window Title, Window 2 Title, Window 2 As Tab, and in WinXI Skin Window 1 Rows and Window 2 Rows), Typing (Auto-Translate with Controller Type and Navigation Sounds, Input Over Info Panel), Layout and Activity (WinXI Skin only), and Tooltips, folded to begin with. The winchat and Look sections are gone. Rows stay greyed while Enable is off, and under the switch they depend on.
- Replace Native Chat is called Follow Game. It is the same switch and the same saved mode.
- Activity is one set of settings for both windows: Auto Resize, Minimum Rows, Fade When Idle and Idle Time. Each window still grows, shrinks and fades on its own messages. Animate Resize, Resize Duration and Fade Duration are gone: resizing always animates, over 0.2 seconds, and fading out takes a second. A saved set for each window becomes Window 1's; Window 2's is dropped.
- Tab Style is gone: Window 2 As Tab always draws its tabs as Inside Strip did, in a strip across the box's top row, the count after a name in gold. Folder Tabs, Pills (with their badges) and Buttons are removed. A box left with fewer rows (Auto Resize, or the input bar over it) keeps the strip in its top row, and the text has the rows that remain, none in a box of one row; it drew Buttons above the frame. The expanded log's tabs are drawn as before. A saved Tab Style is dropped; `/winchat status` no longer names one.
- Placement and Position are gone. Reset Position (in Layout) puts the log back at the game default chat, with the input bar and second window; it is greyed while the log is already there. Dragging the log with Lock Window off still keeps its place.
- Replace Expanded Log is gone: winchat always draws the expanded log itself, and the game's own is still drawn in the Winxi frame where uihook cannot give the places of its tabs, scrollbar or rows. A saved Replace Expanded Log off is dropped.
- Left, Right, Top and Bottom Padding are two sliders: Horizontal Padding sets left and right, Vertical Padding top and bottom, 0 to 40 pixels as before. Saved paddings are made pairs once: the right takes the left's, the bottom the top's.
- The Tooltips tab is the Tooltips section of the Settings tab: Chat Tooltips and Tooltip Notes. The Shown For switches are gone: every kind is shown. Saved kinds are dropped. The tabs are Settings and Info Panel.
- The Info Panel tab has three sub-tabs where it had seven (General, Layout, Data, Window 2, Text, Timetable, Icons). Panel: Enable Info Panel with Anchor and Window 2 Panel under it; Size And Place (Attach To Chat with Horizontal Offset and Vertical Offset, or Position X and Position Y; Width, Height, Padding); Game Clock And Compass (Hide Game Clock, Hide Compass), usable with the panel off as before; Separators (Slot Separators, Separator Style, Separator Inset), folded to begin with; the status at the foot. Content: EXP Per Hour's Begin Again while a slot shows experience, then the Left, Middle and Right Data Slot sections (Data Format, Alignment, Relative Width, Add Data, Add Separator), Window 2 Panel's three slots in a section of their own while it is on, and Ships And Airships, both folded to begin with. Look: Text (Font, Font Size, Text Color), Icons (Icon Set, Icon Scale, Icon Offset, Weather Scale) and Icon Placement (a Day Icon and a Weather Icon sub-section: Slot, After The Words, Horizontal Offset, Vertical Offset), folded to begin with. Every setting is a described row; the labelled columns and the grey notes between them are gone. Width (0 = Chat Width) and Height (0 = Input Height) are Width and Height, their sliders reading Chat Width and Automatic at 0. Everything under Enable Info Panel is greyed while it is off, not hidden. The saved settings keep their keys.
- Window 2 Panel keeps only its own slots. Its width, height, padding, separators, offsets or position and icon placement were settings of its own; it now takes the first panel's. It is always attached to Window 2: at the first panel's offsets, or at none while the first is placed by Position X and Y. It places no day or weather icon itself (as its defaults had it); `{dayicon}` and `{weathericon}` in its slots still draw one. Attached panels still share one height, the first panel's Height now. Saved Window 2 layout settings are dropped as the settings load; its switch and slots are kept.
- The timetable puts the nearest port first. Every zone knows how many zone lines on foot it is from each port (the transports set's new near table, built from the server's zone lines, the ships' decks not walked). Within three, every shown line leaving from the nearest port is at the top, soonest first and marked, with `Nearest: Windurst` under the title (`Here: Windurst` in the port's own zone; two ports alike near are both named and both shown), then the soonest of the rest, at least two, four rows in all where there is room. Farther from any port, on board, or with every line of that port unticked, it is the next four to leave as before. infopanel_tooltips_check covers each case; test_build_transports the walk.
- Pickup timers under the calendar (the tooltip over the panel's time, day, date and moon): under a dim Timers heading, each wait known in two columns, its name and `Ready` or how long it has left with the day and time it ends (`in 2d 4:12  Sat 14:30`), the running ones first, soonest first. The ENMs (Spire of Holla, Dem, Mea and Vahzl, Monarch Linn, Shrouded Maw, Mine Shaft #2716's lever and dial, Bearclaw Pinnacle, Boneyard Gully: five days from picking up the key item), the Assault tags (Rytaal's stock of three, one back a day: `2 of 3, next in 5:12:00`), Limbus (20 hours from entering Temenos or Apollyon, as the Cosmo-Cleanse is taken), Dynamis (72 hours from entering, not begun again on going back in), the Shikaree letters and Uninvited Guests (to the next conquest tally) and the Imperial orders (to the next midnight in Japan). Started by a key item appearing or going (the key item lists the server sends on entering each area, and after a load or another character the first one heard, only noted), by the area entered, and by Justinius's events; corrected from what the NPCs' events say of the wait (Venessa, Morangeart, Ghebi Damomohe, Twinkbrix, Zebada, Jakaka, the four ENM timer NPCs by the ENM chosen, Rytaal, Sagheera), which also finds a pickup made while winchat was not loaded. Kept with each character's settings, saved as a wait changes. The waits and what tells of them are winxi's new timers set (tools/build_timers.py, read from the server's scripts and stopping where one no longer says what it read; winxi 102), read by winxi.infopanel.timers. Nothing is listed for a wait never seen.
- Pickup Timers (Info Panel, Content, a Timers section; on to begin with): off, the list under the calendar is hidden; the timers are still kept.
- `/winchat timers` lists the timers in the chat log; `/winchat timers set <name> <hours>` sets one to be ready in that many hours (0: now; the Assault tags: the stock full then), the name matched loosely (the candidates listed when several are alike); `/winchat timers clear <name|all>` forgets one or every one. infopanel_timers_check covers the set, the baseline, each start, every reader with the numbers the scripts send (another area's event of the same id passed over), the tags, the tally and midnight, the rows, the commands and a save; infopanel_tooltips_check the calendar's rows; chatbox_ui_check the setting, the packets through winchat, the saving and the commands; test_build_timers the build's checks. Not yet tried in game.
- Tests: chatbox_ui_check asserts the sections and their rows in order, the greying, both padding sliders, Reset Position, Follow Game, the settings saved before (Activity, paddings, Tab Style, Replace Expanded Log, tooltip kinds), the strip in a box of one row, the Info Panel's three sub-tabs with their sections and rows in order (names in Title Case, each with a sentence, no labelled columns or notes), Window 2 Panel's slots apart from the first's, a saved Window 2 panel reduced to its switch and slots, and the second panel drawn at the first's size, attached, with the first detached; chatbox_tabs_check the strip's layout, hit-test and drawing; chatbox_visibility_check the one set of Activity settings. Not yet tried in game.

## 0.24.0

- WinXI Skin: Window 1 Rows and Window 2 Rows at Automatic are the most lines the game's log window is set to, each window its own; it was ten. Ten still where uihook does not give the lines (before 1.76 on some clients). A number set is kept.
- Follow Game shows the game's lines: with the game's log set to eleven lines, the log is eleven rows of chat. It showed eight. Two causes. uihook published no lines on this client (fixed in uihook 1.76, which this needs for it), so winchat took as many rows as fit the game's window at Font Size, nine at 17; and Tab Style Inside Strip took one of them.
- Tab Style Inside Strip: the strip is a row of the box's own, added over the rows of chat, in Follow Game and WinXI Skin alike (Window 1 Rows is rows of chat). The box is a row taller than it was; its bottom stays where it is. The setting's sentence says so.
- Follow Game: never more rows than the game's most. The game counts one more for a moment as a line scrolls in, and the box would have grown and shrunk a row with each message.
- Dim Timestamps (under Timestamps, off to begin with): the times are drawn in the Winxi Theme's text colour at half strength instead of the colour their writer gave them, in the compact logs and the expanded log, so the names and words lead.
- Indent Wrapped Lines (under Timestamps, off to begin with): a message's later rows are wrapped narrower by its timestamp and a space and drawn that far in, as is a line with no timestamp that follows a stamped one in the same message; Chat Tooltips follow. Not where that would be half the log's width or more, and not in the expanded log, whose rows the game wraps.
- Tab Style Inside Strip: the strip has the log's own background (it was darker), and the tab shown has a 1 pixel line of the Highlight Color along its foot, stopping short of the tab's sides; it was filled with the Highlight Color.
- The history is kept through a reload of winchat: as it unloads its messages are written to `config/addons/winchat/handover.lua`, and as it loads again, in the same run of the game and on the same character, they are taken up and the file removed. A reload left only the game's ring of 100 lines, which is all the expanded log's fill and the compact log's scrollback then had. A file from another run or character is removed unread. tests/chatbox_log_check asserts it.
- The expanded log is filled to its top: the game gives a page of its own rows, spaced for its own font, and at a smaller Font Size they left the top of the box empty. winchat finds the game's topmost rows in its own history by their words (log.Anchor: the newest message holding the top row with the next two rows following it) and draws the lines older than them above (log.Older), wrapped as the compact log wraps, in their modes' colours, up to the tabs, for the tab's channel. Worked out again only as the game's rows, the history, the tab or the room change. Not on the Window 2 tab, nor where the rows are not found. tests/chatbox_log_check and chatbox_ui_check assert it.
- The expanded log's channel tabs are Tab Style Inside Strip's: with the log's rows winchat's, inline in a strip across the box's top row (strip.DrawInline), side by side from its left, a thin line of the Highlight Color along the chosen one's foot and the others' names dimmed, nothing above the frame; the rows and the scrollbar a row lower under them. With the game's own rows they stand above the frame as before, flat in the same look. They were buttons above the frame, the chosen one filled with the Highlight Color. The game's places for a mouse click on a tab are still where it drew its own, above the frame. tests/chatbox_ui_check asserts it.
- Input Over Info Panel: the bar is drawn over the panel, whose frame stays drawn under it, and fades in over about a tenth of a second while the panel's contents fade out; as the input closes the panel's contents fade back (the bar itself goes at once, as the game stops drawing its input). The panel was not drawn at all while typing. winxi.infopanel's Draw takes how strongly to draw the contents, and its icons follow the alpha in force. tests/chatbox_ui_check asserts the fade.
- The log's title follows the game's own chat mode, read from the client (the mode's command its `/cm` keeps, found by the handler's code): right from the moment winchat loads, and after a `/cm` typed while it was not loaded. Where the client cannot be read, what follows stands in.
- The log's title keeps the mode `/cm` chose through a reload of winchat: the mode is saved as it is chosen, with the game's process, and taken up again as winchat loads in that same run of the game; it showed Say until a line was sent. A game started again begins at Say, as the game does. The game does not tell its mode, so a `/cm` typed while winchat was not loaded is not seen. tests/chatbox_ui_check asserts it.
- tests/chatbox_log_check asserts the wrapping, the rows' indents and the dim span; chatbox_tabs_check the tab's drawing.

## 0.23.0

- Input Over Info Panel (in Look, off to begin with): while typing, the input bar stands in the place of the info panel under the log, at its size, and the panel is not drawn until the input closes, so the log keeps its rows where they are; it was drawn in the log's bottom rows, above the panel. It needs the panel attached at the Bottom and at least as tall as the bar's line; with a panel over the log, or none, the bar takes the log's bottom rows as before. tests/chatbox_ui_check asserts it.

## 0.22.0

- Window 2 As Tab: Tab Style (in Look, under Window 2 As Tab) chooses how the two tabs are drawn. Folder Tabs, to begin with, joins them to the log's frame at its top left, the one shown 2 pixels taller in the log's background with a line of the Highlight Color along its top, the other darker and dimmed, the count after a name in gold. Inside Strip draws them flat in a faint strip across the box's top row, the one shown in the Highlight Color: nothing stands above the frame, the log shows a row fewer below it, its scrollbar too, and a box under two rows draws them as Buttons above it. Pills floats them fully rounded just above the frame, the count a gold badge on the tab's top-right corner. Buttons is the look before this. Sizes grow with Font Size; the game's menus are asked down to the topmost thing drawn above the frame (the badge's top for Pills, the box's top for Inside Strip); a saved style not known is Folder Tabs; `/winchat status` says the style. tests/chatbox_tabs_check asserts each style's layout, badge and drawing; chatbox_ui_check the setting, the row Inside Strip takes, its fallback, a click in each style and the drop told.

## 0.21.0

- Window 2 As Tab: the tabs stand at the box's top left, four pixels in, clear of the title at its right, where they stood under it. tests/chatbox_tabs_check and chatbox_ui_check assert it.
- Window 2 As Tab: the menus the game stacks over its chat log (the command menu, a shop's buy and sell) stood on its second log window, hidden by the tab, and so floated above the log. With winui 0.12 loaded they are drawn down onto the tabs: winchat says how far each frame the logs are stacked (the hidden window's height; in Replace Native Chat, to the tabs' top), and winui adds it to its Move Down, nothing saved, and none once the tab or winchat is off. Without winui they stay where the game puts them. tests/chatbox_ui_check asserts what is told.

## 0.20.0

- Window 2 As Tab (in Look, off to begin with; `/winchat tabs [on|off]`): with the game's Log Window 2 on, Window 2 is shown as a tab on the chat log instead of a second box. The one box shows the chosen tab's messages, as the game's Log Window settings route them, each tab keeping its own scroll; the game's second window stays hidden. Two winxi buttons, as the expanded log's tabs and in their smaller font, stand on the box's top at its right, named by Window Title and Window 2 Title (or Window 1 and Window 2), the one shown in the Highlight Color and the other with the messages sent to it since it was last shown, `Window 2 (3)`, `(99+)` at most. A click on a tab (kept from the game), `/winchat tab` (the other one) or `/winchat tab 1|2`, and the game's focus moving to a log window choose the tab; the focus light shows only on the window shown. The box keeps Window 1's rows and Activity, so Window 2 Rows and Activity's Window 2 rows are greyed while it is on; the info panel has no Window 2 slot. `/winchat status` says the mode and the tab shown. tests/chatbox_tabs_check asserts the tabs' layout, hit-test and labels; chatbox_ui_check the one box, the filters, the counts, the clicks, the commands, the focus, the settings and the status.

## 0.19.0

- Organize (wxi's Organize tab, or `/wxi organize`, for every winxi addon at once): in WinXI Skin mode the log is shown at its full rows and opacity, whatever Auto Resize and Fade When Idle say, labelled "winchat: Chat Log", and can be taken hold of and dragged whatever Lock Window says; the drag is kept as an unlocked drag keeps it, Placement Custom and Position. With nothing in the history yet it shows a few sample lines, which are drawn only, never kept. In Follow Game the log stands where the game's does, so it is left as it is. Requires winxi 91. tests/chatbox_ui_check asserts it.

## 0.18.0

- Auto-Translate's list, once a controller has been used, has winxi's legend above it: the d-pad Move, A Select, B Back, each button drawn as it looks on the controller in use. Requires winxi 72.
- Renamed winchat: the addon is `winchat` (`addons\winchat`, `/addon load winchat`), its settings window winchat Settings, its first section winchat and its command `/winchat`, with `/chatbox` kept as another way in. Each character's settings are brought over from `config\addons\chatbox` the first time it logs in (winxi.shell's formerName), and the Auto-Translate list of what the character has held is read from there until it is written under winchat. Remove the old `addons\chatbox` folder.

## 0.17.0

- Navigation Sounds (under Auto-Translate, on to begin with): the list plays winxi's menu sounds, open as it opens, move for a row (the arrows, Tab or the d-pad), tab for a page, confirm for a choice put in or a category opened, back for going back or closing, and error for a choice too long for the line; nothing where the highlight cannot move. tests/chatbox_ui_check asserts each.
- Controller Type (under Auto-Translate, Automatic to begin with): the list's controller works with a DirectInput pad too. Automatic (winxi 68) follows the game's own setting, as the Phoenix launcher sets it: Enable XInput in the padmode000 of Ashita's boot configuration, a DirectInput controller taken for a PlayStation one, and where that cannot be read, the kind heard pressing buttons; a kind can still be chosen. chatbox never said which kind of controller was in use, so winxi.controller listened for XInput alone and a DirectInput pad (a PlayStation controller, say) stayed in the input bar. The settings warn, and `/chatbox status` says, when the buttons heard are the other kind. tests/chatbox_ui_check asserts the setting, its loading and the status.
- Auto-Translate's list works with a controller as the game's own menus do: while it is open the d-pad moves up and down a row and left and right a page, A puts the choice in (on a category, opens it) and B goes back or closes. While the list is open the whole controller is chatbox's (winxi.controller, so other addons are told and stand down): every other button and the triggers do nothing, so Start never opens the game's menu behind it; closed, the controller is the game's. The list is still opened with Tab. tests/chatbox_ui_check asserts the buttons, their repeats and when the controller is taken.
- Auto-Translate's categories, listed on Tab with nothing typed, are in plain square brackets, `[Greetings]`: the client's 【 】 are not in the chat fonts and were drawn as `?`.
- Auto-Translate lists the character's own items and key items as well as the dictionary's phrases, as the game's own Tab does (its Items and Key Items lists are each character's, built from what they hold): `crystal` finds a Fire Crystal in any of your bags, and a key item you have by its name, each written into the line as the game's item or key item token. Your bags (all 18, gil left out) and key items are read each time the list opens, and what you have held stays in the list, kept for each character between sessions in `config/addons/chatbox/<name>_<id>/autotranslate.lua`; an item or key item anyone writes in chat (a yell selling it) joins the list until you close the game, for every character you log into until then. Their names are the client's (Ashita's resources). `/chatbox status` counts both. With no word, Items and Key Items follow the dictionary's 42 categories, alphabetical. An item or key item says so at the right of its row, as a phrase can read the same, and one named the same more than once is listed once. Names added with the game's `/translate` are not listed. The dictionary's own 2,685 phrases are every one the client holds (ROM/168/24 and 25 are its only dictionary files). tests/chatbox_known_check asserts the kept list and what was heard, shared by the characters; chatbox_translate_check the bags and key items read, the categories and the tokens; chatbox_ui_check what is heard in chat and kept over logging out.
- Auto-Translate finds the spells, areas, abilities, weapon skills, traits, pet commands and jobs: about half the game's dictionary is kept as references to its name tables (`@C7B`, `@AEA`), which winxi's dictionary now holds by their names, so Tab on `tele` lists Teleport-Dem, Teleport-Holla and Teleport-Mea, and `bastok` lists Bastok Mines, Bastok Markets and Port Bastok. Phrase tooltips on received tokens show those names too. A name the dictionary holds more than once (an area with several zones, a name in two categories) is listed once; the dictionary's blank slots are never listed. tests/chatbox_translate_check and winxi_autotranslate_check assert them.
- The settings are described rows (winxi 65): every setting is its name, a sentence under it saying what it does, and its control at the right; the tooltips, the (?) marks and the greyed explanation lines are gone, their essentials folded into the sentences. Settings: the rows after Enable in the Chatbox section are under it; Layout's Position dropdown is now Placement, with the typed place under it named Position; Activity is a Window 1 and a Window 2 sub-section, each switch's rows under it and greyed while it is off instead of hidden; Look's families are set apart by rules; the bridge's status is at the foot of the tab. Tooltips: the kinds are a Shown For sub-section under Chat Tooltips, greyed with it off. Info Panel (winxi.infopanel.chat_settings): General has Anchor, Hide Game Clock and Hide Compass in one section, with the panel's status at its foot, and About is gone; Window 2 Panel is at the top of the Window 2 tab; the timetable's lines are a sub-section a group, with Every Line and No Lines rows; the icon set is a dropdown row. Every control id and every setting is as it was. tests/chatbox_ui_check asserts the rows.

## 0.16.1

- The settings' tooltips and notes reread for plain words: each says what its setting does and what it leaves alone, no longer how. The greyed line under Font Size says what the game's keys still do; `/chatbox help` no longer ends in a sentence about native controls.

## 0.16.0

- Auto-Translate's list puts the phrase in without sending the line (confirmed in game). Enter on a phrase sent the half-typed line: the game reads the Enter that sends from DirectInput's polled keyboard state, not from a key message (uihook's /uihook keys, read from the live game: key messages reach the game's input handler, none while the list held Enter, and the line was sent all the same), so blocking the key, key_data and text_out events never stopped it, and the earlier key_state masking never ran (it took e.data for a string). chatbox now clears the list's keys (both Enters, Escape, Tab, the arrows, Page Up and Down) from the polled state through `data_modified_raw`, while the list is open and while a key it acted on is still down, and nothing else; `/chatbox status` counts it. The phrase's token is written on the next frame and read back; text typed since is never overwritten. The other agent's outgoing-message guard, synthetic Space recovery and input tracing, which ate keyboard and controller input, are gone for good (`inputdiag` removed). uihook's key holding (1.61) took no part and chatbox does not use it. tests: chatbox_translate_check back in run.sh; chatbox_ui_check, the list's keys cleared from the polled state as it opens and until let go, others untouched, the phrase written the frame after, newer typing kept, nothing touched with chatbox or the setting off.
- Moved Replace Native Chat above Auto-Translate. Removed Chat Log Window and Input Text Box colour overrides and their settings sections; both now inherit theme colours, and old saved overrides are discarded.
- Renamed the master toggle to Enable. All other Settings, Info Panel and Tooltips controls are disabled while chatbox is off. Replaced Mode with a Replace Native Chat checkbox: on selects Follow Game, off selects WinXI Skin, preserving existing saved choices. Its tooltip explains that native window size does not necessarily mean the same line count.
- Moved Chat Tooltips, Tooltip Notes and tooltip-kind switches into a dedicated Tooltips tab, and removed the Winxi Theme tab.
- Fixed busy traffic in one compact log evicting older messages from the other. Each window now retains its own last 256 routed messages alongside the newest 256 overall, in one bounded, deduplicated store. Game routing and shared timestamps remain unchanged; regression coverage includes both traffic directions, imports, routing changes and clearing.
- Typing uses the bottom of the compact chat footprint instead of lifting the whole log. Fewer history rows are shown while input is open, then restored when it closes; the overall bounds, info panel and second window stay put.

## 0.15.1

- The chat cursor's clip is kept on the screen (winxi.clip, winxi 50): it reached 4096 pixels past the box,
  off the screen, where Direct3D 8 can stretch what is in a clip over the whole screen.

## 0.15.0

- Anchor Above Info Panel is removed: chatbox no longer moves the game's command, magic, ability,
  inventory and related menus above the info panel. It never placed them well, and the game's menus are
  to be moved by `menus` with uihook's native look instead. A setting saved on is dropped.

## 0.14.0

- The ships' and airships' timetable under the zone name. Resting the mouse on the `{zone}` words shows the
  next four to leave, soonest first, of the passenger lines the Phoenix server runs (the airships between
  Jeuno and San d'Oria, Bastok, Windurst and Kazham, the Selbina and Mhaura ferry, the Aht Urhgan ferries,
  the Manaclipper, the Carpenters' Landing barge) that are ticked in the Info Panel settings' new Timetable
  tab, each place a line leaves from and goes to a switch of its own (`infoPanel.timetable`, all on to begin
  with; All and None buttons): how long until its door opens (Boarding, or `now` while it is open) and shuts
  (Leaves), the Vana'diel time it leaves (At) and how long the crossing takes (Trip Time), in Earth
  minutes:seconds, the headings and the rows and nothing more; the rows that board in the zone you are in are marked in the theme's tooltip border
  colour, and aboard a ship or airship a line on top says where you are bound and how long until you are
  put ashore; with no line ticked the tooltip says where to tick some. As the server has it (src/map/transports/ship_handler.cpp): every run is a cycle of
  so many seconds from an offset in its zone's data/zones/<name>/zone.yaml, the seconds into it the raw game
  time (the Earth seconds since the Vana'diel epoch, the server's Vana'diel timestamp) less the offset, modulo
  the cycle; the door is open through the docked phase, and the riders are put ashore at the run's disembark
  second, so the crossing takes (disembark - the door shutting) modulo the cycle. Two runs with the same ends
  (the barge from the central landing, by day and by night) are one row, the nearer leaving. The runs are
  winxi/infopanel/transports.lua, built by tools/build_transports.py from the live branch (22 passenger runs
  from 11 zones, 21 lines; a run the server adds that the script does not name stops the build);
  winxi.infopanel.schedule builds and draws the timetable and lists the lines for the settings. Needs Winxi 32.
- The calendar fills out its first and last weeks with the days of the month before and the month after, fainter
  than the days gone (winxi.infopanel.calendar holds them as minus their day; style.faint).
- The weather tooltip's forecast is the five days alone: the lines about fog from 2:00 to 7:00 and the weather
  rolling again every 3 to 30 Earth minutes are gone (forecast.Lines).
- The panel's tooltips are as wide as their longest line: the theme's tooltip width, which winxi.tooltip wraps
  words at, is set aside for them (wrapping off between tooltip.Begin and End), the text ones (the day, the
  weather and its forecast) drawn the same way as the calendar and the timetable.
- Tests: infopanel_tooltips_check the generated runs whole and the ferry's hours against the server's own
  timetable, the seconds into a cycle, the door open and shut, a crossing past the end of the cycle, the
  Vana'diel clock and the spans, the rows and groups built, the nearer of two runs, the aboard lines, the
  next four soonest first, the whitelist as false or { false }, nothing ticked, the drawing in columns with the
  zone's rows marked, the zone's words carrying the timetable of the context's lines once, the calendar's
  neighbouring days built and drawn faint, and the forecast's five lines; chatbox_ui_check a switch for every
  line, on to begin with, and the zone's timetable drawn inside a Winxi tooltip after the capture with the
  four airships from Port Jeuno alone ticked, every row marked.

## 0.13.0

- The zone's forecast under the weather. Resting the mouse on the weather icon, or on the `{weather}` words,
  shows after the weather's element and strength what the zone may roll today and on the four days after it,
  with the odds, as the Phoenix server rolls it (src/map/zone.cpp, UpdateWeather): each zone has a table of
  2160 Vana'diel days (sql/zone_weather.sql), three weathers a day, and the day of the cycle is the Vana'diel
  days since the epoch (the client's raw game time over 3456 Earth seconds) modulo 2160; every 3 to 30 Earth
  minutes the zone rolls again, 15% the rare weather, 35% the common, 50% the normal, the same weather's odds
  added up (rain, rain, squalls is 85% rain); from 2:00 to 7:00, outside cities, a roll of a clear sky is fog
  instead; a zone with one entry or none never changes, which the tooltip says in one line. The tables are
  winxi/infopanel/zone_weather.lua, built by tools/build_zone_weather.py from the live branch (189 rolling zones
  over 50 distinct tables, 111 fixed, 42 cities for the fog rule); winxi.infopanel.forecast reads them.
- The Vana'diel calendar under the time. Resting the mouse on the `{time}`, `{day}`, `{date}` or `{moon}` words
  shows the month: the weekday, date and time on top, the Icon Set's day pictures across (or the days' names),
  the thirty days in weeks of eight each under its weekday, today marked in the theme's tooltip border colour
  and the days gone dimmed, then the moon's phase and fullness (waxing or waning by tomorrow's) and the next day
  in Earth minutes. Built by winxi.infopanel.calendar from the game's own time functions of the one timestamp
  the sample was read with.
- Words with a tooltip are segments of their own in the line (fields.Segments and panel.Segments keep each
  one's tooltip beside it, moved along when an icon is put before the words); the panel tests the mouse against
  a word's drawn, slot-clipped width as it does an icon's, and asks the owner for the tooltip (options.tooltip,
  iconTooltip until now) with the words or the calendar, shown after the capture as before. The legacy clock
  draws the same strings and asks for nothing. Needs Winxi 31.
- Tests: infopanel_tooltips_check (in run.sh) the day of the cycle, the generated tables whole, the rolls and
  their odds on tables of its own, the lines for five days, the city and fixed cases, the weather tooltip with
  the forecast and the zone read once, the calendar's title, weeks, moon, phases and next day, its drawing, the
  words' tooltips through the segments and round icons put before them, and hovering a word; chatbox_ui_check
  the date's calendar drawn inside a Winxi tooltip after the capture with the set's day pictures.

## 0.12.1

- Pictures for clouds and fog in both bundled icon sets, the two weathers neither had one for, so the info
  panel's weather icon is never missing: the loader already looked for `clouds.png` and `fog.png` (the game's
  weather 2 and 3, which it draws no icon for) and found none. Gems has a pair of clouds and a bank of fog with a
  dim sun behind, bold and outlined like its sun; Classic the same, mottled and soft like its sprites, the fog
  with no hard edge. Drawn by tools/generate_clock_icons.py and tools/generate_classic_icons.py; the clock
  addon's own copy of gems has them too. A custom set without them gets the Gems ones, as for any picture it lacks.

## 0.12.0

- Auto-Translate (Chatbox section, on to begin with; `/chatbox translate [on|off]`): chatbox's own list of
  auto-translate phrases on Tab while typing. Tab used to open the game's own menu, which became the game's active
  menu, so uihook no longer took the input as the menu it replaces and the game's input bar came back for as long as
  the menu was open. Now, while the game's input is open, Tab is kept from the game in every form (its press,
  repeats, release and the character it types, through Ashita's key and key_data events) and opens translate.lua's
  picker above the input bar, in WinXI's look and the chat's font: the phrases from the installed client's dictionary
  for the word at the caret, those beginning with it first, or with no word the 42 categories. Tab, Shift+Tab, Up and
  Down move, Page Up and Page Down move a page, Enter puts the phrase in or opens a category, Escape closes or goes
  back to the categories. The phrase replaces the word in the game's own buffer as its six-byte token through
  Ashita's SetInputText, the one write chatbox makes to it; typing stays the game's and the list follows the word as
  it changes, read again from the buffer each frame. While the list is open its keys are its own, each kept from the
  game until it is let go, so Enter's character never reaches the game after the phrase is in and sends the line.
  The list closes whenever the input bar is not drawn (the input closed, the expanded log, a failed capture,
  zoning, chatbox off). Off, Tab is the game's as before. `/chatbox status` says whether the list is open, the last
  phrase put in and whether the game kept it. Tests: chatbox_translate_check the word at the caret, the lists, the
  moves, Enter and Escape, the bytes written and the drawing; chatbox_ui_check Tab kept while typing and not with the
  input closed, the setting off, chatbox off or zoning, Enter putting Hello! in as `FD 02 02 01 0B FD` with its
  character and release kept, Shift+Tab, a category's phrase put in at the caret, Escape closing and going back, the
  list closing with the input, DirectInput's Tab kept only while typing, `/chatbox translate` said and saved, the
  status line and the setting made whole on load.
- Less made each frame, with the same results. The frame is drawn by named functions, one for each phase (the
  first box, the second window, the box held while the game's log settles, activity, the panel and the lift, the
  windows), sharing one table, rather than one closure of some 60 upvalues and four inner ones made anew every frame.
  The box each log draws is filled into a table kept for its window (three each, so the one the mouse is matched
  against and the one /chatbox status tells of are never written over), the rows' places, the clip rectangles, the
  game's rectangles, the second window's and the panel's places, the boxes lifted over the panel, the expanded
  log's lines and the box it is drawn in into tables kept for them; render measures and draws a bracketed line part
  by part with no function and no point made for each. Chat Tooltips find the character under the mouse by halving,
  a handful of the line's beginnings measured rather than one for each character (which made the hover's cost grow
  with the square of the line's length); each character measured alone would not do, as imgui rounds every width up
  to a whole pixel. Tests: chatbox_optimization_check render's measuring and drawing of a bracketed row with colour
  spans making nothing a call; the ui and render checks' draw lists copy the points they are given, as imgui does.
- The expanded log's mouse kept from the game more exactly while its rows are the addon's (Replace Expanded Log).
  A menu of the game's open over the log (a row's action menu, the input line) keeps its mouse, so its entries can
  be clicked; the game's scrollbar (a few pixels round it) and its tabs are its own to press and drag. Every mouse
  message but the two wheels is kept over the rows, the right double-click, the middle and the side buttons among
  them. A release is kept exactly when its press was, wherever it is let go: a press the game had beside the log (the
  camera turned) is no longer left held by a release over it, and a press kept over the log no longer reaches the
  game as a lone release outside it; the moves are kept while a press kept is held, and go through while one the
  game had is. The box is tested before the game's state is read, so a move beside the log reads nothing. Chat
  Tooltips hold across the gap between two expanded rows, each row its step tall as in the compact log, so the
  tooltip's delay no longer starts again. The README says what is kept, and that with a Font Size larger than the
  game's rows only as many as fit are shown, the top of a page reached by walking the cursor up. Tests:
  chatbox_ui_check a menu over the log, the game's scrollbar pressed and dragged off it, a tab clicked, a press kept
  let go outside and one the game had let go over the log, the right double-click, the middle button and the side
  wheel, and the hover in the gap between two rows.
- The chat tooltips and the info panel's icon tooltips are drawn in the theme's font. They are drawn at the end of
  the frame, past every window, where no font of winxi's was pushed, so they took imgui's own; the theme's font now
  goes round them, as winxi.tooltip has it in a themed window (Tooltip Font Size in winxisettings still sets the
  size). Tests: chatbox_ui_check the tooltip shown with the theme's font pushed, and popped after.
- Tooltip Notes, under Chat Tooltips (on to begin with): the dimmed lines of a chat tooltip, the catalogs' caveats
  and a phrase's category and kind. Off, only the name and the facts are drawn, and no gap is left for them.
  links.Tooltip takes it as its second argument. Tests: chatbox_links_check an item and a phrase without their notes;
  chatbox_ui_check the switch passed through, in the Chatbox section while Chat Tooltips is on, and made whole.
- The expanded log's rows stay at the chat's own pitch, and the mouse over it is kept from the game while the rows are
  the addon's (Replace Expanded Log). The game's own rows stand 16 of its units apart, so its hover and clicks landed on
  other rows than the ones shown; the mouse's moves and buttons over the log are now blocked there (the wheel goes
  through and scrolls as ever; Square, the arrows and Confirm choose rows; a menu of the game's open over the log keeps
  its mouse), and the text is never brought down to the game's row height. With Replace Expanded Log off the game
  draws its own rows and has its mouse. Chat Tooltips work on the expanded log's rows as well, by name (the game keeps
  no tokens in its history). Tests: chatbox_ui_check the mouse kept over the mirrored log and not beside it, with the
  game's rows or over a menu of the game's, the wheel through, and a word in an expanded row looked up and shown.
- Two modes in place of Follow Native Settings and the sections round it: **Mode**, in the Chatbox section, is
  Follow Game (to begin with) or WinXI Skin. The mode is how the boxes behave and where they stand; the look is
  WinXI's in both. Follow Game: the log, the second window, the input bar and the expanded log where the game puts
  them, at its sizes, growing and shrinking as its do, the expanded log at the game's place and full height. Font
  Size at 0 is Automatic there: the size the game's rows give, read from the first window's row pitch where sound
  and kept until another reading. WinXI Skin alone has the Layout (Width, Window 1 Rows, Window 2 Rows, Expand In
  Place, Expanded Height) and Activity (each window's Auto Resize and Fade When Idle, their own controls shown only
  while on, Idle Time with either) sections; their settings are kept, and ignored, in Follow Game. Look (Window
  Title, Window 2 Title, the four paddings, Replace Expanded Log, and each window's colours) applies in both.
  Replace Expanded Log, one switch, replaces Replace Tabs, Replace Scrollbar, Replace Text and Replace Cursor (on
  where all four were). Each window's Own Color boxes and Follow WinXI Theme button are one Override Colours switch
  that shows the pickers while on (on where any box was). Settings from before migrate once: Follow Native Settings
  on, or either match switch before it, is Follow Game; the old keys are dropped. `/chatbox status` names the mode.
  Tests: chatbox_ui_check runs both modes through the compact, second, input and expanded boxes, Automatic Font
  Size, the sections and their controls, the Mode combo and every migration; chatbox_appearance_check the Override
  Colours switch and its migration.
- Replaced Match Game Log Size and Match Game Input Size with Follow Native Settings. Native mode follows both geometry paths and ignores custom rows, resizing, animation and fading; all Custom Behaviour controls are disabled while retaining their saved values. Existing settings migrate to native mode if either former match switch was on.
- Removed the chat-history Clear button from Settings; `/chatbox clear` remains available. Clarified that Timestamps shows/hides the original timestamps supplied by either SimpleLog or the timestamp addon, with regression coverage for both coloured provider formats and lossless toggling.

- Reorganized Settings into Native Behaviour (game log/input matching), Custom Behaviour (width, rows, auto-resize, animation and fading), and shared text, padding, expanded-history and color sections. Explains which custom controls override native sizing; no saved values or runtime behaviour changed.

- Added per-window Animate Resize and Resize Duration options for Auto Resize. Content-driven growth and shrinking smoothly animate from the bottom edge, including collapse to zero; stacked logs stay attached. Off by default, with a 0.2-second duration. Interaction still restores full size immediately.

- Compact logs no longer reserve an extra half-row above the configured top padding for the title. Independently sized windows and auto-resized heights now fit exactly their rows, inter-row gaps and configured padding; game-height matching still centres whole rows within the native height.

- Weather icons remain available when the native clock stops rendering (fishing/events/hidden HUD), like the map-grid fallback. The info panel can read the game's current weather directly, including when loaded mid-session, and retains the last valid weather during temporary read loss. Zoning clears cached weather; malformed weather packets no longer erase a known valid value.

- The game's chat history is asked for for ten seconds after loading, at any frame rate, and then given up on (it was 600 frames: ten seconds at 60, four at 144).

- Info-panel icon tooltips: hover a day icon for its weekday/element, or a weather icon for its condition, element and single/double strength. Works with automatic placement and icon tokens, including collapsed panel-only mode. Uses shared Winxi tooltip styling/delay, does not intercept clicks, and only shows after a successful panel capture.

- Custom Width now applies to expanded chat too when both Match Game Log Size and Match Game Input Size are off. The replacement frame, tabs, scrollbar, highlights and text clipping follow it, capped at native expanded bounds. Native history wrapping and hit-tests remain unchanged.

- Native combat/action menus and their supported submenus now anchor directly above the visible info panel, not above the full chat stack. Empty/invisible chat frames no longer reserve a gap beneath them. Renamed the setting to Native Menus → Anchor Above Info Panel; the existing toggle is preserved.

- The info panel stays visible when both compact logs collapse or reach zero native lines. Empty logs reserve zero layout height; a panel-only capture publishes the panel's actual bounds for native menu anchoring. Small logs/panels now bypass ImGui's default minimum height, so a one-row box really shrinks to its requested size.

- Window 1 Rows and Window 2 Rows, under Size: independently set 1–50 compact rows, or leave 0 (Automatic) for existing game/manual sizing. Custom counts override height only and set each window's maximum with Auto Resize enabled.

- Smart Visibility: independent Window 1/2 Auto Resize and Fade When Idle settings, both off by default. Recent routed messages grow each compact log up to its normal capacity; Idle Time, Fade Duration and Minimum Rows control shrinking and fading. Typing or selecting restores visibility, scrolling keeps history visible, and hidden logs keep native capture active. Expanded history is unchanged.

- With Match Game Log Size on, stacked Window 2 now uses its own game window's width instead of inheriting Window 1's. Both logs follow their individual game sizes in stacked and side-by-side layouts.

- Window Title and Window 2 Title, in the Chatbox section: the words typed there stand on the compact log's
  and the second log window's top edge. Left empty (or only spaces), the compact log is titled by its channel
  and the second Window 2, as before.
- Fixed garbled Linkshell titles (for example, `Omgroom` appearing as random letters): equipped pearl names are decoded MSB-first, matching the game's packed name data. Incomplete padding bits no longer add a stray letter.
- Font and Font Size, the log's and the info panel's, are winxi's own controls (widgets.FontFile, FontSize); every tooltip is drawn by winxi.tooltip, so winxisettings' Tooltips tab applies. Needs winxi 25.

## 0.11.3

- Timestamps, an option in the Chatbox section (on to begin with) and `/chatbox timestamps [on|off]`:
  the time in front of each line as SimpleLog's Timestamps or Ashita's timestamp addon writes it,
  chatbox adding none of its own. Off, the stamps are hidden in the compact log, Window 2 and the
  expanded log, each line laid out and coloured without its own; the messages keep them (every
  stamped line of a joined message), so turning it on shows them again at once, the game's history
  read at start among them. Kept for each character and applied as settings load.
- `/chatbox bytes` reports one line: the sample is held for the whole report, where before each line
  the report said went through text_in itself and took the sample's place, so the stages came from
  different lines of the report. It says whether the line is an addon's own and whether a timestamp
  stands in front of it, and when none does, that an addon loaded after chatbox never reaches it.
  The README says an alphabetical `scripts/default.txt` loads chatbox before simplelog.
- The addon load order no longer matters, with uihook 0.8 or newer loaded after `addons`: each chat
  line is read through uihook (winxi.nativetext) as it stands after every addon, chatbox's own text_in
  copy held for the frame and the line kept as uihook has it, so SimpleLog's timestamps and a filter's
  blocks reach chatbox whether SimpleLog is loaded before or after it. Where uihook is loaded before
  `addons`, its copy is the game's original and chatbox's own copy of a line an earlier addon changed is
  kept instead; a held copy uihook never matches is kept as it is after half a second; without that
  uihook, each line is kept as it arrives, as before. `/chatbox status` says where lines are read from
  (Lines:), and `/chatbox bytes` shows uihook's copy as a final stage. Needs winxi 24.

## 0.11.2

- A second icon set for the info panel, Classic (Icons tab, Icon Set): days and weather drawn after the
  game's own, its flat mottled day balls and its soft weather sprites (a pale drop, a teal funnel, a purple
  vortex, a periwinkle sphere, a white glow, a fireball, a tilted slab, a violet bolt), in colours sampled
  from them, with a sun in the same manner for a clear sky. Drawn afresh by tools/generate_classic_icons.py;
  none of the game's pixels are used. The sets are listed in Title Case.
- The info panel's Map Grid stays while the game hides its clock (fishing, events, its HUD hidden): the
  grid is then worked out by the game's own grid function, the one its clock asks, found through the
  clock's call to it, so it is the clock's grid, there or not as the zone has one. Time never depended on
  the clock and stays as ever.
- Lighter each frame: a row's coloured parts are measured once and kept with it, not every frame (the
  game's colours still looked up each time); the expanded log measures only its cursor's row and its tab
  names once in their font; the Linkshell title reads the pearl from the inventory once a second, or as a
  pearl is equipped, not every frame; the expanded status line is made only as it changes; and a mouse
  message chatbox would never take (a move without a drag, a release without a press) is let by before
  the game's state is read. The info panel measures its words once each time its fields are read (four
  times a second), not every frame; where its fields cannot be read it tries again then, not every frame;
  and the Icon Set list reads its folders at most once a second while it is open.
- The attached panel moves under chat: it takes the bottom of the logs' place and every drawn log
  (both, stacked or side by side) is lifted by its height to sit wholly above it. The lowest log owns
  it; Window 2 only while it is the one shown. No room to lift chat: no panel that frame.
- While typing, the panel keeps the bottom: the input is lifted onto it and still pushes the logs up,
  which move only as far as clears the lifted input.
- Anchor (Layout tab): Top or Bottom, for attached panels, Window 2's with them. Bottom (the
  default) is the above; Top is 0.11.1's, flush over the upper log with chat, input and menus
  as the game has them. Attach Under Chat is now Attach To Chat.
- Opening the input no longer flashes the game's own bar under the panel for a frame: while closed,
  the input slot stays armed with an empty replacement (it acts only while the game draws its input),
  so the opening frame shows nothing there and chatbox's bar follows in its place. A failed input
  read still gives the game's bar back.
- Native Menus → Anchor Above Chat: menus anchor over the top of the lifted chat. A custom-position
  panel leaves chat in place and menus still anchor above the panel.
- Window 2 Panel (General, off to start): a second panel under Window 2 while the game shows the
  two log windows side by side, with its own slots, layout and icon placement in a new Window 2
  subtab; text and icon look follow the first. Attached panels share the taller one's height, so
  both logs keep one bottom. Stacked or single-window chat shows the one panel as before.
- Hide Game Clock (General, off to start) and `/chatbox clock [hide|show]`: hides the game's clock
  and its day and weather icons through uihook's clock slot, renewed each frame, panel on or off.
  The game's clock is back the moment it is turned off, chatbox stops, zoning or unload. The grid
  and weather the panel reads keep working. Unload clock and hidecompass, which use the same object.
- Hide Compass (General, off to start) and `/chatbox compass [hide|show]`: the same for the game's
  compass and radar through uihook's compass slot, independent of the clock.
- Replace Cursor (Expanded, on to start): the expanded log mirrored whole. With Replace Tabs,
  Replace Scrollbar and Replace Text on, uihook (0.6) leaves nothing of the game's full log drawn, its
  row light, cursor and marked rows' sprites included, and chatbox draws them from the rows uihook
  measures: the cursor's row lit across the log in the Highlight Color (brighter while held), a
  marked row faintly, the cursor after its text. The game still moves the cursor, follows the mouse,
  scrolls and takes Confirm. Off, or with an older uihook, the game's own, tinted, as before.
- The expanded log lights the row the game highlights: uihook measures the game's row-selection art as
  it is drawn (hidden or not) and flags each row under it, and with Replace Cursor chatbox lights those
  rows in the Highlight Color, following the keyboard, controller and mouse as the game does. Without
  the flag (an older uihook), the cursor's row as before.
- The game's own history before chatbox's: as it starts (and after a reset or a new character)
  chatbox reads the game's first log window's history once through uihook (winxi.nativehistory, the
  last 100 lines, each decoded to the bytes the game was given with its colour codes and whole mode
  word) and puts those lines before its own messages, within its 256; the newest it already has are
  left out, and NPC replays as text_in leaves them out. The game keeps a message as the lines it
  wrapped it into, with the same header on each (seen live: flags and +38 alike on a message's first
  line and the rest); with timestamps on (most lines starting with one), a line with none is joined to
  the one before it in the same mode, so each message is whole again. `/chatbox status` says how many.
- The expanded log's tabs as WinXI buttons, each whole: the game draws a tab not chosen only its
  first 30 units wide; these are side by side from where its strip starts, all as wide as the longest
  name needs (narrowed only to fit the log), in a game window's button colour, the Highlight Color for
  the tab the game has chosen. Choosing a tab (Square, the arrows) is still the game's; its mouse
  clicks on tabs stay at its own places, so there is no mouse light.
- The tabs' order and names from the client's own table (032F8700, pairs of a filter and its tab's
  art): Window, Window 2 (only with the game's second log window setting on), Say, Tell, Party,
  Linkshell 1, Linkshell 2, Assist (E), Assist (J), Unity, Shout. Each tab is named by its art through
  that pairing; chatbox had read the art as a filter, and had Assist (J) before Assist (E). The
  buttons say Win 1, Win 2, Say, Tell, Party, LS 1, LS 2, A (J), A (E), Unity and Shout, in the
  chat's font at 85% of Font Size.
- The expanded log's scrollbar as the compact log's: the thin thumb alone, no track, inside the log's
  right edge rather than as wide as the game's bar, brighter while the mouse is on it or on the
  game's bar (which the game still drags and pages).
- The expanded log's window as the compact log's: its padding, Font Size and the theme's shadow (it
  had none of the padding and no shadow).
- Expanded Height (Expanded, 75% to start, 25 to 100): the expanded log reaches that share of the way
  up the screen and no higher (nor above the game's own window), the tabs standing on its top and the
  scrollbar within it; the game's rows above it are cut off. The game's rows, cursor and hit-tests
  are otherwise its own. 100% is the game's window.
- The expanded log's tab buttons a little bigger: four pixels taller (upward, their foot on the log's
  frame) and ten pixels either side of the longest name.
- Expand In Place (Expanded, on to start): the game's expanded log opens where the chat log stands,
  its bottom-left on the first log's, asked of uihook from the compact log so the game lays it out
  there from its first frame; its rows, hover, Confirm and scrolling move with it. The info panel is
  hidden while the log is expanded, so with Anchor Bottom the log takes the panel's place too.
- The expanded log's text laid out as the compact log's: from the log's left by Left Padding, at Font
  Size, Font Size + 2 apart, the newest ending at the Bottom Padding, in the log's Default Text colour
  when it has one. It no longer stands on the game's own rows (16 of its units apart, fixed in its
  drawer's code): which rows there are, which the game highlights and where its cursor is are still
  the game's, by their order, and when its chosen row is past what fits the view moves to keep it in
  sight. The game's mouse hover and clicks stay at its own rows' places.

## 0.11.1

- Panel attaches flush to chat again, without the extra half-font-height gap. Parent border/title
  draw after the attachment so the channel label remains legible at their shared seam.
- Native Menus → Anchor above panel (General, default on). Uihook 0.6 moves the registered native
  command/magic/ability/item family through its own layout target before Window::Update, retaining
  native frame/row/cursor geometry rather than translating only rendering. Menu ABI 1; chat ABI 13
  is unchanged. Unknown clients/menus and oversized lists remain native. An event's choices (an NPC's
  Yes/No) move with them, so they no longer cover the panel.
- Native positions restored on opt-out, expired/failed capture, expanded history, zoning, unload;
  live owner/header checks and field/call signatures gate writes. `/uihook menus` diagnostics.
- Needs **Winxi 22**; older DLLs still render the panel but cannot anchor menus. Live input/artwork
  validation is still required. Never overwrite a loaded DLL.

## 0.11.0

- Optional Info Panel tab with General/Layout/Data/Text/Icons controls, three weighted/aligned data
  slots, zone/time/EXP/weather fields, inline/movable icons, styled pipes and Winxi frame/shadow.
- Panel uses the upper compact chat window's existing capture, never the native clock slot. Works
  while action menus hide the clock; log geometry, scrolling and published rectangles are unchanged.
- Upper stacked log owns one panel; horizontal logs keep primary, and split-only chat is supported.
  Expanded chat, zero-line logs, zoning and chatbox off do not leave floating panel draws behind.
- `/chatbox panel [on|off|reset]`; opt-in per character. Clock settings/addon are not required or
  auto-imported. Native menus are not moved. The game's clock/compass are left untouched.
- Shared data/layout/icon modules live in Winxi; needs **winxi 21**. No new plugin ABI/DLL required.

## 0.10.0

- The game's second log window mirrored. With Log Window 2 on in the game's settings, a second WinXI
  box stands where the game puts its second window: over the first in the game's vertical layout (the
  first's width, the game's height for it) or beside it in the horizontal (the game's width and gap
  from the first, the first's bottom, lifting with it over the input); as many rows as fit at Font
  Size, or ten with Match Game Log Size off; titled Window 2. Each box shows
  the messages the game's Log Window settings route to its window, as uihook reads the game's own
  routing (the first shows everything while the second is off, as the game does); each scrolls on
  its own with the wheel and its scrollbar; the focus light and cursor go to the window the game's
  focus is on. With one window, as before: the game's second log is hidden under the first.
  `/chatbox status` says what the second window is doing.
- Each box has as many rows as the game's window shows at the moment, with Match Game Log Size on:
  the game grows its window a row for each message and shrinks it to its fewest lines while none
  come, and the box follows, no shorter than the game's window and tall enough for its rows at Font
  Size, so a message to a window at 0 lines brings its box back one row tall, and more grow it. A
  window the game has at 0 lines shows nothing: no box in its place (and nothing of the game's
  either), the other window still drawn, the input bar still working. With a uihook that does not
  say the lines, as many rows as fit the game's window, as before.
- The game's own chat colours, as you have them configured, in place of the approximations: each
  line's body in the colour the game draws its chat mode in (SimpleLog's and other addons' lines too,
  whatever mode they are sent with), and the inline colour codes the colours the game gives them. A
  mode the game has no colour for is white, as the game draws it. Without uihook's reading, the
  approximations as before.
- Two boxes no longer undo each other's layout every frame. The log's caches held one box's wrapping,
  row counts and rows, so with the second window shown each frame laid the history out again, and
  with the windows side by side (two widths) re-measured every message's wrapping: thousands of text
  measurements a frame. They hold both boxes now, and a frame with no new message measures nothing.
- Needs winxi 19 and uihook 0.5 with chat ABI 13.

## 0.9.0

- The expanded log's text in the chat's font. uihook decodes the game's rows of text as it draws
  them (its glyph words back to the bytes it was given, colour codes and all) and measures each
  row; asked, it leaves the game's text undrawn, and the addon draws each row where the game drew
  it: in the chat's **Font**, at **Font Size** or the game's row height if that is less, centred in
  the row, in its message's chat-mode colour with the game's inline colours kept, auto-translate
  brackets as shapes; the game's cursor after the cursor row's text. The rows, their wrapping,
  the cursor, hovering, Confirm and its menus, the wheel and the scrollbar are still the game's.
  **Replace Text** (experimental, on to begin with) in the Expanded section; off, or without a
  fresh set of rows from uihook, the game's own font is drawn as before. Each row is decoded once
  and kept by its bytes.
- The game's other pictographs (EF 29 to EF 4D) show nothing, in place of a stray character.
- Confirm on a player's line opens the game's action menu over the expanded log, which keeps its
  WinXI look under it instead of showing the game's own; `/chatbox status` says a menu is open.
- Needs winxi 16 and uihook 0.4 with chat ABI 10.

## 0.8.0

- The expanded log's tabs and scrollbar in WinXI's look, where the game's are. uihook measures the
  game's tab strip and scrollbar as it draws them and, asked, leaves them undrawn; the addon draws
  each tab in its place, in the game's order with the chosen one last, on top, where they overlap:
  a square-cornered box, as winxi's windows are, the background colour, the Highlight Color over it
  (solid for the chosen one, faint for the rest), the theme's tab style and an edge in the border
  colour, with the channel's name in the chat's font with winxi's dark edge centred in what is left
  uncovered; and a track and thumb in the game's bar as the compact log's. Choosing a tab, by Square or the mouse, and scrolling are still the game's; the
  rows, selection and cursor are drawn by the game as before. **Replace Tabs** and **Replace
  Scrollbar** (on to begin with) in a new **Expanded** section; off, the game's own are drawn,
  tinted, as in 0.7. Without a fresh place from uihook the game's are left drawn.
- Needs winxi 15 and uihook 0.3 with chat ABI 9.

## 0.7.0

- A WinXI-styled chat log the game still drives. The compact log takes the native primary log's
  place and size (Match Game Log Size, on to begin with), as many rows as fit at Font Size, in the
  theme's font or one of `C:\Windows\Fonts`. Rows come from `text_in`, unblocked and unrewritten,
  with native mode colours and SimpleLog's inline colours kept; the last 256 are kept in memory
  only. Titled with the channel from `/cm`, or the one a line is being typed in.
- The input bar skins the game's own editor: typing, history, commands, IME and auto-translate stay
  the game's. Match Game Input Size takes the native input's width, height and place.
- Expanded mode is a WinXI frame around the game's own full log: its tabs, rows, cursor and
  scrollbar are the game's, at their own places, tinted with the theme's or the log's colours.
  Square/window selection, Confirm and Cancel stay native.
- The game's clock and its icons follow the top of the log, at the game's spacing.
- Settings in five sections, each folding away: Chatbox, Size, Text (Font, Font Size), Padding
  (each side, 3 pixels to begin with) and Window Colors (the log's and the input bar's own
  background, border, text and title colours).
- Needs winxi 14 and uihook with chat ABI 8.
