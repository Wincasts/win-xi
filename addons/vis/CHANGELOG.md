# Changelog

## 2.4

- `/vis grass <yalms>` and `/vis grassreach <yalms>`: zone objects smaller than `grass` across (their bounds' diagonal) are not drawn, or only within `grassreach` of the camera. `small` goes by the stock range, and in East Sarutabaruta nearly every object's is 60 yalms or more (census, 2026-11-07: 14 under 20, 1,645 at 60 to 100), so it reached none of the grass; the tufts are the 2 to 5 yalm objects. The range stubs test the size after the range (and before the fog cut) and keep the smaller of the reach and grassreach squared; the stub is 341 bytes, its slot 384 (was 320). Run under Wine on fake objects: a 3-yalm tuft out at any distance with reach 0, in within a reach of 20 and out past it, an 8-yalm bush kept, the x87 stack balanced. Per zone kind and per zone as every value. `/vis census` counts with the grass cut in its "as now" (it left it out, so the cut looked as if it did nothing).

## 2.3

- `/vis small <n>`: small zone objects (grass, small rocks and props, whose stock range is 20 yalms or less) drawn out only n times stock, blending to the objects setting for those with a stock range of 50 yalms or more, so cliffs, trees and buildings keep the full distance while a tuft of grass far off, a few pixels on screen, is no longer drawn. Each zone object carries its own range, and the client draws it while its distance squared is less than the scale times that range squared; the five places it compares are sent through stubs that also multiply by the size factor. `0` (the default) is the same as objects.
- `/vis fogcut <n>`: zone objects under 40 yalms across (the diagonal of their bounds) left out past n times the fog's end, where the fog is full and they would be drawn in its colour alone; `1` cuts where the fog becomes full, `0` (the default) never. The fog's end is the world's as the lens plugin (0.96 or newer) reads it each frame, so it follows the hour, the weather and the fog setting; without lens, or with a fog end that is not believable, nothing is cut; the terrain and anything 40 yalms across or more are never cut. In East Sarutabaruta at objects x4 the fog was full at 384 yalms and some 40% of the objects within reach were past it.
- `/vis target <fps>` and `/vis floor <n>`: a frame rate held by moving the cut for small zone objects between floor (0.7 to start) and fogcut (or the fog's end, with fogcut 0) times the fog's end, where they are already mostly fog-coloured: in by 0.03 every half second while the frame rate is more than 2 under the target, out by 0.02 after 3 seconds within half a frame of it (with the game's cap at the target it creeps out until it costs frames, then backs off). So it tightens looking over a busy plain and relaxes facing a wall. Frames longer than a quarter second (zoning, loading) are left out. `/vis` says where the cut is and the frame rate lately. `0` (the default) is off.
- `/vis census`: for one frame, the zone objects the game tested, counted by their stock range, with how many are within reach at stock, as now, and with objects alone, to see where the drawing goes, and a table of the objects within reach by distance and size (the diagonal of each object's bounds). Each census is also added to config/addons/vis/census.txt with its zone and time.

## 2.2

- `/vis terrain` is off by default: drawing the terrain the zone would hide costs frames in big zones, and with the fog at stock most of it is fogged out. A terrain on saved before 2.2 (when on was the default) is turned off once, and vis says so at load; `/vis terrain on` brings it back.
- The kind of each zone (city, outdoors, dungeon), for the presets, is read from the server's data as winxi keeps it, so the release carries its own copy of the parts of winxi it uses (addons/vis/winxi). It still needs nothing else.

## 2.1 — first release

- Draw distance for the world and for entities (`/vis world`, `/vis entity`), with the fog kept where you want it (`/vis fog`), objects drawn as far as the terrain (`/vis objects`) and keeping their detail (`/vis detail`), and distant terrain the zone would hide (`/vis terrain`). It replaces the stock drawdistance addon.
- A preset each for cities, the outdoors and dungeons, and values for a zone of its own, applied as you arrive. Everything is saved per character.
- vis was called drawscale until 2.1. The first time it loads for a character it copies their drawscale settings and says so; take `/addon load drawscale` out of your startup script, and don't load both.
- The field of view and true proportions are the lens plugin's (`/lens fov`, `/lens middle`, `/lens square`) since drawscale 2.0; settings saved before then are said once as the lens commands that set them.
