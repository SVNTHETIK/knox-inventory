-- Author, 2026-12-30. An item in an open bag can change while its ID,
-- position, owner and the container's item count all remain the same.
local G, F, N = KnoxGrid, KnoxFootprint, KnoxNet
local failure
local function check(ok, label)
    if not ok then
        -- withOverrides catches exceptions after restoring the editor.
        failure = failure or label
        error(failure)
    end
    checked = checked + 1
end

local function fresh(c)
    c:getItems():clear()
    G.fixedSize[c], G.freeSize[c] = nil, nil
    fill(c, 86, "Nails")
    fill(c, 2, "9mmClip")
    fill(c, 2, "WaterBottle")
    fill(c, 2, "Apple")
    fill(c, 2, "Socks_Long")
    local v = KnoxGridView:new(0, 0, c, 0)
    v:prerender()
    return v
end

local function compare(v, reason)
    local native = knoxGridCollect
    knoxGridCollect = nil
    local a, b = v.layout, G.build(v.container, owner, true, true)
    knoxGridCollect = native
    check(a.cols == b.cols and a.rows == b.rows and a.key == b.key and a.itemCount == b.itemCount
        and #a.placed == #b.placed and #a.overflow == #b.overflow and G.cellsOf(a) == G.cellsOf(b), reason .. " size")
    for _, list in ipairs({"placed", "overflow"}) do
        for i, e in ipairs(a[list]) do
            local f = b[list][i]
            check(f.item == e.item and f.w == e.w and f.h == e.h and e.x == f.x and e.y == f.y
                and e.r == f.r and #e.items == #f.items, reason .. " tile " .. i)
            for j, it in ipairs(e.items) do check(f.items[j] == it, reason .. " member " .. j) end
        end
    end
end

local function refresh(v, same, reason)
    local L = v.layout
    NOW_MS = NOW_MS + 501
    G.frame = G.frame + 1
    v:prerender()
    check(v.builtMs == NOW_MS, reason .. " missed look-over")
    check((L == v.layout) == same, reason .. " changed layout")
    if v.layout.transient then
        -- One pass can regroup arrivals into an existing stack, which
        -- changes their split IDs. Only the settled order may be reused.
        check(not same and not v.layout.gridSnapshot, reason .. " transitional layout")
    else
        compare(v, reason)
    end
end

local function test(c)
    check(G.standardRules(), "own timer")
    local v, items = fresh(c), c:getItems()
    check(v.layout.gridSnapshot and #v.layout.gridCheck == 8, "mixed snapshot")
    refresh(v, true, "idle")
    local a, b = items:get(86), items:get(87)
    check(G.stackKey(a) ~= G.stackKey(b), "loaded magazine")
    b:setCurrentAmmoCount(a:getCurrentAmmoCount())
    refresh(v, false, "rounds changed")
    refresh(v, true, "same rounds")
    KnoxMagKnown = {hide = true, is = function(it) return it == a end}
    refresh(v, false, "one count hidden")
    refresh(v, true, "unknown magazine")
    KnoxMagKnown = nil
    refresh(v, false, "both visible")
    local first = v.layout.placed[1]
    first.draw, first.kinds = {}, {}
    refresh(v, true, "redraw mixed tiles")
    check(first.draw == nil and first.kinds == nil, "repaint a mixed item")
    local part = items:get(8)
    part:getModData().knoxS = "split"
    refresh(v, false, "unplaced item rejoins existing stack")
    check(v.layout.transient, "position conflict")
    refresh(v, false, "after join")
    refresh(v, true, "settled after join")
    part:getModData().knoxS = "split"
    G.writePlace({item = part, items = {part}}, v.layout.key, 0, v.layout.bottom + 1, 0)
    refresh(v, false, "manual split at a free cell")
    check(part:getModData().knoxS == "split", "manual split retained")
    refresh(v, true, "split ready")
    local old = G.stackKey
    G.stackKey = function(...) return old(...) end
    refresh(v, false, "foreign callbacks")
    check(not v.layout.gridSnapshot, "no caching foreign answers")
    G.stackKey = old
    refresh(v, false, "restore")
    refresh(v, true, "timer restored")
    local food = items:get(90)
    check(F.withOverrides({["Base.Apple"] = {stack = 2, w = 1, h = 1}}, function()
        for i = 90, 91 do
            local apple = items:get(i)
            apple:setOffAgeMax(1000000000)
            apple:setOffAge(1000000000)
            apple:setIsCookable(false)
            apple:setHungChange(0)
            apple:setBaseHunger(0)
        end
        refresh(v, false, "editor enables stacking")
        check(G.isStackable(food), "plain food")
        refresh(v, true, "clean")
        food:setPoisonPower(10)
        check(not G.isStackable(food), "poisoned food")
        refresh(v, false, "poison separates stack")
        if v.layout.transient then refresh(v, false, "settle split") end
        refresh(v, true, "remains separate")
        food:setPoisonPower(0)
        refresh(v, false, "safe again")
        food:getModData().printMedia = 23
        refresh(v, false, "print key")
        food:getModData().printMedia = nil
        refresh(v, false, "original name")
        return true
    end), "food rules")
    refresh(v, false, "editor defaults restored")
    refresh(v, true, "restored rules")
    v:markDirty()
    refresh(v, false, "explicit change")
    refresh(v, true, "no change")
    hideType(b, true)
    refresh(v, false, "hidden")
    check(not v.layout.gridSnapshot, "cannot reuse hidden item")
    hideType(b, false)
    refresh(v, false, "back")
    refresh(v, true, "same visible items")
    check(F.withOverrides({["Base.Socks_Long"] = {stack = 2}}, function()
        local sock = items:get(92)
        check(G.isStackable(sock), "clean clothing can share a tile")
        refresh(v, false, "combine clothing")
        refresh(v, true, "still clean")
        sock:setDirtiness(20)
        check(not G.isStackable(sock), "soiled")
        refresh(v, false, "dirty clothing on a separate tile")
        if v.layout.transient then refresh(v, false, "settle clothes") end
        refresh(v, true, "still dirty")
        sock:setDirtiness(0)
        sock:setWetness(25)
        check(not G.isStackable(sock), "wet")
        sock:setWetness(0)
        sock:setBloodLevel(50)
        check(not G.isStackable(sock), "bloody")
        sock:setBloodLevel(0)
        refresh(v, false, "cleaned")
        return true
    end), "clothing rules")
    refresh(v, false, "default clothing rule")
    local n = items:size()
    items:remove(items:get(n - 1))
    fill(c, 1, "Socks_Long")
    check(items:size() == n, "replacement")
    refresh(v, false, "replace, same size")
end

test(pack)
clientMode(true)
test(pack)
clientMode(false)
