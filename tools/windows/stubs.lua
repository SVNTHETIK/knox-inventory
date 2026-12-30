-- Extend tools/settings/stubs with the part of B42's UIElement used here.
ISBaseTimedAction, ISInventoryTransferAction = ISPanel, {}
function ISPanel:list() error("inherited list must not be used by a bag window") end
function ISPanel:addChild(o)
    if o.parent and o.parent ~= self then o.parent:removeChild(o) end
    self.children = self.children or {}
    self.children[o], o.parent = o, self
end
function ISPanel:removeChild(o) self.children[o], o.parent = nil, nil end
function ISPanel:setScrollChildren(b) self.scrollChildren = b end
function ISPanel:setScrollHeight(h) self.scrollHeight = h end
function ISPanel:setYScroll(y) self.scroll = y end
function ISPanel:getYScroll() return self.scroll or 0 end
function ISPanel:getAbsoluteX() return self.x + (self.parent and self.parent:getAbsoluteX() or 0) end
function ISPanel:getAbsoluteY()
    local p = self.parent
    return self.y + (p and p:getAbsoluteY() or 0) + (p and p.scrollChildren and p:getYScroll() or 0)
end
function ISPanel:getMouseX() return getMouseX() - self:getAbsoluteX() end
function ISPanel:getMouseY() return getMouseY() - self:getAbsoluteY() - self:getYScroll() end
function ISPanel:isMouseOver()
    local x, y = getMouseX() - self:getAbsoluteX(), getMouseY() - self:getAbsoluteY()
    return self:getIsVisible() and x >= 0 and x < self.w and y >= 0 and y < self.h
        and (not self.parent or self.parent:isMouseOver())
end
function getMouseX() return MOUSE.x or 10 end
function getMouseY() return MOUSE.y or 90 end
function isGamePaused() return false end
function instanceof(o, kind) return o and o.kind == kind end

local function none() end
local function yes() return true end
local function zero() return 0 end
local function cap() return 40 end
local T = KnoxTheme
T.cell, T.pad, T.sectionH = 48, 12, 24
T.tileFrame, T.rect, T.marquee, T.label, T.closeButton = none, none, none, zero, none
T.anim = function(t) return t end
ISPanel.drawRect = none
KnoxSelect = {items = {}}
KnoxControls = {mods = function() return "" end}
KnoxGrid = {liveGrids = {}, pending = {}, rebindNested = none, frame = 1}
function KnoxGrid.cellsOf(L) return #L.placed end
function KnoxGrid.isEquippedNow(it) return it.equipped end
function KnoxGrid.releaseView(v)
    if KnoxGrid.liveGrids[v.container] == v then KnoxGrid.liveGrids[v.container] = nil end
end
function KnoxGrid.dims(e) return e.w, e.h end
KnoxLootPanel = {drawIcon = none, drawHeaderHint = none, canMark = yes,
    isSeen = function(c) return c.seen end, markSeen = function(c) c.seen = true end}
KnoxSearchSound = {stop = none, rummage = none, found = none}
KnoxUISound = {bag = none, pick = none}

local C, It = {}, {}
C.__index, It.__index = C, It
local function container(bag, parent)
    return setmetatable({bag = bag, parent = parent, list = {}, rows = 2}, C)
end
function C:getParent() return self.parent end
function C:getContainingItem() return self.bag end
function C:getType() return "bag" end
function C:getItemWithID(id) return self.list[id] end
function C:contains(item) return self.list[item.id] == item end
function C:getItems() return self end
function C:size() return #self end
function C:get(i) return self[i + 1] end
C.getCapacityWeight, C.getCapacity, C.getEffectiveCapacity = zero, cap, cap
C.getVehiclePart, C.isRemoveItemAllowed = none, yes
function It:getContainer() return self.c end
function It:getInventory() return self.inv end
function It:getID() return self.id end
function It:getDisplayName() return self.name end
function It:getFullType() return self.kind end
function It:getWorldItem() return nil end
function It:getModData() return self.md end
function It:hasModData() return self.md.knoxK ~= nil end

W = {pockets = container(), shelf = container(nil, {getSquare = yes, getObjectIndex = zero, getContainerIndex = zero})}
function W.add(c, id, bag)
    local it = setmetatable({kind = bag and "InventoryContainer" or "Item",
        name = "Test bag", c = c, id = id, md = {}}, It)
    if bag then it.inv = container(it) end
    c.list[id], c[#c + 1] = it, it
    return it
end
function PLAYER:getInventory() return W.pockets end
function PLAYER:getModData() return self.md end
PLAYER.md = {}
function W.setup()
    local s = ISPanel:new(21, 33, 1280, 720)
    s.inventory, s.loot = {sections = {}}, {containers = {{container = W.shelf}}}
    s.player, s.startSelectionBand = getPlayer, function(self) self.band = true end
    KnoxScreen = {instance = s}
    function KnoxGridView:rebuild()
        local c = self.container
        local L = {container = c, cols = 6, rows = c.rows, placed = {}, overflow = {}}
        self.layout, self.shown = L, {}
        for i = 1, #c do
            local it = c[i]
            local e = {item = it, items = {it}, x = (i - 1) % 6, y = math.floor((i - 1) / 6), w = 1, h = 1}
            L.placed[i], self.shown[it] = e, e
        end
        function L:cellAt(x, y) return self.placed[y * 6 + x + 1] end
        self:setWidth(6 * T.cell + 1)
        self:setHeight(c.rows * T.cell + 1)
        if not self.previewOnly then KnoxGrid.liveGrids[c] = self end
    end
    function KnoxGridView:partUnderMouse() end
    return s
end
