-- Real grid click handlers, selection, search and drag checks after transfers.lua.
-- A remote move can arrive while a button is held (MP audit, 2026-12-30).
local S, D, V, Sel = KnoxSearch, KnoxDrag, KnoxGridView, KnoxSelect
local pass, counter, now, known, mp = 0, 0, 2000, {}, true
local function check(name, ok)
    if not ok then error("search click: " .. name) end
    pass = pass + 1
end
function getTimestampMs() return now end
function KnoxTheme.switch(id) return id == "search" end
function KnoxTheme.look() return 100 end
KnoxTheme.cell = 40
KnoxSearchSound = {stop = function() end}
KnoxNet = {mp = function() return mp end, ready = true,
    isKnown = function(it) return known[it] end, setKnown = function(it) known[it] = true end}
KnoxLootPanel = {canMark = function(c) return c.search end, isSeen = function() return false end}
local function box(name)
    local c = {list = {}, name = name}
    KnoxGrid.fixedSize[c] = {cols = 6, rows = 4}
    function c:getType() return self.name end
    function c:getCapacity() return 0 end
    function c:getContainingItem() return self.owner end
    function c:getParent() end
    function c:isInCharacterInventory() return false end
    function c:getItems() return self.list end
    function c.list:size() return #self end
    function c.list:get(i) return self[i + 1] end
    return c
end
local function item(name, c)
    counter = counter + 1
    local it = {ft = name, id = counter, c = c, data = {}, w = 1, h = 1}
    function it:getID() return self.id end
    function it:getContainer() return self.c end
    function it:getFullType() return self.ft end
    function it:getName() return self.ft end
    function it:getDisplayCategory() return "Item" end
    function it:getModData() return self.data end
    function it:hasModData() return true end
    function it:getMaxAmmo() return 0 end
    function it:getUnequippedWeight() return 0.1 end
    function it:isHidden() return false end
    function it:isEquipped() return false end
    function it:getAttachedSlot() return -1 end
    function it:getInventory() return self.inv end
    function it:getWorldItem() return self.world end
    table.insert(c.list, it)
    return it
end

local mods, menu, used, opened, v, mx = "", nil, nil, nil, nil, 0
local bindings = {rmb = "menu", ["ctrl+lmb"] = "select", lmb2 = "open"}
KnoxControls = {mods = function() return mods end, actionFor = function(_, k) return bindings[k] end}
KnoxContainerWindow = {list = {}, toggle = function(it) opened = it end}
ISInventoryPaneContextMenu = {createMenu = function(n, inv, items) menu = items end}
function getPlayerInventory()
    return {inventoryPane = {doContextualDblClick = function(_, it) used = it end}}
end
function getMouseX() return mx end
function KnoxActions.allViews() return {v} end
local function view(c)
    Sel.clear()
    S.leave()
    now, used, menu, opened = now + 500, nil, nil, nil
    v = setmetatable({container = c, playerNum = 0, x = 0, y = 0}, {__index = V})
    function v:setWidth() end
    function v:setHeight() end
    function v:isMouseOver() return true end
    function v:cellUnderMouse() return self.cx, self.cy end
    function v:getMouseX() return 0 end
    function v:getMouseY() return 0 end
    function v:getAbsoluteX() return 0 end
    function v:getAbsoluteY() return 0 end
    v:rebuild()
end
local function point(it)
    for _, e in ipairs(v.layout.placed) do
        if e.item == it then v.cx, v.cy = e.x, e.y return e end
    end
    error("no tile for " .. it.ft)
end
local function down(it, keys)
    mods = keys or ""
    point(it)
    now = now + 10
    v:onMouseDown(0, 0)
end
local function up() v:onMouseUp(0, 0) end
local function click(it, keys) down(it, keys) up() end

local c = box("shelf")
c.search = true
local a, b = item("Pins", c), item("Pencil", c)
item("Camera", c)
S.markKnown(a)
S.markKnown(b)
view(c)
check("search started", S.begin(c, v.layout))
click(a, "ctrl+")
click(b, "ctrl+")
check("Ctrl selects both known tiles", Sel.items[a] and Sel.items[b])
local extra = item("Pins", c)
v:rebuild()
local stack = point(a)
check("new stack member hides the known tile", #stack.items == 2 and S.isHidden(a, stack) and not v:entityUnderMouse())
point(b)
mods = ""
v:onRightMouseUp(0, 0)
check("the menu on the other tile excludes the hidden member", #menu == 1 and menu[1] == b)
Sel.clear()
click(b)
down(b)
table.remove(c.list, 2)
b.c = nil
v:rebuild()
up()
check("no native action after a remote take", not used)
S.markKnown(extra)
check("stack visible once the new item is known", not S.isHidden(a, stack))
down(a)
item("Pins", c)
v:rebuild()
up()
check("a changing stack cannot start a double click", not V.lastClicks[c])

for _, client in ipairs({true, false}) do
    mp = client
    local side = client and "MP" or "solo"
    local shelf = box("shelf")
    local one, two, three = item("Book", shelf), item("Book", shelf), item("Camera", shelf)
    view(shelf)
    click(one)
    check(side .. ": single click", not used)
    down(one)
    v:rebuild()
    up()
    check(side .. ": double click across an unchanged rebuild", used == one)
    used = nil
    click(one)
    table.remove(shelf.list, 1)
    one.c = nil
    v:rebuild()
    click(two)
    check(side .. ": second press on a different item of the same kind", used == two)
    used = nil
    click(two)
    click(three)
    now = now + 400
    click(three)
    check(side .. ": another kind or a late second press", not used)
    click(three, "ctrl+")
    click(three)
    check(side .. ": different modifiers", not used)
    now = now + 400
    click(two)
    down(two)
    two.c = nil
    up()
    check(side .. ": old grid still awaiting a rebuild", not used)
    down(two)
    mx, MOUSE.down[0] = 20, true
    v:onMouseMove(20, 0)
    check(side .. ": later drag on an absent item", not D.isActive())
    down(three)
    mx = mx + 20
    v:onMouseMove(20, 0)
    check(side .. ": a normal drag starts", D.isActive() and D.entity.item == three)
    D.cancel()
    MOUSE.down[0] = false

    local floor = box("floor")
    local book = item("Book", floor)
    view(floor)
    click(book)
    down(book)
    book.c, book.world = box("floor"), {}
    up()
    check(side .. ": a temporary floor list can change", used == book)
    used = nil
    click(book)
    down(book)
    book.world = nil
    up()
    check(side .. ": a vanished floor object cannot be used", not used)

    local outer, inner = box("bag"), box("inner")
    local pack = item("Pack", outer)
    pack.kind, pack.inv, inner.owner = "InventoryContainer", inner, pack
    view(outer)
    click(pack)
    click(pack)
    check(side .. ": double click opens a bag", opened == pack)
    local inside = item("Book", inner)
    view(inner)
    click(inside)
    click(inside)
    check(side .. ": item inside that bag", used == inside)
    used = nil
    local old, mouse = Knox, true
    Knox = {forPlayer = function(n) return n == 0 and mouse end}
    click(inside)
    down(inside)
    mouse = false
    up()
    check(side .. ": controller took over before mouse-up", not used)
    mouse = true
    click(inside)
    check(side .. ": first click after controller release", not used)
    click(inside)
    check(side .. ": mouse works again", used == inside)
    Knox = old
end
print("search_click: " .. pass .. " pass, 0 fail")
