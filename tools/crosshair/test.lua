-- KnoxCrosshair.lua (Knox's panel in place of Viewpoint's at the crosshair) on the
-- game's Lua with tools/crosshair/stubs.lua. Author 2026-12-29, concept 5:
-- glance, inspect in a grid, wheel, transfer or use, nested bags, world
-- actions, transitions, key ownership and looking away.
local P = KnoxCrosshair
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info and (": " .. tostring(info)) or "")) end
end

local function frames(n, ms)
    for _ = 1, n do
        clock = clock + (ms or 16)
        DRAWN.begin()
        local ok, err = pcall(P.frame, UI)
        if not ok then error(err) end
        -- (every clip taken off by the frame's end: one left on cut away the keys - 2026-10-25)
        if STENCIL.level ~= 0 then STENCIL.left = STENCIL.left + 1 STENCIL.level = 0 end
    end
end
local function run(name, f)
    local ok, err = pcall(f)
    check(name, ok, err)
end
local function rowsOf(kind)
    local n = 0
    for _, r in ipairs(P.rows) do if r.kind == kind then n = n + 1 end end
    return n
end
local function chooseRow(pred)
    for i, r in ipairs(P.pick) do if pred(r) then P.sel = i return r end end
end
local function glance()
    if P.expanded then P.collapse() end
    frames(15)
end
local function reveal()
    if not P.expanded then
        VP.wheel = 1
        frames(15)
    end
end

-- a cupboard: three kinds of things (two apples), a bag with two things in it
local apple1, apple2, knife = item("Apple", 0.2), item("Apple", 0.2), item("Knife", 0.7)
local pencil = item("Pencil", 0.1)
local socks = item("Socks", 0.1)
local pack = bag("Backpack", {pencil, socks})
local cup = container({apple1, apple2, knife, pack}, "crate")

run("cupboard", function()
    VP.shown, VP.kind, VP.obj, VP.containers = true, 3, {}, jlist({cup})
    frames(30)
    check("owned", VP.owned == true and P.owned == true)
    check("visible", P.visible == true)
    check("rows by kind", rowsOf("item") == 3, rowsOf("item"))
    check("apples one row of two", (function()
        for _, r in ipairs(P.rows) do if r.name == "Apple" then return r.n == 2 and r.ntext ~= nil end end
    end)())
    check("count", P.count == 4, P.count)
    check("glance without a grid", not P.expanded and P.w == 335 and P.L.ph == 22 and P.L.viewH == 0, P.w)
    check("centred below the sight", math.abs(P.box.x + P.w * 0.5 - 960) <= 0.5 and P.box.y == 540 + 26, P.box.y)
    check("container icon", DRAWN.header == P.tex and DRAWN.headerSize == 20)
    check("known cupboard shows four things, not three stacks", DRAWN.plateColor == KnoxTheme.color.accent
        and DRAWN.plateNumber == "4" and not DRAWN.plateFrame)
    check("centred glance header", math.abs(DRAWN.headerX + DRAWN.plateRight - 1920) <= 1)
    check("inspect and take all", P.hintCount == 2 and P.shownLabels[1] == "IGUI_Knox_VPInspect"
        and P.shownLabels[2] == "IGUI_Knox_VPTakeAll", P.hintCount)
    check("no item frames", DRAWN.glows == 0)
    check("no contents at a glance", #DRAWN.icons == 0 and DRAWN.weights == 0)
    check("glance claims only take", VP.wants and not VP.places and not VP.uses)
    check("stencils paired", DRAWN.stencil == DRAWN.unstencil, DRAWN.stencil .. "/" .. DRAWN.unstencil)
    check("drawn", DRAWN.label > 0 and DRAWN.rect > 0)
end)

run("the owner's locks in a mixed stack", function()
    apple2.locked, knife.locked, pack.locked = true, true, true
    VP.pressed, GRABBED = 2, {}
    frames(2)
    check("take all leaves the locked apple and the locked rows", #GRABBED == 1 and GRABBED[1] == apple1)
    apple1.locked = true
    VP.pressed, GRABBED = 2, {}
    frames(2)
    check("take all leaves a fully locked container alone", #GRABBED == 0)
    apple1.locked, apple2.locked, knife.locked, pack.locked = nil, nil, nil, nil
end)

run("take all, inspect and collapse", function()
    VP.pressed, GRABBED = 2, {}
    frames(2)
    check("take all from the glance", #GRABBED == 4 and not P.expanded, #GRABBED)
    GRABBED, VP.pressed, VP.held = {}, 1, true
    knife.level = 0.45
    frames(20)
    VP.held = false
    frames(2)
    check("first take opens without grabbing", P.expanded and #GRABBED == 0 and P.hold == nil)
    check("centred expanded header without Esc", not DRAWN.esc
        and math.abs(DRAWN.headerX + DRAWN.plateRight - 1920) <= 1)
    check("one centred row", P.L.cols == 3 and P.L.first == 1 and P.L.last == 3 and P.L.viewH == 34 and P.L.H == 141)
    check("three icons and selected weight", #DRAWN.icons == 3 and DRAWN.weights == 1, DRAWN.weights)
    local cell = P.L.cells[1]
    check("32 px squares, 3 physical pixels on the frame", cell.w == 32 and cell.h == cell.w
        and DRAWN.icons[1].size == 27 and DRAWN.thickness == 3)
    check("category fills without item names on tiles", DRAWN.fills == 3 and not DRAWN.itemText and DRAWN.level == 0.45)
    check("take and all", P.hintCount == 2 and P.shownLabels[1] == "IGUI_Knox_VPTake"
        and P.shownLabels[2] == "IGUI_Knox_VPTakeAll", P.hintCount)
    local oldKeys = Keyboard
    Keyboard = {KEY_ESCAPE = 1}
    local panel = KnoxCrosshairLayer
    check("only Esc folds", not panel:isKeyConsumed(2))
    panel:onKeyRelease(1)
    check("key consumed after release before render", panel:isKeyConsumed(1) and P.expanded)
    frames(1)
    check("Esc returned to game after fold", not panel:isKeyConsumed(1))
    Keyboard = oldKeys
    check("escape returns to glance", not P.expanded and #DRAWN.icons == 0 and P.shownLabels[1] == "IGUI_Knox_VPInspect")
    check("no hidden key claims", not VP.uses and not VP.places)
end)

run("wheel", function()
    local first = P.sel
    VP.wheel = -1
    frames(15)
    check("first wheel reveals only", P.expanded and P.sel == first and #GRABBED == 0)
    local s0 = P.sel
    local start = DRAWN.selectedX
    VP.wheel = 1
    frames(1)
    check("wheel moves the choice", P.sel == math.min(s0 + 1, #P.pick), P.sel)
    local finish = P.box.x + P.L.cells[P.sel].x
    frames(4)
    check("one solid frame slides between slots", DRAWN.selectedFrames == 1
        and DRAWN.selectedX > start and DRAWN.selectedX < finish)
    VP.wheel = -10
    frames(1)
    check("a long reverse step stops at the first item", P.sel == 1)
    check("reverse in flight without snapping", DRAWN.selectedFrames == 1
        and DRAWN.selectedX > start and DRAWN.selectedX < finish)
    frames(12)
    check("selection lands on the first slot", DRAWN.selectedFrames == 1 and DRAWN.selectedX == start)
    VP.wheel = -1
    frames(3)
    check("no wrap on a short row", P.sel == 1 and #DRAWN.edges == 0)
end)

local function checkEdgeWrap(start)
    local last = P.box.x + P.L.cells[#P.pick].x
    local side = P.L.cells[1].w
    VP.wheel = -1
    frames(5)
    local leaving, entering = DRAWN.edges[1], DRAWN.edges[3]
    check("reverse wrap is clipped to the two outer edges", P.sel == #P.pick and DRAWN.selectedFrames == 0
        and #DRAWN.edges == 4 and leaving.x == start and entering.x + entering.w == last + side
        and leaving.w + entering.w == side)
    frames(7)
    check("back from first to last", P.sel == #P.pick and DRAWN.selectedX == P.box.x + P.L.cells[P.sel].x)
    VP.wheel = 1
    frames(5)
    leaving, entering = DRAWN.edges[1], DRAWN.edges[3]
    check("forward wrap goes right and enters left", P.sel == 1 and DRAWN.selectedFrames == 0
        and #DRAWN.edges == 4 and leaving.x + leaving.w == last + side and entering.x == start
        and leaving.w + entering.w == side)
    VP.wheel = -1
    frames(1)
    check("reverse mid-wrap keeps both parts visible", P.sel == #P.pick and #DRAWN.edges == 4
        and DRAWN.edges[1].x == start and DRAWN.edges[1].w >= entering.w and DRAWN.edges[1].w < side)
    VP.wheel = 1
    frames(12)
    check("forward from last to first", P.sel == 1 and DRAWN.selectedX == start and #GRABBED == 0)
end

run("surviving tiles slide with the list", function()
    local look, z = KnoxCrosshairLook, P.Z.look
    local a, b, c = {key = "a"}, {key = "b"}, {key = "c"}
    local p = {L = {}, pick = {a, b, c}, sel = 1, expanded = true, hintCount = 0}
    look.layout(p, z, 0, true)
    local L, cells = p.L, p.L.cells
    local centre, right = cells[2].x, cells[3].x
    p.pick = {{key = "b"}, {key = "c"}}
    look.layout(p, z, 10, true)
    check("identities survive a rebuild", cells[1].x == centre and cells[2].x == right)
    look.layout(p, z, 82, true)
    local mid = cells[2].x
    check("partial step with attached selection", mid < right and mid > right - (z.itemSide + z.two) / 2
        and L.frameX == cells[1].x and look.tileAt(L, z, mid + 10, cells[2].y + 10) == 2)
    p.pick = {c}
    look.layout(p, z, 83, true)
    check("rapid second take continues in place", cells[1].x == mid)
    look.layout(p, z, 240, true)
    check("last item centred", cells[1].x == centre and not cells[1].moveAt)
    p.pick = {a, b, c}
    look.layout(p, z, 250, false)
    check("no motion when disabled", cells[3].x == right and not cells[3].moveAt)
    p.pick = {a, b, c, {key = "d"}, {key = "e"}, {key = "f"}}
    look.layout(p, z, 300, false)
    local edge = cells[5].x
    table.remove(p.pick, 1)
    look.layout(p, z, 310, true)
    look.layout(p, z, 380, true)
    check("row break enters from the right", cells[5].x > edge and cells[5].y == cells[1].y
        and cells[5].opacity > 0 and cells[5].opacity < 1)
    p.expanded = false
    look.layout(p, z, 390, true)
    p.expanded = true
    look.layout(p, z, 400, true)
    check("no stale movement after folding", cells[5].x == edge and cells[5].opacity == 1)
    for i = 6, 11 do p.pick[i] = {key = i} end
    look.layout(p, z, 500, true)
    local top, bottom = cells[1].y, cells[6].y
    p.sel, L.wheelTo = 11, 11
    look.layout(p, z, 510, true)
    look.layout(p, z, 580, true)
    check("scrolling keeps the shared row", L.first == 6 and cells[1].y > top and cells[1].y < bottom)
    look.layout(p, z, 700, true)
    check("scroll settles on the selected item", cells[1].y == top and cells[6].y == bottom
        and L.frameY == bottom and cells[6].opacity == 1)
end)

run("inventory progress follows the queue, not the selection", function()
    local first, middle, last = DRAWN.icons[1], DRAWN.icons[2], DRAWN.icons[3]
    PENDING[apple2], PENDING[knife] = 0, 0.6
    VP.queue = {{item = knife, action = {}, delta = 0.6}}
    DRAWN.quads = 0
    frames(1)
    local icon = DRAWN.icons[3]
    local move, cell = DRAWN.move, P.L.cells[3]
    check("only the knife fills, over the whole square", DRAWN.quads == 0 and DRAWN.overlays == 1
        and move and move.frac == 0.6 and move.w == cell.w and move.h == cell.h
        and move.x == P.box.x + cell.x and move.y == P.box.y + P.L.lift + cell.y)
    check("moving and queued items fade like the grid", icon.it == knife and icon.a == 0.4
        and DRAWN.icons[1].a == 0.4 and DRAWN.icons[2].a == 1)
    check("both moving stacks have steady bright frames and shaking icons", DRAWN.transferFrames == 2
        and DRAWN.shakes == 2 and icon.x == last.x + 1 and icon.y == last.y - 1
        and DRAWN.icons[1].x == first.x + 1 and DRAWN.icons[2].x == middle.x)
    PENDING[apple2], PENDING[knife] = nil, nil
    VP.queue = {{item = apple2, action = {}, delta = 0.3}}
    frames(1)
    check("using one apple frames its stack at full opacity", DRAWN.use and DRAWN.use.frac == 0.3
        and DRAWN.use.x == P.box.x + P.L.cells[1].x and DRAWN.use.thickness == 3
        and DRAWN.icons[1].a == 1 and not DRAWN.move)
    check("only the stack in use shakes", DRAWN.shakes == 1 and DRAWN.icons[1].y == first.y - 1
        and DRAWN.icons[3].x == last.x)
    VP.queue = nil
    frames(1)
    check("cancel clears the fill and shake", DRAWN.overlays == 0 and DRAWN.quads == 0 and DRAWN.shakes == 0
        and DRAWN.transferFrames == 0 and DRAWN.icons[1].y == first.y)
end)

run("take one", function()
    GRABBED = {}
    chooseRow(function(r) return r.name == "Apple" end)
    VP.pressed = 1
    frames(2)
    check("one apple taken", #GRABBED == 1 and GRABBED[1].name == "Apple", #GRABBED)
end)

run("bag tap", function()
    GRABBED = {}
    chooseRow(function(r) return r.bag ~= nil end)
    VP.pressed, VP.held = 1, true
    frames(3)   -- 48 ms held
    VP.held = false
    frames(20)
    check("nothing taken", #GRABBED == 0, #GRABBED)
    check("bag open", P.bags[pack] and P.bags[pack].to == true and P.bags[pack].k == 1)
    local inner = 0
    for _, r in ipairs(P.rows) do if r.depth == 1 and r.kind == "item" then inner = inner + 1 end end
    check("its things in the list", inner == 2, inner)
    check("hint: fold", P.shownLabels[1] == "IGUI_Knox_VPFold", P.shownLabels[1])
end)

run("take all in the bag", function()
    GRABBED = {}
    chooseRow(function(r) return r.depth == 1 end)
    VP.pressed = 2
    frames(2)
    check("the bag's two things", #GRABBED == 2 and (GRABBED[1] == pencil or GRABBED[1] == socks), #GRABBED)
end)

run("bag tap folds", function()
    chooseRow(function(r) return r.bag ~= nil end)
    VP.pressed, VP.held = 1, true
    frames(2)
    VP.held = false
    frames(25)
    check("bag folded", P.bags[pack].to == false and P.bags[pack].k == 0)
    local inner = 0
    for _, r in ipairs(P.rows) do if r.depth == 1 then inner = inner + 1 end end
    check("its things gone from the list", inner == 0, inner)
end)

run("bag hold", function()
    DRAWN.quads = 0
    GRABBED = {}
    chooseRow(function(r) return r.bag ~= nil end)
    VP.pressed, VP.held = 1, true
    frames(14)   -- 224 ms > 180
    PENDING[pack], VP.queue = 0.35, {{item = pack, action = {}, delta = 0.35}}
    frames(1)
    check("hold uses the bag's cell only", DRAWN.quads == 0 and DRAWN.overlays == 1
        and DRAWN.move and DRAWN.move.frac == 0.35 and DRAWN.move.x == P.box.x + P.L.cells[P.sel].x)
    PENDING[pack], VP.queue = nil, nil
    check("bag taken", #GRABBED == 1 and GRABBED[1] == pack, #GRABBED)
    check("hint: take", P.shownLabels[1] == "IGUI_Knox_VPTake", P.shownLabels[1])
    VP.held = false
    frames(2)
    check("still closed", P.bags[pack] == nil or P.bags[pack].to == false)
end)

run("a thing gone folds away", function()
    cup.items = jlist({apple1, apple2, pack})   -- the knife taken
    frames(10)
    local leaving = false
    for _, r in ipairs(P.rows) do if r.name == "Knife" and r.leaveMs then leaving = true end end
    check("knife folding", leaving)
    frames(30)
    local still = false
    for _, r in ipairs(P.rows) do if r.name == "Knife" then still = true end end
    check("knife gone", not still)
    check("count 3", P.count == 3, P.count)
end)

local previousCrossed = KnoxCrossed
run("Crossed: mixed stack, single take and a wash in place", function()
    local marks = 0
    local tint = {r=0.48, g=0.115, b=0.095}
    KnoxCrossed = {
        mode = "SP", revision = 1, color = tint,
        tileRisk = function(it) return it.risk end,
        risk = function(it) return it.risk == true end,
        draw = function() marks = marks + 1 end,
    }
    local dirty, clean, spare = item("Coat"), item("Coat"), item("Coat")
    dirty.risk, clean.risk, spare.risk = true, false, false
    VP.obj, VP.containers = {}, jlist({container({dirty, clean, spare}, "crate")})
    frames(30)
    check("clean pair first", #P.pick == 2 and P.pick[1].n == 2 and not P.pick[1].crossed)
    check("marked coat separate", P.pick[2].item == dirty and DRAWN.tileColors[2] == tint and marks > 0)
    GRABBED = {}
    P.sel, VP.pressed = 1, 1
    frames(2)
    check("take from clean row", #GRABBED == 1 and GRABBED[1] == clean)
    dirty.risk, KnoxCrossed.revision = false, 2
    frames(10)
    check("fading row cannot be selected", #P.pick == 1 and P.pick[1].n == 3)
    frames(30)
    marks = 0
    frames(2)
    check("wash clears the mark", rowsOf("item") == 1 and marks == 0)
    spare.risk, KnoxCrossed.revision = true, 3
    frames(30)
    check("last copy gains the mark", #P.pick == 2 and P.pick[2].item == spare and marks > 0)
end)
KnoxCrossed = previousCrossed

run("the sixth choice enables wrapping", function()
    local things = {}
    for i = 1, 6 do things[i] = item("Tile " .. i) end
    VP.obj, VP.containers, VP.actions, GRABBED = {}, jlist({container(things)}), {}, {}
    frames(30)
    reveal()
    checkEdgeWrap(DRAWN.selectedX)
    table.remove(things)
    frames(20)
    VP.wheel = -1
    frames(3)
    check("five choices stop at the start", #P.pick == 5 and P.sel == 1 and not P.L.wrapK)
    VP.wheel = 11
    frames(12)
    check("five choices stop at the end", P.sel == 5 and not P.L.wrapK)
end)

run("long grid scrolls", function()
    local many = {}
    for i = 1, 30 do table.insert(many, item("Thing " .. string.format("%02d", i), 0.1)) end
    VP.obj, VP.containers = {}, jlist({container(many, "shelf")})
    frames(40)
    reveal()
    check("two rows of five", P.L.cols == 5 and P.L.viewH == 68 and P.L.H == 175, P.L.H)
    check("first ten in view", P.L.first == 1 and P.L.last == 10 and #DRAWN.icons == 10, #DRAWN.icons)
    local x, y = P.box.x, P.box.y
    local left, right, lower = DRAWN.icons[1], DRAWN.icons[5], DRAWN.icons[6]
    check("icon layout", left.y < lower.y and left.x < right.x and math.abs(left.x - lower.x) <= 2)
    VP.wheel = 4
    frames(12)
    VP.wheel = 1
    frames(5)
    check("selection slides across rows", P.sel == 6 and DRAWN.selectedFrames == 1
        and DRAWN.selectedY > y + P.L.cells[5].y and DRAWN.selectedY < y + P.L.cells[6].y)
    VP.wheel = 15
    frames(40)
    check("selection stays visible", P.sel == 21 and P.L.first <= P.sel and P.L.last >= P.sel and P.L.first > 1, P.sel)
    local dest = P.L.cells[P.sel - P.L.first + 1]
    check("selection lands in the visible row", DRAWN.selectedFrames == 1
        and DRAWN.selectedX == x + dest.x and DRAWN.selectedY == y + dest.y)
    check("scrolled one row at a time", (P.L.first - 1) % 5 == 0 and P.L.last - P.L.first == 9)
    check("no header movement on scroll", P.box.y == y and P.box.x == x)
    VP.wheel = 39
    frames(30)
    check("last item reachable", P.sel == 30 and P.L.last == 30 and P.L.first == 21 and #DRAWN.icons == 10)
    check("last visible icon belongs to last item", DRAWN.icons[10].it == P.pick[30].item)
    VP.wheel = 1
    frames(5)
    check("page wrap leaves the lower row and enters the upper row", #DRAWN.edges == 4
        and DRAWN.edges[1].y == y + P.L.cells[10].y and DRAWN.edges[3].y == y + P.L.cells[1].y)
    frames(7)
    check("wrap brings the first page back", P.sel == 1 and P.L.first == 1 and DRAWN.icons[1].it == P.pick[1].item)
    VP.wheel = -1
    frames(12)
    check("reverse wrap returns to the last page", P.sel == 30 and P.L.first == 21 and P.L.last == 30)
end)

run("sweep: no roll-up or stale input", function()
    local first, top = P.firstAt, P.box.y
    local mid = container({item("Skipped")}, "crate")
    VP.obj, VP.containers = {}, jlist({mid})
    frames(2)
    check("passing target held", P.pendingAt and P.chosen() == nil and not P.ghost)
    local nextBox = container({item("Apple"), item("New")}, "drawer")
    VP.obj, VP.containers = {}, jlist({nextBox})
    frames(6)
    -- Author, 2026-12-31. Keep the grid open, but fade each new target in.
    check("new target, same capture position", P.box.y == top and P.firstAt > first and not P.ghost)
    check("new grid fades in without folding", P.expanded and P.alpha > 0 and P.alpha < 1 and P.chosen() == nextBox and P.sel == 1)
    VP.obj, VP.containers, VP.wheel = {}, jlist({cup}), 1
    frames(1)
    check("wheel commits the new list once", P.chosen() == cup and P.sel == 2 and VP.wheel == 0)
    local target = item("Taken")
    VP.obj, VP.containers, VP.pressed, GRABBED = {}, jlist({container({target}, "shelf")}), 1, {}
    frames(1)
    check("take belongs to new list", #GRABBED == 1 and GRABBED[1] == target)
    frames(6)
    local prior = P.alpha
    VP.shown = false
    frames(3)
    check("brief gap inert", not P.visible and P.ghost and not P.chosen() and not VP.wants and not VP.places)
    VP.shown = true
    frames(1)
    check("same target resumes its opacity", P.expanded and prior > 0 and P.alpha == prior and not P.ghost)
    VP.shown = false
    frames(16)
    VP.shown = true
    frames(1)
    check("new visit starts fade", P.firstAt ~= first and P.alpha == 0)
    frames(1, 110)
    check("halfway through world fade", math.abs(P.alpha - 0.5) < 0.001)
    frames(1, 110)
    check("world fade completed at 220 ms", P.alpha == 1)
    check("long absence returns to glance", not P.expanded and P.shownLabels[1] == "IGUI_Knox_VPInspect")
end)

run("actions", function()
    local first, top = P.firstAt, P.box.y
    VP.obj, VP.loot, VP.containers = {}, false, jlist({})
    VP.actions = {{label = "Smash Window", on = true}, {label = "Open Window", on = true}, {label = "Close Curtains", on = false}}
    frames(30)
    check("actions get a fresh anchor", P.box.y == top and P.firstAt > first and P.alpha == 1 and not P.ghost)
    check("action-only heading and icon", P.w == 335 and P.L.ph == 22 and P.icon and DRAWN.header == P.icon)
    check("centred action heading without loot status", not DRAWN.plateNumber and not DRAWN.esc
        and math.abs(P.L.headLeft + P.L.headRight - P.w) <= 1)
    check("no item weight or count on window", DRAWN.weights == 0 and not DRAWN.empty)
    local order = {}
    for _, r in ipairs(P.rows) do table.insert(order, r.kind == "act" and r.name or r.kind) end
    check("dangerous last under a line", order[#order] == "Smash Window" and order[#order - 1] == "sep", table.concat(order, ","))
    check("off one available for inspection only", #P.pick == 3 and P.pick[P.sel].name == "Open Window", #P.pick)
    check("glance names its immediate action", not P.expanded and P.shownLabels[1] == "Open Window")
    VP.pressed = 1
    frames(2)
    check("action run", VP.ran[#VP.ran] == 1, VP.ran[#VP.ran])
    check("no extra step on a world action", not P.expanded and P.hintCount == 1 and P.shownLabels[1] == "Open Window", P.hintCount)
    -- (done: Viewpoint gathers them anew, as many as before - the row follows; 2026-10-29)
    VP.actions[2] = {label = "Close Window", on = true}
    VP.version = (VP.version or 0) + 1
    frames(10)
    local named = false
    for _, r in ipairs(P.rows) do if r.name == "Close Window" then named = true end end
    check("a renamed action shown", named)
    check("the choice stays on it", P.pick[P.sel] and P.pick[P.sel].name == "Close Window", P.pick[P.sel] and P.pick[P.sel].name)
    local ran = #VP.ran
    VP.wheel = 1
    frames(15)
    check("wheel reveals other actions", P.expanded and P.pick[P.sel].name == "Close Window" and #VP.ran == ran)
    chooseRow(function(r) return r.name == "Close Curtains" end)
    frames(2)
    check("disabled action owns no key", P.pick[P.sel].inspect and P.hintCount == 0 and not VP.wants)
    VP.pressed = 1
    frames(2)
    check("no execution while inspecting", #VP.ran == ran)
    glance()
end)

-- The first press while changing targets has to use the new list, even
-- when the meaning of that same key changes (the author, 2026-12-29).
run("door immediately replaces the window prompt", function()
    VP.obj, VP.actions = {}, {{label = "Open Door", on = true}}
    frames(1)
    check("no stale window action", not P.pendingAt and P.shownLabels[1] == "Open Door")
    VP.obj, VP.actions = {}, {{label = "Open Window", on = true}}
    frames(1)
    check("window on return", P.shownLabels[1] == "Open Window")
end)

run("mechanics requires deliberate selection", function()
    VP.obj, VP.actions = {}, {{label = "ContextMenu_VehicleMechanics", on = true}, {label = "Open Trunk", on = true}}
    frames(12)
    check("trunk before mechanics", P.shownLabels[1] == "Open Trunk" and P.pick[P.sel].index == 1)
    VP.obj, VP.actions = {}, {{label = "ContextMenu_VehicleMechanics", on = true}}
    frames(12)
    check("no automatic repair", P.sel == 0 and not VP.wants)
    reveal()
    check("still on the wheel", P.sel == 1 and P.pick[1].index == 0)
    glance()
end)

run("a bench offers rest, sleep stays on the wheel", function()
    VP.obj = {moveName = "Fancy Outdoors Bench"}
    VP.actions = {{label = "ContextMenu_Sleep", on = true}, {label = "ContextMenu_Rest", on = true}}
    frames(12)
    check("rest on the key", P.shownLabels[1] == "ContextMenu_Rest" and P.pick[P.sel].index == 1)
    local ran = #VP.ran
    VP.pressed = 1
    frames(2)
    check("rest uses its original index", #VP.ran == ran + 1 and VP.ran[ran + 1] == 1)
    reveal()
    VP.wheel = 1
    frames(3)
    check("sleep remains selectable", P.pick[P.sel].index == 0)
    VP.pressed = 1
    frames(2)
    check("sleep still works by choice", #VP.ran == ran + 2 and VP.ran[ran + 2] == 0)
    glance()
    check("fold back to rest", P.shownLabels[1] == "ContextMenu_Rest")
    VP.obj = {moveName = "Park Bench"}
    VP.actions[2].on = false
    frames(12)
    check("unavailable rest never defaults to sleep", P.sel == 0 and not VP.wants)
    VP.actions[2].on = true
    local props = {has = function(_, k) return k == "CustomName" end, get = function() return "Black Fancy Chair" end}
    VP.obj = {getProperties = function() return props end}
    frames(12)
    check("black fancy chair defaults to rest", P.shownLabels[1] == "ContextMenu_Rest" and P.pick[P.sel].index == 1)
    VP.pressed = 1
    frames(2)
    check("chair key performs rest", #VP.ran == ran + 3 and VP.ran[ran + 3] == 1)
    VP.obj = {moveName = "Black_Fancy_Chair"}
    VP.actions[2].on = false
    frames(12)
    check("chair never forces sleep when rest is disabled", P.sel == 0 and not VP.wants)
    VP.obj = {moveName = "Double Bed"}
    VP.actions[2].on = true
    frames(12)
    check("bed order unchanged", P.shownLabels[1] == "ContextMenu_Sleep" and P.pick[P.sel].index == 0)
end)

run("only beds default to sleep", function()
    local rest, sleep = {label = "ContextMenu_Rest", on = true}, {label = "ContextMenu_Sleep", on = true}
    VP.obj, VP.actions = {moveName = "Blue Comfy Couch"}, {sleep, rest}
    frames(15)
    check("couch defaults to rest", P.shownLabels[1] == rest.label and P.pick[P.sel].index == 1)
    reveal()
    local ran = #VP.ran
    VP.wheel = -1
    frames(3)
    check("first action stops at rest", P.pick[P.sel].index == 1 and #VP.ran == ran)
    VP.wheel = 1
    frames(3)
    check("sleep remains reachable", P.pick[P.sel].index == 0 and #VP.ran == ran)
    VP.wheel = 1
    frames(3)
    check("last action stops at sleep", P.pick[P.sel].index == 0 and #VP.ran == ran)
    glance()
    VP.obj, VP.actions = {moveName = "Mod Sofa"}, {sleep}
    frames(15)
    check("without rest no automatic sleep", P.sel == 0 and not VP.wants)
    reveal()
    VP.wheel = -3
    frames(3)
    check("one action remains selectable", P.sel == 1 and P.pick[1].index == 0 and #VP.ran == ran)
    glance()
    VP.obj, VP.actions = {moveName = "Bunk_Beds"}, {rest, sleep}
    frames(15)
    check("bunk beds prefer sleep regardless of source order", P.shownLabels[1] == sleep.label and P.pick[P.sel].index == 1)
end)

run("window to mixed container to door", function()
    local first, top, ran = P.firstAt, P.box.y, #VP.ran
    local book = item("Book")
    VP.obj, VP.loot, VP.containers = {}, true, jlist({container({book}, "shelf")})
    VP.actions, VP.pressed, GRABBED = {{label = "Disassemble", on = true}}, 1, {}
    frames(1)
    check("first press inspects mixed target", P.expanded and #VP.ran == ran and #GRABBED == 0)
    check("both kinds share a grid", rowsOf("item") == 1 and rowsOf("act") == 1 and #P.pick == 2)
    VP.wheel = 1
    frames(2)
    check("item to action", P.pick[P.sel].kind == "act" and #VP.ran == ran)
    VP.wheel = -1
    frames(2)
    check("action to item", P.pick[P.sel].item == book and #GRABBED == 0)
    VP.pressed = 1
    frames(2)
    check("second press takes only the book", #VP.ran == ran and #GRABBED == 1 and GRABBED[1] == book)
    VP.obj, VP.loot, VP.containers = {}, false, jlist({})
    VP.actions, VP.pressed = {{label = "Open Door", on = true}}, 1
    frames(2)
    check("door once, no extra transfer", #VP.ran == ran + 1 and VP.ran[ran + 1] == 0 and #GRABBED == 1)
    check("grid stays open as the door fades in", P.expanded and P.firstAt > first and P.alpha < 1 and not P.ghost)
    glance()
    check("same glance anchor", P.box.y == top)
end)

-- an open window: the take key tapped closes it, held climbs through (the author 2026-11-08)
run("window held climbs", function()
    local W0, VI0 = ISWorldObjectContextMenu, ViewpointInteract
    local W = {onOpenCloseWindow = function() end, onClimbThroughWindow = function() end, onSmashWindow = function() end}
    ISWorldObjectContextMenu = W
    ViewpointInteract = {actions = {{fn = W.onSmashWindow}, {fn = W.onOpenCloseWindow}, {fn = W.onClimbThroughWindow}}}
    VP.obj, VP.loot, VP.containers = {}, false, jlist({})
    VP.actions = {{label = "Smash Window", on = true}, {label = "Close Window", on = true}, {label = "Climb through", on = true}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    chooseRow(function(r) return r.name == "Close Window" end)
    local n0 = #VP.ran
    VP.pressed, VP.held = 1, true
    frames(3)   -- 48 ms
    check("nothing run while held", #VP.ran == n0, #VP.ran - n0)
    VP.held = false
    frames(2)
    check("tap: closed", #VP.ran == n0 + 1 and VP.ran[#VP.ran] == 1, VP.ran[#VP.ran])
    VP.pressed, VP.held = 1, true
    frames(14)   -- 224 ms > 180
    check("held: climbed", #VP.ran == n0 + 2 and VP.ran[#VP.ran] == 2, VP.ran[#VP.ran])
    VP.held = false
    frames(2)
    check("let go: nothing more", #VP.ran == n0 + 2, #VP.ran - n0)
    ISWorldObjectContextMenu, ViewpointInteract = W0, VI0
end)

-- a locked door: Viewpoint's "[Locked]" off the name, a lock and "LOCKED" at the right (2026-10-29)
RATTLED = 0
local door = {classes = {IsoDoor = true}, ToggleDoor = function() RATTLED = RATTLED + 1 end}
run("locked door", function()
    VP.obj, VP.loot, VP.locked, VP.containers = door, false, false, jlist({})
    VP.actions = {{label = "Open Door [EC_Locked]", on = false}, {label = "Enter Vehicle [EC_Locked]", on = true}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    local names, locked = {}, 0
    for _, r in ipairs(P.rows) do
        if r.kind == "act" then table.insert(names, r.name) if r.locked then locked = locked + 1 end end
    end
    check("names without the tail", names[1] == "Open Door" and names[2] == "Enter Vehicle", table.concat(names, ","))
    check("both locked", locked == 2, locked)
    -- (a locked one chosen first, not what comes after it - "Disassemble" was: the author, 2026-10-29)
    check("the locked one chosen", #P.pick == 2 and P.pick[P.sel].name == "Open Door", #P.pick)
    local ran0 = #VP.ran
    VP.pressed = 1
    frames(2)
    check("the door tried", RATTLED == 1 and #VP.ran == ran0, RATTLED)
    check("drawn", DRAWN.label > 0)
end)

-- A single group can be the default action. The first F must open both
-- levels without running a child.
run("glance on a group", function()
    local ran = #VP.ran
    VP.obj, VP.actions = {}, {{label = "Wash: Yourself", on = true}, {label = "Wash: Coat", on = true}}
    frames(20)
    glance()
    VP.pressed = 1
    frames(25)
    check("group opens its grid", P.expanded and #P.pick == 3 and P.pick[2].name == "Yourself")
    check("action squares like items", P.L.viewH == 34 and P.L.cells[2].w == 32 and P.L.cells[2].h == 32
        and DRAWN.thickness == 3 and not DRAWN.actionText)
    check("same solid selection on actions", DRAWN.selectedFrames == 1
        and DRAWN.selectedX == P.box.x + P.L.cells[P.sel].x)
    check("opening a group executes no child", #VP.ran == ran)
    VP.actions[1].p = 0.45
    frames(1)
    check("wash uses the inventory action fill", DRAWN.use and DRAWN.use.frac == 0.45
        and DRAWN.use.thickness == 3 and not DRAWN.move)
    VP.bar.visible, VP.bar.y = true, 605
    VP.beforeBar()
    check("world action above the sight and panel", VP.bar.y + 30 < 540 and VP.bar.y + 30 < P.box.y)
    VP.bar.visible = false
    VP.beforeBar()
end)

-- The actions in the right-click menu's groups: a submenu opens one
-- shared grid, with the thing washed as its picture.
local shirt = item("T-Shirt", 0.2)
shirt.classes.InventoryItem = true
local function names()
    local out = {}
    for _, r in ipairs(P.rows) do
        table.insert(out, (r.kind == "act" or r.kind == "label") and (r.name or r.text) or r.kind)
    end
    return table.concat(out, ",")
end
local function rowNamed(n)
    for _, r in ipairs(P.rows) do if r.name == n then return r end end
end

run("wash only what the current water supply covers", function()
    local world, menu, wash, vi = ISWorldObjectContextMenu, ISContextMenu, ISWashClothing, ViewpointInteract
    local function clothing() end
    local function stand() end
    ISWorldObjectContextMenu, ISContextMenu = {onWashClothing = clothing}, {onGetUpAndThen = stand}
    ISWashClothing = {GetRequiredWater = function(it) return it.cost end}
    local water = 5
    local sink = {getFluidAmount = function() return water end}
    local gloves, coat = item("Gloves"), item("Coat")
    gloves.cost, coat.cost = 5, 6
    VP.obj, VP.loot, VP.locked, VP.containers = {}, false, false, jlist({})
    VP.actions = {{label = "Drink", on = true}, {label = "Wash: All", on = true},
        {label = "Wash: Yourself", on = true}, {label = "Wash: Coat", on = true},
        {label = "Wash: Socks", on = false}, {label = "Wash: Gloves", on = true}}
    ViewpointInteract = {actions = {{},
        {fn = clothing, args = {{}, sink, {}, {gloves, coat}}}, {},
        {fn = stand, args = {{}, clothing, {}, sink, {}, nil, coat, n = 7}}, {},
        {fn = clothing, args = {{}, sink, {}, nil, gloves, n = 5}}}}
    frames(25)
    local group = rowNamed("Wash")
    check("exact amount and original action index", group and #group.kids == 2
        and group.kids[1].name == "Yourself" and group.kids[2].index == 5)
    water, VP.version = 6, (VP.version or 0) + 1
    frames(15)
    group = rowNamed("Wash")
    check("enough for either item but not both", group and #group.kids == 3 and group.kids[2].name == "Coat")
    water, VP.version = 11, VP.version + 1
    frames(15)
    group = rowNamed("Wash")
    check("batch fits exactly", group and #group.kids == 4 and group.kids[1].name == "All")
    water, VP.version, VP.actions[3].on = 5, VP.version + 1, false
    frames(15)
    group = rowNamed("Wash")
    check("one remaining option keeps its group", group and group.grp and #group.kids == 1 and group.kids[1].index == 5)
    water, VP.version = 3, VP.version + 1
    frames(15)
    check("no empty wash group", #P.pick == 1 and P.pick[1].name == "Drink")
    ISWorldObjectContextMenu, ISContextMenu, ISWashClothing, ViewpointInteract = world, menu, wash, vi
end)

-- Outside Wash, disabled options are still readable with the wheel.
run("a list with grey rows", function()
    VP.obj, VP.loot, VP.locked, VP.containers = {}, false, false, jlist({})
    VP.actions = {{label = "Drink", on = true}, {label = "Fill: Jug", on = true}, {label = "Fill: All", on = false}}
    for i = 1, 7 do table.insert(VP.actions, {label = "Fill: Bottle " .. i, on = false}) end
    table.insert(VP.actions, {label = "Wash: Shirt", on = true})
    ViewpointInteract = {actions = {}}
    VP.version = (VP.version or 0) + 1
    P.groups = {}
    frames(30)
    local function find(name)
        for _, r in ipairs(P.rows) do if r.name == name then return r end end
    end
    chooseRow(function(r) return r.name == "Fill" end)
    frames(2)
    VP.pressed = 1
    frames(30)
    local before = #VP.ran
    chooseRow(function(r) return r.name == "Jug" end)
    frames(2)
    VP.wheel = 1
    frames(3)
    check("the wheel stops on a grey row", P.pick[P.sel] and P.pick[P.sel].name == "All", P.pick[P.sel] and P.pick[P.sel].name)
    check("no key for it", P.hintCount == 0, P.hintCount)
    VP.pressed = 1
    frames(3)
    check("a grey row runs nothing", #VP.ran == before, #VP.ran)
    VP.wheel = 7
    frames(10)
    local last = find("Bottle 7")
    check("the grid follows along them", P.pick[P.sel] == last and P.L.first <= P.sel and P.L.last >= P.sel,
        P.pick[P.sel] and P.pick[P.sel].name)
    VP.wheel = 1
    frames(3)
    check("past its end: the rows below", P.pick[P.sel] and P.pick[P.sel].name == "Wash: Shirt", P.pick[P.sel] and P.pick[P.sel].name)
    -- Removing the jug does not lose the selection.
    chooseRow(function(r) return r.name == "Bottle 3" end)
    frames(2)
    table.remove(VP.actions, 2)
    VP.version = VP.version + 1
    frames(10)
    check("the choice stays by its name", P.pick[P.sel] and P.pick[P.sel].name == "Bottle 3", P.pick[P.sel] and P.pick[P.sel].name)
    -- all of a list grey: it still opens, to be read
    VP.actions = {{label = "Drink", on = true}, {label = "Fill: A", on = false}, {label = "Fill: B", on = false}}
    VP.version = VP.version + 1
    P.groups = {}
    frames(30)
    check("a grey list can be chosen", chooseRow(function(r) return r.name == "Fill" end) ~= nil)
    frames(2)
    VP.pressed = 1
    frames(30)
    check("and opens", find("A") ~= nil and not find("A").closing)
    P.groups = {}
end)

-- what is being done, when the row only queues a wait for getting up (a sink's washing:
-- the real action comes when the wait ends; a player's report, 2026-11-05)
run("the row of what is being done", function()
    local Q = {queue = {}}
    local saved = ISTimedActionQueue.getTimedActionQueue
    local savedRun, savedLabel, savedProgress = knoxVpPanelRun, knoxVpPanelActionLabel, knoxVpPanelActionProgress
    ISTimedActionQueue.getTimedActionQueue = function() return Q end
    local labels = {[0] = "Wash: Yourself", [1] = "Wash: All"}
    knoxVpPanelActionLabel = function(i) return labels[i] end
    knoxVpPanelActionProgress = function() return 0.99 end
    local function action(d) return {action = {getJobDelta = function() return d end}} end
    local real = {[0] = action(0.25), [1] = action(0.5)}
    knoxVpPanelRun = function(i)
        table.insert(Q.queue, {action = {getJobDelta = function() return 0 end},
            onCompleteFunc = function() table.insert(Q.queue, real[i]) end})
    end
    local L = P.LIVE
    L.run(0)
    L.run(1)
    check("the first wait: its row", L.actionProgress(0) > 0 and L.actionProgress(1) == 0)
    local wait = table.remove(Q.queue, 1)
    wait.onCompleteFunc()
    wait = table.remove(Q.queue, 1)
    wait.onCompleteFunc()
    check("two real ones in the queue", #Q.queue == 2 and Q.queue[1] == real[0], #Q.queue)
    check("the first real one: the first row", L.actionProgress(0) == 0.25 and L.actionProgress(1) == 0, L.actionProgress(0))
    table.remove(Q.queue, 1)
    check("then the second", L.actionProgress(1) == 0.5 and L.actionProgress(0) == 0, L.actionProgress(1))
    local other = {item = knife, action = {}, delta = 0.75}
    Q.queue = {other}
    L.run(0)
    check("running a sink action does not claim an earlier inventory action",
        L.currentItem() == knife and not other.knoxPanelLabel)
    ISTimedActionQueue.getTimedActionQueue = saved
    knoxVpPanelRun, knoxVpPanelActionLabel, knoxVpPanelActionProgress = savedRun, savedLabel, savedProgress
end)

run("groups", function()
    VP.obj, VP.loot, VP.locked, VP.containers = {}, false, false, jlist({})
    VP.actions = {{label = "Drink", on = true}, {label = "Wash: Yourself", on = true}, {label = "Wash: T-Shirt", on = true}}
    for i = 1, 6 do table.insert(VP.actions, {label = "Wash: Socks " .. i, on = true}) end
    for _, a in ipairs({"Fill: Bottle", "Disassemble", "Mod A", "Mod B: X", "Mod B: Y", "Smash Window"}) do
        table.insert(VP.actions, {label = a, on = true})
    end
    ViewpointInteract = {actions = {}}
    ViewpointInteract.actions[3] = {args = {n = 2, PLAYER, shirt}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    check("grouped as the menu", names() == "IGUI_Knox_MenuUse,Drink,Wash,Fill: Bottle,IGUI_Knox_MenuBuild,Disassemble,"
        .. "sep,IGUI_Knox_MenuOther,sep,Smash Window", names())
    local wash = rowNamed("Wash")
    check("a group row", wash and wash.grp ~= nil and #wash.kids == 8)
    chooseRow(function(r) return r == wash end)
    frames(2)
    check("hint: unfold", P.shownLabels[1] == "IGUI_Knox_VPUnfold", P.shownLabels[1])
    local ran0 = #VP.ran
    VP.pressed = 1
    frames(30)
    check("nothing run", #VP.ran == ran0, #VP.ran - ran0)
    local kids, shown = 0, 0
    for _, r in ipairs(P.rows) do
        if r.parent == wash.key and r.kind == "act" then kids = kids + 1 end
    end
    for i = P.L.first, P.L.last do
        if P.pick[i].parent == wash.key then shown = shown + 1 end
    end
    check("unfolded", kids == 8, kids)
    check("children use the same grid", shown > 0 and shown <= 8, shown)
    check("no second viewport", P.L.viewH == 2 * 34 and P.L.last - P.L.first == 9 and rowsOf("gstrip") == 0)
    check("hint: fold", P.shownLabels[1] == "IGUI_Knox_VPFold", P.shownLabels[1])
    check("own names", rowNamed("Yourself") ~= nil and rowNamed("Socks 6") ~= nil)
    check("own icon", rowNamed("Yourself").icon and rowNamed("Yourself").icon.path == "self")
    check("the thing's picture", rowNamed("T-Shirt").item == shirt and rowNamed("T-Shirt").icon == nil)
    -- down to the last: the window follows
    VP.wheel = 8
    frames(10)
    local last = rowNamed("Socks 6")
    check("last chosen", P.pick[P.sel] == last, P.pick[P.sel] and P.pick[P.sel].name)
    check("last child in view", P.L.first <= P.sel and P.sel <= P.L.last and P.L.last - P.L.first < 10, P.sel)
    VP.pressed = 1
    frames(2)
    check("its action run", VP.ran[#VP.ran] == last.index, VP.ran[#VP.ran])
    -- "Other": the rest (a sub menu's by their whole names)
    local other = rowNamed("IGUI_Knox_MenuOther")
    check("other's rows", other and #other.kids == 3 and other.kids[2].name == "Mod B: X")
    check("same width for groups", P.w == 335, P.w)
    check("stencils paired", DRAWN.stencil == DRAWN.unstencil, DRAWN.stencil .. "/" .. DRAWN.unstencil)
    -- folded back
    chooseRow(function(r) return r.name == "Wash" end)
    VP.pressed = 1
    frames(30)
    local left = 0
    for _, r in ipairs(P.rows) do if r.parent == wash.key then left = left + 1 end end
    check("folded", left == 0, left)
    -- one group of the menu's: no titles
    VP.actions = {{label = "Drink", on = true}, {label = "Wash: A", on = true}, {label = "Wash: B", on = true}}
    VP.version = VP.version + 1
    frames(30)
    check("no titles with one group", names() == "Drink,Wash", names())
    ViewpointInteract = nil
end)

-- Viewpoint's first one on top (the author, 2026-10-29: a car - first it is got into; locked,
-- the window to smash right under it; its doors under "Other")
run("car", function()
    VP.obj, VP.loot, VP.locked, VP.containers = {}, false, false, jlist({})
    VP.actions = {{label = "Enter Vehicle [EC_Locked]", on = true}, {label = "Open Door [EC_Locked]", on = true},
                  {label = "Vehicle Mechanics", on = true}, {label = "Smash Window", on = true}}
    ViewpointInteract = {actions = {{first = true}, {fn = ISVehicleMenu.onOpenDoor}}}
    VP.version = (VP.version or 0) + 1
    VP.ran = {}
    frames(30)
    check("enter first, smash under it, the rest under Other",
        names() == "Enter Vehicle,Smash Window,sep,IGUI_Knox_MenuOther", names())
    check("enter chosen", P.pick[P.sel] and P.pick[P.sel].name == "Enter Vehicle")
    local other = rowNamed("IGUI_Knox_MenuOther")
    check("the door in Other", other and other.kids and other.kids[1].name == "Open Door")
    VP.pressed = 1
    frames(2)
    check("enter run (the game says it's locked)", VP.ran[1] == 0, VP.ran[1])
    -- unlocked: smash at the bottom again
    VP.actions[1].label, VP.actions[2].label = "Enter Vehicle", "Open Door"
    VP.version = VP.version + 1
    frames(30)
    check("smash at the bottom", names() == "Enter Vehicle,sep,IGUI_Knox_MenuOther,sep,Smash Window", names())
    ViewpointInteract = nil
end)

-- a TV: Viewpoint names the panel after its first sub menu ("Disassemble") and leaves that off
-- its option ("TV"): the header the TV's name, the row "Disassemble" (the author, 2026-10-29)
run("disassemble", function()
    VP.obj, VP.loot, VP.locked, VP.containers = {moveName = "TV"}, false, false, jlist({})
    VP.title = "Disassemble"
    VP.actions = {{label = "Set Up Device", on = true}, {label = "TV Premium", on = true}}
    ViewpointInteract = {actions = {{}, {group = "Disassemble", fn = ISDisassembleMenu.disassemble}}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    check("rows", names() == "IGUI_Knox_MenuBuild,Disassemble,sep,Set Up Device", names())
    check("header: the thing's name", P.title == "Named TV", P.title)
    -- what it needs, under it (the mockup vp_scrap_v1.html): can't be done - only what is missing
    local live = P.src.scrapNeeds
    P.src.scrapNeeds = function() return {{s = "Electrical 3/2", bad = false}, {s = "Screwdriver", bad = true}} end
    VP.actions[2].on = false
    VP.version = VP.version + 1
    frames(30)
    local row = rowNamed("Disassemble")
    check("only what is missing", row and row.req and #row.req == 1 and row.req[1].s == "IGUI_Knox_VPNeeds Screwdriver",
        row and row.req and row.req[1].s)
    local was = P.sel
    chooseRow(function(r) return r == row end)
    frames(3)
    check("missing tools inspectable", P.pick[P.sel] == row and not VP.wants and P.hintCount == 0)
    P.sel = was
    check("all shown", row and row.reqN == 1 and row.reqMore == nil)
    -- too many: "N more" after what fits
    P.src.scrapNeeds = function()
        local t = {}
        for k = 1, 6 do table.insert(t, {s = "Some long tool number " .. k, bad = true}) end
        return t
    end
    VP.version = VP.version + 1
    frames(30)
    row = rowNamed("Disassemble")
    check("the rest as more", row and row.reqN >= 1 and row.reqN < 6 and row.reqMore ~= nil and row.reqMoreBad, row and row.reqN)
    check("same width for requirements", P.w == 335, P.w)
    P.src.scrapNeeds = live
    -- the game's tooltip read: tools that would do instead are one need - the one the player has
    -- by its name (the author's radio: "Screwdriver · 3 more", 2026-10-29)
    local function c(r, g, b) return {r = r, g = g, b = b} end
    ISMoveableSpriteProps.bhc = {getR = function() return 1 end, getG = function() return 0 end, getB = function() return 0 end}
    local W, BAD = c(255, 255, 255), c(255, 0, 0)
    local function ln(a, ac, b, bc)
        return {{txt = a, r = ac.r, g = ac.g, b = ac.b}, b and {txt = b, r = bc.r, g = bc.g, b = bc.b} or nil}
    end
    local mine = {classes = {InventoryItem = true}, getDisplayName = function() return "My Screwdriver" end}
    local hasTool = mine
    local props = {getInfoPanelDescription = function()
        local okc = hasTool and W or BAD
        return {ln("IGUI_Name:", W, "TV", W), ln("IGUI_Skill:", W, "Electrical", W), ln("IGUI_Tool:", W, "Screwdriver", okc),
                ln("", W, "Spoon", okc), ln("", W, "Knife", okc), ln("- Items on the surface", BAD)}
    end, hasScrapTool = function() return hasTool end}
    ViewpointInteract = {actions = {{}, {args = {n = 2, PLAYER, {moveProps = props}}}}}
    local needs = live(1)
    local said = {}
    for _, p in ipairs(needs or {}) do table.insert(said, p.s .. (p.bad and "!" or "")) end
    check("alternatives one need, mine by its name", table.concat(said, ",") == "Electrical,My Screwdriver,Items on the surface!",
        table.concat(said, ","))
    hasTool = nil
    needs, said = live(1), {}
    for _, p in ipairs(needs or {}) do table.insert(said, p.s .. (p.bad and "!" or "")) end
    check("missing: the first of them", table.concat(said, ",") == "Electrical,Screwdriver!,Items on the surface!",
        table.concat(said, ","))
    ISMoveableSpriteProps.bhc = nil
    -- a TV's "Device Options": on top, chosen (the author, 2026-10-29)
    VP.actions = {{label = "Set Up Device", on = true}, {label = "TV Premium", on = true}}
    VP.actions[2].on = true
    ViewpointInteract = {actions = {{fn = ISRadioAndTvMenu.openTvPanel}, {group = "Disassemble", fn = ISDisassembleMenu.disassemble}}}
    VP.version = VP.version + 1
    frames(30)
    check("device options on top", names() == "Set Up Device,IGUI_Knox_MenuBuild,Disassemble", names())
    check("device options chosen", P.pick[P.sel] and P.pick[P.sel].name == "Set Up Device")
    -- a window: its own sub menu "Window" names the panel - not put back on its options
    -- ("Window: Close Window" - the author's screenshot, 2026-10-29)
    VP.obj = {moveName = "Window"}
    VP.title = "Window"
    VP.actions = {{label = "Close Window", on = true}, {label = "Climb Through", on = true}}
    ViewpointInteract = {actions = {{group = "Window", first = true}, {group = "Window"}}}
    VP.version = VP.version + 1
    frames(30)
    check("a window's rows by their own names", rowNamed("Close Window") ~= nil and rowNamed("Climb Through") ~= nil, names())
    check("header: the window's name", P.title == "Named Window", P.title)
    VP.title, ViewpointInteract = nil, nil
end)

run("a broken window with only the climb action", function()
    VP.title, VP.loot, VP.containers = "Window", false, jlist({})
    VP.actions = {{label = "Climb Through", on = true}}
    ViewpointInteract = {actions = {{group = "Window", first = true}}}
    local function aim(obj, title)
        VP.obj = obj
        VP.version = (VP.version or 0) + 1
        frames(25)
        check(title, P.title == title and P.pick[P.sel].index == 0, P.title)
    end
    aim({moveName = "Moveable object", classes = {IsoWindow = true}}, "ContextMenu_Window")
    aim({moveName = "Moveable object", isWindow = function() return true end}, "ContextMenu_Window")
    aim({moveName = "Scrapable object", classes = {IsoThumpable = true},
        isDoor = function() return false end, isWindow = function() return true end}, "ContextMenu_Window")
    aim({moveName = "Moveable object", classes = {IsoWindowFrame = true},
        hasWindow = function() return false end}, "ContextMenu_Windows_Frame")
    aim({moveName = "Shop Window", classes = {IsoWindow = true}}, "Named Shop Window")
    VP.title, ViewpointInteract = nil, nil
end)

run("a door's header is not the generic salvage name", function()
    VP.obj = {moveName = "Scrapable object", classes = {IsoDoor = true}}
    VP.title, VP.loot, VP.containers = "Disassemble", false, jlist({})
    VP.actions = {{label = "Open Door", on = true}, {label = "Door", on = true}}
    ViewpointInteract = {actions = {{first = true}, {group = "Disassemble", fn = ISDisassembleMenu.disassemble}}}
    VP.version = (VP.version or 0) + 1
    frames(25)
    check("door before salvage", P.title == "ContextMenu_Door_option" and P.pick[P.sel].index == 0)
    VP.obj = {moveName = "Scrapable object", classes = {IsoThumpable = true}, isDoor = function() return true end}
    VP.version = VP.version + 1
    frames(12)
    check("built doors too", P.title == "ContextMenu_Door_option")
    VP.obj = {moveName = "Oak Door", classes = {IsoDoor = true}}
    VP.version = VP.version + 1
    frames(12)
    check("named door kept", P.title == "Named Oak Door")
    VP.title, ViewpointInteract = nil, nil
end)

run("a door keeps its title when the submenu disappears", function()
    local props = {has = function() return true end,
        get = function(_, k) return k == "GroupName" and "White Window" or "Door" end}
    local openSprite = {getProperties = function() return props end}
    VP.obj = {classes = {IsoDoor = true}, moveName = "Scrapable object", getOpenSprite = function() return openSprite end}
    VP.title, VP.actions = "Door", {{label = "Open Door", on = true}}
    ViewpointInteract = {actions = {{group = "Door", first = true}}}
    frames(25)
    check("closed title localized", P.title == "ContextMenu_Door_option", P.title)
    VP.obj.moveName, VP.title = "White Window Door", "White Window Door"
    VP.actions, ViewpointInteract = {{label = "Close Door", on = true}}, nil
    VP.version = VP.version + 1
    frames(12)
    check("open title localized and action changed", P.title == "ContextMenu_Door_option"
        and P.pick[P.sel].name == "Close Door", P.title)
    VP.title = nil
end)

run("generic sprite names stay out of Viewpoint", function()
    VP.loot, VP.locked, VP.containers = false, false, jlist({})
    VP.actions = {{label = "Generic (move): Use", on = true}}
    local function aim(obj, title, expected)
        VP.obj, VP.title = obj, title
        VP.version = VP.version + 1
        frames(25)
        check(expected, P.title == expected, P.title)
    end
    aim({moveName = "Scrapable object", classes = {IsoGenerator = true}}, "Generic (move)", "ContextMenu_Generator")
    local use = rowNamed("Use")
    check("only the displayed label changes", use and use.index == 0 and use.label == VP.actions[1].label, names())
    aim({moveName = "Garden Moveable object", isHoppable = function() return true end},
        "Generic (scrap)", "ContextMenu_MetalFence")
    aim({isWall = function() return true end}, "Moveable Object", "IGUI_Knox_VPWall")
    aim({moveName = "Scrapable object", getTileName = function() return "Oil Lantern" end},
        "Generic (scrap)", "Oil Lantern")
    aim({getContainer = function() return container({}, "fridge") end}, "Generic (move)", "IGUI_ContainerTitle_fridge")
    aim({moveName = "Scrapable object"}, "Generic (move)", "IGUI_Controller_Interact")
    aim({moveName = "Scrapable object"}, "Modded pump", "Modded pump")
    aim({moveName = "Wooden Counter"}, "Scrapable object", "Named Wooden Counter")
    VP.actions = {{label = "Generic (move)", on = true}, {label = "Generic (scrap)", on = true}}
    local function scrap(obj)
        return {group = "Disassemble", fn = ISDisassembleMenu.disassemble, args = {{}, {object = obj}}}
    end
    ViewpointInteract = {actions = {scrap({moveName = "Chair"}), scrap({classes = {IsoCurtain = true}})}}
    aim({moveName = "Bookcase"}, "Disassemble", "Named Bookcase")
    local group = rowNamed("Disassemble")
    check("two salvage options", group and group.kids and #group.kids == 2, names())
    if group and group.kids then
        P.groups[group.key] = {k = 1, to = true, top = 0}
        VP.version = VP.version + 1
        frames(25)
        local chair, curtain = rowNamed("Named Chair"), rowNamed("ContextMenu_Curtain")
        check("separate targets with original indices", chair and chair.index == 0 and curtain and curtain.index == 1, names())
        P.groups[group.key] = nil
    end
    VP.title, ViewpointInteract = nil, nil
end)

run("loot and actions: name each compartment, including a locked one", function()
    local fridge, freezer = container({}, "fridge"), container({}, "freezer")
    fridge.title, freezer.title = "Generic (move)", "Scrapable object"
    VP.loot, VP.locked, VP.containers, VP.obj = true, false, jlist({fridge, freezer}), {}
    VP.actions = {{label = "Use", on = true}}
    VP.version = VP.version + 1
    frames(25)
    check("header and sections", P.title == "IGUI_ContainerTitle_fridge" and string.find(names(), "IGUI_ContainerTitle_fridge")
        and string.find(names(), "IGUI_ContainerTitle_freezer"), names())
    fridge.getCustomName = function() return "Pantry" end
    VP.locked, VP.version = true, VP.version + 1
    frames(25)
    check("custom container name", P.title == "Pantry", P.title)
    VP.loot, VP.locked, VP.containers = false, false, jlist({})
end)

-- a fence, "Disassemble" greyed out: nothing chosen - the take key the game's, F held climbs it
-- (the author, 2026-10-29); can be done - the panel's
run("take key", function()
    VP.obj, VP.loot, VP.locked, VP.containers = {moveName = "Fence"}, false, false, jlist({})
    VP.actions = {{label = "Disassemble", on = false}}
    ViewpointInteract = {actions = {{fn = ISDisassembleMenu.disassemble}}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    glance()
    check("nothing chosen: the game's", P.sel == 0 and VP.wants == false, tostring(VP.wants))
    VP.wheel = 1
    frames(12)
    check("wheel can inspect the sole unavailable action", P.expanded and P.sel == 1 and not VP.wants)
    glance()
    VP.actions[1].on = true
    VP.version = VP.version + 1
    frames(30)
    check("one to run: the panel's", VP.wants == true, tostring(VP.wants))
    VP.shown = false
    frames(5)
    check("panel gone: the game's", VP.wants == false, tostring(VP.wants))
    VP.shown = true
    ViewpointInteract = nil
end)

run("locked", function()
    VP.obj, VP.loot, VP.locked, VP.actions, VP.containers = {}, true, true, {}, jlist({cup})
    frames(30)
    check("no things when locked", rowsOf("item") == 0)
    check("sub line locked", P.sub == "IGUI_Knox_VPLocked")
    check("locked count stays hidden", not DRAWN.plateNumber and not DRAWN.plateColor)
    GRABBED = {}
    VP.pressed = 2
    frames(2)
    check("nothing taken when locked", #GRABBED == 0)
    VP.locked = false
end)

-- OldPoint's overhead camera: no panel there, as OldPoint hides Viewpoint's (2026-10-25)
run("overhead camera", function()
    VP.topDown = true
    frames(2)
    check("hidden overhead", P.visible == false)
    frames(20)
    VP.topDown = false
    frames(2)
    check("back after", P.visible == true)
end)

run("looked away", function()
    VP.shown = false
    frames(2)
    check("hidden", P.visible == false)
    check("fading at rest", P.ghost and P.ghost.loot)
    frames(20)
    check("ghost gone", P.ghost == nil)
    check("world references go with the last ghost", not P.target and not P.tobj and not P.tsq
        and not P.containers and not P.cover and not P.car and not P.hold and #P.rows == 0 and #P.pick == 0)
end)

run("switch off", function()
    SWITCHES["vp.panel"] = false
    frames(2)
    check("let go", VP.owned == false and P.owned == false)
    SWITCHES["vp.panel"] = true
end)

run("a long name scrolls above the selected weight", function()
    local long = item(string.rep("Dog treats, a book ", 6), 0.5)
    local shelf = container({long, item("Apple", 0.2)}, "crate")
    VP.shown, VP.kind, VP.obj, VP.containers = true, 3, {}, jlist({shelf})
    frames(40)
    reveal()
    local r = chooseRow(function(q) return q.kind == "item" and q.items and q.items[1] == long end)
    frames(40)
    check("full title reaches the soft marquee", r ~= nil and DRAWN.slide == long.name and DRAWN.soft and DRAWN.weights == 1)
    chooseRow(function(q) return q.name == "Apple" end)
    frames(8)
    check("short name stops and resets the slide", not DRAWN.slide and P.L.detailSlide and not P.L.detailSlide.text)
end)

-- The news' demo (KnoxCrosshairDemo, "@vp" / "@vp fridge"): the panel on a pretend world,
-- drawn between the live panel's frames - the live state is put back each time.
local HOST = {addChild = function() end}
local function demoFrames(d, n)
    for _ = 1, n do
        clock = clock + 16
        d:hostAt(HOST, 10, 10, {0, 0, 4000, 4000})
        d:render()
        if STENCIL.level ~= 0 then STENCIL.left = STENCIL.left + 1 STENCIL.level = 0 end
    end
end
local function demoCount(d)
    local n = 0
    for _, b in ipairs(d.world.boxes) do n = n + #b.items.t end
    return n
end

run("news demo: fridge", function()
    local liveRows, liveSrc, expanded = P.rows, P.src, P.expanded
    local d = P.newsDemo(HOST, "fridge", "fridge")
    check("made once", P.newsDemo(HOST, "fridge", "fridge") == d)
    local w, h = d:demoSize(900)
    check("size", w > 0 and h > 0, tostring(w) .. "x" .. tostring(h))
    demoFrames(d, 300)   -- (eight things, one found every 420 ms)
    check("not broken", not d.broken)
    check("live state back", P.rows == liveRows and P.src == liveSrc and P.src == P.LIVE and P.expanded == expanded)
    check("demo shows the real grid", d.st.expanded and d.st.L.cols == 5 and d.st.L.first == 1 and d.st.L.last <= 10)
    check("its own rows", d.st.rows and #d.st.rows > 0 and d.st.rows ~= liveRows)
    check("two sections", #d.world.boxes == 2)
    check("searched through", d.world.found == demoCount(d), d.world.found)
    check("drew within its plate", d.st.box ~= nil and d.st.box.W > 0)
    -- Same height, different columns (the old list hit test only used y).
    local n0 = demoCount(d)
    local b, L = d.st.box, d.st.L
    local cell = L.cells[2]
    local x, y = b.x + cell.x + cell.w / 2, b.y + L.lift + cell.y + cell.h / 2
    d.st.sel = 1
    d:onMouseDown(x, y)
    d:onMouseUp(x, y)
    demoFrames(d, 4)
    check("click selects the second column", d.st.sel == 2 and demoCount(d) == n0)
    d:onMouseDown(x, y)
    d:onMouseUp(x, y)
    demoFrames(d, 60)
    check("taken", demoCount(d) < n0, demoCount(d) .. " of " .. n0)
    check("busy while taking or done", not d.broken)
    -- the crosshair: look away (the plate folds) and back
    local Z = d.st.metrics
    local cy = Z.look.above
    d:onMouseDown(d.cx, cy)
    check("away", d.away == true)
    demoFrames(d, 30)
    d:onMouseDown(d.cx, cy)
    check("back", d.away == false)
    demoFrames(d, 30)
    check("still fine", not d.broken and d.st.visible == true)
end)

run("settings demo: fitting does not resize the live panel", function()
    local liveMetrics, liveDirty = P.Z, P.dirty
    local d = P.newsDemo(HOST, "settings-fit", "cupboard")
    local w, h = d:demoSize(420, 210)
    check("fits both dimensions", w <= 420 and h <= 210)
    demoFrames(d, 100)
    check("keeps fitted dimensions while painting", not d.broken and d.st.metrics.cell < liveMetrics.cell)
    check("live metrics and dirty flag restored", P.Z == liveMetrics and P.dirty == liveDirty)
end)

run("news demo: cupboard, the bag looked into and taken", function()
    local d = P.newsDemo(HOST, "cupboard", "cupboard")
    d:demoSize(900)
    demoFrames(d, 200)
    local bagRow
    for i, r in ipairs(d.st.pick) do if r.bag then bagRow = i end end
    check("a bag row", bagRow ~= nil)
    if not bagRow then return end
    d.st.sel = bagRow
    d.press = 1
    demoFrames(d, 40)
    local st = d.st.bags[d.st.pick[bagRow] and d.st.pick[bagRow].bag or 0]
    check("looked into", st ~= nil and st.to == true)
    -- held: the bag goes whole
    local n0 = demoCount(d)
    for i, r in ipairs(d.st.pick) do if r.bag and r.depth == 0 then d.st.sel = i end end
    d.press, d.pressing, MOUSE.down = 1, true, true
    demoFrames(d, 40)
    MOUSE.down, d.pressing = false, false
    demoFrames(d, 60)
    check("bag taken", demoCount(d) < n0, demoCount(d) .. " of " .. n0)
    -- emptied: filled again a moment later
    d.st.sel = 1
    for _ = 1, 30 do d.press = 2 demoFrames(d, 40) end
    demoFrames(d, 200)
    check("filled again", demoCount(d) > 0, demoCount(d))
    check("not broken", not d.broken)
end)

-- Viewpoint 0.1.7 (the author, 2026-11-04): what is done only on purpose is never chosen
-- by itself, and its place key sets down what Knox's panel has chosen, not its own row.
run("knocking a wall down: only with the wheel", function()
    VP.shown, VP.kind, VP.obj, VP.loot, VP.locked, VP.containers = true, 2, {}, false, false, jlist({})
    VP.actions = {{label = "Destroy", on = true}, {label = "Open Window", on = true}}
    ViewpointInteract = {actions = {{deliberate = true}, {}}}
    VP.ran = {}
    frames(30)
    glance()
    check("not chosen with another row there", P.pick[P.sel] and not P.pick[P.sel].deliberate, P.sel)
    -- alone: nothing chosen, the take key is the game's
    VP.obj, VP.actions = {}, {{label = "Destroy", on = true}}
    ViewpointInteract = {actions = {{deliberate = true}}}
    frames(30)
    check("alone: none chosen", P.sel == 0, P.sel)
    check("alone: the key is the game's", VP.wants == false)
    VP.pressed = 1
    frames(2)
    check("alone: the key does nothing", #VP.ran == 0, #VP.ran)
    VP.wheel = 1
    frames(2)
    check("the wheel chooses it without execution", P.expanded and P.sel == 1 and #VP.ran == 0, P.sel)
    check("then the key is the panel's", VP.wants == true)
    VP.pressed = 1
    frames(2)
    check("then it is done", #VP.ran == 1, #VP.ran)
    ViewpointInteract = nil
    VP.actions = {}
end)

run("the place key", function()
    local placed = {}
    ViewpointLoot = {place = function(_, it) table.insert(placed, it) end}
    local a, k, inside = item("Apple", 0.2), item("Knife", 0.7), item("Pencil", 0.1)
    k.noPlace = true
    local pk = bag("Backpack", {inside})
    VP.shown, VP.kind, VP.obj, VP.loot, VP.locked, VP.containers = true, 3, {}, true, false, jlist({container({a, k, pk}, "crate")})
    frames(30)
    glance()
    VP.pressed = 3
    frames(2)
    check("place cannot target a hidden item", #placed == 0 and not VP.places)
    reveal()
    chooseRow(function(r) return r.name == "Apple" end)
    frames(2)
    check("a thing that can: the key is the panel's", VP.places == true)
    VP.pressed = 3
    frames(2)
    check("the row chosen is set down", #placed == 1 and placed[1] == a, #placed)
    chooseRow(function(r) return r.name == "Knife" end)
    frames(2)
    check("a thing that can't: the key is the game's", VP.places == false)
    VP.shown = false
    frames(2)
    check("looked away: the game's", VP.places == false)
    ViewpointLoot = nil
end)

-- Author, 2026-12-29. A single line of hints, without taking away bindings.
run("compact foot and empty header", function()
    VP.obj, VP.shown, VP.kind, VP.loot, VP.locked = {}, true, 3, true, false
    VP.containers = jlist({container({item("Apple"), item("Knife"), bag("Backpack", {item("Pencil")})}, "crate")})
    VP.actions = {{label = "Open Window", on = true}}
    VP.placeKey = false
    frames(30)
    reveal()
    local oneH = P.L.H
    check("one line", P.L.hasFoot and P.L.H - P.L.footY == 24 and P.hintCount == 2)
    VP.placeKey, VP.obj = true, {}
    frames(30)
    check("no extra line with place", P.L.H == oneH and P.hintCount == 2)
    check("kept bindings", VP.places and P.chosen() == VP.containers:get(0))
    check("drawn side by side", P.hintAt[2] < P.hintAt[3] and P.hintAt[4] <= P.box.x + P.w)
    chooseRow(function(r) return r.kind == "act" end)
    frames(30)
    check("action replaces hints", P.hintCount == 1 and P.shownLabels[1] == "IGUI_Knox_VPUse" and not VP.places)
    check("no jump", P.L.H == oneH)
    VP.actions, VP.obj, VP.containers = {}, {}, jlist({container({}, "crate")})
    frames(30)
    check("empty: header alone", not P.expanded and not P.L.hasFoot and P.L.H == 22 and P.L.viewH == 0)
    check("empty: text and icon", P.countText == "IGUI_Knox_VPEmpty" and DRAWN.header == P.tex)
    VP.placeKey = false
end)

run("the use key", function()
    local used = {}
    ViewpointLoot = {use = function(_, it, w) table.insert(used, {it, w}) end, place = function() end}
    local function slotOf(label)
        for i = 1, P.hintCount do if P.shownLabels[i] == label then return i end end
        return nil
    end
    local w, k = item("Water", 1.2), item("Knife", 0.7)
    w.useWord = "ContextMenu_Drink"
    VP.obj = {}
    VP.shown, VP.kind, VP.loot, VP.locked = true, 3, true, false
    VP.placeKey = true
    VP.containers = jlist({container({w, k}, "crate")})
    frames(30)
    reveal()
    local oneH = P.L.H
    VP.useKey = true
    VP.obj = {}
    frames(30)
    check("use keeps one line", P.L.H == oneH and P.L.H - P.L.footY == 24)
    check("within the plate's width", P.needW <= P.Z.MAXW, P.needW)
    chooseRow(function(r) return r.name == "Water" end)
    frames(30)
    glance()
    VP.pressed = 4
    frames(2)
    check("G cannot act on a hidden selection", not VP.uses and not VP.places and #used == 0)
    reveal()
    chooseRow(function(r) return r.name == "Water" end)
    frames(30)
    check("drink: the key is the panel's", VP.uses == true)
    check("take, drink, take all", P.hintCount == 3 and slotOf("IGUI_Knox_VPTake") == 1
        and slotOf("IGUI_Knox_VPUseDrink") == 2 and slotOf("IGUI_Knox_VPTakeAll") == 3)
    check("on-screen order keeps physical bindings", P.shownKeys[1] == "F" and P.shownKeys[2] == "G" and P.shownKeys[3] == "R")
    check("third within bounds", P.hintAt[4] < P.hintAt[5] and P.hintAt[6] <= P.box.x + P.w)
    check("place and window remain bound", VP.places and P.chosen() == VP.containers:get(0))
    VP.pressed = 4
    frames(2)
    check("G: the row chosen, with its word", #used == 1 and used[1][1] == w and used[1][2] == "ContextMenu_Drink", #used)
    local h = P.L.H
    chooseRow(function(r) return r.name == "Knife" end)
    frames(30)
    check("nothing to do: the key is the game's", VP.uses == false and slotOf("IGUI_Knox_VPUseDrink") == nil)
    check("place still bound", VP.places and slotOf("IGUI_Knox_VPPlace") == nil)
    check("the same height", P.L.H == h, P.L.H - h)   -- (a thing chosen again: the same growth)
    VP.pressed = 4
    frames(2)
    check("G on nothing: nothing used", #used == 1, #used)
    -- a thing in a bag unfolded in the container: both keys too (the author 2026-11-08)
    local soup = item("Soup", 0.8)
    soup.useWord = "ContextMenu_Eat"
    local pk = bag("Backpack", {soup})
    VP.obj = {}
    VP.containers = jlist({container({w, pk}, "crate")})
    frames(30)
    chooseRow(function(r) return r.bag ~= nil end)
    VP.pressed, VP.held = 1, true
    frames(3)
    VP.held = false
    frames(20)
    chooseRow(function(r) return r.depth == 1 and r.name == "Soup" end)
    frames(30)
    check("in a bag: use", VP.uses == true and slotOf("IGUI_Knox_VPUseEat") == 2)
    check("in a bag: place", VP.places == true and slotOf("IGUI_Knox_VPPlace") == nil)
    VP.pressed = 4
    frames(2)
    check("in a bag: G eats it", #used == 2 and used[2][1] == soup and used[2][2] == "ContextMenu_Eat", #used)
    glance()
    VP.pressed, GRABBED = 2, {}
    frames(3)
    check("take all in a glance targets the outer container", #GRABBED == 2 and GRABBED[1] ~= soup and GRABBED[2] ~= soup)
    VP.placeKey, VP.useKey, ViewpointLoot = false, false, nil
end)

-- Viewpoint 0.1.6 has no place key: asking it throws in its Java, and the game logs that past
-- any pcall, so it is never asked; a key that comes back as nothing is not shown (2026-11-05)
run("keys: a Viewpoint without the place key", function()
    local asked, shown = {}, 0
    Viewpoint = {Keys = {
        get = function(id)
            asked[id] = (asked[id] or 0) + 1
            if id == "keys.lootTake" then return "F" end
            -- (nothing at all, as the game gives after a Java exception)
        end,
        display = function(...)
            shown = shown + 1
            if select("#", ...) == 0 or select(1, ...) == nil then error("display with no key") end
            return "F"
        end,
    }}
    VP.placeKey = false
    frames(3, 1100)
    check("0.1.6: the place key not asked", asked["keys.lootPlace"] == nil, asked["keys.lootPlace"])
    check("0.1.6: the others are", (asked["keys.lootTake"] or 0) >= 1)
    check("nothing back: no display", shown == (asked["keys.lootTake"] or 0), shown)
    VP.placeKey = true
    frames(2, 1100)
    check("0.1.7: the place key asked", (asked["keys.lootPlace"] or 0) >= 1)
    VP.placeKey = false
    Viewpoint = nil
end)

-- the car's key on hand (the author 2026-11-13, variant C): beside the car's own name, not on its trunk
run("car key on hand", function()
    local car = {classes = {BaseVehicle = true}}
    local VI0, KD0, onEnter0 = ViewpointInteract, KnoxDashboard, ISVehicleMenu.onEnter
    ISVehicleMenu.onEnter = function() end
    local has = false
    KnoxDashboard = {carriedKey = function(p, v) return (has and v == car) and {} or nil end}
    ViewpointInteract = {actions = {{fn = ISVehicleMenu.onEnter, args = {PLAYER, car, 0}}, {fn = ISVehicleMenu.onOpenDoor}}}
    VP.obj, VP.loot, VP.locked, VP.containers = {}, false, false, jlist({})
    VP.actions = {{label = "Enter Vehicle", on = true}, {label = "Open Door", on = true}}
    VP.version = (VP.version or 0) + 1
    frames(30)
    check("no key: no line", P.car == car and not P.keyHere and P.sub == nil, tostring(P.sub))
    has = true
    frames(10, 50)
    check("key picked up: shown in header", P.keyHere == true and P.badge and P.sub == getText("IGUI_Knox_VPKeyHere") and P.L.ph == 22, tostring(P.sub))
    has = false
    frames(10, 50)
    check("key gone: the line goes", not P.keyHere and P.sub == nil, tostring(P.sub))
    has = true
    -- (the car's panel at its trunk: the car itself is the object, no "Enter Vehicle" -
    -- the author's bench 2026-11-13: the key showed there)
    ViewpointInteract = {actions = {{fn = ISVehicleMenu.onOpenDoor, args = {PLAYER, {}}}}}
    VP.obj, VP.actions = car, {{label = "Open Trunk", on = true}}
    VP.version = VP.version + 1
    frames(30)
    check("the car's panel at the trunk: no key line", not P.keyHere and P.car == nil and P.sub == nil, tostring(P.sub))
    VP.obj, VP.loot, VP.containers = {}, true, jlist({container({}, "trunk")})
    VP.version = VP.version + 1
    frames(30)
    check("the trunk: no key line", not P.keyHere and P.car == nil, tostring(P.sub))
    check("empty trunk: no duplicate above the action", P.countText == "IGUI_Knox_VPEmpty" and rowsOf("empty") == 0 and rowsOf("act") == 1)
    glance()
    local ran = #VP.ran
    VP.pressed = 1
    frames(2)
    check("empty container runs its action", not P.expanded and #VP.ran == ran + 1 and VP.ran[#VP.ran] == 0)
    ViewpointInteract, KnoxDashboard, ISVehicleMenu.onEnter = VI0, KD0, onEnter0
end)

-- the panel's size in the settings (the author 2026-11-13): its sizes and Knox's fonts at that size
run("panel size", function()
    VP.shown, VP.kind, VP.obj, VP.loot, VP.locked, VP.containers = true, 3, {}, true, false, jlist({cup})
    VP.version = (VP.version or 0) + 1
    frames(30)
    local w0 = P.w
    check("100%: compact fonts", P.Z.fText.key == "body16" and P.Z.fTile.key == "head14")
    LOOKS["vp.scale"] = 150
    frames(30)
    check("150%: wider", P.w >= w0 * 1.4, tostring(w0) .. " -> " .. tostring(P.w))
    check("150%: its own fonts", P.Z.fText ~= KnoxTheme.fontText and P.Z.fText.key == "body24", P.Z.fText.key)
    LOOKS["vp.scale"] = nil
    frames(30)
    check("back to 100%", math.abs(P.w - w0) < 1 and P.Z.fText.key == "body16", P.w)
end)

run("inspect during search before the first result", function()
    local useKey = VP.useKey
    VP.useKey = true
    frames(1, 1001)
    local needs, unseen = KnoxSearch.needs, KnoxSearch.unseen
    local search, ticks = P.LIVE.search, 0
    glance()
    P.LIVE.search = function() ticks = ticks + 1 return 0.4, apple1, cup, 3 end
    KnoxSearch.needs = function() return true end
    KnoxSearch.unseen = function() return true end
    VP.obj, VP.containers, VP.loot, VP.actions = {}, jlist({container({})}), true, {}
    frames(20)
    VP.pressed, VP.wheel = 1, 1
    frames(15)
    check("unmarked empty box needs no inspection", not P.scan and not P.expanded and not VP.wants
        and P.hintCount == 0 and P.countText == "IGUI_Knox_VPEmpty" and ticks == 0)
    VP.obj, VP.containers, VP.loot, VP.actions = {}, jlist({cup}), true, {}
    frames(16)
    glance()
    check("search accepts an early take key", P.scan and P.count == 0 and VP.wants and P.hintCount == 1)
    check("no search on a glance", ticks == 0 and not DRAWN.scan)
    check("unsearched plate is blank", DRAWN.plateColor == KnoxTheme.color.tileEdge and not DRAWN.plateNumber)
    local hx, hy, alpha = DRAWN.headerX, DRAWN.headerY, DRAWN.headerAlpha
    GRABBED, VP.pressed = {}, 1
    frames(3)
    check("only the grid lifts and fades in", hx and hy and hx == DRAWN.headerX and hy == DRAWN.headerY
        and alpha == DRAWN.headerAlpha and P.L.open > 0 and P.L.open < 1)
    check("waiting for the first item", P.expanded and P.count == 0 and #GRABBED == 0)
    check("search keeps the controls before the first tick", P.L.hasFoot and P.L.searchHints and P.hintCount == 3
        and P.shownLabels[1] == "IGUI_Knox_VPTake" and P.shownLabels[2] == "IGUI_Knox_MenuUse"
        and P.shownLabels[3] == "IGUI_Knox_VPTakeAll")
    frames(15)
    check("square search cell without a choice", ticks > 0 and DRAWN.scan and DRAWN.scan.w == DRAWN.scan.h
        and DRAWN.scan.frac == 0.4 and #P.pick == 0)
    check("search starts with an outlined zero", DRAWN.plateFrame and DRAWN.plateNumber == "0")
    check("waiting hints neither bind nor leak an item", P.L.searchHints and not P.hintAt[1] and not VP.wants
        and not VP.uses and not VP.places and not P.useWord and DRAWN.shakes == 0)
    check("zero and frame fade together", DRAWN.numberAlpha > 0 and DRAWN.numberAlpha < alpha
        and DRAWN.numberAlpha == DRAWN.plateAlpha)
    local before = ticks
    glance()
    check("no search after fold", not DRAWN.scan and ticks == before)
    reveal()
    check("wheel resumes search", ticks > before)
    P.LIVE.search = search
    KnoxSearch.needs, KnoxSearch.unseen = needs, unseen
    frames(20)
    check("first find appears in the grid without grabbing", P.L.grid and #P.pick > 0 and #GRABBED == 0)
    check("first find enables actual hints", not P.L.searchHints and P.hintAt[1] and VP.wants)
    VP.useKey = useKey
end)

run("search replaces the current tile in discovery order", function()
    local needs, unseen, search = KnoxSearch.needs, KnoxSearch.unseen, P.LIVE.search
    local z, a, a2, b = item("Zulu"), item("Apple"), item("Apple"), item("Book")
    local box = container({a, a2, b, z})
    local nextItem, hidden = z, {[a] = true, [a2] = true, [b] = true, [z] = true}
    glance()
    KnoxSearch.needs = function(c) return c == box and nextItem ~= nil end
    KnoxSearch.unseen = function(it) return hidden[it] end
    P.LIVE.search = function() if nextItem then return 0.4, nextItem, box end end
    VP.obj, VP.containers, VP.loot, VP.actions = {}, jlist({box}), true, {{label = "Use", on = true}}
    frames(15)
    VP.pressed = 1
    frames(3)
    local x = P.L.cells[1].x
    check("three stacks and an action reserved before the first tick", P.L.cols == 4 and P.L.scanAt == 1
        and #P.pick == 1 and P.pick[1].kind == "act")
    frames(15)
    check("no jump when search begins", P.L.scanAt == 1 and P.L.cells[1].x == x)
    hidden[z], nextItem = nil, a
    frames(3)
    check("the next find waits after Z", P.pick[1].item == z and P.L.scanAt == 2 and P.L.cells[1].x == x)
    check("only the first find counts", DRAWN.plateFrame and DRAWN.plateNumber == "1")
    glance()
    check("partial count stays outlined when folded", DRAWN.plateFrame and DRAWN.plateNumber == "1")
    reveal()
    local chosenAt = P.L.chosenAt
    hidden[a], hidden[a2], nextItem = nil, nil, b
    frames(3)
    check("a later find leaves the selected item alone", P.L.chosenAt == chosenAt)
    check("A stays after Z and stacks", P.pick[1].item == z and P.pick[2].n == 2
        and P.L.scanAt == 3 and P.L.cells[1].x == x)
    hidden[b], nextItem = nil, nil
    frames(3)
    check("the frame fades into the finished count", DRAWN.plateAlpha > 0 and DRAWN.plateAlpha < DRAWN.numberAlpha)
    frames(22)
    check("no final resort", not P.L.scanAt and P.pick[1].item == z and P.pick[2].item == a
        and P.pick[3].item == b and P.L.cells[1].x == x)
    check("finished plate counts both apples and excludes actions", DRAWN.plateColor == KnoxTheme.color.accent
        and not DRAWN.plateFrame and DRAWN.plateNumber == "4")
    KnoxSearch.needs, KnoxSearch.unseen, P.LIVE.search = needs, unseen, search
    glance()
end)

run("classic and inspect on the same target", function()
    local hat, book = item("Beret", 0.1), item("Book", 0.5)
    local satchel = bag("Satchel", {book})
    VP.obj, VP.containers, VP.left, VP.actions = {}, jlist({container({hat, satchel}, "crate")}), true, {}
    frames(25)
    reveal()
    check("starts with the grid", P.expanded and P.L.grid)
    SWITCHES["vp.classic"] = true
    frames(25)
    check("original side and immediate list", P.classic and not P.expanded and P.box.x + P.box.W < 960
        and not P.L.grid and DRAWN.glows == 3 and P.countText == "2") -- header and two items
    check("take without inspect", P.shownLabels[1] == "IGUI_Knox_VPTake")
    VP.wheel = -1
    frames(5)
    check("classic stops on the hat", P.pick[P.sel].item == hat and not P.L.wrapK)
    VP.wheel = 1
    frames(2)
    VP.wheel = 1
    frames(2)
    check("classic stops on the bag", P.pick[P.sel].bag == satchel and not P.L.wrapK)
    VP.wheel = -1
    frames(2)
    GRABBED, VP.pressed = {}, 1
    frames(3)
    check("first key takes the item", #GRABBED == 1 and GRABBED[1] == hat)
    chooseRow(function(r) return r.bag == satchel end)
    VP.pressed, VP.held = 1, true
    frames(3)
    VP.held = false
    frames(20)
    check("classic bag opens", P.bags[satchel] and P.bags[satchel].to and rowsOf("item") == 3)
    chooseRow(function(r) return r.depth == 1 end)
    GRABBED, VP.pressed = {}, 2
    frames(3)
    check("take all in classic bag", #GRABBED == 1 and GRABBED[1] == book)
    book.locked = true
    GRABBED, VP.pressed = {}, 2
    frames(3)
    check("R skips the only locked item in a bag", #GRABBED == 0)
    GRABBED, VP.pressed = {}, 1
    frames(3)
    check("F can still pick that item explicitly", #GRABBED == 1 and GRABBED[1] == book)
    book.locked, book.unwantedBy = nil, PLAYER
    GRABBED, VP.pressed = {}, 2
    frames(3)
    check("R skips the only unwanted item in a bag", #GRABBED == 0)
    book.unwantedBy = nil
    SWITCHES["vp.panel"] = false
    frames(2)
    check("native panel keeps style choice", not P.owned and not P.visible and P.classic)
    SWITCHES["vp.panel"], VP.left = true, false
    frames(25)
    check("classic on the right", P.box.x > 960 and not P.ghost)
    chooseRow(function(r) return r.bag == satchel end)
    GRABBED, VP.pressed, VP.held = {}, 1, true
    frames(2)
    SWITCHES["vp.classic"] = false
    frames(24)
    VP.held = false
    check("no held key or stale animation", not P.hold and not P.ghost and not P.expanded and #GRABBED == 0)
    check("inspect restored", P.shownLabels[1] == "IGUI_Knox_VPInspect" and P.box.y == 566 and DRAWN.glows == 0)
    VP.pressed = 1
    frames(20)
    check("first key inspects again", P.expanded and P.L.grid and #GRABBED == 0)
end)
SWITCHES["vp.classic"], SWITCHES["vp.panel"], VP.held, VP.left = false, true, false, false

run("classic Crossed warning and wash", function()
    local dirty, clean = item("Coat"), item("Coat")
    local marks = 0
    dirty.risk, clean.risk = true, false
    KnoxCrossed = {
        mode = "SP", revision = 1, color = {r=0.48, g=0.115, b=0.095},
        tileRisk = function(it) return it.risk end,
        risk = function(it) return it.risk == true end,
        draw = function() marks = marks + 1 end,
    }
    SWITCHES["vp.classic"] = true
    VP.obj, VP.containers, VP.actions = {}, jlist({container({dirty, clean}, "crate")}), {}
    frames(25)
    check("classic separates and marks", #P.pick == 2 and P.pick[2].crossed and marks > 0)
    dirty.risk, KnoxCrossed.revision = false, 2
    frames(30)
    marks = 0
    frames(2)
    check("classic wash merges and clears warning", #P.pick == 1 and P.pick[1].n == 2 and marks == 0)
end)
SWITCHES["vp.classic"], KnoxCrossed = false, nil
frames(20)

run("demo changes style on the same widget", function()
    local d = P.newsDemo(HOST, "style", "cupboard")
    local src, metrics, rows = P.src, P.Z, P.rows
    for _, classic in ipairs({false, true, false}) do
        SWITCHES["vp.classic"] = classic
        local w, h = d:demoSize(420, 210)
        demoFrames(d, 90)
        check("both sizes fit", w <= 420 and h <= 210 and not d.broken)
        check("demo matches choice", d.st.classic == classic and d.st.expanded ~= classic and (not d.st.L.grid) == classic)
        check("live grid undisturbed", P.src == src and P.Z == metrics and P.rows == rows and not P.classic)
    end
end)
SWITCHES["vp.classic"] = false

run("a remote replacement in the middle keeps the fresh object and owns no stale click", function()
    local first, gone, last = item("Apple"), item("Key"), item("Zinc")
    local box = container({first, gone, last})
    VP.shown, VP.loot, VP.kind, VP.obj, VP.actions = true, true, 3, {}, {}
    VP.containers, VP.locked, VP.topDown = jlist({box}), false, false
    SWITCHES["vp.panel"] = true
    frames(25)
    reveal()
    check("chose middle item", chooseRow(function(r) return r.item == gone end) ~= nil)
    local current = item("Key")
    box.items.t[2] = current
    GRABBED, VP.pressed = {}, 1
    P.contentsChanged()
    frames(1)
    check("old click dropped", #GRABBED == 0)
    check("same name and count, different object", P.pick[P.sel] and P.pick[P.sel].item == current)
    VP.pressed = 1
    frames(1)
    check("next click grabs the current item once", #GRABBED == 1 and GRABBED[1] == current)
    local old = bag("Schoolbag", {item("Book")})
    local new = bag("Schoolbag", {item("Thread")})
    new.id = old.id
    old.getFullType, new.getFullType = function() return "Base.Schoolbag" end, function() return "Base.Schoolbag" end
    box.items.t[2] = old
    function box:getItemWithID(id)
        for _, it in ipairs(self.items.t) do if it.id == id then return it end end
    end
    P.contentsChanged()
    frames(20)
    P.bags[old] = {to = true, k = 1}
    box.items.t[2] = new
    P.contentsChanged()
    frames(2)
    check("open bag follows the server copy", not P.bags[old] and P.bags[new] and P.bags[new].to
        and chooseRow(function(r) return r.parent == new and r.name == "Thread" end) ~= nil)
end)

run("a whole shelf folds in order", function()
    local t, kept = {}, {}
    for i = 1, 180 do
        t[i] = item("item" .. (1000 + i))
        if i % 4 == 0 then kept[#kept + 1] = t[i] end
    end
    local box = container(t)
    VP.obj, VP.containers = {}, jlist({box})
    frames(15)
    -- B42 keeps the ArrayList object. Replacing it in a Lua stub would
    -- change Kahlua's tostring(box), including the row keys under test.
    box.items.t = kept
    P.contentsChanged()
    frames(1)
    local ok = #P.rows == #t and #P.pick == #kept
    for i, r in ipairs(P.rows) do
        if r.item ~= t[i] or (r.leaveMs ~= nil) ~= (i % 4 ~= 0) then ok = false break end
    end
    check("consecutive departures stay in their places", ok)
    frames(20)
    check("only the surviving rows remain", #P.rows == #kept)
end)

run("live inspection key strip", function()
    local T, M = KnoxTheme, KnoxCrosshairLook
    local layer, prior = P.layer, M.keysList
    local make, draw, finish, fn = T.newList, T.listDraw, T.listEnd, knoxListDraw
    local recordings, replays = 0, 0
    function T.newList() return {} end
    function knoxListDraw() return 2 end
    function T.listDraw(ui, l, ...)
        local same, args = l.ok and l.ui == ui, {...}
        for i = 1, 8 do if same and l.args[i] ~= args[i] then same = false end end
        if same then replays = replays + 1 return true end
        recordings = recordings + 1
        l.args, l.ui = args, ui
        return false
    end
    function T.listEnd(l) l.ok = true end
    P.layer, M.keysList = UI, nil
    VP.obj, VP.shown, VP.kind, VP.loot, VP.locked, VP.actions = {}, true, 3, true, false, {}
    VP.containers = jlist({container({item("Hammer")}, "crate")})
    frames(30)
    glance()
    check("settled glance recorded", M.keysList and M.keysList.ok and replays > 0)
    local base = recordings
    frames(3)
    check("glance replayed", recordings == base)
    reveal()
    frames(20)
    check("inspection recorded anew", recordings > base and P.hintAt[1] and P.hintAt[2] > P.hintAt[1])
    local function drawNow()
        DRAWN.begin()
        P.paint(UI, P.box.x, P.box.y, 960, 540, clock)
    end
    base = recordings
    local old = P.shownKeys[1]
    P.shownKeys[1] = "ALT"
    drawNow()
    check("live binding change", recordings == base + 1)
    P.shownKeys[1] = old
    P.L.searchHints = true
    drawNow()
    check("waiting does not claim keys", recordings == base + 2 and not P.hintAt[1])
    P.L.searchHints = false
    drawNow()
    check("same text after waiting", recordings == base + 3 and P.hintAt[1])
    P.hintAt = {}
    drawNow()
    check("replaced hit rectangles", recordings == base + 4 and P.hintAt[1])
    P.lastPress, P.pressAt = 1, clock
    drawNow()
    check("no recording during a press", recordings == base + 4 and not M.keysList.ok)
    clock = clock + 155
    drawNow()
    check("strip settles again", recordings == base + 5)
    T.newList, T.listDraw, T.listEnd, knoxListDraw = make, draw, finish, fn
    P.layer, M.keysList = layer, prior
end)

-- Author, 2026-12-31. Exercise the live layer with a recording world surface.
run("switch inspection between the target and the crosshair", function()
    local layer, begin, finish = P.layer, knoxVpSurfaceBegin, knoxVpSurfaceEnd
    local starts, ends, fresh = 0, 0, false
    P.layer = UI
    function knoxVpSurfaceBegin(new, freeze)
        starts, fresh = starts + 1, new and not freeze
        return true
    end
    function knoxVpSurfaceEnd(ok) if ok then ends = ends + 1 end end
    frames(1)
    check("3D capture starts on live target", fresh and P.box.world and starts == 1 and ends == 1)
    local sel, box, first = P.sel, P.chosen(), P.firstAt
    SWITCHES["vp.world"] = false
    frames(2)
    check("screen mode bypasses the surface", starts == 1 and not P.box.world and P.alpha == 1)
    check("same grid and selection", P.expanded and P.sel == sel and P.chosen() == box)
    VP.obj, VP.containers = {}, jlist({cup})
    frames(7)
    check("screen mode swaps loot in place", P.firstAt == first and P.alpha == 1 and P.chosen() == cup and starts == 1)
    VP.shown = false
    frames(16)
    VP.shown = true
    frames(1)
    frames(1, 120)
    check("original screen fade and no world ghost", P.alpha == 1 and not P.ghost and starts == 1)
    SWITCHES["vp.world"] = true
    frames(1)
    check("switching back reacquires the anchor", fresh and P.box.world and starts == 2 and ends == 2)
    P.layer, knoxVpSurfaceBegin, knoxVpSurfaceEnd = layer, begin, finish
end)

run("all along: no clip left on", function()
    check("left", STENCIL.left == 0, STENCIL.left)
    check("bad", STENCIL.bad == 0, STENCIL.bad)
end)

print("DONE pass=" .. pass .. " fail=" .. fail)
