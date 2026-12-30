-- Author's grid audit, 2026-12-30. Exercise the actual B42 global
-- and all of KnoxGrid.build, with the original Lua route as the oracle.
local G, F, N = KnoxGrid, KnoxFootprint, KnoxNet
local collect = assert(knoxGridCollect)
checked = 0
local function check(ok, why)
    assert(ok, why)
    checked = checked + 1
end

-- Compare every key in both directions. Require identical sharing too:
-- each occupied cell must point to its own tile in placed/overflow.
local function diff(a, b, map, back)
    if a == b then return end
    if type(a) ~= "table" or type(b) ~= "table" then return ": " .. tostring(a) .. " vs " .. tostring(b) end
    if map[a] or back[b] then
        if map[a] ~= b or back[b] ~= a then return ": alias" end
        return
    end
    if getmetatable(a) ~= getmetatable(b) then return ": metatable" end
    map[a], back[b] = b, a
    for k, v in pairs(a) do
        local d = diff(v, b[k], map, back)
        if d then return "." .. tostring(k) .. d end
    end
    for k in pairs(b) do if a[k] == nil then return ": extra " .. tostring(k) end end
end

local function same(a, b, label)
    local why = diff(a, b, {}, {})
    check(not why, label .. (why or ""))
end

local function cells(c, before)
    local items, state = c:getItems(), {}
    for i = 0, items:size() - 1 do
        local md = items:get(i):getModData()
        if before then
            local old = before[i]
            md.knox, md.knoxS, md.knoxP, md.knoxH = old.knox, old.knoxS, old.knoxP, old.knoxH
        else
            local saved = {}
            for k, v in pairs(md) do saved[k] = v end
            state[i] = saved
        end
    end
    return state
end

local function compare(label, c, want, write, player)
    local p, calls, accepted = player or owner, 0, false
    local before = write and cells(c)
    knoxGridCollect = function(box, who, types, overrides, entities, tally)
        calls = calls + 1
        check(box == c and who == p and types == KnoxFootprintData and overrides == F.overrides, label .. " parameters")
        accepted = collect(box, who, types, overrides, entities, tally)
        if accepted then
            check(entities.mixed == (want == "mixed" and true or nil), label .. " marker")
        else
            same(entities, setmetatable({}, getmetatable(entities)), label .. " rejected tiles")
            same(tally, {}, label .. " rejected counts")
        end
        return accepted
    end
    N.out, N.outOrder = {}, {}
    local candidate = G.build(c, p, not write, true)
    if want == "mixed" then want = true end
    check(calls <= 1 and (want == "skip" and calls == 0 or accepted == want), label .. " route")
    local saved, out, order = write and cells(c), N.out, N.outOrder
    if before then cells(c, before) end
    knoxGridCollect, N.out, N.outOrder = nil, {}, {}
    local original = G.build(c, p, not write, true)
    same(candidate, original, label)
    if write then
        same(saved, cells(c), label .. " modData")
        same(out, N.out, label .. " queued edits")
        same(order, N.outOrder, label .. " edit order")
    end
    -- cellsOf can augment the tally of worn and moving items. Compare
    -- before and after the first visit and after reuse of its result.
    local used = G.cellsOf(candidate)
    check(used == G.cellsOf(original) and used == G.cellsOf(candidate)
        and used == G.usedCells(c), label .. " cells used")
    same(candidate, original, label .. " after count")
    knoxGridCollect = collect
    return candidate
end

local function seed(c, count, name)
    c:getItems():clear()
    fill(c, count, name or "Nails")
    G.fixedSize[c] = {cols = 10, rows = 8}
    G.freeSize[c] = nil
    return c:getItems()
end

-- Thresholds, tiles below, at and above a stack limit, multiple full
-- tiles plus a last partial tile. No limit field on a singleton group.
for _, n in ipairs({0, 1, 63, 64, 79, 80, 81, 1024, 32768, 32769}) do
    seed(shelf, n)
    local want = n >= 64 and n <= 32768
    local L = compare("nails " .. n, shelf, want)
    local limit = n > 0 and F.stack(shelf:getItems():get(0)) or 1
    check(#L.placed == math.ceil(n / limit), "tile count " .. n)
end
local items = seed(shelf, 600, "Stone2")
G.freeSize[shelf] = {cols = 10, rows = 3}
for i = 0, 599 do
    local md = items:get(i):getModData()
    md.knox = {k = G.containerKey(shelf, owner), x = i % 10, y = math.floor(i / 10), r = i % 2}
end
local stones = compare("reopen 600", shelf, true)
check(#stones.placed == 600 and #stones.overflow == 0 and G.cellsOf(stones) == 600, "600 saved cells")

items = seed(pack, 0)
for i = 1, 29 do
    for _, ft in ipairs({"Nails", "Sheet", "Battery", "LargeStone", "SheetMetal", "Thread"}) do
        fill(pack, 1, ft)
        local it = items:get(items:size()-1)
        if i % 3 == 0 then it:getModData().knoxS = "я|組" end
    end
end
fill(pack, 1, "Tarp")
local mix = compare("mixed types, partial charges, overflow", pack, true)
check(mix.tally["Base.Tarp|"].limit == nil and mix.tally["Base.Nails|я|組"].n == 9
    and mix.tally["Base.SheetMetal|"].area == 8 and #mix.overflow > 0, "mixed tally")
G.freeSize[pack] = {cols = 8, rows = 4}
compare("assign new cells and merge loose stacks", pack, true, true)
compare("reopen merged stacks", pack, true, true)

items = seed(pack, 97)
for i = 0, 96 do
    local md = items:get(i):getModData()
    md.knoxS = i == 96 and "" or ("part" .. (i % 7))
    if i % 4 == 0 then md.knox = {k = "i65", x = 1, y = 0, r = 1} end
end
items:get(1):getModData().knoxH = {k = "i65", x = 1, y = 0, r = 0}
items:get(6):getModData().knox = {k = "p", x = 22, y = 1}
items:get(7):getModData().knox = "old format"
clientMode(true)
compare("MP collisions and returning home", pack, true, true)
check(#N.outOrder > 0, "MP edits were exercised")
clientMode(false)
compare("settled MP cells", pack, true)

-- A returning member joins a stack already placed by its first item.
-- Clear that bag's home, including on the next tile, never a different bag's.
for _, mode in ipairs({"plain", "mixed"}) do
    items = seed(pack, 600)
    if mode == "mixed" then
        fill(pack, 1, "Apple")
        items:get(600):getModData().knox = {k="i65", x=5, y=4, r=0}
    end
    local limit = F.stack(items:get(0))
    check(limit > 2 and limit < 300, "home fixture")
    for i = 0, 599 do
        items:get(i):getModData().knox = {k="i65", x=math.floor(i/limit)%10, y=math.floor(i/limit/10), r=0}
    end
    local a, b = items:get(1):getModData(), items:get(limit+1):getModData()
    local other = items:get(limit+2):getModData()
    a.knoxH, b.knoxH, other.knoxH = a.knox, b.knox, {k="i99", x=0, y=0, r=0}
    a.knox, b.knox = {k="p", x=3, y=4, r=0}, {k="p", x=5, y=6, r=0}
    clientMode(true)
    compare("home "..mode, pack, mode == "plain" and true or "mixed", true)
    clientMode(false)
    check(not a.knoxH and a.knox.x == 0 and not b.knoxH and b.knox.x == 1 and other.knoxH.k == "i99"
        and #N.outOrder == 4, "home confirmation")
end

-- A foreign cell at either end of a pocket stack. Only those two
-- members should be saved, including with a mixed fast collection.
for _, mode in ipairs({"plain", "mixed"}) do
    local pockets = owner:getInventory()
    items = seed(pockets, 67)
    if mode == "mixed" then fill(pockets, 1, "Apple") end
    compare("seed "..mode, pockets, mode == "plain" and true or "mixed", true)
    local a, b = items:get(0):getModData(), items:get(2):getModData()
    local first = items:get(1):getModData().knox
    a.knox, b.knox = {k="i71", x=8, y=4, r=0}, {k="i72", x=4, y=1, r=0}
    clientMode(true)
    compare("pickup "..mode, pockets, mode == "plain" and true or "mixed", true)
    clientMode(false)
    check(a.knox.k == "p" and b.knox.k == "p" and a.knox.x == first.x and b.knox.x == first.x
        and #N.outOrder == 2, "pocket tail")
end
owner:getInventory():getItems():clear()
owner:getInventory():getItems():add(pack:getContainingItem())

-- Special types keep the original rules, even near the end of the list.
for _, ft in ipairs({"Apple", "Toolbox", "WaterBottle", "9mmClip"}) do
    seed(shelf, 64)
    fill(shelf, 2, ft)
    compare("mixed " .. ft, shelf, "mixed")
end
seed(shelf, 64)
fill(shelf, 1, "Nails", false)
compare("missing modData", shelf, false)

items = seed(shelf, 64)
fill(shelf, 1, "Remote")
local tail = items:get(64)
local md = tail:getModData()
hideType(tail, true)
check(tail:isHidden(), "hidden fixture")
compare("hidden", shelf, "mixed")
hideType(tail, false)
tail:setCondition(4, false)
check(compare("damaged", shelf, "mixed").loose > 0, "damaged item not counted as stackable")
tail:setCondition(5, false)
tail:setContainer(pack)
compare("missing from actual container", shelf, "mixed")
tail:setContainer(shelf)
md.knoxS = 42
compare("numeric stack id", shelf, "mixed")
md.knoxS = nil
setmetatable(md, {})
compare("custom modData", shelf, "mixed")
setmetatable(md, nil)
md.knoxP = {k = G.containerKey(shelf, owner), x = 1, y = 2, r = 1}
compare("pending cell", shelf, "mixed", true)
check(md.knoxP == nil and md.knox.x == 1, "pending confirmed")
compare("after confirmation", shelf, true)

-- An entry may also be rejected during construction. The original
-- tables must still be empty when Lua continues with its own pass.
local packed = KnoxFootprintData["Base.Remote"]
for _, bad in ipairs({true, "112", 110, 211.5, 1, 0}) do
    KnoxFootprintData["Base.Remote"] = bad
    compare("bad footprint " .. tostring(bad), shelf, false)
end
KnoxFootprintData["Base.Remote"] = nil
compare("unknown footprint", shelf, "mixed")
KnoxFootprintData["Base.Remote"] = packed
check(F.withOverrides({["Base.Nails"] = {stack = 2, w = 3, h = 2}}, function()
    local L = compare("user recipe", shelf, false)
    local t = L.tally["Base.Nails|"]
    return t.limit == 2 and t.area == 6
end), "override was honored")
check(F.withOverrides({["Base.Thread"] = {stack = 2}}, function()
    return compare("unrelated override", shelf, true) ~= nil
end), "unrelated override failed")

-- A queued move may have no pending cell at all. The item must still
-- be counted for load and represented by its ghost, never collected.
local q = {}
ISTimedActionQueue = {queues = {[owner] = {queue = q}}}
G.track(owner, {tail}, {kind = "grid", key = G.containerKey(shelf, owner),
    x = 1, y = 2, r = 1, container = shelf}, nil, function() q[1] = {maxTime = 100} end)
local moving = compare("queued action", shelf, "skip")
check(#moving.moved == 1 and moving.moved[1].item == tail and moving:cellAt(1,2).ghost, "moving item")
q[1] = nil
G.onFrame()
compare("queue finished", shelf, true)

local pockets = other:getInventory()
items = seed(pockets, 67)
tail = items:get(66)
tail:setAttachedSlot(1)
check(#compare("hotbar slot", pockets, false, false, other).away == 1, "equipped hotbar")
tail:setAttachedSlot(-1)
other:setPrimaryHandItem(tail)
check(#compare("primary hand", pockets, false, false, other).away == 1, "equipped primary hand")
other:removeFromHands(tail)
check(not other:getPrimaryHandItem(), "primary cleared")
other:setSecondaryHandItem(tail)
check(#compare("secondary hand", pockets, false, false, other).away == 1, "equipped secondary hand")
other:removeFromHands(tail)
check(not other:getSecondaryHandItem(), "secondary cleared")
compare("returned to pockets", pockets, true, true, other)

-- Stack by full type, even if a different mod also has "Nails".
for _, n in ipairs({64, 32768, 32769}) do
    items = seed(shelf, n, "Battery")
    check(items:get(0):getCurrentUses() ~= items:get(1):getCurrentUses(), "different charge levels")
    compare("drainables " .. n, shelf, n <= 32768)
end
seed(shelf, 600)
KnoxFootprintData["Known.Nails"] = 224
for _ = 1, 5 do foreign(shelf, "Known", "Nails") end
local alias = compare("same short name", shelf, true)
local group = alias.tally["Known.Nails|"]
check(group.area == 8 and group.limit == 2 and group.n == 5, "distinct registered types")
foreign(shelf, "Example", "Nails")
compare("unknown short-name collision", shelf, "mixed")
local tricky = foreign(shelf, "Base", "Nails|x")
KnoxFootprintData[tricky:getFullType()] = KnoxFootprintData["Base.Nails"]
compare("separator in type", shelf, false)

-- Exceptions near the end can invalidate hundreds of earlier members.
items = seed(shelf, 600)
items:get(599):setCondition(4, false)
compare("all affected by last", shelf, false)
for _, n in ipairs({1, 60, 300, 301, 600}) do
    seed(shelf, 0)
    for i = 1, 600 do
        fill(shelf, 1, math.floor(i*n/600) ~= math.floor((i-1)*n/600) and "Apple" or "Nails")
    end
    compare("proportion " .. n, shelf, n <= 300 and "mixed" or false, true)
end
items = seed(shelf, 80)
fill(shelf, 1, "Remote")
hideType(items:get(80), true)
fill(shelf, 1, "Battery")
compare("hidden between two groups", shelf, "mixed")
hideType(items:get(80), false)

-- Several special stacks shrink the array of unfinished entries, but
-- neither the order of the remaining entries nor a pending cell may change.
items = seed(shelf, 0)
for i = 1, 70 do
    fill(shelf, 1, "Nails")
    fill(shelf, 1, "Battery")
    if i % 4 == 0 then fill(shelf, 1, "LargeStone") end
end
items:get(1):getModData().knoxP = {k = G.containerKey(shelf, owner), x = 2, y = 2, r = 1}
compare("whole-type exclusion", shelf, "mixed", true)
compare("all types recognized again", shelf, true)
check(F.withOverrides({["Base.Battery"] = {stack = 2, w = 3, h = 2}}, function()
    clientMode(true)
    local L = compare("interleaved MP", shelf, "mixed", true)
    clientMode(false)
    return L.tally["Base.Battery|"].limit == 2 and L.tally["Base.Battery|"].area == 6
end), "mixed override")

-- An older Lua script must receive either a complete result or no
-- result at all. In particular it cannot handle a list with raw items.
seed(shelf, 80)
local function direct()
    local entities, tally = {}, {}
    local ok = collect(shelf, owner, KnoxFootprintData, F.overrides, entities, tally)
    if not ok then
        same(entities, {}, "old caller partial entries")
        same(tally, {}, "old caller partial tally")
    end
    return ok
end
check(direct(), "old caller accepts fully prepared tiles")
fill(shelf, 1, "Apple")
check(not direct(), "old caller declined mixed results")
for _, entry in ipairs({{G, "hotbarSlot"}, {G, "isStackable"}, {G, "stackKey"}, {G, "stackLimit"},
        {F, "isSmoke"}, {F, "resolveRaw"}, {F, "get"}, {F, "stack"}}) do
    local tab, key = entry[1], entry[2]
    local original = tab[key]
    tab[key] = function(...) return original(...) end
    compare("overridden " .. key, shelf, "skip")
    tab[key] = original
end

-- Real KnoxPerf wrappers must still permit both collection paths. A
-- foreign callback installed over a timer must never opt in by mistake.
for name, tab in pairs({KnoxGrid = G, KnoxFootprint = F}) do
    for _, fn in pairs(tab) do
        if type(fn) == "function" then knoxFile(fn, "shared/Knox/" .. name .. ".lua") end
    end
end
local original = G.stackKey
fire("OnGameStart")
fire("OnPreUIDraw")
local P = KnoxPerf
check(P.on and P.rules[G.stackKey] == original and G.standardRules(), "timed grid rules")
collect = knoxGridCollect
compare("active timer", shelf, "mixed")
P.setDetail(true)
check(P.detail, "detailed timer active")
seed(shelf, 80)
compare("detailed timer", shelf, true)
items = shelf:getItems()
items:get(79):setCondition(4, false)
compare("detailed timer fallback", shelf, false)
check(P.recs["knoxGridCollect (Java)"].calls >= 3, "collector was timed")
items:get(79):setCondition(5, false)
local timer = G.stackKey
G.stackKey = foreignFile(function(...) return timer(...) end)
P.refresh()
compare("foreign wrapper on timer", shelf, "skip")
G.stackKey = original
P.refresh()
P.setDetail(false)
