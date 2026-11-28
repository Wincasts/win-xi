# Changelog

## 1.5

- **Sort Order** (Icons, [Experimental], Game Default to begin with): the icons in the game default order, by **Time Left** (the shortest first; a status with no time to show, one with no end or whose time the game hides, after the rest in the game's order) or **Debuffs First** (your harmful statuses first, each group in the game's order). Time Left reads the times with Show Durations off as well.
- **Separate Debuffs** (Icons, [Experimental], off): your debuffs start a row of their own after the rows of your other statuses (before them, with Debuffs First), in the anchored bar and the window you drag, as Icons Per Row and Grow From say.
- Every icon is the status shown there: its tooltip, its click to remove, its Low Time Warning, its Removable Mark and Your Colour.
- In the buff selector, with either on, the cursor moves through the order shown: each move the game makes with its own cursor (a key or the controller: right, left, up or down, or the mouse moving onto an icon) is made in winbuff's order, and uihook is asked to put the game's cursor on the same status. The game's confirm and Enter then remove the status the hand is on, and winbuff's fallback asks for that one too. Nothing is kept from the game. Requires uihook 1.77; with an older uihook the selector shows the game default order while it is open, and the settings say so. Not yet tried in game.
- An older uihook (its buff block before 1.77's fields) is still read, without the cursor following.

## 1.4

- The keyboard's Enter in the buff selector removes the status the cursor is on, as the controller's confirm and a click do (it did nothing). The press still reaches the game: winbuff asks for the status to be removed only if the game has not a quarter of a second later. Heard whatever Controller Navigation says, and not while a line of chat is being typed.

## 1.3

- Organize, on wxi's Organize tab, shows the window you drag (Anchor To Default Location off) with sample statuses (Protect, Shell, Haste, Refresh, Regen running out, Poison and food), labelled, whatever Visible, Lock Window and the hiding rules say and with no status on you, so it can be dragged into place; its Position is kept as a drag keeps it. A click on a sample icon does nothing. The anchored bar, whose place is the game's, is not organized and keeps to the hiding rules. Requires winxi 91.

## 1.2

- `/winbuff` (and `/buff`) opens or closes the settings rather than showing or hiding the bar, which **Visible** under Window does; `/winbuff help` lists the commands. `/winbuff toggle` and `/winbuff config` only say how.
- The anchored bar without uihook makes nothing new each frame (its window was begun in a function made afresh every frame).
- The settings have **Durations** (Show Durations, as Show Time Left is now called, Your Colour, Low Time Warning, Font and Font Size) and **Removable Marks** sections of their own after Icons.
- **Removable Marks** (a section of its own, off): a small square in a dark border inside the top right corner of each of your debuffs that Erase, a -na spell or a waltz takes off, in **Curable Mark Colour**, in the window and handed to uihook alike; **Only What You Can Remove** leaves only those a spell you can cast now takes off, level sync followed (winxi.cleanse). Requires winxi 78.
- **Low Time Warning** (Durations, 10 seconds to begin with, 0 for none): an icon with that little time left fades out and in, smoothly, in the window and handed to uihook alike; its time keeps its colour.
- Renamed winbuff: the addon is `winbuff` (`addons\winbuff`, `/addon load winbuff`), its settings window winbuff Settings and its command `/winbuff`, with `/buff` kept as another way in. Each character's settings are brought over from `config\addons\buff` the first time it logs in (winxi.shell's formerName). Remove the old `addons\buff` folder.
- **Your Colour** (Durations, under Show Durations, green to begin with): the time under a status you cast on yourself, until someone else's is seen to land over it, so you can see when yours is replaced. Kept through a change of area. What lands on you is followed from the battle messages while Show Durations is on, and your statuses are read each frame the bar is in use, shown or hidden. Requires winxi 77.
- The time under each icon is read by winxi 77's `winxi.owntimers`, which winparty and winplates read your own statuses with too: the same seconds as before, from one place. Requires winxi 77.

## 1.1

- Controller Type is Automatic to begin with (winxi 68): the kind of controller the game reads, as the Phoenix launcher sets it, and set as the settings load, so the confirm button heard follows it from the start. A Controller Type saved as XInput becomes Automatic once. Requires winxi 68.
- The settings are described rows (winxi 65): each setting's name, a plain sentence under it saying what it does, and its control at the right, in Window, Icons, Game and Controller sections; the rules for hiding and Fade In And Out are on a Visibility tab of their own. Grow From is a dropdown. Requires winxi 65.
- uihook's buff block is read as plugins/ABI.md promises (winxi 57's `winxi.abi`): the same Version and at least the size this knows, so a newer uihook that adds to the block is still read. Requires winxi 57.
- uihook alone: the retired buffhook plugin is no longer looked for.
- The plugin's block is let go of when uihook (or buffhook) has been unloaded and loaded again at another address since it was found, even between two looks, so the old DLL's memory is never read or written (the plugin's base is compared each look, as winxi's uihook readers do).
- The controller's confirm in the buff selector removes the status the cursor is on again (the game's own confirm did not, with a DirectInput pad). The press is not taken from the game: buff asks the server to remove the status only if the game has not a quarter of a second later, so it is never asked twice. Controller Navigation, Controller Sounds and Controller Type are back under Controller; an XInput controller's A is always heard, and with XInput chosen a DirectInput pad's cross is read as PlayStation's.
- In the buff selector the game's hand points at the status the cursor is on, at its left as the game's menus have it: the game's animated hand from its menu DAT (winxi.cursor's anc_s), Cursor Size of an icon's height (60% to begin with, 25% to 100%), handed to the plugin anchored and over the window dragged. winxi's highlight is drawn instead only where the hand cannot be read.
- The anchored bar is dragged from anywhere on it, the gaps between its icons too, not just from an icon.
- Grow From: Left, Right or Middle, where a row's icons sit as statuses come and go. Anchored, across a full row of Icons Per Row from where the bar is placed (the mouse finds them there); dragged, the window keeps that side where it is.
- Show Backdrop: off, the dragged window has no backdrop, border or shadow.
- The anchored bar is dragged with the left button to move it, still anchored: dragging sets Anchor Adjustment (not in the buff selector, where a click removes a status). Lock Position stops it, for the dragged window too. Anchor Adjustment and Position are X and Y sliders across the screen in place of number boxes.
- In the selector, the game's hand no longer comes back beside the highlight now and then (uihook 1.58).
- The controller is the game's again: its confirm in the selector removes the status the cursor is on, as it always has, so buff no longer takes A, and its Controller section (Controller Navigation, Controller Sounds, Controller Type) is gone.
- Font and Font Size are winxi's own controls (widgets.FontFile, FontSize), as every addon's; every tooltip, the statuses' included, is drawn by winxi.tooltip, so winxisettings' Tooltips tab applies to them.
- The anchored bar's plugin is uihook, which holds buffhook's module, or the legacy buffhook where uihook is not loaded. The plugin in use is asked after once a frame, and the other only once that one is gone.
- With the new `buffhook` plugin, which comes with buff, the anchored bar is drawn where and when the game draws its own status icons, in their place: the game's menus are drawn over it as over its icons, a menu covering part of it covers just that part, and it goes when they would. Without the plugin it is drawn over everything, as before, and the settings say how to load it.
- In the game's buff selector, with the plugin, the game's hand (which points at where the game's icons would be) is put out of sight and the status its cursor is on has winxi's highlight round it, anchored or dragged; a click on an icon removes it. Dragged with the game's icons hidden, the plugin keeps them and the hand away in place of changing the game's code.
- The anchored bar handed to the plugin is written only when something of it changes, about once a second as the times go down, and drawn from winxi's sheet of icons in a texture or two; the plugin keeps the vertices it made of it.
- The times' letters are drawn from imgui's font texture as the plugin reads it (buffhook 1.1), and buff no longer asks imgui for it: once the texture was above 2 GB, as it can be after a while on Windows, Ashita could not hand it to Lua at all, and the times could not be drawn. Needs winxi 4.
- The timers handed to the plugin read the font's texture through winxi's fonts.Texture (the data first, then the reference, each apart), so an exception from the reference no longer leaves them out. Needs winxi 2.
- The Covering Menus list, `/buff covers` and Hide Anchored Buffs Under Menus are gone: the plugin does what they stood in for.

## 1.0 — first release

- The statuses you are under, in a window, in place of the game's own row: winxi's custom icons (FFXIV's to start) and the time each has left.
- Hover an icon for its name, number and description; right-click to remove it where the game allows.
- Sits where the game's row was, or anywhere you put it; Icon Size, Icons Per Row, Show Time Left, Font and Font Size.
