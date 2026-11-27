-- Every status effect the server has, by number: Name, Symbol, Flags (erasable, waltzable, ...),
-- Element, Overwrite, WearOff (the message that says it wore off). From the server's data (tools/build_action_data.py).
--
--     statuses.Harmful(id)    whether the status does its bearer harm: one place for every addon that
--                             tells debuffs from buffs (party's order, sct's colours, simplelog's lines)
--     statuses.Removable(id)  what can take it off, as the server flags it: 'erase' (Erase, and the
--                             waltzes where it is waltzable as well), 'waltz' (a waltz alone), 'dispel'
--                             (Dispel and the like), or nil; nil for all where winxi's data is not installed
--     statuses.TitleName(id)  the status's name as the game has it, written as a title (TitleCase), or nil
--                             where it has none: each looked up once
--     statuses.TitleCase(name) any of the game's names written as a title (a status's, an item's, a key
--                             item's): sct's and windamage's lines
--
-- The server says what Erase or a waltz removes (the erasable and waltzable flags); what cannot be
-- cancelled and still does harm it does not say, so those are named here (sleep, petrification,
-- charm, doom, the songs on enemies, the dazes, the Geo downs and the like), and kept to the statuses
-- the server has. Where winxi's data is not installed (an addon released with its own winxi), the
-- statuses taken as harmful are the whole list as it was before the server's flags were read.
local statuses = require('winxi.catalog').New('statuses');

-- harmful, though neither erasable nor waltzable
local CANNOT_CANCEL = {
    0, 1, 2, 7, 14, 15, 16, 17, 18, 19, 20, 22, 23, 28, 29, 168, 177, 186, 193, 217, 223, 259, 260, 261,
    262, 263, 264, 309, 378, 379, 380, 386, 387, 388, 389, 390, 391, 392, 393, 394, 395, 396, 397, 398,
    399, 400, 448, 449, 450, 451, 452, 473, 540, 557, 558, 559, 560, 561, 562, 563, 564, 565, 566, 567,
    572, 576, 630, 631, 802,
};
-- and, without the server's flags, those it flags erasable or waltzable
local FLAGGED_WITHOUT_DATA = {
    3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 21, 30, 31, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138,
    139, 140, 141, 142, 144, 145, 146, 147, 148, 149, 156, 167, 174, 175, 189, 192, 194, 291, 298, 404,
    536, 571,
};

local harmful = nil;

function statuses.Harmful(id)
    if (harmful == nil) then
        harmful = {};
        local ids = statuses.Ids();
        if (#ids == 0) then
            for _, list in ipairs({ CANNOT_CANCEL, FLAGGED_WITHOUT_DATA }) do
                for _, number in ipairs(list) do harmful[number] = true; end
            end
        else
            local named = {};
            for _, number in ipairs(CANNOT_CANCEL) do named[number] = true; end
            for _, number in ipairs(ids) do
                local record = statuses.Get(number);
                for _, flag in ipairs(record and record.Flags or {}) do
                    if (flag == 'erasable' or flag == 'waltzable') then harmful[number] = true; end
                end
                if (record ~= nil and named[number]) then harmful[number] = true; end
            end
        end
    end
    return harmful[id] == true;
end

local removable = nil;

function statuses.Removable(id)
    if (removable == nil) then
        removable = {};
    end
    local kind = removable[id];
    if (kind == nil) then
        kind = false;
        local record = statuses.Get(id);
        local erasable, waltzable, dispelable = false, false, false;
        for _, flag in ipairs(record and record.Flags or {}) do
            if (flag == 'erasable') then erasable = true; end
            if (flag == 'waltzable') then waltzable = true; end
            if (flag == 'dispelable') then dispelable = true; end
        end
        if (erasable) then kind = 'erase';
        elseif (waltzable) then kind = 'waltz';
        elseif (dispelable) then kind = 'dispel'; end
        removable[id] = kind;
    end
    return kind or nil;
end

-- The game keeps some names as they are written in the middle of a sentence (a status's "weakness",
-- a key item's "letter to the consuls") and others as titles ("Haste", "Fire Crystal"). TitleCase
-- gives a name the capitals of a title: the first letter of each word, after a space, a hyphen, a quote
-- or a bracket, but for the small words inside the name. Capitals already there stay ("KO", "STR
-- Boost"), and so does a small letter before an apostrophe and a capital ("San d'Oria").
local smallWords = { a = true, an = true, ['and'] = true, at = true, by = true, ['for'] = true, from = true,
    ['in'] = true, of = true, on = true, ['or'] = true, the = true, to = true, with = true };
local function Capital(before, letter)
    return before .. letter:upper();
end
local function TitleWord(at, word)
    if (at > 1 and smallWords[word]) or word:find("^%l'%u") then return nil; end -- "of"; "d'Oria"
    return (word:gsub('^(["(]*)(%l)', Capital));
end
function statuses.TitleCase(name)
    return (name:gsub('()([^ %-]+)', TitleWord));
end

-- The client's names (its resources), not winxi's data: the same whichever server's data is chosen
local titleNames = {}; -- by status: the name as a title, or false for none
local function ClientName(id)
    return AshitaCore:GetResourceManager():GetString('buffs.names', id);
end
function statuses.TitleName(id)
    if id == nil or id <= 0 then return nil; end
    local found = titleNames[id];
    if found == nil then
        local ok, name = pcall(ClientName, id);
        found = (ok and type(name) == 'string' and name ~= '') and statuses.TitleCase(name) or false;
        if ok then titleNames[id] = found; end -- (the resources not to be read now: asked again next time)
    end
    return found or nil;
end

local clear = statuses.Clear;
function statuses.Clear()
    harmful, removable = nil, nil;
    clear();
end

return statuses;
