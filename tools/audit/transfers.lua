-- Real grid, drag, selection and batch code with in-memory containers (audit 2026-12-13).
local D, G, S, A = KnoxDrag, KnoxGrid, KnoxSelect, KnoxActions
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else print("FAIL " .. name) fail = fail + 1 end
end
local id = 0
function instanceof(it, kind) return it.kind == kind end
function isForceDropHeavyItem() return false end
function KnoxTheme.switch() return false end
function KnoxTheme.choice() return "off" end
function KnoxTheme.categoryOf() return "misc" end
function G.isStackable(it) return it.ft == "Pins" end
function KnoxFootprint.get(it) return it.w, it.h end
function KnoxFootprint.stack(it) return it.ft == "Pins" and 8 or 1 end
function G.nestRefusal() return nil end
local function item(ft, w, h)
    id = id + 1
    local it = {ft = ft, id = id, data = {}, w = w or 1, h = h or 1}
    function it:getID() return self.id end
    function it:getContainer() return self.from end
    function it:getFullType() return self.ft end
    function it:getModData() return self.data end
    function it:getMaxAmmo() return 0 end
    function it:getUnequippedWeight() return 0.1 end
    function it:isHidden() return false end
    function it:isEquipped() return false end
    function it:getAttachedSlot() return -1 end
    function it:getInventory() return self.inv end
    return it
end
local function box(cols, rows)
    local c = {list = {}, room = true}
    G.fixedSize[c] = {cols = cols, rows = rows}
    function c:getCapacity() return 0 end
    function c:getItems() return self.list end
    function c.list:size() return #self end
    function c.list:get(i) return self[i + 1] end
    function c:getContainingItem() return self.owner end
    function c:getParent() return nil end
    function c:getType() return "test" end
    function c:isItemAllowed() return true end
    function c:hasRoomFor(p, it) return self.room end
    function c:add(it) self.list[#self.list+1] = it it.from = self return it end
    return c
end
local p = PLAYER
local inv = box(6,5)
function p:getInventory() return inv end
function p:getPrimaryHandItem() end
function p:getSecondaryHandItem() end
function p:isEquipped() return false end
function p:getVehicle() end
local q = {}
ISTimedActionQueue = {queues = {[p] = {queue = q}}}
function ISTimedActionQueue.add(a) q[#q+1] = a end
ISInventoryTransferUtil = {newInventoryTransferAction = function(player, it, from, dest)
    assert(player == p and from and from == it:getContainer() and from ~= dest)
    return {item = it, from = from, dest = dest, maxTime = 10}
end}
local function view(c)
    local v = {layout = G.build(c, p), container = c, cx = 0, cy = 0}
    function v:player() return p end
    function v:markDirty() self.dirty = true end
    function v:isMouseOver() return true end
    function v:cellUnderMouse() return self.cx, self.cy end
    function v:entityUnderMouse() return self.layout:cellAt(self.cx, self.cy) end
    function v:getMouseX() return self.cx * 20 + 10 end
    function v:getMouseY() return self.cy * 20 + 10 end
    function v:blockRect(x, y, w, h) return x*20, y*20, w*20, h*20 end
    v.dropCell = KnoxGridView.dropCell
    return v
end
local function stop()
    table.wipe(q)
    G.onFrame()
    G.pendingList()
    D.cancel()
end

do
    local source, dest = box(3,3), box(2,1)
    local it = source:add(item("Bottle",1,2))
    local src, v = view(source), view(dest)
    local e = src:entityUnderMouse()
    D.start(e, src, 0, 0)
    check("rotate to fit", D.drop(v, 0, 0, p) and #q == 1 and it.data.knoxP.r == 1)
    check("reservation", G.build(dest, p):cellAt(0,0).reserved)
    stop()
    check("cancel: no target or phantom", not it.data.knoxP and not G.build(dest, p):cellAt(0,0))
    check("cancel: stays at source", G.build(source,p):cellAt(0,0).item == it)
    dest:add(item("Box",2,1))
    v = view(dest)
    D.start(e,src,0,1)
    check("no space: rotation restored", not D.tryDropFallback(v,0,-1,p) and D.r == 0 and D.grabY == 1)
    stop()
end

do
    local source, dest = box(3,3), box(3,2)
    source:add(item("Book"))
    dest:add(item("Box"))
    local src, v = view(source), view(dest)
    local e = src:entityUnderMouse()
    D.start(e,src,0,0)
    local x,y,r = D.tryDropFallback(v,0,0,p)
    check("nearest free cell; no turn on tie", x == 1 and y == 0 and r == false)
    v.cx, v.cy = -100, -100
    check("outside the grid", not D.tryDropFallback(v,-100,-100,p))
    stop()
    S.toggle(e)
    local group = S.group(e,src,{src,view(source)})
    check("one item visible in two views queues once", #group == 1)
    S.clear()
end

do
    local src, other = box(2,2), box(2,2)
    src:add(item("Pins"))
    local b = src:add(item("Pins"))
    local v, duplicate = view(src), view(src)
    local old = v:entityUnderMouse()
    S.toggle(old)
    src.list[2] = nil
    other:add(b)
    v.layout = G.build(src,p)
    local group = S.group(old,v,{duplicate,v})
    check("clicked view wins with its current stack", #group == 1 and group[1].view == v
        and group[1].entity == v:entityUnderMouse() and #group[1].entity.items == 1)
    S.clear()
end

do
    local bag = inv:add(item("Bag"))
    bag.inv, bag.kind = box(1,1), "InventoryContainer"
    bag.inv.owner = bag
    local src = box(2,1)
    local pin = src:add(item("Pins"))
    local carried = bag.inv:add(item("Pins"))
    carried.data.knoxS = "first"
    local srcView, v = view(src), view(inv)
    local e, tile = srcView:entityUnderMouse(), v:entityUnderMouse()
    D.start(e,srcView,0,0)
    check("full grid, room in stack", D.intoBag(tile,p))
    check("preview never changes the stack", not pin.data.knoxS)
    check("drop on closed bag joins the stack", D.drop(v,0,0,p) and #q == 1 and q[1].dest == bag.inv and pin.data.knoxS == "first")
    clock = clock + 60200
    G.onFrame()
    check("queued past one minute", #G.pendingList() == 1 and pin.data.knoxS == "first" and pin.data.knoxP)
    stop()
    check("cancel restores original stack", pin.data.knoxS == nil)
    carried.data.knoxLock = true
    D.start(e,srcView,0,0)
    check("locked stack remains separate", not D.intoBag(tile,p))
    stop()
    local extra = bag.inv:add(item("Pins"))
    local rebuilt = G.build(bag.inv, p)
    check("unplaced item avoids locked stack", #rebuilt.placed == 2 and extra.data.knoxS == nil)
    bag.inv.list[1], bag.inv.list[2] = nil, nil
    clock = clock + 250
    D.start(e,srcView,0,0)
    check("room when hovered", D.intoBag(tile,p))
    bag.inv.room = false
    check("permission rechecked on release", not D.drop(v,0,0,p) and #q == 0)
    stop()
    check("no self nesting", not D.allowedIn(bag,bag.inv,p))
    local inner = bag.inv:add(item("Inner"))
    inner.inv, inner.kind = box(2,2), "InventoryContainer"
    inner.inv.owner = inner
    check("no nesting in a descendant", not D.allowedIn(bag,inner.inv,p))
end

do
    local source, dest = box(3,3), box(2,2)
    for n = 1, 3 do source:add(item("Pins")).data.knoxS = "home" end
    for n = 1, 7 do dest:add(item("Pins")).data.knoxS = "there" end
    local src, v = view(source), view(dest)
    local e = src:entityUnderMouse()
    D.start(e,src,0,0)
    check("manual partial merge moves one of three", D.drop(v,0,0,p) and #q == 1 and q[1].item.data.knoxS == "there")
    stop()
    check("cancel keeps original stack together", #G.build(source,p).placed == 1 and source.list[3].data.knoxS == "home")
    src, v = view(source), view(dest)
    e = src:entityUnderMouse()
    check("partial quick move and remainder", A.moveTiles({e}, {v}, p) == 0 and #q == 3)
    check("different places reserved", q[1] and q[2] and q[1].item.data.knoxP.x ~= q[2].item.data.knoxP.x)
    if q[1] then
        clock = clock + 150000
        G.onFrame()
        check("long pause keeps all reservations", #G.pendingList() == 3)
        local first = q[1].item
        for i,k in ipairs(source.list) do if k == first then table.remove(source.list, i) break end end
        dest:add(first)
        stop()
        check("one arrived, rest cancelled", first.data.knoxS == "there" and source.list[1].data.knoxS == "home" and source.list[2].data.knoxS == "home")
        local saved = dest.list[1].data.knox
        local received = G.build(dest,p)
        check("no item lost", #received.placed == 1 and #dest.list + #source.list == 10)
        check("joined member confirmed in its destination", first.data.knoxP == nil and first.data.knox.k == received.key)
        check("original member unchanged", saved == dest.list[1].data.knox)
    end
end

do
    local source, dest = box(12,50), box(12,50)
    G.freeSize[dest] = G.fixedSize[dest]
    local tiles = {}
    for i = 1, 600 do
        local it = source:add(item("Pins"))
        it.data.knoxS = "s" .. tostring(i)
        tiles[i] = {item = it, items = {it}, w = 1, h = 1}
    end
    local v = view(dest)
    local calls, merge = 0, G.mergeRoom
    G.mergeRoom = function(a,b) calls = calls + 1 return merge(a,b) end
    check("600 separate stacks queued", A.moveTiles(tiles,{v},p) == 0 and #q == 600)
    G.mergeRoom = merge
    local ok = true
    for i,a in ipairs(q) do
        local k = a.item.data.knoxP
        if not k or k.x ~= (i-1)%12 or k.y ~= math.floor((i-1)/12) then ok = false end
    end
    check("one reservation per tile", ok)
    check("reservations are never merge candidates", calls == 0)
    stop()
    for i,t in ipairs(tiles) do
        if t.item.data.knoxP or t.item.data.knoxS ~= "s" .. tostring(i) or G.pending[t.item] then ok = false end
    end
    check("batch cancel releases all 600", ok)
end

do
    local source, dest = box(3,3), box(3,3)
    local locked = dest:add(item("Pins"))
    locked.data.knoxLock, locked.data.knoxS = true, "locked"
    for i = 1, 5 do dest:add(item("Pins")).data.knoxS = "partial" end
    local v, tiles = view(dest), {}
    for i = 1,4 do
        local it = source:add(item("Pins"))
        it.data.knoxS = "s" .. tostring(i)
        tiles[i] = {item = it, items = {it}, w = 1, h = 1}
    end
    check("batch stacks, including locked", A.moveTiles(tiles, {v}, p) == 0 and #q == 4)
    check("first three fill an existing stack", tiles[1].item.data.knoxS == "partial" and tiles[3].item.data.knoxS == "partial")
    check("fourth gets its own unlocked tile", tiles[4].item.data.knoxS ~= "locked" and tiles[4].item.data.knoxS ~= "partial")
    stop()
end

do
    local bag = item("Outer")
    local dest = box(2,2)
    bag.inv, bag.kind, dest.owner = dest, "InventoryContainer", bag
    for i = 1, 36 do
        local nested = dest:add(item("Inner"))
        nested.inv, nested.kind = box(2,2), "InventoryContainer"
        dest, nested.inv.owner = nested.inv, nested
    end
    check("outermost bag cannot go into a deep descendant", not D.allowedIn(bag, dest, p))
end

do
    local bad = {true, "old", 4, {k = "p", x = 0}, {k = "p", x = 0.5, y = 0}, {k = "p", x = "0", y = 1}, {k = "p", x = 0, y = -1}}
    for _, rec in ipairs(bad) do
        local temp = box(3,3)
        local it = temp:add(item("Book"))
        if type(rec) == "table" then rec.k = G.containerKey(temp, p) end
        it.data.knox = rec
        local ok, L = pcall(G.build,temp,p)
        check("incomplete saved place repacked", ok and #L.placed == 1 and L:cellAt(0,0) and L:cellAt(0,0).item == it)
    end
end

-- A fresh grid for a closed bag must count earlier transfers still queued.
do
    local holder = box(1,1)
    local bag = holder:add(item("Bag"))
    bag.inv, bag.kind = box(1,1), "InventoryContainer"
    bag.inv.owner = bag
    for n = 1, 7 do bag.inv:add(item("Pins")).data.knoxS = "there" end
    local src = box(2,1)
    src:add(item("Pins")).data.knoxS = "a"
    src:add(item("Pins")).data.knoxS = "b"
    local open, icon = view(src), view(holder)
    local first, second = open.layout.placed[1], open.layout.placed[2]
    D.start(first, open, 0, 0)
    check("first gets last space", D.drop(icon,0,0,p) and #q == 1)
    D.start(second, open, 0, 0)
    check("last stack space stays reserved", not D.intoBag(icon:entityUnderMouse(), p))
    check("no double fill of closed bag", not D.drop(icon,0,0,p) and #q == 1)
    stop()
    D.start(second, open, 0, 0)
    check("cancel frees last space", D.intoBag(icon:entityUnderMouse(), p))
    stop()
end

-- Author 2026-12-30. A matching stack in a closed toolbox, then a different
-- seat on the way out. The hover and click must agree without changing sides.
do
    local screen, search, before = KnoxScreen, KnoxSearch, inv
    local active, activeFor = A.active, A.activeFor
    inv = box(5, 5)
    local bag = inv:add(item("Toolbox"))
    bag.inv, bag.kind = box(2, 1), "InventoryContainer"
    bag.inv.owner = bag
    local stack = bag.inv:add(item("Pins"))
    stack.data.knoxS = "inside"
    local seat, other = box(3, 3), box(2, 2)
    local pins = seat:add(item("Pins"))
    local book = inv:add(item("Book"))
    local match = other:add(item("Book"))
    local own, loot = view(inv), view(seat)
    function own:getIsVisible() return true end
    A.active, A.activeFor = nil, p
    KnoxScreen = {instance = {player = own.player, inventory = {sections = {{view = own}}},
        loot = {view = loot, containers = {{container = seat}, {container = other}}}}}
    local function tile(v, it)
        for _, e in ipairs(v.layout.placed) do if e.item == it then return e end end
    end
    local hidden
    KnoxSearch = {unseen = function(it) return it == hidden end}
    A.quickHint(tile(loot, pins), loot)
    local lit = A.quickLit()
    check("closed toolbox and parent highlighted", lit and lit[bag] and lit[bag.inv] and lit[inv] and not lit[seat])
    A.quickTransfer(tile(loot, pins), loot, p)
    check("joins the toolbox stack", #q == 1 and q[1].dest == bag.inv)
    stop()
    A.quickHint(tile(own, book), own)
    lit = A.quickLit()
    check("a matching non-stackable lights another seat", lit and lit[other] and not lit[seat])
    A.quickTransfer(tile(own, book), own, p)
    check("same type outside selected seat", #q == 1 and q[1].dest == other)
    stop()
    hidden = match
    A.quickHint(tile(own, book), own)
    lit = A.quickLit()
    check("no disclosure of unsearched seat", not lit or not lit[other])
    A.quickTransfer(tile(own, book), own, p)
    check("hidden match leaves regular destination", #q == 1 and q[1].dest == seat)
    stop()
    KnoxScreen, KnoxSearch, inv = screen, search, before
    A.active, A.activeFor = active, activeFor
end

print("transfers: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("transfer regressions") end
