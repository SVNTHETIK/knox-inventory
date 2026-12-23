-- The grid with no limit (KnoxGrid.free, the switch "grid.free"; the author 2026-11-15,
-- PROMPT_FREE_GRID.md, mockup free_grid.html Z1/G1/K1/S1), outside the game
-- (tools/freegrid/test.ps1): with it on nothing is left out and the grid grows down with its
-- zone under the things; with it off (the default) the grid is as before; switching back and
-- forth loses nothing; Compact leaves no hole a thing would go up into; a bag's tile grows
-- with its weight.

local G, O = KnoxGrid, KnoxOrder
local pass, fail = 0, 0
local function check(name, ok, detail)
    if ok then pass = pass + 1 else
        fail = fail + 1
        print("FAIL " .. name .. " : " .. tostring(detail))
    end
end

local clock = 1000
function getTimestampMs() clock = clock + 1 return clock end
function getText(key) return key end
function instanceof(obj, class) return type(obj) == "table" and obj.classes ~= nil and obj.classes[class] == true end

local function list(t)
    local l = {t = t}
    function l:size() return #self.t end
    function l:get(i) return self.t[i + 1] end
    return l
end

local nextId = 1
local function container(capacity, kind)
    local c = {items = {}, capacity = capacity, kind = kind or "bag"}
    function c:getItems() return list(self.items) end
    function c:getContainingItem() return self.holder end
    function c:getType() return self.kind end
    function c:getParent() return nil end
    function c:getCapacity() return self.capacity end
    function c:getCapacityWeight()
        local kg = 0
        for _, it in ipairs(self.items) do kg = kg + it:getUnequippedWeight() end
        return kg
    end
    function c:add(it) table.insert(self.items, it); it.container = self; return it end
    function c:remove(it)
        for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i) return end end
    end
    return c
end

local function thing(ft, kg)
    local it = {ft = ft, md = {}, o = {cat = "misc"}, classes = {InventoryItem = true}, id = nextId, kg = kg or 0.5}
    nextId = nextId + 1
    function it:getFullType() return self.ft end
    function it:getModData() return self.md end
    function it:hasModData() return true end
    function it:getContainer() return self.container end
    function it:getFluidContainer() return nil end
    function it:getConditionMax() return 0 end
    function it:getCondition() return 0 end
    function it:getMaxAmmo() return 0 end
    function it:isHidden() return false end
    function it:isEquipped() return false end
    function it:getAttachedSlot() return -1 end
    function it:getID() return self.id end
    function it:getDisplayName() return self.ft end
    function it:getActualWeight() return self.kg end
    function it:getUnequippedWeight() return self.kg end
    function it:getTex() return nil end
    return it
end
local SIZES = {}
local realGet, realStack = KnoxFootprint.get, KnoxFootprint.stack
KnoxFootprint.get = function(item) local s = SIZES[item.ft]; if s then return s[1], s[2] end return realGet(item) end
KnoxFootprint.stack = function(item) local s = SIZES[item.ft]; if s then return s[3] or 1 end return realStack(item) end
KnoxFootprint.isSmoke = function() return false end
G.isStackable = function(item) local s = SIZES[item.ft]; return s ~= nil and (s[3] or 1) > 1 end

SIZES["T.Bottle"] = {1, 2}
SIZES["T.Book"] = {2, 2}
SIZES["T.Box"] = {4, 4}
SIZES["T.Can"] = {1, 1}
SIZES["T.Rifle"] = {1, 6}

local function bagOf(ft, cap)
    local bag = thing(ft)
    bag.classes.InventoryContainer = true
    bag.inv = container(cap)
    bag.inv.holder = bag
    function bag:getInventory() return self.inv end
    return bag
end

local naked = {inv = container(50, "none")}
function naked:getInventory() return self.inv end
function naked:getWornItems() return list({}) end
function naked:getPrimaryHandItem() return nil end
function naked:getSecondaryHandItem() return nil end
function naked:isEquipped() return false end

local function free(on) KnoxTheme.settings["grid.free"] = on and "1" or "0" end

--- No two tiles on one cell, every tile inside the columns.
local function sound(L)
    local seen = {}
    for _, e in ipairs(L.placed) do
        local w, h = G.dims(e, e.r)
        if e.x < 0 or e.y < 0 or e.x + w > L.cols then return false, e.item.ft .. " out at " .. e.x .. "," .. e.y end
        for y = e.y, e.y + h - 1 do
            for x = e.x, e.x + w - 1 do
                local k = y * L.cols + x
                if seen[k] then return false, "two on " .. x .. "," .. y end
                seen[k] = true
            end
        end
    end
    return true
end
local function bottomOf(L)
    local b = 0
    for _, e in ipairs(L.placed) do
        local _, h = G.dims(e, e.r)
        if not e.overflow then b = math.max(b, e.y + h) end
    end
    return b
end

-- 1. off by default: as before
free(false)
KnoxTheme.settings["grid.free"] = nil
check("off by default", G.free() == false, tostring(G.free()))
do
    local bag = bagOf("Base.Bag_Schoolbag", 15)
    local total = G.totalCells(bag.inv, naked)
    for _ = 1, total do bag.inv:add(thing("T.Bottle")) end   -- twice the cells
    local L = G.build(bag.inv, naked)
    check("off: things left out lie in the red rows", #L.overflow > 0, #L.overflow)
    check("off: no zone", not L.free, "free")
    check("off: the rows under the grid take nothing", not L:fits(0, L.baseRows, 1, 1) or L.rows > L.baseRows, "fits")
    check("off: compartments kept", G.shapeOf(bag.inv, naked) ~= nil, "no shape")
end

-- 2. on: nothing left out, the grid down to its things, the zone under them
free(true)
do
    local bag = bagOf("Base.Bag_Schoolbag", 15)
    check("on: no compartments", G.shapeOf(bag.inv, naked) == nil, "shape")
    local L0 = G.build(bag.inv, naked)
    local cols, rows = G.getSize(bag.inv, naked)
    check("on: empty - its own size and the zone", L0.rows == rows + G.ZONE and L0.minRows == rows, L0.rows .. " / " .. rows)
    local total = G.totalCells(bag.inv, naked)
    for _ = 1, total do bag.inv:add(thing("T.Bottle")) end
    bag.inv:add(thing("T.Rifle"))
    local L = G.build(bag.inv, naked)
    check("on: nothing left out", #L.overflow == 0, #L.overflow)
    check("on: every thing placed", #L.placed == total + 1, #L.placed .. " of " .. (total + 1))
    local ok, why = sound(L)
    check("on: no two things on one cell", ok, why)
    local b = bottomOf(L)
    check("on: grown past its own size", b > rows, b .. " <= " .. rows)
    check("on: the zone under the last thing", L.rows == math.max(rows, b) + G.ZONE and L.baseRows == L.rows, L.rows .. " vs " .. b)
    check("on: as wide as before", L.cols == cols, L.cols .. " ~= " .. cols)
    check("on: a block under the last row fits", L:fits(0, L.rows + 3, 4, 4), "no")
    -- a 4x4 in a full grid: the first free place is under the things
    local fx, fy = L:findFree({item = thing("T.Box"), items = {}, w = 4, h = 4})
    check("on: a 4x4 always finds a free place", fx ~= nil and L:fits(fx, fy, 4, 4), tostring(fx) .. "," .. tostring(fy))
    -- the places stay: built again, every thing where it was
    local L2 = G.build(bag.inv, naked)
    local same = true
    for _, e in ipairs(L.placed) do
        for _, e2 in ipairs(L2.placed) do
            if e2.item == e.item and (e2.x ~= e.x or e2.y ~= e.y) then same = false end
        end
    end
    check("on: built again, the same places", same, "moved")

    -- 3. off again: nothing lost, what doesn't fit lies in the red rows (what the compartments
    -- take gets a place in them - a new one: the free grid's has no compartments)
    free(false)
    local L3 = G.build(bag.inv, naked)
    check("back off: every thing shown", #L3.placed == total + 1, #L3.placed)
    check("back off: the rest in the red rows", #L3.overflow > 0, #L3.overflow)
    free(true)
    local L4 = G.build(bag.inv, naked)
    local ok4, why4 = sound(L4)
    check("on again: every thing in the grid", #L4.placed == total + 1 and #L4.overflow == 0, #L4.placed .. " / " .. #L4.overflow)
    check("on again: sound", ok4, why4)
    -- a bag with no compartments: a thing that had a place keeps it both ways
    local plain = bagOf("T.PlainBag", 15)
    local realGrid = KnoxFootprint.bagGrid
    KnoxFootprint.bagGrid = function(item, ...) if item.ft == "T.PlainBag" then return 4, 3 end return realGrid(item, ...) end
    local pk = G.containerKey(plain.inv, naked)
    -- (the grid 4x3 full, one more far down: in Tetris it has no room)
    local top = plain.inv:add(thing("T.Can"))
    top.md.knox = {k = pk, x = 2, y = 0, r = 0}
    for _ = 1, 11 do plain.inv:add(thing("T.Can")) end
    local deep = plain.inv:add(thing("T.Can"))
    deep.md.knox = {k = pk, x = 1, y = 9, r = 0}
    G.build(plain.inv, naked)
    free(false)
    local Lp = G.build(plain.inv, naked)
    local topAt, deepOver
    for _, e in ipairs(Lp.placed) do
        if e.item == top then topAt = e.x == 2 and e.y == 0 end
        if e.item == deep then deepOver = e.overflow == true end
    end
    check("plain off: the one in the grid stays", topAt, "moved")
    check("plain off: the deep one in the red rows, its place kept", deepOver and deep.md.knox.y == 9, tostring(deepOver))
    free(true)
    local Lq = G.build(plain.inv, naked)
    local deepBack = false
    for _, e in ipairs(Lq.placed) do if e.item == deep then deepBack = e.x == 1 and e.y == 9 end end
    check("plain on again: the deep one back at its place", deepBack, "moved")

    -- 4. things taken out: the empty rows at the bottom go, never under its own size
    while #bag.inv.items > 2 do bag.inv:remove(bag.inv.items[#bag.inv.items]) end
    local L5 = G.build(bag.inv, naked)
    check("emptied: back to its size and the zone", L5.rows == math.max(rows, bottomOf(L5)) + G.ZONE, L5.rows)
end

-- 5. Compact: no thing could go up, every thing kept
do
    local bag = bagOf("Base.Bag_ALICEpack", 25)
    local cols = G.getSize(bag.inv, naked)
    local items = {}
    for i = 1, 14 do items[i] = bag.inv:add(thing(i % 3 == 0 and "T.Book" or (i % 3 == 1 and "T.Bottle" or "T.Can"))) end
    -- scattered with holes, far down
    local y = 0
    for i, it in ipairs(items) do
        local s = SIZES[it.ft]
        it.md.knox = {k = G.containerKey(bag.inv, naked), x = (i * 3) % (cols - s[1] + 1), y = y, r = 0}
        y = y + s[2] + 1
    end
    local L = G.build(bag.inv, naked)
    local b0 = bottomOf(L)
    O.compact({layout = L, container = bag.inv, markDirty = function() end})
    local L2 = G.build(bag.inv, naked)
    local ok, why = sound(L2)
    check("compact: no two on one cell", ok, why)
    check("compact: every thing kept", #L2.placed == #items and #L2.overflow == 0, #L2.placed)
    check("compact: shorter", bottomOf(L2) < b0, bottomOf(L2) .. " >= " .. b0)
    local up = nil
    for _, e in ipairs(L2.placed) do
        local w, h = G.dims(e, e.r)
        for yy = 0, e.y - 1 do
            for xx = 0, L2.cols - w do
                if L2:fits(xx, yy, w, h, e) then up = e.item.ft .. " " .. e.x .. "," .. e.y .. " -> " .. xx .. "," .. yy end
            end
        end
    end
    check("compact: no hole a thing would go up into", up == nil, up)
end

-- 6. a bag's tile by its weight (S1): empty its own, full by weight its grid's, never smaller as it fills
do
    local bag = bagOf("Base.Bag_Schoolbag", 10)
    local w0, h0 = 3, 3
    local pw, ph = G.weightedBag(bag.inv, w0, h0)
    check("bag: empty - its own size", pw == w0 and ph == h0, pw .. "x" .. ph)
    local grew, shrank, last = false, false, w0 * h0
    for _ = 1, 20 do
        bag.inv:add(thing("T.Can", 0.5))
        local w, h = G.weightedBag(bag.inv, w0, h0)
        if w * h < last then shrank = true end
        if w * h > w0 * h0 then grew = true end
        last = w * h
    end
    check("bag: grows with the weight", grew, last)
    check("bag: never smaller as it fills", not shrank, "shrank")
    local total = G.totalCells(bag.inv, nil)
    check("bag: full - about its grid's cells", last >= total and last <= total * 1.6, last .. " vs " .. total)
    bag.inv:add(thing("T.Can", 50))
    local w2, h2 = G.weightedBag(bag.inv, w0, h0)
    check("bag: over its limit - no bigger than full", w2 * h2 == last, (w2 * h2) .. " vs " .. last)
    check("bag in a bag: never refused for its growth", G.nestRefusal(thing("T.Can"), bag.inv, naked) == nil, "refused")
end

-- 7. a floor of 400 things never placed: one build lays them all out, the next keeps them (time)
do
    local floor = container(50, "floor")
    for i = 1, 400 do floor:add(thing(i % 4 == 0 and "T.Bottle" or "T.Can")) end
    local L = G.build(floor, naked)
    local L2 = G.build(floor, naked)
    check("floor: all 400 placed", #L.placed == 400 and #L.overflow == 0, #L.placed)
    local ok, why = sound(L2)
    check("floor: sound", ok, why)
end

-- 8. pockets: whole rows, no limit
do
    KnoxGrid.pocketCells = function() return 10 end
    local cols, rows, limit = G.getSize(naked.inv, naked)
    check("pockets: whole rows", limit == nil and rows == math.ceil(10 / cols), tostring(limit))
end

-- Deterministic mixed containers (audit 2026-12-13). Check actual item identities,
-- not just the total or area: a duplicate can otherwise mask a loss.
local function verify(L, c)
    local seen = {}
    local ok, why = sound(L)
    if not ok then return false, why end
    for _, e in ipairs(L.placed) do
        if not e.ghost and not e.reserved then
            local w, h = G.dims(e, e.r)
            if L:cellAt(e.x, e.y) ~= e or L:cellAt(e.x+w-1, e.y+h-1) ~= e then return false, "cell index" end
            if #e.items > KnoxFootprint.stack(e.item) then return false, "stack overflow" end
            for _, it in ipairs(e.items) do
                if seen[it] or it:getContainer() ~= c then return false, "duplicate or wrong container" end
                seen[it] = true
            end
        end
    end
    for _, it in ipairs(c.items) do
        if not seen[it] then return false, "lost " .. it:getFullType() end
    end
    return true
end

do
    SIZES["T.Pin"] = {1, 1, 7}
    local kinds = {"T.Pin", "T.Box", "T.Can", "T.Bottle", "T.Book", "T.Pin", "T.Can", "T.Pin"}
    local rules = {"dense", "weight", "zones", "name"}
    local seed = 627
    local function rand(n)
        seed = (seed * 48271) % 2147483647
        return seed % n
    end
    local oldLock = KnoxActions.isLocked
    KnoxActions.isLocked = function(e) return e.item.locked end
    for round = 1, 40 do
        free(round % 3 ~= 0)
        local c = round % 2 == 0 and bagOf("Base.Bag_Schoolbag", 15).inv or container(50, "floor")
        local key = G.containerKey(c, naked)
        for i = 1, 25 + rand(25) do
            local it = c:add(thing(kinds[1 + rand(#kinds)], (1 + rand(18)) / 10))
            it.o.cat = ({"info", "mat", "misc", "food"})[1 + rand(4)]
            it.md.knox = {k = key, x = rand(6), y = rand(30), r = rand(2)}
            if it.ft == "T.Pin" then it.md.knoxS = "g" .. rand(3) end
            it.locked = rand(6) == 1
        end
        local L = G.build(c, naked)
        local function validate(label)
            local ok, why = verify(L, c)
            check("mixed " .. round .. label, ok, why)
        end
        validate(" build")
        local function view() return {layout = L, container = c, markDirty = function() end} end
        if L.free then
            O.compact(view())
            L = G.build(c, naked)
            validate(" compact")
        end
        O.sort(view(), rules[1 + round % 4])
        L = G.build(c, naked)
        validate(" sorted")
        free(not L.free)
        L = G.build(c, naked)
        validate(" switched")
        free(not L.free)
        L = G.build(c, naked)
        validate(" restored")
    end
    KnoxActions.isLocked = oldLock
end

-- First opening a big, unsorted bag: count actual cell probes and item type
-- lookups. The signature includes every tile's position and orientation in
-- original item order (before this audit, 2026-12-13).
do
    free(true)
    local function fill(n, different, rows, template, expected)
        local bag = bagOf("Base.AuditBag",60)
        local inv = bag.inv
        G.freeSize[inv] = {cols = 10, rows = rows}
        local entries, sig, probes, names = {}, 0, 0, 0
        local mt = getmetatable(G.build(inv,naked,true))
        local fits = mt.fits
        mt.fits = function(self, ...) probes = probes + 1 return fits(self, ...) end
        local function fullType(it) names = names + 1 return it.ft end
        for i = 1, n do
            local ft = "T." .. tostring(i % different)
            SIZES[ft] = {1,1}
            local it = inv:add(thing(ft))
            it.getFullType = fullType
            if template then
                entries[i] = {x = (n-i)%10, y = math.floor((n-i)/10), t = "T.Orig" .. tostring(i % different),
                              c = "misc", w = 1, h = 1, r = 0}
            end
        end
        if template then bag.md.knoxT = {main = {cols = 10, e = entries}} end
        local L = G.build(inv, naked)
        mt.fits = fits
        for _, it in ipairs(inv.items) do
            local p = it.md.knox
            sig = (sig * 131 + p.x * 2 + p.y * 23 + p.r) % 1000000007
        end
        check("new bag: items and positions", sig == expected and verify(L, inv), sig)
        check("new bag: no full rescan", probes < n * 23 and names < n * 6, probes .. ", " .. names)
        check("new bag: no residual index", not L.sameThings and not L.templateEntries and not L.placingMany)
    end
    fill(400, 1, 40, false, 555565173)
    fill(300, 300, 6, false, 447074251)
    fill(300, 25, 30, true, 571765830)
end

-- An operation count, not a time threshold: 1,500 identical tiles used to
-- examine 1,125,750 cells each on Compact and Sort.
do
    free(true)
    local floor = container(50, "floor")
    local key = G.containerKey(floor, naked)
    for i = 1, 1500 do
        local it = floor:add(thing("T.Can"))
        it.md.knox = {k = key, x = 1, y = 2*i, r = 0}
    end
    local L = G.build(floor, naked)
    local mt, probes = getmetatable(L), 0
    local fits = mt.fits
    mt.fits = function(self, ...) probes = probes + 1 return fits(self, ...) end
    local function view() return {layout = L, container = floor, markDirty = function() end} end
    O.compact(view())
    check("large compact: linear probes", probes < 4500, probes)
    L = G.build(floor, naked)
    check("large compact: identities", verify(L, floor))
    check("large compact: exact bottom", bottomOf(L) == math.ceil(1500 / L.cols))
    probes = 0
    O.sort(view(), "dense")
    check("large sort: linear probes", probes < 4500, probes)
    mt.fits = fits
    L = G.build(floor, naked)
    check("large sort: identities", verify(L, floor))
    local same = true
    for i, it in ipairs(floor.items) do
        local p = it.md.knox
        if p.x ~= (i-1) % L.cols or p.y ~= math.floor((i-1)/L.cols) then same = false break end
    end
    check("large sort: every position", same)
end

print(string.format("DONE pass=%d fail=%d", pass, fail))
