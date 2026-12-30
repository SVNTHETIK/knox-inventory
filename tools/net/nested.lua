-- Ryen's cupboard (2026-12-26). Every request goes through NetTimedAction and
-- the actual game packet parser. Only the server creates the original items.
local total = 0
local function check(value, why)
    assert(value, why)
    total = total + 1
end

local X = KnoxNestedTransfer
local function bag(id)
    return shelf:getItemWithIDRecursiv(id):getInventory()
end

local function transfer(item, dest)
    return ISInventoryTransferUtil.newInventoryTransferAction(owner, item, item:getContainer(), dest)
end

local function begin(item, dest)
    local act = transfer(item, dest)
    check(act.Type == "KnoxNestedTransfer" and act.maxTime == -1, "wrong route")
    check(act:isValid(), "client validation")
    local remote = request(act)
    check(remote.checked, "server validation")
    return remote, act
end

local function commit(remote, n)
    check(execute(remote), "server completion")
    check(not remote:complete(), "action replay")
    check(deliver() == n, "unexpected packet count")
end

local pack = spawn(shelf, "Bag", 101)
local box = spawn(shelf, "Toolbox", -23)
local inner = spawn(pack:getInventory(), "Bag", 103)
local hammer = spawn(inner:getInventory(), "Hammer", 104)
hammer:getModData().otherMod = "keep"
local nails = spawn(pack:getInventory(), "Nails", 105)
check(shelf:getParent():getContainerIndex(shelf) == 0
    and shelf:getParent():getContainerIndex(pack:getInventory()) == -1, "B42 lost inner address")
sendAddItemToContainer(shelf, pack)
sendAddItemToContainer(shelf, box)
check(deliver() == 2, "initial snapshots")

useWorld("A")
check(bag(103) ~= inner:getInventory(), "aliased worlds")
check(vanillaRoot(shelf) == pack:getContainer() and not vanillaRoot(bag(101)) and not vanillaRoot(bag(103)),
    "B42 should address the real shelf but not either level inside it")
local remote, act = begin(bag(103):getItemWithID(104), bag(-23))
check(remote.fromRoot == shelf and remote.toRoot == shelf and remote.character == player0, "wire roots")
commit(remote, 2)
check(hammer:getContainer() == box:getInventory(), "server original moved")
for _, role in ipairs({"A", "B"}) do
    useWorld(role)
    check(not bag(103):containsID(104) and bag(-23):containsID(104), "stale " .. role)
    check(bag(-23):getItemWithID(104):getModData().otherMod == "keep", "lost modData")
end

-- One top-level bag, a cupboard across and the reverse.
useWorld("A")
commit(begin(bag(101):getItemWithID(105), bag(103)), 1)
check(nails:getContainer() == inner:getInventory(), "shared root")
useWorld("B")
commit(begin(bag(103):getItemWithID(105), cabinet), 2)
useWorld("A")
check(cabinet:containsID(105) and not bag(103):containsID(105), "other furniture")
commit(begin(cabinet:getItemWithID(105), bag(101)), 2)

-- A and B have both started. The winner gets the original, not a copy.
local function competition()
    useWorld("A")
    local a = begin(bag(-23):getItemWithID(104), owner:getInventory())
    useWorld("B")
    local b = begin(bag(-23):getItemWithID(104), owner:getInventory())
    check(execute(a) and not execute(b), "competing claims")
    check(hammer:getContainer() == player0:getInventory()
        and not player1:getInventory():containsID(104), "ownership")
    check(deliver() == 2, "one winner, no extra packets")
    for _, role in ipairs({"A", "B"}) do
        useWorld(role)
        check(not bag(-23):containsID(104), "stale after pickup")
        check(owner:getInventory():containsID(104) == (role == "A"), "private pickup")
    end
    useWorld("A")
    local canceled = begin(owner:getInventory():getItemWithID(104), bag(103))
    execute(canceled, true)
    check(not canceled:complete() and deliver() == 0, "cancel")
    check(hammer:getContainer() == player0:getInventory(), "unchanged on cancel")
    useWorld("A")
    commit(begin(owner:getInventory():getItemWithID(104), bag(103)), 2)
    useWorld("A")
    check(not owner:getInventory():containsID(104) and bag(103):containsID(104), "deposit")
end
competition()

-- Carrying a bag has its own native network address. Do not send its
-- contents to the other player. Normal pickups still use the vanilla class.
useWorld("S")
local carried = spawn(player0:getInventory(), "Bag", 110)
sendAddItemToContainer(player0:getInventory(), carried)
deliver()
useWorld("A")
local function pouch() return owner:getInventory():getItemWithID(110):getInventory() end
check(transfer(shelf:getItemWithID(101), owner:getInventory()).Type == "ISInventoryTransferAction", "ordinary")
commit(begin(bag(103):getItemWithID(104), pouch()), 2)
useWorld("B")
check(not owner:getInventory():containsID(110) and not bag(103):containsID(104), "private bag")
useWorld("A")
check(pouch():containsID(104), "carried destination")
check(transfer(pouch():getItemWithID(104), owner:getInventory()).Type == "ISInventoryTransferAction", "on player")
commit(begin(pouch():getItemWithID(104), bag(103)), 2)
check(hammer:getContainer() == inner:getInventory(), "carried source")

-- The actual window check must follow a replaced bag instead of closing it.
local function watch(role, id)
    useWorld(role)
    local w = {item = bag(id):getContainingItem(), player = function() return owner end,
        view = {container = bag(id), rebuild = function(v) v.rebuilt = true end},
        markAllDirty = function() end, close = function(win) win.closed = true end}
    X.trackWindow(w)
    return w
end
local function refresh(role, w)
    useWorld(role)
    KnoxScreen = {instance = {loot = {containers = {{container = shelf}, {container = cabinet}}}}}
    KnoxContainerWindow.list = {w}
    KnoxContainerWindow.updateAll()
    KnoxContainerWindow.list = {}
    return not w.closed and w.view.rebuilt
end
local wa, wb = watch("A", 103), watch("B", 103)
useWorld("S")
local function coords(id, field, v, auto)
    return {x = 0, y = 0, z = 0, id = id, k = field, v = v, a = auto}
end
syncItemModData = function() error("child modData packet would be invalid") end
check(KnoxNet.serverItems(player0, {list = {
    coords(104, "knox", {k = "i103", x = 1, y = 2}),
    coords(105, "knox", {k = "i101", x = 0, y = 3}),
    coords(105, "knoxS", "more")
}}) == 3, "manual grid move")
check(deliver() == 1, "one snapshot for the outer bag")
check(refresh("A", wa) and wa.view.container == bag(103), "actor window")
check(refresh("B", wb) and wb.view.container == bag(103), "observer window")
check(bag(103):getItemWithID(104):getModData().knox.y == 2, "manual grid synced")
useWorld("S")
check(KnoxNet.serverItems(player0, {list = {
    coords(105, "knoxS", "pending"), coords(105, "knoxP", {k = "i103", x = 1, y = 1})
}}) == 2 and deliver() == 0, "no premature snapshot")
check(KnoxNet.serverItems(player0, {list = {coords(105, "knoxP", "-")}}) == 1 and deliver() == 0,
    "no packet for a canceled cell")

-- Run real drag -> transfer factory -> timed-action queue -> Knox reservations.
-- No socket or clock. Only the animation driver and delayed commands are fakes.
local delayed = {}
sendClientCommand = function(p, module, command, args)
    check(p == owner and module == KnoxNet.MODULE and command == "items", "metadata destination")
    table.insert(delayed, args)
end
local function flushCommands()
    useWorld("S")
    for _, args in ipairs(delayed) do KnoxNet.serverItems(player0, args) end
    delayed = {}
end
local function noop() end
local function running(action)
    action.action = {setActionAnim = noop, setAnimVariable = noop, setOverrideHandModelsObject = noop,
        isStarted = function() return true end, getJobDelta = function() return 0.5 end}
end
ISBaseTimedAction.begin = running
getText = function(k) return k end
local function enqueue(item, dest, x, y)
    local src = item:getContainer()
    local source = {kind = "grid", key = KnoxGrid.containerKey(src, owner), container = src}
    local layout = {key = KnoxGrid.containerKey(dest, owner), container = dest}
    local tile = {item = item, items = {item}}
    KnoxDrag.moveTo(owner, tile, source, layout, x, y, 0)
    check(KnoxGrid.pending[item] ~= nil, "missing reservation")
end
local function nextRequest()
    local q = ISTimedActionQueue.getTimedActionQueue(owner)
    local action = q.queue[1]
    check(action and action == q.current and action:isValid(), "queue head")
    action:start()
    action:update()
    check(action.started and action:isValid(), "timed start")
    return request(action), action
end
local function finishAction(action)
    useWorld("A")
    action:perform()
    KnoxGrid.onFrame()
    KnoxGrid.pendingList()
end
useWorld("A")
local oldsource = bag(101)
local olditem = oldsource:getItemWithID(105)
enqueue(bag(103):getItemWithID(104), bag(-23), 0, 1)
enqueue(olditem, bag(-23), 1, 3)
local q = ISTimedActionQueue.getTimedActionQueue(owner)
check(#q.queue == 2, "queue length")
local pending = KnoxGrid.pending[olditem]
check(pending and pending.target.container == bag(-23), "destination reservation")
local r1, f1 = nextRequest()
flushCommands()
commit(r1, 2)
finishAction(f1)
check(#q.queue == 1, "keep second transfer")
local r2, f2 = nextRequest()
check(r2.checked and f2.item ~= olditem and f2.item:getID() == 105, "queued stale item rebound")
check(KnoxGrid.pending[f2.item] == pending and not KnoxGrid.pending[olditem], "migrated reservation")
check(pending.source.container == f2.srcContainer and pending.target.container == f2.destContainer, "new containers")
commit(r2, 2)
finishAction(f2)
local function empty(t)
    for _ in pairs(t) do return false end
    return true
end
check(#q.queue == 0 and empty(KnoxGrid.pending), "no ghosts after completion")
for _, role in ipairs({"A", "B", "S"}) do
    useWorld(role)
    local p = bag(-23):getItemWithID(105):getModData().knoxP
    check(p and p.k == "i-23" and p.x == 1 and p.y == 3, "drop cell " .. role)
    check(bag(-23):getItemWithID(104):getModData().knoxP.y == 1, "first cell " .. role)
end

-- A stack spanning two trips. The engine rebuilds the source bag in
-- between. A subsequent action with a callback must keep its own turn.
local function lightBatches()
    useWorld("S")
    for i = 1, 23 do spawn(inner:getInventory(), "Nails", 200 + i) end
    sendReplaceItemInContainer(shelf, pack, pack)
    deliver()
    useWorld("A")
    local callback
    for i = 1, 23 do
        local action = transfer(bag(103):getItemWithID(200 + i), owner:getInventory())
        if i == 22 then
            action:setOnComplete(function(item, n) callback = item:getID() + n end, action.item, 7)
        end
        ISTimedActionQueue.add(action)
    end
    for _, count in ipairs({20, 1, 1, 1}) do
        local act, step = nextRequest()
        check(#act.request.ids == count and #step.queueList[1].items == count, "batch limit or callbacks")
        commit(act, 2)
        finishAction(step)
    end
    check(callback == 229 and #q.queue == 0, "callback once and queue drained")
    for _, role in ipairs({"A", "B", "S"}) do
        useWorld(role)
        for i = 1, 23 do
            check(not bag(103):containsID(200 + i), "stale stack")
            local inv = (role == "S" and player0 or owner):getInventory()
            check(inv:containsID(200 + i) == (role ~= "B"), "missing stack item")
        end
    end
end
lightBatches()

-- Moving an empty bag is valid. Its inventory stays usable at the new
-- depth, but it cannot take itself or any of its parents.
useWorld("A")
local function rejected(action, why)
    local r = request(action)
    check(not r.checked and not execute(r) and deliver() == 0, why)
end
rejected(transfer(shelf:getItemWithID(101), bag(103)), "parent into child")
useWorld("A")
rejected(transfer(shelf:getItemWithID(-23), bag(-23)), "bag into itself")
useWorld("A")
commit(begin(bag(101):getItemWithID(103), bag(-23)), 2)
useWorld("A")
commit(begin(owner:getInventory():getItemWithID(201), bag(103)), 2)
check(inner:getInventory():containsID(201), "new depth")

-- World changes after the server has already accepted the action.
local function deniedDuring(change, undo, reason)
    useWorld("A")
    local r = begin(bag(-23):getItemWithID(104), cabinet)
    change()
    check(not execute(r) and hammer:getContainer() == box:getInventory() and deliver() == 0, reason)
    undo()
end
local here = player0:getCurrentSquare()
deniedDuring(function() setOnline(player0, false) end, function() setOnline(player0, true) end, "disconnected")
deniedDuring(function() player0:setCurrentSquare(far) end, function() player0:setCurrentSquare(here) end, "distance")
deniedDuring(function() player0:setCurrentSquare(upstairs) end, function() player0:setCurrentSquare(here) end, "floor")
deniedDuring(function() cabinet:setCapacity(0) end, function() cabinet:setCapacity(100) end, "room")
deniedDuring(function() cabinet:setOnlyAcceptCategory("Food") end,
    function() cabinet:setOnlyAcceptCategory(nil) end, "destination restriction")
deniedDuring(function() hammer:setIsCraftingConsumed(true) end,
    function() hammer:setIsCraftingConsumed(false) end, "used in crafting")
deniedDuring(function() cabinet:getParent():setLockedByCode(987) end,
    function() cabinet:getParent():setLockedByCode(0) end, "new lock")
deniedDuring(function() cabinet:AddItem(box) end, function() shelf:AddItem(box) end, "parent moved")
deniedDuring(function()
    getServerOptions():putOption("SafehouseAllowLoot", "false")
    SafeHouse.getSafehouseList():add(SafeHouse.new(0, 0, 4, 4, "Stranger"))
end, function()
    SafeHouse.clearSafehouseList()
    getServerOptions():putOption("SafehouseAllowLoot", "true")
end, "safehouse")

-- A full common ancestor gains nothing, including moving up onto it.
for _, role in ipairs({"A", "B", "S"}) do useWorld(role); shelf:setCapacity(1) end
useWorld("A")
check(not shelf:hasRoomFor(owner, bag(-23):getItemWithID(104)), "full fixture")
check(KnoxDrag.allowedIn(bag(-23):getItemWithID(104), shelf, owner), "drag up")
check(KnoxDrag.weightRoom({free = true, inKg = 0.1, container = shelf},
    {items = {bag(-23):getItemWithID(104)}}, owner), "batch unpack counts no extra weight")
check(not KnoxDrag.weightRoom({free = true, inKg = 0.1, container = shelf},
    {items = {owner:getInventory():getItemWithID(202)}}, owner), "external batch still too heavy")
commit(begin(bag(-23):getItemWithID(104), shelf), 2)
useWorld("A")
commit(begin(shelf:getItemWithID(104), bag(101)), 2)
useWorld("A")
commit(begin(bag(101):getItemWithID(104), bag(-23)), 2)
useWorld("A")
rejected(transfer(owner:getInventory():getItemWithID(202), bag(101)), "overfilled ancestor")
for _, role in ipairs({"A", "B", "S"}) do useWorld(role); shelf:setCapacity(100) end

-- The client's copy only identifies direct children. A corrupted request
-- or mismatched contents must not touch the server inventory.
local function rejectBadRequests()
    local function invalid(edit, reason)
        useWorld("A")
        local action = transfer(bag(-23):getItemWithID(104), owner:getInventory())
        edit(action.request, action)
        rejected(action, reason)
        check(hammer:getContainer() == box:getInventory(), "changed after " .. reason)
    end
    invalid(function(r) r.ids[2] = 104 end, "repeated id")
    invalid(function(r) r.ids = {} end, "empty")
    invalid(function(r) r.ids[1] = 104.5 end, "fractional")
    invalid(function(r) r.ids[1] = 4294967400 end, "wrapped")
    invalid(function(r) r.ids[1] = "104" end, "wrong ID type")
    invalid(function(r) r.from[1] = 101 end, "other bag")
    invalid(function(r) r.from[2] = 103 end, "wrong depth")
    invalid(function(r) r.from[4] = 103 end, "hole")
    invalid(function(r) r.from = "bag" end, "invalid path")
    invalid(function(r) for i = 1, X.DEPTH + 1 do r.from[i] = -23 end end, "depth")
    invalid(function(r) r.kind = "Base.Nails" end, "wrong type")
    invalid(function(r) for i = 2, X.BATCH + 1 do r.ids[i] = 200 + i end end, "oversized batch")
    invalid(function(r) r.ids[2] = 105 end, "unrelated item")
    invalid(function(r) r.to = {9999} end, "nonexistent destination")

    -- A direct root on both sides never takes the alternate server path.
    local plain = X:new(player0, shelf, cabinet, {from = {}, to = {}, ids = {101}, kind = pack:getFullType()})
    plain:getDuration()
    check(not plain.checked and not plain:complete(), "ordinary server route")
    local other = X:new(player0, shelf, player1:getInventory(),
        {from = {-23}, to = {}, ids = {104}, kind = hammer:getFullType()})
    other:getDuration()
    check(not other.checked and not other:complete(), "someone else's inventory")
    local otherCopy = spawn(cabinet, "Hammer", 104)
    useWorld("A")
    rejected(transfer(bag(-23):getItemWithID(104), cabinet), "destination already contains id")
    cabinet:Remove(otherCopy)
    local function outgoingRequest()
        useWorld("A")
        local act = transfer(owner:getInventory():getItemWithID(202), bag(101))
        return act
    end
    local fav = player0:getInventory():getItemWithID(202)
    fav:setFavorite(true)
    rejected(outgoingRequest(), "favorite")
    fav:setFavorite(false)
    fav:setAttachedSlot(2)
    rejected(outgoingRequest(), "attached")
    fav:setAttachedSlot(-1)
    getServerOptions():putOption("ItemNumbersLimitPerContainer", "2")
    rejected(outgoingRequest(), "item count includes outer bags")
    getServerOptions():putOption("ItemNumbersLimitPerContainer", "0")
end
rejectBadRequests()

-- Atomic rollback when a mod refuses the second item after AddItem.
local function rollback()
    local first = spawn(pack:getInventory(), "Nails", 310)
    local second = spawn(pack:getInventory(), "Refused", 311)
    local fault = X:new(player0, shelf, cabinet, {from = {101}, to = {}, ids = {310, 311}, kind = first:getFullType()})
    fault:getDuration()
    check(fault.checked and not fault:complete(), "injected add failure")
    check(pack:getInventory():getItemWithID(310) == first and pack:getInventory():getItemWithID(311) == second,
        "both originals restored")
    check(not cabinet:containsID(310) and not cabinet:containsID(311) and deliver() == 0, "no partial publication")
    pack:getInventory():Remove(first)
    pack:getInventory():Remove(second)
end
rollback()

-- The observer is already holding a hammer while A moves another item
-- in the same toolbox. Rebind the drag, then cancel if A takes the hammer.
local function liveGrab()
    local watcher = watch("B", -23)
    local held = bag(-23):getItemWithID(104)
    local gone = bag(-23):getItemWithID(105)
    KnoxSelect.toggle({item = held, items = {held}})
    KnoxSelect.toggle({item = gone, items = {gone}})
    KnoxDrag.start({item = held, items = {held}, r = 1}, watcher.view, 1, 0)
    useWorld("A")
    commit(begin(bag(-23):getItemWithID(105), bag(101)), 2)
    check(refresh("B", watcher), "rebind drag window")
    check(KnoxSelect.items[bag(-23):getItemWithID(104)] and not KnoxSelect.items[held]
        and not KnoxSelect.items[gone], "Ctrl selection follows only remaining items")
    check(KnoxDrag.entity and KnoxDrag.entity.item ~= held and KnoxDrag.entity.item == bag(-23):getItemWithID(104)
        and KnoxDrag.entity.items[1] == KnoxDrag.entity.item and KnoxDrag.r == 1 and KnoxDrag.grabX == 1, "keep grab")
    useWorld("A")
    commit(begin(bag(-23):getItemWithID(104), bag(101)), 2)
    check(refresh("B", watcher) and not KnoxDrag.entity and KnoxSelect.isEmpty(), "cancel removed item")
end
liveGrab()

-- A whole stack in the opposite direction uses the native list packet.
local function reverseBatch()
    useWorld("A")
    for i = 2, 21 do ISTimedActionQueue.add(transfer(owner:getInventory():getItemWithID(200 + i), bag(101))) end
    local stackRequest, step = nextRequest()
    check(#stackRequest.request.ids == 20, "inbound stack")
    commit(stackRequest, 2)
    finishAction(step)
    for i = 2, 21 do
        check(not owner:getInventory():containsID(200 + i) and bag(101):containsID(200 + i), "inbound stack id")
    end
end
reverseBatch()

-- Reuse the same hammer through many replacements and action ID wraps.
-- Compare the complete inventory trees, including private ownership. A
-- same-ID duplicate must fail even if getItemWithID would still find one.
useWorld("S")
local secondPack = spawn(cabinet, "Bag", -8800)
sendAddItemToContainer(cabinet, secondPack)
deliver()
local function collect(c, key, out)
    local list = c:getItems()
    for i = 0, list:size() - 1 do
        local it = list:get(i)
        local id = it:getID()
        assert(not out[id] and it:getContainer() == c, "duplicate id or broken parent " .. id)
        out[id] = key .. "/" .. it:getFullType()
        if instanceof(it, "InventoryContainer") then collect(it:getInventory(), key .. "/" .. id, out) end
    end
end
local function snapshot(role)
    useWorld(role)
    local out = {}
    collect(shelf, "shelf", out)
    collect(cabinet, "cabinet", out)
    if role == "S" then
        collect(player0:getInventory(), "A", out)
        collect(player1:getInventory(), "B", out)
    else
        collect(owner:getInventory(), role, out)
    end
    return out
end
local initial = snapshot("S")
local function verifyAll(turn)
    local expected = snapshot("S")
    for id, at in pairs(initial) do
        assert(expected[id] and (id == 104 or expected[id] == at), "server item " .. id .. " at " .. turn)
    end
    for id in pairs(expected) do assert(initial[id], "created item " .. id) end
    for _, role in ipairs({"A", "B"}) do
        local actual = snapshot(role)
        for id, at in pairs(expected) do
            local private = string.sub(at, 1, 1)
            if private == role or (private ~= "A" and private ~= "B") then
                assert(actual[id] == at, "client " .. role .. " item " .. id .. " at " .. turn)
                actual[id] = nil
            end
        end
        assert(empty(actual), "unexpected or private item")
    end
end
local function location(key)
    if key == "cabinet" then return cabinet end
    if key == "own" then return owner:getInventory() end
    if key == "pouch" then return pouch() end
    if key == -8800 then return cabinet:getItemWithID(key):getInventory() end
    return bag(key)
end
local route = {{"A", 101, -8800}, {"B", -8800, "own"}, {"B", "own", 103},
    {"A", 103, -23, 1}, {"A", -23, "pouch"}, {"A", "pouch", 101},
    {"B", 101, "cabinet"}, {"B", "cabinet", 101}}
for turn = 1, 1000 do
    local leg = route[1 + (turn - 1) % #route]
    useWorld(leg[1])
    local action = transfer(location(leg[2]):getItemWithID(104), location(leg[3]))
    assert(action.Type == "KnoxNestedTransfer" and action:isValid(), "route " .. turn)
    local received = request(action)
    assert(received.checked and execute(received) and deliver() == (leg[4] or 2), "wire " .. turn)
    assert(hammer:getModData().otherMod == "keep", "lost unrelated data")
    verifyAll(turn)
end
check(hammer:getContainer() == pack:getInventory(), "1000 transfers complete")

-- A full stack may only fit as individual items. The server counts the
-- entire trip, including contents added while the action was running.
local function limits()
    useWorld("S")
    local freeBox = spawn(cabinet, "Toolbox", 330)
    local filler = spawn(freeBox:getInventory(), "Nails", 331)
    freeBox:setCapacity(1)
    sendAddItemToContainer(cabinet, freeBox)
    deliver()
    useWorld("A")
    local target = cabinet:getItemWithID(330):getInventory()
    local twenty = transfer(bag(101):getItemWithID(202), target)
    for i = 1, 20 do twenty.request.ids[i] = 201 + i end
    rejected(twenty, "group total exceeds remaining capacity")
    check(freeBox:getInventory():getItems():size() == 1 and pack:getInventory():containsID(202), "no partial group")

    -- Deep custom containers and a crowded bag with per-item mod data.
    useWorld("S")
    local big = spawn(cabinet, "Bag", 400)
    local deepest = big
    for i = 2, X.DEPTH do deepest = spawn(deepest:getInventory(), "Bag", 399 + i) end
    local token = spawn(deepest:getInventory(), "Nails", -2147483648)
    local spare = spawn(cabinet, "Bag", 499)
    for i = 1, 256 do
        local entry = spawn(spare:getInventory(), "Nails", 1000 + i)
        entry:getModData().stamp = "entry-" .. i
    end
    sendAddItemToContainer(cabinet, big)
    sendAddItemToContainer(cabinet, spare)
    deliver()
    useWorld("A")
    local function deep()
        return cabinet:getItemWithIDRecursiv(399 + X.DEPTH):getInventory()
    end
    rejected(transfer(cabinet:getItemWithID(499), deep()), "would exceed accessible depth")
    useWorld("A")
    local function crowded() return cabinet:getItemWithID(499):getInventory() end
    commit(begin(deep():getItemWithID(-2147483648), crowded()), 2)
    for _, role in ipairs({"A", "B", "S"}) do
        useWorld(role)
        check(not deep():containsID(-2147483648) and crowded():getItems():size() == 257
            and crowded():containsID(-2147483648), "deep to full " .. role)
        for i = 1, 256 do
            assert(crowded():getItemWithID(1000 + i):getModData().stamp == "entry-" .. i, "crowded contents")
        end
    end
    useWorld("B")
    commit(begin(crowded():getItemWithID(-2147483648), deep()), 2)
    check(token:getContainer() == deepest:getInventory(), "signed ID and deep return")
end
limits()

-- A delayed or invalid UI hint must not be able to change any other
-- field, take priority over a different destination, or stop publication.
local function actionChain()
    useWorld("S")
    hammer:getModData().knoxP = nil
    hammer:getModData().knoxS = "keep-stack"
    useWorld("A")
    local malformed = transfer(bag(101):getItemWithID(104), bag(-23))
    malformed.request.places = {{p = {k = "i101", x = 1, y = 2}, s = "wrong", otherMod = "overwrite"}}
    commit(request(malformed), 2)
    check(not hammer:getModData().knoxP and hammer:getModData().knoxS == "keep-stack"
        and hammer:getModData().otherMod == "keep", "invalid hints")
    useWorld("A")
    local after, callbackDest
    local chain = transfer(bag(-23):getItemWithID(104), bag(101))
    chain:setOnComplete(function(it, dest) after, callbackDest = it, dest end, chain.item, chain.destContainer)
    ISTimedActionQueue.add(chain)
    local rc, fc = nextRequest()
    commit(rc, 2)
    finishAction(fc)
    check(after == bag(101):getItemWithID(104) and callbackDest == bag(101), "new instances in callback")
    local gear = transfer(after, owner:getInventory())
    ISTimedActionQueue.add(gear)
    local follow = {character = owner, item = after, Type = "equip", begin = running, isValidStart = function() return true end}
    ISTimedActionQueue.add(follow)
    local pickup, pick = nextRequest()
    commit(pickup, 2)
    finishAction(pick)
    check(q.current == follow and follow.item == owner:getInventory():getItemWithID(104), "gear after pickup")
    q:onCompleted(follow)
    check(#q.queue == 0, "follow-up completed")

    -- If the server can no longer grant a drag, clear the local reservation.
    useWorld("A")
    local waiting = bag(101):getItemWithID(105)
    enqueue(waiting, bag(-23), 0, 0)
    local denied, ongoing = nextRequest()
    flushCommands()
    player0:setCurrentSquare(far)
    check(not execute(denied) and deliver() == 0, "lost reach")
    player0:setCurrentSquare(here)
    useWorld("A")
    ongoing:stop()
    KnoxGrid.onFrame()
    KnoxGrid.pendingList()
    check(empty(KnoxGrid.pending) and #q.queue == 0 and not waiting:getModData().knoxP, "rejected drop cleanup")
    flushCommands()
    check(not nails:getModData().knoxP and deliver() == 0, "no stale server cell")

    -- The feature is confined to enabled Knox MP clients and real world bags.
    useWorld("A")
    local oldForPlayer = Knox.forPlayer
    Knox.forPlayer = function() return false end
    check(transfer(bag(101):getItemWithID(105), owner:getInventory()).Type == "ISInventoryTransferAction",
        "disabled inventory")
    Knox.forPlayer = oldForPlayer
    local client = isClient
    isClient = function() return false end
    check(transfer(bag(101):getItemWithID(105), owner:getInventory()).Type == "ISInventoryTransferAction", "single player")
    isClient = client
end
actionChain()

-- A reconnect should see the same IDs, nesting, positions and metadata as
-- both clients. Read back container bytes, including a full stack and a
-- heavily populated bag, without touching any save or loading a game.
local function saveReadback()
    local function checkpoint(label)
        local expected = snapshot("S")
        local saved = {}
        local left, right = savedCopy(shelf), savedCopy(cabinet)
        local mine, theirs = savedCopy(player0:getInventory()), savedCopy(player1:getInventory())
        collect(left, "shelf", saved)
        collect(right, "cabinet", saved)
        collect(mine, "A", saved)
        collect(theirs, "B", saved)
        for id, at in pairs(expected) do
            assert(saved[id] == at, "wrong place after reload " .. label .. " / " .. id)
            saved[id] = nil
        end
        check(empty(saved) and left:isExplored() and left:isHasBeenLooted(), "checkpoint " .. label)
        local item = left:getItemWithIDRecursiv(104) or right:getItemWithIDRecursiv(104) or mine:getItemWithIDRecursiv(104)
        check(item and item ~= hammer and item:getModData().otherMod == "keep", "independent original " .. label)
        check(right:getItemWithIDRecursiv(1256):getModData().stamp == "entry-256", "metadata persisted " .. label)
        return item
    end
    checkpoint("player")
    useWorld("A")
    enqueue(owner:getInventory():getItemWithID(104), bag(103), 2, 1)
    local rr, returning = nextRequest()
    -- Deliver the action before its grid command. The packet must carry the
    -- intended cell in its own right. The old source no longer has the item.
    commit(rr, 2)
    finishAction(returning)
    flushCommands()
    check(deliver() == 0, "delayed UI command did not overwrite a completed move")
    local md = checkpoint("toolbox inside shelf"):getModData()
    check(md.knoxP and md.knoxP.k == "i103" and md.knoxP.x == 2 and md.knoxP.y == 1, "drop cell persisted")
    useWorld("B")
    commit(begin(bag(103):getItemWithID(104), cabinet), 2)
    checkpoint("other furniture")
    useWorld("A")
    commit(begin(cabinet:getItemWithID(104), bag(-23)), 2)
    checkpoint("toolbox")
end
saveReadback()

-- A B-side update replaces both of A's bags while another task is still
-- ahead of this transfer. The queued callback must get live objects too.
local function staleReferences()
    useWorld("A")
    local queued = transfer(bag(-23):getItemWithID(104), bag(101))
    local result
    queued:setOnComplete(function(item, dest, src, num) result = {item, dest, src, num} end,
        queued.item, queued.destContainer, queued.srcContainer, 17)
    ISTimedActionQueue.add(queued)
    useWorld("B")
    commit(begin(bag(101):getItemWithID(105), bag(-23)), 2)
    useWorld("A")
    local late, cb = nextRequest()
    commit(late, 2)
    finishAction(cb)
    check(result[1] == bag(101):getItemWithID(104) and result[2] == bag(101)
        and result[3] == bag(-23) and result[4] == 17, "callback after observer replacement")

    -- A server can keep an old hotbar slot on an item already stored in a
    -- bag (SA_AS). Taking it into pockets must not silently equip or hide it.
    useWorld("S")
    hammer:setAttachedSlot(4)
    hammer:setAttachedSlotType("Back")
    hammer:setAttachedToModel("Back")
    sendReplaceItemInContainer(shelf, pack, pack)
    deliver()
    useWorld("B")
    local oldSlot = bag(101):getItemWithID(104)
    check(not KnoxGrid.isEquippedNow(oldSlot, owner), "visible in bag")
    commit(begin(oldSlot, owner:getInventory()), 2)
    useWorld("B")
    local picked = owner:getInventory():getItemWithID(104)
    check(hammer:getAttachedSlot() == -1 and not hammer:getAttachedSlotType() and not hammer:getAttachedToModel()
        and not KnoxGrid.isEquippedNow(picked, owner), "stale slot not revived in pockets")
end
staleReferences()

-- A second compartment belonging to the very same piece of furniture
-- (e.g. fridge and freezer) has its own real index, unlike a bag inside.
useWorld("S")
local secondDrawer = drawer
local drawerBox = spawn(drawer, "Toolbox", -8100)
sendAddItemToContainer(drawer, drawerBox)
deliver()
useWorld("A")
local function inDrawer() return drawer:getItemWithID(-8100):getInventory() end
check(vanillaRoot(drawer) == secondDrawer and not vanillaRoot(inDrawer()), "secondary compartment address")
commit(begin(bag(-23):getItemWithID(105), inDrawer()), 2)
for _, who in ipairs({"A", "B", "S"}) do
    useWorld(who)
    check(inDrawer():containsID(105) and not shelf:getItemWithIDRecursiv(105), "second drawer " .. who)
end
useWorld("B")
commit(begin(inDrawer():getItemWithID(105), bag(101)), 2)
check(nails:getContainer() == pack:getInventory(), "secondary return")

-- Run Shift+click and Take all through the mod's grid/selection code. Only
-- the synthetic item sizes and the window shell stand in for UI.
useWorld("S")
for i = 1, 4 do spawn(inDrawer(), i <= 2 and "Hammer" or "Nails", 7100 + i) end
sendReplaceItemInContainer(drawer, drawerBox, drawerBox)
deliver()
useWorld("A")
KnoxFootprint.overrides = {
    ["Base.Bag"] = {stack = 1}, ["Base.Toolbox"] = {stack = 1},
    ["Base.Hammer"] = {stack = 1}, ["Base.Nails"] = {stack = 50}
}
KnoxFootprint.stack = function(it) return KnoxFootprint.overrides[it:getFullType()].stack end
KnoxFootprint.get = function() return 1, 1 end
local function grid(c)
    KnoxGrid.fixedSize[c] = {cols = 8, rows = 8}
    local v = {container = c, player = function() return owner end, getIsVisible = function() return true end,
        markDirty = noop, layout = KnoxGrid.build(c, owner, true)}
    return v
end
local function views()
    local pockets, items = grid(owner:getInventory()), grid(inDrawer())
    KnoxScreen = {instance = {player = pockets.player, inventory = {sections = {{view = pockets}}},
        loot = {containers = {{container = drawer}, {container = shelf}, {container = cabinet}}}}}
    KnoxContainerWindow.list = {{view = items}}
    return items, pockets
end
local items, pockets = views()
local one
for _, tile in ipairs(items.layout.placed) do
    if tile.item:getID() == 7101 then one = tile end
end
check(one and #items.layout.placed == 3, "actual grid and stack")
-- Actual InventoryItem and ArrayList inputs must update in place as a
-- recipe changes, and leave no progress behind (audit, 2026-12-30).
do
    local action = {action = {}, maxTime = 20, item = one.item, inputs = {drawer:getItems()},
        character = owner, getJobDelta = function() return 0.4 end}
    local container = drawer:getItemWithID(-8100)
    check(not q.queue[1], "the recipe test needs an empty queue")
    q.queue[1] = action
    KnoxGrid.updateUse(owner)
    local inputs = KnoxGrid.useNow
    check(inputs[one.item] == 0.4 and inputs[container] == 0.4, "recipe and single item")
    action.inputs = nil
    KnoxGrid.updateUse(owner)
    check(KnoxGrid.useNow == inputs and not inputs[container] and inputs[one.item] == 0.4, "changed recipe inputs")
    q.queue[1] = nil
    KnoxGrid.updateUse(owner)
    check(not inputs[one.item] and not KnoxGrid.useNow[one.item], "action ended, inputs released")
    q.queue[1] = action
    KnoxGrid.updateUse(owner)
    KnoxGrid.releaseHover()
    check(not inputs[one.item] and not KnoxGrid.useNow[one.item], "closed screen, inputs released")
    q.queue[1] = nil
end
KnoxActions.quickTransfer(one, items, owner)
check(#q.queue == 1, "Shift+click enqueued")
local function runQueued()
    local received, live = nextRequest()
    KnoxNet.flush()
    flushCommands()
    local extra = deliver()
    check(extra == 0, "metadata before action: " .. tostring(extra))
    commit(received, 2)
    finishAction(live)
end
runQueued()
items, pockets = views()
check(#items.layout.placed == 2 and owner:getInventory():containsID(7101), "Shift+click received")
KnoxActions.takeAll(items, owner)
check(#q.queue == 3, "Take all with a stack")
runQueued()
runQueued()
items, pockets = views()
check(#q.queue == 0 and #items.layout.placed == 0 and empty(KnoxGrid.pending), "Take all drained")
for i = 1, 4 do
    check(player0:getInventory():containsID(7100 + i) and owner:getInventory():containsID(7100 + i), "take all " .. i)
end

-- Return a stack with an existing group and cell, then have the server
-- refuse Take all after it started. No tentative stack, cell or home key
-- should have reached either the server or the observer.
local function cancelStack()
    useWorld("A")
    for i = 3, 4 do
        useWorld("A")
        commit(begin(owner:getInventory():getItemWithID(7100 + i), inDrawer()), 2)
    end
    useWorld("S")
    for i = 3, 4 do
        local old = inDrawer():getItemWithID(7100 + i):getModData()
        old.knoxS, old.knoxP, old.knoxH = "original-stack", nil, {k = "p", x = 1, y = 2}
    end
    sendReplaceItemInContainer(drawer, drawerBox, drawerBox)
    deliver()
    useWorld("A")
    items = views()
    check(#items.layout.placed == 1 and #items.layout.placed[1].items == 2, "cancellation stack")
    KnoxActions.takeAll(items, owner)
    local pendingBatch, moving = nextRequest()
    check(#pendingBatch.request.ids == 2 and #pendingBatch.request.places == 2, "batched hints")
    KnoxNet.flush()
    flushCommands()
    check(deliver() == 0, "no early stack broadcast")
    setOnline(player0, false)
    check(not execute(pendingBatch) and deliver() == 0, "disconnect with a stack")
    setOnline(player0, true)
    useWorld("A")
    moving:stop()
    KnoxGrid.onFrame()
    KnoxGrid.pendingList()
    KnoxNet.flush()
    flushCommands()
    check(empty(KnoxGrid.pending) and #q.queue == 0 and deliver() == 0, "no cancel broadcast or reservation")
    for _, role in ipairs({"A", "B", "S"}) do
        useWorld(role)
        for i = 3, 4 do
            local old = inDrawer():getItemWithID(7100 + i):getModData()
            check(old.knoxS == "original-stack" and not old.knoxP and old.knoxH.k == "p", "canceled stack " .. role)
        end
    end
end
cancelStack()

-- A folder already at the server's item limit can still be unpacked
-- on the same shelf. Moving an extra item into it stays forbidden.
useWorld("A")
getServerOptions():putOption("ItemNumbersLimitPerContainer", "3")
check(luautils.countItemsRecursive({drawer}, 0) == 3, "count limit fixture")
local unpack = transfer(inDrawer():getItemWithID(7103), drawer)
check(unpack:isValid(), "counting the same item twice on unpack")
commit(request(unpack), 2)
useWorld("A")
commit(begin(drawer:getItemWithID(7103), inDrawer()), 2)
useWorld("A")
rejected(transfer(owner:getInventory():getItemWithID(7101), inDrawer()), "external item over server limit")
getServerOptions():putOption("ItemNumbersLimitPerContainer", "0")

-- Nonempty bag, then move each item separately. Real item classes have
-- different wire and save formats. The test scripts use artificial sizes.
local function fieldKit()
    local function inspect(c, label)
        local food = c:getItemWithIDRecursiv(-7401)
        local bottle = c:getItemWithIDRecursiv(-7402)
        local gun = c:getItemWithIDRecursiv(-7403)
        local coat = c:getItemWithIDRecursiv(-7404)
        check(food and food:getCalories() == 245 and food:getModData().extra.flavour == "garlic", "food " .. label)
        check(bottle and math.abs(bottle:getCurrentUsesFloat() - 0.375) < 0.001, "part full " .. label)
        check(gun and gun:getCondition() == 6 and gun:getModData().extra.code == "mark", "weapon " .. label)
        check(coat and math.abs(coat:getWetness() - 25) < 0.01 and coat:getModData().owner == "fieldkit",
            "coat " .. label)
    end
    useWorld("S")
    local kit = spawn(inDrawer(), "Bag", -7400)
    local c = kit:getInventory()
    local food = spawn(c, "Snack", -7401)
    food:setCalories(245)
    food:getModData().extra = {flavour = "garlic"}
    spawn(c, "Bottle", -7402):setCurrentUsesFloat(0.375)
    local gun = spawn(c, "Pistol", -7403)
    gun:setConditionMax(10)
    gun:setCondition(6)
    gun:getModData().extra = {code = "mark"}
    local coat = spawn(c, "Coat", -7404)
    coat:setWetness(25)
    coat:getModData().owner = "fieldkit"
    inspect(drawer, "original")
    sendReplaceItemInContainer(drawer, drawerBox, drawerBox)
    deliver()
    useWorld("B")
    inspect(drawer, "before")
    commit(begin(inDrawer():getItemWithID(-7400), bag(103)), 2)
    for _, who in ipairs({"A", "B", "S"}) do
        useWorld(who)
        check(not drawer:getItemWithIDRecursiv(-7401), "contents left drawer")
        inspect(shelf, "whole nonempty bag " .. who)
    end
    for i = 1, 4 do
        useWorld("A")
        commit(begin(bag(-7400):getItemWithID(-7400 - i), pouch()), 2)
    end
    useWorld("S")
    inspect(savedCopy(player0:getInventory()), "saved player")
    useWorld("A")
    inspect(pouch(), "after pickup")
    for i = 1, 4 do
        useWorld("A")
        commit(begin(pouch():getItemWithID(-7400 - i), inDrawer()), 2)
    end
    for _, who in ipairs({"A", "B", "S"}) do
        useWorld(who)
        inspect(drawer, "second transfer " .. who)
    end
    inspect(savedCopy(drawer), "saved drawer")
    return coat
end

-- Regression for the previous MP wear fix. The action is constructed before
-- pickup. Both the transferred item and its original bag are replaced on
-- the client. Wear the real server item, then return the displaced jacket.
local function changeCoat(coat)
    local old = spawn(player0:getInventory(), "Coat", -7501)
    player0:getWornItems():setItem(ItemBodyLocation.JACKET, old)
    sendAddItemToContainer(player0:getInventory(), old)
    coat:getModData().knox = {k = "i-8100", x = 5, y = 3, r = 0}
    sendReplaceItemInContainer(drawer, drawerBox, drawerBox)
    deliver()
    useWorld("A")
    for _, name in ipairs({"Coat", "Pistol", "Snack", "Bottle"}) do
        KnoxFootprint.overrides["Base." .. name] = {stack = 1}
    end
    KnoxFootprint.NEST_CAPACITY = 50
    local clientOld = owner:getInventory():getItemWithID(-7501)
    owner:getWornItems():setItem(ItemBodyLocation.JACKET, clientOld)
    triggerEvent = noop
    views()
    local first = inDrawer():getItemWithID(-7404)
    local pickup = transfer(first, owner:getInventory())
    local wear = ISWearClothing:new(owner, first)
    wear.begin = running
    ISTimedActionQueue.add(pickup)
    ISTimedActionQueue.add(wear)
    runQueued()
    check(q.current == wear and wear.item == owner:getInventory():getItemWithID(-7404) and wear.item ~= first,
        "wear reference not replaced")
    check(wear:isValid() and wear.knoxReturnSource, "wear client")
    local serverWear = request(wear)
    check(serverWear.character == player0 and serverWear.item == coat and serverWear:isValid(), "wear server")
    check(execute(serverWear) and player0:getWornItem(ItemBodyLocation.JACKET) == coat, "server wore original")
    useWorld("A")
    views()
    -- Appearance replication is separate from the inventory packets.
    owner:getWornItems():setItem(ItemBodyLocation.JACKET, wear.item)
    finishAction(wear)
    check(#q.queue == 1 and q.queue[1].item == clientOld and q.queue[1].destContainer == inDrawer(),
        "displaced coat queued to live bag")
    runQueued()
    check(inDrawer():containsID(-7501) and not owner:getInventory():containsID(-7501), "old coat returned")
    useWorld("S")
    local p = old:getModData().knoxP
    check(old:getContainer() == inDrawer() and p.k == "i-8100" and p.x == 5 and p.y == 3, "old coat cell")
    useWorld("B")
    check(inDrawer():containsID(-7501) and not inDrawer():containsID(-7404), "observer sees one exchange")
end
changeCoat(fieldKit())
if runNestedStress then stressStats = runNestedStress(drawerBox, inDrawer, bag, transfer) end
verified = total
