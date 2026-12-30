-- Floating bag windows, 2026-12-30. Real B42 Kahlua, KnoxSearch, drag,
-- nested replacement and grid hit testing. The host, shapes and items are fixtures.
local C, S, D, T = KnoxContainerWindow, KnoxSearch, KnoxDrag, KnoxTheme
local host = W.setup()
local passed = 0
local function noViews()
    for _ in pairs(KnoxGrid.liveGrids) do return false end
    return true
end
local function check(ok, label)
    if not ok then error("window: " .. label) end
    passed = passed + 1
end
local function open(it)
    C.toggle(it, 0)
    local w = C.isOpen(it)
    check(w and w == C.active and w:getIsVisible(), "open " .. it.id)
    return w
end
local function finish()
    clock = clock + 1000
    for _, f in ipairs(Events.OnPreUIDraw.list) do f() end
end
local function tick()
    clock = clock + 100
    S.tick(nil, nil)
end
local function at(ui, x, y)
    MOUSE.x, MOUSE.y = ui:getAbsoluteX() + x, ui:getAbsoluteY() + y
end

-- Activity is ordered by the last click, including one in a grid. Closing
-- the foreground window resumes the search in the newly exposed one.
T.settings.search = "1"
local a, b, c = W.add(W.shelf, 1, true), W.add(W.shelf, 2, true), W.add(W.shelf, 3, true)
local bread, pouch, water = W.add(b.inv, 4), W.add(b.inv, 5, true), W.add(c.inv, 6)
local wa, wb, wc = open(a), open(b), open(c)
check(not wa.area and wa.view.parent == wa and wa:getHeight() == 149, "ordinary bag geometry")
check(wa.view:getX() == wa:centredX() and wa.view:getY() == T.pad + wa.headerH, "centred")
tick()
check(S.busy(c.inv) and S.isHidden(water) and S.isHidden(pouch), "search topmost")
C.toggle(pouch, 0)
check(not C.isOpen(pouch), "unsearched item cannot be opened")
wb.view:onMouseDown(0, 0)
C.updateAll()
tick()
check(C.active == wb and S.busy(b.inv) and S.isHidden(water), "activate behind")
tick() tick() tick()
check(S.isKnown(bread) and not S.isKnown(pouch), "first item found")
wa:activate()
C.updateAll()
tick()
wa:close()
tick()
check(C.active == wb and S.busy(b.inv) and S.isKnown(bread) and not S.isKnown(pouch), "return focus")
tick() tick() tick()
check(S.isKnown(pouch) and b.inv.seen and not S.isKnown(water), "resume search")
local wp = open(pouch)
wb:close()
C.updateAll()
check(C.isOpen(pouch) == wp, "closing a parent leaves reachable child open")
C.closeAll()
finish()
tick()
check(not C.active and #C.list == 0 and noViews() and not S.container, "close all")
T.settings.search = "0"

-- A small bag at the bottom right grows after switching to no limit.
local resize = open(a)
finish()
resize.view:setHeight(186)
resize:prerender()
resize:setX(host:getWidth() - resize:getWidth() - 8)
resize:setY(474)
local chosenX = resize:getX()
check(resize:getHeight() == 238, "before growth")
resize.view:setHeight(276)
resize:prerender()
check(resize:getY() == 384 and resize:getHeight() == 328 and resize:getX() == chosenX, "last row stays on screen")
resize.view:setWidth(610)
resize:prerender()
check(resize:getWidth() + resize:getX() == 1272 and resize:getY() == 384, "right edge stays on screen")
resize:setX(37)
resize:setY(53)
resize.view:setHeight(222)
resize:prerender()
check(resize:getX() == 37 and resize:getY() == 53, "keep manual placement")
resize:onMouseDown(14, 8)
resize.view:setHeight(1000)
resize:prerender()
check(resize:getX() == 37 and resize:getY() == 53 and resize.knoxMove, "do not move during drag")
resize:onMouseUp(14, 8)
resize:prerender()
check(resize:getX() == 37 and resize:getY() == 8, "clamp after release")
resize:close()
finish()

-- More rows than the screen. The same grid object and absolute coordinates
-- must survive changing height, dragging, clipping and scrolling both ways.
local big = W.add(W.pockets, 7, true)
big.inv.rows = 100
for i = 1, 600 do W.add(big.inv, 1000 + i) end
local win = open(big)
local v, area = win.view, win.area
check(area and v.parent == area and area.parent == win and area.scrollChildren, "scrolling parent")
check(win:getHeight() == host:getHeight() - 16 and win:getY() == 8, "window fits screen")
win:prerender()
check(not area:getIsVisible(), "hidden during unfold")
finish()
win:prerender()
check(area:getIsVisible(), "visible after unfold")
-- Exercise the real renderGrid and list keys. Stand in only for the Java
-- calls and for per-tile painting unrelated to visible rows.
do
    local writes, plays, first, last = 0, 0
    local function noop() end
    local paint = KnoxGridView.drawRectGrid
    KnoxGridView.drawRectGrid = noop
    KnoxGrid.useNow = {}
    v.updateLift, v.offerKinds, v.offerBattery, v.offerLoad = noop, noop, noop, noop
    v.updateTooltip, v.drawStackHints, v.isQuiet = noop, noop, function() return true end
    knoxListBegin = noop
    function knoxListEnd() return true end
    function knoxListDraw(ui, id)
        if id == v.tilesList.id then plays = plays + 1 end
        return 2
    end
    function knoxDrawTiles(ui, quiet, n)
        writes, first, last = writes + 1, quiet[1].item, quiet[n].item
    end
    at(win, 2, 2)
    v:render()
    v:render()
    check(writes == 1 and plays == 1 and first == big.inv[1] and last == big.inv[84], "first cached rows")
    check(KnoxThread.sourceRect(first) and not KnoxThread.sourceRect(big.inv[600]), "hide lower endpoint")
    v:onMouseWheel(100)
    v:render()
    v:render()
    check(writes == 2 and plays == 2 and first == big.inv[517] and last == big.inv[600], "last cached rows")
    check(KnoxThread.sourceRect(last) and not KnoxThread.sourceRect(big.inv[1]), "hide upper endpoint")
    v:onMouseWheel(-100)
    v:render()
    check(writes == 3 and first == big.inv[1], "scroll back")
    knoxDrawTiles, knoxListDraw, knoxListBegin, knoxListEnd = nil, nil, nil, nil
    KnoxGridView.drawRectGrid = paint
    T.releaseLists()
end
local top = area:getAbsoluteY()
local x0, y0 = win:getAbsoluteX(), win:getAbsoluteY()
at(area, 20, 20)
check(v:entityUnderMouse().item == big.inv[1], "first item")
v:onMouseWheel(-1)
check(area:getYScroll() == 0, "upper clamp")
KnoxSelect.band = {windowCount = 1}
v:onMouseWheel(1)
check(area:getYScroll() == -T.cell and not KnoxSelect.band.windowCount, "one row and refresh selection")
KnoxSelect.band = nil
check(v:entityUnderMouse().item == big.inv[7] and v:getAbsoluteY() == top - T.cell, "hit after scrolling")
local start, stop = v:visibleRows()
check(start == 1 and stop == 1 + math.ceil(area:getHeight() / T.cell), "row culling")
at(area, 20, -1)
check(not v:entityUnderMouse(), "cannot pick above")
at(area, 20, area:getHeight())
check(not v:entityUnderMouse(), "cannot pick below")
at(area, 20, 20)
v:onMouseDown(20, 20)
check(v.press and v.press.entity.item == big.inv[7] and C.active == win, "clicked item")
MOUSE.down[0] = true
MOUSE.y = MOUSE.y + 8
KnoxSelect.isSelected = function() return false end
v:onMouseMove(0, 8)
check(D.entity and D.entity.item == big.inv[7] and D.source == v, "grab scrolled item")
win:onMouseWheel(1000)
check(area:getYScroll() == area:getHeight() - v:getHeight(), "lower clamp")
at(area, T.cell * 5 + 24, area:getHeight() - 24)
local x, y = v:dropCell()
check(x == 5 and y == 99 and v:entityUnderMouse().item == big.inv[600], "last drop")
check(win:getAbsoluteX() == x0 and win:getAbsoluteY() == y0, "fixed header")
area:prerender()
check(area.stencils == 1, "clipped")
area:render()
check(area.stencils == 0 and D.entity.item == big.inv[7], "scroll preserves held item")
D.cancel()
MOUSE.down[0] = false
v.layout.placed[600] = nil
v:onMouseDown(0, 0)
check(host.band, "blank cell starts shared selection")
v:setHeight(800)
win:prerender()
check(win.area == area and area:getYScroll() == area:getHeight() - 800, "clamp after shrink")
v:setHeight(120)
win:prerender()
check(not win.area and v.parent == win and v:getY() == win.headerH + T.pad, "fit again")
v:setHeight(4801)
win:prerender()
check(win.area and win.area:getYScroll() == 0 and win.view == v, "grow again")
host:setHeight(640)
win:prerender()
check(win:getHeight() == 624, "host resized")
local count = 0
KnoxUISound.bag = function() count = count + 1 end
win:close()
win:close()
check(count == 1 and not C.isOpen(big), "single close")
local again = open(big)
finish()
check(C.isOpen(big) == again and KnoxGrid.liveGrids[big.inv] == again.view, "reopen before fold finishes")
C.closeAll()
finish()
local preview = C.newPreview(host, big)
preview.previewClip = {0, 0, 60, 60}
preview:prerender()
check(not preview.area and not preview:onMouseWheel(1) and not preview:onMouseDown(4, 4), "preview inert")
check(not C.active and not C.isOpen(big) and not preview.knoxMove and preview.stencils == 0, "preview isolated")

-- Replace a deeply nested world bag, even when B42 leaves old backlinks.
-- Preserve the exact held item, cancel a detached press and follow a move
-- from pockets to a shelf before the next packet arrives.
function isClient() return true end
local root = W.add(W.pockets, 8, true)
local inner = W.add(root.inv, 9, true)
local cell = W.add(inner.inv, 10)
local outer, innerWin = open(root), open(inner)
W.pockets.list[8], W.shelf.list[8], root.c = nil, root, W.shelf
C.updateAll()
check(outer.nestedRoot == W.shelf and innerWin.nestedRoot == W.shelf, "moved root")
local oldView = innerWin.view
oldView.press, oldView.pressPart = {}, {}
D.start(oldView.layout.placed[1], oldView, 0, 0)
KnoxSelect.items = {[cell] = true}
local root2 = W.add(W.shelf, 8, true)
local inner2 = W.add(root2.inv, 9, true)
local cell2 = W.add(inner2.inv, 10)
C.updateAll()
check(C.isOpen(inner2) == innerWin and C.isOpen(root2) == outer and #C.list == 2, "follow replacement")
check(not C.isOpen(inner) and not C.isOpen(root), "old index cleared")
check(D.source == oldView and D.entity.item == cell2 and KnoxSelect.items[cell2], "rebind held and selected")
check(oldView.container == inner2.inv and not oldView.press and not oldView.pressPart, "discard stale press")
W.shelf.list[8] = nil
C.updateAll()
check(not D.entity and #C.list == 0 and not C.active, "both removed during drag")
finish()
check(noViews(), "old grids released")
local held = open(c)
local tile = held.view.layout.placed[1]
held.view.press = {entity = tile}
D.start(tile, held.view, 0, 0)
W.add(c.inv, water.id)
C.updateAll()
check(C.isOpen(c) == held and not D.entity and not held.view.press, "same bag, item replaced")
host.loot.containers[1].locked = true
C.updateAll()
check(not C.isOpen(c), "locker became inaccessible")
host.loot.containers[1].locked = false
local last = open(a)
D.start({item = water, items = {water}}, {}, 0, 0, {{view = last.view}})
a.equipped = true
C.updateAll()
check(not C.isOpen(a) and not D.entity, "worn bag removes secondary drag source")
open(c)
function getSpecificPlayer() return {} end
C.updateAll()
check(not C.active and #C.list == 0, "actor changed")
print("Bag windows: " .. passed .. " pass, 0 fail")
