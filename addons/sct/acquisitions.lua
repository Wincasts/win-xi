-- Compare game memory after updates: only main Inventory gains can notify.
-- Other bags are read solely to distinguish transfers from genuine receipts.
--
-- The bags (every slot of eighteen) and the key items (4096 of them) are read from the game only after
-- a packet that could have changed them, and only once the packets have gone quiet (QUIET seconds, or
-- LONGEST after the first of a run): sorting a bag or a zone's sync sends dozens, a frame or two
-- apart, and one read after them finds what a read after each would have.
local acquisitions = {};
acquisitions.__index = acquisitions;

local QUIET, LONGEST = 0.1, 0.5;

function acquisitions.New(emit)
    return setmetatable({ emit = emit, itemsDirty = true, keysDirty = true, moves = {}, quiet = QUIET, longest = LONGEST,
        spareItems = {}, spareOwned = {}, spareKeys = {} }, acquisitions);
end

-- Called each frame while an area settles: nothing is done once it has been reset
function acquisitions:Reset()
    if self.isReset then return; end
    self.isReset = true;
    self.items, self.owned, self.keys = nil, nil, nil;
    self.itemsDirty, self.keysDirty = true, true;
    self.dirtyFrom, self.dirtyLast = nil, nil;
    for i = #self.moves, 1, -1 do self.moves[i] = nil; end
end

-- A packet that may have changed the bags or the key items has come: they are read once it is quiet
local function Dirty(self)
    local now = os.clock();
    self.dirtyFrom, self.dirtyLast = self.dirtyFrom or now, now;
end

local function Clear(t)
    for key in pairs(t) do t[key] = nil; end
    return t;
end

-- The packets Packet has a use for: the rest need not be handed to it
acquisitions.Packets = { [0x00A] = true, [0x00B] = true, [0x01D] = true, [0x01E] = true, [0x01F] = true, [0x020] = true, [0x055] = true };

function acquisitions:Packet(id, data)
    if id == 0x00A or id == 0x00B then
        self.isReset = false;
        self:Reset();
        -- Coming into an area the server sends every bag again (charutils.cpp, SendInventory, on the
        -- client's 0x00C): the Inventory's items first, over a second or more, and only then the
        -- first 0x01D. Nothing is a gain from 0x00A until the 0x01D that ends the sync.
        self.loading = id == 0x00A;
    elseif id == 0x01D or id == 0x01E or id == 0x01F or id == 0x020 then
        self.itemsDirty = true;
        Dirty(self);
        -- Initial container sync may take longer than the status settle timer.
        if id == 0x01D and type(data) == 'string' and #data >= 5 then
            if data:byte(5) == 0 then
                self.loading = true;
            elseif data:byte(5) == 1 and self.loading then
                self.loading = false;
                self.items, self.owned = nil, nil; -- completed sync is a baseline
                self.dirtyLast = -math.huge;       -- and is read at once
            end
        end
    elseif id == 0x055 then
        self.keysDirty = true;
        Dirty(self);
    end
end

-- Track explicit moves into Inventory as well: their two bag updates can arrive
-- on different frames, making an ownership delta alone insufficient.
function acquisitions:Outgoing(id, data, memory)
    if id ~= 0x029 or type(data) ~= 'string' or #data < 12 then return; end
    local source, destination, slot = data:byte(9, 11);
    if source == 0 or destination ~= 0 then return; end
    local item = memory:GetInventory():GetContainerItem(source, slot);
    if not item or item.Id == 0 or item.Count <= 0 then return; end
    local count = 0;
    for i = 8, 5, -1 do count = count * 256 + data:byte(i); end
    if count == 0 then count = item.Count; end -- move all
    self.moves[#self.moves + 1] = { id = item.Id, count = math.min(count, item.Count), expires = os.clock() + 10 };
end

function acquisitions:Update(memory, baseline)
    self.isReset = false;
    local dirty = self.itemsDirty or self.keysDirty or baseline;
    if not dirty and #self.moves == 0 then return; end -- most frames
    local now = os.clock();
    for i = #self.moves, 1, -1 do
        if self.moves[i].expires <= now then table.remove(self.moves, i); end
    end
    if not dirty then return; end
    -- packets still coming: wait for the last of them
    if not baseline and self.dirtyLast ~= nil and now - self.dirtyLast < self.quiet and now - self.dirtyFrom < self.longest then
        return;
    end
    self.dirtyFrom, self.dirtyLast = nil, nil;
    local inventory, player = memory:GetInventory(), memory:GetPlayer();
    if self.itemsDirty or baseline then
        -- the tables of the read before last are used again
        local main, owned = Clear(self.spareItems), Clear(self.spareOwned);
        for bag = 0, 17 do
            for slot = 1, inventory:GetContainerCountMax(bag) do
                local item = inventory:GetContainerItem(bag, slot);
                if item and item.Id > 0 and item.Count > 0 then
                    owned[item.Id] = (owned[item.Id] or 0) + item.Count;
                    if bag == 0 then main[item.Id] = (main[item.Id] or 0) + item.Count; end
                end
            end
        end
        if self.items and not baseline and not self.loading then
            for id, count in pairs(main) do
                local increase = math.max(0, count - (self.items[id] or 0));
                local transferred = 0;
                for _, move in ipairs(self.moves) do
                    if move.id == id then
                        local used = math.min(increase - transferred, move.count);
                        move.count, transferred = move.count - used, transferred + used;
                    end
                end
                local gained = math.min(increase - transferred, (owned[id] or 0) - (self.owned[id] or 0));
                if gained > 0 then self.emit(id, gained, false); end
            end
        end
        self.spareItems, self.spareOwned = self.items or {}, self.owned or {};
        self.items, self.owned, self.itemsDirty = main, owned, false;
    end
    if self.keysDirty or baseline then
        local keys = Clear(self.spareKeys);
        for id = 0, 4095 do
            if player:HasKeyItem(id) then
                keys[id] = true;
                if self.keys and not baseline and not self.keys[id] then self.emit(id, 1, true); end
            end
        end
        self.spareKeys = self.keys or {};
        self.keys, self.keysDirty = keys, false;
    end
end

return acquisitions;
