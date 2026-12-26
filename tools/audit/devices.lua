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
    add = function(a) table.insert(queue.queue, a) end
}
ISRadioAction = {}
function ISRadioAction:new(mode, player, device, v)
    return {Type = "ISRadioAction", mode = mode, device = device, value = v}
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
local copied, disposed, transfers = 0, 0, 0
local function wrap(volume)
    local container = {volume = volume, getAmount = function(self) return self.volume end,
        getCapacity = function() return 10 end, isEmpty = no,
        copy = function()
            copied = copied + 1
            return {copyFluidsFrom = function(self, other) self.volume = other.volume end}
        end}
    return {getFluidContainer = function() return container end, isItem = yes, valid = true}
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
ISFluidUtil = {validateContainer = function(o) return o.valid end}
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
local function summary()
    print("devices: " .. pass .. " pass, " .. fail .. " fail")
    if fail > 0 then error("device regressions") end
end
summary()
