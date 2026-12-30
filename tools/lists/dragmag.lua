-- Rounds dropped onto a magazine (the author, 2026-11-05) on the game's Lua with the real KnoxDrag.
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info and (": " .. tostring(info)) or "")) end
end
instanceof = instanceof or function() return false end

-- rounds dropped onto a magazine (the author, 2026-11-05)
do
    local known = {}
    KnoxMagKnown = {hide = true, is = function(m) return known[m] == true end}
    local function mag(n, cap, key)
        return {getCurrentAmmoCount = function() return n end, getMaxAmmo = function() return cap end,
            getAmmoType = function() return {getItemKey = function() return key end} end,
            getContainer = function() return "bag" end}
    end
    local rounds = {getFullType = function() return "Base.9mm" end, getContainer = function() return "bag" end}
    local under
    local v = {isMouseOver = function() return true end, entityUnderMouse = function() return under end, markDirty = function() end}
    local function over(m) under = {item = m, items = {m}, x = 0, y = 0} return under end
    local D = KnoxDrag
    D.entity, D.extras = {item = rounds, items = {rounds}}, {}
    local half, full, other = mag(7, 15, "Base.9mm"), mag(15, 15, "Base.9mm"), mag(0, 15, "Base.45")
    known[half], known[full], known[other] = true, true, true
    over(half)
    check("rounds on a magazine with room: yes", D.magTarget(v) == under)
    over(full)
    check("known to be full: no", D.magTarget(v) == nil)
    over(other)
    check("other rounds: no", D.magTarget(v) == nil)
    local hidden = mag(15, 15, "Base.9mm")
    over(hidden)
    check("not checked, full inside: looks the same", D.magTarget(v) == under)
    local t = over(half)
    t.items = {full, half}
    local _, m = D.magTarget(v)
    check("a stack: the one with room", m == half)
    D.extras = {{}}
    over(half)
    check("with others held: no", D.magTarget(v) == nil)
    D.extras = {}
    local gun = mag(0, 15, "Base.9mm")
    local realI = instanceof
    instanceof = function(o, c) return o == gun and c == "HandWeapon" end
    over(gun)
    check("a gun: not this way", D.magTarget(v) == nil)
    instanceof = realI
    local asked
    local realLoad = KnoxLoad and KnoxLoad.loadMagazine
    KnoxLoad = KnoxLoad or {}
    KnoxLoad.loadMagazine = function(p, mm, pile) asked = {p = p, m = mm, pile = pile} end
    over(half)
    check("dropped: loaded", D.drop(v, 0, 0, "player") == true and asked and asked.m == half and asked.pile.items[1] == rounds)
    check("dropped: the drag is over", D.entity == nil)

    -- Both sides of the action can change between the highlight and release.
    local tail = {getContainer = function() return "bag" end}
    local function tryAgain()
        asked = nil
        D.entity, D.extras = {item = rounds, items = {rounds, tail}}, {}
        return D.drop(v, 0, 0, "player")
    end
    KnoxGrid.pending[tail] = {}
    check("another transfer owns one of the rounds", not tryAgain() and not asked and not D.isActive())
    KnoxGrid.pending[tail], KnoxGrid.pending[half] = nil, {}
    check("another transfer owns the magazine", not tryAgain() and not asked and not D.isActive())
    KnoxGrid.pending[half] = nil
    half.getContainer = function() return nil end
    check("another player removed the magazine", not tryAgain() and not asked and not D.isActive())
    half.getContainer = function() return "bag" end
    check("retry after transfer cancellation", tryAgain() and asked and #asked.pile.items == 2 and not D.isActive())
    KnoxLoad.loadMagazine = realLoad
    KnoxMagKnown = nil
end

-- Dropping a magazine onto the weapon in a hand bypasses the grid.
do
    local D, called, near = KnoxDrag, 0, true
    local oldInstance, oldScreen, oldActions = instanceof, KnoxScreen, KnoxActions
    local bag = {getType = function() return "bag" end}
    local here = bag
    local mag = {getContainer = function() return here end, getFullType = function() return "Test.Mag" end}
    local gun = {isBroken = function() return false end, getMagazineType = function() return "Test.Mag" end}
    instanceof = function(o, kind) return o == gun and kind == "HandWeapon" end
    KnoxScreen = {instance = {loot = {}}}
    KnoxActions = {isReachable = function(c, p) return near and c == bag and p == PLAYER end}
    local realInsert = KnoxLoad.insertMagazine
    function KnoxLoad.insertMagazine(p, w, m)
        assert(p == PLAYER and w == gun and m == mag)
        called = called + 1
    end
    local function release()
        local slot = {player = function() return PLAYER end, liveItem = function() return gun end}
        D.entity, D.extras, D.source = {item = mag, items = {mag}}, {}, {container = bag}
        called = 0
        return KnoxEquipSlot.onMouseUp(slot, 0, 0) and not D.isActive()
    end
    check("weapon slot: load a magazine from a reachable bag", release() and called == 1)
    local found = {item = mag, items = {mag}, sourceContainer = bag}
    check("found window: no source view", D.canMove(found, nil))
    here = {getType = function() return "crate" end}
    check("found window: item moved while held", not D.canMove(found, nil))
    local function floor() return "floor" end
    mag.getWorldItem = function() return true end
    here, found.sourceContainer = {getType = floor}, {getType = floor}
    check("found window: floor rebuilt while held", D.canMove(found, nil))
    mag.getWorldItem, here = nil, bag
    KnoxGrid.pending[mag] = {}
    check("weapon slot: a queued magazine stays in its queue", release() and called == 0)
    KnoxGrid.pending[mag], here = nil, nil
    check("weapon slot: magazine already taken", release() and called == 0)
    here, near = bag, false
    check("weapon slot: bag no longer within reach", release() and called == 0)
    KnoxLoad.insertMagazine, instanceof, KnoxScreen, KnoxActions = realInsert, oldInstance, oldScreen, oldActions
end

-- The same checks on all three ways to put an item on the character.
do
    local D, called, near = KnoxDrag, 0, true
    local source = {getType = function() return "crate" end}
    local item = {getContainer = function() return source end, getAttachmentType = function() return "Test" end,
        IsClothing = function() return true end, getBodyLocation = function() return "Hat" end}
    local function yes() return true end
    local function done() called = called + 1 end
    KnoxScreen.instance = {loot = {}, player = function() return PLAYER end}
    KnoxActions = {isReachable = function(c) return c == source and near end, equipWithReturn = done}
    KnoxGrid.isEquippedNow = function() return false end
    KnoxGrid.track = function(player, items, from, to, fn) fn() end
    local hb = {availableSlot = {{def = {attachments = {Test = "Back"}}}}, canBeAttached = yes, attachItem = done}
    function getPlayerHotbar() return hb end
    local quick = KnoxQuickSlot:new(KnoxScreen.instance, 1)
    local zone = {movingSection = function() end, wearableDragged = KnoxInventoryPanel.wearableDragged,
        player = KnoxScreen.instance.player, wearZone = yes, mouseInWearZone = yes, onMouseUp = KnoxInventoryPanel.onMouseUp}
    IsoDirections = {S = 0}
    ISUI3DModel = {new = function() return setmetatable({}, {__index = function() return yes end}) end}
    function PLAYER:getWornItems() return {size = function() return 0 end} end
    local panel = KnoxEquipmentPanel:new(0, 0, 600, 800, 0)
    panel:createChildren()
    local function release(ui)
        D.entity, D.extras, D.source = {item = item, items = {item}}, {}, {container = source}
        called = 0
        return ui:onMouseUp(0, 0) and not D.isActive()
    end
    for label, ui in pairs({quick = quick, wear = zone, model = panel.model}) do
        near = true
        check(label .. ": available item", release(ui) and called == 1)
        KnoxGrid.pending[item] = {}
        check(label .. ": a queued item stays in its queue", release(ui) and called == 0)
        KnoxGrid.pending[item], near = nil, false
        check(label .. ": walked away from the crate", release(ui) and called == 0)
    end
end

print("dragmag: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("dragmag failed") end
