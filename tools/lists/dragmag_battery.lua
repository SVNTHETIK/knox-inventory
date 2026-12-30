-- B42's actual timed-action queue, battery action, craft constructor and
-- deferred action. Model the engine's object replacement on arrival.
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name) end
end
local function no() return false end
local function yes() return true end
local function nothing() end
local mp, now, nextId = true, 10, 0
local current, inv
local function list(items)
    local l = items or {}
    function l:size() return #self end
    function l:isEmpty() return #self == 0 end
    function l:get(i) return self[i + 1] end
    function l:add(x) self[#self + 1] = x end
    function l:set(i, x) self[i + 1] = x end
    return l
end
ArrayList = {new = list}
function instanceof(o, kind) return type(o) == "table" and o.kind == kind end
function getSpecificPlayer() return current end
function getTimestampMs() return now end
KnoxNet = {mp = function() return mp end}
KnoxActions = {isReachable = yes, allViews = function() return {} end, isLocked = function(e) return e.locked end}
KnoxNestedTransfer = {accessible = function(_, c) return c.access end,
    reachable = function(_, sq) return sq.near end, onGround = function(p, it) return it.world end}
KnoxGrid.pending = {}
KnoxGrid.pendingOf = function(it) return KnoxGrid.pending[it] end
KnoxSearch = {unseen = function(it) return it.unseen end}
ItemTag = {FLASHLIGHT = 1, USES_BATTERY = 2}
KnoxSelect = {}
KnoxSlotPicker = {isOpenFor = yes, wantBattery = function(ref, title, b) KnoxSlotPicker.last = b end}
local function container(bag)
    local c = {items = list(), isRemoveItemAllowed = yes, isItemAllowed = yes, setDrawDirty = nothing}
    function c:getItems() return self.items end
    function c:getType() return self.category or "bag" end
    function c:hasRoomFor() return not self.full end
    function c:getContainingItem() return bag end
    function c:getItemWithID(id) for _, it in ipairs(self.items) do if it.id == id then return it end end end
    function c:getFirstType(ft) for _, it in ipairs(self.items) do if it.ft == ft then return it end end end
    c.getItemById = c.getItemWithID
    function c:contains(it) return self:getItemWithID(it.id) == it end
    function c:AddItem(it) self.items:add(it) it.c = self return it end
    function c:DoRemoveItem(it)
        for i, o in ipairs(self.items) do if o == it then table.remove(self.items, i) it.c = nil return end end
    end
    function c:getAllTypeRecurse(ft)
        local found = list()
        for _, it in ipairs(self.items) do
            if it.ft == ft then found:add(it) end
            if it.inner then for _, o in ipairs(it.inner:getAllTypeRecurse(ft)) do found:add(o) end end
        end
        return found
    end
    return c
end
local function make(c, ft, charge)
    nextId = nextId + 1
    local it = {ft = ft, id = nextId, kind = "DrainableComboItem", power = charge or 0, getIsCraftingConsumed = no,
        md = {}, isTorchCone = no, IsDrainable = yes, hasTag = yes, getWorldItem = nothing}
    function it:getCurrentUsesFloat() return self.power end
    function it:getMaxUses() return 100 end
    function it:setCurrentUses(n) self.power = n / 100 end
    function it:setCurrentUsesFloat(n) self.power = n end
    function it:setCurrentUsesFrom(x) self.power = x.power end
    function it:getID() return self.id end
    function it:getModData() return self.md end
    function it:getFullType() return self.ft end
    function it:getContainer() return self.c end
    function it:isHidden() return self.hidden end
    function it:getOutermostContainer() return inv end
    function it:setActivated(v) self.on = v end
    if ft == "bag" then
        it.kind, it.inner = "InventoryContainer", container(it)
        function it:getInventory() return self.inner end
    elseif ft == "Base.HandTorch" then it.isTorchCone = yes
    elseif ft == "Base.WalkieTalkie2" then
        it.kind = "Radio"
        local d = {has = charge > 0, power = charge, getIsBatteryPowered = yes, getIsTwoWay = yes, getIsTurnedOn = no}
        function it:getDeviceData() return d end
        function d:getHasBattery() return self.has end
        function d:getPower() return self.power end
        function d:getBattery(dest) make(dest, "Base.Battery", self.power) self.has, self.power = false, 0 end
        function d:addBattery(cell) self.has, self.power = true, cell.power cell.c:DoRemoveItem(cell) end
    end
    if c then c:AddItem(it) end
    return it
end
function instanceItem(ft) return make(nil, ft, 0) end
KnoxFootprint = {get = function() return 1, 1 end}
KnoxGrid.build = function(c) return {container = c, placed = c.placed or {}, key = "test"} end
KnoxGrid.placeNew = function(layout) if not layout.container.noCells then return 1, 1, 0 end end
KnoxGrid.stateOf = function(it) return it.state end
KnoxGrid.setStackId = function(items, id) items[1].md.knoxS = id end
KnoxGrid.isEquippedNow = function(it) return it.equipped end
KnoxGrid.writePlace = function(t, key, x) t.item.md.x = x end
KnoxDrag.ownTile = nothing
KnoxDrag.joinTarget = function(layout, e) return layout.container.stack end
ISInventoryTransferUtil = {newInventoryTransferAction = function(p, it, c, dest)
    local a = ISBaseTimedAction:new(p)
    a.item, a.srcContainer, a.destContainer = it, c, dest
    return a
end}
function ISBaseTimedAction:begin() end
function ISBaseTimedAction:forceComplete() self.done = true end
function ISBaseTimedAction:forceStop() self.stopped = true end
table.wipe = table.wipe or function(t) for i = #t, 1, -1 do t[i] = nil end end
function convertToPZNetTable(t) return t end
DebugType = {CraftLogic = 1}
log = nothing
ResourceType = {Item = 1}
local blocked, auto
local function input(id)
    return {id = id, getResourceType = function() return ResourceType.Item end,
        canUseItem = function(self, it) return (id == 1) == (it.ft == "Base.HandTorch") end}
end
local manager = {}
function getScriptManager() return manager end
function manager:getCraftRecipe(key)
    local r = {key = key, isAnySurfaceCraft = no, getTimedActionScript = nothing, getTags = nothing, getTime = function() return 30 end}
    local ins = list({input(1)})
    if key == "InsertBattery" then ins:add(input(2)) end
    function r:getInputs() return ins end
    function r:getIndexForIO(it) return it.id end
    return r
end
ISInventoryPaneContextMenu = {OnNewCraft = function() auto = true end}
HandcraftLogic = {}
function HandcraftLogic.new(p)
    local l = {getPlayer = function() return p end, getIsoObject = nothing, getCraftBench = nothing,
        isUsingRecipeAtHandBenefit = no, isManualSelectInputs = yes, getVariableInputRatio = function() return 1 end}
    function l:setContainers(cs) self.cs = cs end
    function l:getContainers() return self.cs end
    function l:setRecipe(r) self.recipe = r end
    function l:getRecipe() return self.recipe end
    function l:getRecipeData() return self end
    function l:getAllInputItems() return list({self.manual[1][1], self.manual[2] and self.manual[2][1]}) end
    function l:setManualSelectInputs(v) self.picking = v end
    function l:clearManualInputs() self.manual = {} end
    function l:setManualInputsFor(it, items)
        if not self.picking or (it.id == 2 and blocked) then return false end
        self.manual[it.id] = items
        return true
    end
    function l:getManualInputsFor(it) return self.manual[it.id] end
    function l:canPerformCurrentRecipe() return self.cs[1] == inv end
    return l
end
local player, bag, nested, light, radio, picked, full, q
local function reset(power)
    inv = container()
    current = {getInventory = function() return inv end, getPlayerNum = function() return 0 end,
        isTimedActionInstant = no, hasAwkwardHands = no, isDead = no, getPrimaryHandItem = function(self) return self.held end,
        getSecondaryHandItem = nothing, getClothingItem_Back = nothing}
    player = current
    bag = make(inv, "bag")
    nested = make(bag.inner, "bag")
    light = make(nested.inner, "Base.HandTorch", power)
    radio = make(bag.inner, "Base.WalkieTalkie2", power)
    picked = make(nested.inner, "Base.Battery", .23)
    full = make(inv, "Base.Battery", .92)
    q = ISTimedActionQueue.getTimedActionQueue(player)
    blocked, auto = false, false
end
local function arrive()
    local a = q.queue[1]
    local o = a.item
    a.srcContainer:DoRemoveItem(o)
    local new = make(a.destContainer, o.ft, o.kind == "Radio" and o:getDeviceData().power or o.power)
    new.id = o.id
    q:onCompleted(a)
    return new
end
local function gate()
    local a = q.queue[1]
    assert(a.Type == "ISQueueActionsAction")
    if a:waitToStart() then return false end
    a:start()
    if a.stopped then q:resetQueue() else q:onCompleted(a) end
    return true
end
local function act(item, battery) return KnoxGridView.batteryAct(player, item, not battery, battery) end
reset(.35)
check("nested radio", act(radio, picked) and #q.queue == 3)
check("same radio pending", not act(radio, full) and #q.queue == 3)
check("same cell pending", not act(light, picked) and #q.queue == 3)
local r, b = arrive(), arrive()
check("both moves finish before building a stock action", gate() and #q.queue == 2)
local out = q.queue[1]
check("remove from actual radio", out:isValid() and out.isRemove and out.deviceData == r:getDeviceData())
q:onCompleted(out)
check("late state waits in this character's queue", not gate() and #q.queue == 1)
out:complete()
check("resume after remove", gate() and #q.queue == 1)
local put = q.queue[1]
check("stock device insertion uses actual chosen battery", put:isValid() and put.secondaryItem == b and not put.isRemove)
put:complete()
check("radio got 23%, spare full battery untouched", r:getDeviceData().power == .23 and inv:contains(full) and not b.c)
reset(.35)
check("nested light", act(light, picked))
local t, cell = arrive(), arrive()
gate()
out = q.queue[1]
check("exact manual recipe, no spare", out:isValid() and out.manualInputs[1][1] == t and not out.manualInputs[2])
q:onCompleted(out)
check("waiting for light", not gate())
t.power = 0
gate()
put = q.queue[1]
check("new light and cell objects", put:isValid() and put.manualInputs[1][1] == t and put.manualInputs[2][1] == cell
    and put.items:size() == 2 and put.craftRecipe.key == "InsertBattery")
inv:DoRemoveItem(cell)
check("stale action before start", not put:isValid())
reset(0)
local direct = make(inv, "Base.HandTorch", 0)
blocked = true
check("no automatic fallback", not act(direct, full) and #q.queue == 0 and not auto)
blocked = false
check("direct insertion", act(direct, full) and #q.queue == 1 and q.queue[1].manualInputs[2][1] == full)
reset(.35)
check("remove only", act(radio) and #q.queue == 2)
r = arrive()
gate()
check("no gate after removal only", #q.queue == 1 and q.queue[1].isRemove)
reset(.35)
act(light, picked)
q:clearQueue()
check("immediate cancel and retry", #q.queue == 0 and act(light, picked))
t, cell = arrive(), arrive()
gate()
q:clearQueue()
t.power = 0
check("cancel after removal", #q.queue == 0 and inv:contains(cell) and not auto)
for _, how in ipairs({"missing cell", "other type", "different ID", "no device", "new player", "late", "craft blocked"}) do
    reset(.35)
    act(light, picked)
    t, cell = arrive(), arrive()
    gate()
    q:onCompleted(q.queue[1])
    if how == "missing cell" then inv:DoRemoveItem(cell)
    elseif how == "other type" then cell.ft = "Base.Bag"
    elseif how == "different ID" then cell.id = -43
    elseif how == "no device" then inv:DoRemoveItem(t)
    elseif how == "new player" then current = {}
    elseif how == "late" then now = now + 20000
    elseif how == "craft blocked" then blocked = true end
    t.power = 0
    check("abort on " .. how, gate() and #q.queue == 0 and not auto and inv:contains(full))
end
for _, mode in ipairs({true, false}) do
    mp = mode
    reset(.35)
    KnoxGrid.pending[nested] = {}
    check("pending bag", not act(radio, picked))
    KnoxGrid.pending[nested], bag.unseen = nil, true
    check("hidden ancestor", not act(light, full))
    bag.unseen = false
    inv:DoRemoveItem(bag)
    bag.c = inv
    check("detached ancestor", not act(light, full))
    inv:AddItem(bag)
    inv.access = false
    local stale = make(container(), "Base.HandTorch", .35)
    check("unavailable world container", not act(stale, full))
    local v = setmetatable({container = bag.inner, playerNum = 0, hovered = {item = radio, items = {radio}}},
        {__index = KnoxGridView})
    v:offerBattery()
    local state = KnoxSlotPicker.last
    check("picker shows both batteries", state.spares[1] == full and state.spares[2] == picked)
    KnoxSlotPicker.instance = {owner = v.batteryRef, press = {i = 3}}
    now = now + 501
    make(inv, "Base.Battery", .5)
    v:offerBattery()
    check("keep pressed cell", state.spares[2] == picked)
    KnoxSlotPicker.instance = nil
    nested.inner:DoRemoveItem(picked)
    state.act("put", picked)
    check("stale picker does not substitute full battery", #q.queue == 0 and inv:contains(full) and radio:getDeviceData().power == .35)
end
reset(.35)
check("solo torch stays in its bag", act(light, picked) and light.c == nested.inner and light.power == .23 and not picked.c)
check("old charge preserved", inv.items[#inv.items].power == .35 and not light.on)
reset(.35)
inv.full = true
check("solo remove without space", not act(light) and light.power == .35)
inv.full = false
inv.stack = {item = full, x = 7}
full.md.knoxS = "cell"
check("solo radio stays in its bag", act(radio, picked) and radio.c == bag.inner and radio:getDeviceData().power == .23)
local old = inv.items[#inv.items]
check("removed cell kept stack", old.power == .35 and old.md.x == 7 and old.md.knoxS == "cell")
reset(.35)
local loose = make(inv, "Base.HandTorch", .35)
loose.hasTag = no
check("unrelated light is not a torch", not act(loose, full) and not KnoxGridView.batteryOf(loose))
for _, mode in ipairs({true, false}) do
    mp = mode
    reset(.35)
    local tile = {item = radio, items = {radio}}
    local view = {isMouseOver = yes, entityUnderMouse = function() return tile end, player = getSpecificPlayer,
        container = radio.c, markDirty = nothing}
    local tail = make(picked.c, "Base.Battery", .71)
    KnoxDrag.start({item = picked, items = {picked, tail}}, {container = picked.c})
    check("drag from another bag", KnoxDrag.drop(view, 0, 0, player) and not KnoxDrag.isActive())
    if mode then
        check("one move per item on drop", #q.queue == 3 and q.queue[1].item == radio and q.queue[2].item == picked)
        r, b = arrive(), arrive()
        gate()
        q.queue[1]:complete()
        q:onCompleted(q.queue[1])
        gate()
        q.queue[1]:complete()
        check("server used the picked member only", r:getDeviceData().power == .23 and not b.c and inv:contains(full))
    else
        check("direct swap on drop", #q.queue == 0 and radio:getDeviceData().power == .23 and not picked.c)
    end
    check("stack tail untouched", tail.c == nested.inner and tail.power == .71)
    reset(.35)
    local floor = container()
    floor.category = "floor"
    local ground = make(floor, "Base.WalkieTalkie2", .35)
    ground.getWorldItem = yes
    ground.world = {}
    check("floor radio moved by the game", act(ground) and #q.queue == 2 and q.queue[1].item == ground)
    player.held = arrive()
    gate()
    q.queue[1]:complete()
    q:onCompleted(q.queue[1])
    local window = KnoxRadioWindow:new(player, player.held)
    window:ref("battery").pick(picked)
    cell = arrive()
    gate()
    local insert = q.queue[1]
    check("radio picked up from the floor uses the right slot and ID",
        insert:isValid() and insert.secondaryItem == cell and insert.deviceData == player.held:getDeviceData())
    local held = player.held
    player.held = nil
    check("radio unequipped before start", not insert:isValid())
    player.held = held
    insert:complete()
    q:onCompleted(insert)
    check("radio window ejects battery", window:slotRemove("battery") and q.queue[1]:isValid()
        and q.queue[1].isRemove and q.queue[1].deviceData == held:getDeviceData())
    reset(.35)
    tail = make(picked.c, "Base.Battery", .71)
    local view = setmetatable({container = bag.inner, playerNum = 0, hovered = {item = radio, items = {radio}}},
        {__index = KnoxGridView})
    view:offerBattery()
    local bs = KnoxSlotPicker.last
    check("picker orders individual members", bs.spares[1] == full and bs.spares[2] == tail and bs.spares[3] == picked)
    bs.act("put", bs.spares[2])
    if mode then
        check("middle member chosen", q.queue[2].item == tail)
        r = arrive()
        q:clearQueue()
        check("cancel between moves", #q.queue == 0 and r:getDeviceData().power == .35 and picked.c == tail.c)
    else
        check("solo member chosen", radio:getDeviceData().power == .71 and picked.c == nested.inner and not tail.c)
    end
    reset(0)
    local sq = {kind = "IsoGridSquare", near = true, data = radio:getDeviceData(), getDeviceData = function(self) return self.data end}
    local obj = {getDeviceData = function() return radio:getDeviceData() end, getSquare = function() return sq end,
        getObjectIndex = function() return 0 end}
    local win = {kind = "IsoObject", device = obj, inReach = yes, walkTo = yes}
    check("world radio uses stock action", KnoxBattery.queue(player, obj, false, picked, win))
    cell = arrive()
    gate()
    check("world radio receives transferred cell", q.queue[1]:isValid() and q.queue[1].secondaryItem == cell)
    sq.data = {}
    check("same square, different radio", not q.queue[1]:isValid())
    sq.data, sq.near = radio:getDeviceData(), false
    check("radio out of reach", not q.queue[1]:isValid())
end
reset(.35)
local replacement = make(bag.inner, "Base.Battery", .65)
local last = make(bag.inner, "Base.Battery", .47)
last.md.knoxS = "packed"
local stack = {item = last, items = {last, replacement}, x = 4, locked = true}
bag.inner.placed, bag.inner.full, bag.inner.noCells = {stack}, true, true
check("no place in locked stack", not act(radio, replacement) and replacement.c and radio:getDeviceData().power == .35)
stack.locked, last.state = false, "other"
check("no place in incompatible stack", not act(radio, replacement) and replacement.c and radio:getDeviceData().power == .35)
last.state = nil
check("same-container swap makes room", act(radio, replacement) and not replacement.c and radio:getDeviceData().power == .65)
old = bag.inner.items[#bag.inner.items]
check("old cell reuses the full stack", old.power == .35 and old.md.x == 4 and old.md.knoxS == "packed")
mp = true
reset(.35)
act(light, picked)
t, cell = arrive(), arrive()
gate()
q:onCompleted(q.queue[1])
local nextAction = ISBaseTimedAction:new(player)
ISTimedActionQueue.add(nextAction)
now = now + 20001
check("expired optional step keeps unrelated actions", gate() and q.queue[1] == nextAction)
reset(.35)
local marked, ms
function knoxBatteryWatch(item, delay) marked, ms = item, delay end
act(light, picked)
t, cell = arrive(), arrive()
gate()
out = q.queue[1]
check("no packet watch on extraction", not out.onStartFunc and not marked)
t.power = 0
q:onCompleted(out)
gate()
put = q.queue[1]
check("insertion must actually start", put.onStartFunc and not marked)
put.onStartFunc(put.onStartTarget, put)
check("watch the received light only", marked == t and ms == 20000)
put.onCancelFunc(put.onCancelTarget)
check("cancel drops packet watch", marked == t and ms == 0)
put.onCompleteFunc(put.onCompleteTarget)
check("complete limits late reply", marked == t and ms == 2000)
reset(0)
act(radio, picked)
r, cell = arrive(), arrive()
gate()
check("radio has no crafting callbacks", not q.queue[1].onStartFunc)
local plain, probes = make(inv, "Base.Nails", 0), 0
plain.IsDrainable = function() probes = probes + 1 return false end
local hover = setmetatable({container = inv, playerNum = 0, hovered = {item = plain, items = {plain}}},
    {__index = KnoxGridView})
for i = 1, 120 do hover:offerBattery() end
check("ordinary item tested once while hovered", probes == 1 and not hover.batteryRef)
hover.hovered.item, hover.hovered.items[1] = r, r
hover:offerBattery()
check("hover miss invalidated by item change", hover.batteryRef and hover.batteryRef.item == r)
hover.hovered = nil
KnoxSlotPicker.isOpenFor = no
hover:offerBattery()
check("hover release", not hover.batteryMiss and not hover.batteryRef)
print("dragmag battery: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("dragmag battery failed") end
