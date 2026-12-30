-- Device lifetimes, delayed controls and fluid previews (audit, 2026-12-13).
local T, R, V = KnoxTheme, KnoxRadioWindow, KnoxTVWindow
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else print("FAIL " .. name) fail = fail + 1 end
end
local function yes() return true end
local function no() return false end
local function none() end
local function zero() return 0 end
local function x(o) return o.x end
function instanceof(o, kind) return o.kind == kind end
KnoxSlotPicker = {}
T.refresh()
T.fold = function(w, finish) w.foldMs = clock finish(w) end
T.unfold = no
local radio, tv
function knoxHideDeviceText(o) radio = o end
function knoxHideTVText(o) tv = o end
local p = PLAYER
p.x, p.getX, p.getY = 3, x, zero
p.getPrimaryHandItem = function(self) return self.hand end
p.getSecondaryHandItem, p.getClothingItem_Back = none, none
local queue = {queue = {}}
ISTimedActionQueue = {
    getTimedActionQueue = function() return queue end,
    add = function(a) table.insert(queue.queue, a) return queue end,
    hasAction = function(a)
        for _, act in ipairs(queue.queue) do if act == a then return true end end
        return false
    end
}
ISRadioAction = {}
function ISRadioAction:new(mode, player, device, v)
    return {Type = "ISRadioAction", mode = mode, device = device, value = v, secondaryItem = v}
end
local function make(kind)
    local data = {isNoTransmit = no, getIsBatteryPowered = no, getIsPortable = no,
        getMediaType = zero, getIsTwoWay = no, getDevicePresets = none, getDeviceVolume = zero,
        getChannel = zero, canPlayerRemoteInteract = yes, getIsTurnedOn = yes,
        setIsTurnedOn = function(self, on) self.on = on end}
    return {kind = kind, data = data, getDeviceData = function(self) return self.data end,
        getSquare = yes, x = 1, getX = x, getY = zero, getObjectIndex = zero,
        setActivated = function(self, state) self.active = state end,
        getItemType = none, getVehicle = yes}
end
local function adjust(w)
    w.pendingVol, w.pendingVolMs = 0.6, clock
    if w.Type == "KnoxTVWindow" then w.pendingChan, w.pendingChanMs = 420, clock
    else w.pendingFreq, w.pendingFreqMs = 420, clock end
end
local r, v = make("IsoWaveSignal"), make("IsoTelevision")
local rw, vw = R.open(p, r), V.open(p, v)
check("opening the same set twice", R.open(p,r) == rw and V.open(p,v) == vw)
check("both windows stay active", rw:validate() and vw:validate() and radio == r and tv == v)
adjust(rw)
rw:flush()
check("regular delay", #queue.queue == 0)
rw:close()
check("manual radio close applies pending controls", #queue.queue == 2 and queue.queue[1].value == 0.6 and queue.queue[2].value == 420)
check("radio close keeps subtitles in TV", not radio and tv == v)
rw = R.open(p, r)
adjust(vw)
vw:close()
check("manual TV close applies pending controls", #queue.queue == 4 and queue.queue[3].device == v and queue.queue[4].value == 420)
check("TV close keeps tape on radio", radio == r and not tv)
vw = V.open(p, v)
adjust(rw)
adjust(vw)
p.x = 50
check("walked away", not rw:validate() and not vw:validate() and not R.instance and not V.instance)
check("both overlays released", not tv and not radio and not rw.inUIManager and not vw.inUIManager)
check("no walk back or tuning when out of reach", #queue.queue == 4)
p.x = 1
for _, K in ipairs({R, V}) do
    for _, reason in ipairs({"missing", "dead", "removed", "lost power data"}) do
        local d = make("IsoWaveSignal")
        local w = K.open(p, d)
        adjust(w)
        queue.queue = {}
        if reason == "missing" then d.getSquare = none
        elseif reason == "dead" then p.isDead = yes
        elseif reason == "removed" then d.getObjectIndex = function() return -1 end
        else d.data = nil end
        check(K.Type .. " " .. reason, not w:validate() and not K.instance and #queue.queue == 0)
        p.isDead = no
    end
end
local hand = make("Radio")
p.hand = hand
rw = R.open(p, hand)
check("held radio", rw:validate())
adjust(rw)
queue.queue, p.hand = {}, nil
check("put away", not rw:validate() and hand.active == false and hand.data.on == false and #queue.queue == 0)
local vehicle = make("VehiclePart")
rw = R.open(p, vehicle)
check("vehicle radio", rw:validate())
adjust(rw)
queue.queue, vehicle.getVehicle = {}, none
check("car gone", not rw:validate() and #queue.queue == 0)

-- A turn in each direction while the first action is walking or tuning.
for _, K in ipairs({R, V}) do
    local dev = K == R and r or v
    for _, mode in ipairs({"SetVolume", "SetChannel"}) do
        local w = K.open(p, dev)
        local function dial(value)
            if mode == "SetVolume" then w.pendingVol, w.pendingVolMs = value, 0
            elseif K == R then w.pendingFreq, w.pendingFreqMs = value, 0
            else w.pendingChan, w.pendingChanMs = value, 0 end
            if K == R then w:flush() else w:flushVolume() w:flushChannel() end
        end
        local value = mode == "SetVolume" and 0.6 or 420
        local previous = ISRadioAction:new(mode, p, dev, value)
        local other = ISRadioAction:new(mode, p, K == R and v or r, value)
        queue.queue = {{Type = "ISWalkToTimedAction"}, previous, other}
        dial(0)
        check(K.Type .. " undo queued " .. mode, #queue.queue == 2 and queue.queue[2] == other)
        queue.queue = {previous, other}
        dial(0)
        check(K.Type .. " undo active " .. mode, #queue.queue == 3 and queue.queue[1] == previous
            and queue.queue[2] == other and queue.queue[3].secondaryItem == 0)
        dial(value)
        check(K.Type .. " no duplicate " .. mode, #queue.queue == 2 and queue.queue[2] == other)
        w:close()
    end
end
queue.queue = {}
do
    local lo, hi, reads = 88100, 108000, 0
    r.data.getMinChannelRange = function() reads = reads + 1 return lo end
    r.data.getMaxChannelRange = function() return hi end
    r.data.isReceivingSignal = no
    local w = R.open(p, r)
    w:drawDial(-1, -1)
    local scale = w.R.scale
    reads = 0
    w:drawDial(-1, -1)
    check("dial reuses ticks and labels", scale == w.R.scale and reads == 1 and #scale == 25)
    lo, hi = 80000, 100000
    w:drawDial(-1, -1)
    check("dial range invalidates ticks", scale ~= w.R.scale and w.R.scale[1].label == "80")
    w:drawTape(-1, -1)
    local lines = w.R.emptyLines
    w:drawTape(-1, -1)
    check("empty tape reused", lines and lines == w.R.emptyLines)
    T.listEpoch = T.listEpoch + 1
    w:drawTape(-1, -1)
    check("tape rewraps on new fonts", lines ~= w.R.emptyLines)
    local batteries = {}
    local function uses(item) return item.charge end
    local function battery() return "Base.Battery" end
    for i = 1, 4001 do
        batteries[i] = {charge = (4002 - i) / 4001, getCurrentUsesFloat = uses, getFullType = battery,
            isHidden = no, getIsCraftingConsumed = no}
    end
    local items = {size = function() return #batteries end, get = function(_, i) return batteries[i + 1] end}
    local inventory = {getItems = function() return items end, isRemoveItemAllowed = yes, contains = yes}
    p.getInventory = function() return inventory end
    r.data.getHasBattery = no
    local sorted = w:slotCandidates("battery")
    check("ordered battery list", #sorted == 4001 and sorted[1] == batteries[1] and sorted[4001] == batteries[4001])
    check("held slot uses its last list", w:slotCandidates("battery") == sorted)
    local oldPending, oldEpoch = KnoxGrid.pending, KnoxGrid.pendingEpoch
    local first = batteries[1]
    KnoxGrid.pending, KnoxGrid.pendingEpoch = {[first] = true}, 7
    first.getContainer = p.getInventory
    batteries[2].isHidden, batteries[3].getIsCraftingConsumed = yes, yes
    local filtered = w:slotCandidates("battery")
    check("pending, hidden and consumed are excluded", #filtered == 3998 and filtered[1] == batteries[4])
    local picked
    w.slotInsert = function(_, key, it) picked = key == "battery" and it end
    local pick = w:ref("battery").pick
    pick(first)
    check("stale battery picker rejects queued", not picked)
    KnoxGrid.pending, KnoxGrid.pendingEpoch = oldPending, oldEpoch
    first.getContainer = function() return {contains=yes,isRemoveItemAllowed=yes,getContainingItem=none} end
    pick(first)
    check("stale battery picker rejects another owner", not picked)
    first.getContainer = p.getInventory
    pick(first)
    check("battery picker accepts the same item if still carried", picked == first)
    picked = nil
    local screen = V.open(p, v)
    screen.insert = function(_, it) picked = it end
    inventory.contains = no
    screen.slotRef.pick(first)
    check("stale tape picker rejects an item that left", not picked)
    inventory.contains = yes
    screen.slotRef.pick(first)
    check("tape picker still accepts a carried item", picked == first)
    screen:close()
    w:close()
end

local userInv = {}
p.getInventory = function() return userInv end
local bag = {contains = yes, isInCharacterInventory = yes}
local function alarmBag() return bag end
local alarm = {getWorldItem = none, getContainer = alarmBag, setAlarmSet = none, setHour = none, setMinute = none,
    syncAlarmClock = function(self) self.sent = (self.sent or 0) + 1 end}
local function openAlarm()
    local w = setmetatable(ISPanel:new(0,0,20,20), KnoxAlarmWindow)
    w.px, w.py, w.player, w.alarm = p.x, 0, p, alarm
    w.source = alarm:getContainer()
    KnoxAlarmWindow.instance = w
    return w
end
local aw = openAlarm()
check("alarm present", aw:validate())
aw:apply()
check("manual alarm close", alarm.sent == 1 and not KnoxAlarmWindow.instance)
aw = openAlarm()
alarm.getContainer = none
aw:apply()
check("alarm lost between frame and key up", alarm.sent == 1 and not KnoxAlarmWindow.instance)
local stove = setmetatable(ISPanel:new(0,0,20,20), KnoxStoveWindow)
KnoxStoveWindow.instance = stove
stove.oven, stove.character = {getSquare = none}, p
stove:prerender()
check("oven removed", not KnoxStoveWindow.instance)
do
    local count, z = 0, 0
    local oven = {getX = zero, getY = zero, getObjectIndex = zero, getContainer = yes, isBroken = no,
        getSquare = function() return {getZ = zero} end, sync = function() count = count + 1 end}
    local oldSleep, oldVehicle, oldSquare = p.isAsleep, p.getVehicle, p.getCurrentSquare
    p.isAsleep, p.getVehicle, p.getCurrentSquare = no, none, function() return {canReachTo = yes} end
    p.getZ, p.DistTo = function() return z end, zero
    local w = KnoxStoveWindow:new(p, oven, false)
    w.sliding = "time"
    w:onKeyRelease(Keyboard.KEY_ESCAPE)
    w:release()
    check("Esc finishes oven drag once", count == 1 and not w.sliding)
    w = KnoxStoveWindow:new(p, oven, true)
    w.sliding, z = "temp", 1
    w:close()
    check("no oven update from upstairs", count == 1)
    w = KnoxStoveWindow:new(p, oven, false)
    w.sliding, z, oven.getObjectIndex = "temp", 0, function() return -1 end
    w:close()
    check("no oven update after removal", count == 1)
    p.isAsleep, p.getVehicle, p.getCurrentSquare = oldSleep, oldVehicle, oldSquare
end

do
    -- Separate client and server objects. B42's native packet also reaches
    -- the sender and re-anchors the clock on every receiving client.
    local oldClient, oldServer, oldSafe, oldCell = isClient, isServer, SafeHouse, getCell
    local oldPlayer, oldSend, oldClock = getSpecificPlayer, sendClientCommand, clock
    local sent, updates, z, distance = {}, 0, 0, 1
    local live, world
    local here = {x = 0, getX = x, getY = zero, getZ = function() return z end, canReachTo = yes}
    local objects = {get = function() return world end, size = function() return 1 end}
    local sq = {x = 1, getX = x, getY = zero, getZ = zero, getObjects = function() return objects end}
    local chr = {isDead = no, isAsleep = no, getVehicle = none, getZ = here.getZ, getPlayerNum = zero, getOnlineID = zero,
        getCurrentSquare = function() return here end, DistTo = function() return distance end, playSound = none}
    local bag = {isPowered = yes, getItems = function() return {isEmpty = yes} end}
    local function stove(micro)
        return {kind = "IsoStove", t = 100, seconds = 300, elapsed = 0, on = false, i = 0,
            getX = function() return 1 end, getY = zero, getZ = zero, getSquare = function() return sq end,
            getObjectIndex = function(o) return o.i end, getSpriteName = function() return "oven" end,
            isMicrowave = function() return micro end, isBroken = no, getContainer = function() return bag end,
            getMaxTemperature = function(o) return o.t end, getTimer = function(o) return o.seconds end,
            isRunningFor = function(o) return o.elapsed end, Activated = function(o) return o.on end,
            setMaxTemperature = function(o,v) o.t = v end,
            setTimer = function(o,v) o.seconds, o.elapsed = v, 0 end,
            Toggle = function(o) o.on = not o.on o:sync() end,
            sync = function(o) updates = updates + 1 end,
            syncSpriteGridObjects = function(o,_,sync) o.grid = sync end}
    end
    getSpecificPlayer = function() return chr end
    getCell = function() return {getGridSquare = function(_,x,y,z) if x == 1 and y == 0 and z == 0 then return sq end end} end
    SafeHouse = {isSafehouseAllowInteract = yes}
    sendClientCommand = function(p, module, command, q)
        assert(p == chr and module == "Knox" and command == "stove")
        sent[#sent + 1] = q
    end
    local function server(q)
        isServer, isClient = yes, no
        KnoxStove.server(chr, q)
        isServer, isClient = no, yes
    end
    local function echo()
        live.on, live.t, live.seconds, live.elapsed = world.on, world.t, world.seconds, 0
    end
    local function fresh(micro)
        sent, updates, z, distance = {}, 0, 0, 1
        live, world = stove(micro), stove(micro)
        local w = KnoxStoveWindow:new(chr, live, micro)
        w:layout()
        return w
    end
    local w = fresh(false)
    w.sliding = "temp"
    w:apply(5, nil, false)
    check("SP slider applies immediately", live.t == 200 and updates == 0 and live.grid == false)
    w:onMouseUpOutside()
    check("SP release syncs once", updates == 1 and live.grid and #sent == 0)
    here.canReachTo = no
    w:apply(4, nil, true)
    w:toggle()
    check("SP cannot adjust or toggle through a wall", live.t == 200 and updates == 1 and #sent == 0)
    here.canReachTo = yes
    isClient = yes
    w = fresh(false)
    w.sliding = "temp"
    w:apply(4, nil, false)
    w:apply(5, nil, false)
    check("MP sliding is only a preview", live.t == 100 and not live.grid and w:tempIndex() == 5 and #sent == 0)
    w:onKeyRelease(Keyboard.KEY_ESCAPE)
    w:release()
    check("MP Esc commits once without changing the local object", #sent == 1 and live.t == 100 and not w.preview)
    world.seconds = 600
    server(sent[1])
    check("other user's timer retained", world.t == 200 and world.seconds == 600 and world.grid and updates == 1)
    server(sent[1])
    check("duplicated command cannot reapply", updates == 1)
    echo()
    check("initiator reads real sync", live.t == 200 and w:tempIndex() == 5 and not w.sent.temp)
    w = fresh(false)
    w.sliding = "time"
    w:apply(nil, 7, false)
    check("timer preview", w:minutes() == 10 and live.seconds == 300)
    w:close()
    w:release()
    world.t = 250
    server(sent[1])
    check("close without mouse up keeps remote temperature", #sent == 1 and world.t == 250 and world.seconds == 600)
    w = fresh(false)
    w.sliding = "temp"
    w:apply(5, nil, false)
    live.t = 150
    w:apply(6, nil, false)
    w:onMouseUpOutside()
    check("new temperature during drag wins", #sent == 0 and w:tempIndex() == 4 and live.t == 150)
    w.sliding = "time"
    w:apply(nil, 4, false)
    live.seconds = 60
    w:release()
    check("new timer during drag wins", #sent == 0 and w:minutes() == 1)
    w.sliding = "time"
    w:apply(nil, 4, false)
    live.on = true
    w:release()
    check("activation during drag wins", #sent == 0 and not w.preview)

    for _, why in ipairs({"floor", "away", "dead", "gone", "wall", "safehouse", "actor"}) do
        w = fresh(false)
        w.sliding = "temp"
        w:apply(5, nil, false)
        if why == "floor" then z = 1
        elseif why == "away" then distance = 4
        elseif why == "dead" then chr.isDead = yes
        elseif why == "gone" then live.i = -1
        elseif why == "wall" then here.canReachTo = no
        elseif why == "safehouse" then SafeHouse.isSafehouseAllowInteract = no
        else getSpecificPlayer = none end
        if why == "wall" or why == "safehouse" or why == "actor" then w:close() else w:prerender() end
        w:release()
        check("MP oven canceled on " .. why, #sent == 0 and not w.preview and live.t == 100 and not live.grid)
        chr.isDead, here.canReachTo, SafeHouse.isSafehouseAllowInteract = no, yes, yes
        getSpecificPlayer = function() return chr end
    end

    w = fresh(false)
    w.mx, w.my = 1, w.R.tempLabelY
    w:onMouseWheel(-1)
    w:onMouseWheel(-1)
    w:onMouseWheel(-1)
    check("three wheel steps before reply", #sent == 3 and w:tempIndex() == 6 and live.t == 100)
    server(sent[1])
    echo()
    check("intermediate native reply", w:tempIndex() == 6 and live.t == 150)
    server(sent[2])
    server(sent[3])
    echo()
    check("three steps confirmed", w:tempIndex() == 6 and live.t == 250 and not w.sent.temp)
    w:apply(7, nil, true)
    clock = clock + 1500
    check("no retry on missing reply", w:tempIndex() == 6 and #sent == 4)
    w:apply(7, nil, true)
    live.t = 50
    check("other player overrides pending value", w:tempIndex() == 2 and not w.sent.temp)
    w = fresh(false)
    w:toggle()
    w:toggle()
    server(sent[1])
    server(sent[2])
    check("double toggle before sync", #sent == 2 and updates == 2 and not world.on)
    bag.isPowered = no
    server(sent[1])
    check("no power", not world.on and updates == 2)
    bag.isPowered = yes

    w = fresh(false)
    live.on, world.on, world.seconds, world.elapsed = true, true, 600, 191
    w:apply(2, nil, true)
    server(sent[1])
    echo()
    check("server's running timer keeps 409 of 600 seconds", world.seconds == 409 and live.t == 50 and w:minutes() == 7)
    w:apply(3, nil, true)
    world.elapsed = world.seconds
    server(sent[2])
    check("no restart at expiry", updates == 1 and world.t == 50)
    world.elapsed, world.on = 0, false
    server(sent[2])
    check("no restart after power off", updates == 1 and not world.on)
    w = fresh(true)
    live.on, world.on = true, true
    w:apply(nil, 1, true)
    server(sent[1])
    check("microwave zero does not become a new minute", updates == 1 and not world.on and world.seconds == 0)

    local function running()
        local win = fresh(false)
        live.on, world.on, live.elapsed, world.elapsed = true, true, 60, 60
        return win
    end
    clock = 1798600811368
    w = running()
    w:apply(4, nil, true)
    w:apply(nil, 7, true)
    server(sent[1])
    check("temperature compensated before timer click", world.seconds == 240 and updates == 1)
    server(sent[2])
    echo()
    check("immediate timer click after temperature survives", world.seconds == 600 and live.t == 150 and updates == 2)
    server(sent[1])
    check("late temperature cannot revert a reply", updates == 2 and world.seconds == 600)
    w = running()
    w:apply(4, nil, true)
    w:apply(5, nil, true)
    w:apply(nil, 7, true)
    server(sent[1])
    world.elapsed = 3
    server(sent[2])
    check("second in-flight change also preserves remaining seconds", world.seconds == 237 and updates == 2)
    server(sent[3])
    check("chain of two automatic corrections", world.seconds == 600 and world.t == 200 and updates == 3)
    for _, foreign in ipairs({false, true}) do
        w = running()
        w:apply(4, nil, true)
        w:apply(nil, 7, false)
        server(sent[1])
        if foreign then world.seconds = 60 end
        echo()
        w.sliding = "time"
        w:release()
        if sent[2] then server(sent[2]) end
        check("server distinguishes a reply during a drag from an outside change: " .. tostring(foreign),
            world.seconds == (foreign and 60 or 600) and updates == (foreign and 1 or 2))
    end
    for _, why in ipairs({"player", "window", "timer", "late"}) do
        w = running()
        w:apply(4, nil, true)
        w:apply(nil, 7, true)
        server(sent[1])
        if why == "player" then chr.getOnlineID = function() return 1 end
        elseif why == "window" then sent[2].prev = nil
        elseif why == "timer" then world.seconds = 60
        else clock = clock + 1500 end
        server(sent[2])
        check("server rejects stale automatic correction: " .. why,
            updates == 1 and world.seconds == (why == "timer" and 60 or 240))
        chr.getOnlineID = zero
    end
    w = running()
    w:apply(nil, 6, true)
    server(sent[1])
    check("selecting original five minutes starts a fresh five", world.seconds == 300 and world.elapsed == 0 and updates == 1)
    world.elapsed = 5
    server(sent[1])
    check("duplicate timer cannot restart those minutes", world.elapsed == 5 and updates == 1)
    w = fresh(true)
    live.seconds, world.seconds, live.t, world.t = -1, -1, 0, 0
    world.Toggle = function(o) o.on, o.t, o.seconds = true, 100, 60 o:sync() end
    w:toggle()
    w:apply(3, nil, true)
    w:apply(nil, 3, true)
    server(sent[1])
    server(sent[2])
    server(sent[3])
    check("quick first-use microwave settings override automatic defaults",
        world.on and world.t == 90 and world.seconds == 120 and updates == 3)

    -- ClientCommand can deliver two or more quick operations out of order.
    for _, order in ipairs({{1,2,3}, {1,3,2}, {2,1,3}, {2,3,1}, {3,1,2}, {3,2,1}}) do
        w = running()
        w:apply(4, nil, true)
        w:apply(nil, 7, true)
        w:apply(5, nil, true)
        for _, i in ipairs(order) do server(sent[i]) server(sent[i]) end
        check("mixed dials with duplicate packets " .. table.concat(order),
            world.t == 200 and world.seconds == 600 and updates == 3)
        clock = clock + 8000
        w = fresh(false)
        w:apply(4, nil, true)
        w:close()
        clock = clock + 500
        w = KnoxStoveWindow:new(chr, live, false)
        w:layout()
        w:toggle()
        w:toggle()
        check("separate window stamps " .. table.concat(order), #sent == 3
            and sent[1].first < sent[2].first and sent[2].first == sent[3].first)
        for _, i in ipairs(order) do server(sent[i]) server(sent[i]) end
        check("old panel cannot strand an oven ON " .. table.concat(order),
            not world.on and updates == (order[1] == 1 and 3 or 2))
    end
    do
        -- Nearby appliances share the same player, but not a command chain.
        local recent, log, net = {}, {}, KnoxNet
        KnoxNet = {receivers = {[chr] = {id = 4}}}
        local function apply(_, q) log[#log + 1] = q.n end
        local function hold(_, q) return {x = q.x} end
        local function send(x, n, first, prev)
            KnoxCommandOrder.receive(recent, chr, {x=x, y=0, z=0, index=2, first=first or n, n=n, prev=prev},
                1500, hold, apply)
        end
        send(1, 200, 190, 190)
        send(2, 210)
        send(1, 190)
        check("separate controls for nearby appliances", table.concat(log, ",") == "210,190,200")
        send(1, 180)
        send(1, 170)
        send(1, 160)
        check("no old window rollback", #log == 3)
        KnoxNet.receivers[chr].id = 5
        send(1, 1)
        check("reconnected user in same slot may restart at one", log[4] == 1)
        KnoxNet = net
    end
    w = fresh(false)
    w:toggle()
    w:toggle()
    server(sent[2])
    check("second toggle waits for the first", updates == 0 and not world.on)
    server(sent[1])
    check("reversed power pair", updates == 2 and not world.on)
    for _, ms in ipairs({1499, 1500, 1800, 2700, 3000, 3200, 9000}) do
        clock = clock + 10000
        w = fresh(false)
        w:toggle()
        w:toggle()
        server(sent[2])
        clock = clock + ms
        server(sent[1])
        check("late oven ON cannot outlive known OFF " .. ms, not world.on)
        local before = updates
        clock = clock + 9000
        server(sent[1])
        check("old duplicate does not turn it on again " .. ms, not world.on and updates == before)
    end
    w = fresh(false)
    w:toggle()
    w:apply(4, nil, true)
    w:toggle()
    server(sent[3])
    server(sent[2])
    clock = clock + 9000
    server(sent[1])
    check("expired dial does not strand a later OFF", not world.on and world.t == 100)
    for _, clicks in ipairs({30,31,32,33,34,35,36,65,66,67,100}) do
        for _, reverse in ipairs({false,true}) do
            clock = clock + 10000
            local w = running()
            w.getMouseX = function(self) return self.R.temp[1]+4 end
            w.getMouseY = function(self) return self.R.tempLabelY+2 end
            local dir = -1
            for i = 1, clicks do
                clock = clock + 40
                if w:tempIndex() == 7 then dir = 1 elseif w:tempIndex() == 1 then dir = -1 end
                w:onMouseWheel(dir)
            end
            w:toggle()
            check("scroll then stop", #sent == clicks + 1 and not sent[#sent].value and sent[#sent].field == "power")
            for i = 2, #sent do server(sent[reverse and (#sent + 2 - i) or i]) end
            server(sent[1])
            check("long scroll cannot displace OFF " .. clicks .. "/" .. tostring(reverse), not world.on)
            check("last temperature survives wheel burst " .. clicks .. "/" .. tostring(reverse),
                world.t == sent[clicks].value)
        end
    end
    do
        -- Author, 2026-12-30. On two clients a late first packet and
        -- 33 notches left 200 degrees instead of 50 after switching off.
        local order, cases = {1,2,3,4,5,6}, 0
        local function sequence(k)
            if k <= #order then
                for j = k, #order do
                    order[k], order[j] = order[j], order[k]
                    sequence(k+1)
                    order[k], order[j] = order[j], order[k]
                end
                return
            end
            local w = running()
            w.mx, w.my = 1, w.R.tempLabelY
            for j = 1, 3 do w:onMouseWheel(-1) end
            w.my = w.R.timeLabelY
            for j = 1, 2 do w:onMouseWheel(-1) end
            w:toggle()
            for _, j in ipairs(order) do server(sent[j]) server(sent[j]) end
            check("both wheels and OFF " .. table.concat(order), world.t == 250
                and world.seconds == 600 and not world.on)
            cases = cases + 1
        end
        sequence(1)
        check("all wheel orders", cases == 720)
        w = running()
        w.mx, w.my = 1, w.R.tempLabelY
        for i = 1, 3 do w:onMouseWheel(-1) end
        server(sent[1])
        world.t = 50
        server(sent[3])
        server(sent[2])
        check("fast wheel cannot override another player's dial", world.t == 50)
        -- Crossing the original timer after several notches is also
        -- a fresh countdown, even when the previous stop was different.
        for _, sec in ipairs({60,120,180,240}) do
            w = running()
            live.elapsed, world.elapsed = sec, sec
            w.mx, w.my = 1, w.R.timeLabelY
            for i = 1, sec/60 + 1 do w:onMouseWheel(-1) end
            check("sweep crosses old timer locally " .. sec, w:minutes() == 10)
            for i = #sent, 1, -1 do server(sent[i]) end
            check("sweep crosses old timer on server " .. sec, world.seconds == 600 and world.elapsed == 0)
        end
    end
    w = fresh(false)
    w:apply(4, nil, true)
    w:apply(5, nil, true)
    server(sent[2])
    here.canReachTo = no
    server(sent[1])
    check("held commands recheck access", world.t == 100 and updates == 0)
    here.canReachTo = yes
    w = fresh(false)
    w:apply(4, nil, true)
    w:apply(nil, 7, true)
    server(sent[2])
    world.seconds = 60
    server(sent[1])
    check("held change cannot overwrite guest's timer", world.t == 150 and world.seconds == 60 and updates == 1)
    w = fresh(false)
    w:apply(4, nil, true)
    w:apply(nil, 7, true)
    server(sent[2])
    clock = clock + 1500
    server(sent[1])
    check("held command expires", world.t == 150 and world.seconds == 300 and updates == 1)
    echo()
    w:apply(nil, 8, true)
    server(sent[3])
    check("a fresh click is independent after timeout", world.seconds == 900 and updates == 2)

    w = fresh(false)
    w:apply(5, nil, true)
    local q = sent[1]
    -- Use a fresh sender so duplicate suppression does not mask bad input.
    local sender = 10
    chr.getOnlineID = function() sender = sender + 1 return sender end
    local function invalid(k,v)
        local old = q[k]
        q[k] = v
        server(q)
        q[k] = old
        check("server refuses forged oven " .. k, updates == 0)
    end
    invalid("x", 4)
    invalid("n", -1)
    invalid("n", 0.1)
    invalid("n", "1")
    invalid("prev", q.n)
    invalid("prev", -1)
    invalid("z", 1)
    invalid("index", 1)
    invalid("index", 0.1)
    invalid("before", 250)
    invalid("value", 999)
    invalid("value", "200")
    invalid("sprite", "not oven")
    invalid("micro", true)
    invalid("on", true)
    invalid("field", "other")
    chr.isDead = yes
    server(q)
    chr.isDead, chr.isAsleep = no, yes
    server(q)
    chr.isAsleep, chr.getVehicle = no, yes
    server(q)
    chr.getVehicle, world.kind = none, "IsoObject"
    server(q)
    world.kind, world.isBroken = "IsoStove", yes
    server(q)
    world.isBroken, here.canReachTo = no, no
    server(q)
    here.canReachTo, SafeHouse.isSafehouseAllowInteract = yes, no
    server(q)
    SafeHouse.isSafehouseAllowInteract, world.t = yes, 150
    server(q)
    check("server rejects invalid actor, target, wall, safehouse and stale field", updates == 0 and world.t == 150)
    chr.getOnlineID = zero
    w = fresh(false)
    w:apply(nil, 7, true)
    world.seconds = 60
    server(sent[1])
    check("server timer wins if changed in flight", updates == 0 and world.seconds == 60)
    for _, kind in ipairs({"stove", "microwave"}) do
        for i, t in ipairs(T.OVEN_TEMPERATURES[kind]) do
            w = fresh(kind == "microwave")
            live.t, world.t = 0.5, 0.5
            w:apply(i, nil, true)
            server(sent[1])
            check(kind .. " temperature " .. t, world.t == t and updates == 1)
        end
        for i, t in ipairs(T.OVEN_TIMERS[kind]) do
            w = fresh(kind == "microwave")
            live.seconds, world.seconds = -1, -1
            w:apply(nil, i, true)
            server(sent[1])
            check(kind .. " timer " .. t, world.seconds == t * 60 and updates == 1)
        end
    end
    isClient, isServer, SafeHouse, getCell = oldClient, oldServer, oldSafe, oldCell
    getSpecificPlayer, sendClientCommand, clock = oldPlayer, oldSend, oldClock
end

do
    local old, state, sent = clock, {}, 0
    local actor = {getOnlineID=zero}
    local function copy() return {} end
    local function apply() sent = sent + 1 end
    local function receive(first, n, prev)
        KnoxCommandOrder.receive(state, actor, {first=first, n=n, prev=prev}, 100, copy, apply)
    end
    for i = 2, 60 do receive(1, i, i - 1) end
    check("bounded queue even without predecessor", sent == 0 and state[0][1].count == 32)
    receive(1, 1)
    check("bounded drain, once", sent == 33 and state[0][1].count == 0)
    receive(100, 101, 100)
    receive(10, 10)
    check("lower stamp in same connection leaves the new queue intact", sent == 33 and state[0][1].count == 1)
    receive(100, 100)
    check("both controls of the newest window applied", sent == 35 and state[0][1].count == 0)
    clock = old + 300
    receive(1, 1)
    check("time alone does not reset the same connection", sent == 35)
    local oldNet = KnoxNet
    KnoxNet = {receivers = {[actor] = {id=90}}}
    receive(110, 110)
    KnoxNet.receivers[actor].id = 91
    receive(1, 1)
    check("returning player can restart the sequence", sent == 37)
    KnoxNet = oldNet
    clock = old
end

do
    alarm.getContainer = alarmBag
    alarm.kind, alarm.getHour, alarm.getMinute, alarm.isAlarmSet = "AlarmClock", zero, zero, no
    local w = KnoxAlarmWindow:new(p, alarm)
    w:createChildren()
    local rects = w:rects()
    w:prerender()
    check("alarm glyphs and hit boxes", w:rects() == rects and table.concat(w.L.glyphs) == "0000")
    w:onMouseDown(rects.hDown[1], rects.hDown[2] - 3)
    w:onMouseDown(rects.mDown[1], rects.mDown[2] - 3)
    w:prerender()
    check("alarm wrap refreshes glyphs", table.concat(w.L.glyphs) == "2350")
    w:createChildren()
    w:prerender()
    check("alarm relayout", w:rects() ~= rects and table.concat(w.L.glyphs) == "2350")
    alarm.getContainer = none
end

-- Server-validated timed action, including races on the same watch.
do
    local oldClient, oldSafe, oldKind = isClient, SafeHouse, p.kind
    local prevZ, prevSquare, prevVehicle = p.getZ, p.getCurrentSquare, p.getVehicle
    local oldQueue = queue.queue
    queue.queue = {}
    isClient, SafeHouse, p.kind = yes, {isSafehouseAllowLoot=yes}, "IsoPlayer"
    local sq = {getX=zero, getY=zero, getZ=zero, canReachTo=yes}
    p.getZ, p.getCurrentSquare, p.getVehicle, p.isAsleep = zero, function() return sq end, none, no
    userInv.kind, userInv.getContainingItem, userInv.isRemoveItemAllowed = "ItemContainer", none, yes
    local holder = {kind="InventoryContainer", getInventory=alarmBag, getID=function() return -71 end,
        getContainer=function() return userInv end, getWorldItem=none}
    userInv.getItemWithID = function(_,id) if id == -71 then return holder end end
    bag.kind, bag.getVehiclePart, bag.getContainingItem = "ItemContainer", none, function() return holder end
    bag.isRemoveItemAllowed = yes
    bag.getItemWithID = function(_,id) if id == -2147483648 then return alarm end end
    alarm.getID, alarm.getContainer, alarm.getIsCraftingConsumed = function() return -2147483648 end, alarmBag, no
    alarm.getFullType = function() return "Base.AlarmClock2" end
    local w = KnoxAlarmWindow:new(p, alarm)
    w:apply()
    check("unchanged MP clock is silent on the wire", #queue.queue == 0 and alarm.sent == 1)
    w = KnoxAlarmWindow:new(p, alarm)
    w.hour, w.minute, w.on = 9, 40, true
    w:apply()
    local a = queue.queue[1]
    check("clock in a carried bag: server action, no client write", a and a.root == userInv
        and a.request.path[1] == -71 and a.request.id == -2147483648 and a.request.hour == 9
        and a.request.minute == 40 and a.request.on and alarm.sent == 1)
    w = KnoxAlarmWindow:new(p, alarm)
    alarm.getHour = function() return 7 end
    w.hour = 22
    w:apply()
    check("stale clock edit blocked on submission", #queue.queue == 1)
    alarm.getHour = zero
    local function valid()
        local act = KnoxAlarm.capture(p, alarm)
        if not act then return false end
        act.request.hour, act.request.minute, act.request.on = 7, 10, true
        return act:isValid()
    end
    local world = {getItem=function() return holder end, getSquare=function() return sq end, getWorldObjectIndex=zero}
    holder.getWorldItem = function() return world end
    check("clock in ground bag", valid())
    SafeHouse.isSafehouseAllowLoot = no
    check("clock in private ground bag", not valid())
    SafeHouse.isSafehouseAllowLoot = yes
    bag.getContainingItem = none
    local body = {kind="IsoDeadBody", getStaticMovingObjectIndex=zero, getSquare=function() return sq end,
        getContainer=alarmBag, isAnimal=no}
    bag.getParent = function() return body end
    check("clock on accessible corpse", valid())
    body.getStaticMovingObjectIndex = function() return -1 end
    check("corpse removed before action", not valid())
    local car = {canAccessContainer=yes}
    local part = {getVehicle=function() return car end, getIndex=zero, getItemContainer=alarmBag}
    bag.getVehiclePart, p.getVehicle = function() return part end, part.getVehicle
    check("clock in own vehicle", valid())
    car.canAccessContainer = no
    check("vehicle denies access", not valid())
    p.getVehicle = none
    alarm.getWorldItem, alarm.getContainer = holder.getWorldItem, none
    world.getItem = function() return alarm end
    w = KnoxAlarmWindow:new(p, alarm)
    w:apply()
    check("loose clock still uses normal B42 sync", alarm.sent == 2)
    w = KnoxAlarmWindow:new(p, alarm)
    p.getZ = function() return 1 end
    w:apply()
    check("loose clock on another floor", alarm.sent == 2)
    p.getZ = zero
    w = KnoxAlarmWindow:new(p, alarm)
    world.getWorldObjectIndex = function() return -1 end
    w:apply()
    check("loose clock removed before submit", alarm.sent == 2)
    alarm.getWorldItem = none
    p.getZ, p.getCurrentSquare, p.getVehicle = prevZ, prevSquare, prevVehicle
    isClient, SafeHouse, p.kind, queue.queue = oldClient, oldSafe, oldKind, oldQueue
end

-- A disappeared alarm must not be sent to a transfer with a nil source.
local requested
ISInventoryTransferUtil = {newInventoryTransferAction = function(player, a, source, dest)
    requested = {player, a, source, dest}
    return {setOnComplete = function(self, nextFn) self.callback = nextFn end}
end}
local P = ISInventoryPaneContextMenu
Knox = {forPlayer = yes}
T.on = yes
P.onSetAlarm(alarm, 0)
check("alarm lost before action callback", not requested and not KnoxAlarmWindow.instance and not P.vanilla)
alarm.getContainer = alarmBag
local opened
KnoxAlarmWindow.open = function(player, clock) opened = player == p and clock == alarm end
P.onSetAlarm(alarm, 0)
check("alarm opens in its bag without transfer", opened and not requested and alarm:getContainer() == bag)
T.on = no
P.onSetAlarm(alarm, 0)
check("disabled device module", P.vanilla)

local F = KnoxFluidWindow
do
    -- Release can race with a pick-up, despawn or queued transfer.
    local drag, item, rect = KnoxDrag, {}, {0, 0, 10, 10}
    local function slotRect() return rect end
    for _, K in ipairs({R, V, F}) do
        local used, checked, cancelled
        local function accept() used = true end
        local w = {player=p, R={slots={battery={r=rect}}, slot=rect}, left={}, right={},
            hasDeck=yes, slotRect=slotRect, slotInsert=accept, insert=accept, setSide=accept}
        KnoxDrag = {isActive=yes, entity={item=item}, cancel=function() cancelled = true end,
            canEquip=function(actor) checked = actor == p return false end}
        K.onMouseUp(w, 1, 1)
        check(K.Type .. " rejects stale drop", checked and cancelled and not used)
        cancelled, KnoxDrag.canEquip = false, yes
        K.onMouseUp(w, 1, 1)
        check(K.Type .. " still accepts an available drop", cancelled and used)
    end
    KnoxDrag = drag
end
local copied, disposed, transfers = 0, 0, 0
userInv.contains, userInv.isRemoveItemAllowed = yes, yes
local function wrap(volume)
    local color = {getRedFloat = zero, getGreenFloat = zero, getBlueFloat = zero}
    local container = {volume = volume, getAmount = function(self) return self.volume end, color = color,
        getColor = function() return color end, canPlayerEmpty = yes, getPrimaryFluid = function() return "Water" end,
        getCapacity = function() return 10 end, isEmpty = no,
        copy = function()
            copied = copied + 1
            return {copyFluidsFrom = function(self, other) self.volume = other.volume end, getColor = none}
        end}
    local owner = {kind = "InventoryItem", getFluidContainer = function() return container end,
        getContainer = p.getInventory, getOutermostContainer = p.getInventory, isHidden = no, getIsCraftingConsumed = no}
    local function copy()
        return {getFluidContainer = owner.getFluidContainer, isItem = yes, isResource = no, valid = true,
            getOwner = function() return owner end, getFluidObject = function() return container end, sync = none, copy = copy}
    end
    return copy()
end
FluidContainer = {
    CanTransfer = yes, GetTransferReason = none,
    Transfer = function(from, to, amount, preview)
        transfers = transfers + 1
        to.volume = to.volume + amount
        if not preview then from.volume = from.volume - amount end
    end,
    DisposeContainer = function() disposed = disposed + 1 end
}
ISFluidUtil = {validateContainer = function(o) return o.valid end, isoMaxPanelDist = 2}
FluidUtil = {roundTransfer = function(n) return n end}
local from, to = wrap(6), wrap(2)
local f = F:new(p, from, true)
f:initialise()
f:instantiate()
F.instance = f
f.right.wrap = to

check("first estimate", f:validate() and f.amount == 6 and f.canPour and f.right.copy.volume == 8)
local r1 = f:rects()
local leftSlot = f:slotRect(f.left)
for i = 1, 200 do f:validate() end
check("reuse copy without draining the source", copied == 1 and transfers == 1 and from:getFluidContainer().volume == 6 and to:getFluidContainer().volume == 2)
check("stable layout", f:rects() == r1 and f:slotRect(f.left) == leftSlot)
T.listEpoch = T.listEpoch + 1
check("font reset", f:rects() ~= r1)
f.frac = 0.5
check("slider", f:validate() and f.amount == 3 and f.right.copy.volume == 5 and transfers == 2)
from:getFluidContainer().getPrimaryFluid = function() return "Juice" end
check("fluid replaced at the same level", f:validate() and transfers == 3)
to:getFluidContainer().color.getRedFloat = function() return 0.4 end
check("mix changed at the same level", f:validate() and transfers == 4)
check("unchanged mix retained", f:validate() and transfers == 4)
to:getFluidContainer().volume = 8
check("target level changed", f:validate() and f.amount == 1 and f.right.copy.volume == 9)
f:swap()
check("swapped", f:validate() and f.amount == 4 and f.right.copy.volume == 10 and copied == 2 and f:slotRect(f.left) == leftSlot)
to.valid = false
queue.queue = {}
f:pour()
check("vessel left before pour", #queue.queue == 0 and not f.left.wrap and not f.canPour and disposed == 1)
from.valid = false
check("home lost", not f:validate() and not F.instance and disposed == 2)
f:close()
check("close twice disposes each copy once", disposed == 2)
local barrel = wrap(2)
barrel.isItem, barrel.isResource, barrel.getOwner = no, no, none
f = F:new(p, barrel, true)
F.instance = f
check("sink removed", not f:validate() and not F.instance)
do
    local info = KnoxFluidInfo:new(p, wrap(1))
    info:initialise()
    info:instantiate()
    local rects = info:rects()
    check("info stable layout", info:validate() and info:rects() == rects)
    T.listEpoch = T.listEpoch + 1
    check("info layout refreshed", info:rects() ~= rects)
    local foreign = info.wrap:getOwner()
    foreign.getOutermostContainer, foreign.getContainer = function() return {} end, none
    check("another player now holds the bottle", not info:validate())
    local chooser = F:new(p, wrap(2), true)
    chooser:refOf(chooser.right).pick(foreign)
    check("stale picker refuses another player's bottle", not chooser.right.wrap)
    local item = wrap(1)
    chooser.right.wrap = item
    item:getOwner().getFluidContainer = none
    check("container was replaced", chooser:validate() and not chooser.right.wrap)
    local world = wrap(2)
    local sq = {getX = function() return p.x end, getY = zero, getZ = zero}
    local owner = {kind = "IsoObject", getSquare = function() return sq end}
    world.getOwner, world.isResource, world.isItem = function() return owner end, yes, no
    local resource = {getFluidContainer = world.getFluidContainer}
    world.getFluidResource = function() return resource end
    SafeHouse = {isSafehouseAllowInteract = yes}
    check("fluid resource within reach", F.available(p, world))
    resource.getFluidContainer = none
    check("fluid resource replaced", not F.available(p, world))
    resource.getFluidContainer = world.getFluidContainer
    SafeHouse.isSafehouseAllowInteract = no
    check("private fluid resource", not F.available(p, world))
    SafeHouse.isSafehouseAllowInteract = yes
    sq.getZ = function() return 1 end
    check("sink on another floor", not F.available(p, world))
end
-- A local actor may still be alive when the slot goes away or changes
-- input mode. Mouse controls must not reach it (author's audit, 2026-12-30).
do
    local getP, pad, mp, old = getSpecificPlayer, JoypadState, isClient, queue.queue
    local who, other = p, setmetatable({}, {__index = p})
    getSpecificPlayer = function() return who end
    local r2, v2 = make("IsoWaveSignal"), make("IsoTelevision")
    local a = {getContainer = function() return userInv end, getWorldItem = none,
        setAlarmSet=none, setHour=none, setMinute=none, syncAlarmClock=function(self) self.sent=true end}
    local oven = {getObjectIndex=zero, getX=zero, getY=zero, getSquare=function() return {getZ=zero} end}
    for _, client in ipairs({no, yes}) do
        isClient = client
        for _, why in ipairs({"missing", "new actor", "pad"}) do
            local tag = (client() and "MP " or "SP ") .. why .. ": "
            who, JoypadState, queue.queue = p, {players={[2]={}}}, {}
            local rw, vw = R.open(p,r2), V.open(p,v2)
            adjust(rw)
            adjust(vw)
            local fw, info = F:new(p, wrap(1), true), KnoxFluidInfo:new(p, wrap(1))
            F.instance, KnoxFluidInfo.instance = fw, info
            local sw, aw = KnoxStoveWindow:new(p, oven, false), openAlarm()
            KnoxStoveWindow.instance = sw
            aw.alarm, aw.source, a.sent = a, userInv, nil
            check(tag .. "pad two leaves P1 alone", rw:validate() and vw:validate()
                and aw:validate() and info:validate() and fw:validate())
            if why == "missing" then who = nil
            elseif why == "new actor" then who = other
            else JoypadState.players[1] = {} end
            aw:apply()
            check(tag .. "no old alarm action", not a.sent and not KnoxAlarmWindow.instance)
            check(tag .. "no old controls", not rw:act("SetVolume",0.7) and not vw:act("SetVolume",0.7))
            check(tag .. "radio closed", not rw:validate() and not R.instance and not radio)
            check(tag .. "TV closed", not vw:validate() and not V.instance and not tv)
            rw:close()
            vw:close()
            check(tag .. "no pending changes", #queue.queue == 0)
            check(tag .. "fluid windows closed", not info:validate() and not fw:validate()
                and not KnoxFluidInfo.instance and not F.instance)
            check(tag .. "stove closed", pcall(sw.prerender, sw) and not KnoxStoveWindow.instance)
        end
        who, JoypadState = p, nil
        local rw, vw = R.open(p,r2), V.open(p,v2)
        who = other
        check("radio new owner", R.open(other,r2) ~= rw and R.instance.player == other)
        check("TV new owner", V.open(other,v2) ~= vw and V.instance.player == other)
        R.instance:close()
        V.instance:close()
    end
    getSpecificPlayer, JoypadState, isClient, queue.queue = getP, pad, mp, old
end

-- Exact volumes used by the author bench (2026-12-14).
local bottle, pot = wrap(0.8), wrap(0)
local pour = F:new(p, bottle, true)
pour.right.wrap = pot
pour.frac = 0.25
check("bench quarter", pour:validate() and pour.amount == 0.2 and pour.right.copy.volume == 0.2)
pour.frac = 0.5
check("bench half", pour:validate() and pour.amount == 0.4 and pour.right.copy.volume == 0.4)
check("preview leaves 800 ml and empty pot", bottle:getFluidContainer().volume == 0.8 and pot:getFluidContainer().volume == 0)
pour:close()

-- B42's actual timed pour. Moving an enclosing bag, replacing a component
-- or refilling the source between queuing and start must cancel the pour.
do
    local function fill(c, item)
        local items = {size = function() return 1 end, get = function() return item end}
        c.getItems, c.contains = function() return items end, function(_, it) return it == item end
        item.getContainer = function() return c end
    end
    local function inside(c)
        local holder = {kind = "InventoryContainer", isHidden = no, getIsCraftingConsumed = no, getFluidContainer = none}
        local inner = {getContainingItem = function() return holder end, isRemoveItemAllowed = yes}
        holder.getInventory = function() return inner end
        fill(c, holder)
        return inner, holder
    end
    local inner, top = inside(userInv)
    for i = 1, 4 do inner = inside(inner) end
    local target = pot:getOwner()
    fill(inner, target)
    local source = bottle:getOwner()
    local previous = userInv.contains
    userInv.contains = function(c, it) return it == source or previous(c, it) end
    local panel = F:new(p, bottle, true)
    local spare = panel:candidates(panel.right)
    check("fifth bag offered", #spare == 1 and spare[1] == target)
    KnoxGrid.pending, KnoxGrid.pendingEpoch = {[top] = true}, 11
    check("queued bag disappears from choices", #panel:candidates(panel.right) == 0 and not panel:accepts(panel.right, target))
    KnoxGrid.pending, KnoxGrid.pendingEpoch = {}, 12
    top.isHidden = yes
    check("no peeking inside a hidden bag", #panel:candidates(panel.right) == 0)
    top.isHidden = no
    panel.right.wrap, panel.frac = pot, 0.25
    ISFluidUtil.getTransferActionTimePerLiter, ISFluidUtil.getMinTransferActionTime = function() return 100 end, zero
    p.isTimedActionInstant = no
    function ISFluidTransferAction:isStarted() return self.started == true end
    local function submit()
        queue.queue = {}
        panel:pour()
        panel:pour()
        return queue.queue[1]
    end
    local a = submit()
    local sf, tf = bottle:getFluidContainer(), pot:getFluidContainer()
    check("one stock action, exact fluids", #queue.queue == 1 and panel.locked and a:isValid() and a.amount == 0.2
        and a.sourceFluidObject == sf and a.targetFluidObject == tf)
    sf.volume = 1.2
    check("refill before start", not a:isValid())
    sf.volume, tf.volume = 0.8, 0.1
    check("target level changed before start", not a:isValid())
    tf.volume = 0
    tf.getPrimaryFluid = function() return "Juice" end
    check("target type changed", not a:isValid())
    tf.getPrimaryFluid = sf.getPrimaryFluid
    userInv.contains = function(_, it) return it == source end
    check("holder detached despite stale pointers", not a:isValid())
    userInv.contains = yes
    KnoxGrid.pending[top] = true
    check("detached or queued holder", not a:isValid())
    KnoxGrid.pending[top] = nil
    target.getFluidContainer = none
    check("component detached before pour", not a:isValid())
    target.getFluidContainer = pot.getFluidContainer
    queue.queue = {}
    check("cancellation unlocks UI", panel:validate() and not panel.locked and sf.volume == 0.8 and tf.volume == 0)
    a = submit()
    a.started, sf.volume, tf.volume = true, 0.7, 0.1
    check("first half already poured by stock update", a:isValid())
    a:complete()
    check("stock quarter finishes exactly once", math.abs(sf.volume - 0.6) < 0.00001 and math.abs(tf.volume - 0.2) < 0.00001)
    panel:close()
end
local function summary()
    print("devices: " .. pass .. " pass, " .. fail .. " fail")
    if fail > 0 then error("device regressions") end
end
summary()
