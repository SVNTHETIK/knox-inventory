-- The real shared command at both endpoints. Keep a direct ID map in each
-- container and a separate world-item list, as on a B42 dedicated server.
local W = KnoxWeaponParts
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL parts: " .. name) end
end

local function list(t)
    return {size = function() return #t end, get = function(_, i) return t[i + 1] end}
end
function instanceof(obj, name) return obj and obj.kind == name end
local side, packet, replies, added, removed, synced, replaced = "client", nil, 0, 0, 0, 0, 0
local snapshots = 0
function isClient() return side == "client" end
function isServer() return side == "server" end
local ground, objects, bodies = {}, {}, {}
local sq = {x = 17, y = 41}
function sq:getX() return self.x end
function sq:getY() return self.y end
function sq:getZ() return 0 end
function sq:getWorldObjects() return list(ground) end
function sq:getObjects() return list(objects) end
function sq:getDeadBodys() return list(bodies) end
function sq:transmitRemoveItemFromSquare(w) w.transmitted = true end
function sq:removeWorldObject(w)
    for i, world in ipairs(ground) do if world == w then table.remove(ground, i) return end end
end
function sq:getVehicleContainer() return self.vehicle end
function getCell()
    return {getGridSquare = function(_, x, y, z) if x == sq.x and y == sq.y and z == 0 then return sq end end}
end
local allowed = true
SafeHouse = {isSafehouseAllowLoot = function() return allowed end}
DesignationZoneAnimal = {removeItemFromGround = function(w) w.cleared = true end}
IsoObjectChange = {SWAP_ITEM = "SWAP_ITEM"}

local function container(kind, parent)
    local c = {kind = "ItemContainer", entries = {}, parent = parent}
    function c:getType() return kind end
    function c:getParent() return self.parent end
    function c:getContainingItem() return self.bag end
    function c:getVehiclePart() return self.part end
    function c:isRemoveItemAllowed(it) return self.locked ~= it end
    function c:getItemWithID(id) return self.entries[id] end
    function c:getItemWithIDRecursiv(id)
        if self.entries[id] then return self.entries[id] end
        for _, it in pairs(self.entries) do
            local nested = it.inv and it.inv:getItemWithIDRecursiv(id)
            if nested then return nested end
        end
    end
    function c:AddItem(item)
        if self.noRoom or self.entries[item.id] then return nil end
        item.parent = self
        self.entries[item.id] = item
        return item
    end
    function c:Remove(item)
        if self.stuck then return end
        if self.entries[item.id] == item then
            self.entries[item.id], item.parent = nil, nil
        end
    end
    return c
end

local p = {kind = "IsoGameCharacter"}
local inv = container("none", p)
function p:getInventory() return inv end
function p:isDead() return self.dead end
function p:isAsleep() return self.asleep end
function p:getOnlineID() return 1 end
function p:getCurrentSquare() return sq end
function p:getVehicle() return self.vehicle end
function p:getPrimaryHandItem() return self.primary end
function p:getSecondaryHandItem() return self.secondary end
function p:setPrimaryHandItem(it) self.primary = it end
function p:setSecondaryHandItem(it) self.secondary = it end
function getPlayerByOnlineID(id) if id == 1 and not p.gone then return p end end

local function item(c, kind, id)
    local it = {kind = kind, id = id}
    function it:getID() return self.id end
    function it:getFullType() return "Base." .. kind end
    function it:getContainer() return self.parent end
    function it:getWorldItem() return self.world end
    function it:setWorldItem(w) self.world = w end
    function it:isHidden() return self.hidden end
    function it:getIsCraftingConsumed() return self.used end
    if kind == "InventoryContainer" then
        it.inv = container("bag")
        it.inv.bag = it
        function it:getInventory() return self.inv end
    elseif kind == "HandWeapon" then
        function it:getModData() self.md = self.md or {} return self.md end
        function it:getWeaponPart(slot) if slot == "scope" then return self.fitted end end
        function it:getAllWeaponParts() return list({self.fitted}) end
        function it:isBroken() return self.broken end
        function it:attachWeaponPart(actor, part) if not self.noFit then self.fitted = part end end
        function it:detachWeaponPart(actor, part) if self.fitted == part and not self.stuck then self.fitted = nil end end
    elseif kind == "WeaponPart" then
        function it:getPartType() return "scope" end
        function it:canAttach(actor, weapon) return actor == p and not self.noAttach end
        function it:canDetach(actor, weapon) return actor == p and not self.noDetach end
    end
    if c then c:AddItem(it) end
    return it
end
local function drop(it)
    if it.parent then it.parent:Remove(it) end
    local w = {kind = "IsoWorldInventoryObject"}
    function w:getSquare() return sq end
    function w:getItem() return it end
    function w:getWorldObjectIndex() return it.world == self and 1 or -1 end
    function w:sendObjectChange(name) self.change = name end
    function w:flagForHotSave() self.saved = true end
    it.world = w
    table.insert(ground, w)
    return w
end

function sendClientCommand(player, module, name, args)
    assert(player == p and module == "Knox" and name == "weaponPart")
    packet = args
end
function sendServerCommand(player, module, name, args)
    assert(player == p and module == "Knox" and name == "weaponPart")
    replies = replies + 1
end
function syncHandWeaponFields(player, gun)
    assert(player == p and gun.kind == "HandWeapon")
    synced = synced + 1
end
function sendAddItemToContainer(c, part)
    if part.kind == "HandWeapon" then
        assert(c:getItemWithID(part.id) == part and c:getParent():isEquipped(part)
            and part:getModData().knoxBodySnapshot == c:getParent():getObjectIDAsLong())
        snapshots = snapshots + 1
        return
    end
    assert(c == inv and c:getItemWithID(part.id) == part)
    added = added + 1
end
function sendRemoveItemFromContainer(c, part)
    assert(not c:getItemWithID(part.id))
    removed = removed + 1
end
function sendReplaceItemInContainer(c, old, current)
    assert(old == current and old.parent == c)
    replaced = replaced + 1
end

local bag = item(inv, "InventoryContainer", 8)
local inner = item(bag.inv, "InventoryContainer", -7)
local gun = item(inner.inv, "HandWeapon", 100)
local part = item(inv, "WeaponPart", -1)
local function request(off)
    packet, side = nil, "client"
    local ok = W.request(p, gun, part, off)
    side = "server"
    return ok and packet
end
local function accept(a) return W.server(p, a) end
local function rejected(label, a)
    local r, s = replies, synced + replaced + added + removed
    local ok, changed = pcall(accept, a)
    check(label, ok and not changed and replies == r and s == synced + replaced + added + removed)
end

local a = request(false)
check("no prediction before server", a and not gun.fitted and part.parent == inv
    and a.gun.mine and a.gun.path[1] == 8 and a.gun.path[2] == -7 and a.part.id == -1)
rejected("missing intent", nil)
rejected("missing gun", {off = true, part = {}})
rejected("no implied attach", {part = a.part, gun = a.gun})
rejected("broken address", {off = false, part = a.part, gun = {id = 100, mine = true, path = 3}})
for _, flag in ipairs({"dead", "asleep", "gone"}) do
    p[flag] = true
    rejected(flag, a)
    p[flag] = nil
end
gun.broken = true
rejected("broken gun", a)
gun.broken, part.used = nil, true
rejected("consumed part", a)
part.used, part.hidden = nil, true
rejected("hidden part", a)
part.hidden, gun.hidden = nil, true
rejected("hidden gun", a)
gun.hidden, part.noAttach = nil, true
rejected("canAttach changed", a)
part.noAttach, gun.noFit = nil, true
rejected("slot refused attachment", a)
gun.noFit, inv.stuck = nil, true
rejected("remove failed", a)
check("remove failure rolls attachment back", not gun.fitted and inv:getItemWithID(-1) == part)
inv.stuck, inv.locked = nil, bag
rejected("ancestor inaccessible", a)
check("client refuses inaccessible ancestor", not request(false) and not packet)
inv.locked = nil
inv:Remove(part)
inner.inv:AddItem(part)
rejected("part moved to another bag", a)
a = request(false)
p.primary, p.secondary = part, part
check("part in the same carried bag", accept(a) and gun.fitted == part and not part.parent
    and not p.primary and not p.secondary and removed == 1 and synced == 1 and replies == 1)
rejected("late second attachment", a)
local off = request(true)
check("no part snapshot sent", off and off.part.id == -1 and not off.part.mine and not off.part.path)
part.noDetach = true
rejected("canDetach changed", off)
part.noDetach, gun.stuck = nil, true
rejected("detach refused", off)
gun.stuck, inv.noRoom = nil, true
rejected("no room for detached part", off)
check("failed add leaves the slot intact", gun.fitted == part and not part.parent)
inv.noRoom = nil
local duplicate = item(bag.inv, "WeaponPart", -1)
rejected("ID already present in another pocket", off)
bag.inv:Remove(duplicate)
check("detach returns to the player", accept(off) and inv:getItemWithID(-1) == part
    and not gun.fitted and added == 1 and synced == 2 and replies == 2)
rejected("double click", off)
check("same part only once", inv:getItemWithID(-1) == part and added == 1)

local gw, pw = drop(gun), drop(part)
local floor = request(false)
check("both loose", floor and floor.gun.loose and floor.part.loose and not floor.part.path)
allowed = false
rejected("safehouse denied", floor)
allowed = true
sq.x = sq.x + 2
rejected("left behind", floor)
sq.x = sq.x - 2
check("world object consumed once", accept(floor) and pw.cleared and pw.transmitted
    and not part.world and gun.fitted == part and #ground == 1 and gw.change == "SWAP_ITEM")
rejected("no repeat world removal", floor)
check("loose gun returns loose part", accept(request(true)) and not gun.fitted and part.parent == inv)

local owner = {}
local cupboard = container("counter", owner)
objects[1] = owner
function owner:getObjectIndex() return 0 end
function owner:getContainerIndex(c) return c == cupboard and 0 or -1 end
function owner:getContainerByIndex(i) if i == 0 then return cupboard end end
function owner:getContainerCount() return 1 end
function owner:getSquare() return sq end
function owner:flagForHotSave() self.saved = true end
sq:removeWorldObject(gw)
gun.world = nil
cupboard:AddItem(gun)
local inCup = request(false)
check("zero-based world address", inCup.gun.object == 0 and inCup.gun.index == 0)
inCup.gun.index = 1
rejected("wrong container index", inCup)
inCup.gun.index = 0
check("direct world update", accept(inCup) and owner.saved and replaced == 1)
check("world removal", accept(request(true)) and replaced == 2)

local body = {kind = "IsoDeadBody", getSquare = owner.getSquare, flagForHotSave = owner.flagForHotSave}
local corpse = container("inventorymale", body)
bodies[1] = body
function body:getContainer() return corpse end
function body:getObjectIDAsLong() return 199 end
function body:getStaticMovingObjectIndex() return 0 end
function body:isAnimal() return false end
function body:isEquipped(it) return self.held == it end
function body:isAttachedItem(it) return false end
cupboard:Remove(gun)
corpse:AddItem(gun)
body.held = gun
local inHand = request(false)
inHand.gun.body = 200
rejected("another body", inHand)
inHand.gun.body = 199
local before = synced
check("one snapshot for everyone, no undressing", accept(inHand) and synced == before and body.saved
    and replaced == 2 and snapshots == 1 and not gun:getModData().knoxBodySnapshot)
local here = p.getCurrentSquare
p.getCurrentSquare = function() return {getX = function() return 20 end, getZ = function() return 0 end} end
check("no client detachment from three tiles away", not request(true) and not packet and gun.fitted == part)
p.getCurrentSquare = here
check("detach still held", accept(request(true)) and synced == before and snapshots == 2)

local car, mount = {kind = "BaseVehicle", flagForHotSave = owner.flagForHotSave}, {}
local trunk = container("TruckBed", car)
trunk.part = mount
sq.vehicle = car
function car:getId() return 27 end
function car:getPartById(slot) if slot == "TruckBed" then return mount end end
function car:canAccessContainer(index, actor) return not self.locked and index == 2 and actor == p end
function car:transmitPartModData(m) self.updated = m == mount end
function mount:getId() return "TruckBed" end
function mount:getIndex() return 2 end
function mount:getVehicle() return car end
function mount:getItemContainer() return trunk end
function mount:setContainerContentAmount(n) self.weight = n end
function trunk:getCapacityWeight() return gun.fitted and 5 or 4 end
function getVehicleById(id) if id == 27 then return car end end
corpse:Remove(gun)
local trunkBag = item(trunk, "InventoryContainer", 8)
trunkBag.inv:AddItem(gun)
local inCar = request(false)
car.locked = true
rejected("trunk closed before arrival", inCar)
check("client refuses closed trunk", not request(false) and not packet)
car.locked = false
check("vehicle bag snapshot and weight", accept(inCar) and mount.weight == 5 and car.updated and replaced == 3)
check("vehicle weight back", accept(request(true)) and mount.weight == 4 and replaced == 4)
trunkBag.inv:Remove(gun)
inv:AddItem(gun)

-- SP runs the same slot checks and the game's own local ground removal.
side = "solo"
local old, temp = replies, container("floor")
local world = drop(part)
temp:AddItem(part)
check("SP floor attachment", W.request(p, gun, part, false) and not part.parent and not part.world
    and world.transmitted and world.cleared and not temp:getItemWithID(part.id) and gun.fitted == part)
check("SP detach", W.request(p, gun, part, true) and not gun.fitted and inv:getItemWithID(part.id) == part)
check("SP stale detach", not W.request(p, gun, part, true) and replies == old)
inv:Remove(gun)
check("SP vanished pistol does not swallow a part", not W.request(p, gun, part, false)
    and not gun.fitted and inv:getItemWithID(part.id) == part)
trunkBag.inv:AddItem(gun)
car.locked = true
check("SP closed trunk", not W.request(p, gun, part, false) and not gun.fitted)
car.locked = false
check("SP vehicle weight with nested pistol", W.request(p, gun, part, false) and mount.weight == 5)
trunk:Remove(trunkBag)
check("SP vanished outer bag", not W.request(p, gun, part, true) and gun.fitted == part)
trunk:AddItem(trunkBag)
check("SP restored bag, vehicle weight", W.request(p, gun, part, true) and mount.weight == 4)
trunkBag.inv:Remove(gun)
inv:AddItem(gun)
inv:Remove(part)
trunkBag.inv:AddItem(part)
trunk.locked = trunkBag
check("SP unavailable part container", not W.request(p, gun, part, false) and not gun.fitted)
trunk.locked = nil
trunkBag.inv:Remove(part)
inv:AddItem(part)
inv:Remove(part)
part.parent = inv
check("SP stale source", not W.request(p, gun, part, false) and not gun.fitted)
print("parts: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("weapon parts regressions") end
