-- The menu is detached. Its options and all inventory actions are real.
local K, C = KnoxContextMenu, ISInventoryPaneContextMenu
local function check(ok, why)
    assert(ok, why)
    verified = verified + 1
end
local function seat()
    driveForDrop(0)
    local p = owner or player0
    p:setVehicle(car)
    car:getPassengerDoor(0):getDoor():setOpen(true)
    car:getPassengerDoor(0):getChildWindow():getWindow():setOpen(false)
    for x = 0, 3 do
        local sq = getCell():getGridSquare(x, 0, 0)
        sq:setSolidFloor(true)
        sq:setSolidFloorCached(true)
    end
end
useWorld("A")
seat()
check(KnoxNestedTransfer.canDropFromUI(owner), "B42 drop origins")

local function noop() end
local menu = setmetatable({options = {}, optionPool = {}, player = 0, setHeight = noop, setWidth = noop,
    calcHeight = noop, calcWidth = function() return 100 end, getScrollHeight = function() return 0 end,
    closeAll = noop, getIsVisible = function() return true end}, {__index = ISContextMenu})
getPlayerContextMenu = function() return menu end
KnoxScreen = nil
UIManager = {getUI = function() return {size = function() return 0 end} end}
ISDropVehicleItemAction.begin = KnoxNestedTransfer.begin
local function choose(it, via)
    if via == "bar" then
        local hb = {playerNum = 0, chr = owner, attachedItems = {it},
            knoxHandDrag = {index = 1, item = it, moved = true}}
        ISHotbar.onMouseUpOutside(hb, 0, 0)
    else
        if via == "foreign" then K.target = nil else K.setTarget({it}, 0) end
        menu:clear()
        if via == "reused" then menu:addOption("old") end
        menu:clear() -- ISHotbar:doMenu obtains the same root twice
        menu:addOption(getText("ContextMenu_Drop"), {{items = {it, it}}, it}, C.onDropItems, 0)
        menu.knoxL, menu.mouseOver = {byIndex = {{i = 1, h = 20}}}, 1
        menu:onMouseUp(1, 1)
    end
    return ISTimedActionQueue.getTimedActionQueue(owner).queue[1]
end

local function prepare(id, kind)
    useWorld("S")
    seat()
    local it = spawn(player0:getInventory(), kind or "Nails", id)
    sendAddItemToContainer(player0:getInventory(), it)
    check(deliver() == 1, "shortcut fixture")
    useWorld("A")
    seat()
    return owner:getInventory():getItemWithID(id), it
end

for i, via in ipairs({"menu", "bar", "menu", "bar"}) do
    local it, original = prepare(65200 + i)
    local a = choose(it, via)
    check(a and getmetatable(a) == KnoxDoorDrop and a.item == it and not a.localDrop and a:isValid(), via .. i .. " " .. tostring(a and getmetatable(a).Type))
    a:start()
    local remote = request(a)
    check(remote.item == original and remote.dropSquare:getX() == 1, "actor and initial door")
    driveForDrop(2)
    if i <= 2 then
        check(execute(remote) and deliver() == 2 and original:getWorldItem():getSquare():getX() == 3
            and not original:getModData().knoxP, "current door, no grid " .. via)
        useWorld("A")
        a:perform()
    else
        car:getPassengerDoor(0):getDoor():setOpen(false)
        check(not execute(remote) and deliver() == 0 and player0:getInventory():getItemWithID(it:getID()) == original,
            "closed " .. via)
        useWorld("A")
        a:stop()
    end
    check(not ISTimedActionQueue.getTimedActionQueue(owner).queue[1], "shortcut queue")
end

local test = prepare(65205)
local function stock(via)
    local a = choose(test, via)
    check(a and getmetatable(a) == ISDropVehicleItemAction, "stock " .. via)
    a:stop()
end
stock("foreign")
stock("reused")
local f = C.onDropItems
C.onDropItems = function(...) return f(...) end
stock("menu")
C.onDropItems = f
test:setType("CandleLit")
stock("bar")
test:setType("Nails")
local drop, calls = C.dropItem, 0
C.dropItem = function(item) if item == test then calls = calls + 1 end end
check(not choose(test, "bar") and not choose(test, "menu") and calls == 2, "modded drop")
C.dropItem = drop

-- A timed action can be acknowledged before Equip clears the owner's
-- hand. The other hand may still hold another item, or the same one.
local q = ISTimedActionQueue.getTimedActionQueue(owner)
local oldBegin, oldBar = ISUnequipAction.begin, getPlayerHotbar
ISUnequipAction.begin, getPlayerHotbar = KnoxNestedTransfer.begin, noop
local function hold(p, main, other)
    p:setPrimaryHandItem(main)
    p:setSecondaryHandItem(other)
end
local function drag(it)
    local hb = {playerNum = 0, chr = owner, knoxHandDrag = {item = it, moved = true}}
    ISHotbar.onMouseUpOutside(hb, 0, 0)
    local n = #q.queue
    check(n >= 2 and q.queue[n-1].Type == "ISUnequipAction" and getmetatable(q.queue[n]) == KnoxDoorDrop, "release first")
    return q.queue[n-1], q.queue[n]
end
local other, otherServer = prepare(65206)
for i, mode in ipairs({"primary", "secondary", "both", "swapped", "busy"}) do
    local it, original = prepare(65210 + i)
    local main, off = mode ~= "secondary", mode ~= "primary"
    hold(owner, main and it or other, off and it or other)
    useWorld("S")
    hold(player0, mode == "swapped" and otherServer or (main and original or otherServer), off and original or otherServer)
    useWorld("A")
    local u, a = drag(it)
    local release = request(u)
    check(execute(release) and not player0:isHandItem(original), "server release")
    useWorld("A")
    if mode == "secondary" then receiveEquip() end
    u:perform()
    check(q.queue[1] == a and a:isValid() and it:isEquipped() == (mode ~= "secondary"), "release order " .. mode)
    a:start()
    local remote = request(a)
    check(not remote.knoxRelease and not remote.localDrop, "client state stayed private")
    if mode ~= "secondary" then
        useWorld("A")
        receiveEquip()
        check(not owner:isHandItem(it), "delayed release " .. mode)
        useWorld("S")
    end
    if mode == "busy" then player0:setSecondaryHandItem(otherServer) end
    if mode == "swapped" or mode == "busy" then
        check(not execute(remote) and deliver() == 0 and not original:getWorldItem()
            and player0:getInventory():containsID(it:getID()) and player0:isHandItem(otherServer), "kept replacement " .. mode)
        useWorld("A")
        a:stop()
    else
        driveForDrop(2)
        check(execute(remote) and deliver() == 2 and original:getWorldItem():getSquare():getX() == 3, "held " .. mode)
        useWorld("A")
        check(owner:isHandItem(other) == (mode ~= "both"), "other hand " .. mode)
        a:perform()
    end
    hold(owner)
    useWorld("S")
    hold(player0)
end

local it = prepare(65220)
hold(owner, it)
local before = ISBaseTimedAction:new(owner)
before.begin = KnoxNestedTransfer.begin
ISTimedActionQueue.add(before)
local u, a = drag(it)
hold(owner, other)
q:onCompleted(before)
check(not q.queue[1] and not a:isValid() and owner:isHandItem(other) and not it:getWorldItem(), "changed before release")
hold(owner, it)
u, a = drag(it)
u:stop()
hold(owner)
check(not q.queue[1] and not a:isValid() and owner:getInventory():containsID(it:getID()), "cancelled release")
-- A worn item is cleared by SyncClothing, also independent of the ACK.
delayCoat = true
local jacket = ItemBodyLocation.JACKET
local spare, spareServer = prepare(65221, "Coat")
for i, mode in ipairs({"late", "early", "busy"}) do
    local coat, original = prepare(65221 + i, "Coat")
    owner:getWornItems():setItem(jacket, coat)
    useWorld("S")
    player0:getWornItems():setItem(jacket, original)
    useWorld("A")
    local release = choose(coat, "menu")
    local drop = q.queue[2]
    check(release.Type == "ISUnequipAction" and release.item == coat and drop.item == coat, "remove coat")
    local action = request(release)
    check(execute(action) and not player0:getWornItem(jacket), "server removed coat")
    useWorld("A")
    if mode == "early" then receiveEquip() end
    release:perform()
    check(q.queue[1] == drop and drop:isValid() and coat:isEquipped() == (mode ~= "early"), "coat order " .. mode)
    drop:start()
    local remote = request(drop)
    check(not remote.knoxRelease and remote.spec.worn and remote.item == original, "coat server identity")
    useWorld("A")
    if mode ~= "early" then receiveEquip() end
    check(not owner:getWornItem(jacket), "received clothing")
    useWorld("S")
    if mode == "busy" then
        player0:getWornItems():setItem(jacket, spareServer)
        check(not execute(remote) and deliver() == 0 and not original:getWorldItem()
            and player0:getInventory():containsID(coat:getID()) and player0:getWornItem(jacket) == spareServer, "coat changed")
        player0:getWornItems():remove(spareServer)
        useWorld("A")
        drop:stop()
    else
        driveForDrop(2)
        check(execute(remote) and deliver() == 2 and original:getWorldItem():getSquare():getX() == 3, "coat drop " .. mode)
        useWorld("A")
        drop:perform()
    end
end
delayCoat = nil
local coat = prepare(65225, "Coat")
owner:getWornItems():setItem(jacket, coat)
ISTimedActionQueue.add(before)
choose(coat, "menu")
a = q.queue[3]
owner:getWornItems():setItem(jacket, spare)
q:onCompleted(before)
check(not q.queue[1] and not a:isValid() and owner:getWornItem(jacket) == spare and not coat:getWorldItem(), "coat replaced")
owner:getWornItems():setItem(jacket, coat)
u = choose(coat, "menu")
a = q.queue[2]
u:stop()
owner:getWornItems():remove(coat)
check(not q.queue[1] and not a:isValid() and owner:getInventory():containsID(coat:getID()), "cancelled coat")
ISUnequipAction.begin, getPlayerHotbar = oldBegin, oldBar
