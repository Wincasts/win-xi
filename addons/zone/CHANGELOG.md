# zone changelog

## 2.16

- Revert, on wxi's Organize bar (winxi 94): the location line, the music line and the Corner Chip or Liner Notes popup go back where they were when Organize was switched on. While dragged they line up with the screen, the grid and the other windows, as every organized window does.

## 2.15

- Organize, on wxi's Organize tab: the location line and the music line, each if switched on, show whatever Lock Position, Lock Line and the hiding rules say, labelled, so they can be dragged into place; their positions are kept as a drag keeps them. With no zone to name the location line says West Ronfaure - Carriage Road, and with nothing playing the music line names Ronfaure. Corner Chip and Liner Notes show as Preview While Configuring shows them, with the window that drags them, whatever Lock Popup says. The banner, placed by its typed Position, is not organized.

## 2.14

- Music popups of their own: Popup Style, in Behaviour's new Music section, is Corner Chip (to start), Liner Notes or Banner. Corner Chip is a small dark card with a thin gold edge, a gold disc with a note at its left and the title over its composer and release, sliding in from the nearer edge of the screen. Liner Notes is outlined words alone: NOW PLAYING in spaced capitals, a gold rule drawing across, the title large, the composer, and the release and year, fading in one after another. Banner is the sub-zone banner, as 2.13 drew it.
- Corner Chip and Liner Notes are apart from the banners: a banner that is up stays, and the song is named without waiting for it to go (3 seconds after the zone-in, as before). Popup Position (the popup's corner nearest the edge of the screen; on the right half Liner Notes lines up on the right) can be dragged while the settings are open, unless Lock Popup is on; Popup Text Size, Title Font, and Popup Hold (5 seconds) with the fades of Timing.
- The music line, Show Music Line (off to start): always on, as the location line is, a dark pill with five moving gold bars, the song playing and its composer and year; battle music too, and hidden while nothing plays or Background Music is at 0. The words cross over as the song changes. Lock Line, Line Position and Line Text Size.
- Show Music Popups and Battle Music moved from Announcements to the Music section, their settings kept. Preview Music Once shows the popup in its Popup Style; Preview While Configuring keeps it up, and the music line with Ronfaure while nothing plays.

## 2.13

- Music popups: when the music changes, a popup says Now Playing over the song's title, with its composer and the release and year it came with under it (Nobuo Uematsu · Final Fantasy XI (2002)). It is drawn in the sub-zone style, comes after any banner that is up (so after the zone's on entering one), and is written to the chat log with Chat Announcements on. Show Music Popups, in Behaviour's Announcements, turns it on and off (on to start).
- Battle Music, under it (off to start): on, battle music gets a popup too. Off, neither a fight's music nor the zone's song coming back after it gets one.
- `/zone music` (or `song`) writes the song playing now to the chat log. Preview Music Once, in Appearance's Preview, shows the popup for it.
- With Background Music at 0 in the game's Config menu no song is named: no popups, and `/zone music` says the music is set to 0. Turned up again, the song playing gets its popup.
- The song is read from the game: the number of the track it is playing. The titles, composers and releases are in `data/music.lua`.

## 2.12

- Three banner styles drawn to match lens's anime look: flat two-tone colours, a hard blue-violet shadow, a warm rim of light and ink round the shapes, with an accent from the weather's element or the kind of zone. Side Card (a slanted card snapping in from the side of the screen with speed lines), Episode Title (a slash wiping across behind the name, as an anime's title card, with a glint at its end) and Ink Brush (the name over a brush stroke of ink, a red seal with the zone's kanji stamped at its end). `/zone test sidecard`, `episode` and `brush` show them.
- Automatic Accent (on to start) and Accent Color, in Appearance's Side Card, Episode Title And Ink Brush section: off, the three styles use the colour you choose in place of the weather's or the zone's.
- In the same section: Weather Colors (on; off, the accent is always the kind of zone's), City Color, Open Country Color and Dungeon Color, and Rim Light Color (the line of light along the top of the card and the slash; opacity 0 leaves it out).
- Side Card and Edge Toast leave the way they came in: over the Fade Out time they pull in a little, then slide back off the edge of the screen (Side Card with its speed lines), whole, instead of fading. With Fade In And Out off they still go at once.

## 2.11

- The settings are described rows (winxi 65): each a name, a sentence saying what it does, and its control at the right; no tooltips. The addon's own Visibility tab is gone: Timing is a section of Behaviour (after Sub-zone Popup, the per-line timing as a sub-section a line, greyed until Use Per-Line Timing is on), and the Visibility tab is the shell's, with Fade In And Out (off, a banner pops instead of fading) and the rules for hiding. Hold Seconds, Fade In Seconds and Fade Out Seconds are Hold, Fade In and Fade Out, their unit in the value; the location line's Position (X, Y) and the banner's Position / Offset (X, Y) are Position; Default among the fonts is Theme Font. Title Color and Detail Color are greyed, not hidden, while Use Theme Text Color is on, as are the image rows while Show Background Image is off; the preview and reload buttons read Preview and Reload at the right of their rows; Forget Discovered Areas asks first.

## 2.10

- Each kind of zone announces its features from its own distance: Field Approach Distance (50 yalms to start, from 30), Town Approach Distance (10) and Dungeon Approach Distance (15). A saved Approach Distance is dropped for these.
- Dungeon entrances are announced as you come to them, with the number the zone's map gives them: `Quicksand Caves Entrance 7`. 184 entrances in 55 zones, from the Phoenix server's zone lines; Announce Dungeon Entrances and Entrance Distance (20 yalms) set them.
- Town entrances are announced as you come up to a town's gates from the field or a dungeon: `Southern San d'Oria Entrance`. 38 of them, with Announce Town Entrances and Town Entrance Distance (40 yalms); Jeuno's bridges already name its three.
- Cities are laid out as Southern San d'Oria now is: each street, square, bridge and gate covers the whole place it names, in 11 more cities (27 areas, Gingerberry Grove new), and the [S] cities that copy them.
- Re-announce After (10 seconds): an area you come back to is announced again only if you were away from it that long, so leaving a shop does not name its square again.
- Three more banner styles, the last of the 2026-10-21 concepts: Nation Seal (the flag as a wax seal stamping down beside the name), Atlas Cartouche (a parchment ribbon and a round inset of the zone's map, the area outlined and you on it) and Edge Toast (a tag sliding in from the screen's edge, with the place just left under it).
- Discovery: the first time a character comes to an area, a ring bursts behind NEW AREA DISCOVERED, with a pip for each of the zone's areas found. Celebrate New Areas turns it off; Forget Discovered Areas starts again.
- The location line can be a Breadcrumb: region › zone › sub-zone on a dark chip with a picture of the kind of zone, and the weather's crystal, the moon and the time under it.
- The settings are tidied: every on and off in Announcements, Sub-zone Popup split into Sub-zone Popup, Detection and Entrances (a distance greyed while its switch is off), Preview at the top of Appearance, Timing and Hide Banner in a Visibility tab of their own; on Appearance one Text section for sizes, fonts and colours, Opacity under Banner Style, Flag And Background Image, and GDI Fonts marked [Experimental]. Show Zone Context is Show Zone Name; Use Per-Line Timing shows only with Classic Text.
- Sub-zone banners no longer say "(Experimental Area)", and Show Experimental Label is gone, with the settings of earlier versions it and others left behind.
- `/zone subzones` turns sub-zone popups off and on, saved (`/zone poc` still works); the debug window (`/zone debug`) is now Zone - Debug, with the theme's background behind it as every winxi window has.
- Tenshodo H.Q. under Lower Jeuno is announced, as a building and only below the street.
- `/zone approach town 8` and `/zone approach dungeon 12` set the town and dungeon distances; `/zone approach <yalms>` alone is open country's.
- The map browser draws the entrances in blue, and the approach outline at the viewed zone's own distance.

## 2.9 — first release

- A banner as you enter a zone: its name, region, weather and the Vana'diel day and time, each line of it optional.
- A smaller one as you walk into a named part of a zone (833 areas on 494 maps, among them 163 city buildings), and one when the weather changes.
- Eight styles, chosen for zone entry and for sub-zones apart: Classic Text, Title Card, Pennant, Kanji Watermark, Letter Reveal, Classic Window, Elemental Weather and Kind Frames.
- A soft backdrop behind the banner, its opacity and softness yours to set.
- Nation flags behind the banner in a nation's own regions, or a background image of your own.
- An always-on location line, which can be dragged and locked.
- Can keep out of the way while zoning, in cutscenes, with the map or the chat log open, or with the game's interface hidden.
- A map browser and editor for the areas each map announces, and `/zone test [style]` to see a banner now.
- Needs nothing else: it carries its own copy of the parts of winxi it uses.
