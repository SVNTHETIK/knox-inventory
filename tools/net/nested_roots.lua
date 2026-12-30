-- B42.23 MP audit (2026-12-30). One world item, one corpse and one car,
-- each with separate instances and contents on the server and both clients.
local X, net = KnoxNestedTransfer, KnoxNet
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
local function transfer(item, dest)
    return ISInventoryTransferUtil.newInventoryTransferAction(owner, item, item:getContainer(), dest)
end
local function begin(item, dest)
    local act = transfer(item, dest)
    check(act.Type == "KnoxNestedTransfer" and act.maxTime == -1, "wrong world bag route")
    check(act:isValid(), "client world bag validation")
    local remote = request(act)
    check(remote.checked, "server world bag validation")
    return remote
end
local function commit(remote, n)
    check(execute(remote), "world bag completion")
    check(not remote:complete(), "world bag replay")
    check(deliver() == n, "unexpected world packet count")
end
local function bag(c, id) return c:getItemWithIDRecursiv(id):getInventory() end
local function create(c, id)
    local outer = spawn(c, "Bag", id)
    local inner = spawn(outer:getInventory(), "Toolbox", id + 1)
    local token = spawn(inner:getInventory(), "Nails", id + 2)
    spawn(outer:getInventory(), "Nails", id + 3)
    sendAddItemToContainer(c, outer)
    return token
end
local bodyItem = create(corpse, 52100)
local droppedItem = create(ground, 52200)
local vehicleItem = create(trunk, 52300)
local spare = create(corpse, 52400)
check(deliver() == 4, "fixture delivery")
local bodyRoot, groundRoot, carRoot = corpse, ground, trunk
local carBag = bag(trunk, 52300)
local roles = {"S", "A", "B"}
for _, role in ipairs(roles) do
    useWorld(role)
    local body, worn = corpse:getParent(), corpse:getItemWithID(52100)
    body:getWornItems():setItem(ItemBodyLocation.JACKET, worn)
    body:setPrimaryHandItem(worn)
    check(body:isEquipped(worn) and not body:isAttachedItem(worn), "body equipment")
    local p = owner or player0
    check(X.owner(p, corpse) == body and X.owner(p, ground) == ground:getContainingItem():getWorldItem(),
        "root access " .. role)
    check(not X.owner(p, trunk), "outside unavailable vehicle")
    if owner then
        check(vanillaRoot(corpse) == bodyRoot and not vanillaRoot(bag(corpse, 52100)), "corpse address")
        check(vanillaRoot(ground) == groundRoot, "world bag address")
        check(vanillaRoot(trunk) == carRoot and vanillaRoot(bag(trunk, 52300)) == carBag
            and not vanillaRoot(bag(trunk, 52301)), "vehicle address")
        for _, c in ipairs({corpse, ground, trunk, bag(trunk, 52300)}) do
            check(transfer(c:getItems():get(0), owner:getInventory()).Type == "ISInventoryTransferAction",
                "native world address changed")
        end
    end
end

local function watch(c, id)
    local old = bag(c, id)
    local w = {item = old:getContainingItem(), player = function() return owner end,
        view = {container = old, rebuild = function(v) v.rebuilt = true end},
        markAllDirty = function() end, close = function(win) win.closed = true end}
    X.trackWindow(w)
    return w
end
local function refresh(c, id, w)
    KnoxScreen = {instance = {loot = {containers = {{container = c}}}}}
    KnoxContainerWindow.list = {w}
    KnoxContainerWindow.updateAll()
    KnoxContainerWindow.list = {}
    check(not w.closed and w.view.rebuilt and w.view.container == bag(c, id), "window " .. id)
end
local function checkWorn()
    local worn, body = corpse:getItemWithID(52100), corpse:getParent()
    check(body:getWornItems():contains(worn) and body:getPrimaryHandItem() == worn, "bag taken off body")
    check(worn:getInventory():getContainingItem() == worn and not worn:getModData().knoxBodySnapshot, "owner links")
end

-- A manual grid move changes one worn bag and one unbound bag. The former
-- must keep its item and slots, the latter follows the ordinary Replace path.
local windows = {}
for _, role in ipairs({"A", "B"}) do
    useWorld(role)
    windows[role] = {watch(corpse, 52100), watch(corpse, 52101), watch(corpse, 52401)}
end
useWorld("S")
syncItemModData = syncNative
local function entry(c, id)
    local item = c:getItemWithIDRecursiv(id)
    local ref = net.refOf(item, owner or player0)
    check(ref and ref.x == 0 and ref.y == 0 and ref.z == 0, "metadata coordinates " .. id)
    ref.id, ref.k, ref.v = id, "knox", {k = "i" .. item:getContainer():getContainingItem():getID(), x = 1, y = 2}
    return ref
end
local function manual(list, packets)
    useWorld("S")
    check(net.serverItems(player0, {list = list}) == #list, "metadata update count")
    check(deliver() == packets, "metadata packet count")
end
manual({entry(corpse, 52102), entry(corpse, 52103), entry(corpse, 52402)}, 2)
for _, role in ipairs(roles) do
    useWorld(role)
    checkWorn()
    check(corpse:getItemWithIDRecursiv(52102):getModData().knox.y == 2, "body metadata")
    if owner then
        local w = windows[role]
        check(w[1].item == corpse:getItemWithID(52100) and w[3].item ~= corpse:getItemWithIDRecursiv(52401),
            "body bag delivery path")
        refresh(corpse, 52100, w[1])
        refresh(corpse, 52101, w[2])
        refresh(corpse, 52401, w[3])
    end
end
-- Dropped bag with or without a temporary client floor list. Its direct
-- item is addressed by SyncItemModData, the item inside it by a snapshot.
for _, role in ipairs({"A", "B"}) do
    useWorld(role)
    local ref = entry(ground, 52202)
    ref.v.y = role == "A" and 3 or 4
    manual({ref, entry(ground, 52200)}, 2)
    for _, target in ipairs(roles) do
        useWorld(target)
        check(ground:getItemWithIDRecursiv(52202):getModData().knox.y == ref.v.y
            and ground:getItemWithID(52200):getModData().knox.y == 2, "world bag metadata " .. target)
    end
end

-- A receiver may not have had the bag yet. Its first Add must be a normal
-- insertion without a marker remaining on the item, even after save.
useWorld("S")
local held = spawn(corpse, "Bag", 52500)
corpse:getParent():setSecondaryHandItem(held)
local incoming = spawn(held:getInventory(), "Nails", 52501)
X.publish(corpse, held, corpse:getParent())
check(deliver() == 1, "initial held bag")
for _, role in ipairs(roles) do
    useWorld(role)
    local now = corpse:getItemWithID(52500)
    check(now:getInventory():getContainingItem() == now and not now:getModData().knoxBodySnapshot
        and now:getInventory():containsID(52501), "first Add " .. role)
end
useWorld("S")
check(held:getInventory():contains(incoming), "server held bag unchanged")

local function mass(c)
    check(math.abs(c:getVehiclePart():getContainerContentAmount() - c:getCapacityWeight()) < .0001,
        "part weight " .. c:getType())
end
local function race(root, id, original)
    local function container() return bag(root(), id + 1) end
    local function pickup(role)
        useWorld(role)
        return begin(container():getItemWithID(id + 2), owner:getInventory())
    end
    local a, b = pickup("A"), pickup("B")
    check(execute(a) and not execute(b) and deliver() == 2, "one winner " .. id)
    check(vehicleUpdates == (root() == trunk and 1 or 0), "vehicle pickup update count")
    if root() == trunk then mass(trunk) end
    check(original:getContainer() == player0:getInventory() and not player1:getInventory():containsID(id + 2),
        "server ownership " .. id)
    for _, role in ipairs({"A", "B"}) do
        useWorld(role)
        if root() == trunk then mass(trunk) end
        check(not container():containsID(id + 2) and owner:getInventory():containsID(id + 2) == (role == "A"),
            "private pickup " .. role)
    end
    useWorld("A")
    local function deposit() return begin(owner:getInventory():getItemWithID(id + 2), container()) end
    local cancel = deposit()
    execute(cancel, true)
    check(not cancel:complete() and deliver() == 0 and vehicleUpdates == 0, "cancel " .. id)
    useWorld("A")
    local gone = deposit()
    local sq = player0:getCurrentSquare()
    local mounted = player0:getVehicle()
    if mounted then player0:setVehicle(nil) end
    player0:setCurrentSquare(far)
    check(not execute(gone) and deliver() == 0 and original:getContainer() == player0:getInventory(), "out of reach")
    player0:setCurrentSquare(sq)
    if mounted then player0:setVehicle(mounted) end
    useWorld("A")
    commit(deposit(), 2)
    check(vehicleUpdates == (root() == trunk and 1 or 0), "vehicle return update count")
    check(original:getContainer() == container(), "server return")
    for _, role in ipairs(roles) do
        useWorld(role)
        if root() == trunk then mass(trunk) end
        check(container():containsID(id + 2), "observer return " .. role)
        checkWorn()
    end
end
race(function() return corpse end, 52100, bodyItem)
race(function() return corpse end, 52400, spare)
race(function() return ground end, 52200, droppedItem)
-- Unpacking from one top-level bag into another, and into its own root.
useWorld("A")
commit(begin(bag(corpse, 52100):getItemWithID(52103), bag(ground, 52200)), 2)
useWorld("B")
commit(begin(bag(ground, 52200):getItemWithID(52103), ground), 2)
useWorld("A")
commit(begin(ground:getItemWithID(52103), bag(corpse, 52100)), 2)
for _, role in ipairs(roles) do
    useWorld(role)
    checkWorn()
    check(not ground:getItemWithIDRecursiv(52103) and bag(corpse, 52100):containsID(52103), "ground return")
    local p = owner or player0
    p:setVehicle(car)
    if not owner then player1:setVehicle(car) end
    check(not X.owner(p, corpse) and not X.owner(p, ground) and X.owner(p, trunk) == car, "mounted access")
end
race(function() return trunk end, 52300, vehicleItem)
-- The compartment itself has a different key in solo. A deep bag to
-- trunk drop must keep the requested MP cell on both clients.
for _, role in ipairs(roles) do
    useWorld(role)
    car:setMechanicalID(role == "S" and 777 or role == "A" and 72827 or 28084)
end
useWorld("A")
local nail = bag(trunk, 52301):getItemWithID(52302)
local wanted = KnoxGrid.containerKey(trunk, owner)
nail:getModData().knoxP = {k = wanted, x = 5, y = 8, r = 1}
nail:getModData().knoxS = "part-a"
commit(begin(nail, trunk), 2)
for _, role in ipairs(roles) do
    useWorld(role)
    local md = trunk:getItemWithID(52302):getModData()
    check(md.knoxP and md.knoxP.k == "mk81005019,TruckBed" and md.knoxP.x == 5 and md.knoxP.y == 8
        and md.knoxP.r == 1 and md.knoxS == "part-a", "MP trunk cell " .. role)
    mass(trunk)
end
useWorld("B")
commit(begin(trunk:getItemWithID(52302), bag(trunk, 52301)), 2)
for _, role in ipairs(roles) do
    useWorld(role)
    check(not bag(trunk, 52301):getItemWithID(52302):getModData().knoxP, "old trunk cell consumed " .. role)
    mass(trunk)
end
useWorld("A")
commit(begin(bag(trunk, 52301):getItemWithID(52302), bag(trunk, 52300)), 1)
check(vehicleUpdates == 0, "unchanged part weight")
useWorld("B")
commit(begin(bag(trunk, 52300):getItemWithID(52302), bag(trunk, 52301)), 1)
for _, role in ipairs(roles) do
    useWorld(role)
    check(bag(trunk, 52301):containsID(52302), "vehicle return " .. role)
    local p = owner or player0
    p:setVehicle(nil)
    if not owner then player1:setVehicle(nil) end
end
useWorld("S")
local saved = savedCopy(corpse)
check(not saved:getItemWithID(52100):getModData().knoxBodySnapshot and bag(saved, 52101):containsID(52102),
    "no wire marker persisted")
check(bag(savedCopy(ground), 52201):containsID(52202) and bag(savedCopy(trunk), 52301):containsID(52302),
    "world and vehicle readback")

-- Vehicle metadata on foot: B42 can address an item inside the outer bag,
-- but the inner bag has no native address. Only the latter needs a snapshot.
parkCars()
check(X.owner(player0, trunk) == car and X.owner(player0, trailer) == trailer:getVehiclePart():getVehicle(),
    "parked cars")
useWorld("A")
parkCars()
check(X.owner(owner, trunk) == car and X.owner(owner, trailer) == trailer:getVehiclePart():getVehicle(),
    "parked cars on client")
manual({entry(trunk, 52303), entry(trunk, 52302)}, 2)
check(vehicleUpdates == 0, "metadata must not change mass")
for _, role in ipairs(roles) do
    useWorld(role)
    check(trunk:getItemWithIDRecursiv(52303):getModData().knox.y == 2
        and trunk:getItemWithIDRecursiv(52302):getModData().knox.y == 2, "vehicle metadata")
end
useWorld("S")
create(glovebox, 52600)
create(trailer, 52700)
local heavy = spawn(bag(trunk, 52301), "Hammer", 52304)
X.publish(trunk, trunk:getItemWithID(52300), car)
check(deliver() == 3, "vehicle fixture delivery")

local function relocate(src, dest, updates)
    useWorld("A")
    parkCars()
    commit(begin(src():getItemWithID(52304), dest()), 2)
    check(vehicleUpdates == updates and heavy:getContainer() == dest(), "changed cars only")
    for _, role in ipairs(roles) do
        useWorld(role)
        local a, b = src(), dest()
        check(not a:containsID(52304) and b:containsID(52304), "vehicle contents " .. role)
        mass(X.address(a, nil))
        mass(X.address(b, nil))
    end
end
local function boot() return bag(trunk, 52301) end
local function glove() return bag(glovebox, 52601) end
local function other() return bag(trailer, 52701) end
relocate(boot, glove, 1)
relocate(glove, other, 2)
relocate(other, boot, 2)
