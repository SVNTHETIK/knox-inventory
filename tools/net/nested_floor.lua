-- Raw floor to/from the same bags. The server and both clients have
-- distinct squares. Only the clients build a temporary inventory view.
local X, F = KnoxNestedTransfer, KnoxNestedFloor
local function check(ok, why)
    assert(ok, why)
    verified = verified + 1
end
local function bag(c, id) return c:getItemWithIDRecursiv(id):getInventory() end
local function loose(id)
    return F.arrived(owner or player0, {ids = {id}, kind = "Base.Nails"})
end
local function floor(item)
    local c = ItemContainer.new("floor", nil, nil)
    if item then c:AddItem(item) end
    return c
end
local function act(item, dest)
    return ISInventoryTransferUtil.newInventoryTransferAction(owner, item, item:getContainer(), dest)
end
local function begin(item, dest, mode)
    local action = act(item, dest)
    check(action.Type == "KnoxNestedTransfer" and action.request.floor == mode, "floor route " .. mode)
    check(action:isValid(), "client floor validation " .. mode)
    local remote = request(action)
    check(remote.checked and remote.checked.floor, "server floor validation " .. mode)
    return remote, action
end
local function commit(remote)
    check(execute(remote), "floor completion")
    check(not remote:complete(), "floor replay")
    check(deliver() == 2, "one snapshot and one map packet")
end
local original = ground:getItemWithIDRecursiv(52202)
useWorld("A")
commit(begin(ground:getItemWithIDRecursiv(52202), floor(), "drop"))
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    check(not ground:getItemWithIDRecursiv(52202) and loose(52202), "stale after drop " .. role)
end
useWorld("B")
local found = loose(52202)
floor(found)
commit(begin(found, bag(ground, 52201), "take"))
check(original:getContainer() == bag(ground, 52201), "server floor return")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    check(not loose(52202) and bag(ground, 52201):containsID(52202), "stale after pickup " .. role)
end

local roles = {"S", "A", "B"}
local function solids(here, nextSquare)
    for _, role in ipairs(roles) do
        useWorld(role)
        local a, b = getCell():getGridSquare(0, 0, 0), getCell():getGridSquare(1, 0, 0)
        a:setSolidFloor(here)
        a:setSolidFloorCached(true)
        b:setSolidFloor(nextSquare)
        b:setSolidFloorCached(true)
    end
end
local function rejected(action, why)
    local remote = request(action)
    check(not remote.checked and not execute(remote) and deliver() == 0, why)
end
local function drag(item, dest, mode)
    local c = item:getContainer()
    local source = {kind = "grid", key = KnoxGrid.containerKey(c, owner), container = c}
    local layout = {key = KnoxGrid.containerKey(dest, owner), container = dest}
    KnoxDrag.moveTo(owner, {item = item, items = {item}}, source, layout, 3, 5, 0)
    local q = ISTimedActionQueue.getTimedActionQueue(owner)
    local action = q.queue[1]
    check(KnoxGrid.pending[item] and action and q.current == action and action:isValid()
        and action.request.floor == mode, "floor drag queue " .. mode)
    local received
    action:setOnComplete(function(moved) received = moved end, item)
    action:start()
    action:update()
    check(action.started and action:isValid(), "started " .. mode)
    local remote = request(action)
    check(remote.checked, "valid drag " .. mode)
    commit(remote)
    useWorld("A")
    action:perform()
    KnoxGrid.onFrame()
    KnoxGrid.pendingList()
    check(not KnoxGrid.pending[item] and #q.queue == 0 and received and received:getID() == item:getID(),
        "floor callback and cleanup " .. mode)
    return received
end
solids(true, true)
useWorld("A")
local placed = drag(corpse:getItemWithIDRecursiv(52102), floor(), "drop")
check(placed == loose(52102) and placed:getModData().knoxP.k == "tfloor"
    and placed:getModData().knoxP.x == 3, "private floor cell")
for _, role in ipairs({"S", "B"}) do
    useWorld(role)
    check(not loose(52102):getModData().knoxP, "leaked floor cell")
end
useWorld("A")
floor(placed)
drag(placed, bag(corpse, 52101), "take")
for _, role in ipairs(roles) do
    useWorld(role)
    local again = corpse:getItemWithIDRecursiv(52102)
    check(again and again:getModData().knoxP.k == "i52101" and again:getModData().knoxP.y == 5,
        "bag cell " .. role)
end

-- A door and its intact window start closed. Both are checked on both
-- sides. The actual B42 seat area points at (1,0), never the driver's tile.
local function door()
    return car:getPassengerDoor(0):getDoor()
end
local function window()
    return car:getPassengerDoor(0):getChildWindow():getWindow()
end
local function inCar() return trunk:getItemWithIDRecursiv(52302) end
solids(true, true)
for _, role in ipairs({"S", "A"}) do
    useWorld(role)
    local p = owner or player0
    p:setVehicle(car)
    door():setLocked(true)
    check(not F.exitSquare(p, car), "closed door")
end
local closed = act(inCar(), floor())
check(closed.request.floor == "door" and not closed:isValid(), "door denied on client")
rejected(closed, "closed door on server")
useWorld("A")
door():setOpen(true)
local forged = act(inCar(), floor())
forged.request.floor = "drop"
rejected(forged, "a driver cannot claim to be on foot")
door():setOpen(true)
useWorld("A")
local closing = begin(inCar(), floor(), "door")
door():setOpen(false)
check(not execute(closing) and deliver() == 0 and inCar(), "door closed before completion")
door():setOpen(true)
-- The door can travel with the car, not with a player who left the seat.
-- Recheck access and the floor after the action has already been accepted.
local function blocked(change, restore, why)
    useWorld("A")
    local remote = begin(inCar(), floor(), "door")
    local item = inCar()
    change()
    check(not execute(remote) and deliver() == 0 and inCar() == item, why)
    restore()
end
blocked(function() player0:setVehicle(nil) end, function() player0:setVehicle(car) end, "left the car")
local key = car:getKeyId()
blocked(function() car:setKeyId(key + 1) end, function() car:setKeyId(key) end, "vehicle identity changed")
local seatSquare = player0:getCurrentSquare()
blocked(function() player0:setCurrentSquare(upstairs) end, function() player0:setCurrentSquare(seatSquare) end,
    "door is on a different floor")
for _, flag in ipairs({"collideW", "windowW", "solidtrans", "solid"}) do
    blocked(function() floorBarrier(flag, true) end, function() floorBarrier(flag, false) end, "door: " .. flag)
end
useWorld("A")
drag(inCar(), floor(), "door")
check(vehicleUpdates == 1, "door drop updates car mass")
for _, role in ipairs(roles) do
    useWorld(role)
    local item = loose(52302)
    check(item and item:getWorldItem():getSquare():getX() == 1 and not inCar(), "actual door square " .. role)
    local p = owner or player0
    if p:getVehicle() then p:setVehicle(nil) end
end
useWorld("A")
parkCars()
local external = loose(52302)
floor(external)
commit(begin(external, bag(trunk, 52301), "take"))
check(vehicleUpdates == 1 and inCar(), "pickup into stationary car from outside")
solids(true, true)
for _, role in ipairs({"S", "A"}) do
    useWorld(role)
    local p = owner or player0
    p:setVehicle(car)
    door():setOpen(false)
    window():setOpen(true)
    check(F.exitSquare(p, car), "open window")
end
blocked(function() window():setOpen(false) end, function() window():setOpen(true) end, "window closed during drop")
useWorld("A")
commit(begin(inCar(), floor(), "door"))
for _, role in ipairs({"S", "A"}) do
    useWorld(role)
    local p = owner or player0
    check(loose(52302):getWorldItem():getSquare():getX() == 1, "open window drop")
    p:setVehicle(nil)
end

local function source() return ground:getItemWithIDRecursiv(52202) end
-- No arbitrary square, side, item group, player inventory or accessible
-- root is an alternative name for a loose object plus one nested endpoint.
useWorld("A")
local function modified(change, label)
    useWorld("A")
    local action = act(source(), floor())
    change(action, action.request)
    rejected(action, label)
    check(source(), "no mutation on " .. label)
end
modified(function(_, r) r.floor = true end, "unknown floor mode")
modified(function(_, r) r.to = {52200} end, "nonempty floor path")
modified(function(_, r) r.ids[2] = 52203 end, "multiple items")
modified(function(a) a.toRoot = owner:getInventory() end, "wrong second root")
modified(function(_, r) r.floor = "door" end, "door without a vehicle")
modified(function(a, r) a.fromRoot, a.toRoot, r.from = trunk, trunk, {52300} end, "native-only bag")
solids(true, true)
useWorld("A")
source():setFavorite(true)
check(not act(source(), floor()):isValid(), "favorite on client")
source():setFavorite(false)
local favorite = begin(source(), floor(), "drop")
original:setFavorite(true)
check(not execute(favorite) and deliver() == 0 and source() == original, "favorite on server")
original:setFavorite(false)
useWorld("A")
local cancel = begin(source(), floor(), "drop")
execute(cancel, true)
check(not cancel:complete() and deliver() == 0 and source() == original, "floor cancel")

-- A square that ceased to be walkable, or the only neighbouring square
-- behind a wall or window, must not be used. Even an open window is not a
-- free drop route in TransactionManager.canDropOnFloor.
solids(true, true)
useWorld("A")
local unsafe = begin(source(), floor(), "drop")
local here = player0:getCurrentSquare()
here:setSolidFloor(false)
check(not execute(unsafe) and deliver() == 0 and source(), "unsafe before completion")
solids(false, true)
for _, flag in ipairs({"collideW", "windowW", "solidtrans", "solid"}) do
    useWorld("S")
    floorBarrier(flag, true)
    useWorld("A")
    rejected(act(source(), floor()), flag)
    floorBarrier(flag, false)
end
useWorld("A")
local retry = begin(source(), floor(), "drop")
check(retry.checked.floor.square:getX() == 1, "neighbour fallback")
commit(retry)
useWorld("B")
local item = loose(52202)
check(item:getWorldItem():getSquare():getX() == 1, "server-selected neighbour")
floor(item)
local wall = begin(item, bag(corpse, 52401), "take")
floorBarrier("collideW", true)
check(not execute(wall) and deliver() == 0 and loose(52202) == original, "wall before pickup")
floorBarrier("collideW", false)

for _, x in ipairs({1.5, 0, 1000000, "1"}) do
    useWorld("B")
    local wrong = act(item, bag(corpse, 52401))
    wrong.request.x = x
    rejected(wrong, "invalid source coordinates")
end
useWorld("B")
local old = begin(item, bag(corpse, 52401), "take")
useWorld("A")
local current = loose(52202)
floor(current)
commit(begin(current, bag(ground, 52201), "take"))
check(source() == original, "first pickup wins")
solids(false, true)
useWorld("A")
commit(begin(source(), floor(), "drop"))
check(loose(52202) == original and not execute(old) and deliver() == 0, "same ID in a new world object")
solids(true, true)
useWorld("B")
local again = loose(52202)
floor(again)
commit(begin(again, bag(ground, 52201), "take"))
check(source() == original and not loose(52202) and not player0:getInventory():containsID(52202)
    and not player1:getInventory():containsID(52202), "no intermediate pockets")

-- Clocks use the native loose-world address on the ground, and the same
-- verified bag path on the body again after pickup.
local clock = spawn(bag(corpse, 52101), "Clock", 52800)
clock:setHour(9)
clock:setMinute(20)
clock:setAlarmSet(true)
X.publish(corpse, corpse:getItemWithID(52100), corpse:getParent())
check(deliver() == 1, "clock fixture")
solids(true, true)
useWorld("A")
commit(begin(corpse:getItemWithIDRecursiv(52800), floor(), "drop"))
useWorld("B")
local onFloor = F.arrived(owner, {ids = {52800}, kind = "Base.Clock"})
floor(onFloor)
check(KnoxAlarm.onGround(owner, onFloor) == onFloor:getWorldItem() and not KnoxAlarm.capture(owner, onFloor)
    and onFloor:isAlarmSet() and onFloor:getHour() == 9, "loose clock")
commit(begin(onFloor, bag(corpse, 52101), "take"))
useWorld("A")
local carried = corpse:getItemWithIDRecursiv(52800)
local alarm = KnoxAlarm.capture(owner, carried)
alarm.request.hour, alarm.request.minute, alarm.request.on = 10, 30, true
check(alarm:isValid() and execute(request(alarm)) and deliver() == 1, "bag clock")
for _, role in ipairs(roles) do
    useWorld(role)
    local a = corpse:getItemWithIDRecursiv(52800)
    check(a:isAlarmSet() and a:getHour() == 10 and a:getMinute() == 30, "body clock " .. role)
end

-- The floor respects both weight and the server's item-count setting.
-- Taking from a dropped bag on this square is not extra weight.
solids(true, false)
useWorld("A")
local overCount = act(corpse:getItemWithIDRecursiv(52102), floor())
getServerOptions():putOption("ItemNumbersLimitPerContainer", "1")
rejected(overCount, "floor count cap")
getServerOptions():putOption("ItemNumbersLimitPerContainer", "0")
local pack = ground:getContainingItem()
local previousWeight = pack:getActualWeight()
pack:setActualWeight(55)
useWorld("A")
rejected(act(corpse:getItemWithIDRecursiv(52102), floor()), "floor weight cap")
pack:setActualWeight(previousWeight)
solids(true, true)
useWorld("A")
local old = begin(source(), floor(), "drop")
local here = player0:getCurrentSquare()
player0:setCurrentSquare(far)
check(not execute(old) and deliver() == 0 and source(), "walked away before dropping")
player0:setCurrentSquare(here)

-- A dropped bag may not be put into its own child, even if the request
-- used the correct square, bag IDs and types.
useWorld("A")
local parent = ground:getContainingItem()
floor(parent)
rejected(act(parent, bag(ground, 52201)), "ground bag into itself")

-- An empty car-floor view is a drop target. The actual ground can be
-- out of reach by the time Done is handled, or the map packet can be late.
-- Only the sender's cell must survive, never an action on a remote object.
do
    local function late(mode, id)
        useWorld("S")
        local outer = trunk:getItemWithID(52300)
        spawn(bag(trunk, 52301), "Nails", id)
        sendReplaceItemInContainer(trunk, outer, outer)
        check(deliver() == 1, "late door fixture")
        solids(true, true)
        for _, role in ipairs({"S", "A"}) do
            useWorld(role)
            local p = owner or player0
            p:setVehicle(car)
            door():setOpen(true)
            window():setOpen(false)
        end
        local G, it, dst = KnoxGrid, trunk:getItemWithIDRecursiv(id), floor()
        local src, sq = it:getContainer(), owner:getCurrentSquare()
        KnoxDrag.moveTo(owner, {item = it, items = {it}},
            {kind = "grid", key = G.containerKey(src, owner), container = src},
            {key = G.containerKey(dst, owner), container = dst}, 3, 5, 1)
        local q = ISTimedActionQueue.getTimedActionQueue(owner)
        local a, called = q.queue[1], false
        check(a and a:isValid() and a.request.floor == "door", "late door action")
        a:setOnComplete(function() called = true end)
        a:start()
        local remote = request(a)
        check(remote.checked, "late door validation")
        if mode == "cancel" then
            check(not execute(remote, true) and deliver() == 0, "late door cancellation")
            useWorld("A")
            a:stop()
        else
            check(execute(remote), "late door completion")
            if mode ~= "map" then check(deliver() == 2, "late door packets") end
            useWorld("A")
            if mode == "travel" then owner:setCurrentSquare(far) end
            if mode == "exit" then owner:setVehicle(nil) end
            if mode == "closed" then door():setOpen(false) end
            a:perform()
            if mode == "map" then
                useWorld("S")
                check(deliver() == 2, "late map packet")
                useWorld("A")
            end
        end
        owner:setCurrentSquare(sq)
        G.onFrame()
        G.pendingList()
        check(not called and #q.queue == 0 and not G.pending[it], "remote callback or reservation " .. mode)
        for _, role in ipairs(roles) do
            useWorld(role)
            local p = owner or player0
            p:setVehicle(nil)
            local dropped = loose(id)
            if mode == "cancel" then
                check(not dropped and trunk:getItemWithIDRecursiv(id), "cancelled " .. role)
            elseif role == "A" then
                local c = floor(dropped)
                G.fixedSize[c] = {cols = 8, rows = 12}
                local e = G.build(c, owner, false).placed[1]
                G.fixedSize[c] = nil
                check(e and e.item == dropped and e.x == 3 and e.y == 5 and e.r == 1, "lost cell " .. mode)
            else
                check(dropped and not dropped:getModData().knoxP, "private cell " .. mode .. role)
            end
        end
    end
    for i, mode in ipairs({"travel", "map", "closed", "exit", "cancel"}) do late(mode, 65000 + i) end
    useWorld("A")
end

-- The stock menu keeps its own class. For an ordinary pocket item dragged
-- from Knox, the server must check the actual door again, even if B42 never
-- ran the local action's update(). Do not send either player's layout.
do
    local prev, method, rand = ISInventoryPaneContextMenu, ISDropVehicleItemAction.begin, ZombRand
    local function pocket(p, it)
        check(p == owner and it:getContainer() == owner:getInventory(), "native pocket action")
    end
    ISInventoryPaneContextMenu = {unequipItem = function() end, transferIfNeeded = pocket}
    ISDropVehicleItemAction.begin = KnoxNestedTransfer.begin
    ZombRand = function() return 0 end
    local function direct(mode, id)
        solids(true, true)
        useWorld("S")
        driveForDrop(0)
        player0:setVehicle(car)
        door():setOpen(true)
        local item = spawn(player0:getInventory(), "Nails", id)
        sendAddItemToContainer(player0:getInventory(), item)
        check(deliver() == 1, "direct fixture")
        useWorld("A")
        driveForDrop(0)
        owner:setVehicle(car)
        door():setOpen(true)
        local src, dst = owner:getInventory(), floor()
        local G, it = KnoxGrid, src:getItemWithID(id)
        KnoxDrag.moveTo(owner, {item = it, items = {it}}, {kind = "grid", key = "p", container = src},
            {key = G.containerKey(dst, owner), container = dst}, 3, 5, 1)
        local q = ISTimedActionQueue.getTimedActionQueue(owner)
        local a = q.queue[1]
        check(a and getmetatable(a) == KnoxDoorDrop and a.Type == ISDropVehicleItemAction.Type
            and a.maxTime == ISDropVehicleItemAction.getDuration(a) and a:isValid(), "drop step")
        a:start()
        local remote = request(a)
        check(remote.item == item and remote.dropSquare:getX() == 1, "server pocket and door")
        driveForDrop(2)
        if mode == "exit" then player0:setVehicle(nil) end
        if mode == "close" then door():setOpen(false) end
        if mode == "refuse" then
            item:getModData().refuseDrop = true
            check(not execute(remote) and not item:getWorldItem() and player0:getInventory():getItemWithID(id) == item,
                "same server item after refused world add")
            check(deliver() == 2, "ordered Remove and Add after refusal")
            useWorld("A")
            a:stop()
            local back = src:getItemWithID(id)
            check(back and back:getFullType() == it:getFullType() and not back:getWorldItem()
                and not back:getModData().knoxP, "same owner item after refused world add")
        elseif mode ~= "drive" then
            check(not execute(remote) and deliver() == 0 and player0:getInventory():containsID(id), "stale " .. mode)
            useWorld("A")
            a:stop()
            check(src:getItemWithID(id) == it and not it:getModData().knoxP, "stale placement")
        else
            check(execute(remote) and item:getWorldItem():getSquare():getX() == 3, "actual door")
            useWorld("A")
            a:perform()
            useWorld("S")
            check(deliver() == 2, "pocket and floor")
            for _, role in ipairs(roles) do
                useWorld(role)
                local seen = getCell():getGridSquare(3, 0, 0):getWorldObjects():get(0):getItem()
                local pos = seen:getModData().knoxP
                check(seen:getID() == id and ((role == "A" and pos and pos.x == 3 and pos.y == 5 and pos.r == 1)
                    or (role ~= "A" and not pos)), "personal vehicle drop " .. role)
            end
        end
        check(not q.queue[1], "complete vehicle queue")
        for _, role in ipairs({"S", "A"}) do
            useWorld(role)
            driveForDrop(0)
            local p = owner or player0
            p:setVehicle(nil)
        end
    end
    for i, mode in ipairs({"refuse", "drive", "exit", "close"}) do direct(mode, 65100 + i) end
    ISInventoryPaneContextMenu, ISDropVehicleItemAction.begin, ZombRand = prev, method, rand
end
