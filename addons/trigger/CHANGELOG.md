# Changelog

## 1.4

- Fixed: an access violation in `packet_in` when a pet or a summoned monster was the target of a mob's action. The server numbers each one it makes as it goes by the low bits of its id less 0x100, and those run up to 0x9FF, past the end of the game's list of an area's entities (0x900 long); in an area that had made 256 or more since the server started, an action by or on one read past the list's end.

## 1.3

- Organize, on wxi's Organize tab, shows the toast with its sample line (`Mad Sheep readies Sheep Song.`), labelled, whatever the hiding rules say, so it can be dragged into place; its place is kept as a drag keeps it. With Enable Toast off it stays hidden. Requires winxi 91.

## 1.2

- Sounds no longer hold the game up as they start. Each one, queued or overlapping, opened the sound device as it played, and under Wine that held the game's thread some 20 ms: a frame shown twice at every TP, tell or trigger sound (found with lens's `/lens profile`). They now play through winxi.audio (winxi 79), whose voices are opened once when sounds are first wanted; each wav is read once.

## 1.1

- The settings are described rows (winxi 65): every setting is its name, a sentence under the name saying what it does, and its control at the right, and the (?) marks and their tooltips are gone. An event's row is its switch, with its sound and Test button in a row under it, and its threshold or the items named under that: those rows are greyed while the event is off, not hidden. Volume is a dropdown; Overlap Sounds is marked experimental. On the Triggers tab, Mob Type, Action and Create Trigger (its button reading Create, the row marked experimental) are rows under New Trigger; the triggers are a table with their switch, name, sound, Test and Remove; and the mobs of the chosen kind in your area, which the (?) used to say, are the line at the foot of the tab. The Toast tab is one section: Enable Toast, then Duration, Fade In And Out, Grow From (a dropdown now, not three buttons) and the hiding rules under it, greyed while it is off.

## 1.0 — first release

- A sound when something happens: a tell, an invite, a trade, being examined, a mention, an item you are after dropping, a skill-up, low HP or MP, TP ready, being knocked out.
- A spoken voice for each, a volume for all of them, and sounds that can overlap.
- An optional indicator on the screen.
- Experimental: triggers of your own, on a monster's skill or spell.
