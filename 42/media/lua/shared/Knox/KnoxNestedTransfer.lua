-- Ryen's report, 2026-12-26. B42's ContainerID can address a cupboard, but
-- the inventory of a bag in it is not one of the cupboard's numbered slots.
-- Use a normal server-timed action for this case. Only the two roots travel
-- as containers. Follow direct item IDs from each root, never a world search.

require "TimedActions/ISBaseTimedAction"
require "luautils"
require "Knox/KnoxGrid"

KnoxNestedTransfer = KnoxNestedTransfer or ISBaseTimedAction:derive("KnoxNestedTransfer")
local X = KnoxNestedTransfer
X.__index = X
X.DEPTH = 12
X.BATCH = 20

-- NetTimedAction reads these exact field names from the constructor.
function X:new(character, fromRoot, toRoot, request)
    local o = ISBaseTimedAction.new(self, character)
    o.fromRoot, o.toRoot, o.request = fromRoot, toRoot, request
    return o
end

local function validId(id)
    return type(id) == "number" and id >= -2147483648 and id <= 2147483647 and id % 1 == 0
end

-- Ordinary furniture only. In particular a player cannot name somebody
-- else's inventory, a floor list or a vehicle part as a cupboard.
function X.furniture(c)
    if not c or c:getContainingItem() or c:getVehiclePart() then return nil end
    local obj = c:getParent()
    if not obj or instanceof(obj, "IsoGameCharacter") or instanceof(obj, "BaseVehicle")
            or instanceof(obj, "IsoDeadBody") or instanceof(obj, "IsoWorldInventoryObject")
            or instanceof(obj, "IsoMannequin") then return nil end
    local kind = c:getType()
    if kind == "floor" or kind == "object" or kind == "TradeUI" then return nil end
    if not obj:getSquare() or obj:getObjectIndex() < 0 or obj:getContainerIndex(c) < 0 then return nil end
    return obj
end

function X.accessible(player, root)
    if root == player:getInventory() then return true end
    if not root or not instanceof(root, "ItemContainer") then return false end
    local obj = X.furniture(root)
    if not obj or player:getVehicle() then return false end
    local sq, here = obj:getSquare(), player:getCurrentSquare()
    if not here or sq:getZ() ~= here:getZ() or math.abs(sq:getX() - here:getX()) > 1
            or math.abs(sq:getY() - here:getY()) > 1 then return false end
    if here ~= sq and not here:canReachTo(sq) then return false end
    if not SafeHouse.isSafehouseAllowLoot(sq, player) then return false end
    if instanceof(obj, "IsoThumpable") and obj:isLockedToCharacter(player) then return false end
    return true
end

-- A world bag has no container index. Keep only the real root and a
-- bounded path of direct children. A dropped bag has its own vanilla ID.
function X.address(c, inv)
    local path, top = {}
    while c and c:getContainingItem() do
        top = c:getContainingItem()
        if #path >= X.DEPTH or not instanceof(top, "InventoryContainer")
                or top:getWorldItem() or top:getInventory() ~= c then return end
        table.insert(path, 1, top:getID())
        c = top:getContainer()
    end
    if c and (c == inv or X.furniture(c)) then return c, path, top end
end

local function ids(t, max)
    if type(t) ~= "table" or #t > max then return false end
    for i, id in pairs(t) do
        if not validId(i) or i < 1 or i > #t or not validId(id) then return false end
    end
    return true
end

function X.resolve(root, path)
    if not root or not ids(path, X.DEPTH) then return nil end
    local c, top = root, nil
    for i = 1, #path do
        local id = path[i]
        if not validId(id) then return nil end
        local bag = c:getItemWithID(id)
        if not bag or not instanceof(bag, "InventoryContainer") or bag:getContainer() ~= c or bag:getWorldItem()
                or not c:isRemoveItemAllowed(bag) then return nil end
        top = top or bag
        c = bag:getInventory()
        if not c or c:getContainingItem() ~= bag then return nil end
    end
    return c, top
end

-- Each enclosing container gains weight only until the two paths meet.
-- E.g. taking a hammer out of a toolbox onto its own full shelf adds no
-- weight to the shelf. Still apply item restrictions at the actual target.
local function inside(src, parent)
    for i = 1, X.DEPTH do
        local holder = src and src:getContainingItem()
        if not holder then return false end
        src = holder:getContainer()
        if src == parent then return true end
    end
    return false
end

-- A direct move up the same chain does not add the item's weight twice.
-- MaxItemSize still applies when unpacking into an enclosing bag.
function X.unpackFits(src, dest, item)
    if not inside(src, dest) then return false end
    local holder = dest:getContainingItem()
    local limit = holder and holder:getMaxItemSize() or 0
    return limit <= 0 or item:getUnequippedWeight() <= limit
end

local function enoughRoom(player, src, dest, items, weight)
    local c = dest
    while c do
        if c == src or inside(src, c) then
            if c == dest then
                for _, item in ipairs(items) do
                    if not X.unpackFits(src, dest, item) then return false end
                end
            end
            return true
        end
        if c == dest then
            for _, item in ipairs(items) do
                if not c:hasRoomFor(player, item) then return false end
            end
        end
        -- hasRoomFor(weight) treats an entire batch as one oversized item.
        if weight > c:getFreeCapacity(player) + 0.00001 then return false end
        local bag = c:getContainingItem()
        c = bag and bag:getContainer()
    end
    return true
end

local function depthFits(item, depth)
    if not instanceof(item, "InventoryContainer") then return true end
    if depth >= X.DEPTH then return false end
    local children = item:getInventory():getItems()
    for i = 0, children:size() - 1 do
        if not depthFits(children:get(i), depth + 1) then return false end
    end
    return true
end

local function countFits(a, b, items)
    if a == b then return true end
    local limit = getServerOptions():getInteger("ItemNumbersLimitPerContainer")
    if limit <= 0 then return true end
    local n = luautils.countItemsRecursive({b}, b:getContainingItem() and 1 or 0)
    for _, item in ipairs(items) do
        n = n + 1
        if instanceof(item, "InventoryContainer") then
            n = luautils.countItemsRecursive({item:getInventory()}, n)
        end
    end
    return n <= limit
end

-- Resolve again at completion. Another player may have taken the item,
-- moved a parent bag, filled the destination or locked the furniture.
local function check(self)
    local player, a, b, req = self.character, self.fromRoot, self.toRoot, self.request
    -- ActionManager may still have the action after a disconnect. Never move
    -- something to or from a character that has left, even if its ID was reused.
    if not player or not instanceof(player, "IsoPlayer") or player:isDead() or player:isAsleep()
            or getPlayerByOnlineID(player:getOnlineID()) ~= player or type(req) ~= "table"
            or not ids(req.ids, X.BATCH) or #req.ids < 1 or type(req.kind) ~= "string" then return end
    if not X.accessible(player, a) or not X.accessible(player, b) then return end
    local src, outerFrom = X.resolve(a, req.from)
    local dest, outerTo = X.resolve(b, req.to)
    if not src or not dest or src == dest then return end
    local inv = player:getInventory()
    local countRoot = b == inv and outerTo and outerTo:getInventory() or b
    if a == inv then outerFrom = nil end
    if b == inv then outerTo = nil end
    if not outerFrom and not outerTo then return end
    local items, seen, weight, duration = {}, {}, 0, 0
    for i = 1, #req.ids do
        local id = req.ids[i]
        if not validId(id) or seen[id] then return end
        seen[id] = true
        local it = src:getItemWithID(id)
        if not it or it:getContainer() ~= src or it:getFullType() ~= req.kind
                or it:getWorldItem() or it:getIsCraftingConsumed() or it:isHumanCorpse()
                or dest:containsID(id) or ItemContainer.chainContainsContainingItem(dest, id)
                or not src:isRemoveItemAllowed(it) or not dest:isItemAllowed(it)
                or not depthFits(it, #req.to) then return end
        if src == inv and (player:isEquipped(it) or player:isHandItem(it) or (it:getAttachedSlot() or -1) >= 0) then return end
        if a == inv and it:isFavorite() then return end
        if #req.ids > 1 and (it:getWeight() >= 0.1005 or instanceof(it, "InventoryContainer")) then return end
        weight = weight + it:getUnequippedWeight()
        duration = math.max(duration, math.min(3, it:getActualWeight()))
        items[i] = it
    end
    if not enoughRoom(player, src, dest, items, weight)
            or (dest ~= inv and not countFits(a, countRoot, items)) then return end
    -- Same base times, weight cap and traits as Transaction.getDuration.
    duration = duration * ((src == inv or b == inv) and 50 or 120)
    if player:hasTrait(CharacterTrait.DEXTROUS) then duration = duration * 0.5 end
    if player:hasTrait(CharacterTrait.ALL_THUMBS) or player:isWearingAwkwardGloves() then duration = duration * 2 end
    return {src = src, dest = dest, outerFrom = outerFrom, outerTo = outerTo, items = items,
        duration = player:isTimedActionInstant() and 1 or math.max(1, duration)}
end

function X:getDuration()
    if not isServer() then return -1 end
    local job = check(self)
    self.checked = job
    return job and job.duration or 1
end

function X:serverStop()
    self.checked = nil
end

-- Native ordered packets: a world bag has no network address of its own.
-- Replace its top-level snapshot once, including all its contents. Carried
-- bags and plain furniture use the game's ordinary add/remove messages.
local function publish(root, c, outer, items, send, batch)
    if outer then
        root:getParent():flagForHotSave()
        sendReplaceItemInContainer(root, outer, outer)
    elseif #items == 1 then
        send(c, items[1])
    else
        local list = ArrayList.new()
        for _, item in ipairs(items) do list:add(item) end
        batch(c, list)
    end
end

local function move(job)
    for _, item in ipairs(job.items) do
        if job.dest:AddItem(item) ~= item or item:getContainer() ~= job.dest
                or job.src:containsID(item:getID()) or job.dest:getItemWithID(item:getID()) ~= item then return false end
    end
    return true
end

local function restore(job)
    for i = #job.items, 1, -1 do
        local item = job.items[i]
        if item:getContainer() == job.dest or not item:getContainer() then
            pcall(job.src.AddItem, job.src, item)
        end
        if item:getContainer() ~= job.src then
            print("[Knox] could not restore nested item " .. tostring(item:getID()))
        end
    end
end

-- A requested grid position uses the same checked fields as KnoxNet.
-- No unrelated modData or arbitrary target key can be written.
local function checkedPlaces(self, job)
    local places = self.request.places
    if type(places) ~= "table" then places = nil end
    local key = places and KnoxGrid.containerKey(job.dest, self.character)
    local checked, srcKey = {}, nil
    for i, item in ipairs(job.items) do
        -- Another move can start before any client opened the previous
        -- destination. A pending cell there is consumed when leaving it.
        local md = item:hasModData() and item:getModData()
        if md and type(md.knoxP) == "table" then
            srcKey = srcKey or KnoxGrid.containerKey(job.src, self.character)
            if md.knoxP.k == srcKey then checked[md] = false end
        end
        local entry = places and places[i]
        if type(entry) == "table" and type(entry.s) == "string" then
            local p = KnoxNet.accept("knoxP", entry.p)
            local stack = KnoxNet.accept("knoxS", entry.s)
            if p and p.k == key and stack ~= false then
                checked[item:getModData()] = {place = p, stack = stack}
            end
        end
    end
    return checked
end

function X:complete()
    local before = self.checked
    self.checked = nil
    if not isServer() or not before then return false end
    local job = check(self)
    if not job or job.src ~= before.src or job.dest ~= before.dest or #job.items ~= #before.items then return false end
    for i, item in ipairs(job.items) do
        if item ~= before.items[i] then return false end
    end
    local places = checkedPlaces(self, job)
    -- AddItem moves the existing object out of its old container. No client
    -- copy is accepted and no item is constructed here.
    local ok, moved = pcall(move, job)
    if not ok or not moved then
        restore(job)
        if not ok then print("[Knox] nested transfer failed: " .. tostring(moved)) end
        return false
    end
    for md, v in pairs(places) do
        if v then md.knoxP, md.knoxS, md.knoxH = v.place, v.stack, nil
        else md.knoxP = nil end
    end
    -- A world bag cannot have a live hotbar attachment. A stale number
    -- becomes active again as soon as the item reaches pockets (SA_AS).
    if job.outerFrom and job.dest == self.character:getInventory() then
        for _, item in ipairs(job.items) do
            if item:getAttachedSlot() >= 0 then
                item:setAttachedSlot(-1)
                item:setAttachedSlotType(nil)
                item:setAttachedToModel(nil)
            end
        end
    end
    job.src:setExplored(true)
    job.src:setHasBeenLooted(true)
    self.fromRoot:setExplored(true)
    self.fromRoot:setHasBeenLooted(true)
    publish(self.fromRoot, job.src, job.outerFrom, job.items, sendRemoveItemFromContainer, sendRemoveItemsFromContainer)
    if not job.outerTo or job.outerTo ~= job.outerFrom then
        publish(self.toRoot, job.dest, job.outerTo, job.items, sendAddItemToContainer, sendAddItemsToContainer)
    end
    return true
end

return X
