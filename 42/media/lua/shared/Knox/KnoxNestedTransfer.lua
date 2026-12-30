-- Ryen's report, 2026-12-26. B42's ContainerID can address a cupboard, but
-- the inventory of a bag in it is not one of the cupboard's numbered slots.
-- B42.23 also loses paths in bodies, world bags and deeper in cars (MP
-- audit 2026-12-30). Use a normal server-timed action. Only real roots travel
-- as containers. Follow direct item IDs from each root, never a world search.

require "TimedActions/ISBaseTimedAction"
require "luautils"
require "Knox/KnoxGrid"
require "Knox/KnoxNestedFloor"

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
    return type(id) == "number" and id >= -2147483648 and id <= 2147483647 and id == math.floor(id)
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

-- B42.23 ISInventoryPage.refreshBackpacks: neighbouring reachable squares
-- and permitted vehicle parts. Shared by clocks, moves and item data.
function X.reachable(player, sq)
    local here = player:getCurrentSquare()
    return here and sq and here:getZ() == sq:getZ() and math.abs(sq:getX() - here:getX()) <= 1
        and math.abs(sq:getY() - here:getY()) <= 1 and (here == sq or here:canReachTo(sq))
        and (not (isClient() or isServer()) or SafeHouse.isSafehouseAllowLoot(sq, player))
end

function X.onGround(player, item)
    local world = item:getWorldItem()
    if world and not player:getVehicle() and world:getWorldObjectIndex() >= 0 and world:getItem() == item
            and X.reachable(player, world:getSquare()) then return world end
end

function X.owner(player, root)
    if not player or not root or not instanceof(root, "ItemContainer") then return nil end
    if root == player:getInventory() then return player end
    local part = root:getVehiclePart()
    if part then
        local car = part:getVehicle()
        if not car or part:getItemContainer() ~= root or not car:canAccessContainer(part:getIndex(), player) then return nil end
        if player:getVehicle() then return player:getVehicle() == car and car or nil end
        local here = player:getCurrentSquare()
        if not here then return nil end
        for dx = -1, 1 do
            for dy = -1, 1 do
                local sq = getCell():getGridSquare(here:getX() + dx, here:getY() + dy, here:getZ())
                if sq and sq:getVehicleContainer() == car and X.reachable(player, sq) then return car end
            end
        end
        return nil
    end
    if player:getVehicle() then return nil end
    local bag = root:getContainingItem()
    if bag then
        if instanceof(bag, "InventoryContainer") and bag:getInventory() == root then return X.onGround(player, bag) end
        return nil
    end
    local obj = root:getParent()
    if obj and instanceof(obj, "IsoDeadBody") then
        if obj:getStaticMovingObjectIndex() >= 0 and not obj:isAnimal() and obj:getContainer() == root
                and X.reachable(player, obj:getSquare()) then return obj end
        return nil
    end
    obj = X.furniture(root)
    if not obj or not X.reachable(player, obj:getSquare()) then return nil end
    if instanceof(obj, "IsoThumpable") and obj:isLockedToCharacter(player) then return nil end
    return obj
end

function X.accessible(player, root)
    return X.owner(player, root) ~= nil
end

-- Keep only the real root and a bounded path of direct children. A dropped
-- bag is itself a WorldObject root, with or without a temporary floor list.
function X.address(c, inv)
    local path, top = {}
    while c and c:getContainingItem() do
        local bag = c:getContainingItem()
        if not instanceof(bag, "InventoryContainer") or bag:getInventory() ~= c then return end
        if bag:getWorldItem() then return c, path, top end
        if #path >= X.DEPTH then return end
        table.insert(path, 1, bag:getID())
        top, c = bag, bag:getContainer()
    end
    if c and (c == inv or X.furniture(c) or c:getVehiclePart()
            or (c:getParent() and instanceof(c:getParent(), "IsoDeadBody"))) then return c, path, top end
end

-- The native ObjectInVehicle lookup only searches the part's direct items.
-- Player bags at all depths and the first bag in a car already work (tested
-- with the B42.23 ContainerID reader and writer, audit 2026-12-30).
function X.needsPath(root, path, inv)
    return root ~= nil and root ~= inv and #path > (root:getVehiclePart() and 1 or 0)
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
        c = bag and not bag:getWorldItem() and bag:getContainer()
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
local function check(self, before)
    local player, a, b, req = self.character, self.fromRoot, self.toRoot, self.request
    -- ActionManager may still have the action after a disconnect. Never move
    -- something to or from a character that has left, even if its ID was reused.
    if not player or not instanceof(player, "IsoPlayer") or player:isDead() or player:isAsleep()
            or getPlayerByOnlineID(player:getOnlineID()) ~= player or type(req) ~= "table"
            or not ids(req.ids, X.BATCH) or #req.ids < 1 or type(req.kind) ~= "string" then return end
    local fromOwner = X.owner(player, a)
    if not fromOwner then return end
    local toOwner = a == b and fromOwner or X.owner(player, b)
    if not toOwner then return end
    local src, outerFrom = X.resolve(a, req.from)
    local dest, outerTo = X.resolve(b, req.to)
    if not src or not dest or src == dest then return end
    local inv = player:getInventory()
    local countRoot = b == inv and outerTo and outerTo:getInventory() or b
    local fromPath, toPath = X.needsPath(a, req.from, inv), X.needsPath(b, req.to, inv)
    if not fromPath and not toPath then return end
    local floor
    if req.floor ~= nil then
        if a ~= b or (req.floor == "take" and not toPath) or (req.floor ~= "take" and not fromPath) then return end
        floor = KnoxNestedFloor.check(player, req, src, fromOwner, before)
        if not floor then return end
        if floor.world then src = floor.list else dest = floor.list end
    end
    -- In a mixed move the first vehicle bag can be addressed, but B42's
    -- sendAdd/RemoveItemToContainer only dispatches for a character, a
    -- parent or a dropped item. Send its snapshot from the part as well.
    if a == inv then outerFrom = nil end
    if b == inv then outerTo = nil end
    local items, seen, weight, duration = {}, {}, 0, 0
    for i = 1, #req.ids do
        local id = req.ids[i]
        if not validId(id) or seen[id] then return end
        seen[id] = true
        local it = floor and floor.item or src:getItemWithID(id)
        if not it or it:getFullType() ~= req.kind
                or (not (floor and floor.world) and (it:getContainer() ~= src or it:getWorldItem()))
                or it:getIsCraftingConsumed() or it:isHumanCorpse()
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
    if not floor or floor.world then
        if not enoughRoom(player, src, dest, items, weight)
                or (dest ~= inv and not countFits(floor and src or a, countRoot, items)) then return end
    end
    -- Same base times, weight cap and traits as Transaction.getDuration.
    duration = duration * ((src == inv or b == inv) and 50 or 120)
    if floor and not floor.world then duration = duration * 0.2 end
    if player:hasTrait(CharacterTrait.DEXTROUS) then duration = duration * 0.5 end
    if player:hasTrait(CharacterTrait.ALL_THUMBS) or player:isWearingAwkwardGloves() then duration = duration * 2 end
    return {src = src, dest = dest, outerFrom = outerFrom, outerTo = outerTo, items = items,
        fromOwner = fromOwner, toOwner = toOwner, floor = floor,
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
function X.publish(root, top, owner)
    owner:flagForHotSave()
    if instanceof(owner, "IsoDeadBody") and (owner:isEquipped(top) or owner:isAttachedItem(top)) then
        -- Replace takes equipment off the body. With the same ID Add only
        -- swaps a bag's contents. Mark this packet so KnoxBodyBag can fix
        -- their owner or update a gun or alarm in place.
        local md = top:getModData()
        local previous = md.knoxBodySnapshot
        md.knoxBodySnapshot = owner:getObjectIDAsLong()
        local ok, err = pcall(sendAddItemToContainer, root, top)
        md.knoxBodySnapshot = previous
        if not ok then error(err) end
        return
    end
    sendReplaceItemInContainer(root, top, top)
end

local function publish(root, owner, c, outer, items, send, batch)
    if outer then
        X.publish(root, outer, owner)
    elseif #items == 1 then
        send(c, items[1])
    else
        local list = ArrayList.new()
        for _, item in ipairs(items) do list:add(item) end
        batch(c, list)
    end
end

local function move(job, player)
    if job.floor then return KnoxNestedFloor.move(job, player) end
    for _, item in ipairs(job.items) do
        if job.dest:AddItem(item) ~= item or item:getContainer() ~= job.dest
                or job.src:containsID(item:getID()) or job.dest:getItemWithID(item:getID()) ~= item then return false end
    end
    return true
end

local function restore(job)
    if job.floor then return KnoxNestedFloor.restore(job) end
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
    -- Check both ends using the same lock and part as the clients.
    local key = places and KnoxGrid.containerKey(job.dest, self.character, true)
    local checked, srcKey = {}, nil
    for i, item in ipairs(job.items) do
        -- Another move can start before any client opened the previous
        -- destination. A pending cell there is consumed when leaving it.
        local md = item:hasModData() and item:getModData()
        if md and type(md.knoxP) == "table" then
            srcKey = srcKey or KnoxGrid.containerKey(job.src, self.character, true)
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

-- A bag snapshot is a B42 Replace packet. For a vehicle it measures the
-- old contents before installing the new bag. Publish the part's actual
-- weight with the game's next vehicle update (MP audit, 2026-12-30).
function X.vehicleWeight(root, owner, changedOnly)
    local part = root:getVehiclePart()
    if not part then return end
    local weight = root:getCapacityWeight()
    local old = changedOnly and part:getContainerContentAmount()
    if old == weight then return end
    local oldMass = changedOnly and owner:getMass()
    part:setContainerContentAmount(weight)
    -- VehiclePart clamps to nominal capacity. The car's mass still changes
    -- above it (e.g. Organized), so clients must run updateTotalMass too.
    if not changedOnly or old ~= part:getContainerContentAmount() or oldMass ~= owner:getMass() then
        owner:transmitPartModData(part)
        return true
    end
end

local function vehiclePart(player, ref)
    if type(ref) ~= "table" or not validId(ref.v) or ref.v < 0 or ref.v > 32767
            or not validId(ref.i) or ref.i < 0 then return end
    local car = getVehicleById(ref.v)
    if not car or car:getId() ~= ref.v or ref.i >= car:getPartCount() then return end
    local part = car:getPartByIndex(ref.i)
    local root = part and part:getItemContainer()
    if not root or root:getVehiclePart() ~= part or X.owner(player, root) ~= car then return end
    local c = root
    if ref.bag ~= nil then
        if not validId(ref.bag) then return end
        c = X.resolve(root, {ref.bag})
        if not c then return end
    end
    return root, car, c
end

-- Native Transaction.updateItem changes the inventory. Only the clients'
-- direct add/remove packets also adjust the part, so saves and bags can
-- retain the old mass. A completion hint never supplies weight or moves
-- items. Validate both endpoints before refreshing either one.
function X.vehicleBag(player, args)
    if not isServer() or not player or not instanceof(player, "IsoPlayer") or player:isDead() or player:isAsleep()
            or getPlayerByOnlineID(player:getOnlineID()) ~= player or type(args) ~= "table"
            or not validId(args.id) then return end
    local src, a, from, dest, b, to
    if args.from ~= nil then
        src, a, from = vehiclePart(player, args.from)
        if not src then return end
    end
    if args.to ~= nil then
        dest, b, to = vehiclePart(player, args.to)
        if not dest then return end
    end
    if from == to or (from and from:getItemWithID(args.id)) then return end
    -- In A -> B -> C, B may already be empty when A's hint arrives.
    -- Its absence at A still matters. Never restore an earlier weight.
    if src and src ~= dest then X.vehicleWeight(src, a, true) end
    if not dest then return end
    local item = to:getItemWithID(args.id)
    local intoOwnBag = src == dest and from == src
    if (not item or item:getContainer() ~= to)
            and not (intoOwnBag and dest:getItemWithIDRecursiv(args.id)) then return end
    if not X.vehicleWeight(dest, b, true) and intoOwnBag then
        -- From the part into its own bag: client Remove subtracts the item
        -- but ObjectInVehicle Add never puts its weight back. Republish the
        -- unchanged value without recalculating the car's mass.
        b:transmitPartModData(dest:getVehiclePart())
    end
end

function X:complete()
    local before = self.checked
    self.checked = nil
    if not isServer() or not before then return false end
    local job = check(self, before)
    if not job or job.src ~= before.src or job.dest ~= before.dest or #job.items ~= #before.items then return false end
    for i, item in ipairs(job.items) do
        if item ~= before.items[i] then return false end
    end
    local drop = job.floor and not job.floor.world
    local places, pending
    if drop then
        -- Floor positions are private to the client. Never put a pending
        -- cell from the old bag into a raw world packet.
        local md = job.items[1]:getModData()
        pending, md.knoxP = md.knoxP, nil
    else
        places = checkedPlaces(self, job)
    end
    -- AddItem moves the existing object out of its old container. No client
    -- copy is accepted and no item is constructed here.
    local ok, moved = pcall(move, job, self.character)
    if not ok or not moved then
        if drop then job.items[1]:getModData().knoxP = pending end
        restore(job)
        if not ok then print("[Knox] nested transfer failed: " .. tostring(moved)) end
        return false
    end
    if places then
        for md, v in pairs(places) do
            if v then md.knoxP, md.knoxS, md.knoxH = v.place, v.stack, nil
            else md.knoxP = nil end
        end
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
    if not job.floor or not job.floor.world then
        job.src:setExplored(true)
        job.src:setHasBeenLooted(true)
        self.fromRoot:setExplored(true)
        self.fromRoot:setHasBeenLooted(true)
    end
    if job.floor then
        X.publish(self.fromRoot, job.outerFrom or job.outerTo, job.fromOwner)
        X.vehicleWeight(self.fromRoot, job.fromOwner)
        return true
    end
    publish(self.fromRoot, job.fromOwner, job.src, job.outerFrom, job.items, sendRemoveItemFromContainer, sendRemoveItemsFromContainer)
    if not job.outerTo or job.outerTo ~= job.outerFrom then
        publish(self.toRoot, job.toOwner, job.dest, job.outerTo, job.items, sendAddItemToContainer, sendAddItemsToContainer)
    end
    if self.fromRoot ~= self.toRoot then
        X.vehicleWeight(self.fromRoot, job.fromOwner)
        X.vehicleWeight(self.toRoot, job.toOwner)
    elseif job.outerTo and job.outerTo ~= job.outerFrom then
        -- Same compartment, separate packets. The client already
        -- subtracted the item before Replace reads the destination bag.
        -- Its final amount is short by exactly that item's weight.
        X.vehicleWeight(self.toRoot, job.toOwner)
    end
    return true
end

return X
