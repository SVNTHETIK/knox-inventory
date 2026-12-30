-- An equipment slot with its ready list (KnoxEquipSlot:render, the inventory's FPS
-- stage 2, 2026-10-29) on the game's Lua with tools/settings/stubs.lua, the real
-- KnoxTheme and KnoxEquipment and a made-up Java part: the slot is written once and
-- played back while it shows the same; under the mouse, with its pick panel open or
-- with an item held over it, it is drawn by Lua as before; the marks over the frame (a
-- move's progress, the item in use, a hint) are drawn after the list, also when it plays.
local T = KnoxTheme
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info and (": " .. tostring(info)) or "")) end
end

-- the Java part: lists begun, ended, played
local J = {begun = 0, ended = 0, played = 0}
local lists = {}
knoxListBegin = function(jo, id) J.begun = J.begun + 1 J.rec = id end
knoxListEnd = function() J.ended = J.ended + 1 lists[J.rec] = true J.rec = nil return true end
knoxListDraw = function(jo, id)
    if not lists[id] then return 0 end
    J.played = J.played + 1
    return 2
end

-- what the slot reads of the rest of Knox
local moving = {leaving = nil, progress = nil, arriving = false}
KnoxGrid.pendingOf = function() return nil end
KnoxGrid.leavingSlot = function() return moving.leaving, moving.progress end
KnoxGrid.arrivingSlot = function() return moving.arriving end
KnoxGrid.useOf = function() return moving.use end
KnoxGrid.pendingList = function() return {} end
KnoxDrag = {isActive = function() return moving.drag == true end, entity = {}}
KnoxSlotPicker = {isOpenFor = function() return moving.picker == true end, want = function() end,
    close = function() moving.picker = false end}
KnoxTooltip = {want = function() end}
ISInventoryItem = {renderItemIcon = function(ui) ui:drawRect() end}
T.categoryOf = function() return "misc" end
T.category.misc = T.category.misc or {r = 0.2, g = 0.2, b = 0.2}
function instanceof(o, kind) return o.kind == kind end

local function item(name, kind, cond)
    return {name = name, kind = kind, getConditionMax = function() return cond and 10 or 0 end,
            getCondition = function() return cond or 0 end, getFullType = function() return name end,
            isBroken = function() return false end, IsDrainable = function() return false end,
            getFluidContainer = function() return nil end, getWorldItem = function() return nil end}
end

local hat, cap = item("Hat", "Clothing", 7), item("Cap", "Clothing", 10)
local panel = {playerNum = 0, worn = {head = {hat}}, pendingNow = {}}
function panel:player() return PLAYER end
local slot = KnoxEquipSlot:new(panel, "wear", "head", "Head")
slot:setWidth(60)
slot:setHeight(70)
local overSlot = false
function slot:isMouseOver() return overSlot end
-- (what fits it and whether a held item may go here: not this test's)
function slot:candidates() return {} end
function slot:accepts() return true end

-- one frame: how many draws Lua made
local function frame()
    J.begun, J.ended, J.played = 0, 0, 0
    DRAWN = 0
    clock = clock + 16
    slot:render()
    return DRAWN
end

-- (an item just shown in the slot settles in for 160 ms: frames past that)
local function settle()
    for _ = 1, 15 do frame() end
end

do
    local first = frame()
    check("first frame: written", J.begun == 1 and J.ended == 1 and first > 0, first)
    check("second frame: played, Lua draws nothing", frame() == 0 and J.played == 1 and J.begun == 0)
    check("third frame: played", frame() == 0 and J.played == 1)
end

do
    overSlot = true
    local n = frame()
    check("under the mouse: Lua draws it all", n > 0 and J.begun == 0 and J.played == 0, n)
    overSlot = false
    check("mouse gone: played again", frame() == 0 and J.played == 1)
    moving.picker = true
    check("pick panel open: Lua draws", frame() > 0 and J.played == 0 and J.begun == 0)
    moving.picker = nil
    check("pick panel shut: played", frame() == 0 and J.played == 1)
end

do
    -- another item comes into the slot: written anew, its settling in each frame
    panel.worn.head = {cap}
    check("new item: written", frame() > 0 and J.begun == 1)
    local written = 0
    for _ = 1, 15 do
        frame()
        written = written + J.begun
    end
    check("settling in: written while it moves", written >= 5, written)
    frame()
    check("settled: played", frame() == 0 and J.played == 1)
end

do
    -- the condition drops: written anew
    hat.getCondition = function() return 3 end
    panel.worn.head = {hat}
    settle()
    check("worse condition: played once settled", frame() == 0 and J.played == 1)
    hat.getCondition = function() return 2 end
    check("condition changes: written", frame() > 0 and J.begun == 1)
end

do
    -- two layers: the counter and the arrows, the layer shown is in the key
    panel.worn.head = {hat, cap}
    frame()
    check("two layers: played after", frame() == 0 and J.played == 1)
    slot.layer = 2
    check("other layer: written", frame() > 0 and J.begun == 1)
    settle()
    check("other layer: played", frame() == 0 and J.played == 1)
    slot.layer = 1
    panel.worn.head = {hat}
    settle()
end

do
    -- marks over the frame: drawn by Lua after the played list
    moving.progress = 0.5
    local n = frame()
    check("a move's progress: drawn over the played list", n > 0 and J.played == 1 and J.begun == 0, n)
    moving.progress = nil
    moving.arriving = true
    n = frame()
    check("a hint: drawn over the played list", n > 0 and J.played == 1, n)
    moving.arriving = false
    check("marks gone: nothing from Lua", frame() == 0)
end

do
    -- an item held over another slot changes nothing here; over this one - Lua
    moving.drag = true
    check("dragging elsewhere: played", frame() == 0 and J.played == 1)
    overSlot = true
    KnoxDrag.entity.item = cap
    KnoxDrag.entity.fromBody = false
    check("dragged over it: Lua draws", frame() > 0 and J.played == 0)
    overSlot = false
    moving.drag = nil
end

do
    -- the item leaving the slot (a move away): faded, with its own key
    moving.leaving = cap
    panel.worn.head = {}
    check("leaving: written", frame() > 0 and J.begun == 1)
    moving.leaving = nil
    check("empty slot: written", frame() > 0 and J.begun == 1)
    check("empty slot: played", frame() == 0 and J.played == 1)
end

do
    -- the lists switched off for the measure: Lua alone
    T.listsOff = true
    check("lists off: Lua draws", frame() > 0 and J.played == 0 and J.begun == 0)
    T.listsOff = nil
    check("lists on: written", frame() > 0 and J.begun == 1)
end

do
    -- a mod's own location named after the game's (Spongie Open Jackets, the author 2026-11-13)
    local E = KnoxEquip
    local function slotOf(loc) local m = E.locOf(E.norm(loc)) return m and m.slot end
    check("location: game's own", slotOf("base:Jacket") == "torso")
    check("location: open jacket -> torso", slotOf("SpnOpenCloth:JACKET_OPEN") == "torso")
    check("location: rolled jacket -> torso", slotOf("SpnOpenCloth:JACKET_OPENROLL") == "torso")
    check("location: longest name wins", (E.locOf("jacketbulkyopen") or {}).order == E.LOC.jacketbulky.order)
    check("location: unknown -> accessory", slotOf("SomeMod:Wings") == nil)
    check("location: short names not guessed", slotOf("hatpin") == nil or E.LOC.hat == nil)
end

-- Reusing the column must not alias an old hand or remove a moving layer
-- from the wardrobe. Same count with a different item, then no clothes.
do
    local saved = KnoxGrid.pendingOf
    local scarf = item("Scarf", "Clothing", 8)
    panel.worn.head = {hat, cap, scarf}
    KnoxGrid.pendingOf = function(it) return (it == cap or it == scarf) and moving or nil end
    local shown = slot:contents()
    check("moving layers: filtered", #shown == 1 and shown[1] == hat and #panel.worn.head == 3)
    panel.pendingNow, KnoxGrid.pendingEpoch = {epoch = 20, slots = {}}, 20
    check("no moves: show the worn array", slot:contents() == panel.worn.head)
    KnoxGrid.pendingEpoch = 21
    check("move started since prerender: filter again", #slot:contents() == 1)
    panel.pendingNow = {}
    KnoxGrid.pendingOf = saved
    shown = slot:contents()
    check("layers: restored in order", #shown == 3 and shown[2] == cap and shown[3] == scarf)
    local p, s = hat, cap
    function PLAYER:getPrimaryHandItem() return p end
    function PLAYER:getSecondaryHandItem() return s end
    local hand = KnoxEquipSlot:new(panel, "hand", true)
    local both = KnoxEquipSlot:new(panel, "both")
    check("hands separate", hand:contents()[1] == hat and #both:contents() == 0)
    p = cap
    check("both hands", hand:contents()[1] == cap and both:contents()[1] == cap)
    p, s = nil, nil
    check("empty hands", #hand:contents() == 0 and #both:contents() == 0)
    local w = {}
    function w:size() return #w end
    function w:get(i) return w[i+1] end
    function PLAYER:getWornItems() return w end
    local function wear(it, loc)
        function it:getDisplayCategory() return "clothing" end
        function it:getScriptItem() return nil end
        return {getItem = function() return it end, getLocation = function() return loc end}
    end
    w[1], w[2] = wear(cap, "Hat"), wear(hat, "Full_Hat")
    local a = KnoxEquip.collect(PLAYER)
    check("worn: outermost first", a.head[1] == hat and a.head[2] == cap)
    w[1] = wear(scarf, "Scarf")
    local b = KnoxEquip.collect(PLAYER, a)
    check("worn: replacement at same count", #b.head == 1 and b.head[1] == hat and b.face[1] == scarf)
    w[1], w[2] = nil, nil
    local c = KnoxEquip.collect(PLAYER, b)
    check("worn: cleared", #c.face == 0 and #c.head == 0)

    -- The panel keeps a reusable snapshot. It must see the real references,
    -- locations and hidden changes even when no container count changed.
    local cache = {}
    w[1], w[2] = wear(cap, "Hat"), wear(hat, "Full_Hat")
    KnoxEquip.collect(PLAYER, c, cache)
    local revision = cache.revision
    KnoxEquip.collect(PLAYER, c, cache)
    check("unchanged: reuse sorted layers", revision == cache.revision and c.head[1] == hat)
    w[1] = wear(cap, "Scarf")
    KnoxEquip.collect(PLAYER, c, cache)
    check("same item moved: change slots", #c.head == 1 and c.face[1] == cap)
    w[1] = wear(scarf, "Scarf")
    KnoxEquip.collect(PLAYER, c, cache)
    check("same location: see new item", c.face[1] == scarf and not luaHolds(cache, cap))
    function scarf:getDisplayCategory() return "Hidden" end
    KnoxEquip.collect(PLAYER, c, cache)
    check("same item became hidden", #c.face == 0)
    w[1], w[2] = nil, nil
    KnoxEquip.collect(PLAYER, c, cache)
    check("empty: release old references", not luaHolds(cache, hat) and not luaHolds(cache, scarf))
end

-- Author 2026-12-29. Drive the real equipment refresh through a pooled
-- submenu option. The two shirts share the game's one cached OPEN sample.
do
    local function garment(id)
        return {getID = function() return id end, getFullType = function() return "Base.Shirt" end,
            IsClothing = function() return true end, isBroken = function() return false end}
    end
    local worn, spare, sample = garment(1), garment(2), garment(3)
    local list = {size = function() return 1 end, get = function() return {getItem = function() return worn end} end}
    local player = {getWornItems = function() return list end, getAttachedItems = function() return {size = function() return 0 end} end,
        getPrimaryHandItem = function() end, getSecondaryHandItem = function() end, getVehicle = function() end}
    local function model()
        return {javaObject = {}, setVisible = function(self, on) self.visible = on end,
            getDirection = function() return 3 end, setDirection = function() end, setCharacter = function() end}
    end
    local panel = {model = model(), fitModel = model(), playerNum = 0}
    local enabled, dragging, calls, normal, clicks = true, false, 0, 0, 0
    local last, dest
    T.animOn = function() return false end
    T.switch = function(key) return enabled and key == "tryOn" end
    KnoxDrag = {isActive = function() return dragging end}
    KnoxTooltip = {}
    knoxAvatarHands = function() end
    knoxAvatarMirror = function() end
    knoxAvatarTryOn = function() normal = normal + 1 return true end
    knoxAvatarTryVariant = function(ui, p, original, item)
        calls, last, dest = calls + 1, original, item
        return p == player and ui == panel.fitModel.javaObject
    end
    ISInventoryPaneContextMenu = {
        onClothingItemExtra = function() clicks = clicks + 1 end,
        getItemInstance = function(t) if t == "Base.ShirtOPEN" then return sample end end,
    }
    local option = {onSelect = ISInventoryPaneContextMenu.onClothingItemExtra, target = worn,
        param1 = "Base.ShirtOPEN", param2 = player}
    local menu = {options = {option}, mouseOver = 1, isMouseOut = function(self) return self.outside end}
    KnoxContextMenu = {hover = {}, hoveredOption = function() return option, menu end}
    local function frame(ms)
        clock = clock + ms
        KnoxEquipmentPanel.updateModel(panel, player)
    end
    frame(0)
    frame(299)
    check("variant waits for hover", calls == 0)
    frame(1)
    check("worn shirt preview", calls == 1 and last == worn and dest == sample and panel.fitOnly)
    frame(10)
    check("stable hover", calls == 1)
    option.target = spare
    frame(20)
    check("same option, different source", not panel.fitOnly and calls == 1)
    frame(300)
    check("source dye changes", calls == 2 and last == spare)
    menu.outside = true
    frame(5)
    check("leave restores avatar", not panel.fitOnly and not panel.fitSample and not panel.fitOriginal)
    menu.outside = false
    for _, key in ipairs({"isDisabled", "notAvailable", "subOption"}) do
        option[key] = true
        frame(0)
        frame(400)
        check(key .. " never fits", calls == 2 and not panel.fitOnly)
        option[key] = nil
    end
    option.param2 = {}
    frame(0)
    frame(400)
    option.param2, enabled = player, false
    frame(0)
    frame(400)
    enabled, dragging = true, true
    frame(0)
    frame(400)
    dragging, option.param1 = false, "Base.Missing"
    frame(0)
    frame(400)
    check("invalid, other player, disabled or dragging", calls == 2 and normal == 0 and not panel.fitOnly)
    option.param1 = "Base.Shirt"
    frame(0)
    frame(300)
    check("Spongie wear current", normal == 1 and panel.fitItem == spare)
    KnoxContextMenu.hover = nil
    frame(10)
    KnoxTooltip = {tip = {item = spare, knoxShown = true, knoxShowMs = clock}, lastHover = spare, playerNum = 0}
    frame(300)
    check("ordinary grid preview still works", normal == 2 and panel.fitItem == spare)
    KnoxTooltip.tip.item, KnoxTooltip.lastHover = worn, worn
    frame(30)
    check("worn grid item skipped", normal == 2 and not panel.fitOnly)
    check("no click while hovering", clicks == 0)
    KnoxTooltip = {}
    local loc, draws = "BeltLeft", 0
    local extra = {getItem = function() return spare end, getLocation = function() return loc end}
    function player:getAttachedItems() return {size = function() return 1 end, get = function() return extra end} end
    function panel.model:setCharacter() draws = draws + 1 end
    frame(16)
    frame(16)
    check("same attachments: reuse the model", draws == 1)
    loc = "BeltRight"
    frame(16)
    check("attachment changed location", draws == 2)
    spare = garment(2)
    frame(16)
    check("new attachment with the same ID", draws == 3)
    local cache = {count = 1, revision = 7, [1] = {item = worn}}
    KnoxEquipmentPanel.updateModel(panel, player, cache)
    KnoxEquipmentPanel.updateModel(panel, player, cache)
    check("live clothing revision unchanged", draws == 4)
    cache.revision = 8
    KnoxEquipmentPanel.updateModel(panel, player, cache)
    check("live clothing revision changed", draws == 5)
end

print("slot: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("equipment checks failed") end
