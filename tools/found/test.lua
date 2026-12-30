-- Author's audit, 2026-12-30. Long searches, clipping and a second
-- player changing a container before the window's next update.
local W = KnoxFoundWindow
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name) end
end
local function open(s)
    if W.instance then W.instance:close() end
    W.toggle(s)
    return W.instance
end
local function at(w, g, e)
    local r = w:tileRect(g, e)
    return r[1] + 4, r[2] + 4
end
local take
local moveTiles = KnoxActions.moveTiles
KnoxActions.moveTiles = function(tiles) take = tiles end
KnoxActions.playerViews = function() return {} end
local function takeAll(w)
    take = nil
    local r = w:takeRect()
    w:onMouseDown(r[1] + 1, r[2] + 1)
    return take
end

local s = fixture()
for i = 1, 208 do addTile(LOOT, "key", 8, 1) end
local w = open(s)
local g = w.groups[1]
local rows = g.rows == 208
for i, e in ipairs(g.tiles) do
    if e.fx ~= 0 or e.fy ~= i - 1 then rows = false end
end
check("no overlap after row 201", rows)
check("read-only scan leaves game positions alone", not LOOT.wrote and not MINE.wrote and not LOOT.tiles[1].fx)
check("all reachable tiles are taken, even off-screen", #takeAll(w) == 208)
local icons = {}
ISInventoryItem.renderItemIcon = function(_, it) icons[it] = true end
w:onMouseWheel(80)
w.scroll = w.scroll + 15
local body = w:metrics().headerH + 1
local function visible()
    icons = {}
    w:prerender()
    local ok, top, bottom = true, nil, nil
    for _, e in ipairs(w.groups[1].tiles) do
        local r = w:tileRect(w.groups[1], e)
        local y1, y2 = r[2], r[2] + r[4]
        local shown = y2 > body and y1 < w:getHeight()
        if shown ~= (icons[e.item] == true) then ok = false end
        if shown and y1 < body then top = e end
        if shown and y2 > w:getHeight() then bottom = e end
    end
    return ok, top, bottom
end
local ok, top, bottom = visible()
check("draws exactly the visible part on scroll", ok)
local x = 14
check("partial tiles can be clicked at both edges", top and bottom and w:tileAt(x, body) == top
    and w:tileAt(x, w:getHeight() - 1) == bottom)
check("hidden tiles cannot be clicked", not w:tileAt(x, body - 1) and not w:tileAt(x, w:getHeight()))
check("hidden cards cannot accept a drop", not w:groupAt(x, body - 1) and not w:groupAt(x, w:getHeight()))
w:onRightMouseUp(x, w:getHeight() + 1)
check("right click outside the stencil", RIGHT == nil)
w:onMouseWheel(-34)
check("repeat scroll and gather", visible())
w:onMouseWheel(999)
check("end of a long list still drawn", visible() and icons[w.groups[1].tiles[208].item])
QUERY = "absent"
w:prerender()
check("old group expires without clicks", w.total == 0 and not w:tileAt(x, body + 15))
NOW = NOW + 100 w:prerender()
NOW = NOW + 100 w:prerender()
check("faded group released and scroll reset", #w.groups == 0 and w.scroll == 0)
QUERY = "key"
w:prerender()
check("repeated search", w.total == 208 and w.groups[1].rows == 208)
QUERY = nil w:prerender()
check("clear search closes results", not W.instance)

s = fixture()
local big = addTile(LOOT, "key", 13, 3)
local wide = addTile(LOOT, "key", 12, 9)
local odd = addTile(LOOT, "key", 3, 5)
odd.r = 1
for i = 1, 40 do addTile(LOOT, "key", i % 4 + 1, i % 3 + 1) end
w = open(s)
g = w.groups[1]
local byItem, cells, exact = {}, {}, true
-- Reference first fit, independent of the window's saved cursors.
for _, e in ipairs(g.tiles) do
    byItem[e.item] = e
    local px, py
    for y = 0, 100 do
        for xx = 0, 8 - e.fw do
            local free = true
            for a = y, y + e.fh - 1 do
                for b = xx, xx + e.fw - 1 do if cells[a * 8 + b] then free = false end end
            end
            if free then px, py = xx, y break end
        end
        if px then break end
    end
    if px ~= e.fx or py ~= e.fy then exact = false end
    for a = e.fy, e.fy + e.fh - 1 do
        for b = e.fx, e.fx + e.fw - 1 do cells[a * 8 + b] = true end
    end
end
check("first fit preserved for mixed footprints", exact)
check("wide item turned, extra-wide squeezed", byItem[big.item].fw == 3 and byItem[big.item].fh == 13
    and byItem[wide.item].fw == 8 and byItem[wide.item].fh == 12 and byItem[odd.item].fw == 5)
w:onMouseWheel(10)
check("very tall tile remains drawn when its top is clipped", visible() and icons[big.item])

s = fixture()
local all = addTile(LOOT, "door blue")
local matched = addTile(LOOT, "key rusty")
local hidden = addTile(LOOT, "key hidden")
hidden.item.unseen = true
local other = addTile(LOOT, "door green")
all.items = {all.item, matched.item, hidden.item, other.item}
LOOT.tiles = {all}
local cur = addTile(MINE, "key mine")
local locked = {container = newContainer(), name = "locked", locked = true}
addTile(locked.container, "key locked")
s.loot.containers[2] = locked
local outside = addTile(MINE, "key fake")
outside.item.hidden = true
MINE.tiles[2] = nil
check("closed count ignores game-hidden items", W.count(s) == 2)
w = open(s)
g = w.groups[1]
local e = g.tiles[1]
check("stack of names counts individual matches", w.total == 2 and W.count(s) == 2 and g.n == 1)
check("matching member is its own search tile", e.item == matched.item and #e.items == 1)
local list = takeAll(w)
check("take only visible exact matches from outside", list and #list == 1 and #list[1].items == 1
    and list[1].item == matched.item and cur.item.container == MINE)
check("original stack unchanged", #all.items == 4 and all.items[1] == all.item and all.items[2] == matched.item
    and all.items[3] == hidden.item and all.items[4] == other.item)
local xx, yy = at(w, g, e)
RIGHT = nil w:onRightMouseUp(xx, yy)
check("context menu only receives that match", RIGHT and RIGHT[1] == matched.item)
local sent
KnoxGrid.isStackable = function() return false end
KnoxDrag.allowedIn = function() return true end
KnoxDrag.settle = function() return 0, 0, 0 end
KnoxDrag.moveTo = function(_, tile) sent = tile end
KnoxActions.allViews = function() return {} end
local destination = {{layout = {container = MINE, placed = {}, occupy = function() end}}}
matched.item.data.knoxLock = true
moveTiles(list, destination, PLAYER)
check("a locked member is not moved by Take", not sent)
matched.item.data.knoxLock = nil
KnoxNet = {mp = function() return true end, isLocked = function(it) return it == matched.item end}
moveTiles(list, destination, PLAYER)
check("the character's MP lock is honoured", not sent)
KnoxNet = nil
moveTiles(list, destination, PLAYER)
check("real move receives only the matching member", sent and #sent.items == 1 and sent.item == matched.item)
check("unchanged source reuses a complete, read-only result", (function()
    w:rebuild() return w.groups[1] == g and w.groups[1].tiles[1] == e
end)())
hidden.item.unseen = false
w:rebuild()
check("a newly seen item invalidates the search tile", w.total == 3 and #w.groups[1].tiles[1].items == 2)
local old = w.groups[1].tiles[1]
other.item.name, all.items[3] = "key garden", other.item
all.items[4] = hidden.item
hidden.item.unseen = true
w:rebuild()
check("same count and leader, different members", w.total == 3 and old.items[2] == hidden.item
    and w.groups[1].tiles[1].items[2] == other.item)
local current = w.groups[1].tiles[1]
all.r, all.w, all.h = 1, 2, 4
w:rebuild()
check("a rotation updates real bounds", current ~= w.groups[1].tiles[1] and w.groups[1].tiles[1].fw == 4)
QUERY = "green"
check("no action on old results after typing", not takeAll(w))
QUERY = "key"
all.item.unseen, all.item.name = true, "key invisible"
w:rebuild()
check("unknown stack leader stays hidden", w.groups[1].tiles[1].item == matched.item and w.total == 3)

s = fixture()
local function bag(parent)
    local holder = addTile(parent, "bag").item
    holder.kind, holder.inventory = "InventoryContainer", newContainer("bag")
    holder.inventory.holder = holder
    return holder.inventory
end
local inner = bag(bag(LOOT))
local deep = addTile(inner, "key deep")
local tooDeep = bag(inner)
addTile(tooDeep, "key fourth")
check("same three levels as surrounding row count", W.count(s) == 1)
inner.holder.unseen = true
check("hidden bag also hides its contents", W.count(s) == 0)
inner.holder.unseen, inner.holder.equipped = false, true
check("worn bag is not walked a second time", W.count(s) == 0)
inner.holder.equipped, inner.holder.name = false, "key bag"
s.loot.containers[2] = s.loot.containers[1]
check("a matching bag and its contents counted once", W.count(s) == 2)
s.loot.containers[2], inner.holder.name = nil, "bag"
w = open(s)
check("reachable nested match", w.total == 1 and takeAll(w) and take[1].item == deep.item)
inner.holder.container = newContainer()
check("MP nested bag relocated", not takeAll(w))
local changed = s.loot.containers[1]
changed.container = newContainer()
w:rebuild()
check("old container cannot be used after replacement", w.total == 0 and not takeAll(w))

s = fixture()
local a = addTile(LOOT, "key")
w = open(s)
g = w.groups[1]
e = g.tiles[1]
xx, yy = at(w, g, e)
ACTION, RIGHT = "quickMove", nil
take = nil
w:onMouseDown(xx, yy)
a.item.container = newContainer()
w:onMouseUp(xx, yy)
w:onRightMouseUp(xx, yy)
check("MP item moved between down and up", not RIGHT and not take and not takeAll(w))
a.item.container = LOOT
w:onMouseDown(xx, yy)
s.loot.containers[1].locked = true
MX = 40 w:onMouseMove(40, 0)
check("MP root locked during drag", not KnoxDrag.isActive())
KnoxDrag.cancel()
s.loot.containers = {}
w:onRightMouseUp(xx, yy)
check("MP source disappeared", not RIGHT and not takeAll(w))
s.loot.containers = {{container = LOOT}}
KnoxGrid.pending[a.item] = {}
check("already moving never picked twice", not takeAll(w))
KnoxGrid.pending = {}
check("reachable again", takeAll(w) and take[1].item == a.item)
w:onMouseDown(xx, yy)
MX = 60 w:onMouseMove(20, 0)
check("drag records exact source", KnoxDrag.entity and KnoxDrag.entity.sourceContainer == LOOT)
a.item.container = newContainer()
check("MP item moved during drag", not KnoxDrag.canMove(KnoxDrag.entity, KnoxDrag.source))
a.item.container = LOOT
KnoxDrag.cancel()
PLAYER = nil RIGHT = nil
ok = pcall(function() w:onRightMouseUp(xx, yy) end)
check("player left while results were open", ok and not RIGHT)
print("DONE pass=" .. pass .. " fail=" .. fail)
if fail > 0 then error("found window regression") end
