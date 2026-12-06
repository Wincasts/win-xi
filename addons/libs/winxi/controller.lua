-- winxi.controller: working an addon's windows with a controller, XInput or DirectInput.
--
-- The game reads the controller too, so an addon takes it only while it has reason to (a window of its
-- own is showing, say), and only the buttons it uses: those are kept from the game, and the sticks and
-- every other button still reach it. A press that an addon takes stays the addon's until the button is
-- let go, and a button already down when the addon takes the controller is not counted as a press, so
-- that the button which opened a window does not at once act in it.
--
-- Three pieces, to use together or apart:
--
--   controller.Bind(spec)      takes button presses and hands them to the addon as named actions
--   controller.NewGrid()       a highlight that moves over things drawn in rows (items, icons, slots)
--   controller.NewMenu(...)    a list of choices worked with up, down, confirm and back
--   controller.Label(...)      a floating box naming what the highlight is on
--
-- controller.Highlight(binding), called while drawing a window, marks it as the one the controller is
-- working, so that it can be told which window the buttons will act in.
--
-- While a binding has the controller the triggers are kept from the game as well, whether or not the
-- binding uses them (controller.BlockTriggers), and every other addon is told: a plugin event named
-- controller.FocusEvent goes out, carrying the addon's name and whether it has the controller, when
-- that changes and once a second while it has. An addon with a controller of its own listens for it
-- and stands down; controller.OtherHasFocus() is the same asked of other winxi addons.
--
-- A binding made with passTriggers set leaves the triggers alone: they are not kept from the game or
-- from other addons, and while one is held the binding takes no presses, so that a crossbar (tcrossbar,
-- say) can have the trigger and the buttons pressed with it. Its focus event says so, as a third part
-- of its data, ':pass', when every binding that has the controller passes the triggers.
--
-- The grid and the menu make the sounds of winxi.sound as they are worked, once an addon turns those on,
-- and a binding makes the open sound as it takes the controller: as its window opens.
--
-- Binding buttons:
--
--     local binding = controller.Bind({
--         active  = function() return myWindowIsShowing end,   -- whether the addon wants the controller now
--         actions = controller.StandardActions(),             -- button -> action name
--         repeats = controller.StandardRepeats(),             -- action name -> true: repeats while held
--         press   = function(action) ... end,                 -- an action's button was pressed, or repeated
--     });
--
-- The standard actions are up, down, left, right (the d-pad), confirm (A), back (B), sort (X, the
-- square on a PlayStation controller: for putting what the window shows in order), previous (LB) and
-- next (RB). Any table of controller.Button values to names will do in their place. Where several
-- bindings want the same button, the one bound first that is active gets it.
--
-- The buttons are named as an Xbox controller's are, whatever the controller. XInput reports them that
-- way. DirectInput numbers them differently on each make of controller, so for one of those the addon
-- says which it is with controller.SetLayout (controller.Layouts lists the choices), and its buttons
-- are read as the Xbox buttons in the same positions: the bottom face button is A, and so on.
local bit = require('bit');
local imgui = require('imgui');
local sound = require('winxi.sound');
local clip = require('winxi.clip');

local controller = {};

-- The buttons, by their Xbox names, as XInput numbers them in Ashita's xinput_button event
controller.Button = {
    DpadUp = 0, DpadDown = 1, DpadLeft = 2, DpadRight = 3,
    Start = 4, Back = 5, L3 = 6, R3 = 7,
    LB = 8, RB = 9,
    A = 12, B = 13, X = 14, Y = 15,
};

-- Seconds a button is held before its action repeats, and between repeats
controller.RepeatDelay = 0.35;
controller.RepeatRate = 0.08;

function controller.StandardActions()
    local button = controller.Button;
    return {
        [button.DpadUp] = 'up', [button.DpadDown] = 'down', [button.DpadLeft] = 'left', [button.DpadRight] = 'right',
        [button.A] = 'confirm', [button.B] = 'back', [button.X] = 'sort',
        [button.LB] = 'previous', [button.RB] = 'next',
    };
end

function controller.StandardRepeats()
    return { up = true, down = true, left = true, right = true };
end

-- The triggers are not buttons of the kind bindings take, but a window that has the controller does
-- not want them working the game's macros behind it: they are kept from the game while it has
controller.BlockTriggers = true;

-- The plugin event that tells other addons this one has, or no longer has, the controller. Its data
-- is the addon's name, a colon, and 1 or 0.
controller.FocusEvent = 'winxi_controller_focus';

local bindings = {};
local held = {};      -- button -> whether it is down
local owner = {};     -- button -> the binding that took its press, until it is let go
local since = {};     -- button -> when that press began
local repeated = {};  -- button -> when it last repeated
local triggerDown = {}; -- trigger (by the number the controller gives it) -> whether it is held
local listening = false;

-- The kinds of controller. XInput is read as it comes. Each DirectInput layout says which of that
-- controller's buttons (by the number DirectInput gives it) is which Xbox button, by position.
local B = controller.Button;
controller.Layouts = {
    { key = 'xinput', label = 'XInput (Xbox)' },
    { key = 'playstation', label = 'DirectInput (PlayStation)', buttons = {
        [48] = B.X, [49] = B.A, [50] = B.B, [51] = B.Y,          -- square, cross, circle, triangle
        [52] = B.LB, [53] = B.RB, [56] = B.Back, [57] = B.Start, [58] = B.L3, [59] = B.R3 },
        triggers = { [54] = true, [55] = true },                  -- L2, R2
        triggerAxes = { [12] = true, [16] = true } },             -- how far L2 and R2 are pulled, 0 at rest
    { key = 'switch', label = 'DirectInput (Switch Pro)', buttons = {
        [48] = B.A, [49] = B.B, [50] = B.X, [51] = B.Y,          -- B, A, Y, X: bottom, right, left, top
        [52] = B.LB, [53] = B.RB, [56] = B.Back, [57] = B.Start, [58] = B.L3, [59] = B.R3 },
        triggers = { [54] = true, [55] = true } },                -- ZL, ZR
    { key = 'stadia', label = 'DirectInput (Stadia)', buttons = {
        [48] = B.A, [49] = B.B, [50] = B.X, [51] = B.Y,
        [52] = B.LB, [53] = B.RB, [54] = B.L3, [55] = B.R3, [56] = B.Back, [57] = B.Start } },
};

local layout = controller.Layouts[1];

-- What each kind of controller has printed on its buttons, by the Xbox button in the same place, for
-- telling the player which to press (controller.ButtonName)
local buttonNames = {
    xinput = { [B.A] = 'A', [B.B] = 'B', [B.X] = 'X', [B.Y] = 'Y', [B.LB] = 'LB', [B.RB] = 'RB',
        [B.Start] = 'Start', [B.Back] = 'Back', [B.L3] = 'LS', [B.R3] = 'RS' },
    playstation = { [B.A] = 'Cross', [B.B] = 'Circle', [B.X] = 'Square', [B.Y] = 'Triangle', [B.LB] = 'L1', [B.RB] = 'R1',
        [B.Start] = 'Options', [B.Back] = 'Share', [B.L3] = 'L3', [B.R3] = 'R3' },
    switch = { [B.A] = 'B', [B.B] = 'A', [B.X] = 'Y', [B.Y] = 'X', [B.LB] = 'L', [B.RB] = 'R',
        [B.Start] = '+', [B.Back] = '-', [B.L3] = 'LS', [B.R3] = 'RS' },
    stadia = { [B.A] = 'A', [B.B] = 'B', [B.X] = 'X', [B.Y] = 'Y', [B.LB] = 'L1', [B.RB] = 'R1',
        [B.Start] = 'Menu', [B.Back] = 'Options', [B.L3] = 'L3', [B.R3] = 'R3' },
};

-- Automatic: the kind of controller the game reads, as its own setting says (controller.GameKind), a
-- DirectInput controller taken for a PlayStation one, the commonest; where the setting cannot be read,
-- the kind heard pressing buttons. controller.Choices is the Layouts with Automatic first, for a setting.
controller.Automatic = 'auto';
controller.Choices = { { key = controller.Automatic, label = 'Automatic' } };
for _, candidate in ipairs(controller.Layouts) do controller.Choices[#controller.Choices + 1] = candidate; end
local automatic = false; -- whether Automatic was chosen
local directDefault = 'playstation';

-- The kind of controller the game reads, from the padmode000 of Ashita's boot configuration ([ffxi.registry],
-- as the Phoenix launcher and FINAL FANTASY XI Config write it), whose sixth field is the game's Enable XInput:
-- 'xinput' or 'directinput', or nil where it is missing, -1 (the registry's own, unread) or the gamepad off.
-- text, if given, is read in place of the configuration's.
function controller.GameKind(text)
    if text == nil then
        local ok, found = pcall(function()
            return AshitaCore:GetConfigurationManager():GetString('boot', 'ffxi.registry', 'padmode000');
        end);
        text = ok and found or nil;
    end
    if type(text) ~= 'string' then
        return nil;
    end
    local fields = {};
    for field in text:gmatch('[^,]+') do
        fields[#fields + 1] = tonumber(field);
    end
    if #fields < 6 or fields[1] ~= 1 then
        return nil;
    end
    if fields[6] == 1 then
        return 'xinput';
    elseif fields[6] == 0 then
        return 'directinput';
    end
    return nil;
end

local function Use(candidate)
    if candidate ~= layout then
        layout = candidate;
        -- what was held was held on the other kind of controller, whose releases will no
        -- longer be heard: forget it, or a press taken there would repeat for ever
        for button in pairs(held) do
            held[button] = nil;
        end
        for button in pairs(owner) do
            owner[button] = nil;
        end
        for id in pairs(triggerDown) do
            triggerDown[id] = nil;
        end
    end
end

local function Find(key)
    for _, candidate in ipairs(controller.Layouts) do
        if candidate.key == key then return candidate; end
    end
end

-- Automatic's layout for a kind of controller
local function Automatic(kind)
    return Find(kind == 'directinput' and directDefault or 'xinput');
end

-- Says which kind of controller is in use, by its key in controller.Layouts, or controller.Automatic.
-- Returns the key in use (the present one, if the key given is not one of them); for Automatic, the
-- layout it chose.
function controller.SetLayout(key)
    if key == controller.Automatic then
        automatic = true;
        local kind = controller.GameKind();
        if kind ~= nil then
            Use(Automatic(kind));
        end
        return layout.key;
    end
    for _, candidate in ipairs(controller.Layouts) do
        if candidate.key == key then
            automatic = false;
            Use(candidate);
            break;
        end
    end
    return layout.key;
end

-- What is printed on a button (a controller.Button) on the kind of controller in use: Cross for A on a
-- PlayStation controller, B on a Switch Pro, A on an Xbox one
function controller.ButtonName(button)
    local names = buttonNames[layout.key] or buttonNames.xinput;
    return names[button] or buttonNames.xinput[button] or '?';
end

-- Glyphs: a button drawn as it looks on the kind of controller in use, for a legend or a hint. The
-- face buttons are dark rounds with a light rim, holding PlayStation's cross, circle, square and
-- triangle in their colours, an Xbox controller's letters in theirs, or the letters of the others in
-- white; the shoulder and other buttons are pills with their names; controller.Dpad is the d-pad, a
-- light cross edged in dark, and controller.LeftStick the left stick, a light knob in a dark round.
-- Everything is drawn, with nothing to load, at any size.
--
--     local width = controller.Glyph(drawList, controller.Button.A, x, y, size)   -- size: its height
--     controller.GlyphWidth(button, size)                                         -- the same width, undrawn
--     controller.Glyph(drawList, button, x, y, size, alpha)                      -- alpha (0 to 1, 1 unless given) fades it
controller.Dpad = 'dpad';
controller.LeftStick = 'leftStick';

local faceButtons = { [B.A] = true, [B.B] = true, [B.X] = true, [B.Y] = true };
local glyphInk = {
    xinput = { [B.A] = { 0.45, 0.80, 0.30, 1 }, [B.B] = { 0.95, 0.35, 0.32, 1 }, [B.X] = { 0.35, 0.60, 1.00, 1 }, [B.Y] = { 1.00, 0.80, 0.25, 1 } },
    playstation = { [B.A] = { 0.55, 0.72, 1.00, 1 }, [B.B] = { 1.00, 0.42, 0.45, 1 }, [B.X] = { 0.95, 0.58, 0.88, 1 }, [B.Y] = { 0.30, 0.85, 0.70, 1 } },
};
local glyphBody, glyphRim, glyphText = { 0.10, 0.10, 0.12, 0.92 }, { 0.82, 0.82, 0.86, 0.95 }, { 0.96, 0.96, 0.96, 1 };
local glyphLight, glyphDark = { 0.88, 0.88, 0.90, 1 }, { 0.05, 0.05, 0.06, 0.9 };
local gA, gB, gC = { 0, 0 }, { 0, 0 }, { 0, 0 };
local letterScale = 0.72; -- the letters and names in a glyph, against its height

-- Measured with the glyph's smaller font
local function GlyphText(words, size)
    imgui.PushFont(nil, math.max(6, math.floor(size * letterScale + 0.5)));
    local width, height = imgui.CalcTextSize(words);
    return width or 0, height or size;
end

function controller.GlyphWidth(button, size)
    if button == controller.Dpad or button == controller.LeftStick or faceButtons[button] then
        return size;
    end
    local width = GlyphText(controller.ButtonName(button), size);
    imgui.PopFont();
    return math.max(size * 1.4, width + size * 0.7);
end

local function Centered(drawList, words, cx, cy, size, color)
    local width, height = GlyphText(words, size);
    gA[1], gA[2] = math.floor(cx - width / 2 + 0.5), math.floor(cy - height / 2 + 0.5);
    drawList:AddText(gA, color, words);
    imgui.PopFont();
end

-- A glyph colour as imgui takes it, its alpha multiplied by the alpha Glyph was given (1 unless asked):
-- the colour's copy is one table, filled in place, so a fading glyph makes nothing
local glyphAlpha, glyphFaded = 1, { 0, 0, 0, 0 };
local function GlyphColor(color)
    if glyphAlpha >= 1 then
        return imgui.GetColorU32(color);
    end
    glyphFaded[1], glyphFaded[2], glyphFaded[3] = color[1], color[2], color[3];
    glyphFaded[4] = (color[4] or 1) * math.max(0, glyphAlpha);
    return imgui.GetColorU32(glyphFaded);
end

function controller.Glyph(drawList, button, x, y, size, alpha)
    glyphAlpha = tonumber(alpha) or 1;
    local half = size / 2;
    local cx, cy = x + half, y + half;

    if button == controller.Dpad then
        -- a cross: the dark edge first, a pixel larger, then the light arms
        local arm = math.max(2, math.floor(size * 0.34 + 0.5));
        local a0, a1 = cx - arm / 2, cx + arm / 2;
        local b0, b1 = cy - arm / 2, cy + arm / 2;
        for pass = 1, 2 do
            local grow = pass == 1 and 1 or 0;
            local color = GlyphColor(pass == 1 and glyphDark or glyphLight);
            gA[1], gA[2], gB[1], gB[2] = x - grow, b0 - grow, x + size + grow, b1 + grow;
            drawList:AddRectFilled(gA, gB, color, 1.0);
            gA[1], gA[2], gB[1], gB[2] = a0 - grow, y - grow, a1 + grow, y + size + grow;
            drawList:AddRectFilled(gA, gB, color, 1.0);
        end
        return size;
    end

    if button == controller.LeftStick then
        gA[1], gA[2] = cx, cy;
        drawList:AddCircleFilled(gA, half, GlyphColor(glyphBody), 20);
        drawList:AddCircle(gA, half - 0.5, GlyphColor(glyphRim), 20, 1);
        drawList:AddCircleFilled(gA, half * 0.5, GlyphColor(glyphLight), 16);
        return size;
    end

    if not faceButtons[button] then
        -- a pill, its name in it
        local width = controller.GlyphWidth(button, size);
        gA[1], gA[2], gB[1], gB[2] = x, y, x + width, y + size;
        drawList:AddRectFilled(gA, gB, GlyphColor(glyphBody), half);
        drawList:AddRect(gA, gB, GlyphColor(glyphRim), half, 0, 1);
        Centered(drawList, controller.ButtonName(button), x + width / 2, cy, size, GlyphColor(glyphText));
        return width;
    end

    -- a round, and what is on it
    gA[1], gA[2] = cx, cy;
    drawList:AddCircleFilled(gA, half, GlyphColor(glyphBody), 20);
    drawList:AddCircle(gA, half - 0.5, GlyphColor(glyphRim), 20, 1);

    local key = layout.key;
    local thick = math.max(1.5, size * 0.11);
    if key == 'playstation' then
        local ink = GlyphColor(glyphInk.playstation[button]);
        local r = half * 0.42;
        if button == B.A then
            gA[1], gA[2], gB[1], gB[2] = cx - r, cy - r, cx + r, cy + r;
            drawList:AddLine(gA, gB, ink, thick);
            gA[1], gA[2], gB[1], gB[2] = cx - r, cy + r, cx + r, cy - r;
            drawList:AddLine(gA, gB, ink, thick);
        elseif button == B.B then
            gA[1], gA[2] = cx, cy;
            drawList:AddCircle(gA, r * 1.05, ink, 16, thick);
        elseif button == B.X then
            gA[1], gA[2], gB[1], gB[2] = cx - r * 0.9, cy - r * 0.9, cx + r * 0.9, cy + r * 0.9;
            drawList:AddRect(gA, gB, ink, 0.0, 0, thick);
        else
            gA[1], gA[2] = cx, cy - r * 1.1;
            gB[1], gB[2] = cx - r * 1.1, cy + r * 0.75;
            gC[1], gC[2] = cx + r * 1.1, cy + r * 0.75;
            drawList:AddTriangle(gA, gB, gC, ink, thick);
        end
        return size;
    end

    local inks = key == 'xinput' and glyphInk.xinput or nil;
    Centered(drawList, controller.ButtonName(button), cx, cy, size, GlyphColor(inks and inks[button] or glyphText));
    return size;
end

function controller.GetLayout()
    return layout.key;
end

-- Whether Automatic chose the layout
function controller.IsAutomatic()
    return automatic;
end

-- What was chosen: controller.Automatic, or the layout's key. An addon that sets its setting each frame
-- compares with this, so that Automatic does not read the game's setting again every frame.
function controller.GetChoice()
    return automatic and controller.Automatic or layout.key;
end

-- A button (by its Xbox name's number) is down or up, or is being reported again. Returns whether the
-- event that said so should be kept from the game. Every button's state is followed whether or not
-- anything wants the controller, so that one already down is not taken for a new press.
local function Process(button, down)
    local wasDown = held[button];
    held[button] = down;

    -- a press that was taken is kept from the game until the button is let go, even if the binding
    -- has since stopped being active: the game never saw it go down
    if owner[button] ~= nil then
        if not down then
            owner[button] = nil;
        end
        return true;
    end

    if down and not wasDown then
        local trigger = next(triggerDown) ~= nil;
        for _, binding in ipairs(bindings) do
            local action = binding.actions[button];
            if action ~= nil and not (trigger and binding.passTriggers) and binding.active() then
                owner[button] = binding;
                since[button] = os.clock();
                repeated[button] = nil;
                binding.press(action);
                return true;
            end
        end
    end
    return false;
end

-- Whether any binding has the controller, as of the last frame, and whether any of those keeps the
-- triggers
local anyActive = false;
local anyKeepsTriggers = false;

-- A trigger is being reported (by whatever number the controller gives it). Kept from the game from
-- when it is pulled while a binding has the controller until it is let go.
local triggerHeld = {};

local function ProcessTrigger(id, down)
    triggerDown[id] = down or nil;
    if not down then
        local was = triggerHeld[id];
        triggerHeld[id] = nil;
        return was == true;
    end
    if triggerHeld[id] == nil and anyKeepsTriggers and controller.BlockTriggers then
        triggerHeld[id] = true;
    end
    return triggerHeld[id] == true;
end

-- XInput numbers the triggers after the buttons: 16 and 17, or 32 and 33 on an older Ashita
local xinputTrigger = (ashita.interface_version ~= nil) and 16 or 32;

-- Which kind of controller last pressed a button, 'xinput' or 'directinput', or nil before one has:
-- the game reads one kind or the other, and a layout of the other kind hears nothing it can use
local heard = nil;

function controller.Heard()
    return heard;
end

-- Whether the kind of controller chosen is not the one heard pressing buttons
function controller.LayoutMismatch()
    return heard ~= nil and heard ~= (layout.buttons == nil and 'xinput' or 'directinput');
end

local function OnXInput(e)
    if e.button <= 15 and e.state == 1 then
        heard = 'xinput';
        -- Automatic, with the game's setting unread: the kind heard
        if automatic and layout.buttons ~= nil and controller.GameKind() == nil then
            Use(Automatic('xinput'));
        end
    end
    if layout.buttons ~= nil then
        return; -- a DirectInput controller is in use
    end
    -- the buttons proper: beyond them the event reports the triggers and sticks
    if e.button <= 15 then
        if Process(e.button, e.state == 1) then
            e.blocked = true;
        end
    elseif e.button == xinputTrigger or e.button == xinputTrigger + 1 then
        if ProcessTrigger(e.button, e.state > 0) then
            e.blocked = true;
        end
    end
end

-- DirectInput reports the d-pad as one direction, in hundredths of a degree clockwise from up, or -1
-- (anything else) for none. A diagonal is two of the buttons at once.
local dpadOffset = 32;
local dpadHas = {
    [B.DpadUp]    = { [0] = true, [4500] = true, [31500] = true },
    [B.DpadRight] = { [4500] = true, [9000] = true, [13500] = true },
    [B.DpadDown]  = { [13500] = true, [18000] = true, [22500] = true },
    [B.DpadLeft]  = { [22500] = true, [27000] = true, [31500] = true },
};

local function OnDirectInput(e)
    -- DIJOYSTATE's buttons, from offset 48: not its sticks and triggers, which report at rest
    if e.button >= 48 and e.button < 80 and e.state == 128 then
        heard = 'directinput';
        if automatic and layout.buttons == nil and controller.GameKind() == nil then
            Use(Automatic('directinput'));
        end
    end
    local buttons = layout.buttons;
    if buttons == nil then
        return; -- an XInput controller is in use
    end

    if e.button == dpadOffset then
        -- one event for the whole d-pad: it is kept from the game if any of its buttons is taken
        local blocked = false;
        for button, angles in pairs(dpadHas) do
            if Process(button, angles[e.state] == true) then
                blocked = true;
            end
        end
        if blocked then
            e.blocked = true;
        end
        return;
    end

    local button = buttons[e.button];
    if button ~= nil then
        if Process(button, e.state == 128) then
            e.blocked = true;
        end
    elseif layout.triggers ~= nil and layout.triggers[e.button] then
        if ProcessTrigger(e.button, e.state == 128) then
            e.blocked = true;
        end
    elseif layout.triggerAxes ~= nil and layout.triggerAxes[e.button] then
        if ProcessTrigger(e.button, e.state > 0) then
            e.blocked = true;
        end
    end
end

-- How long after a binding is made before its taking the controller makes a sound: a window already
-- showing as its addon loads has not just been opened
local openGrace = 1.0;

-- Telling other addons whether this one has the controller, and hearing the same from them
local focusTold = nil;       -- what was last told: true or false
local focusToldAt = 0;
local focusRepeat = 1.0;     -- told again this often while it has the controller
local focusExpiry = 2.5;     -- an addon not heard from for this long is taken to have let go
local othersFocused = {};    -- addon name -> when it last said it has the controller

local function TellFocus(focused, now)
    local text = ('%s:%d'):format(addon.name, focused and 1 or 0);
    if focused and not anyKeepsTriggers then
        text = text .. ':pass';
    end
    AshitaCore:GetPluginManager():RaiseEvent(controller.FocusEvent, { text:byte(1, -1) });
    focusTold, focusToldAt = focused, now;
end

local function OnPluginEvent(e)
    if e.name ~= controller.FocusEvent then
        return;
    end
    local name, focused = tostring(e.data or ''):match('^([^:%z]+):([01])');
    if name ~= nil and name ~= addon.name then
        othersFocused[name] = (focused == '1') and os.clock() or nil;
    end
end

-- Whether another addon's window has the controller
function controller.OtherHasFocus()
    local now = os.clock();
    for name, heard in pairs(othersFocused) do
        if now - heard < focusExpiry then
            return true;
        end
        othersFocused[name] = nil;
    end
    return false;
end

-- Whether any binding of this addon has the controller
function controller.HasFocus()
    return anyActive;
end

-- Once a frame: a binding that has just taken the controller sounds, and a held button whose action
-- repeats does so
local function OnPresent()
    local now = os.clock();

    -- a binding that has just taken the controller: its window has opened
    local any, keeps = false, false;
    for index = 1, #bindings do
        local binding = bindings[index];
        local active = binding.active() and true or false;
        if active ~= binding.wasActive then
            if active and now - binding.bound >= openGrace then
                sound.Play('open');
            end
            binding.wasActive = active;
        end
        any = any or active;
        keeps = keeps or (active and not binding.passTriggers);
    end

    anyActive = any;
    local keptChanged = keeps ~= anyKeepsTriggers;
    anyKeepsTriggers = keeps;
    if any ~= (focusTold or false) or (any and (keptChanged or now - focusToldAt >= focusRepeat)) then
        TellFocus(any, now);
    end

    -- nothing is held that a binding took: nothing to repeat
    if next(owner) == nil then
        return;
    end

    for button, binding in pairs(owner) do
        local action = binding.actions[button];
        if held[button] and action ~= nil and binding.repeats[action] and binding.active() then
            local last = repeated[button];
            if (last == nil and now - since[button] >= controller.RepeatDelay)
            or (last ~= nil and now - last >= controller.RepeatRate) then
                repeated[button] = now;
                binding.press(action);
            end
        end
    end
end

-- Starts taking presses for the addon as the spec describes (see the top of this file). Returns the
-- binding, for controller.Unbind.
function controller.Bind(spec)
    local binding = {
        active = spec.active or function() return true; end,
        actions = spec.actions or controller.StandardActions(),
        repeats = spec.repeats or {},
        press = spec.press or function() end,
        passTriggers = spec.passTriggers == true, -- leaves the triggers to the game and other addons
        bound = os.clock(),   -- when it was made
        wasActive = false,    -- whether it had the controller a frame ago
    };
    bindings[#bindings + 1] = binding;

    if not listening then
        listening = true;
        ashita.events.register('xinput_button', 'winxi_controller_xinput', OnXInput);
        ashita.events.register('dinput_button', 'winxi_controller_dinput', OnDirectInput);
        ashita.events.register('d3d_present', 'winxi_controller_present', OnPresent);
        ashita.events.register('plugin_event', 'winxi_controller_plugin_event', OnPluginEvent);
        -- an addon unloaded with the controller in hand lets go of it
        ashita.events.register('unload', 'winxi_controller_unload', function()
            if focusTold then
                TellFocus(false, os.clock());
            end
        end);
    end
    return binding;
end

-- Whether a binding has the controller now
function controller.IsActive(binding)
    return binding ~= nil and binding.active() and true or false;
end

-- Marks the window being drawn as the one the controller is working: a thin, soft line around its
-- edge, enough to tell which window the buttons act in without drawing the eye.
-- Called between the window's Begin and End, and not from inside a child of it; it draws nothing
-- unless the binding has the controller. winxi.window does this itself, given the binding as its
-- controller option.
controller.HighlightColor = { 0.55, 0.75, 0.90, 0.55 };

local highlightMin, highlightMax = { 0, 0 }, { 0, 0 };
local clipMin, clipMax = { 0, 0 }, { 0, 0 };

-- How round the corners of windows are. Whether imgui's style can be read is found out the first
-- time; if it cannot, the corners are taken as square from then on.
local canReadRounding = nil;

local function ReadRounding()
    return imgui.GetStyle().WindowRounding;
end

local function WindowRounding()
    if canReadRounding then
        return ReadRounding();
    elseif canReadRounding == nil then
        local ok, rounding = pcall(ReadRounding);
        canReadRounding = ok and type(rounding) == 'number';
        return canReadRounding and rounding or 0;
    end
    return 0;
end

function controller.Highlight(binding)
    if not controller.IsActive(binding) then
        return false;
    end

    local x, y = imgui.GetWindowPos();
    local w, h = imgui.GetWindowSize();
    local rounding = WindowRounding();

    -- the window's own list, so that the line sits with the window among the others, opened up to
    -- take in its very edge (on the screen: winxi.clip); the colour is worked out each time, as it takes in the window's fade
    local drawList = imgui.GetWindowDrawList();
    clipMin[1], clipMin[2] = x - 1, y - 1;
    clipMax[1], clipMax[2] = x + w + 1, y + h + 1;
    if not clip.Push(drawList, clipMin, clipMax) then
        return true;
    end

    -- one pixel, laid half a pixel in so it falls on the edge's own pixels and is not smeared over two
    highlightMin[1], highlightMin[2] = x + 0.5, y + 0.5;
    highlightMax[1], highlightMax[2] = x + w - 0.5, y + h - 0.5;
    drawList:AddRect(highlightMin, highlightMax, imgui.GetColorU32(controller.HighlightColor), rounding, 0, 1);

    drawList:PopClipRect();
    return true;
end

function controller.Unbind(binding)
    for index, bound in ipairs(bindings) do
        if bound == binding then
            table.remove(bindings, index);
            break;
        end
    end
    for button, bound in pairs(owner) do
        if bound == binding then
            owner[button] = nil;
        end
    end
end

-- A grid: a highlight over things drawn in rows.
--
-- The things are told to the grid as they are drawn, each with where it is on screen, and the highlight
-- moves by those positions: left and right through them in the order drawn, up and down to the nearest
-- one in the next row. So it works whatever the layout, and needs to know nothing of it.
--
--     grid:Begin()                    -- before drawing
--     local index = grid:Add(x, y)    -- for each thing, as it is drawn; grid:IsOn(index) if it has the highlight
--     grid:End()                      -- after drawing
--     grid:Move('left')               -- from the addon's press function; true if the highlight moved
--
-- grid.cursor is the index the highlight is on, grid.count how many things were drawn, and grid.moved
-- is true during the one frame after the highlight has moved (to scroll it into view, for one).
local Grid = {};
Grid.__index = Grid;

function controller.NewGrid()
    return setmetatable({ cursor = 1, count = 0, moved = false, xs = {}, ys = {}, pending = false }, Grid);
end

function Grid:Begin()
    self.count = 0;
    self.moved = self.pending;
    self.pending = false;
end

function Grid:Add(x, y)
    local index = self.count + 1;
    self.count = index;
    self.xs[index], self.ys[index] = x, y;
    return index;
end

function Grid:IsOn(index)
    return index == self.cursor;
end

function Grid:End()
    if self.cursor > self.count then
        self.cursor = math.max(1, self.count);
    end
end

-- Puts the highlight back on the first thing (a different set of things is about to be drawn)
function Grid:Reset()
    self.cursor = 1;
    self.pending = true;
end

-- Where the thing with the highlight was last drawn
function Grid:Position()
    return self.xs[self.cursor], self.ys[self.cursor];
end

local function MoveRow(grid, direction)
    local x, y = grid.xs[grid.cursor], grid.ys[grid.cursor];
    if x == nil then
        return false;
    end

    -- the nearest row in that direction, then the thing in it closest across
    local rowY = nil;
    for index = 1, grid.count do
        local distance = (grid.ys[index] - y) * direction;
        if distance > 1 and (rowY == nil or distance < (rowY - y) * direction) then
            rowY = grid.ys[index];
        end
    end
    if rowY == nil then
        return false;
    end

    local best, bestDistance = nil, nil;
    for index = 1, grid.count do
        if math.abs(grid.ys[index] - rowY) <= 1 then
            local distance = math.abs(grid.xs[index] - x);
            if bestDistance == nil or distance < bestDistance then
                best, bestDistance = index, distance;
            end
        end
    end

    grid.cursor = best;
    return true;
end

function Grid:Move(direction)
    local moved = false;
    if direction == 'left' and self.cursor > 1 then
        self.cursor = self.cursor - 1;
        moved = true;
    elseif direction == 'right' and self.cursor < self.count then
        self.cursor = self.cursor + 1;
        moved = true;
    elseif direction == 'up' then
        moved = MoveRow(self, -1);
    elseif direction == 'down' then
        moved = MoveRow(self, 1);
    end

    if moved then
        self.pending = true;
        sound.Play('move');
    end
    return moved;
end

-- A menu: a list of choices.
--
--     local menu = controller.NewMenu('Title', {
--         { label = 'Use',  run = function() ... end },
--         { label = 'More', run = function() return controller.NewMenu(...) end },   -- opens another in its place
--         { label = 'Cancel' },                                                      -- just closes
--     });
--
--     menu = menu:Press(action)    -- from the addon's press function: the menu to show next, or nil once closed
--     menu:Draw(x, y)              -- each frame it is open, at a place on screen
--
-- Up and down move through the choices, confirm runs the one highlighted (and closes the menu unless it
-- hands back another), and back closes it.
local Menu = {};
Menu.__index = Menu;

function controller.NewMenu(title, entries)
    return setmetatable({ title = title, entries = entries or {}, index = 1 }, Menu);
end

function Menu:Press(action)
    local count = #self.entries;
    if action == 'up' and count > 0 then
        self.index = (self.index - 2) % count + 1;
        sound.Play('move');
    elseif action == 'down' and count > 0 then
        self.index = self.index % count + 1;
        sound.Play('move');
    elseif action == 'confirm' then
        local entry = self.entries[self.index];
        sound.Play('confirm');
        return entry and entry.run and entry.run() or nil;
    elseif action == 'back' then
        sound.Play('back');
        return nil;
    end
    return self;
end

local menuOpen = { true };
local menuPos = { 0, 0 };
local menuName = nil;

-- The flags of a floating box, the menu's and the label's: made on first use, when imgui's are certain
-- to be defined
local floatFlags = nil;

local function FloatFlags()
    if floatFlags == nil then
        floatFlags = bit.bor(
            ImGuiWindowFlags_NoDecoration,
            ImGuiWindowFlags_AlwaysAutoResize,
            ImGuiWindowFlags_NoSavedSettings,
            ImGuiWindowFlags_NoInputs);
    end
    return floatFlags;
end

-- The menu is a winxi window of the game kind (winxi.window): the theme's background, border, font and
-- shadow. Its title goes on the top edge as the theme draws titles (Frame Titles), or with those off as
-- its first line, dimmed; the highlighted choice has the theme's selection box (winxi.selection), as
-- the controller's highlight has everywhere else. winxi.window and winxi.selection are asked for here
-- rather than as the file loads: winxi.window requires this file.
local menuOptions = { title = nil };
local menuDrawing = nil;   -- the menu being drawn, for DrawMenuBody
local menuDim = { 0, 0, 0, 0 };
local menuClear = { 0, 0, 0, 0 };
local menuSpacing = { 8, 6 }; -- imgui's usual 8 across; down, twice the selection box's reach

local function DrawMenuBody()
    local self = menuDrawing;
    local theme = require('winxi.theme');
    local selection = require('winxi.selection');
    if self.title and menuOptions.title == nil then
        local color = theme.Get().TextColor;
        menuDim[1], menuDim[2], menuDim[3], menuDim[4] = color[1], color[2], color[3], (color[4] or 1) * 0.6;
        imgui.TextColored(menuDim, self.title);
    end
    -- the choices a little apart, so that the selection box round one does not touch the next
    imgui.PushStyleVar(ImGuiStyleVar_ItemSpacing, menuSpacing);
    -- imgui's fill for the chosen line left clear: the selection box marks it
    imgui.PushStyleColor(ImGuiCol_Header, menuClear);
    imgui.PushStyleColor(ImGuiCol_HeaderHovered, menuClear);
    imgui.PushStyleColor(ImGuiCol_HeaderActive, menuClear);
    local drawList = imgui.GetWindowDrawList();
    for index, entry in ipairs(self.entries) do
        -- the label with an id of its own, so that two choices may read the same: made once
        entry.id = entry.id or ('%s##winxi.menu.%d'):format(entry.label, index);
        local chosen = index == self.index;
        imgui.Selectable(entry.id, chosen);
        if chosen then
            local x1, y1 = imgui.GetItemRectMin();
            local x2, y2 = imgui.GetItemRectMax();
            selection.Draw(drawList, x1, y1, x2, y2);
        end
    end
    imgui.PopStyleColor(3);
    imgui.PopStyleVar();
end

function Menu:Draw(x, y)

    -- every addon draws in the one imgui, so the window is named for the addon it belongs to; one is
    -- enough, as a menu that opens another takes its place
    menuName = menuName or ('winxi.menu.' .. addon.name);

    menuPos[1], menuPos[2] = x, y;
    imgui.SetNextWindowPos(menuPos, ImGuiCond_Always);
    -- brought to the front every frame: a window that is clicked, or that appears after the menu was
    -- first made, would otherwise be drawn over it
    imgui.SetNextWindowFocus();
    menuOpen[1] = true;
    menuDrawing = self;
    menuOptions.title = require('winxi.theme').Get().FrameTitles and self.title or nil;
    local ok, err = pcall(require('winxi.window').Full, menuName, menuOpen, FloatFlags(), DrawMenuBody, menuOptions);
    menuDrawing = nil;
    if not ok then error(err, 0); end
end

-- A label: a small floating box with a line of text in it, in the manner of the menu, for saying
-- what the highlight is on. Its bottom left corner is put at x, y, so that given the top left of the
-- thing it names it sits just above it; or, with below set, its top left corner is, for a place under
-- the thing.
--
--     controller.Label(text, x, y, below)    -- each frame it should show
--
-- In place of the text may go a function that draws what the box holds, for more than a line. The
-- box is brought forward when what it says changes, which for a function it cannot tell, so with one
-- goes a key: anything that is different when the content is.
--
--     controller.Label(Draw, x, y, below, key)
local labelOpen = { true };
local labelPos = { 0, 0 };
local labelAbove, labelBelow = { 0, 1 }, { 0, 0 }; -- which corner of the box goes at the point
local labelName = nil;
local labelText = nil;   -- what it last said
local labelDrawn = 0;    -- when it was last drawn

-- Like the menu, a winxi window of the game kind: the theme's background, border, font and shadow
local labelContent = nil; -- what the label being drawn holds, for DrawLabelBody

local function DrawLabelBody()
    if type(labelContent) == 'function' then
        labelContent();
    else
        imgui.Text(labelContent);
    end
end

function controller.Label(text, x, y, below, key)
    key = key or text;
    labelName = labelName or ('winxi.label.' .. addon.name);

    -- brought to the front when it appears, moves or says something new, and not every frame as the
    -- menu is: taking the focus closes any popup that is open, and unlike the menu the label is up
    -- the whole time, over a window that may have a right-click menu of its own
    local now = os.clock();
    if key ~= labelText or x ~= labelPos[1] or y ~= labelPos[2] or now - labelDrawn > 0.25 then
        imgui.SetNextWindowFocus();
        labelText = key;
    end
    labelDrawn = now;

    labelPos[1], labelPos[2] = x, y;
    imgui.SetNextWindowPos(labelPos, ImGuiCond_Always, below and labelBelow or labelAbove);
    labelOpen[1] = true;
    labelContent = text;
    local ok, err = pcall(require('winxi.window').Full, labelName, labelOpen, FloatFlags(), DrawLabelBody);
    labelContent = nil;
    if not ok then error(err, 0); end
end

return controller;
