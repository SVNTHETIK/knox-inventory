-- Author, 2026-12-30. Two independent clients and a server on the B42 wire.
local count = 0
local function check(ok, name)
    assert(ok, name)
    count = count + 1
end
local function set(a, h, m, on)
    a:setAlarmSet(on)
    a:setHour(h)
    a:setMinute(m)
    return a
end
local function matches(a,h,m,on)
    return a:getHour() == h and a:getMinute() == m and a:isAlarmSet() == on
end
local function prepare(a,h,m,on)
    local act = KnoxAlarm.capture(owner, a)
    check(act and act.Type == "KnoxAlarm", "alarm not bound")
    local r = act.request
    r.hour, r.minute, r.on = h, m, on
    check(act:isValid(), "invalid local alarm")
    return act
end
useWorld("S")
local pack = spawn(shelf, "Bag", 98215)
local inner = spawn(pack:getInventory(), "Bag", 98216)
local alarm = set(spawn(inner:getInventory(), "Clock", -98520), 11, 40, false)
local watch = set(spawn(shelf, "Watch", -98521), 15, 20, true)
local held = spawn(player0:getInventory(), "Bag", 98217)
local carried = set(spawn(held:getInventory(), "Clock", -98522), 6, 0, true)
sendAddItemToContainer(shelf, pack)
sendAddItemToContainer(shelf, watch)
sendAddItemToContainer(player0:getInventory(), held)
check(deliver() == 3, "setup")
useWorld("A")
local function clock() return shelf:getItemWithIDRecursiv(-98520) end
check(matches(clock(),11,40,false), "clock initial")
local a = request(prepare(clock(), 8, 10, true))
check(a.character==player0 and a.root==shelf, "owner mismatch")
useWorld("B")
local b = request(prepare(clock(), 9, 20, true))
check(execute(a) and not execute(b), "two edits race")
check(matches(alarm,8,10,true) and not a:complete(), "server only first wins")
check(deliver() == 1, "one mutation")
for _, role in ipairs({"A","B"}) do
    useWorld(role)
    check(matches(clock(),8,10,true), "world bag stale " .. role)
end
useWorld("B")
check(execute(request(prepare(shelf:getItemWithID(-98521), 5, 40, false))), "watch toggle")
check(matches(watch,5,40,false) and deliver() == 1, "watch update")
for _, role in ipairs({"A","B"}) do
    useWorld(role)
    check(matches(shelf:getItemWithID(-98521),5,40,false), "watch stale " .. role)
end
useWorld("A")
local original = owner:getInventory():getItemWithID(98217)
check(execute(request(prepare(original:getInventory():getItemWithID(-98522),0,0,false))), "carried change")
check(matches(carried,0,0,false) and deliver() == 1, "carried sync")
useWorld("A")
check(owner:getInventory():getItemWithID(98217)==original and matches(original:getInventory():getItemWithID(-98522),0,0,false), "replaced carried bag")
useWorld("B")
check(not owner:getInventory():getItemWithID(98217),"carried leaked")
useWorld("S")
local saved = savedCopy(shelf)
check(matches(saved:getItemWithIDRecursiv(-98520),8,10,true) and matches(saved:getItemWithID(-98521),5,40,false),"save/load")
-- Keep the same server item even when a client submits stale controls,
-- a forged type, a different path, or leaves before the action completes.
for _, bad in ipairs({{"minute", 61}, {"hour", -1}, {"hour", 24}, {"minute", 32}, {"minute", 0.1},
        {"on", 0}, {"id", -98521}, {"kind", "Base.Watch"}, {"path", {98215}}, {"oldOn", false}}) do
    useWorld("A")
    local act = prepare(clock(), 7, 0, false)
    act.request[bad[1]] = bad[2]
    check(not act:isValid(), "invalid client value " .. bad[1])
    check(not execute(request(act)) and deliver() == 0, "accepted invalid " .. bad[1])
end
useWorld("A")
local cancel = request(prepare(clock(), 7, 0, false))
execute(cancel, true)
check(not cancel:complete() and deliver() == 0, "cancel")
useWorld("B")
local disconnect = request(prepare(clock(), 7, 0, false))
setOnline(player1, false)
check(not execute(disconnect) and deliver() == 0, "disconnected user")
setOnline(player1, true)
for _, other in ipairs({upstairs, far}) do
    useWorld("A")
    local left = request(prepare(clock(), 7, 0, false))
    local old = player0:getCurrentSquare()
    player0:setCurrentSquare(other)
    check(not execute(left) and deliver() == 0, "out of range")
    player0:setCurrentSquare(old)
end
useWorld("A")
local stale = request(prepare(clock(),7,10,true))
shelf:AddItem(alarm)
check(not execute(stale) and matches(alarm,8,10,true) and deliver()==0, "moved before confirmation")
verified = verified + count
