-- Author's MP audit, 2026-12-30. A floor list is a temporary view, never
-- a network root. Only one side can be loose on the ground. The other
-- side must be a bag that B42's ContainerID could not address directly.
require "TimedActions/ISTransferAction"
require "TimedActions/ISDropVehicleItemAction"

KnoxNestedFloor = KnoxNestedFloor or {}
local F = KnoxNestedFloor

function F.list(c)
    return c and c:getType() == "floor" and not c:getParent() and not c:getContainingItem() and not c:getVehiclePart()
end

-- Pick up only the world object from the original square. A second action
-- for the same ID cannot follow the item after it was moved or picked up.
local function onSquare(sq, id, kind)
    local objects = sq and sq:getWorldObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local world = objects:get(i)
        local item = world:getItem()
        if item and item:getID() == id and item:getFullType() == kind and item:getWorldItem() == world
                and world:getSquare() == sq and world:getObjectIndex() >= 0 then return item end
    end
end

function F.pickup(player, req)
    local here = player:getCurrentSquare()
    if not here or player:getVehicle() or req.z ~= here:getZ() or type(req.x) ~= "number"
            or type(req.y) ~= "number" or req.x ~= math.floor(req.x) or req.y ~= math.floor(req.y)
            or math.abs(req.x - here:getX()) > 1 or math.abs(req.y - here:getY()) > 1 then return end
    local sq = getCell():getGridSquare(req.x, req.y, req.z)
    local item = onSquare(sq, req.ids[1], req.kind)
    if item and KnoxNestedTransfer.onGround(player, item) then return item end
end

-- On the client the world packet arrives before the floor UI is refilled.
-- Find the server's chosen square only to restore our own drop position.
function F.arrived(player, req)
    local here = player:getCurrentSquare()
    if not here then return end
    local cell = getCell()
    local radius = req.floor == "door" and 2 or 1
    for dy = -radius, radius do
        for dx = -radius, radius do
            local sq = cell:getGridSquare(here:getX() + dx, here:getY() + dy, here:getZ())
            local item = onSquare(sq, req.ids[1], req.kind)
            if item then return item end
        end
    end
end

local function itemCount(item)
    if instanceof(item, "InventoryContainer") then return luautils.countItemsRecursive({item:getInventory()}, 1) end
    return 1
end

local function countFits(sq, item, alreadyHere)
    local limit = getServerOptions():getInteger("ItemNumbersLimitPerContainer")
    if limit <= 0 or alreadyHere then return true end
    local objects = sq:getWorldObjects()
    if objects:isEmpty() then return true end  -- B42 allows one full bag on an empty square
    local n = itemCount(item)
    for i = 0, objects:size() - 1 do
        local other = objects:get(i):getItem()
        if other then n = n + itemCount(other) end
        if n > limit then return false end
    end
    return true
end

-- Author's audit, 2026-12-30. CarLuxury's seat and door centre are
-- 1.0105 tiles apart. On a tile boundary the *server's* door square can
-- be two columns (or rows) away. Check both edges and the intervening
-- floor. Don't enlarge the reach of a player on foot or of a pickup.
local function clearVia(player, sq, x, y)
    local mid = getCell():getGridSquare(x, y, sq:getZ())
    return mid and KnoxNestedTransfer.reachable(player, mid) and ISTransferAction:canDropOnFloor(mid, player)
        and mid:canReachTo(sq) and not mid:isBlockedTo(sq) and not mid:isWindowTo(sq)
end

function F.doorReach(player, sq)
    local here = player:getCurrentSquare()
    if not here or here:getZ() ~= sq:getZ() then return false end
    local x, y, tx, ty = here:getX(), here:getY(), sq:getX(), sq:getY()
    local dx, dy = math.abs(tx - x), math.abs(ty - y)
    if dx <= 1 and dy <= 1 then return KnoxNestedTransfer.reachable(player, sq) end
    if dx * dx + dy * dy > 5 or ((isClient() or isServer()) and not SafeHouse.isSafehouseAllowLoot(sq, player)) then return false end
    -- If the car is at an angle, both possible paths must be clear.
    if dx == 2 then
        local mx = (x + tx) / 2
        return clearVia(player, sq, mx, y) and (y == ty or clearVia(player, sq, mx, ty))
    end
    local my = (y + ty) / 2
    return clearVia(player, sq, x, my) and (x == tx or clearVia(player, sq, tx, my))
end

-- TransactionManager.floorHasRoomFor subtracts the item if already in
-- a bag on this square. The older shared Lua version omits that check.
local function fits(sq, player, floor, item, door)
    if door then
        if not F.doorReach(player, sq) then return false end
    elseif not KnoxNestedTransfer.reachable(player, sq) then return false end
    if not ISTransferAction:canDropOnFloor(sq, player) then return false end
    local weight = item:getUnequippedWeight()
    local present = item:isOnGroundOrInsideBagOnSquare(sq)
    local load = sq:getTotalWeightOfItemsOnFloor() - (present and weight or 0)
    local capacity = floor:getEffectiveCapacity(player)
    if door and load + weight > 50 then return false end
    return load < capacity and (ItemContainer.floatingPointCorrection(load) + weight <= capacity or weight >= capacity)
        and countFits(sq, item, present)
end

-- Same opening as KnoxLootPanel.canDropFromCar and the game's Drop.
-- The server derives the door and square from the character's seat.
function F.exitSquare(player, vehicle)
    if not vehicle or player:getVehicle() ~= vehicle
            or ((isClient() or isServer()) and getVehicleById(vehicle:getId()) ~= vehicle) then return end
    local seat = vehicle:getSeat(player)
    if seat < 0 then return end
    local part = vehicle:getPassengerDoor(seat)
    if not part then return end
    local door = part:getDoor()
    local wp = part:getChildWindow()
    local window = wp and wp:getWindow()
    if door and not door:isOpen() and window and not (window:isOpen() or window:isDestroyed()) then return end
    local area = part:getArea()
    if not area or not vehicle:getAreaCenter(area) then return end
    return vehicle:getSquareForArea(area), part, seat, window
end

local function destination(player, floor, item, mode, owner)
    local car = player:getVehicle()
    if mode == "door" then
        if not car or car ~= owner then return end
        local sq, part, seat, window = F.exitSquare(player, car)
        if sq and fits(sq, player, floor, item, true) then return sq, part, seat, window end
        return
    end
    if car or mode ~= "drop" then return end
    local here = player:getCurrentSquare()
    if fits(here, player, floor, item) then return here end
    for dy = -1, 1 do
        for dx = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local sq = getCell():getGridSquare(here:getX() + dx, here:getY() + dy, here:getZ())
                if sq and fits(sq, player, floor, item) then return sq end
            end
        end
    end
end

function F.allowed(item)
    -- These become different kinds of world objects and have their own
    -- actions. A simple AddWorldInventoryItem cannot be undone for them.
    return item and not item:isFavorite() and not item:getIsCraftingConsumed()
        and not item:isForceDropHeavyItem() and not item:isHumanCorpse() and not item:isAnimalCorpse()
        and not instanceof(item, "AnimalInventoryItem") and not item:hasTag(ItemTag.GENERATOR)
        and not string.find(item:getFullType(), ".Generator", 1, true)
end

function F.check(player, req, src, owner, before)
    local here, take = player:getCurrentSquare(), req.floor == "take"
    if not here or #req.ids ~= 1 or (take and #req.from ~= 0) or (not take and #req.to ~= 0) then return end
    local old = before and before.floor
    if before and (not old or old.mode ~= req.floor) then return end
    -- B42 ISDropVehicleItemAction:update follows the same passenger door
    -- while driving. Never reuse the old ground square or follow a new seat.
    if old and req.floor == "door" then
        if before.fromOwner ~= owner or old.key ~= owner:getKeyId() or old.here:getZ() ~= here:getZ() then return end
    elseif old and old.here ~= here then return end
    local list = old and old.list or ItemContainer.new("floor", here, nil)
    local item, world, square, door, seat, window
    if take then
        item = F.pickup(player, req)
        if not F.allowed(item) or (item:getContainer() and not F.list(item:getContainer())) then return end
        world = item:getWorldItem()
        square = world:getSquare()
    else
        item = src:getItemWithID(req.ids[1])
        if not F.allowed(item) or item:getWorldItem() or item:getContainer() ~= src or src:getParent()
                or src:getCharacter() then return end
        square, door, seat, window = destination(player, list, item, req.floor, owner)
        if not square then return end
    end
    if old and (old.world ~= world or old.door ~= door or old.seat ~= seat or old.window ~= window
            or (door and old.panel ~= door:getDoor())
            or (not door and old.square ~= square)) then return end
    return {here = here, square = square, mode = req.floor, world = world, door = door, list = list, item = item,
        seat = seat, window = window, panel = door and door:getDoor(), key = door and owner:getKeyId()}
end

-- Use the game's own placement, radio binding, animal-zone updates and
-- world packets. Its sendRemoveItemFromContainer does nothing for a loose
-- floor list or a nested bag without a parent. X publishes the bag once.
function F.move(job, player)
    local f, item = job.floor, job.items[1]
    ISTransferAction:transferItem(player, item, job.src, job.dest, f.square)
    if f.world then
        return not item:getWorldItem() and item:getContainer() == job.dest
            and job.dest:getItemWithID(item:getID()) == item and f.world:getWorldObjectIndex() < 0
    end
    local world = item:getWorldItem()
    return world and world:getSquare() == f.square and world:getWorldObjectIndex() >= 0 and not item:getContainer()
end

function F.restore(job)
    local f, item = job.floor, job.items[1]
    if not f.world then
        if not item:getWorldItem() and (not item:getContainer() or item:getContainer() == f.list) then
            job.src:AddItem(item)
        end
    elseif f.world:getWorldObjectIndex() >= 0 then
        if item:getContainer() == job.dest then job.dest:Remove(item) end
        item:setWorldItem(f.world)
    elseif not item:getContainer() and not item:getWorldItem() then
        -- A mod may reject an item from its add hook after removal.
        local x, y = 0.5, 0.5
        f.square:AddWorldInventoryItem(item, x, y, f.square:getApparentZ(x, y) - f.square:getZ())
    end
end

-- Only Knox's car-floor grid. In B42.23 the local update follows the
-- door. NetTimedAction never runs it on the server. Resolve the SAME
-- opening again at completion, not a square sent from the client.
KnoxDoorDrop = KnoxDoorDrop or (ISDropVehicleItemAction or ISBaseTimedAction):derive("KnoxDoorDrop")
local D = KnoxDoorDrop

-- NetTimedAction reads these exact field names. The server obtains the
-- item and vehicle from the actor. The grid cell stays with the client.
function D:new(character, spec)
    local a = ISBaseTimedAction.new(self, character)
    a.spec = spec
    return a
end

local function opening(a, bind)
    local p, s = a.character, a.spec
    if not p or not instanceof(p, "IsoPlayer") or p:isDead() or p:isAsleep() or type(s) ~= "table"
            or (isServer() and getPlayerByOnlineID(p:getOnlineID()) ~= p)
            or (not isServer() and getSpecificPlayer(0) ~= p) then return end
    local v = p:getVehicle()
    if not v or v:isRemovedFromWorld() or v:getId() ~= s.car or v:getKeyId() ~= s.key then return end
    local sq, door, seat, window = F.exitSquare(p, v)
    if not sq or seat ~= s.seat or door:getId() ~= s.door or sq:getZ() ~= s.z
            or not F.doorReach(p, sq) or not ISTransferAction:canDropOnFloor(sq, p) then return end
    if bind then
        a.vehicle, a.door, a.window, a.panel = v, door, window, door:getDoor()
    elseif a.vehicle ~= v or a.door ~= door or a.window ~= window or a.panel ~= door:getDoor() then return end
    return sq
end

local function inPocket(a, bind)
    local s, inv = a.spec, a.character:getInventory()
    local id = s.id
    if type(id) ~= "number" or id < -2147483648 or id > 2147483647 or id ~= math.floor(id) then return end
    local it = inv:getItemWithID(id)
    if not F.allowed(it) or it:getFullType() ~= s.kind or it:getContainer() ~= inv or it:getWorldItem()
            or (not bind and it ~= a.item) then return end
    -- A client can still see the old equipment after the server cleared it.
    -- The server and SP always require the actual unequipped item.
    local u = a.knoxRelease
    if u and (not u.knoxDone or u.item ~= it or u.character ~= a.character) then return end
    local main = s.primary and a.character:getPrimaryHandItem()
    local off = s.secondary and a.character:getSecondaryHandItem()
    if (main and main ~= it) or (off and off ~= it) then return end
    local worn = s.worn and a.character:getWornItems()
    if worn then
        local slot = it:getBodyLocation() or it:canBeEquipped()
        local group = worn:getBodyLocationGroup()
        if slot and group:getLocation(slot) and not group:isMultiItem(slot) then
            local current = worn:getItem(slot)
            if current and current ~= it then return end
        end
    end
    if it:isEquipped() and not (u and isClient() and (main or off
            or (worn and worn:getLocation(it) == u.knoxWorn))) then return end
    if bind then a.item = it end
    return it
end

local function room(a, sq)
    return sq:getTotalWeightOfItemsOnFloor() + a.item:getUnequippedWeight() <= 50
        and (not (isClient() or isServer()) or countFits(sq, a.item, false))
end

function D:getDuration()
    if isServer() then
        local sq = opening(self, true)
        if not sq or not inPocket(self, true) or not room(self, sq) then return 1 end
        self.dropSquare = sq
        self.rotation = ZombRand(360)
        self.readyToDrop = true
    end
    return ISDropVehicleItemAction.getDuration(self)
end

function D:serverStop()
    self.readyToDrop = nil
end

function D:isValid()
    local sq = opening(self)
    if not sq then return false end
    -- A preceding transfer from a seat/bag may have replaced our local
    -- item. After start B42 caches wasValid until the server replies.
    if not self.readyToDrop and not inPocket(self, self.fromBag and isClient()) then return false end
    self.dropSquare = sq
    return ISDropVehicleItemAction.isValid(self)
end

function D:complete()
    if not self.readyToDrop or isClient() then return false end
    self.readyToDrop = nil
    local sq = opening(self)
    if not sq or not inPocket(self) or not room(self, sq) then return false end
    self.dropSquare = sq
    local ok = ISDropVehicleItemAction.complete(self)
    local world = self.item:getWorldItem()
    if not world then
        -- Stock B42 always binds a world object for these items. A mod
        -- can refuse the add, but the stock drop still removes the item.
        -- Keep the same instance and compensate only that removal.
        local inv = self.character:getInventory()
        if not self.item:getContainer() and not inv:containsID(self.spec.id) then
            local back = inv:AddItem(self.item)
            if back == self.item and isServer() then sendAddItemToContainer(inv, back) end
        end
        return false
    end
    if ok and not isServer() and self.localDrop then
        KnoxNestedTransfer.localCarDrop(self.localDrop, world)
    end
    return ok
end

return F
