-- The Behaviour tab of the settings: how a name reacts to being targeted, to overlapping another, to
-- a crowd and to distance, rather than how it looks, what it says or whether it is shown.
--
--   behaviour.Draw(options, save)   the tab: Target And Subtarget (Keep Target Name Clear first, from
--                                   overlap.lua), Overlapping Names (overlap.lua), Crowd Decluttering
--                                   and Distance (readability.lua), then Marks (marks.lua)
local controls = require('controls');
local readability = require('readability');
local overlap = require('overlap');
local marks = require('marks');

local behaviour = {};

-- the rows' specs, made once; a parent is set on each as it is drawn
local emphasisSpec = {};    -- Target Emphasis: while health or cast bars are on
local targetBarSpec = {};   -- Target Bar Size: while Target Emphasis is on, and a bar

function behaviour.Draw(options, save)
    if (controls.Section('Target And Subtarget', true)) then
        overlap.DrawTarget(options);
        controls.Slider('Target Size', '##name.targetScale', options.targetScale, 100, 200, '%d%%',
            'How big your target\'s name is, compared with other names, at every distance.');
        controls.Slider('Subtarget Size', '##name.subtargetScale', options.subtargetScale, 50, 200, '%d%%',
            'How big the name under the subtarget cursor is while you choose a target.');
        local either = options.showHealthBar[1] or options.showCastBar[1];
        emphasisSpec.parent = either and true or false;
        controls.Checkbox('Target Emphasis', '##name.barTargetEmphasis', options.barTargetEmphasis,
            'Your target\'s bars are larger, in a white frame.', emphasisSpec);
        targetBarSpec.parent = (either and options.barTargetEmphasis[1]) and true or false;
        controls.Slider('Target Bar Size', '##name.barTargetScale', options.barTargetScale, 100, 150, '%d%%',
            'How big your target\'s bars are, compared with the others.', targetBarSpec);
    end
    overlap.Draw(options);
    readability.DrawCrowd(options);
    if (controls.Section('Distance')) then
        controls.Checkbox('Solid Far Outlines', '##name.outlineSolidFar', options.outlineSolidFar,
            'Keeps the edge round distant names, icons and bars as solid as near ones instead of fading it.');
        readability.DrawDistance(options);
    end
    marks.DrawSettings(options, save);
end

return behaviour;
