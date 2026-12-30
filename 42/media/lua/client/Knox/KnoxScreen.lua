-- The full-screen Knox screen from the mockup: tabs and weight on top, three
-- columns (equipment, inventory, surroundings), quick slots at the bottom.

require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxDrag"
require "Knox/KnoxTooltip"
require "Knox/KnoxGridView"
require "Knox/KnoxInventoryPanel"
require "Knox/KnoxEquipment"
require "Knox/KnoxSelect"
require "Knox/KnoxActions"
require "Knox/KnoxSplitDialog"
require "Knox/KnoxLootPanel"
require "Knox/KnoxContainerWindow"
require "Knox/KnoxDevPanel"
require "Knox/KnoxInspectWindow"
require "Knox/KnoxSlotPicker"
require "Knox/KnoxPinned"
require "Knox/KnoxControls"
require "Knox/KnoxHealthPanel"
if not KnoxSnake then require "Knox/KnoxSnake" end

local T = KnoxTheme
local DRAG_START_PX = 5

-- Quick slot (one hotbar slot) -------------------------------------------------

KnoxQuickSlot = KnoxQuickSlot or ISUIElement:derive("KnoxQuickSlot")

--- `defName`: show the hotbar slot with this definition name (e.g. "Back"),
--- found again every frame (slots come and go with belts and holsters);
--- `label`: caption instead of the slot number.
function KnoxQuickSlot:new(screen, index, label, defName)
    local o = ISUIElement:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.screen = screen
    o.index = index
    o.label = label
    o.defName = defName
    return o
end

--- Index of the hotbar slot with definition name `name`, or nil.
function KnoxQuickSlot.indexOf(hb, name)
    if not hb or not hb.availableSlot then return nil end
    for i, slot in ipairs(hb.availableSlot) do
        if slot.def and slot.def.name == name then return i end
    end
    return nil
end

function KnoxQuickSlot:hotbar()
    return getPlayerHotbar(self.screen.playerNum)
end

function KnoxQuickSlot:slot()
    local hb = self:hotbar()
    return hb and hb.availableSlot and hb.availableSlot[self.index]
end

function KnoxQuickSlot:item()
    local hb = self:hotbar()
    return hb and hb.attachedItems and hb.attachedItems[self.index]
end

--- The hotbar index an item is being dragged from (another quick slot), or nil.
local function fromQuick()
    local e = KnoxDrag.entity
    local from = e and e.fromBody and e.slotId and string.match(e.slotId, "^quick:(%d+)$")
    return from and tonumber(from) or nil
end

--- An item dragged here from quick slot `from`: can the two change places? (what is
--- here goes to `from`, if there is anything - the author, 2026-10-29)
function KnoxQuickSlot:canSwap(item, from)
    local hb, slot = self:hotbar(), self:slot()
    local other = hb and hb.availableSlot and hb.availableSlot[from]
    if not slot or not other or from == self.index or not hb.attachedItems or hb.attachedItems[from] ~= item
            or KnoxGrid.pendingOf(item) or not hb:canBeAttached(slot, item) then return false end
    local here = self:item()
    return here == nil or (not KnoxGrid.pendingOf(here) and hb:canBeAttached(other, here))
end

function KnoxQuickSlot:accepts(item)
    local hb, slot = self:hotbar(), self:slot()
    if not hb or not slot or not slot.def then return false end
    local from = fromQuick()
    if from then return self:canSwap(item, from) end
    -- from the body only out of a hand (the game's attach takes it out of the
    -- hand first); worn things stay where they are
    local e = KnoxDrag.entity
    if e.fromBody and e.slotId ~= "hand1" and e.slotId ~= "hand2" and e.slotId ~= "hands" then return false end
    local here = self:item()
    return item ~= here and not (here and KnoxGrid.pendingOf(here)) and hb:canBeAttached(slot, item)
end

--- The game's attachment of `item` in hotbar slot `slot` (a bag on the back moves
--- what the back holds: ISHotbar.attachItem's replacements).
local function attachmentIn(hb, slot, item)
    local def = slot.def
    local at = def.attachments[item:getAttachmentType()]
    if def.name == "Back" and hb.replacements and hb.replacements[item:getAttachmentType()] then
        at = hb.replacements[item:getAttachmentType()]
    end
    return at
end

--- Item `item` from quick slot `from` here, what is here to `from`: the item is taken
--- off and put on here (as the game's own replacing in a slot), and as it is put on,
--- what was here hangs in `from` at once. (Two takings off and two puttings on in a
--- row stuck: the game ends these actions on their animation's event, and the same
--- animation once more doesn't start again - the move stood still, the author's
--- bench 2026-10-29.)
function KnoxQuickSlot:swapFrom(item, from)
    local hb, player = self:hotbar(), self.screen:player()
    local slot, other, here, index = self:slot(), hb.availableSlot[from], self:item(), self.index
    KnoxGrid.track(player, {item}, {kind = "slot", id = "quick:" .. from}, {kind = "slot", id = "quick:" .. index}, function()
        hb:setAttachAnim(item, slot.def)
        ISTimedActionQueue.add(ISDetachItemHotbar:new(player, item))
        local put = ISAttachItemHotbar:new(player, item, attachmentIn(hb, slot, item), index, slot.def)
        if here then
            local kind, def = other.slotType, other.def
            local perform = put.perform
            put.perform = function(a)
                perform(a)
                -- A belt can be changed and a new item attached while this action waits.
                -- Do not overwrite that slot, or restore an item someone else took.
                local current = hb.availableSlot and hb.availableSlot[from]
                if not current or current.slotType ~= kind or current.def ~= def
                        or getPlayerHotbar(player:getPlayerNum()) ~= hb or not hb.attachedItems or hb.attachedItems[from]
                        or hb.attachedItems[index] ~= a.item or not player:getInventory():contains(here)
                        or hb:isInHotbar(here) or not hb:canBeAttached(current, here) then return end
                local at = attachmentIn(hb, current, here)
                if at and at ~= "null" then
                    hb:attachItem(here, at, from, def, false)
                    if syncItemFields then syncItemFields(player, here) end
                end
            end
        end
        ISTimedActionQueue.add(put)
    end)
end

-- A quick slot's ready list (the inventory's FPS, stage 2 - the author, 2026-10-29):
-- one per slot of each player, for good, as the equipment slots' (KnoxEquipment).
-- It holds the cell, the item and the frame while the slot is not under the mouse.
KnoxQuickSlot.lists = rawget(KnoxQuickSlot, "lists") or {}
local quickLists = KnoxQuickSlot.lists

function KnoxQuickSlot:render()
    if self.knoxReleased then return end
    if self.defName then
        self.index = KnoxQuickSlot.indexOf(self:hotbar(), self.defName) or 0
    end
    local w, h = self:getWidth(), self:getHeight()
    local item = self:liveItem()
    local over = self:isMouseOver()
    local back = self.defName == "Back"
    -- an item leaving this slot stays here faded until its move ends
    local alpha = 1
    if self.slotIndex ~= self.index then
        self.slotIndex, self.slotKey = self.index, "quick:" .. self.index
    end
    local id = self.slotKey
    local moves = self.screen.pendingNow
    local moving = moves and (not moves.slots or moves.slots[1])
    local leaving, progress
    if moving then leaving, progress = KnoxGrid.leavingSlot(moves, id) end
    if leaving then item, alpha = leaving, 0.4 end
    -- being dragged out: faded, as a tile in a bag (the author 2026-11-14)
    local dragged = not leaving and item ~= nil and KnoxDrag.entity ~= nil and KnoxDrag.entity.item == item
    if dragged then alpha = 0.3 end
    local backShade = 0
    if back and item and not leaving then
        local player = self.screen:player()
        local primary, secondary = player:getPrimaryHandItem(), player:getSecondaryHandItem()
        if item == primary or item == secondary then
            backShade = 2
            alpha = math.min(alpha, 0.2)
        elseif primary or secondary then
            backShade = 1
            alpha = math.min(alpha, 0.45)
        end
    end
    local cat, dy, da, level = false, 0, 1, nil
    if item then
        cat = T.category[T.categoryOf(item)]
        level = T.levelOf(self, item)   -- (its state: the colour's height, condition_v3, the author, 2026-10-31)
        dy, da = T.settleIn(self, (not leaving) and item or nil)   -- just hung here: it settles in
    end
    local windowOpen = item and not leaving and KnoxThread.isOpenFor(item)
    -- (from the ready list while the slot is not under the mouse: the key is all it
    -- shows - the item, its place, how it comes in, its colour, its number, its state,
    -- a window about it)
    -- Only the quick row uses faint attachment icons in empty slots (2026-12-11).
    local slot = not back and not item and self:slot()
    local hint = slot and slot.texture
    local L
    if not over then
        L = self.readyList
        if not L then
            local key = self.screen.playerNum .. (self.defName or self.index)
            L = quickLists[key] or T.newList()
            quickLists[key], self.readyList = L, L
        end
        local flags = (leaving and 1 or 0) + (windowOpen and 2 or 0) + (dragged and 4 or 0) + backShade * 8
        if T.listDraw(self, L, item or hint or false, w * 10000 + h, flags, dy, da, cat, self.pos or self.index, T.levelKey(item, h, level)) then L = false end
    end
    if L ~= false then
        T.rect(self, 0, 0, w, h, T.color.cell, T.slotAlpha())
        if item then
            T.tileFill(self, 0, 0, w, h, level, cat, alpha)
            local side = math.floor(math.min(w, h) * 0.66)
            T.itemIcon(self, item, math.floor((w - side) / 2), math.floor((h - side) / 2) + dy, side, alpha * da)
        elseif hint then
            local side = math.floor(math.min(w, h) * 0.5)
            self:drawTextureScaledAspect(hint, math.floor((w - side) / 2), math.floor((h - side) / 2), side, side, 0.2, 1, 1, 1)
        end
        if self.label and not back then
            T.text(self, T.fit(T.upper(self.label), T.fontTile, w - 8), 5, 2, T.color.dim, T.fontTile, item and 1 or 0.8)
        elseif not self.label then
            T.outlinedLeft(self, tostring(self.pos or self.index), 6, 3, T.color.dim, T.fontTile)
        end
        local edge = item and T.color.tileFrame or T.color.tileEdge
        if KnoxDrag.isActive() and over then
            local ok = self:accepts(KnoxDrag.entity.item)
                or (#KnoxDrag.extras == 0 and KnoxDrag.partFits(KnoxDrag.entity.item, item, self.screen:player()))
            local c = ok and T.color.slotDropOk or T.color.bad
            self:drawRect(0, 0, w, h, 0.22, c.r, c.g, c.b)
            edge = c
        elseif over then
            edge = item and T.color.tileHover or T.color.hoverEdge
        end
        KnoxEquip.drawSlotFrame(self, w, h, edge, leaving)
        if L then T.listEnd(L) end
    end
    -- a slot moved with Alt: dark where it was, a sand frame where it would go (as on the hotbar)
    local frame = KnoxEquip.SLOT_FRAME
    local mv = KnoxQuickSlot.moving
    if mv and mv.moved then
        if mv.slot == self then self:drawRect(0, 0, w, h, 0.55, 0, 0, 0)
        elseif over and self.pos then T.tileFrame(self, -2, -2, w + 4, h + 4, T.color.accent, 1, frame) end
    end
    if item and not leaving and KnoxEquip.replace[item] then
        T.replaceMark(self, 0, 0, w, h, frame)
    end
    if item and not leaving and KnoxContextMenu and KnoxContextMenu.isTarget(item) then
        KnoxContextMenu.drawTarget(self, 0, 0, w, h, frame)   -- its context menu is open
    elseif windowOpen then
        T.itemWindowHighlight(self, 0, 0, w, h, KnoxThread.FRAME)
    end
    if progress then T.progress(self, 0, 0, w, h, progress) end
    local use = item and not leaving and KnoxGrid.useNow[item]
    if use then
        -- An attached item in hand shows its action in the hand slot (2026-12-11).
        local player = self.screen:player()
        if item ~= player:getPrimaryHandItem() and item ~= player:getSecondaryHandItem() then
            T.inUse(self, 0, 0, w, h, use, frame)
        end
    end
    if (moving and KnoxGrid.arrivingSlot(moves, id)) or KnoxEquip.isHinted(id) then
        T.target(self, 0, 0, w, h, nil, nil, frame)
    end

    if over and not KnoxDrag.isActive() and not KnoxQuickSlot.moving then
        if item and not leaving then
            -- a gun here: what fits it lit up, its panel above or below (KnoxLoad, 2026-10-30)
            -- - with the quick items' key held; then no tooltip of its own over the panel's cells
            KnoxTooltip.want(item, self.screen.playerNum,
                KnoxLoad and KnoxLoad.tipQuiet(item, instanceof(item, "HandWeapon") and KnoxLoad.panelOf(item) == "gun"))
            if KnoxLoad then KnoxLoad.slotHover(self, item, self.screen:player(), self.screen.playerNum, self.label and "below" or "above") end
        else
            -- how many carried items can hang here; when some can, the quick pick
            -- panel opens: under the back slot, above the hotbar row
            slot = self:slot()
            local name = slot and (getTextOrNull("IGUI_HotbarAttachment_" .. slot.slotType) or slot.name) or ""
            local cands = self:candidates()
            KnoxEquip.drawAvailable(self, w, h, #cands, self.label == nil)
            if #cands > 0 then
                T.target(self, 0, 0, w, h, nil, nil, frame)
                KnoxSlotPicker.want(self, self.label or name, cands, self:pickFn(), self.label and "below" or "above")
            elseif not self.label then
                -- nothing to offer: just the slot's name above it (the back has its own caption)
                T.text(self, name, 0, -T.fontTileH - 2, T.color.text, T.fontTile)
            end
        end
    elseif not over and not item and KnoxSlotPicker.isOpenFor(self) then
        T.target(self, 0, 0, w, h, nil, nil, frame)   -- its quick pick panel is open (the mouse is on it)
    end
end

--- Carried items that can be attached to this (empty) slot.
function KnoxQuickSlot:candidates()
    local hb, slot = self:hotbar(), self:slot()
    if not hb or not slot then return {} end
    return KnoxEquip.candidates(self, self.screen:player(), function(it)
        return it:getAttachmentType() ~= nil and hb:canBeAttached(slot, it)
    end)
end

--- What choosing an item in the quick pick panel does: attach it here.
function KnoxQuickSlot:pickFn()
    local hb, slot, index, player = self:hotbar(), self:slot(), self.index, self.screen:player()
    local kind, def = slot and slot.slotType, slot and slot.def
    return function(it)
        -- The picker stays open when the pointer leaves the slot. The player,
        -- belt and item can all have changed before the click (audit, 2026-12-30).
        if self.knoxReleased then return end
        local current = self:slot()
        if not player or self.screen:player() ~= player or player:isDead()
                or not current or self:hotbar() ~= hb or self.index ~= index or current.slotType ~= kind
                or current.def ~= def or self:item() or not it or KnoxGrid.pendingOf(it) then return end
        local c = it:getContainer()
        if not KnoxGrid.onCharacter(c, player) or not c:contains(it) or KnoxGrid.isEquippedNow(it, player)
                or (KnoxSearch and KnoxSearch.unseen(it)) or not hb:canBeAttached(current, it) then return end
        KnoxGrid.track(player, {it}, KnoxEquip.gridSourceOf(it, player), {kind = "slot", id = "quick:" .. index}, function()
            hb:attachItem(it, slot.def.attachments[it:getAttachmentType()], index, slot.def, true)
        end)
    end
end

--- The attached item, unless it is in a move (then it shows only as a faded copy).
function KnoxQuickSlot:liveItem()
    local item = self:item()
    if item and KnoxGrid.pendingOf(item) then return nil end
    return item
end

-- Moving a quick slot to another place with the slot-moving key held (Alt unless set otherwise),
-- as on Knox's hotbar (the author 2026-11-14): only how they are shown changes (KnoxHotbarOrder).
local MOVE_PX = 6
KnoxQuickSlot.moving = nil   -- {slot, index, x, y, moved}

local function canMove(self)
    return self.pos ~= nil and not self.defName and KnoxHotbarOrder ~= nil and T.on("hotbar")
        and KnoxControls.isHeld("hotbarMove") and not KnoxDrag.isActive()
end

--- The slot being moved, at the mouse (drawn on the drag layer, over everything); off with the button.
function KnoxQuickSlot.drawMove(ui)
    local mv = KnoxQuickSlot.moving
    if not mv then return end
    if not isMouseButtonDown(0) or not mv.slot.screen:isVisible() then
        KnoxQuickSlot.moving = nil
        return
    end
    if not mv.moved then return end
    local size = mv.slot:getWidth()
    local x = math.floor(getMouseX() - ui:getAbsoluteX() - size / 2)
    local y = math.floor(getMouseY() - ui:getAbsoluteY() - size / 2)
    local hb = mv.slot:hotbar()
    local item = hb and hb.attachedItems and hb.attachedItems[mv.index]
    if item then
        T.dragTile(ui, item, x, y, size, size, nil, 0.9)
        local side = math.floor(size * 0.66)
        T.itemIcon(ui, item, x + math.floor((size - side) / 2), y + math.floor((size - side) / 2), side, 1)
    else
        T.rect(ui, x, y, size, size, T.color.cell, 0.9)
        local slot = hb and hb.availableSlot and hb.availableSlot[mv.index]
        if slot and slot.texture then
            local side = math.floor(size * 0.5)
            ui:drawTextureScaledAspect(slot.texture, x + math.floor((size - side) / 2), y + math.floor((size - side) / 2), side, side, 0.2, 1, 1, 1)
        end
    end
    T.tileFrame(ui, x, y, size, size, T.color.accent)
end

-- Slot indices are not stable identities. A change of belt can keep the
-- same number of slots while replacing the one under the mouse (2026-12-30).
local function sameSlot(self, p)
    local slot = self:slot()
    return not self.knoxReleased and slot and self.index == p.index and self:hotbar() == p.bar
        and slot.slotType == p.kind and slot.def == p.def and p.player and self.screen:player() == p.player
end

function KnoxQuickSlot:onMouseDown(x, y)
    local slot = self:slot()
    self.press = nil
    if self.knoxReleased or not slot then return true end
    local p = {index = self.index, x = getMouseX(), y = getMouseY(), bar = self:hotbar(),
               player = self.screen:player(), kind = slot.slotType, def = slot.def}
    if canMove(self) then
        p.slot = self
        KnoxQuickSlot.moving = p
    else
        p.item = self:liveItem()
        self.press = p
    end
    return true
end

function KnoxQuickSlot:onMouseMove(dx, dy)
    local mv = KnoxQuickSlot.moving
    if mv and mv.slot == self and not mv.moved
            and math.abs(getMouseX() - mv.x) + math.abs(getMouseY() - mv.y) >= MOVE_PX then
        mv.moved = true
    end
    local p = self.press
    if p and p.item and not KnoxDrag.isActive() and isMouseButtonDown(0) then
        if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) >= DRAG_START_PX then
            if sameSlot(self, p) and p.item == self:liveItem() then
                KnoxDrag.startFromBody(p.item, "quick:" .. self.index)
            end
            self.press = nil
        end
    end
end

function KnoxQuickSlot:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function KnoxQuickSlot:onMouseUpOutside(x, y)
    self.press = nil
end

function KnoxQuickSlot:onMouseUp(x, y)
    if self.knoxReleased then return true end
    local hb, slot = self:hotbar(), self:slot()
    local mv = KnoxQuickSlot.moving
    if mv then
        -- a slot let go on another: shown there from now on (a press without a move: nothing)
        KnoxQuickSlot.moving = nil
        if mv.moved and slot and self.pos and self.pos ~= mv.slot.pos and mv.slot.screen == self.screen
                and sameSlot(mv.slot, mv) and T.on("hotbar") and KnoxHotbarOrder
                and KnoxHotbarOrder.indexAt(hb, self.pos) == self.index and KnoxHotbarOrder.move(hb, mv.index, self.pos) then
            getSoundManager():playUISound("UIActivateButton")
        end
        return true
    end
    if KnoxDrag.isActive() then
        local item = KnoxDrag.entity.item
        -- a part onto the gun in this slot: it goes on the gun, at once (the author 2026-11-14)
        local gun = self:item()
        local player = self.screen:player()
        if not KnoxDrag.canEquip(player) then KnoxDrag.cancel() return true end
        if #KnoxDrag.extras == 0 and KnoxDrag.partFits(item, gun, player) then
            KnoxDrag.cancel()
            KnoxDrag.attachPart(player, gun, item)
            return true
        end
        local ok = self:accepts(item)
        local from = fromQuick()
        local source = KnoxDrag.sourceInfo()
        KnoxDrag.cancel()
        if ok and from then
            self:swapFrom(item, from)
        elseif ok then
            local index = self.index
            KnoxGrid.track(self.screen:player(), {item}, source, {kind = "slot", id = "quick:" .. index}, function()
                hb:attachItem(item, slot.def.attachments[item:getAttachmentType()], index, slot.def, true)
            end)
        end
        return true
    end
    local p = self.press
    self.press = nil
    if p and not p.item then return true end   -- empty: the quick pick panel does the choosing
    if p and hb and sameSlot(self, p) and p.item == self:liveItem() and hb:isAllowedToActivateSlot() then
        -- Track progress on the slot the item is actually leaving.
        local index = self.index
        local player, item = self.screen:player(), p.item
        local primary = item == player:getPrimaryHandItem()
        local secondary = item == player:getSecondaryHandItem()
        local quickId = "quick:" .. index
        local sourceId, target = quickId, nil
        if primary or secondary then
            sourceId = primary and (secondary and "hands" or "hand1") or "hand2"
            target = {kind = "slot", id = quickId}
        end
        -- For a draw, the queued equip action supplies the actual hand destination.
        KnoxGrid.track(player, {item}, {kind = "slot", id = sourceId}, target, function() hb:activateSlot(index) end)
    end
    return true
end

function KnoxQuickSlot:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end   -- (an item is held: the button may turn it, see KnoxDragLayer)

    local hb = self:hotbar()
    local item = self:liveItem()
    if not self.knoxReleased and hb and item and self:slot() then
        if KnoxContextMenu then KnoxContextMenu.setTarget({item}, self.screen.playerNum) end
        hb:doMenu(self.index)
    end
    return true
end

-- Screen ------------------------------------------------------------------------

KnoxScreen = KnoxScreen or ISPanel:derive("KnoxScreen")

-- A DEV reload can keep the previous window and its list IDs (2026-12-30).
local function searchLists(lists)
    if not lists.search then lists.search = T.newList() end
    if not lists.found then lists.found = T.newList() end
end

-- Re-record the screen and rebuild the quick row when DEV reloads it.
function KnoxScreen.knoxHotReload()
    T.listEpoch = T.listEpoch + 1
    local screen = KnoxScreen.instance
    if not screen then return end
    screen.quickCount = nil
    if screen.lists then searchLists(screen.lists) end
    if screen.searchBox then screen:syncSearchBox() end
    -- Drop the old news child from an inventory already open in DEV (2026-12-11).
    if screen.news then
        screen:removeChild(screen.news)
        screen.news = nil
    end
    if screen.tab == "News" then screen:setTab("Equipment") end
end

KnoxScreen.TABS = {"Equipment", "Health", "Skills", "Crafting", "Map"}
-- The stage of the UI overhaul each tab is (ROADMAP.md), on a small plate under
-- it - the one being made now in sand. The map has none (the user, 2026-10-14);
-- the journal tab is gone.
-- (the health tab came into stage 1 with 1.0: the author, 2026-10-18)
-- (Health back to stage 2: its tab is put off until 2.0 - the author, 2026-10-19)
KnoxScreen.TAB_STAGE = {Equipment = 1, Health = 2, Skills = 3, Crafting = 4}
KnoxScreen.STAGE_NOW = 1

function KnoxScreen:new(playerNum)
    local o = ISPanel:new(0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.openedBy = getSpecificPlayer(playerNum)
    o.background = false
    o.quickSlots = {}
    o.quickMmbWas = isMouseButtonDown(2)
    o.quickCount = -1
    o.tab = "Equipment"
    -- the parts drawn from ready lists (T.listDraw; the inventory's FPS, stage 1) - the
    -- same lists for every opening (written anew for the new screen: Java keeps them)
    if not rawget(KnoxScreen, "readyLists") then
        KnoxScreen.readyLists = {top = T.newList(), buttons = T.newList(), time = T.newList(), cols = T.newList(),
                                 invW = T.newList(), lootW = T.newList(), bot = T.newList(), hints = T.newList()}
    end
    o.lists = KnoxScreen.readyLists
    searchLists(o.lists)
    return o
end

function KnoxScreen:player()
    return getSpecificPlayer(self.playerNum)
end

function KnoxScreen:createChildren()
    local c = T.cell
    self.topH = math.floor(c * 1.17 + 0.5)
    self.botH = math.floor(c * 1.6 + 0.5)
    self.margin = math.floor(c * 0.42 + 0.5)
    local m = self.margin
    -- the tabs' stage plates: a row of their own under the top bar, a pad from it
    -- and a margin above the columns (squeezed into the margin they touched both)
    self.stageGap = T.pad
    self.stagePlateH = T.fontTileH + 8
    local colY = self.topH + self.stageGap + self.stagePlateH + m
    -- (down to a margin above the bottom bar: counted from colY, which the stage
    -- plates push down - from the top bar it ran under the bottom bar by their height)
    local colH = self:getHeight() - colY - self.botH - m

    local eqW = KnoxEquipmentPanel.columnWidth()
    local invW = KnoxInventoryPanel.columnWidth() + 6
    local lootW = math.max(0, self:getWidth() - m * 4 - eqW - invW)
    self.columns = {
        {x = m, w = eqW},
        {x = m * 2 + eqW, w = invW},
        {x = m * 3 + eqW + invW, w = lootW},
    }
    self.colY, self.colH = colY, colH

    self.equipment = KnoxEquipmentPanel:new(m, colY, eqW, colH, self.playerNum)
    self.equipment.screen = self
    self.equipment:initialise()
    self:addChild(self.equipment)

    -- inventory column: a title row, then the scrolling grids
    -- the title sits a pad down, level with the equipment column's, and the first
    -- grid's header starts level with that column's top slots (its title, then its gap)
    local titleH = T.fontH(T.fontHeader) + KnoxEquipmentPanel.metrics().gm
    -- (a pad above the column's bottom edge: the grids scroll out of sight before it)
    self.inventory = KnoxInventoryPanel:new(self.columns[2].x, colY + titleH, invW, colH - titleH - T.pad, self.playerNum)
    self.inventory:initialise()
    self:addChild(self.inventory)
    self.invTitleH = titleH

    self:buildSearch()

    local loot = self.columns[3]
    if loot.w > T.cell * 8 then
        -- (its first row level with the first grid's header in the inventory column, which starts a pad down)
        self.loot = KnoxLootPanel:new(loot.x + T.pad, colY + titleH + T.pad, loot.w - T.pad * 2, colH - titleH - T.pad * 2, self.playerNum)
        self.loot:initialise()
        self:addChild(self.loot)
    end
end

function KnoxScreen:markAllDirty()
    if self.inventory then self.inventory:markAllDirty() end
    if self.loot and self.loot.view then self.loot.view:markDirty() end
end

local function quickOrder(hb)
    if hb and hb.availableSlot and KnoxHotbarOrder and T.on("hotbar") then return KnoxHotbarOrder.order(hb) end
end

local function releaseQuick(q)
    if not q then return end
    q.knoxReleased, q.press, q.knoxCandidates, q.knoxSettle = true, nil, nil, nil
    if KnoxQuickSlot.moving and KnoxQuickSlot.moving.slot == q then KnoxQuickSlot.moving = nil end
    local p = KnoxSlotPicker.instance
    local req = KnoxSlotPicker.request
    if (p and (p.owner == q or (q.knoxLoadRef and p.owner == q.knoxLoadRef)))
            or (req and (req.owner == q or (q.knoxLoadRef and req.owner == q.knoxLoadRef))) then
        KnoxSlotPicker.dismiss()
    end
    -- A removed slot may never be drawn again. Keep its Java ID, not its owner.
    local L = q.readyList
    if L and L.ui == q then L.ok, L.ui, L.k1 = false, nil, nil end
    if T.releaseFrost then T.releaseFrost(q) end
end

function KnoxScreen:rebuildQuickSlots(hb, order)
    for _, q in ipairs(self.quickSlots) do
        releaseQuick(q)
        self:removeChild(q)
    end
    self.quickSlots = {}
    if not hb then
        hb = getPlayerHotbar(self.playerNum)
        order = quickOrder(hb)
    end
    local n = hb and hb.availableSlot and #hb.availableSlot or 0
    self.quickOwner, self.quickOrder, self.quickCount = hb, order, n
    self.quickStamp = KnoxHotbarOrder and KnoxHotbarOrder.stamp or 0
    local size = math.floor(T.cell * 1.17 + 0.5)
    local gap = math.max(4, math.floor(T.cell / 6))
    -- Align the quick row with the equipment column's outer frame (2026-12-11).
    local x = self.columns[1].x
    local y = self:getHeight() - self.botH + math.floor((self.botH - size) / 2)
    -- in the order the bar shows them (KnoxHotbarOrder, with Knox's bar)
    for pos = 1, n do
        local i = order and order[pos] or pos
        local q = KnoxQuickSlot:new(self, i)
        q.pos = pos
        q:initialise()
        q:setX(x + (pos - 1) * (size + gap))
        q:setY(y)
        q:setWidth(size)
        q:setHeight(size)
        self:addChild(q)
        table.insert(self.quickSlots, q)
    end
end

local INVENTORY_PANEL_FRAME = 3

local function drawPanel(ui, x, y, w, h, frame)
    T.rect(ui, x, y, w, h, T.color.window, T.bgAlpha())
    if frame then
        T.tileFrame(ui, x, y, w, h, T.color.border, 1, frame)
    else
        T.border(ui, x, y, w, h, T.color.border)
    end
end

-- Search by name: one field in the top bar, after the tabs. What it holds is
-- looked for in every grid at once (KnoxGridView.query): matches get a sand
-- frame, the rest dims, and the containers say how many matches they hold - the
-- character's bags always, the surroundings only once looked into. The game's
-- text box does the typing; its plate, the magnifier and the clear cross are
-- Knox's. Esc empties it first, then closes the screen.

--- The field's plate on the top bar: {x, y, w, h}.
function KnoxScreen:searchRect()
    local tabs = self:tabRects()
    local c = self.tabsFor
    if not c.search or c.topH ~= self.topH or c.pad ~= T.pad then
        local x = tabs[#tabs].x + tabs[#tabs].w + T.pad * 2
        local h = math.floor(T.cell * 0.62 + 0.5)
        -- Center above the divider rather than including its three pixels (2026-12-11).
        local y = math.floor((self.topH - INVENTORY_PANEL_FRAME - h) / 2 + 0.5)
        c.search, c.cross = {x, y, T.cell * 5, h}, {x + T.cell * 5 - h, y, h, h}
        c.topH, c.pad = self.topH, T.pad
    end
    return c.search
end

--- The "Found N" button right of the field (shown while something is searched;
--- it opens KnoxFoundWindow), or nil. Its number is counted a few times a second.
function KnoxScreen:foundRect()
    local query = KnoxGridView.query()
    if not query then return nil end
    local now = getTimestampMs()
    if not self.foundCountMs or now - self.foundCountMs > 300 or self.foundQuery ~= query then
        self.foundCount = KnoxFoundWindow and KnoxFoundWindow.count(self) or 0
        self.foundCountMs, self.foundQuery = now, query
    end
    local r = self:searchRect()
    local c = self.foundFor
    if c and c.field == r and c.count == self.foundCount and c.font == T.fontCaps then
        return c.rect, c.text, c.num
    end
    local text = T.upper(getText("IGUI_Knox_Found"))
    local num = tostring(self.foundCount or 0)
    -- [pad] caption [pad] plate [margin]: the plate keeps the button's margin
    -- above, below and to its right (T.barMargin)
    local w = T.pad + T.measure(T.fontCaps, text) + T.pad + T.countPlateW(num, r[4]) + T.barMargin(r[4])
    local rect = {r[1] + r[3] + T.pad, r[2], w, r[4]}
    self.foundFor = {field = r, font = T.fontCaps, count = self.foundCount, rect = rect, text = text, num = num}
    return rect, text, num
end

local function paintFoundButton(ui, plate, r, text, num, hot, open, framePx)
    local some = num ~= "0"
    T.button(ui, r, "", {hover = hot, active = open, framePx = framePx})
    if not framePx and (hot or open) then T.tileFrame(ui, r[1], r[2], r[3], r[4], T.color.accent) end
    T.inkLeft(ui, text, r[1] + T.pad, r[2], r[4], (hot or open) and T.color.accent or (some and T.color.text or T.color.dim))
    T.countPlate(ui, plate, num, r[1] + r[3] - T.barMargin(r[4]), r[2], r[4], some)
end

function KnoxScreen:drawFoundButton(mOver, mx, my)
    local r, text, num = self:foundRect()
    if not r then return end
    if mOver == nil then mOver, mx, my = self:isMouseOver(), self:getMouseX(), self:getMouseY() end
    local hot = mOver and T.inRect(mx, my, r)
    local open = KnoxFoundWindow and KnoxFoundWindow.instance ~= nil
    local plate = self.foundPlate or {}
    self.foundPlate = plate
    -- A new value must reach T.rollNumber before a previous picture can be
    -- reused. Let it draw every step of its 180 ms roll (audit, 2026-12-30).
    local still = plate.text == num and (num == "0" or not plate.old or getTimestampMs() - plate.rollMs >= 180)
    local L = self.lists.found
    if not still or not T.listDraw(self, L, r, hot, open) then
        paintFoundButton(self, plate, r, text, num, hot, open, INVENTORY_PANEL_FRAME)
        if still then T.listEnd(L) end
    end
    return r
end

--- The clear cross at the field's right end.
function KnoxScreen:searchClearRect()
    self:searchRect()
    return self.tabsFor.cross
end

function KnoxScreen:searchTextRect()
    local r = self:searchRect()
    -- The native entry centers the font's line box. Its visible letters sit
    -- above the center, so lower the line within the plate (author, 2026-12-12).
    local topPad = 2 * math.floor(r[4] / 20 + 0.5)
    return r[1] + r[4], r[2] + topPad, r[3] - r[4] * 2, r[4] - topPad, topPad
end

local function searchFont()
    -- Knox's own body font (the Java part lends it to the game's text box as a
    -- UIFont), else a game font of the same height
    return T.javaFonts and knoxFieldFont and type(T.fontText) == "table" and knoxFieldFont("body", T.fontText.size) or nil
end

-- Keep the real entry aligned with its plate after a language / font reload.
function KnoxScreen:syncSearchBox()
    local box = self.searchBox
    local x, y, w, h, topPad = self:searchTextRect()
    box:setX(x)
    box:setY(y)
    box:setWidth(w)
    box:setHeight(h)
    box.knoxSearchTopPad = topPad
    local font = searchFont() or T.gameFont(T.fontText)
    if box.font ~= font then box:setFont(font) end
    local c, d = T.color.bright, T.color.dim
    box:setTextRGBA(c.r, c.g, c.b, 1)
    box:setPlaceholderText(getText("IGUI_Knox_SearchItems"))
    box:setPlaceholderTextRGBA(d.r, d.g, d.b, 1)
    self.searchLayout = self.tabsFor
end

function KnoxScreen:buildSearch()
    local x, y, w, h = self:searchTextRect()
    local box = ISTextEntryBox:new("", x, y, w, h)
    local font = searchFont()
    box.font = font or T.gameFont(T.fontText)
    box:initialise()
    box:instantiate()
    pcall(function()
        if font then box.javaObject:setFont(font) end
        box.javaObject:setCentreVertically(true)   -- the text in the middle of the plate's height
        box:setClearButton(false)                  -- (the cross is Knox's)
    end)
    box.prerender = function() end   -- (its plate is drawn by the screen)
    self.searchBox = box
    self:syncSearchBox()
    if knoxDrawSearchCaret then knoxDrawSearchCaret(box.javaObject) end
    self:addChild(box)
    KnoxScreen.search = nil
end

--- Is the search field being typed in?
function KnoxScreen:searchFocused()
    local box = self.searchBox
    return box ~= nil and box:isFocused() == true
end

--- Empty the field (and stop typing in it).
function KnoxScreen:clearSearch()
    local box = self.searchBox
    if not box then return end
    box:setText("")
    -- B42 keeps even a never-focused new textbox in Core (author, 30 Dec 2026).
    if self.closed or box:isFocused() then box:unfocus() end
    self.searchRaw, self.searchQuery, self.foundQuery = nil, nil, nil
    KnoxScreen.search = nil
end

-- The magnifier: Knox's own smooth picture (tools/make_lens.ps1), tinted. (Of
-- rectangles, then pixel by pixel, it came out crooked, then jagged - seen in
-- game 2026-10-14.)
local function drawLens(ui, x, y, s, c)
    if KnoxScreen.lensTex == nil then KnoxScreen.lensTex = getTexture("media/ui/knox_lens.png") or false end
    if KnoxScreen.lensTex then ui:drawTextureScaledAspect(KnoxScreen.lensTex, x, y, s, s, 1, c.r, c.g, c.b) end
end
function KnoxScreen:drawSearch(mOver, mx, my)
    local box = self.searchBox
    if not box or not box:getIsVisible() then return end   -- (the grids' tab only)
    local raw = box:getText() or ""
    if raw ~= self.searchRaw then
        local text = string.gsub(raw, "^%s+", "")
        -- A trailing %s+$ tries every start in a long run of internal spaces.
        -- Strip from the other end in one pass on pasted queries (2026-12-30).
        if string.find(string.sub(text, -1), "%s") then
            local reversed = string.gsub(string.reverse(text), "^%s+", "")
            text = string.reverse(reversed)
        end
        self.searchRaw, self.searchQuery = raw, text ~= "" and T.lower(text) or nil
        if not self.searchQuery then self.foundQuery = nil end
    end
    KnoxScreen.search = self.searchQuery
    local r = self:searchRect()
    if mOver == nil then mOver, mx, my = self:isMouseOver(), self:getMouseX(), self:getMouseY() end
    local hot = mOver and T.inRect(mx, my, r)
    local focused = box:isFocused()
    -- a click anywhere else ends the typing (the text stays)
    if focused and isMouseButtonDown(0) and not hot then
        box:unfocus()
        focused = false
    end
    local on = KnoxScreen.search ~= nil
    local cr = self.tabsFor.cross
    local xHot = hot and T.inRect(mx, my, cr)
    -- Only Knox's plate and icons. The native entry draws the text and caret.
    local L = self.lists.search
    if T.listDraw(self, L, r, focused or on, hot, raw ~= "", xHot) then return r end
    T.rect(self, r[1], r[2], r[3], r[4], T.color.cell)
    local edge = (focused or on) and T.color.accent or (hot and T.color.text or T.color.tileEdge)
    T.tileFrame(self, r[1], r[2], r[3], r[4], edge, 1, INVENTORY_PANEL_FRAME)
    local lc = (focused or on) and T.color.accent or T.color.dim
    local ls = math.floor(r[4] * 0.56)
    drawLens(self, r[1] + math.floor((r[4] - ls) / 2), r[2] + math.floor((r[4] - ls) / 2), ls, lc)
    if raw ~= "" then
        -- the cross that empties it
        local xc = xHot and T.color.accent or T.color.dim
        local p = math.floor(cr[3] * 0.32)
        for i = 0, cr[3] - p * 2 - 2 do
            self:drawRect(cr[1] + p + i, cr[2] + p + i, 2, 2, 1, xc.r, xc.g, xc.b)
            self:drawRect(cr[1] + cr[3] - p - 2 - i, cr[2] + p + i, 2, 2, 1, xc.r, xc.g, xc.b)
        end
    end
    T.listEnd(L)
    return r
end

-- Settings demo, 2026-11-23: the same search field and Found button without
-- setting KnoxScreen.search or focusing a native text entry.
local searchPreviewClearOpts = {align = "right"}
function KnoxScreen.drawSearchPreview(ui, state, x, y, text, num, open)
    local h, w = math.floor(T.cell * 0.62 + 0.5), T.cell * 5
    local c = T.color
    T.rect(ui, x, y, w, h, c.cell)
    if text ~= "" then T.tileFrame(ui, x, y, w, h, c.accent)
    else T.border(ui, x, y, w, h, c.tileEdge) end
    local side = math.floor(h * 0.56)
    drawLens(ui, x + math.floor((h - side) / 2), y + math.floor((h - side) / 2), side,
        text ~= "" and c.accent or c.dim)
    T.inkLeft(ui, text, x + h, y, h, c.text, T.fontText)
    if text == "" then return nil end
    local clear = state.clearRect or {}
    state.clearRect = clear
    clear[1], clear[2], clear[3], clear[4] = x, y, w - T.pad, h
    searchPreviewClearOpts.font = T.fontText
    T.label(ui, string.char(215), clear, c.dim, searchPreviewClearOpts)
    state.foundRect, state.foundPlate = state.foundRect or {}, state.foundPlate or {}
    local r = state.foundRect
    local label = T.upper(getText("IGUI_Knox_Found"))
    r[1], r[2], r[3], r[4] = x + w + T.pad, y,
        T.pad * 2 + T.measure(T.fontCaps, label) + T.countPlateW(num, h) + T.barMargin(h), h
    paintFoundButton(ui, state.foundPlate, r, label, num, false, open)
    return r
end

--- The settings button at the right edge of the top bar.
function KnoxScreen:settingsRect()
    local side = math.floor(T.cell * 0.62 + 0.5)
    return self:getWidth() - self.margin - side, math.floor((self.topH - side) / 2), side, side
end
--- Snake stays next to the gear with or without the DEV button (author, 2026-12-13).
function KnoxScreen:snakeRect(x, y, w, h)
    if not x then x, y, w, h = self:settingsRect() end
    return x - T.pad - w, y, w, h
end
--- "DEV" button left of Snake: the test bench (game started with -debug, or DEV
--- mode switched on with Insert - see KnoxTestBench; the bench is left out of
--- the Workshop build, so there players never get the button).
function KnoxScreen:devRect(sx, cy, ch)
    if not (KnoxTestBench and KnoxTestBench.devOn()) then return nil end
    if not sx then
        local x, y, _, h = self:snakeRect()
        sx, cy, ch = x, y, h
    end
    local text = "DEV"
    local w = T.buttonW(text)
    return sx - T.pad - w, cy, w, ch, text
end

--- Tab rectangles along the top bar: {x, w, id, label}.
--- (asked several times a frame - the tabs, the search field after them, the
--- clock, the clicks: laid out once for the font, cell and margin there are)
function KnoxScreen:tabRects()
    local c = self.tabsFor
    if c and c.font == T.fontTab and c.cell == T.cell and c.margin == self.margin
            and c.epoch == T.listEpoch then return c.list end
    local list, x = {}, math.floor(self.margin / 2)
    local padX = math.floor(T.cell * 0.37 + 0.5)
    for _, id in ipairs(KnoxScreen.TABS) do
        local label = T.upper(getText("IGUI_Knox_Tab_" .. id))
        local w = T.measure(T.fontTab, label) + padX * 2
        table.insert(list, {x = x, w = w, id = id, label = label})
        x = x + w
    end
    self.tabsFor = {font = T.fontTab, cell = T.cell, margin = self.margin, list = list, epoch = T.listEpoch}
    return list
end

--- The tab's stage on a plate in the gap under the top bar: "STAGE 1 · NOW" in
--- sand for the stage being made, the later ones dark in a grey frame.
function KnoxScreen:drawTabStage(tr)
    local n = KnoxScreen.TAB_STAGE[tr.id]
    if not n then return end
    local now = n == KnoxScreen.STAGE_NOW
    -- (just "STAGE 1": the sand says it is the one now - "· NOW" dropped, the author 2026-10-18)
    local text = T.upper(getText("IGUI_Knox_TabStage", tostring(n)))
    local f = T.fontTile
    local h = self.stagePlateH
    local w = T.measure(f, text) + math.floor(T.pad * 0.75) * 2
    -- in the middle under its tab (they stood at the tabs' left edges and so
    -- looked off their tabs: the author, 2026-10-20)
    local x = tr.x + math.floor((tr.w - w) / 2)
    local y = self.topH + self.stageGap
    if now then
        T.rect(self, x, y, w, h, T.color.accent)
    else
        T.rect(self, x, y, w, h, T.color.header, T.bgAlpha())
        T.tileFrame(self, x, y, w, h, T.color.tileEdge, 1, INVENTORY_PANEL_FRAME)
    end
    -- (centred by the letters' own pixels, both ways: by the font's box it sat left and low)
    local c = now and T.color.ink or T.color.dim
    T.inkCentre(self, text, x, y, w, h, c.r, c.g, c.b, 1, f)
end

-- Tabs Knox doesn't draw yet (later stages) open the game's own window for
-- now, in place of the screen. (Health: Knox's own tab, KnoxHealthPanel - the
-- game's window only with the "health" module off.)
local GAME_TABS = {
    Health = function(playerNum) getPlayerInfoPanel(playerNum):toggleView(xpSystemText.health) end,
    Skills = function(playerNum) getPlayerInfoPanel(playerNum):toggleView(xpSystemText.skills) end,
    Crafting = function(playerNum) ISEntityUI.OpenHandcraftWindow(getSpecificPlayer(playerNum), nil) end,
    Map = function(playerNum) ISWorldMap.ShowWorldMap(playerNum) end,
}

--- Can the tab be used? (the world map can be off in the sandbox options)
function KnoxScreen.tabAvailable(id)
    if id == "Map" then return ISWorldMap ~= nil and ISWorldMap.IsAllowed() end
    return id == "Equipment" or GAME_TABS[id] ~= nil
end

function KnoxScreen:setTab(id)
    if id == self.tab or not KnoxScreen.tabAvailable(id) then return end
    local open = GAME_TABS[id]
    if id == "Health" and T.on("health") and KnoxHealthPanel then open = nil end
    if open then
        local playerNum = self.playerNum
        self:close()
        open(playerNum)
        return
    end
    self.tab = id
    local main = id == "Equipment"
    -- Narrow screens have no loot child. The entry after that gap must hide too.
    self.equipment:setVisible(main)
    self.inventory:setVisible(main)
    if self.loot then self.loot:setVisible(main) end
    if self.searchBox then self.searchBox:setVisible(main) end
    if not main then
        self:clearSearch()
        KnoxSlotPicker.dismiss()
        if KnoxFoundWindow and KnoxFoundWindow.instance then KnoxFoundWindow.instance:close() end
    end
    -- the health tab (KnoxHealthPanel) takes the columns' place, made the first time
    if id == "Health" and not self.health then
        self.health = KnoxHealthPanel:new(self.margin, self.colY, self:getWidth() - self.margin * 2, self.colH, self.playerNum, self)
        self.health:initialise()
        self:addChild(self.health)
        self.health:shown()
    elseif self.health then
        if id == "Health" then self.health:shown() end
        self.health:setVisible(id == "Health")
    end
    if not main then
        KnoxDrag.cancel()
        KnoxSelect.clear()
        if KnoxSplitDialog.instance then KnoxSplitDialog.instance:close() end
        KnoxContainerWindow.closeAll()
        KnoxInspectWindow.closeAll()
    end
end

local function overAt(on, mx, my, x, y, w, h)
    return on and mx >= x and my >= y and mx < x + w and my < y + h
end

-- The bottom bar's coin pictures (only once read: KnoxRoadmap's pinned pictures, T.readyTex;
-- up here: the prerender asks whether they are there for its ready list)
local function coinTexture(name)
    return KnoxRoadmap and KnoxRoadmap.tex(name) or nil
end

--- A car's dashboard puts itself on top of everything when the character gets
--- in - over this screen too, if it was open. It is hidden while the screen is
--- open and shown again when it closes.
function KnoxScreen:hideDashboard()
    local dash = getPlayerVehicleDashboard and getPlayerVehicleDashboard(self.playerNum)
    if dash and dash:getIsVisible() then
        dash:setVisible(false)
        self.dashHidden = dash
    end
    -- (Knox's own dashboard, in place of the game's: KnoxDashboard)
    local kd = KnoxDashboard and KnoxDashboard.instance
    if kd and kd:getIsVisible() then
        if kd.goneAt and kd.finishHide then
            kd:finishHide()
        else
            kd:setVisible(false)
            self.knoxDashHidden = kd
        end
    end
end

function KnoxScreen:showDashboard()
    local dash = self.dashHidden
    self.dashHidden = nil
    -- (out of the car meanwhile: the game has taken it off the screen itself)
    if dash and dash.vehicle and self:player() and self:player():getVehicle() then dash:setVisible(true) end
    -- (got in while the screen was open: Knox's dashboard came up hidden on its own,
    -- KnoxDashboard.show - not by this screen, so not in knoxDashHidden; the author,
    -- 2026-10-21: it stayed away until getting in again)
    local kd = self.knoxDashHidden or (KnoxDashboard and KnoxDashboard.instance)
    self.knoxDashHidden = nil
    if kd and kd.shownAt and self:player() and self:player():getVehicle() then kd:setVisible(true) end
end

--- What the screen hid while open, shown again (closing, or the screen failing:
--- KnoxMain screenFailed). Each on its own: one failing doesn't keep the other hidden.
function KnoxScreen:restoreHidden()
    pcall(self.showDashboard, self)
    local hb = self.hidHotbar
    self.hidHotbar = nil
    if hb then pcall(hb.setVisible, hb, true) end
end

--- A bar's fill on its way to `target` (0..1): it grows and shrinks over a
--- moment instead of jumping. One memory per bar (`key`) on the screen.
local function eased(screen, key, target)
    local now = getTimestampMs()
    local s = screen.bars and screen.bars[key]
    if not s then
        screen.bars = screen.bars or {}
        s = {v = target, ms = now}
        screen.bars[key] = s
    end
    if s.v == target then s.ms = now return target end
    local dt = math.min(100, now - s.ms)
    s.ms = now
    s.v = s.v + (target - s.v) * T.anim(math.min(1, dt / 90), "anim.bars")
    if math.abs(target - s.v) < 0.002 then s.v = target end
    return s.v
end

function KnoxScreen:startSelectionBand()
    if self.tab ~= "Equipment" or KnoxDrag.isActive() then return end
    local band = KnoxSelect.newBand(getMouseX(), getMouseY())
    band.selected = {}
    KnoxSelect.band = band
end

local function addVisibleBandItems(view, sel, x0, y0, x1, y1)
    if not view or not view:getIsVisible() or not view.layout then return end
    local holder = view.parent
    local vx, vy = view:getAbsoluteX(), view:getAbsoluteY()
    local hx, hy = holder:getAbsoluteX(), holder:getAbsoluteY()
    local w, h = view:pxSize()
    view:addBandItems(sel, math.max(x0, hx, vx) - vx, math.max(y0, hy, vy) - vy,
        math.min(x1, hx + holder:getWidth(), vx + w) - vx,
        math.min(y1, hy + holder:getHeight(), vy + h) - vy)
end

-- One band can cross both columns and the grids in open container windows.
-- Clip each grid to the area that contains it.
function KnoxScreen:updateSelectionBand()
    local b = KnoxSelect.band
    local mx, my = getMouseX(), getMouseY()
    local down = isMouseButtonDown(0)
    if not b.active and math.abs(mx - b.mx) + math.abs(my - b.my) >= DRAG_START_PX then
        b.active = true
    end
    if b.active then
        local ax, ay = self:getAbsoluteX(), self:getAbsoluteY()
        local windows = KnoxContainerWindow.list
        local hasWindows = #windows > 0
        local x = math.max(hasWindows and ax or ax + self.columns[2].x, math.min(ax + self:getWidth(), mx))
        local top = hasWindows and ay or ay + self.colY
        local bottom = hasWindows and ay + self:getHeight() or ay + self.colY + self.colH
        local y = math.max(top, math.min(bottom, my))
        local invScroll = self.inventory:getYScroll()
        local loot = self.loot
        local lootScroll = loot and loot.area:getYScroll()
        if x ~= b.x1 or y ~= b.y1 or invScroll ~= b.invScroll or lootScroll ~= b.lootScroll or #windows ~= b.windowCount then
            b.x1, b.y1, b.invScroll, b.lootScroll = x, y, invScroll, lootScroll
            b.windowCount = #windows
            local x0, x1 = math.min(b.x0, x), math.max(b.x0, x)
            local y0, y1 = math.min(b.y0, y), math.max(b.y0, y)
            local sel = b.selected
            for it in pairs(sel) do sel[it] = nil end
            for it in pairs(b.base) do sel[it] = true end
            for _, section in ipairs(self.inventory.sections) do
                addVisibleBandItems(section.view, sel, x0, y0, x1, y1)
            end
            if loot then addVisibleBandItems(loot.view, sel, x0, y0, x1, y1) end
            for _, window in ipairs(windows) do
                if window.host == self and window:getIsVisible() then
                    addVisibleBandItems(window.view, sel, x0, y0, x1, y1)
                end
            end
            KnoxSelect.items = sel
            KnoxSelect.toggles = KnoxSelect.toggles + 1
        end
    end
    if not down then KnoxSelect.band = nil end
end

function KnoxScreen:prerender()
    local player = self:player()
    if self.closed then return end
    if not player or (self.openedBy and player ~= self.openedBy) or not T.on("inventory") then
        self:close()
        return
    end
    if self.settingsBackdropAlpha and knoxUiPartAlpha then knoxUiPartAlpha(self.settingsBackdropAlpha) end
    self.knoxDrawn = true   -- (the hotbar gives way from now on: KnoxHotbar render)
    self:hideDashboard()
    local hb = getPlayerHotbar(self.playerNum)
    local order = quickOrder(hb)
    if (hb and hb.availableSlot and #hb.availableSlot or 0) ~= self.quickCount
            or hb ~= self.quickOwner or order ~= self.quickOrder
            or (KnoxHotbarOrder and KnoxHotbarOrder.stamp ~= self.quickStamp) then
        self:rebuildQuickSlots(hb, order)
    end
    self.pendingNow = KnoxGrid.pendingList()   -- read by the quick slots while they draw
    -- Author, 2026-12-26: the quick row also works on tabs without the equipment panel.
    local mmb = isMouseButtonDown(2)
    if mmb and not self.quickMmbWas and not KnoxDrag.isActive() and not KnoxQuickSlot.moving
            and KnoxControls.actionFor("mouse", KnoxControls.mods() .. "mmb") == "inspect" then
        local back = self.equipment.backSlot
        local item = self.equipment:isVisible() and back and back:isMouseOver() and back:liveItem()
        if not item then
            for _, slot in ipairs(self.quickSlots) do
                if slot:isMouseOver() then
                    item = slot:liveItem()
                    break
                end
            end
        end
        if item then KnoxInspectWindow.openFor(item, self.playerNum) end
    end
    self.quickMmbWas = mmb
    KnoxGrid.updateUse(player)          -- items the current action works with
    KnoxEquip.updateHints(player)       -- slots to light up
    if KnoxLoad then KnoxLoad.sync() end     -- what fits the thing under the mouse, lit up
    KnoxSlotPicker.sync(self)                -- quick pick panel of an empty slot
    KnoxContainerWindow.updateAll()
    KnoxInspectWindow.updateAll()
    -- (the search is ticked by the surroundings column; a screen too narrow for
    -- one still searches its bag windows and bags)
    if not self.loot and self.tab == "Equipment" and KnoxSearch then KnoxSearch.tick(nil, nil) end
    if KnoxSelect.band then self:updateSelectionBand() end

    local W, H = self:getWidth(), self:getHeight()
    local fh = T.fontH(T.fontHeader)
    -- The parts that look the same frame after frame come from ready lists (Java,
    -- T.listDraw), each drawn here again when its key changes - what it shows, where,
    -- which of it is under the mouse (the inventory's FPS, stage 1, the author
    -- 2026-10-28). The mouse is asked once.
    local L = self.lists
    local mOver = self:isMouseOver()
    local mx, my = self:getMouseX(), self:getMouseY()

    -- top bar: tabs in capitals, the active one bright with a sand underline
    local language = getCore():getOptionLanguageName()
    if self.language and language ~= self.language then T.listEpoch = T.listEpoch + 1 end
    self.language = language
    local tabs = self:tabRects()
    if self.searchBox and self.searchLayout ~= self.tabsFor then self:syncSearchBox() end
    local hotTab = false
    for _, tr in ipairs(tabs) do
        if tr.id ~= self.tab and overAt(mOver, mx, my, tr.x, 0, tr.w, self.topH) and KnoxScreen.tabAvailable(tr.id) then
            hotTab = tr.id
        end
    end
    if not T.listDraw(self, L.top, W, H, self.tab, hotTab, KnoxScreen.tabAvailable("Map")) then
        T.rect(self, 0, 0, W, H, T.color.screen, 0.93 * T.bgAlpha())
        T.rect(self, 0, 0, W, self.topH, T.color.header, T.bgAlpha())
        T.rect(self, 0, self.topH - INVENTORY_PANEL_FRAME, W, INVENTORY_PANEL_FRAME, T.color.border)
        local tabH = T.fontH(T.fontTab)
        for _, tr in ipairs(tabs) do
            local active = tr.id == self.tab
            local usable = KnoxScreen.tabAvailable(tr.id)
            local hover = tr.id == hotTab
            local c = active and T.color.bright or (hover and T.color.text or T.color.dim)
            T.textCentre(self, tr.label, tr.x + math.floor(tr.w / 2),
                math.floor((self.topH - tabH) / 2), c, T.fontTab, usable and 1 or 0.35)
            if active then T.rect(self, tr.x, self.topH - INVENTORY_PANEL_FRAME, tr.w, INVENTORY_PANEL_FRAME, T.color.accent) end
            self:drawTabStage(tr)
        end
        T.listEnd(L.top)
    end
    local field = self:drawSearch(mOver, mx, my)
    local sr = field and self:drawFoundButton(mOver, mx, my) or field or self:searchRect()

    local sx, sy, sw0, sh0 = self:settingsRect()
    local setHot = overAt(mOver, mx, my, sx, sy, sw0, sh0)
    local setOpen = KnoxSettings ~= nil and KnoxSettings.instance ~= nil
    local gx, gy, gw, gh = self:snakeRect(sx, sy, sw0, sh0)
    local gameHot = not self.snake and overAt(mOver, mx, my, gx, gy, gw, gh)
    local dx, dy, dw, dh, devText = self:devRect(gx, gy, gh)
    local devOn = dx ~= nil and KnoxDevPanel.instance ~= nil
    local devHot = dx ~= nil and overAt(mOver, mx, my, dx, dy, dw, dh)
    local lit = (setHot and 1 or 0) + (setOpen and 2 or 0)
        + (dx and 4 or 0) + (devOn and 8 or 0) + (devHot and 16 or 0)
        + (gameHot and 32 or 0) + (self.snake and 64 or 0)
    if not T.listDraw(self, L.buttons, W, H, lit) then
        -- settings button
        T.button(self, {sx, sy, sw0, sh0}, "", {hover = setHot, active = setOpen, framePx = INVENTORY_PANEL_FRAME})
        T.button(self, {gx, gy, gw, gh}, "", {hover = gameHot, active = self.snake ~= nil, framePx = INVENTORY_PANEL_FRAME})
        KnoxSnake.icon(self, gx, gy, gw, gameHot or self.snake)
        -- developer button
        if dx then
            T.button(self, {dx, dy, dw, dh}, devText, {hover = devHot, active = devOn, color = T.color.warn, framePx = INVENTORY_PANEL_FRAME})
        end
        T.listEnd(L.buttons)
    end
    if gameHot then KnoxSnake.tongue(self, gx, gy, gw) end
    -- Draw the spinning gear outside the cached button plate (author, 2026-12-12).
    if KnoxScreen.gearTex == nil then KnoxScreen.gearTex = getTexture("media/ui/knox_gear.png") or false end
    if KnoxScreen.gearTex then
        local side = math.floor(sw0 * 0.64)
        local c = (setHot or setOpen) and T.color.accent or T.color.text
        T.drawSettingsGear(self, KnoxScreen.gearTex,
            sx + math.floor((sw0 - side) / 2), sy + math.floor((sh0 - side) / 2), side, c, setHot and not setOpen)
    end

    -- the clock and the game's speed: at the right of the top bar, before the buttons
    -- (right of the search field, and of its Found button while it is there)
    self:drawTime(sr[1] + sr[3] + T.pad * 2, (dx or gx) - T.pad * 2, mOver, mx, my)
    if self.tab == "Equipment" then
        local inv = self.columns[2]
        local loot = self.columns[3]
        local titleY = self.colY + T.pad   -- as KnoxEquipmentPanel draws its own title
        if not T.listDraw(self, L.cols, W, H, loot.w, self.colY, INVENTORY_PANEL_FRAME) then
            -- columns
            for _, col in ipairs(self.columns) do
                if col.w > 0 then drawPanel(self, col.x, self.colY, col.w, self.colH, INVENTORY_PANEL_FRAME) end
            end
            T.caps(self, getText("IGUI_Knox_Inventory"), inv.x + T.pad, titleY, T.color.bright, T.fontHeader)
            if loot.w > 0 then
                T.caps(self, getText("IGUI_Knox_Tab_Surroundings"), loot.x + T.pad, titleY, T.color.bright, T.fontHeader)
            end
            T.listEnd(L.cols)
        end
        -- what the character carries, at the right end of the column's title:
        -- "4.5 / 8 kg" and a thin bar under it (from a ready list while they stay;
        -- where the bar stood is kept for the change a drag would make, drawn live)
        do
            local wNow, wMax = player:getInventoryWeight(), player:getMaxWeight()
            local heavy = wNow > wMax
            local right = inv.x + KnoxInventoryPanel.headerX() + KnoxInventoryPanel.headerW()
            local frac = eased(self, "inventory", math.min(1, wNow / math.max(0.1, wMax)))
            local at = self.invWeightAt
            if not T.listDraw(self, L.invW, wNow, wMax, frac, right, titleY) then
                local valH = T.fontH(T.fontText)
                local wy = titleY + math.floor((fh - valH) / 2)
                local maxText = " / " .. KnoxInventoryPanel.round1(wMax) .. " " .. T.upper(getText("IGUI_Knox_Kg"))
                local maxW = T.measure(T.fontText, maxText)
                local nowText = KnoxInventoryPanel.round1(wNow)
                T.textRight(self, maxText, right, wy, T.color.dim, T.fontText)
                T.textRight(self, nowText, right - maxW, wy, heavy and T.color.bad or T.color.bright, T.fontText)
                -- the bar: left of the figures, on the middle of the title's line
                local barW = T.cell * 2
                local bx = right - maxW - T.measure(T.fontText, nowText) - T.pad - barW
                local by = titleY + math.floor(fh / 2) - 1
                T.rect(self, bx, by, barW, 3, T.color.line)
                T.rect(self, bx, by, math.floor(barW * frac), 3, heavy and T.color.bad or T.color.accent)
                at = self.invWeightAt or {}
                self.invWeightAt = at
                at[1], at[2], at[3], at[4] = bx, by, barW, wy
                T.listEnd(L.invW)
            end
            -- an item being dragged: what the drop under the mouse would do to
            -- the weight - red "+" for a thing coming onto the character, green
            -- "-" for one of the character's own leaving
            self:drawWeightDelta("inventory", self:dragWeightDelta(player), at[1], at[2], at[3], frac, wMax, at[4])
        end
        if loot.w > 0 then
            -- what the chosen container holds, as the inventory column shows the
            -- character's load: a bar and "12.3 / 50 kg", ending where its grid does
            local chosen = self.loot and self.loot.selected
            local head = self.loot and self.loot.header
            if chosen and head and head.x then
                local wNow = chosen:getCapacityWeight() or 0
                local wMax = chosen:getType() ~= "floor" and (chosen:getEffectiveCapacity(player) or 0) or 0
                local right = self.loot:getX() + head.x + head.w
                local lfrac = wMax > 0 and eased(self, "loot", math.min(1, wNow / wMax)) or 0
                local at = self.lootWeightAt
                if not T.listDraw(self, L.lootW, chosen, wNow, wMax, lfrac, right, titleY) then
                    local valH = T.fontH(T.fontText)
                    local wy = titleY + math.floor((fh - valH) / 2)
                    local kg = T.upper(getText("IGUI_Knox_Kg"))
                    -- (the floor has no limit: the weight alone)
                    local maxText = wMax > 0 and (" / " .. KnoxInventoryPanel.round1(wMax) .. " " .. kg) or (" " .. kg)
                    local maxW = T.measure(T.fontText, maxText)
                    local nowText = KnoxInventoryPanel.round1(wNow)
                    local full = wMax > 0 and wNow >= wMax * 0.95
                    T.textRight(self, maxText, right, wy, T.color.dim, T.fontText)
                    T.textRight(self, nowText, right - maxW, wy, full and T.color.bad or T.color.bright, T.fontText)
                    if wMax > 0 then
                        local barW = T.cell * 2
                        local bx = right - maxW - T.measure(T.fontText, nowText) - T.pad - barW
                        local by = titleY + math.floor(fh / 2) - 1
                        T.rect(self, bx, by, barW, 3, T.color.line)
                        T.rect(self, bx, by, math.floor(barW * lfrac), 3, full and T.color.bad or T.color.accent)
                        at = self.lootWeightAt or {}
                        self.lootWeightAt = at
                        at[1], at[2], at[3], at[4] = bx, by, barW, wy
                    end
                    T.listEnd(L.lootW)
                end
                if wMax > 0 then
                    self:drawWeightDelta("loot", self:lootWeightDelta(chosen, player), at[1], at[2], at[3], lfrac, wMax, at[4])
                end
            end
        end
    elseif self.tab ~= "Health" then
        local x0, x1 = self.margin, W - self.margin
        drawPanel(self, x0, self.colY, x1 - x0, self.colH)
        T.textCentre(self, getText("IGUI_Knox_TabSoon"), math.floor(W / 2), self.colY + math.floor(self.colH / 2) - fh,
            T.color.dim, T.fontHeader)
    end

    -- bottom bar: quick slots, key hints and the mod's name
    local botY = H - self.botH
    -- The right edge of the name lines up with the columns above (2026-12-11).
    local last = self.columns and self.columns[#self.columns]
    local right = (last and last.w > 0) and (last.x + last.w) or (W - self.margin)
    -- (where its pieces stand: worked out again for a new size, place or look only)
    local bb = self.botAt
    if not (bb and bb.right == right and bb.botY == botY and bb.epoch == T.listEpoch) then
        local bf = T.fontCaps
        local kw, iw = T.measure(bf, "KNOX"), T.measure(bf, "INVENTORY")
        local space = T.measure(bf, " ")
        local left = right - iw - space - kw
        bb = {right = right, botY = botY, epoch = T.listEpoch, kw = kw, space = space, left = left,
              ty = botY + math.floor((self.botH - T.fontH(bf)) / 2)}
        self.botAt = bb
    end
    if not T.listDraw(self, L.bot, W, H, right) then
        T.rect(self, 0, botY, W, self.botH, T.color.header, T.bgAlpha())
        T.rect(self, 0, botY, W, INVENTORY_PANEL_FRAME, T.color.border)
        T.text(self, "KNOX", bb.left, bb.ty, T.color.bright, T.fontCaps)
        T.text(self, "INVENTORY", bb.left + bb.kw + bb.space, bb.ty, T.color.accent, T.fontCaps)
        T.listEnd(L.bot)
    end
    -- the coin: Boosty, 12 px left of KNOX (the author's mockup boosty_v1, 2026-10-25) - dim and
    -- still at rest, sand with Knox's tooltip under the mouse; a click opens Boosty in the browser
    local s = T.cell / 48
    local cs = math.floor(22 * s + 0.5)
    local coin = self.coinRect or {0, 0, 0, 0}
    self.coinRect = coin
    coin[1], coin[2], coin[3], coin[4] = bb.left - math.floor(12 * s + 0.5) - cs, botY + math.floor((self.botH - cs) / 2), cs, cs
    self.coinHot = overAt(mOver, mx, my, coin[1], coin[2], coin[3], coin[4])
    -- (the coin's pictures come later than the screen: there or not is in the key)
    local coinKey = (self.coinHot and 1 or 0) + (coinTexture("coin_fill") and 2 or 0) + (coinTexture("coin_lines") and 4 or 0)
    -- (the quick slots on the left: the hints leave room for them)
    local lastQ = self.quickSlots[#self.quickSlots]
    local quickRight = lastQ and (lastQ:getX() + lastQ:getWidth()) or -1
    -- (the Health tab has its own hints: its stamp in the key, or the bar kept the inventory's - 2026-11-10)
    local hintStamp = (self.tab == "Health" and self.health) and self.health:hintsStamp() or KnoxControls.stamp
    if not T.listDraw(self, L.hints, coin[1], botY, coinKey, hintStamp, quickRight, W, self.tab) then
        self:drawCoin(coin, self.coinHot)
        -- the key hints: 24 px left of the coin
        self:drawHints(coin[1] - math.floor(24 * s + 0.5), botY + math.floor(self.botH / 2))
        T.listEnd(L.hints)
    end
end

-- The bottom bar's coin (two coins, lines only; the front one filled with the bar's colour)
local COIN_REST = {r = 0x6f / 255, g = 0x74 / 255, b = 0x6d / 255}
local COIN_FILL = {r = 0x1a / 255, g = 0x1d / 255, b = 0x1d / 255}
local COIN_FILL_HOT = {r = 0x25 / 255, g = 0x25 / 255, b = 0x1f / 255}
local TIP_EDGE = {r = 0x4a / 255, g = 0x4f / 255, b = 0x4f / 255}   -- (the item tooltip header's frame)

function KnoxScreen:drawCoin(r, hot)
    local fill, lines = coinTexture("coin_fill"), coinTexture("coin_lines")
    local fc = hot and COIN_FILL_HOT or COIN_FILL
    local lc = hot and T.color.accent or COIN_REST
    if fill then self:drawTextureScaled(fill, r[1], r[2], r[3], r[4], 1, fc.r, fc.g, fc.b) end
    if lines then self:drawTextureScaled(lines, r[1], r[2], r[3], r[4], 1, lc.r, lc.g, lc.b) end
end

local tipBand, tipOpts = {0, 0, 0, 0}, {}

--- The coin's tooltip, Knox's: a header in a double frame with the logo, "Support Knox" /
--- "Boosty and the mod's roadmap", a line, "[LMB] open". Over the columns, right-aligned with
--- the corner's name, above the bar.
function KnoxScreen:drawCoinTip()
    if not self.coinHot or not self.botAt then return end
    local s = T.cell / 48
    local pad = math.floor(8 * s + 0.5)
    local w = math.floor(250 * s + 0.5)
    local titleF = T.fontTab
    local subF = T.javaFonts and T.makeFont("body", T.cell * 0.25) or T.fontTile
    local logo = math.floor(30 * s + 0.5)
    local hh = pad * 2 + math.max(logo, T.fontH(titleF) + T.fontH(subF))
    local kh = T.fontH(T.fontTile) + 4
    local h = pad + hh + pad + 1 + pad + kh + pad
    local x = self.botAt.right - w
    local y = self:getHeight() - self.botH - math.floor(17 * s + 0.5) - h
    T.rect(self, x, y, w, h, T.color.window)
    T.border(self, x, y, w, h, T.color.tileEdge)
    local hx, hy, hw = x + pad, y + pad, w - pad * 2
    T.rect(self, hx, hy, hw, hh, T.color.header)
    T.border(self, hx, hy, hw, hh, TIP_EDGE)
    T.border(self, hx + 1, hy + 1, hw - 2, hh - 2, TIP_EDGE)
    local lt = coinTexture("logo_clean_64")
    if lt then self:drawTextureScaled(lt, hx + pad, hy + math.floor((hh - logo) / 2), logo, logo, 1, 1, 1, 1) end
    local tx = hx + pad + logo + math.floor(10 * s + 0.5)
    local ty = hy + math.floor((hh - T.fontH(titleF) - T.fontH(subF)) / 2)
    tipBand[1], tipBand[2], tipBand[3], tipBand[4] = tx, ty, hx + hw - pad - tx, T.fontH(titleF)
    tipOpts.font = titleF
    T.label(self, getText("IGUI_Knox_CoinTitle"), tipBand, T.color.bright, tipOpts)
    tipBand[2], tipBand[4] = ty + T.fontH(titleF), T.fontH(subF)
    tipOpts.font = subF
    T.label(self, getText("IGUI_Knox_CoinSub"), tipBand, T.color.dim, tipOpts)
    local ly = hy + hh + pad
    T.rect(self, hx, ly, hw, 1, T.color.border)
    T.keyHint(self, hx, ly + 1 + pad, getText("IGUI_Knox_LMB"), getText("IGUI_Knox_CoinOpen"), kh)
end

function KnoxScreen:render()
    if ISPanel.render then ISPanel.render(self) end
    if KnoxSelect.band then
        KnoxGridView.drawSelectionBand(self, KnoxSelect.band, self:getAbsoluteX(), self:getAbsoluteY())
    end
    if knoxDrawSearchCaret and self:searchFocused() and self.searchBox:getIsVisible() then
        knoxDrawSearchCaret(self.searchBox.javaObject)
    end
    self:drawCoinTip()
    if self.settingsBackdropAlpha and knoxUiPartAlpha then knoxUiPartAlpha(1) end
end

--- Key hints right-aligned at `right`, centred on `midY`: [R] повернуть ...
function KnoxScreen:drawHints(right, midY)
    -- (written from the controls as they are bound now; the Health tab's own mouse - its
    -- mockup health_v3, 2026-11-10)
    local health = self.tab == "Health" and self.health or nil
    local stamp = health and health:hintsStamp() or KnoxControls.stamp
    if not self.hints or self.hintsStamp ~= stamp or self.hintsTab ~= self.tab or self.hintsEpoch ~= T.listEpoch then
        self.hintsTab, self.hintsEpoch = self.tab, T.listEpoch
        self.hints = health and health:hints() or KnoxControls.hints()
        self.hintsStamp = stamp
    end
    local gap = math.floor(T.cell * 0.45)
    local kh = T.fontH(T.fontTile) + 4
    local total = 0
    for i, h in ipairs(self.hints) do
        h.w = T.keyW(h.key) + 6 + T.measure(T.fontText, h.label)
        total = total + h.w + (i > 1 and gap or 0)
    end
    -- leave room for the quick slots on the left
    local left = self.quickSlots[#self.quickSlots]
    local minX = left and (left:getX() + left:getWidth() + T.pad * 2) or 0
    local x = right - total
    local first = 1
    while x < minX and first <= #self.hints do
        x = x + self.hints[first].w + gap
        first = first + 1
    end
    for i = first, #self.hints do
        local h = self.hints[i]
        T.keyHint(self, x, midY - math.floor(kh / 2), h.key, h.label, kh)
        x = x + h.w + gap
    end
end

-- Weight of a drag ----------------------------------------------------------------------

--- What an item adds to the carried weight lying in `container` (nil: on the
--- body): its weight with what is in it, less what a worn or held bag takes off.
local function carriedWeight(item, container, player)
    local w = KnoxGrid.weightOf(item)
    local bag = container and container:getContainingItem()
    if bag and KnoxGrid.isEquippedNow(bag, player) then
        w = w * (1 - (bag:getWeightReduction() or 0) / 100)
    end
    return w
end

--- The change of the carried weight if the dragged tiles were dropped where the
--- mouse is: positive over the character's own grids for things from outside,
--- negative over the surroundings for the character's own things; nil otherwise.
--- The character's container the mouse is on right now - a grid of the
--- inventory column or its header - or nil over the empty room beside them:
--- a drop there goes nowhere, so nothing is promised about the weight.
function KnoxScreen:ownContainerUnderMouse()
    local inv = self.inventory
    if not inv or not inv:isMouseOver() then return nil end
    for _, s in ipairs(inv.sections) do
        if s.view:getIsVisible() and s.view:isMouseOver() then return s.view.container end
    end
    local s = inv:sectionAtHeader(inv:getMouseX(), inv:getMouseY())
    return s and s.view.container or nil
end

--- Is the mouse on the chosen container of the surroundings: its grid, its header or a row of the list?
function KnoxScreen:lootUnderMouse()
    local loot = self.loot
    if not loot or not loot:isMouseOver() then return false end
    if loot.view and loot.view:isMouseOver() then return true end
    local mx, my = loot:getMouseX(), loot:getMouseY()
    local H = loot.header
    if H and H.x and my >= 0 and my < H.h and mx >= H.x and mx < H.x + H.w then return true end
    -- (its own row only: a drop on another row goes into that other container)
    for _, rr in ipairs(loot.rowRects or {}) do
        local r = rr.rect
        if rr.entry.container == loot.selected and mx >= r[1] and mx < r[1] + r[3] and my >= r[2] and my < r[2] + r[4] then
            return true
        end
    end
    return false
end

--- The same for the chosen container of the surroundings: what a drop under
--- the mouse would add to it (things from elsewhere, held over the
--- surroundings) or take from it (its own things, held over the character's side).
function KnoxScreen:lootWeightDelta(container, player)
    if not KnoxDrag.isActive() or not container then return nil end
    local extras = KnoxDrag.extras
    local sign
    if self:lootUnderMouse() then
        sign = 1
    elseif self:ownContainerUnderMouse() then
        sign = -1
    else
        return nil
    end
    local sum = 0
    for i = 0, #extras do
        local e = i == 0 and KnoxDrag.entity or extras[i].entity
        for _, it in ipairs(e.items) do
            local inside = it:getContainer() == container
            if (sign > 0 and not inside) or (sign < 0 and inside) then sum = sum + carriedWeight(it, nil, player) end
        end
    end
    return sign * sum
end

--- The hint itself beside a weight bar: "+1.5" in red or "-1.5" in green left
--- of the bar, and that much of the bar in the same color. It comes and goes
--- over a moment and its figure and stretch of the bar follow smoothly as the
--- drag moves from one place to another. `key`: one memory per bar.
function KnoxScreen:drawWeightDelta(key, delta, bx, by, barW, frac, wMax, wy)
    if delta and math.abs(delta) < 0.005 then delta = nil end
    local now = getTimestampMs()
    self.deltas = self.deltas or {}
    local s = self.deltas[key]
    if not s then
        s = {v = 0, a = 0, ms = now}
        self.deltas[key] = s
    end
    -- Keep the timestamp current even at rest: the next drag starts with one frame.
    if not delta and s.a == 0 then s.ms = now return end
    local step = T.anim(math.min(1, math.min(100, now - s.ms) / 80), "anim.bars")
    s.ms = now
    s.a = s.a + ((delta and 1 or 0) - s.a) * step
    if delta then
        if s.a < 0.05 then s.v = delta end          -- (just come: no slide from the last drag's figure)
        s.v = s.v + (delta - s.v) * step
    end
    if s.a < 0.02 then
        if not delta then s.a = 0 end
        return
    end
    local shown = s.v
    if delta and math.abs(delta - shown) < 0.05 then shown = delta end
    local c = shown > 0 and T.color.bad or T.color.ok
    local text = (shown > 0 and "+" or "-") .. KnoxInventoryPanel.round1(math.abs(shown))
    T.textRight(self, text, bx - T.pad, wy, c, T.fontText, s.a)
    local cur = math.floor(barW * frac)
    local seg = math.max(2, math.floor(barW * math.min(1, math.abs(shown) / math.max(0.1, wMax)) + 0.5))
    if shown > 0 then
        seg = math.min(seg, barW - cur)
        if seg > 0 then
            self:drawRect(bx + cur, by, seg, 3, s.a, c.r, c.g, c.b)
        else
            self:drawRect(bx + barW - 2, by - 1, 2, 5, s.a, c.r, c.g, c.b)
        end
    else
        seg = math.min(seg, cur)
        self:drawRect(bx + cur - seg, by, seg, 3, s.a, c.r, c.g, c.b)
    end
end

function KnoxScreen:dragWeightDelta(player)
    if not KnoxDrag.isActive() then return nil end
    local extras = KnoxDrag.extras
    local target = self:ownContainerUnderMouse()
    if not target and not self:lootUnderMouse() then return nil end
    local inv, sum = player:getInventory(), 0
    for i = 0, #extras do
        local e = i == 0 and KnoxDrag.entity or extras[i].entity
        for _, it in ipairs(e.items) do
            local c = it:getContainer()
            local own = c and (c == inv or c:isInCharacterInventory(player))
            if target and not own then
                sum = sum + carriedWeight(it, target, player)
            elseif not target and own then
                sum = sum - carriedWeight(it, c, player)
            end
        end
    end
    return sum
end
-- Time ------------------------------------------------------------------------------
-- The clock (as the game shows it: only with a watch or a clock on the
-- character, the date only with a digital one) and the game's speed - pause,
-- play, fast, faster - so time can be let run while the screen is open.
-- Single player only: on a server the speed is not the player's to set.

local SPEEDS = {0, 1, 2, 3}

local function speedControls()
    return UIManager.getSpeedControls and UIManager.getSpeedControls() or nil
end

local function clockText(screen)
    local clock = UIManager.getClock and UIManager.getClock() or nil
    if clock and not clock:isVisible() then return "--:--", nil end
    local gt = getGameTime()
    local h, m = gt:getHour(), gt:getMinutes()
    local core = getCore()
    local full = core:getOptionClock24Hour()
    local d, mo, format
    if not clock or clock:isDateVisible() then
        d, mo, format = gt:getDay() + 1, gt:getMonth() + 1, core:getOptionClockFormat()
    end
    -- Read all live options every frame. Reformat only the fields that changed.
    local st = screen.clockState or {}
    if st.h == h and st.m == m and st.full == full and st.d == d and st.mo == mo and st.format == format then
        return st.text, st.date
    end
    local text
    if full then
        text = string.format("%02d:%02d", h, m)
    else
        local h12 = h % 12
        if h12 == 0 then h12 = 12 end
        text = string.format("%d:%02d %s", h12, m, h < 12 and "AM" or "PM")
    end
    local date
    if d then
        if format == 1 then date = string.format("%02d/%02d", mo, d)
        else date = string.format("%02d/%02d", d, mo) end
    end
    st.h, st.m, st.full, st.d, st.mo, st.format = h, m, full, d, mo, format
    st.text, st.date = text, date
    screen.clockState = st
    return text, date
end

--- Pause bars and play triangles of plain rectangles in rect r.
-- (no function made for them each call: four a frame - the author's FPS task 2026-10-28)
local function drawSpeedIcon(ui, r, speed, c)
    local h = math.floor(r[4] * 0.35 + 0.5)
    local y0 = r[2] + math.floor((r[4] - h) / 2 + 0.5)
    if speed == 0 then
        local bw = math.max(2, math.floor(h / 3.5))
        local x = r[1] + math.floor((r[3] - bw * 3) / 2 + 0.5)
        ui:drawRect(x, y0, bw, h, 1, c.r, c.g, c.b)
        ui:drawRect(x + bw * 2, y0, bw, h, 1, c.r, c.g, c.b)
        return
    end
    -- Center the visible triangles and the gaps between them (author, 2026-12-12).
    local tw = math.ceil(h / 2)
    local w = tw * speed + speed - 1
    local x = r[1] + math.floor((r[3] - w) / 2 + 0.5)
    for _ = 1, speed do
        for i = 0, tw - 1 do ui:drawRect(x + i, y0 + i, 1, h - i * 2, 1, c.r, c.g, c.b) end
        x = x + tw + 1
    end
end

-- (the speed buttons' places and options filled in, not made anew each frame)
local speedOpts = {framePx = INVENTORY_PANEL_FRAME}
local SPEED_LIT = {r = 0.08, g = 0.08, b = 0.08}

--- Lay the clock and the four speed buttons out in the top bar between x0 and x1; draw them.
function KnoxScreen:drawTime(x0, x1, mOver, mx, my)
    self.speedRects = nil
    local sc = speedControls()
    local s = math.floor(T.cell * 0.62 + 0.5)
    local gap = 4
    local text, date = clockText(self)
    local tf, df = T.fontTab, T.fontTile
    local textW = T.measure(tf, text)
    local dateW = date and (T.measure(df, date) + T.pad) or 0
    local buttons = (sc and not isClient()) and #SPEEDS or 0
    local need = textW + dateW + (buttons > 0 and (T.pad * 2 + buttons * s + (buttons - 1) * gap) or 0)
    if x1 - x0 < need then return end
    local x = x1 - need
    local known = text ~= "--:--"
    -- the digits that change roll: the old one goes up and out, the new one
    -- comes up from under it; the rest stand still
    local now = getTimestampMs()
    if self.clockText ~= text then
        self.clockOld, self.clockMs = self.clockText, now
        self.clockText = text
    end
    local roll = self.clockOld and T.anim((now - (self.clockMs or 0)) / 180, "anim.roll") or 1
    -- Buttons are right-aligned, independent of digit widths. Hit-test their
    -- current positions before drawing, even on the first frame after a resize.
    local L = self.lists.time
    local speed = buttons > 0 and math.min(3, sc:getCurrentGameSpeed()) or -1
    local y = math.floor((self.topH - INVENTORY_PANEL_FRAME - s) / 2 + 0.5)
    local hotI = 0
    if buttons > 0 then
        if mOver == nil then mOver, mx, my = self:isMouseOver(), self:getMouseX(), self:getMouseY() end
        if mOver and my >= y and my < y + s then
            local left = x1 - buttons * (s + gap) + gap
            local i = math.floor((mx - left) / (s + gap))
            if i >= 0 and i < buttons and mx < left + i * (s + gap) + s then hotI = i + 1 end
        end
    end
    if roll >= 1 and T.listDraw(self, L, text, date or false, x0, x1, speed, hotI, self.topH, buttons) then
        if buttons > 0 then self.speedRects = self.speedBuf end
        return
    end
    local cy = math.floor((self.topH - T.fontH(tf)) / 2)
    local cc = known and T.color.bright or T.color.dim
    if roll >= 1 or #self.clockOld ~= #text then
        T.text(self, text, x, cy, cc, tf)
    else
        local k = 1 - (1 - roll) * (1 - roll)
        local rise = math.floor(T.fontH(tf) * 0.45)
        for i = 1, #text do
            local ch, was = string.sub(text, i, i), string.sub(self.clockOld, i, i)
            local chx = x + T.measure(tf, string.sub(text, 1, i - 1))
            if ch == was then
                T.text(self, ch, chx, cy, cc, tf)
            else
                T.text(self, was, chx, cy - math.floor(rise * k + 0.5), cc, tf, 1 - k)
                T.text(self, ch, chx, cy + math.floor(rise * (1 - k) + 0.5), cc, tf, k)
            end
        end
    end
    x = x + textW
    if date then
        T.text(self, date, x + T.pad, math.floor((self.topH - T.fontH(df)) / 2) + 1, T.color.dim, df)
        x = x + dateW
    end
    if buttons == 0 then
        T.listEnd(L)
        return
    end
    x = x + T.pad * 2
    self.speedBuf = self.speedBuf or {}
    for i, sp in ipairs(SPEEDS) do
        local r = self.speedBuf[i] or {}
        self.speedBuf[i] = r
        r[1], r[2], r[3], r[4], r[5] = x, y, s, s, sp
        local hot = i == hotI
        local lit = speed == sp
        speedOpts.hover = hot
        T.button(self, r, "", speedOpts)
        if lit then T.rect(self, r[1], r[2], r[3], r[4], T.color.accent) end
        drawSpeedIcon(self, r, sp, lit and SPEED_LIT or (hot and T.color.accent or T.color.text))
        x = x + s + gap
    end
    self.speedRects = self.speedBuf
    T.listEnd(L)
end

function KnoxScreen:onMouseDown(x, y)
    if self.snake then return true end
    local gx, gy, gw, gh = self:snakeRect()
    if overAt(true, x, y, gx, gy, gw, gh) then
        self.snakePressed = true
        return true
    end
    for _, r in ipairs(self.speedRects or {}) do
        if T.inRect(x, y, r) then
            local sc = speedControls()
            if sc and not isClient() then
                -- the game's own buttons, by their names: they set the time multiplier
                -- and the sound with the speed ("Pause" pressed twice would unpause)
                local names = {[1] = "Play", [2] = "Fast Forward x 1", [3] = "Fast Forward x 2"}
                if r[5] == 0 then
                    if sc:getCurrentGameSpeed() ~= 0 then sc:ButtonClicked("Pause") end
                else
                    if sc:getCurrentGameSpeed() == 0 then sc:ButtonClicked("Play") end
                    if r[5] > 1 or sc:getCurrentGameSpeed() ~= 1 then sc:ButtonClicked(names[r[5]]) end
                end
                getSoundManager():playUISound("UIActivateButton")
            end
            return true
        end
    end
    -- the Found button: the window of all that is found
    local field = self.searchBox and self.searchBox:getIsVisible()
    local fr = field and self:foundRect()
    if fr and T.inRect(x, y, fr) then
        KnoxFoundWindow.toggle(self)
        getSoundManager():playUISound("UIActivateButton")
        return true
    end
    -- the search field's cross; the field itself takes its clicks (the game's text box)
    if field and (self.searchBox:getText() or "") ~= "" and T.inRect(x, y, self:searchClearRect()) then
        self:clearSearch()
        getSoundManager():playUISound("UIActivateButton")
        return true
    end
    if field and T.inRect(x, y, self:searchRect()) then
        self.searchBox:focus()
        return true
    end
    -- the coin: Boosty in the browser (the author, 2026-10-25)
    if self.coinRect and T.inRect(x, y, self.coinRect) then
        if KnoxPinned then KnoxPinned.openBoosty() end
        return true
    end
    if y < self.topH then
        for _, tr in ipairs(self:tabRects()) do
            if x >= tr.x and x < tr.x + tr.w then
                self:setTab(tr.id)
                return true
            end
        end
    end
    local dx, dy, dw, dh = self:devRect()
    if dx and x >= dx and x < dx + dw and y >= dy and y < dy + dh then
        KnoxTestBench.toggle(self.playerNum)
        return true
    end
    local sx, sy, sw0, sh0 = self:settingsRect()
    if x >= sx and x < sx + sw0 and y >= sy and y < sy + sh0 then
        self.settingsPressed = true   -- opened on release (see onMouseUp)
        return true
    end
    if self.tab == "Equipment" and x >= self.columns[2].x
            and y >= self.colY and y < self.colY + self.colH then
        self:startSelectionBand()
    else
        KnoxSelect.clear()
    end
    return true
end

function KnoxScreen:onMouseUp(x, y)
    if self.snakePressed then
        self.snakePressed = nil
        if overAt(true, x, y, self:snakeRect()) then KnoxSnake.open(self) end
        return true
    end
    if self.settingsPressed then
        self.settingsPressed = nil
        if KnoxSettings and overAt(true, x, y, self:settingsRect()) then KnoxSettings.open() end
    end
    return true
end

function KnoxScreen:onMouseUpOutside(x, y)
    self.snakePressed = nil
    self.settingsPressed = nil
end

function KnoxScreen:onRightMouseUp(x, y)
    return true
end

function KnoxScreen:onMouseWheel(del)
    return true
end

-- Esc closes the screen (an open context menu or the split dialog first)
-- instead of bringing up the pause menu; with the screen closed Esc is the game's again.
--
-- Keys the screen keeps from the game while it is open (the game sees no
-- press, no release): R turns the dragged tile instead of reloading the
-- weapon in hand, and the reload / sharpen / sit-on-ground keys do nothing.
-- (Ctrl and the mouse are kept from aiming by the Java part: the game counts
-- the screen as its inventory - KnoxInput.java.)
local KEPT_BINDS = {"RELOAD_WEAPON", "SHARPEN_WEAPON", "SIT_ON_GROUND"}

function KnoxScreen:isKeyConsumed(key)
    if self.snake then return true end
    if key == Keyboard.KEY_ESCAPE or KnoxControls.isBoundKey(key) then return true end
    for _, name in ipairs(KEPT_BINDS) do
        local id = KeybindId[name]
        if id and getCore():isKey(id, key) then return true end
    end
    return false
end

function KnoxScreen:onKeyPress(key)
    if self.snake then
        if KnoxControls.isKey("toggle", key) then self.snake:leave(true) else self.snake:press(key) end
        return
    end
    if KnoxSettings and KnoxSettings.instance then return end   -- its keys are the settings window's
    if self:searchFocused() then return end   -- letters typed into the search field
    local act = KnoxControls.keyAction(key)
    -- Knox's own inventory key closes the screen (it is kept from the game while
    -- the screen is open, so the game's key handler doesn't see it)
    if act == "toggle" then
        if getTimestampMs() - (KnoxScreen.openedAt or 0) >= 350 then self:close() end
        return
    end
    if act == "sort" and not KnoxDrag.isActive() then
        -- the grid under the mouse, laid out by the player's rule (as its Sort button)
        for _, v in ipairs(KnoxActions.allViews()) do
            if v:getIsVisible() and v:isMouseOver() and v.layout then
                KnoxActions.sort(v)
                v:markDirty()
                getSoundManager():playUISound("UIActivateButton")
                break
            end
        end
        return
    end
    if act == "rotate" and KnoxDrag.isActive() then KnoxDrag.turn() end
    if act == "lock" and not KnoxDrag.isActive() then
        -- the tile under the mouse, in whichever grid
        for _, v in ipairs(KnoxActions.allViews()) do
            local e = v:getIsVisible() and v:entityUnderMouse()
            if e then
                KnoxActions.toggleLock(e)
                v:markDirty()
                break
            end
        end
    end
end

function KnoxScreen:onKeyRelease(key)
    if self.snake then
        if key == Keyboard.KEY_ESCAPE then self.snake:leave() end
        return
    end
    -- the settings window over the screen: a key being bound there, or Esc closing it, is its own
    if KnoxSettings and KnoxSettings.instance and KnoxSettings.instance:keyReleased(key) then return end
    if key ~= Keyboard.KEY_ESCAPE or KnoxScreen.instance ~= self then return end
    -- the topmost thing goes first: an open context menu, the split dialog, then the screen
    local menu = getPlayerContextMenu(self.playerNum)
    if menu and menu:isAnyVisible() then
        menu:closeAll()
        return
    end
    if KnoxSplitDialog.instance then
        KnoxSplitDialog.instance:close()
        return
    end
    -- the Health tab: a step being played stops, a part on the table goes off it (2026-11-10)
    if self.tab == "Health" and self.health and self.health:getIsVisible() and self.health:escape() then return end
    -- then the search: Esc empties the field (being typed in or not); the next one closes
    if self.searchBox and (self:searchFocused() or (self.searchBox:getText() or "") ~= "") then
        self:clearSearch()
        return
    end
    self:close()
end

--- Every item the character carries, bags within bags (a few levels deep).
local function carried(player)
    local out = {}
    local function walk(inv, depth)
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            table.insert(out, it)
            if depth < 4 and instanceof(it, "InventoryContainer") and it:getInventory() then walk(it:getInventory(), depth + 1) end
        end
    end
    walk(player:getInventory(), 1)
    return out
end

function KnoxScreen:close()
    if self.closed then return end
    self.closed = true
    if self.snake then self.snake:close() end
    -- the car's dashboard and the game's hotbar, hidden while the screen is open,
    -- come back first: anything below failing left them gone for the rest of the
    -- game (Aygrol1, 2026-10-20: "my hotbar and car dash are gone")
    self:restoreHidden()
    if T.releaseAvatars then T.releaseAvatars(self) end
    self:clearSearch()
    for _, q in ipairs(self.quickSlots) do releaseQuick(q) end
    if self.equipment then releaseQuick(self.equipment.backSlot) end
    if T.releaseFrost then T.releaseFrost(self) end
    if KnoxFoundWindow then KnoxFoundWindow.instance = nil end   -- (it goes with the screen)
    -- (no character any more - gone with the game: nothing to remember, the rest still closes)
    local player = self:player()
    local same = player and not player:isDead() and (not self.openedBy or self.openedBy == player)
    if same then
        local known = {}
        for _, it in ipairs(carried(player)) do known[it:getID()] = true end
        KnoxScreen.known = known
    else
        KnoxScreen.known, KnoxGridView.fresh = nil, {}
    end
    self.openedBy = nil
    -- an item still held with the mouse goes on being dragged as the game's own
    -- drag, so it can be dropped into another window (a TV's cassette slot...)
    if same and KnoxDrag.isActive() and isMouseButtonDown(0) then KnoxDrag.handOff() end
    KnoxDrag.cancel()
    KnoxSelect.clear()
    if KnoxActions and KnoxActions.releaseViews then KnoxActions.releaseViews() end
    KnoxTooltip.reset()
    if KnoxSplitDialog.instance then KnoxSplitDialog.instance:close() end
    KnoxContainerWindow.closeAll()
    if KnoxSearch and KnoxSearch.leave then KnoxSearch.leave() end
    if KnoxLootPanel and KnoxLootPanel.forgetAddresses then KnoxLootPanel.forgetAddresses() end
    if KnoxGridView.releasePartIcons then KnoxGridView.releasePartIcons() end
    if KnoxDevPanel.instance then KnoxDevPanel.instance:close() end
    KnoxInspectWindow.closeAll()
    KnoxSlotPicker.reset()
    if KnoxSettings and KnoxSettings.instance then KnoxSettings.instance:close() end
    -- a right-click menu opened in the screen goes with it (it stayed over the
    -- world, and with Viewpoint the mouse went back to the view under it)
    local menu = getPlayerContextMenu(self.playerNum)
    if menu and menu:isAnyVisible() then menu:hideAndChildren() end
    if KnoxContextMenu then KnoxContextMenu.target = nil end
    self:setVisible(false)
    self:removeFromUIManager()
    if self.dragLayer then self.dragLayer:removeFromUIManager() end
    KnoxScreen.instance = nil
    KnoxGrid.liveGrids = {}
    T.releaseLists()
    KnoxScreen.closedAt = getTimestampMs()
    if knoxSetScreenOpen then knoxSetScreenOpen(false) end
    if same and self.bagCloseSound and KnoxUISound and KnoxUISound.closeInventory then
        pcall(KnoxUISound.closeInventory, player, self)
    end
end

--- Open the screen (if closed) on a given surroundings container.
function KnoxScreen.openWith(playerNum, container)
    playerNum = playerNum or 0
    if KnoxScreen.instance and KnoxScreen.instance.playerNum ~= playerNum then return end
    if not KnoxScreen.instance then KnoxScreen.toggle(playerNum) end
    local s = KnoxScreen.instance
    if s and s.loot and container then
        s:setTab("Equipment")
        s.loot:focus(container)
    end
end

function KnoxScreen.toggle(playerNum)
    playerNum = playerNum or 0
    if KnoxScreen.instance then
        if KnoxScreen.instance.playerNum == playerNum then KnoxScreen.instance:close() end
        return
    end
    -- Direct callers follow KnoxMain too. Keep vanilla inventory without the
    -- Java part and never focus or close player one's screen for another player.
    if playerNum ~= 0 or not T.on("inventory") or not knoxSetScreenOpen
            or (Knox and Knox.forPlayer and not Knox.forPlayer(playerNum)) then return end
    local player = getSpecificPlayer(playerNum)
    if not player or player:isDead() then return end
    T.refresh()
    local s = KnoxScreen:new(playerNum)
    KnoxScreen.building = s   -- (taken down again if building it fails: Knox.open)
    s:initialise()
    s:instantiate()
    s:setWantKeyEvents(true)   -- Esc, R (see isKeyConsumed)
    s:addToUIManager()
    knoxSetScreenOpen(true)   -- the game counts it as its inventory: Ctrl and clicks don't aim
    s.dragLayer = KnoxDragLayer:new()
    s.dragLayer:initialise()
    s.dragLayer:addToUIManager()
    -- the game's (or another mod's) hotbar, when Knox doesn't draw it: out of the
    -- way while the screen is open (it has its own quick slots), back when it closes
    if not T.on("hotbar") then
        local hb = getPlayerHotbar(playerNum)
        if hb and hb:getIsVisible() then
            hb:setVisible(false)
            s.hidHotbar = hb
        end
    end
    KnoxScreen.instance = s
    KnoxScreen.building = nil
    KnoxScreen.openedAt = getTimestampMs()
    -- (closed with a thing held and opened again before letting go: it is the
    -- screen's drag again - KnoxDrag.takeBack)
    KnoxDrag.takeBack()
    if not KnoxDrag.isActive() and T.on("hotbar") then
        local hb = getPlayerHotbar(playerNum)
        if hb and hb.knoxPassDragToInventory then hb:knoxPassDragToInventory() end
    end
    -- Things that arrived since the last close light up briefly on opening.
    local known = rawget(KnoxScreen, "known")
    if known then
        local fresh = {}
        local still = {}
        for _, it in ipairs(carried(player)) do
            if not known[it:getID()] then table.insert(fresh, it) end
            if KnoxGridView.fresh[it] then still[it] = true end
        end
        -- (a mark of a thing no longer carried - eaten, dropped - goes: the table
        -- held on to every such thing for the rest of the game)
        KnoxGridView.fresh = still
        if #fresh > 0 and #fresh <= 60 then
            KnoxGridView.flashItems(fresh)
            for _, it in ipairs(fresh) do KnoxGridView.fresh[it] = true end
        end
    end
end
