-- Native B42 transactions into/out of a vehicle and its first-level bags.
-- The original transfer handles merging, callbacks and transaction removal.
local X, T = KnoxNestedTransfer, ISInventoryTransferAction
local function check(ok, why)
    assert(ok, why)
    verified = verified + 1
end
local function noop() end
local function pockets() return (owner or player0):getInventory() end
local function boot() return trunk:getItemWithID(52300):getInventory() end
local function glove() return glovebox:getItemWithID(52600):getInventory() end
local function other() return trailer:getItemWithID(52700):getInventory() end
local function direct() return trunk end
local function directOther() return trailer end
local function spare() return trunk:getItemWithID(52910):getInventory() end
local function transfer(src, dest, id)
    local item = src():getItemWithID(id)
    local action = ISInventoryTransferUtil.newInventoryTransferAction(owner, item, src(), dest())
    action.action = {stopTimedActionAnim = noop, setLoopedAction = noop, setWaitForFinished = noop}
    return action
end
local send, original = sendClientCommand, T.perform
local messages, sent = 0, nil
sendClientCommand = function(p, module, command, args)
    messages = messages + 1
    if p == owner and module == KnoxNet.MODULE and command == "vehicleBag" then
        local data, size = wireCommand(args)
        if size < 220 then sent = data end
    end
end
local function apply(data)
    useWorld("S")
    KnoxNet.onClientCommand(KnoxNet.MODULE, "vehicleBag", player0, data)
    check(deliver() == 0, "weight hint must not move any items")
    return vehicleUpdates
end
local function mass(c)
    local part = c:getVehiclePart()
    check(math.abs(part:getContainerContentAmount() - c:getCapacityWeight()) < .0001, "stale " .. c:getType())
    local v = part:getVehicle()
    local weight = v == car and (trunk:getCapacityWeight() + glovebox:getCapacityWeight()) or trailer:getCapacityWeight()
    check(v:getMass() == math.floor(1000 + weight + .50001), "stale total " .. c:getType())
end
local function confirm(src, dest)
    useWorld("A")
    local act = transfer(src, dest, 52900)
    check(getmetatable(act) == T and act.Type == "ISInventoryTransferAction" and act.perform ~= original,
        "native vehicle route")
    local fn = act.perform
    X.wrap(act)
    check(act.perform == fn and T.perform == original, "duplicate hook")
    local callbacks = 0
    act:setOnComplete(function(n) callbacks = callbacks + n end, 2)
    act.transactionId = nativeTransaction(act, "Done")
    check(isItemTransactionDone(act.transactionId) and not isItemTransactionRejected(act.transactionId),
        "native acknowledgement")
    useWorld("S")
    check(deliver() == 2 and vehicleUpdates == 0, "native inventory packets")
    useWorld("A")
    messages, sent = 0, nil
    act:perform()
    check(callbacks == 2 and act.transactionId == 0, "native callback or removal")
    check(messages == 1 and sent and sent.id == 52900, "one short hint")
    return sent
end
local function relocate(src, dest, updates)
    local data = confirm(src, dest)
    check(apply(data) == updates, "weight update")
    if not (src == directOther and dest == other) then check(apply(data) == 0, "replay") end
    for _, role in ipairs({"S", "A", "B"}) do
        useWorld(role)
        check(not src():containsID(52900) and dest():containsID(52900) == (dest ~= pockets or role ~= "B"),
            "native ownership " .. role)
        for _, fn in ipairs({src, dest}) do
            if fn ~= pockets then mass(X.address(fn(), nil)) end
        end
    end
end

useWorld("S")
parkCars()
local test = spawn(pockets(), "Hammer", 52900)
sendAddItemToContainer(pockets(), test)
sendAddItemToContainer(trunk, spawn(trunk, "Bag", 52910))
check(deliver() == 2, "native fixture")
relocate(pockets, boot, 1)
relocate(boot, spare, 0)
relocate(spare, direct, 0)
relocate(direct, pockets, 1)
relocate(pockets, boot, 1)
relocate(boot, glove, 1)
relocate(glove, other, 2)
relocate(other, pockets, 1)
relocate(pockets, direct, 1)
relocate(direct, directOther, 2)
relocate(directOther, other, 1)
relocate(other, direct, 2)
relocate(direct, pockets, 1)

-- A deep transfer between two different bags in the SAME part sends
-- two snapshots. Replace measures the part before installing each one.
local function deep() return boot():getItemWithID(52301):getInventory() end
local function between(src, dest)
    useWorld("A")
    parkCars()
    local act = transfer(src, dest, 52304)
    check(act.Type == "KnoxNestedTransfer" and act:isValid(), "deep to sibling route")
    local remote = request(act)
    check(remote.checked and execute(remote) and deliver() == 2, "transfer to sibling bag")
    for _, role in ipairs({"S", "A", "B"}) do
        useWorld(role)
        check(not src():containsID(52304) and dest():containsID(52304), "sibling contents " .. role)
        mass(trunk)
    end
end
between(deep, spare)
between(spare, deep)

-- Native actions not involving vehicles, other constructors, an existing
-- per-instance override and deep routes must not acquire this hook.
useWorld("A")
local enabled = Knox.forPlayer
Knox.forPlayer = function() return false end
check(transfer(pockets, boot, 52900).perform == original, "disabled")
Knox.forPlayer = enabled
local foreign = {character = owner, item = pockets():getItemWithID(52900), srcContainer = pockets(),
    destContainer = direct(), queueList = {}, perform = noop}
setmetatable(foreign, T)
X.wrap(foreign)
check(not foreign.knoxVehicle and foreign.perform == noop, "existing override")
local custom = {__index = T}
setmetatable(foreign, custom)
foreign.perform = nil
X.wrap(foreign)
check(not foreign.knoxVehicle and getmetatable(foreign) == custom, "foreign constructor")
check(transfer(pockets, function() return shelf end, 52900).perform == original, "ordinary transfer")
local deep = transfer(pockets, function() return boot():getItemWithID(52301):getInventory() end, 52900)
check(not deep.knoxVehicle and getmetatable(deep) == X, "deep route")
local floor = ItemContainer.new("floor", nil, nil)
local drop = transfer(boot, function() return floor end, 52303)
check(drop.knoxVehicle and drop.knoxVehicle.from.bag == 52300 and getmetatable(drop) == T, "floor drop")
local loose = KnoxNestedFloor.arrived(owner, {ids = {52302}, kind = "Base.Nails"})
floor:AddItem(loose)
local take = transfer(function() return floor end, boot, 52302)
check(take.knoxVehicle and take.knoxVehicle.to.bag == 52300 and getmetatable(take) == T, "floor pickup")

-- A zero or expired transaction ID reports Done and Reject simultaneously.
-- A forced finish cannot send hints on such a transaction, nor on Accept,
-- a denial or a cancellation.
messages = 0
for _, result in ipairs({"Accept", "Reject", "expired", "empty"}) do
    local act = transfer(pockets, boot, 52900)
    act.started = true
    act.transactionId = result == "expired" and -120 or result == "empty" and 0 or nativeTransaction(act, result)
    if result == "expired" or result == "empty" then
        check(isItemTransactionDone(act.transactionId) and isItemTransactionRejected(act.transactionId),
            "unknown native transaction")
    end
    act:perform()
    check(messages == 0 and pockets():containsID(52900), "unconfirmed " .. result)
end
local canceled = transfer(pockets, boot, 52900)
canceled.transactionId = nativeTransaction(canceled, "Accept")
local remove = removeItemTransaction
removeItemTransaction = function(id, stop)
    check(stop and id == canceled.transactionId, "cancel original transaction")
    remove(id, false) -- no socket
end
canceled:stop()
removeItemTransaction = remove
check(messages == 0 and pockets():containsID(52900), "cancel sent hint")

local data = confirm(pockets, boot)
useWorld("S")
local amount = trunk:getVehiclePart():getContainerContentAmount()
check(amount ~= trunk:getCapacityWeight(), "native server weight must start stale")
local function rejected(args, what)
    check(apply(args) == 0 and amount == trunk:getVehiclePart():getContainerContentAmount(), what)
end
rejected(nil, "missing payload")
rejected({id = "52900", to = data.to}, "bad item ID")
rejected({id = 52900, from = data.to}, "still in source")
rejected({id = 52900, to = data.to, from = false}, "malformed other endpoint")
for _, pair in ipairs({{"v", 32768}, {"v", -1}, {"v", 19.5}, {"v", 20}, {"i", -1}, {"i", 99},
        {"i", 1.5}, {"i", 1}, {"bag", 52301}, {"bag", 52910}, {"bag", false}}) do
    local copy = wireCommand(data)
    copy.to[pair[1]] = pair[2]
    rejected(copy, "invalid " .. pair[1])
end
local first = player0:getCurrentSquare()
player0:setCurrentSquare(far)
rejected(data, "moved away")
player0:setCurrentSquare(first)
setOnline(player0, false)
rejected(data, "disconnected")
setOnline(player0, true)
data.weight = 799
check(apply(data) == 1, "late valid hint")
mass(trunk)

-- First notification arrives after both actions. It must not restore an
-- old amount when the item already left the reported destination.
local old = confirm(boot, other)
local newer = confirm(other, boot)
check(apply(old) == 0 and apply(newer) == 0, "delayed round trip")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    mass(trunk)
    mass(trailer)
end
-- The intermediate bag no longer has the item by the time the earlier
-- notification arrives. The first source still needs its own refresh.
old = confirm(boot, other)
newer = confirm(other, glove)
check(apply(newer) == 1 and apply(old) == 1 and apply(old) == 0, "delayed third part")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    mass(trunk)
    mass(glovebox)
    mass(trailer)
end
relocate(glove, direct, 1)
old = confirm(direct, boot)
newer = confirm(boot, spare)
check(apply(newer) == 0 and apply(old) == 1, "delayed direct removal")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    mass(trunk)
end
relocate(spare, pockets, 1)

-- Retain B42's 20-item merge and next transaction on the same action.
-- Both notifications are delivered after both server mutations. One
-- publication must cover the final weight, despite reversed delivery.
useWorld("S")
for i = 1, 21 do sendAddItemToContainer(pockets(), spawn(pockets(), "Nails", 53000 + i)) end
check(deliver() == 21, "batch fixture")
useWorld("A")
local q = ISTimedActionQueue.getTimedActionQueue(owner)
check(#q.queue == 0, "pending test actions")
for i = 1, 21 do q.queue[i] = transfer(pockets, boot, 53000 + i) end
local batch = q.queue[1]
q.current = batch
batch:checkQueueList()
check(#q.queue == 1 and #batch.queueList == 2 and #batch.queueList[1].items == 20, "native merge")
batch.action.reset, batch.action.setTime, batch.action.resetJobDelta = noop, noop, noop
batch.startActionAnim = noop
local create = createItemTransaction
createItemTransaction = function(player, items, src, dest)
    check(player == owner and #items == 1 and src == pockets() and dest == boot(), "next native batch")
    return nativeTransaction(batch, "Done")
end
batch.transactionId = nativeTransaction(batch, "Done")
messages, sent = 0, nil
local function finish(count)
    useWorld("S")
    check(deliver() == 2 * count and vehicleUpdates == 0, "batch packets")
    useWorld("A")
    batch:perform()
    return sent
end
local firstData = finish(20)
local secondData = finish(1)
createItemTransaction = create
check(messages == 2 and firstData.id == 53001 and secondData.id == 53021 and #q.queue == 0, "one per batch")
check(apply(secondData) == 1 and apply(firstData) == 0, "late first batch")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    mass(trunk)
    for i = 1, 21 do check(boot():containsID(53000 + i), "missing batch item") end
end
useWorld("S")
local saved = savedPart(trunk)
check(saved:getItemWithIDRecursiv(53021) and saved:getCapacityWeight() == trunk:getCapacityWeight(),
    "native contents after save")
mass(saved)

-- A character with added capacity can exceed the nominal part capacity.
-- VehiclePart clamps its gauge, but BaseVehicle computes mass from the
-- actual items. Crossing a whole kilogram must still reach both clients.
for i = 1, 80 do sendAddItemToContainer(trunk, spawn(trunk, "Hammer", 54000 + i)) end
X.vehicleWeight(trunk, car)
check(deliver() == 80, "extra-capacity fixture")
local oldMass = car:getMass()
local heavy = confirm(pockets, boot)
check(apply(heavy) == 1 and apply(heavy) == 0, "weight above nominal capacity")
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    check(trunk:getVehiclePart():getContainerContentAmount() == 80 and car:getMass() == oldMass + 1,
        "clamped gauge, correct vehicle mass")
end
sendClientCommand = send
