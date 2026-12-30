-- "Equipment" column: worn-item slots on both sides of the character's 3D
-- model, the back and the two hands below it.
--
-- A slot is a zone of the body, and everything worn there is layered in it
-- (a jacket over a sweater over a T-shirt): the outermost layer shows, the
-- mouse wheel goes through the others, with a segment for each layer.
--
-- Body locations are compared by a normalized name ("FULL_HAT", "base:fullhat"
-- and "FullHat" all become "fullhat"), so it works whatever the game's
-- location objects print as.

require "ISUI/ISPanel"
require "ISUI/ISUI3DModel"
require "ISUI/ISInventoryItem"
require "ISUI/ISInventoryPaneContextMenu"
require "Knox/KnoxTheme"
require "Knox/KnoxThread"
require "Knox/KnoxDrag"
require "Knox/KnoxTooltip"
if not KnoxSort then require "Knox/KnoxSort" end

local T = KnoxTheme
local DRAG_START_PX = 5
local DOUBLE_CLICK_MS = 350

KnoxEquip = KnoxEquip or {}
local E = KnoxEquip
E.SLOT_FRAME = 3
local SLOT_LABEL_X = 7
local SLOT_TEXT_Y = 4

E.norm = KnoxFootprint.norm   -- (one way to name a body location: the pockets and sizes use it too)

-- Slots (zones of the body) and the game's body locations they hold,
-- outermost layer first. Locations no slot names (mods' own) go to the
-- accessories.
E.SLOTS = {
    head  = {"FULL_HAT", "HAT"},
    face  = {"SCBA", "SCBANOTANK", "MASK_FULL", "MASK", "MASK_EYES", "EYES", "LEFT_EYE", "RIGHT_EYE",
             "SCARF", "NECK", "NECK_TEXTURE"},
    torso = {"FULL_SUIT_HEAD_SCBA", "FULL_SUIT_HEAD", "FULL_SUIT", "BOILERSUIT", "JACKET_HAT_BULKY",
             "JACKET_BULKY", "JACKET_HAT", "JACKET_DOWN", "JACKET_SUIT", "JACKET", "FULL_ROBE",
             "BATH_ROBE", "BODY_COSTUME", "FULL_TOP", "LONG_DRESS", "DRESS", "JERSEY", "SWEATER_HAT",
             "SWEATER", "SHIRT", "SHORT_SLEEVE_SHIRT", "TSHIRT", "TANK_TOP", "TORSO1LEGS1", "TORSO1",
             "VEST_TEXTURE", "UNDERWEAR_TOP"},
    armor = {"TORSO_EXTRA_VEST_BULLET", "TORSO_EXTRA_VEST", "CUIRASS", "TORSO_EXTRA",
             "SPORT_SHOULDERPAD_ON_TOP", "SPORT_SHOULDERPAD", "SHOULDERPAD_LEFT", "SHOULDERPAD_RIGHT",
             "GORGET"},
    -- arms: gloves and what guards the arms (elbow pads, forearm guards)
    hands = {"ELBOW_LEFT", "ELBOW_RIGHT", "FORE_ARM_LEFT", "FORE_ARM_RIGHT", "LEFT_ARM", "RIGHT_ARM",
             "HANDS", "HANDS_LEFT", "HANDS_RIGHT"},
    back  = {"BACK"},
    rig   = {"WEBBING", "AMMO_STRAP", "SATCHEL", "SHOULDER_HOLSTER"},
    belt  = {"BELT_EXTRA", "BELT", "FANNY_PACK_FRONT", "FANNY_PACK_BACK"},
    legs  = {"PANTS_EXTRA", "KNEE_LEFT", "KNEE_RIGHT", "THIGH_LEFT", "THIGH_RIGHT", "CALF_LEFT", "CALF_RIGHT",
             "LONG_SKIRT", "SKIRT", "PANTS", "PANTS_SKINNY", "SHORT_PANTS", "SHORTS_SHORT", "LEGS5", "LEGS1",
             "CALF_LEFT_TEXTURE", "CALF_RIGHT_TEXTURE", "CODPIECE", "UNDERWEAR_BOTTOM", "UNDERWEAR",
             "UNDERWEAR_EXTRA1", "UNDERWEAR_EXTRA2"},
    feet  = {"SHOES", "GAITER_LEFT", "GAITER_RIGHT", "ANKLE_HOLSTER", "SOCKS"},
    acc   = {"NECKLACE_LONG", "NECKLACE", "EARS", "EAR_TOP", "NOSE", "LEFT_WRIST", "RIGHT_WRIST",
             "LEFT_RING_FINGER", "RIGHT_RING_FINGER", "LEFT_MIDDLE_FINGER", "RIGHT_MIDDLE_FINGER", "TAIL"},
}
E.LEFT = {"head", "face", "torso", "armor", "hands", "acc"}
E.RIGHT = {"back", "rig", "belt", "legs", "feet"}

-- location -> {slot, order}
E.LOC = {}
for slot, locs in pairs(E.SLOTS) do
    for i, name in ipairs(locs) do E.LOC[E.norm(name)] = {slot = slot, order = i} end
end

-- A mod's own location named after the game's goes to that one's slot (the author
-- 2026-11-13: Spongie Open Jackets wears an unbuttoned jacket at "SpnOpenCloth:JACKET_OPEN",
-- and it went to the accessories): the longest known name it starts with, "jacketopen" ->
-- "jacket". Looked up once a location (the equipment column sorts every frame).
local locGuess = {}

--- {slot, order} of a normalized body location, or nil (an accessory).
function E.locOf(n)
    local m = E.LOC[n]
    if m then return m end
    if n == nil or n == "" then return nil end
    local hit = locGuess[n]
    if hit == nil then
        local best = 0
        hit = false
        for name, at in pairs(E.LOC) do
            local len = #name
            if len >= 4 and len > best and len < #n and string.sub(n, 1, len) == name then
                hit, best = at, len
            end
        end
        locGuess[n] = hit
    end
    return hit or nil
end

-- Hidden things the game wears on the body: never shown.
local function isHiddenLoc(n)
    return n == "bandage" or n == "wound" or n == "zeddmg" or n == "bellybutton"
        or string.find(n, "^makeup") ~= nil
end

--- Where an item would be worn, normalized; "" if it can't be worn.
function E.wearLoc(item)
    if item:IsClothing() then return E.norm(item:getBodyLocation()) end
    local eq = item.canBeEquipped and item:canBeEquipped()
    if eq ~= nil then return E.norm(eq) end
    return ""
end

--- A mod's service item worn out of sight (Over The Shoulder's "Vision Boost":
--- hidden = true, DisplayCategory = Hidden): not a thing to show or take off.
function E.isHiddenItem(item)
    if item:getDisplayCategory() == "Hidden" then return true end
    local s = item:getScriptItem()
    return s ~= nil and s:isHidden()
end

--- Worn items sorted into slots, outermost first: {slotId = {items...}}.
--- Compare the actual items, locations and visibility. A client can receive
--- a replacement at the same count and even the same ID (audit, 2026-12-30).
function E.collect(player, reuse, cache)
    local out = reuse or {}
    cache = cache or {}
    local worn = player:getWornItems()
    local count = worn:size()
    local changed = cache.out ~= out or cache.slots ~= E.SLOTS or cache.count ~= count
    for i = 1, count do
        local w = worn:get(i - 1)
        local item, loc = w:getItem(), w:getLocation()
        local row = cache[i]
        if not row then row = {} cache[i] = row end
        if loc ~= row.loc or not row.name then
            row.loc, row.name = loc, E.norm(loc)
            row.skip = isHiddenLoc(row.name)
            changed = true
        end
        local hidden = not item or row.skip or E.isHiddenItem(item)
        if item ~= row.item or hidden ~= row.hidden then
            row.item, row.hidden = item, hidden
            changed = true
        end
    end
    if not changed then return out end
    for i = count + 1, cache.count or 0 do cache[i] = nil end
    cache.count, cache.slots, cache.out = count, E.SLOTS, out
    cache.revision = (cache.revision or 0) + 1
    local orders = cache.orders
    if orders then table.wipe(orders)
    else
        orders = {}
        cache.orders = orders
        cache.outerFirst = function(a, b) return orders[a] < orders[b] end
    end
    for id in pairs(E.SLOTS) do
        if out[id] then table.wipe(out[id]) else out[id] = {} end
    end
    for i = 1, count do
        local row = cache[i]
        if not row.hidden then
            local item, m = row.item, E.locOf(row.name)
            if m then
                table.insert(out[m.slot], item)
                orders[item] = m.order
            else
                table.insert(out.acc, item)   -- a location of a mod's own
                orders[item] = 1000
            end
        end
    end
    for id in pairs(E.SLOTS) do
        local slot = out[id]
        if #slot > 1 then KnoxSort(slot, cache.outerFirst) end
    end
    return out
end

-- Slot hints ----------------------------------------------------------------------
-- Slots light up (breathing sand frame) where an item could go or is going:
--  * hovering "Attach" (or one of its slots), "Wear", "Equip..." in a context menu;
--  * hovering a piece of clothing that isn't worn: the slot it would be worn in;
--  * a queued action that puts something on, attaches it or takes it in hand
--    (also the game's own, started from a context menu).
-- Slot ids: "wear:<slot>", "hand1", "hand2", "hands", "quick:<hotbar index>".

E.hint = {}      -- id -> true, this frame
E.arriving = {}  -- id -> true, targets of queued actions
E.replace = {}   -- worn or attached item -> true: would be taken off by the hinted move

local function add(set, id) if id then set[id] = true end end

--- Worn items that putting on `item` takes off (the game's own rule, as in
--- ISInventoryPaneContextMenu.doWearClothingTooltip: same location or an
--- exclusive one).
-- (asked every frame while a thing to wear is under the mouse or held: a few calls
-- into the game per worn item - kept a moment for the same thing and the same clothes)
local replaced = {ms = -1000}

function E.replacedBy(player, item, fresh)
    local worn = player:getWornItems()
    local now = getTimestampMs()
    local r = replaced
    if not fresh and r.item == item and r.player == player and r.n == worn:size() and now - r.ms < 250 then return r.list end
    local out = {}
    replaced = {item = item, player = player, n = worn:size(), ms = now, list = out}
    local group = worn:getBodyLocationGroup()
    local loc = (item:IsClothing() or item:IsInventoryContainer()) and item:getBodyLocation() or item:canBeEquipped()
    for i = 0, worn:size() - 1 do
        local w = worn:get(i)
        local other = w:getItem()
        local wl = w:getLocation()
        if other and other ~= item and ((item:getBodyLocation() and item:getBodyLocation() == wl)
                or (item:canBeEquipped() and item:canBeEquipped() == wl)
                or (loc ~= nil and group:isExclusive(loc, wl))) then
            table.insert(out, other)
        end
    end
    return out
end

local function addWearTarget(set, it, player, replace)
    if E.wearLoc(it) ~= "" and not KnoxGrid.isEquippedNow(it, player) then
        add(set, E.wearTarget(it))
        for _, r in ipairs(E.replacedBy(player, it)) do replace[r] = true end
    end
end

--- Hotbar slots `item` can be attached to (a bat: the back; a hammer: the belt).
local function addAttachTargets(set, item, player, replace, attached)
    if not item:getAttachmentType() then return end
    local hb = getPlayerHotbar(player:getPlayerNum())
    if not hb then return end
    local from = attached and hb.availableSlot[attached]
    if attached and not from then return end
    local count, last = 0, nil
    for i, slot in ipairs(hb.availableSlot) do
        local here = hb.attachedItems[i]
        -- Between quick slots it is a swap: an occupied target must fit back in the source.
        if i ~= attached and hb:canBeAttached(slot, item) and (not from or not here or hb:canBeAttached(from, here)) then
            add(set, "quick:" .. i)
            count, last = count + 1, here
        end
    end
    -- one place only: what hangs there now is taken off
    if not from and count == 1 and last then replace[last] = true end
end

--- Is this item worth listing in the hands' quick pick? The game makes pens,
--- pencils, spoons, forks, scissors weapons too (damage 0.1): only real
--- weapons (a kitchen knife, a broom handle and up), guns and tools count.
local HAND_CATEGORIES = {ToolWeapon = true, Explosives = true, GardeningWeapon = true, FishingWeapon = true}
function E.holdable(item)
    if not instanceof(item, "HandWeapon") then return false end
    if item:isRanged() or item:getMaxDamage() > 0.5 then return true end
    return HAND_CATEGORIES[item:getDisplayCategory() or ""] == true
end

--- The game's context menu offers both hands only for these intact weapons.
local function canEquipBoth(item)
    return (item:isTwoHandWeapon() or item:isRequiresEquippedBothHands()) and item:getCondition() > 0
end

local function addHandTargets(set, item, primary, secondary, twoHands)
    local both = primary and secondary
    if item:isRequiresEquippedBothHands() then
        if twoHands and not both then add(set, "hands") end
        return
    end
    if not primary or both then add(set, "hand1") end
    if not secondary or both then add(set, "hand2") end
    if twoHands and not both then add(set, "hands") end
end

local function targetItems()
    local out = {}
    local t = KnoxContextMenu and KnoxContextMenu.target
    if t then for it in pairs(t.items) do table.insert(out, it) end end
    return out
end

--- Slots a context menu option is about.
local function hintsOf(option, menu, set, player, replace)
    local f = option.onSelect
    if f and f == ISHotbar.attachItem then
        add(set, "quick:" .. tostring(option.param3))
    elseif option.subOption and option.name == getText("ContextMenu_Attach") then
        local sub = getPlayerContextMenu(menu.player):getSubInstance(option.subOption)
        for _, o in ipairs(sub and sub.options or {}) do
            if o.onSelect == ISHotbar.attachItem then add(set, "quick:" .. tostring(o.param3)) end
        end
    elseif f and f == ISInventoryPaneContextMenu.onClothingItemExtra then
        if option.param2 == player and not option.notAvailable and not option.isDisabled then
            local sample = ISInventoryPaneContextMenu.getItemInstance(option.param1)
            if sample and sample:IsClothing() then
                add(set, E.wearTarget(sample))
                for _, other in ipairs(E.replacedBy(player, sample)) do
                    if other ~= option.target then replace[other] = true end
                end
            end
        end
    elseif f == ISInventoryPaneContextMenu.onWearItems or option.name == getText("ContextMenu_Wear") then
        for _, it in ipairs(targetItems()) do addWearTarget(set, it, player, replace) end
    elseif f == ISInventoryPaneContextMenu.OnPrimaryWeapon then
        add(set, "hand1")
    elseif f == ISInventoryPaneContextMenu.OnSecondWeapon then
        add(set, "hand2")
    elseif f == ISInventoryPaneContextMenu.OnTwoHandsEquip then
        add(set, "hands")
    end
end

--- Where a queued action puts its item.
local function targetOfAction(a, set, player)
    local t = a.Type
    if t == "ISAttachItemHotbar" then
        add(set, "quick:" .. tostring(a.slotIndex))
    elseif t == "ISWearClothing" and a.item then
        local id = E.wearTarget(a.item)
        add(set, id)
        return id
    elseif t == "ISEquipWeaponAction" then
        add(set, a.twoHands and "hands" or (a.primary and "hand1" or "hand2"))
    elseif t == "ISUnequipAction" and a.fromHotbar and a.item and a.reason ~= "drop" and a.reason ~= "place" then
        local item = a.item
        if item == player:getPrimaryHandItem() or item == player:getSecondaryHandItem() then
            local index = item:getAttachedSlot()
            local hb = getPlayerHotbar(player:getPlayerNum())
            if hb and index and hb.attachedItems[index] == item then add(set, "quick:" .. index) end
        end
    end
end

local wearProgressSlot, wearProgress, wearPreview

function E.releaseHints()
    table.wipe(E.hint)
    table.wipe(E.arriving)
    table.wipe(E.replace)
    E.handHintMode = nil
    replaced = {ms = -1000}
    wearProgressSlot, wearProgress, wearPreview = nil, nil, nil
end

--- Called once a frame by the screen, after KnoxGrid.updateUse.
function E.updateHints(player)
    local hint, arriving, replace = E.hint, E.arriving, E.replace
    table.wipe(hint)
    table.wipe(arriving)
    table.wipe(replace)
    if KnoxContextMenu then
        local option, menu = KnoxContextMenu.hoveredOption()
        if option then hintsOf(option, menu, hint, player, replace) end
    end
    -- the item under the mouse, or the one being dragged: where it would go
    local item = KnoxTooltip.lastHover
    if KnoxDrag.isActive() then item = KnoxDrag.entity.item end
    E.handHintMode = nil
    if item then
        addWearTarget(hint, item, player, replace)
        local primary = item == player:getPrimaryHandItem()
        local secondary = item == player:getSecondaryHandItem()
        local attached = KnoxGrid.hotbarSlot(item, player)
        -- A worn item is not a hand or hotbar source. Held and attached items can move between slots.
        if primary or secondary or attached or not KnoxGrid.isEquippedNow(item, player) then
            addAttachTargets(hint, item, player, replace, attached)
            -- All weapons show hand hints, including low-damage improvised ones.
            if instanceof(item, "HandWeapon") then
                local twoHands = canEquipBoth(item)
                E.handHintMode = twoHands and "both" or "single"
                addHandTargets(hint, item, primary, secondary, twoHands)
            end
        end
    end
    local queues = ISTimedActionQueue.queues
    local q = queues and queues[player] and queues[player].queue
    -- The author, 2026-12-25: a wearable being put on fills its destination slot.
    -- Read the running wear action, including Wear from the game's context menu.
    wearProgressSlot, wearProgress, wearPreview = nil, nil, nil
    if q then
        for i, a in ipairs(q) do
            local wearSlot = targetOfAction(a, arriving, player)
            if i == 1 and wearSlot and a.action then
                wearProgressSlot, wearPreview = wearSlot, a.item
                wearProgress = KnoxGrid.useNow[a.item] or KnoxGrid.useDelta(a)
            end
        end
    end
end

--- Should slot `id` show the breathing frame?
function E.isHinted(id)
    return E.hint[id] == true or E.arriving[id] == true
end

local mutedHint = {}

-- The preferred equipment slot keeps its original color; other targets are quieter.
local function slotHintColor(id, color)
    local mode = E.handHintMode
    if not mode or (mode == "single" and id == "hand1") or (mode == "both" and id == "hands") then
        return color
    end
    if color == T.color.accent then return T.color.secondarySlotHint end
    return T.mixInto(mutedHint, color, T.color.secondarySlotHint, 0.70)
end

-- Picking an item for an empty slot ---------------------------------------------
-- Hovering an empty slot shows how many available items fit it and opens
-- the quick pick panel (KnoxSlotPicker) with them; the choice is put on /
-- taken in hand / attached as a tracked move.

local CANDIDATES_MS = 500

--- Everything the character carries (pockets, worn bags, bags inside them),
--- except what is worn, held or attached.
function E.carried(player)
    local out = {}
    local function walk(c, depth)
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            -- (not what a bag put on without a look still hides: KnoxSearch)
            if not KnoxGrid.isEquippedNow(it, player) and not (KnoxSearch and KnoxSearch.unseen(it)) then
                table.insert(out, it)
            end
            if depth < 4 and instanceof(it, "InventoryContainer") and it:getInventory() then
                walk(it:getInventory(), depth + 1)
            end
        end
    end
    walk(player:getInventory(), 0)
    return out
end

local function nearbyContainers(player)
    if KnoxNet and KnoxNet.mp() and not KnoxNet.ready and T.switch("search") then return nil end
    local s = KnoxScreen and KnoxScreen.instance
    if s and s.loot and s.playerNum == player:getPlayerNum() then return s.loot.containers end
    return nil
end

local function seenForQuickPick(item)
    return not item:isHidden() and not (KnoxSearch and KnoxSearch.unseen(item))
end

-- Only containers listed as reachable by the loot panel, or bags inside
-- those containers. Never descend into a bag that has not been discovered.
local function addNearby(list, roots, player, fits)
    local visited = {}
    local function walk(container, depth)
        if visited[container] then return end
        visited[container] = true
        local items = container:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:getContainer() == container and seenForQuickPick(it) then
                if fits(it) then table.insert(list, it) end
                if depth < 4 and instanceof(it, "InventoryContainer") and it:getInventory() then
                    walk(it:getInventory(), depth + 1)
                end
            end
        end
    end
    for _, c in ipairs(roots) do
        if c.container and not c.locked and not KnoxGrid.onCharacter(c.container, player) then walk(c.container, 0) end
    end
end

local function canPick(player, item)
    local container = item:getContainer()
    if not container or not container:contains(item) or not seenForQuickPick(item) or KnoxGrid.pendingOf(item)
            or KnoxGrid.isEquippedNow(item, player) then return false end
    if KnoxGrid.onCharacter(container, player) then return true end
    local roots = nearbyContainers(player)
    if not roots then return false end
    -- The picker can outlive a move into another (still undiscovered) bag.
    for depth = 0, 4 do
        for _, c in ipairs(roots) do
            if c.container == container then return not c.locked end
        end
        local bag = container:getContainingItem()
        if not bag or not seenForQuickPick(bag) or KnoxGrid.pendingOf(bag) then return false end
        container = bag:getContainer()
        if not container then return false end
    end
    return false
end

--- Available items passing `fits`, by name; cached on `holder` for a moment.
function E.candidates(holder, player, fits, includeNearby)
    local now = getTimestampMs()
    local c = holder.knoxCandidates
    local roots = includeNearby and nearbyContainers(player)
    local searching = KnoxSearch and KnoxSearch.on()
    if c and c.roots == roots and c.searching == searching and now - c.ms < CANDIDATES_MS then return c.list end
    local list = {}
    for _, it in ipairs(E.carried(player)) do
        if fits(it) then table.insert(list, it) end
    end
    if roots then addNearby(list, roots, player, fits) end
    KnoxSort(list, function(a, b) return a:getDisplayName() < b:getDisplayName() end)
    holder.knoxCandidates = {ms = now, list = list, roots = roots, searching = searching}
    return list
end

--- Where an item lies in a grid (the source of its move), or nil.
function E.gridSourceOf(item, player)
    local c = item:getContainer()
    if not c then return nil end
    local key = KnoxGrid.containerKey(c, player)
    local p = item:getModData().knox
    if KnoxGrid.validPlace(p) and p.k == key then
        return {kind = "grid", key = key, container = c, x = p.x, y = p.y, r = p.r or 0}
    end
    return nil
end


-- Quick picks and Wear can reach bags whose grid has never been opened.
function E.wearSourceOf(item, player)
    local source = E.gridSourceOf(item, player)
    local container = item:getContainer()
    -- A member can still carry its old coordinates after two stacks
    -- are merged. Prefer the actual tile, even for an already saved bag.
    if not container or (source and not KnoxGrid.isStackable(item)) then return source end
    local layout = KnoxGrid.build(container, player, true)
    for _, tile in ipairs(layout.placed) do
        if not tile.ghost and not tile.reserved then
            -- An editor stack can supply any one of its clean shirts.
            for _, member in ipairs(tile.items) do
                if member == item then
                    return {kind = "grid", key = layout.key, container = container,
                        x = tile.x, y = tile.y, r = tile.r or 0}
                end
            end
        end
    end
    return nil
end

--- On an empty slot under the mouse: the number of items that fit it.
function E.drawAvailable(ui, w, h, n, small)
    local c = n > 0 and T.color.accent or T.color.dim
    local nf = small and T.fontText or T.fontHeader
    local nh = T.fontH(nf)
    if small then
        T.textCentre(ui, tostring(n), math.floor(w / 2), math.floor((h - nh) / 2), c, nf)
        return
    end
    local ch = T.fontH(T.fontTile)
    local top = math.floor((h - nh - ch) / 2)
    T.textCentre(ui, tostring(n), math.floor(w / 2), top, c, nf)
    T.textCentre(ui, T.upper(getText("IGUI_Knox_Available")), math.floor(w / 2), top + nh, T.color.dim, T.fontTile)
end

-- Slot element ------------------------------------------------------------------

KnoxEquipSlot = ISUIElement:derive("KnoxEquipSlot")

--- kind: "wear" (arg = slot id), "hand" (arg = primary true/false) or "both" (the both hands'
--- slot under the hands: a thing held in both, both_hands.html - the author 2026-11-14)
function KnoxEquipSlot:new(panel, kind, arg, label)
    local o = ISUIElement:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.panel = panel
    o.kind = kind
    o.arg = arg
    o.label = label
    o.press = nil
    o.lastClickMs = 0
    o.layer = 1   -- which worn layer shows (1 = outermost)
    o.stillHere = {}
    if kind ~= "wear" then o.handItems = {} end
    return o
end

function KnoxEquipSlot:player()
    return self.panel:player()
end

local NO_ITEMS = {}
function KnoxEquipSlot:items()
    local p = self.panel
    if self.kind == "wear" then return p.worn[self.arg] or NO_ITEMS end
    local player = self:player()
    local item
    if self.kind == "both" then
        item = player:getPrimaryHandItem()
        if item ~= player:getSecondaryHandItem() then item = nil end
    elseif self.arg then item = player:getPrimaryHandItem()
    else item = player:getSecondaryHandItem() end
    local items = self.handItems
    if not items then items = {} self.handItems = items end   -- existing DEV slot
    items[1] = item
    return items
end

--- Is this thing held in both hands? Only the shared slot shows it.
local function inBoth(player, item)
    return item ~= nil and item == player:getPrimaryHandItem() and item == player:getSecondaryHandItem()
end

--- Would dropping this item here do something?
--- A hand slot, an item dragged here from the other hand?
function KnoxEquipSlot:fromOtherHand()
    local e = KnoxDrag.entity
    return self.kind == "hand" and e ~= nil and e.fromBody and e.slotId == (self.arg and "hand2" or "hand1")
end

function KnoxEquipSlot:accepts(item)
    if self.kind == "both" then
        -- (from the body: off the hotbar, or out of a hand; held so already: nothing to do)
        local e = KnoxDrag.entity
        if inBoth(self:player(), item) then return false end
        if e.fromBody and not (item:getAttachedSlot() and item:getAttachedSlot() > -1)
                and e.slotId ~= "hand1" and e.slotId ~= "hand2" then
            return false
        end
        return instanceof(item, "HandWeapon") and canEquipBoth(item)
    end
    if self.kind == "hand" then
        if item:isRequiresEquippedBothHands() then return false end
        local player = self:player()
        local e = KnoxDrag.entity
        if e.fromBody and e.slotId == "hands" then return inBoth(player, item) end
        -- (from the body: off the hotbar, or out of the other hand - the author, 2026-10-29)
        if e.fromBody and not (item:getAttachedSlot() and item:getAttachedSlot() > -1)
                and not self:fromOtherHand() then
            return false
        end
        -- (held in both hands - a big thing: it stays as it is)
        if self:fromOtherHand() and player:getPrimaryHandItem() == player:getSecondaryHandItem() then return false end
        if self.arg then return player:getPrimaryHandItem() ~= item end
        return player:getSecondaryHandItem() ~= item
    end
    if KnoxDrag.entity.fromBody then return false end
    local loc = E.wearLoc(item)
    if loc == "" then return false end
    return E.wearTarget(item) == "wear:" .. self.arg
end

--- Id of this slot for moves ("hand1", "wear:head", ...).
function KnoxEquipSlot:targetId()
    -- (made once: each slot asks for it three times a frame - a new string each,
    -- the author's FPS task 2026-10-28)
    if self.tid and self.tidArg == self.arg then return self.tid end
    local id
    if self.kind == "hand" then id = self.arg and "hand1" or "hand2"
    elseif self.kind == "both" then id = "hands"
    else id = "wear:" .. self.arg end
    self.tid, self.tidArg = id, self.arg
    return id
end

--- Slot a wearable item lands in: "wear:<slot>" (accessories for a mod's own location).
function E.wearTarget(item)
    local m = E.locOf(E.wearLoc(item))
    return "wear:" .. (m and m.slot or "acc")
end

--- Put on a wearable item, as a tracked move from `source`.
function E.wearItem(player, item, source)
    local playerNum = player:getPlayerNum()
    KnoxGrid.track(player, {item}, source, {kind = "slot", id = E.wearTarget(item)}, function()
        ISInventoryPaneContextMenu.wearItem(item, playerNum)
    end)
end

--- Take an item in a hand, as a tracked move from `source`.
function E.equipHand(player, item, primary, source)
    local playerNum = player:getPlayerNum()
    KnoxGrid.track(player, {item}, source, {kind = "slot", id = primary and "hand1" or "hand2"}, function()
        ISInventoryPaneContextMenu.equipWeapon(item, primary, false, playerNum)
    end)
end

--- Take an item in both hands (the game's "Equip both hands"), as a tracked move from `source`.
function E.equipBoth(player, item, source)
    local playerNum = player:getPlayerNum()
    KnoxGrid.track(player, {item}, source, {kind = "slot", id = "hands"}, function()
        ISInventoryPaneContextMenu.equipWeapon(item, true, true, playerNum)
    end)
end

--- Swap two items between hands. A weapon requiring both cannot go into one hand.
--- (the author, 2026-10-29: "can't move from the left hand straight to the right")
function KnoxEquipSlot:swapHands(item, source)
    local player, primary = self:player(), self.arg
    local playerNum = player:getPlayerNum()
    local here = primary and player:getPrimaryHandItem() or player:getSecondaryHandItem()
    if here == item or (here and here:isRequiresEquippedBothHands()) then here = nil end
    KnoxGrid.track(player, {item}, source, {kind = "slot", id = self:targetId()}, function()
        ISInventoryPaneContextMenu.equipWeapon(item, primary, false, playerNum)
        if here then ISInventoryPaneContextMenu.equipWeapon(here, not primary, false, playerNum) end
    end)
end

function KnoxEquipSlot:equip(item, source)
    KnoxActions.equipWithReturn(self:player(), item, source, self.kind, self.arg)
end

--- Take off / put away what's in this slot (double click).
function KnoxEquipSlot:unequip(item)
    local playerNum = self.panel.playerNum
    KnoxGrid.track(self:player(), {item}, {kind = "slot", id = self:targetId()}, nil, function()
        ISInventoryPaneContextMenu.unequipItem(item, playerNum)
    end)
end

--- What the slot holds: real items (those in a move are left out), and the
--- faded copy of an item leaving this slot with its progress.
function KnoxEquipSlot:contents()
    -- With no move the slot's own array is already the answer. Only filter
    -- while a layer is leaving, without removing it from the worn set.
    local all = self:items()
    local real = self.stillHere
    if not real then real = {} self.stillHere = real end   -- existing DEV slot
    if real[1] then table.wipe(real) end
    local moves = self.panel.pendingNow
    if moves.epoch and moves.epoch == KnoxGrid.pendingEpoch and not moves[1] then return all end
    if #all == 0 or (#all == 1 and not KnoxGrid.pendingOf(all[1])) then
        real = all
    elseif #all > 1 then
        for i = 1, #all do
            local it = all[i]
            if not KnoxGrid.pendingOf(it) then real[#real + 1] = it end
        end
    end
    local leaving, progress = KnoxGrid.leavingSlot(moves, self:targetId())
    return real, leaving, progress
end

--- Index of the layer shown: the one the hinted move would take off (so its
--- red mark is seen), else the chosen one.
function KnoxEquipSlot:shownIndex(items)
    for i = 1, #items do
        if E.replace[items[i]] then return i, true end
    end
    if self.layer > #items then self.layer = math.max(1, #items) end
    return self.layer
end

--- Go through the layers (+1 deeper, -1 outward), wrapping round.
function KnoxEquipSlot:stepLayer(d)
    local n = #self:contents()
    if n < 2 then return end
    self.layer = T.mod(self.layer - 1 + d, n) + 1   -- (not %: negative in the game's Lua)
    getSoundManager():playUISound("UISelectListItem")
end

local LAYER_STRIP_INSET = 12
local LAYER_STRIP_H = 3
local LAYER_PAGE_SIZE = 8

-- The author chose one segment per layer, without a counter (2026-12-11).
local function drawLayerStrip(ui, w, h, count, selected)
    local inset = LAYER_STRIP_INSET
    local width = w - inset * 2
    local y = h - inset
    if width <= 0 or y < E.SLOT_FRAME then return end
    local pageSize = math.min(count, LAYER_PAGE_SIZE, width)
    local pageStart = math.floor((selected - 1) / pageSize) * pageSize
    local gaps = pageSize - 1
    local gap = math.min(4, math.floor((width - pageSize) / math.max(1, gaps)))
    local available = width - gap * gaps
    for i = 1, math.min(pageSize, count - pageStart) do
        local left = math.floor((i - 1) * available / pageSize)
        local right = math.floor(i * available / pageSize)
        T.rect(ui, inset + left + (i - 1) * gap, y, right - left, LAYER_STRIP_H,
            pageStart + i == selected and T.color.accent or T.color.tileFrame)
    end
end

-- A slot's ready list (the inventory's FPS, stage 2 - the author, 2026-10-29): one per
-- slot of each player, for good (Java keeps every list: a screen made anew takes the same
-- ones). It holds the slot's cell, item and frame while the slot is not under the mouse
-- and its pick panel is shut; the marks over the frame (a move, a hint, the item in use)
-- are drawn after it as ever.
local slotLists = {}

--- How high the item's colour fills the slot, nil for the whole of it (condition_v3,
--- the author, 2026-10-31). (What it is read from - asked of the item once, not every frame.)
local function meterFrac(slot, item)
    if not item then return nil end
    return T.levelOf(slot, item)
end

-- The same outer thickness for empty, filled and fading equipment slots (2026-12-11).
function E.drawSlotFrame(ui, w, h, edge, leaving)
    if leaving then edge = T.color.accent end
    local alpha = leaving and 0.9 or 1
    if math.min(w, h) <= E.SLOT_FRAME * 2 then
        T.rect(ui, 0, 0, w, h, edge, alpha)
    else
        T.tileFrame(ui, 0, 0, w, h, edge, alpha, E.SLOT_FRAME)
    end
end

--- The slot's own look: its cell, the item, its condition, the name, the layers.
local function drawSlotBody(self, w, h, items, idx, item, alpha, cat, hl, dy, da, frac, leaving)
    T.rect(self, 0, 0, w, h, T.color.cell, T.slotAlpha())
    if cat then T.tileFill(self, 0, 0, w, h, frac, cat, alpha) end
    if hl then self:drawRect(0, 0, w, h, 0.06, 1, 1, 1) end

    local fh = T.fontTileH
    if item then
        local areaH = h - fh
        if w >= h * 2 then
            -- a slot much wider than high (both hands): the picture its whole height less 4 px
            -- each side, in the middle of all of it - the name is in the corner, far from it
            -- (both_hands.html, the author 2026-11-14: bigger, never out of the slot)
            local side = h - 8
            T.itemIcon(self, item, math.floor((w - side) / 2), 4 + dy, side, alpha * da)
        else
            local side = math.floor(math.min(w, areaH) * 0.8)
            T.itemIcon(self, item, math.floor((w - side) / 2), fh + math.floor((areaH - side) / 2) + dy, side, alpha * da)
        end
        -- a gun's parts, as on its tile (not on the faint copy in a hand of a two-handed one)
        if KnoxGridView and KnoxGridView.slotParts and not (self.kind == "hand" and inBoth(self:player(), item)) then
            self.partsD = self.partsD or {}
            KnoxGridView.slotParts(self, self.partsD, item, 0, dy, w, h, alpha * da)
        end
    end
    if self.label and self.kind == "wear" then
        local room = w - SLOT_LABEL_X - 3
        T.text(self, T.fit(T.upper(self.label), T.fontTile, room), SLOT_LABEL_X, SLOT_TEXT_Y, T.color.dim, T.fontTile, item and 1 or 0.8)
    end
    if #items > 1 and not leaving then drawLayerStrip(self, w, h, #items, idx) end
end

function KnoxEquipSlot:render()
    local w, h = self:getWidth(), self:getHeight()
    local items, leaving, progress = self:contents()
    local id = self:targetId()
    local arriving = wearProgressSlot == id and wearPreview
    local preview = arriving or leaving
    if arriving then progress = wearProgress end
    local idx, replaced = self:shownIndex(items)
    local item = items[idx]
    local over = self:isMouseOver()
    local alpha = 1
    local twoHandGhost = false
    local dragged = false
    if preview then
        item, alpha = preview, 0.4
    elseif self.kind == "hand" and inBoth(self:player(), item) then
        -- The shared slot owns the item's picture (the author, 2026-12-11).
        twoHandGhost = true
    elseif item and KnoxDrag.entity and KnoxDrag.entity.item == item then
        dragged, alpha = true, 0.3          -- being dragged out: faded, as a tile in a bag (the author 2026-11-14)
    end
    local shownItem = not twoHandGhost and item
    local live = shownItem and not preview
    local dragging = KnoxDrag.isActive()
    local dy, da = 0, 1
    if shownItem then dy, da = T.settleIn(self, live and item or nil) end   -- just put here: it settles in
    local frac = meterFrac(self, shownItem)
    local cat = shownItem and T.category[T.categoryOf(item)] or false
    local open = not dragging and not preview and not twoHandGhost and KnoxSlotPicker.isOpenFor(self)
    local windowOpen = live and not twoHandGhost and KnoxThread.isOpenFor(item)

    -- (from the ready list while the slot is not under the mouse and its pick panel is
    -- shut: the key is all the slot shows - the item, its place, how it comes in, its
    -- condition, the layers, its colour, a window about it)
    local L
    if not over and not open then
        L = self.readyList
        if not L then
            local key = self.panel.playerNum .. self:targetId()
            L = slotLists[key] or T.newList()
            slotLists[key], self.readyList = L, L
        end
        local count = #items
        local layers = (count > 1 and not preview) and count * (count - 1) / 2 + idx or 0
        local flags = (preview and 1 or 0) + (twoHandGhost and 2 or 0) + (windowOpen and 4 or 0) + (dragged and 8 or 0)
        -- (a gun's part put on or taken off: drawn anew - the cells stayed as they were, the
        -- author 2026-11-14)
            + (KnoxGridView and KnoxGridView.partsEpoch or 0) * 16
        if T.listDraw(self, L, item or false, w * 10000 + h, flags, dy, da, T.levelKey(item, h, frac), layers, cat) then L = false end
    end
    if L ~= false then
        drawSlotBody(self, w, h, items, idx, shownItem, alpha, cat, over and not dragging and live, dy, da, frac, preview)
        if twoHandGhost then
            -- Mark a hand occupied by the shared slot without repeating the item icon.
            local inset = E.SLOT_FRAME
            local iw, ih = w - inset * 2, h - inset * 2
            if iw > 0 and ih > 0 then
                local c = T.color.tileEdge
                local hatch = knoxHatchStripes and knoxHatchStripes(iw, ih, 12, 2)
                if hatch then
                    self:drawTextureScaled(hatch, inset, inset, iw, ih, 0.62, c.r, c.g, c.b)
                else
                    T.rect(self, inset, inset, iw, ih, c, 0.22)
                end
            end
        end
        local showOffer = false
        -- under the mouse: the quick pick panel with the carried items that fit
        -- (an empty slot also shows their number and breathes in sand when some do)
        if not dragging and not preview and not twoHandGhost then
            local canAdd = not item or self.kind == "wear"   -- a worn zone takes another layer
            if canAdd and (over or open) then
                local cands = self:candidates()
                if over and not item then E.drawAvailable(self, w, h, #cands, false) end
                if #cands > 0 then
                    showOffer = not item
                    if over or (open and KnoxSlotPicker.instance:isMouseOver()) then
                        KnoxSlotPicker.want(self, self.label, cands, self:pickFn())
                    end
                elseif open then
                    KnoxSlotPicker.close()
                end
            end
        end

        -- Empty slots have the same hover frame as the back slot (2026-12-11).
        local edge = live and T.color.tileFrame or T.color.tileEdge
        if dragging and over then
            local ok = self:accepts(KnoxDrag.entity.item)
                or (#KnoxDrag.extras == 0 and KnoxDrag.partFits(KnoxDrag.entity.item, self:liveItem(), self:player()))
                or (#KnoxDrag.extras == 0 and KnoxDrag.ammoFor(KnoxDrag.entity.item, self:liveItem()) ~= nil)
            local c = ok and T.color.slotDropOk or T.color.bad
            self:drawRect(0, 0, w, h, 0.22, c.r, c.g, c.b)
            edge = c
        elseif over then
            edge = live and T.color.tileHover or T.color.hoverEdge
        end
        E.drawSlotFrame(self, w, h, edge, preview)
        if showOffer then T.target(self, 0, 0, w, h, nil, nil, E.SLOT_FRAME) end
        if L then T.listEnd(L) end
    end
    -- Keep both the tint and the breathing target orange on a displaced layer.
    local replacement
    if not preview and replaced then
        if self.kind == "wear" then replacement = T.color.wearReplace end
        T.replaceMark(self, 0, 0, w, h, E.SLOT_FRAME, replacement or slotHintColor(id, T.color.bad))
    end
    if live and KnoxContextMenu and KnoxContextMenu.isTarget(item) then
        KnoxContextMenu.drawTarget(self, 0, 0, w, h, E.SLOT_FRAME)   -- its context menu is open
    elseif windowOpen then
        T.itemWindowHighlight(self, 0, 0, w, h, KnoxThread.FRAME)
    end
    if progress then T.progress(self, 0, 0, w, h, progress) end
    -- fits the thing under the mouse (rounds for a gun in hand or on the back - the author 2026-11-14)
    if live and not twoHandGhost and KnoxLoad and KnoxLoad.litA > 0 and KnoxLoad.shown[item] then
        T.fits(self, 0, 0, w, h, KnoxLoad.litA, E.SLOT_FRAME)
    end
    local use = live and KnoxGrid.useOf(items)
    if use then T.inUse(self, 0, 0, w, h, use, E.SLOT_FRAME) end
    local moves = self.panel.pendingNow
    if ((not moves.slots or moves.slots[1]) and KnoxGrid.arrivingSlot(moves, id)) or E.isHinted(id) then
        local color = replacement or (E.hint[id] and slotHintColor(id, T.color.accent))
        T.target(self, 0, 0, w, h, color, nil, E.SLOT_FRAME)
    end

    -- (the mouse on a part's cell: that part's tooltip, nothing for the gun lit - as on a tile,
    -- the author 2026-11-14)
    local part = over and live and not dragging and not twoHandGhost and KnoxGridView and KnoxGridView.slotPartAt
        and KnoxGridView.slotPartAt(self, self.partsD)
    if part then
        KnoxTooltip.want(part, self.panel.playerNum)
    elseif over and live and not dragging then
        -- a gun in hand: what fits it lit up, its panel beside it (KnoxLoad, 2026-10-30)
        -- - with the quick items' key held; then no tooltip of its own over the panel's cells
        local panel = KnoxLoad and not twoHandGhost and instanceof(item, "HandWeapon") and KnoxLoad.panelOf(item) == "gun"
        KnoxTooltip.want(item, self.panel.playerNum, panel and KnoxLoad.tipQuiet(item, true))
        if KnoxLoad and not twoHandGhost then KnoxLoad.slotHover(self, item, self:player(), self.panel.playerNum, "right") end
    end
end

--- The item a click or drag on this slot works with: the layer shown (not one in a move).
function KnoxEquipSlot:liveItem()
    if wearProgressSlot == self:targetId() then return nil end
    local items, leaving = self:contents()
    if leaving then return nil end
    local item = items[self:shownIndex(items)]
    if self.kind == "hand" and inBoth(self:player(), item) then
        return nil   -- held in both hands: the both hands' slot works with it
    end
    return item
end

--- The part under the mouse on the gun shown here, or nil.
function KnoxEquipSlot:partUnderMouse()
    local gun = self:liveItem()
    if not gun or not KnoxGridView or not KnoxGridView.slotPartAt then return nil end
    return KnoxGridView.slotPartAt(self, self.partsD), gun
end

function KnoxEquipSlot:onMouseDown(x, y)
    -- (a plain click on a gun's part takes it off, as on a tile: no drag - the author 2026-11-14)
    self.pressPart = nil
    local part = self:partUnderMouse()
    if part and KnoxControls.mods() == "" then
        self.pressPart = part
        return true
    end
    self.press = {item = self:liveItem(), x = getMouseX(), y = getMouseY()}
    return true
end

function KnoxEquipSlot:onMouseMove(dx, dy)
    local p = self.press
    if p and p.item and not KnoxDrag.isActive() and isMouseButtonDown(0) then
        if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) >= DRAG_START_PX then
            KnoxDrag.startFromBody(p.item, self:targetId())
            self.press = nil
        end
    end
end

function KnoxEquipSlot:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function KnoxEquipSlot:onMouseUpOutside(x, y)
    self.press = nil
    self.pressPart = nil
end

--- The mouse wheel goes through the layers.
function KnoxEquipSlot:onMouseWheel(del)
    if #self:contents() < 2 then return false end
    self:stepLayer(del > 0 and 1 or -1)
    return true
end

--- Available items that fit this slot (for a worn zone: another layer for it).
function KnoxEquipSlot:candidates()
    local player = self:player()
    if self.kind == "wear" then
        local id = "wear:" .. self.arg
        return E.candidates(self, player, function(it)
            return E.wearLoc(it) ~= "" and E.wearTarget(it) == id
        end, true)
    elseif self.kind == "both" then
        return E.candidates(self, player, function(it)
            return instanceof(it, "HandWeapon") and canEquipBoth(it)
        end, true)
    elseif self.kind == "hand" then
        return E.candidates(self, player, function(it)
            return E.holdable(it) and not it:isRequiresEquippedBothHands()
        end, true)
    end
    return {}
end

--- What choosing an item in the quick pick panel does: put it on / take it in hand.
function KnoxEquipSlot:pickFn()
    local player, slot = self:player(), self
    return function(it)
        if not canPick(player, it) then return end
        if slot.kind == "wear" then
            slot:equip(it, E.wearSourceOf(it, player))
            return
        end
        local source = E.gridSourceOf(it, player)
        local c = it:getContainer()
        if c ~= player:getInventory() and KnoxGrid.onCharacter(c, player)
                and (not source or KnoxGrid.isStackable(it)) then
            -- A hand pick can reach a carried bag that has never been
            -- opened. Keep that cell without displacing another hand.
            source = E.wearSourceOf(it, player)
            if source then
                source.quickHand = true
                slot:equip(it, source)
                return
            end
        end
        if slot.kind == "both" then E.equipBoth(player, it, source)
        elseif slot.kind == "hand" then E.equipHand(player, it, slot.arg, source) end
    end
end

function KnoxEquipSlot:onMouseUp(x, y)
    if KnoxDrag.isActive() then
        if not KnoxDrag.canEquip(self:player()) then
            KnoxDrag.cancel()
            return true
        end
        local e = KnoxDrag.entity
        -- a part onto the gun held here: it goes on the gun, the gun stays in hand (the author 2026-11-14)
        local gun = self:liveItem()
        if #KnoxDrag.extras == 0 and KnoxDrag.partFits(e.item, gun, self:player()) then
            KnoxDrag.cancel()
            KnoxDrag.attachPart(self:player(), gun, e.item)
            return true
        end
        -- a magazine or rounds onto the gun here: it is loaded (the author 2026-11-14)
        local what = #KnoxDrag.extras == 0 and KnoxDrag.ammoFor(e.item, gun)
        if what then
            local items = e.items
            KnoxDrag.cancel()
            KnoxDrag.loadInto(self:player(), gun, items, what)
            return true
        end
        local ok = self:accepts(e.item)
        local other = self:fromOtherHand()
        local source = KnoxDrag.sourceInfo()
        KnoxDrag.cancel()
        if ok and other then
            self:swapHands(e.item, source)
        elseif ok then
            self:equip(e.item, source)
        end
        return true
    end
    local pp = self.pressPart
    self.pressPart = nil
    if pp then
        local part, gun = self:partUnderMouse()
        if part == pp then KnoxGridView.takePartOff(self:player(), part, gun) end
        return true
    end
    local p = self.press
    self.press = nil
    if not p then return true end
    local now = getTimestampMs()
    if p.item and now - self.lastClickMs < DOUBLE_CLICK_MS then
        self.lastClickMs = 0
        self:unequip(p.item)
    else
        self.lastClickMs = now
    end
    return true
end

--- The menu of the layer shown.
function KnoxEquipSlot:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end   -- (an item is held: the button may turn it, see KnoxDragLayer)

    local item = self:liveItem()
    if not item then return true end
    if KnoxContextMenu then KnoxContextMenu.setTarget({item}, self.panel.playerNum) end
    ISInventoryPaneContextMenu.createMenu(self.panel.playerNum, true, {item},
        self:getAbsoluteX() + x, self:getAbsoluteY() + y)
    return true
end

-- Panel ---------------------------------------------------------------------------

KnoxEquipmentPanel = ISPanel:derive("KnoxEquipmentPanel")

--- Sizes, all derived from the grid cell so the column scales with the screen.
function KnoxEquipmentPanel.metrics()
    local c = T.cell
    local m = {}
    m.S = math.floor(c * 1.75 + 0.5)    -- slot side
    m.g = math.max(4, math.floor(c / 6 + 0.5))   -- gap between slots
    m.gm = T.pad                         -- gap around the model
    m.width = T.pad * 2 + m.S * 5 + m.gm * 2
    return m
end

function KnoxEquipmentPanel.columnWidth()
    return KnoxEquipmentPanel.metrics().width
end

function KnoxEquipmentPanel:new(x, y, w, h, playerNum)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.background = false
    o.worn = {}
    o.wornCache = {}
    o.slots = {}
    o.mmbWas = isMouseButtonDown(2)
    o.pendingNow = {}
    return o
end

function KnoxEquipmentPanel:player()
    return getSpecificPlayer(self.playerNum)
end

local function addSlot(panel, slot, x, y, w, h)
    slot:initialise()
    slot:setX(x)
    slot:setY(y)
    slot:setWidth(w)
    slot:setHeight(h)
    panel:addChild(slot)
    table.insert(panel.slots, slot)
    return slot
end

function KnoxEquipmentPanel:createChildren()
    local m = KnoxEquipmentPanel.metrics()
    self.m = m
    local S, g, gm, pad = m.S, m.g, m.gm, T.pad
    local titleH = T.fontH(T.fontHeader)
    local top = pad + titleH + gm
    self.top = top
    self.worn = E.collect(self:player(), self.worn, self.wornCache)

    -- left column: 6 square slots; right column: 5 slots stretched to the same height
    local mh = 6 * S + 5 * g
    for i, id in ipairs(E.LEFT) do
        addSlot(self, KnoxEquipSlot:new(self, "wear", id, getText("IGUI_Knox_Slot_" .. id)),
            pad, top + (i - 1) * (S + g), S, S)
    end
    local rx = self:getWidth() - pad - S
    local rn = #E.RIGHT
    local rh = math.floor((mh - (rn - 1) * g) / rn)
    for i, id in ipairs(E.RIGHT) do
        addSlot(self, KnoxEquipSlot:new(self, "wear", id, getText("IGUI_Knox_Slot_" .. id)),
            rx, top + (i - 1) * (rh + g), S, rh)
    end

    -- model box between the slot columns
    local mx = pad + S + gm
    local mw = rx - gm - mx
    self.modelBox = {x = mx, y = top, w = mw, h = mh}
    local av = ISUI3DModel:new(mx, top, mw, mh)
    av:initialise()
    if T.ownAvatar then T.ownAvatar(self.screen, av) end
    av:instantiate()
    av:setDirection(IsoDirections.S)
    av:setIsometric(false)
    av:setZoom(0)
    av:setYOffset(0)
    av:setDoRandomExtAnimations(false)
    av:setAnimSetName("player-avatar")
    av:setState("idle")
    av.animateWhilePaused = true
    -- dropping clothes on the model puts them on
    local panel = self
    av.onMouseUp = function(model, x, y)
        if KnoxDrag.isActive() then
            if not KnoxDrag.canEquip(panel:player()) then KnoxDrag.cancel() return true end
            local item = KnoxDrag.entity.item
            local fromBody = KnoxDrag.entity.fromBody
            local source = KnoxDrag.sourceInfo()
            KnoxDrag.cancel()
            if not fromBody and E.wearLoc(item) ~= "" then
                KnoxActions.equipWithReturn(panel:player(), item, source, "wear")
            end
            return true
        end
        return ISUI3DModel.onMouseUp(model, x, y)
    end
    self:addChild(av)
    self.model = av

    -- The approved equipment study (2026-12-06). Keep the original bottom edge on short screens.
    local hy = top + mh + gm
    local full = self:getWidth() - pad * 2
    local height = math.min(3 * S + 2 * g, self:getHeight() - pad - hy)
    local topH = math.max(1, math.floor((height - g) / 2))
    local handH = math.max(1, height - topH - g)
    local handW = math.floor((full - 2 * g) * 0.28)
    local by = hy + topH + g
    local back = KnoxQuickSlot:new(self.screen, 0, getText("IGUI_Knox_Slot_backAttach"), "Back")
    back:initialise()
    back:setX(pad)
    back:setY(hy)
    back:setWidth(full)
    back:setHeight(topH)
    self:addChild(back)
    self.backSlot = back
    addSlot(self, KnoxEquipSlot:new(self, "hand", false, getText("IGUI_Knox_Slot_secondary")), pad, by, handW, handH)
    addSlot(self, KnoxEquipSlot:new(self, "hand", true, getText("IGUI_Knox_Slot_primary")), pad + full - handW, by, handW, handH)
    addSlot(self, KnoxEquipSlot:new(self, "both", nil, getText("IGUI_Knox_Slot_both")),
        pad + handW + g, by, full - 2 * (handW + g), handH)
end

function E.knoxHotReload()
    T.listEpoch = T.listEpoch + 1
end

-- The character model: with the Java part it repeats the character's pose
-- in the world every frame (actions, walking, aiming) and holds what the
-- character holds; its look is refreshed when clothes, hands or the hotbar
-- change, and every couple of seconds (blood, dirt).
local LOOK_MS = 2000

-- Author, 2026-12-29. Vanilla, Spongie and the wardrobe use the same leaf
-- callback. Context rows are pooled: identify both the source and the new type.
local function tryOnItem(panel, player, now)
    local option, menu
    if KnoxContextMenu and KnoxContextMenu.hover then option, menu = KnoxContextMenu.hoveredOption() end
    if option and option.onSelect and option.onSelect == ISInventoryPaneContextMenu.onClothingItemExtra
            and option.param2 == player and type(option.param1) == "string" and option.target
            and not option.notAvailable and not option.isDisabled and not option.subOption
            and menu.options[menu.mouseOver] == option and not menu:isMouseOut()
            and knoxAvatarTryVariant and T.switch("tryOn") and not KnoxDrag.isActive()
            and not (KnoxSettings and KnoxSettings.instance) then
        panel.fitHover = nil
        local item, extra = option.target, option.param1
        if panel.fitOption ~= option or panel.fitOrigin ~= item or panel.fitExtra ~= extra then
            panel.fitOption, panel.fitOrigin, panel.fitExtra, panel.fitSince = option, item, extra, now
            panel.fitSample = nil
            if item:IsClothing() and not item:isBroken() then
                panel.fitSample = item:getFullType() == extra and item or ISInventoryPaneContextMenu.getItemInstance(extra)
            end
        end
        if now - panel.fitSince < 300 or not panel.fitSample then return nil end
        if panel.fitSample == item then return item end
        return panel.fitSample, item
    end
    if panel.fitOption then panel.fitOption, panel.fitOrigin, panel.fitExtra, panel.fitSample = nil, nil, nil, nil end
    -- Normal grid fitting uses the tooltip's own clock.
    local tip = KnoxTooltip.tip
    if not (not option and tip and tip.knoxShown and tip.knoxShowMs and now - tip.knoxShowMs >= 300
            and tip.item and tip.item == KnoxTooltip.lastHover and KnoxTooltip.playerNum == panel.playerNum
            and not KnoxTooltip.fold and not KnoxDrag.isActive() and not (KnoxSettings and KnoxSettings.instance)
            and knoxAvatarTryOn and T.switch("tryOn")) then
        panel.fitHover = nil
        return nil
    end
    if panel.fitHover ~= tip.item then
        panel.fitHover = tip.item
        panel.fitClothing = tip.item:IsClothing()
    end
    if panel.fitClothing then return tip.item end
end

-- The same item can move to another slot without its ID changing. Keep
-- references and slots instead of joining all IDs every frame (2026-12-30).
local function lookList(old, list, fitting)
    local n = list:size()
    local changed = old.count ~= n
    local locations = old.locations
    if not locations then locations = {} old.locations = locations end
    for i = 1, n do
        local entry = list:get(i - 1)
        local it = entry:getItem()
        local loc = entry.getLocation and entry:getLocation()
        if it == fitting then fitting = nil end
        if it ~= old[i] or loc ~= locations[i] then
            old[i], locations[i] = it, loc
            changed = true
        end
    end
    for i = n + 1, old.count or 0 do old[i], locations[i] = nil, nil end
    old.count = n
    return changed, fitting
end

local function lookChanged(panel, player, hands, fitting, cache)
    local old = panel.look
    if not old then old = {attached = {}} panel.look = old end
    local primary, secondary = player:getPrimaryHandItem(), player:getSecondaryHandItem()
    local changed = lookList(old.attached, player:getAttachedItems())
    if cache then
        -- The panel just checked every worn item in collect.
        if old.cache ~= cache or old.revision ~= cache.revision then
            old.cache, old.revision, old.worn = cache, cache.revision, nil
            changed = true
        end
        if fitting then
            for i = 1, cache.count do
                if cache[i].item == fitting then fitting = nil break end
            end
        end
    else
        old.cache = nil
        old.worn = old.worn or {}
        local wornChanged
        wornChanged, fitting = lookList(old.worn, player:getWornItems(), fitting)
        changed = changed or wornChanged
    end
    if old.player ~= player or old.hands ~= hands or old.primary ~= primary or old.secondary ~= secondary then
        old.player, old.hands, old.primary, old.secondary = player, hands, primary, secondary
        changed = true
    end
    return changed, fitting
end

-- Author, 2026-12-29. Both poses are live only during the dissolve. The
-- second child draws last, after the normal avatar and before panel:render.
local FIT_MS = 200

local function fittingModel(panel)
    local b = panel.modelBox
    local av = ISUI3DModel:new(b.x, b.y, b.w, b.h)
    av:initialise()
    if T.ownAvatar then T.ownAvatar(panel.screen, av) end
    av:instantiate()
    av:setIsometric(false)
    av:setZoom(0)
    av:setYOffset(0)
    av:setDoRandomExtAnimations(false)
    av:setAnimSetName("player-avatar")
    av:setState("idle")
    av.animateWhilePaused = true
    av.onMouseUp = panel.model.onMouseUp
    function av:prerender()
        ISUI3DModel.prerender(self)
        if panel.fitBlend then knoxAvatarBlend(self.javaObject, 1, 0) end
    end
    panel:addChild(av)
    av:setVisible(false)
    panel.fitModel = av
    return av
end

local function dress(av, player, hands, item, original)
    if hands and knoxAvatarSetHands then
        local p, s = string.match(hands, "^([^|]*)|(.*)$")
        knoxAvatarSetHands(av.javaObject, p, s)
    end
    if original then return knoxAvatarTryVariant(av.javaObject, player, original, item) end
    if item then return knoxAvatarTryOn(av.javaObject, player, item) end
    av:setCharacter(player)
end

function KnoxEquipmentPanel:updateModel(player, cache)
    local av, other = self.model, self.fitModel
    local hands = knoxAvatarHands(player)
    local now = getTimestampMs()
    local candidate, original = tryOnItem(self, player, now)
    if not other and self.fitItem then
        -- DEV reload from the original single-model fitting.
        self.fitItem, self.look = nil, nil
    end
    local changed, fitting = lookChanged(self, player, hands, candidate, cache)
    local refresh = changed or now - (self.lookMs or 0) > LOOK_MS
    if refresh then
        self.lookMs = now
        dress(av, player, hands)
    end
    -- In a car keep the standing pose instead of copying the seat's skeleton.
    local mirror = player:getVehicle() == nil
    local t = self.fitAmount or 0
    local dt = self.fitTime and math.max(0, now - self.fitTime) or 0
    self.fitTime = now
    local newFit = fitting ~= self.fitItem or original ~= self.fitOriginal
    if fitting and (newFit or refresh) then
        other = other or fittingModel(self)
        if newFit then
            other:setDirection(av:getDirection())
            E.fitRequest = (E.fitRequest or 0) + 1
            self.fitRequest, self.fitStart, self.fitReady = E.fitRequest, now, false
            t, dt = 0, 0
        end
        self.fitItem, self.fitOriginal = fitting, original
        self.fitValid = dress(other, player, hands, fitting, original)
    elseif not fitting and self.fitItem and changed then
        t = 0   -- the outfit or hands actually changed
    end
    local want = fitting and self.fitValid
    if want or self.fitItem then
        if not knoxAvatarBlend or not T.animOn() or (KnoxSettings and KnoxSettings.instance) then
            t = want and 1 or 0
        elseif want and not self.fitReady and self.fitStart and now - self.fitStart < 800 then
            t = 0
        elseif want then
            t = math.min(1, t + dt / FIT_MS)
        else
            t = math.max(0, t - dt / FIT_MS)
        end
        local baseVisible, fitVisible = t < 1, want or t > 0
        if self.fitOnly ~= (not baseVisible) then
            self.fitOnly = not baseVisible
            av:setVisible(baseVisible)
        end
        if self.fitVisible ~= fitVisible then
            self.fitVisible = fitVisible
            other:setVisible(fitVisible)
        end
        self.fitAmount = t
        self.fitBlend = baseVisible and fitVisible and t * t * (3 - 2 * t) or nil
        if fitVisible then
            if not want and other.mouseDown then av:setDirection(other:getDirection()) end
            knoxAvatarMirror(other.javaObject, player, mirror)
        elseif not fitting then
            self.fitItem, self.fitOriginal, self.fitValid = nil, nil, nil
        end
    end
    if not self.fitOnly then knoxAvatarMirror(av.javaObject, player, mirror) end
end

function KnoxEquipmentPanel:render()
    if self.fitBlend then self.fitReady = knoxAvatarBlend(self.fitModel.javaObject, 2, self.fitBlend) end
end

-- The panel's title and the model's box: a ready list per player, for good (the
-- inventory's FPS, stage 2 - the author, 2026-10-29)
local panelLists = {}

function KnoxEquipmentPanel:prerender()
    local player = self:player()
    self.wornCache = self.wornCache or {}   -- existing DEV panel
    self.worn = E.collect(player, self.worn, self.wornCache)
    self.pendingNow = KnoxGrid.pendingList()   -- read by the slots while they draw

    -- Author, 2026-12-26: poll once for the panel, inspect the displayed layer.
    local mmb = isMouseButtonDown(2)
    if mmb and not self.mmbWas and not KnoxDrag.isActive() and not KnoxQuickSlot.moving
            and KnoxControls.actionFor("mouse", KnoxControls.mods() .. "mmb") == "inspect" then
        for _, slot in ipairs(self.slots) do
            if slot:isMouseOver() then
                local item = slot:liveItem()
                if item then KnoxInspectWindow.openFor(item, self.playerNum) end
                break
            end
        end
    end
    self.mmbWas = mmb

    self:updateModel(player, self.wornCache)

    local w = self:getWidth()
    local pad = T.pad
    local fh = T.fontH(T.fontHeader)
    -- title: section name and who we are
    -- (the name and the day put together when the day changes, not every frame)
    local desc = player:getDescriptor()
    local days = math.floor(player:getHoursSurvived() / 24)
    local first, last = desc:getForename(), desc:getSurname()
    local hd = self.headText
    if not hd or hd.days ~= days or hd.first ~= first or hd.last ~= last then
        local who = first .. " " .. last .. ", " .. getText("IGUI_Knox_Day", days + 1)
        hd = {days = days, first = first, last = last, title = T.upper(getText("IGUI_Knox_Equipment")), who = T.upper(who)}
        self.headText = hd
    end
    -- (from the ready list while the name, the day and the sizes stay)
    local b = self.modelBox
    local L = panelLists[self.playerNum]
    if not L then
        L = T.newList()
        panelLists[self.playerNum] = L
    end
    if not T.listDraw(self, L, hd, w, b.x * 10000 + b.y, b.w * 10000 + b.h) then
        T.text(self, hd.title, pad, pad, T.color.bright, T.fontHeader)
        -- a long name or a long word for "day" must not run into the title
        local room = w - pad * 3 - T.measure(T.fontHeader, hd.title)
        -- (in capitals, in the heavier caption font, on the title's middle)
        local wf = T.fontCaps
        T.textRight(self, T.fit(hd.who, wf, room), w - pad, pad + math.floor((fh - T.fontH(wf)) / 2), T.color.text, wf)

        -- model box frame
        T.rect(self, b.x, b.y, b.w, b.h, T.color.cell, T.modelAlpha())
        T.tileFrame(self, b.x, b.y, b.w, b.h, T.color.tileEdge, 1, E.SLOT_FRAME)
        T.listEnd(L)
    end
    if self.fitBlend and not knoxAvatarBlend(self.model.javaObject, 0, self.fitRequest or 0) then
        self.fitBlend = nil
        self.fitReady = true
    end
end
