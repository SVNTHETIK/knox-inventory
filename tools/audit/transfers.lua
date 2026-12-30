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
    function it:hasModData() return true end
    function it:getMaxAmmo() return 0 end
    function it:getUnequippedWeight() return 0.1 end
    function it:isHidden() return false end
    function it:isEquipped() return false end
    function it:isUnwanted(who) return who == self.ignoredBy end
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
function p:isUnlimitedCarry() return false end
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

-- Take all honours the current character's choices even when another
-- player combined items into one stack (author's audit, 2026-12-30).
do
    local before, playerViews, allViews = inv, A.playerViews, A.allViews
    local shelf = box(4,3)
    inv = box(4,3)
    local a, b, c = shelf:add(item("Pins")), shelf:add(item("Pins")), shelf:add(item("Pins"))
    a.data.knoxLock, b.ignoredBy = true, p
    local function take(found)
        local own, loot = view(inv), view(shelf)
        local e = {item = a, items = {a,b,c}, x = 0, y = 0, w = 1, h = 1}
        loot.layout.placed = {e}
        A.playerViews, A.allViews = function() return {own} end, function() return {own, loot} end
        if found then A.moveTiles({e}, {own}, p, true) else A.takeAll(loot, p) end
        check("mixed stack unchanged on the shelf", #e.items == 3 and e.item == a)
    end
    take(false)
    check("only the unprotected member of the stack moves", #q == 1 and q[1].item == c and not G.pending[a] and not G.pending[b])
    stop()
    a.data.knoxLock, c.data.knoxLock = nil, true
    take(true)
    check("Take all in search results also checks the tail", #q == 1 and q[1].item == a and not G.pending[b] and not G.pending[c])
    stop()
    -- A manual merge can combine private locks in either order. The
    -- whole tile is fixed, but direct actions may move its free members.
    local function quick(found, pin)
        local own, loot = view(inv), view(shelf)
        local e = {item = a, items = {a,b,c}, x = 0, y = 0, w = 1, h = 1}
        loot.layout.placed = {e}
        A.playerViews, A.allViews = function() return {own} end, function() return {own, loot} end
        check("mixed tile keeps lock", A.isLocked(e))
        check("no automatic join to mixed tile", not D.joinTarget(loot.layout, {item = item("Pins"), items = {a}}))
        if found then A.moveTiles({e}, {own}, p) else A.quickTransfer(e, loot, p) end
        check("quick move keeps lock and takes explicitly chosen unwanted item", #q == 2 and not G.pending[pin]
            and q[1].item ~= pin and q[2].item ~= pin and (q[1].item == b or q[2].item == b))
        check("mixed tile keeps its membership", #e.items == 3 and e.item == a and e.items[3] == c)
        stop()
    end
    quick(false, c)
    quick(true, c)
    a.data.knoxLock, c.data.knoxLock = true, nil
    quick(false, a)
    quick(true, a)
    a.data.knoxLock, c.data.knoxLock = nil, true
    local net = KnoxNet
    KnoxNet = {mp = function() return true end, isLocked = function(it) return it == b end}
    local merged = {item = a, items = {a,c}}
    check("MP ignores solo lock on tail", not A.isLocked(merged))
    merged.items[2] = b
    check("MP sees new lock with same count and lead", A.isLocked(merged))
    merged.items[2] = c
    check("MP sees replacement with same count and lead", not A.isLocked(merged))
    KnoxNet = net
    a.ignoredBy = p
    take(false)
    check("items marked unwanted stay behind even as the last items", #q == 0)
    stop()
    inv, A.playerViews, A.allViews = before, playerViews, allViews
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
    old = duplicate.layout.placed[1]
    old.items[1], old.items[2] = old.items[2], old.items[1]
    old.item = b
    group = S.group(v:entityUnderMouse(),v,{duplicate,v})
    check("stale copy with another stack leader never repeats the tile", #group == 1 and group[1].view == v
        and #group[1].entity.items == 1)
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
    A.releaseViews()
    check("close clears the last hovered screen", not A.quickLit() and not luaHolds(A.quickHint, loot))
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

-- Audit, 2026-12-30. A dry grab never changes metadata or ignores the
-- character's key ring. The same key must not join two queued transfers.
do
    local screen, before, inventory = KnoxScreen, inv, KnoxInventoryPanel
    local active, activeFor, retry = A.active, A.activeFor, A.activeRetry
    A.active, A.activeFor, A.activeRetry = nil, p, nil
    KnoxScreen = nil
    KnoxInventoryPanel = {collectContainers = function() return {{container = inv, key = "p"}} end}
    local function bag(c, name)
        local b = c:add(item(name))
        b.kind, b.inv = "InventoryContainer", box(1,1)
        b.inv.owner = b
        return b.inv
    end
    inv = box(1,1)
    local ring = bag(inv, "Base.KeyRing")
    local shelf = box(3,3)
    local key = shelf:add(item("Base.Key"))
    key.kind = "Key"
    local walks = 0
    local function walk() walks = walks + 1 return true end
    local oldNet = KnoxNet
    KnoxNet = nil
    key.data.knoxLock = true
    check("SP: the item and its tile share a lock", A.itemLocked(key) and A.isLocked({item = key}))
    KnoxNet = {mp = function() return true end, isLocked = function() return false end}
    check("MP: a world lock never overrides the owner's locks", not A.itemLocked(key) and not A.isLocked({item = key}))
    key.data.knoxLock = nil
    KnoxNet.isLocked = function(it) return it == key end
    check("MP: the owner's lock applies to a single item in a stack", A.itemLocked(key) and A.isLocked({item = key}))
    KnoxNet = oldNet
    check("full pockets: take a key to the ring", A.grab(p,{key},walk) == 1 and #q == 1 and q[1].dest == ring and walks == 1)
    check("repeat grab while pending: do not queue twice", A.grab(p,{key},walk) == 0 and #q == 1 and walks == 1)
    stop()
    inv = box(1,1)
    local nested = inv
    for i = 1, 5 do nested = bag(nested, "Bag"..i) end
    ring = bag(nested, "Base.KeyRing")
    check("ring in a deeply nested bag", A.grab(p,{key},walk) == 1 and #q == 1 and q[1].dest == ring)
    stop()
    inv = box(4,3)
    local other = inv:add(item("Bottle"))
    local pin = shelf:add(item("Pins"))
    local count, set = 0, G.setStackId
    G.setStackId = function(...) count = count + 1 return set(...) end
    check("walk refused: no moves", A.grab(p,{pin},function() return false end) == 0 and #q == 0)
    G.setStackId = set
    check("dry run: no speculative stack or saved placement", count == 0 and not other.data.knox and not pin.data.knoxS)
    check("same requested item twice: one action", A.grab(p,{pin,pin},walk) == 1 and #q == 1)
    stop()

    inv = box(4,3)
    ring = bag(inv, "Base.KeyRing")
    local peer = inv:add(item("Base.Key"))
    peer.kind = "Key"
    local own, loot = view(inv), view(shelf)
    function own:getIsVisible() return true end
    KnoxScreen = {instance = {player = own.player, inventory = {sections = {{view = own}}},
        loot = {view = loot, containers = {{container = shelf}}}}}
    local tile
    for _, e in ipairs(loot.layout.placed) do if e.item == key then tile = e end end
    A.quickHint(tile, loot)
    local lit = A.quickLit()
    check("key hint: actual ring takes priority", lit and lit[ring] and lit[ring.owner] and lit[inv])
    A.quickTransfer(tile, loot, p)
    check("key click: actual ring", #q == 1 and q[1].dest == ring)
    stop()
    for i = 1, 7 do ring:add(item("Pins")).data.knoxS = "ring" end
    for i = 1, 2 do shelf:add(item("Pins")) end
    pin.kind = "Key"
    loot.layout = G.build(shelf, p)
    for _, e in ipairs(loot.layout.placed) do if e.item == pin then tile = e end end
    A.quickTransfer(tile, loot, p)
    check("part on ring, remainder to pockets", #q == 3 and q[1].dest == ring and q[2].dest == inv and q[3].dest == inv
        and q[1].item ~= q[2].item and q[1].item ~= q[3].item)
    stop()

    local movedAway = box(2,2)
    local missing = movedAway:add(item("Missing"))
    local distant = view(movedAway)
    D.start(tile, loot, 0, 0, {{entity = distant:entityUnderMouse(), view = distant}})
    check("header drop: skip extra from a distant container", D.dropInto(inv, p) and #q == 3 and not G.pending[missing])
    stop()
    KnoxScreen.instance.loot.containers[1].locked = true
    check("locked loot is no longer reachable", not A.isReachable(shelf, p))
    KnoxScreen.instance.loot.containers[1].locked = false
    A.quickTransfer(tile, loot, p)
    A.releaseViews()
    check("close preserves queued moves", #G.pendingList() == 3)
    A.releasePlayer(p)
    check("death releases reservations and queue references", #G.pendingList() == 0 and not luaHolds(G.pendingList, pin)
        and not pin.data.knoxP and not A.activeFor)
    stop()
    KnoxScreen, inv, KnoxInventoryPanel = screen, before, inventory
    A.active, A.activeFor, A.activeRetry = active, activeFor, retry
end

do
    local source, floor = box(2,1), box(2,1)
    function floor:getType() return "floor" end
    local favourite = source:add(item("Pins"))
    favourite.data.knoxS = "keep"
    function favourite:isFavorite() return true end
    local old = p.getVehicle
    function p:getVehicle() return true end
    local e = {item = favourite, items = {favourite}, w = 1, h = 1}
    D.ownTile(e)
    D.moveTo(p, e, nil, {container = floor}, 0, 0, 0)
    check("vehicle drop: favourite keeps its original stack", favourite.data.knoxS == "keep" and #q == 0)
    p.getVehicle = old
end

-- An open split dialog, a hotkey or a held tile can outlive the grid
-- it came from. A second player may already have taken part of it.
do
    local function three()
        local c = box(2, 1)
        for i = 1, 3 do c:add(item("Pins")) end
        local v = view(c)
        return c, v, v:entityUnderMouse()
    end
    local c, v, e = three()
    local tail = c.list[3]
    c:add(item("Block"))
    A.split(e, v, 1, p)
    check("split: occupied while the dialog was open", not tail.data.knoxS)
    c, v, e = three()
    tail = c.list[3]
    tail.data.knoxS = "another"
    A.takeOut(e, {tail}, v, p)
    check("split: the selected kind has left the stack", tail.data.knoxS == "another")
    c, v, e = three()
    tail = c.list[3]
    local other = view(box(4, 2))
    D.moveTo(p, {item = tail, items = {tail}, w = 1, h = 1}, nil, other.layout, 1, 0, 0)
    local original = G.pending[tail]
    A.split(e, v, 1, p)
    check("split: leave the reserved member untouched", not tail.data.knoxS and tail.data.knoxP and tail.data.knoxP.x == 1)
    A.moveTiles({e}, {view(box(4, 2))}, p)
    check("quick move: no duplicate action for a reserved stack member", #q == 1 and G.pending[tail] == original)
    D.start(e, v, 0, 0)
    check("drop: reserved member prevents an overlapping transfer", not D.dropInto(box(4, 2), p)
        and not D.isActive() and #q == 1 and G.pending[tail] == original)
    stop()
    c, v, e = three()
    D.start(e, v, 0, 0)
    tail = table.remove(c.list)
    other.container:add(tail)
    check("drop: no cross-container stack after a remote take", not D.drop(other, 0, 0, p)
        and not D.isActive() and #q == 0 and not tail.data.knoxS)
    stop()
    c, v, e = three()
    A.split(e, v, 1, p)
    check("split: an unchanged stack still separates in place", v.dirty and c.list[3].data.knoxS and not c.list[1].data.knoxS
        and #G.build(c, p, true).placed == 2)
end

-- News opened in game may have the actual inventory behind its grids.
do
    local oldScreen, oldPost, oldViews = KnoxScreen, KnoxNewsLive, A.newsViews
    local oldPlayerViews, oldLootViews, oldWindowViews = A.playerViews, A.lootViews, A.windowViews
    local actual, pretend, floor = view(box(2, 1)), view(box(2, 1)), view(box(2, 1))
    local demo = {getInventory = function() return pretend.container end}
    KnoxScreen = {instance = {loot = {containers = {{container = actual.container}}}}}
    KnoxNewsLive, A.newsViews = {live = true, player = demo}, {pretend, floor}
    A.playerViews, A.lootViews, A.windowViews = function() return {actual} end, function() return {actual} end, function() return {actual} end
    local views = A.allViews()
    check("news: only a copy of the grids of this post", views ~= A.newsViews and #views == 2 and views[1] == pretend and views[2] == floor)
    check("news: demo can reach its floor, not the actual shelf", A.isReachable(floor.container, demo) and not A.isReachable(actual.container, demo))
    check("news: real actor remains separate", A.isReachable(actual.container, p) and not A.isReachable(floor.container, p))
    A.playerViews, A.lootViews, A.windowViews = oldPlayerViews, oldLootViews, oldWindowViews
    KnoxScreen, KnoxNewsLive, A.newsViews = oldScreen, oldPost, oldViews
end

print("transfers: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("transfer regressions") end
