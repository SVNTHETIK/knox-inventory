-- Sort (KnoxOrder.sort) in a bag with compartments (KnoxBagShapes), outside the game
-- (tools/order/test.ps1): after every rule each thing lies whole inside one
-- compartment, nothing that had room is left out, and the result is stable.

local G, O, S = KnoxGrid, KnoxOrder, KnoxBagShapes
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
local function container(capacity)
    local c = {items = {}, capacity = capacity}
    function c:getItems() return list(self.items) end
    function c:getContainingItem() return self.holder end
    function c:getType() return "bag" end
    function c:getParent() return nil end
    function c:getCapacity() return self.capacity end
    function c:add(it) table.insert(self.items, it); it.container = self; return it end
    return c
end

-- a thing with a size of its own (KnoxFootprint's answer is fixed for the test)
local function thing(ft, w, h, cat, stack)
    local it = {ft = ft, md = {}, o = {cat = cat}, classes = {InventoryItem = true}, id = nextId, w = w, h = h, stack = stack}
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
    function it:getActualWeight() return 0.5 end
    function it:getUnequippedWeight() return self:getActualWeight() end
    function it:getTex() return nil end
    return it
end
-- the sizes: what KnoxFootprint gives each test type
local SIZES = {}
local realGet, realStack = KnoxFootprint.get, KnoxFootprint.stack
KnoxFootprint.get = function(item) local s = SIZES[item.ft]; if s then return s[1], s[2] end return realGet(item) end
KnoxFootprint.stack = function(item) local s = SIZES[item.ft]; if s then return s[3] or 1 end return realStack(item) end
KnoxFootprint.isSmoke = function() return false end
G.isStackable = function(item) local s = SIZES[item.ft]; return s ~= nil and (s[3] or 1) > 1 end

local function bagOf(ft, cap)
    local bag = thing(ft, 2, 2, "clo")
    bag.classes.InventoryContainer = true
    bag.inv = container(cap)
    bag.inv.holder = bag
    function bag:getInventory() return self.inv end
    return bag
end

local naked = {inv = container(50)}
function naked:getInventory() return self.inv end
function naked:getWornItems() return list({}) end
function naked:getPrimaryHandItem() return nil end
function naked:getSecondaryHandItem() return nil end
function naked:isEquipped() return false end

--- Every thing of the layout whole inside one compartment (or in the rows under it).
local function allInside(L)
    for _, e in ipairs(L.placed) do
        local w, h = G.dims(e, e.r)
        if e.y < L.baseRows then
            local p = L:partAt(e.x, e.y)
            if not p or p ~= L:partAt(e.x + w - 1, e.y + h - 1) then return false, e.item.ft .. " at " .. e.x .. "," .. e.y end
        end
    end
    return true
end

SIZES["T.Bat"] = {1, 4}
SIZES["T.Bottle"] = {1, 2}
SIZES["T.Book"] = {2, 2}
SIZES["T.Can"] = {1, 1, 10}
SIZES["T.Pills"] = {1, 1, 5}
SIZES["T.Rifle"] = {1, 6}

for _, family in ipairs({"Bag_Schoolbag", "Bag_ALICEpack", "Bag_BigHikingBag", "Bag_ChestRig", "Bag_DuffelBag", "Toolbox"}) do
    local ft = "Base." .. family
    local shape = S.forType(ft)
    for _, rule in ipairs(O.RULES) do
        KnoxTheme.settings["order.rule"] = rule
        local bag = bagOf(ft, 15)
        local inv = bag.inv
        -- a mix that fills it about half
        local fill = math.floor(shape.cells * 0.5)
        local adds = {"T.Book", "T.Bottle", "T.Can", "T.Can", "T.Pills", "T.Bat", "T.Can", "T.Bottle"}
        local used, i = 0, 0
        while used < fill do
            i = i + 1
            local ft2 = adds[(i - 1) % #adds + 1]
            local s = SIZES[ft2]
            inv:add(thing(ft2, s[1], s[2], ft2 == "T.Book" and "info" or (ft2 == "T.Bat" and "wpn" or "food")))
            used = used + s[1] * s[2]
        end
        local L = G.build(inv, naked)
        local over0 = #L.overflow
        local ok0, why0 = allInside(L)
        check(family .. " " .. rule .. ": built inside the compartments", ok0, why0)
        O.sort({layout = L, container = inv, markDirty = function() end}, rule)
        local L2 = G.build(inv, naked)
        local ok, why = allInside(L2)
        check(family .. " " .. rule .. ": sorted inside the compartments", ok, why)
        check(family .. " " .. rule .. ": nothing more left out", #L2.overflow <= over0, #L2.overflow .. " > " .. over0)
        -- stable: sorting twice changes nothing
        O.sort({layout = L2, container = inv, markDirty = function() end}, rule)
        local L3 = G.build(inv, naked)
        local same = true
        for _, e in ipairs(L2.placed) do
            for _, e3 in ipairs(L3.placed) do
                if e3.item == e.item and (e3.x ~= e.x or e3.y ~= e.y) then same = false end
            end
        end
        check(family .. " " .. rule .. ": a second sort keeps it", same, "moved")
    end
end

-- a thing too long for any compartment of the chest rig: it lies under it, not across
do
    local rig = bagOf("Base.Bag_ChestRig", 5)
    rig.inv:add(thing("T.Rifle", 1, 6, "wpn"))
    local L = G.build(rig.inv, naked)
    check("chest rig: a rifle doesn't go in", #L.overflow == 1, #L.overflow)
    check("chest rig: it lies in the rows under it", L.overflow[1] and L.overflow[1].y >= L.baseRows, "inside")
end

do
    local inv = bagOf("Base.Bag_DuffelBag", 15).inv
    inv:add(thing("T.Can", 1, 1, "food"))
    inv:add(thing("T.Book", 2, 2, "info"))
    local settings = KnoxTheme.settings
    local saved = settings["order.cats"]
    settings["order.cats"] = "food,info"
    local layout = G.build(inv, naked)
    local unchanged = O.previewSort(layout, "zones")
    local proposed = O.previewSort(layout, "zones", {"info", "food"})
    check("category preview uses the provisional order", proposed.placed[1].item.ft == "T.Book"
        and unchanged.placed[1].item.ft == "T.Can")
    check("hovering over a new category position does not save it", settings["order.cats"] == "food,info")

    settings["order.cats"] = "info,food"
    O.sort({layout = layout, container = inv, markDirty = function() end}, "zones")
    local actual = G.build(inv, naked)
    local expected = {}
    for _, e in ipairs(proposed.placed) do expected[e.item] = e end
    local equal = #actual.placed == #proposed.placed
    for _, e in ipairs(actual.placed) do
        local p = expected[e.item]
        equal = equal and p and p.x == e.x and p.y == e.y and p.r == e.r
    end
    check("category preview matches real sort positions and rotation", equal)
    settings["order.cats"] = saved
end

-- Adjacent differences below the weight tolerance can add up. Match
-- the original order even if every pair of neighbours looks sorted.
do
    local inv = container(30)
    for i, ft in ipairs({"T.A", "T.B", "T.C"}) do
        SIZES[ft] = {1,1}
        local it = inv:add(thing(ft, 1, 1, "info"))
        it.mass = 0.1 + (i-1)*0.0008
        function it:getUnequippedWeight() return self.mass end
        it.md.knox = {k = G.containerKey(inv, naked), x = i-1, y = 0, r = 0}
    end
    O.sort({layout = G.build(inv, naked), container = inv, markDirty = function() end}, "weight")
    check("weight: close neighbours still sorted as before", inv.items[3].md.knox.x == 0, inv.items[3].md.knox.x)
end

-- A damaged slot must not take the usable part of a player's saved
-- layout down with it (audit, 2026-12-13). No repairs written on a read.
do
    local bag = bagOf("T.Template", 8)
    local inv = bag.inv
    G.fixedSize[inv] = {cols = 4, rows = 4}
    local bad = {
        {x = "0"}, {y = 0/0}, {x = 0.1}, {h = 0}, {w = -1}, {h = "2"}, {r = "one"},
        {r = -1}, {t = 22}, {tex = {}}, {c = 42}, {x = math.huge}, {w = 1.5},
    }
    local list = {false, "bad", {t = "T.A", x = 1, y = 2, w = 1, h = 1, c = "info"}}
    for _, changes in ipairs(bad) do
        local en = {t = "T.A", x = 2, y = 0, w = 1, h = 1, r = 0, c = "info"}
        for k, v in pairs(changes) do en[k] = v end
        table.insert(list, en)
    end
    bag.md.knoxT = {main = {cols = 4, e = list}}
    local empty = G.build(inv, naked)
    local ok, slots = pcall(O.silhouettes, empty)
    check("bad records skipped, one valid silhouette", ok and #slots == 1 and slots[1].y == 2, slots)
    local it = inv:add(thing("T.A", 1, 1, "info"))
    local layout = G.build(inv, naked)
    local sorted, why = pcall(O.sort, {layout = layout, container = inv, markDirty = function() end}, "dense")
    check("sort with damaged layout", sorted and it.md.knox.x == 1 and it.md.knox.y == 2, why)
    check("template untouched", #bag.md.knoxT.main.e == 3 + #bad and list[4].x == "0")
    G.fixedSize[inv] = nil
end

-- Filling by saved places should validate each slot once per pass.
do
    local bag = bagOf("T.TemplateMany", 8)
    local inv = bag.inv
    local list = {}
    local n = 200
    G.fixedSize[inv] = {cols = 10, rows = 20}
    for i = 1, n do
        local ft = "T.Plan" .. tostring(i)
        SIZES[ft] = {1,1}
        inv:add(thing(ft, 1, 1, "info"))
        list[i] = {t = ft, x = (n-i)%10, y = math.floor((n-i)/10), w = 1, h = 1, r = 0, c = "info"}
    end
    bag.md.knoxT = {main = {cols = 10, e = list}}
    local dims, calls = G.dims, 0
    G.dims = function(e,r)
        if e.t then calls = calls + 1 end
        return dims(e,r)
    end
    local layout = G.build(inv, naked)
    G.dims = dims
    check("saved places read once", calls <= n * 2 and calls >= n, calls)
    local same = #layout.placed == n
    for i,it in ipairs(inv.items) do
        local p = it.md.knox
        if not p or p.x ~= list[i].x or p.y ~= list[i].y then same = false break end
    end
    check("all original places", same)
    O.forgetLayout({layout = layout, markDirty = function() end})
    check("forget releases the template", O.silhouettes(layout) == nil)
    G.fixedSize[inv] = nil
end

do
    local oldClient, oldHalo = isClient, HaloTextHelper
    isClient = function() return true end
    local warned = false
    HaloTextHelper = {addBadText = function(player, text)
        warned = player == naked and text == "IGUI_Knox_Order_LayoutFailed"
    end}
    local bag = bagOf("T.Deep", 10)
    local view = {layout = {container = bag.inv, cols = 4, placed = {}}, player = function() return naked end}
    function view:markDirty() self.dirty = true end
    for i = 1, 501 do
        view.layout.placed[i] = {item = thing("T.Pin", 1, 1, "info"), x = 1, y = i, r = 0, w = 1, h = 1}
    end
    O.saveLayout(view)
    local saved = O.layoutOf(bag.inv)
    check("MP: save a deep grid", view.dirty and not warned and #saved.e == 501 and saved.e[501].y == 501)
    local stamp = O.stamp
    view.dirty = false
    view.layout.placed[2].y = 1000000
    O.saveLayout(view)
    check("MP: rejected layout leaves earlier one visible", warned and not view.dirty and O.stamp == stamp
        and O.layoutOf(bag.inv) == saved and saved.e[2].y == 2)
    isClient, HaloTextHelper = oldClient, oldHalo
end
print(string.format("DONE pass=%d fail=%d", pass, fail))
if fail > 0 then error("order regressions") end
