-- Floating window with the grid of a bag opened from a grid (double click on
-- its tile), like the first-aid kit window in the mockup. A child of the Knox
-- screen, so it moves and closes with it. Closes itself when the bag is no
-- longer within reach (walked away, dropped, put on).

require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxGridView"
require "Knox/KnoxInventoryPanel"
require "Knox/KnoxActions"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxThread"
require "Knox/KnoxLootPanel"

KnoxContainerWindow = ISPanel:derive("KnoxContainerWindow")
KnoxContainerWindow.list = {}

local T = KnoxTheme

-- The window clicked last (title, grid, or just opened) is the active one:
-- sand frame, bright while being dragged, fading to a softer sand after.
KnoxContainerWindow.active = nil
local FADE_MS = 500
local ACTIVE_DIM = 0.5
local FRAME_PX = KnoxThread.FRAME
local sortIconRect = {0, 0, 0, 0}
local METER_CUBES = 5
local infoRect = {0, FRAME_PX, 0, 0}
local infoLabel = {align = "right"}

function KnoxContainerWindow:activate()
    KnoxContainerWindow.active = self
    self.raise = true   -- comes to the front (next frame)
end

--- Strength 0..1 of the sand frame: 1 while dragged, fading to ACTIVE_DIM
--- after; 0 when another window is active.
function KnoxContainerWindow:highlight()
    if KnoxContainerWindow.active ~= self then return 0 end
    if self.knoxMove then
        self.wasDragged = true
        self.dragEndMs = nil
        return 1
    end
    if self.wasDragged then
        self.wasDragged = false
        self.dragEndMs = getTimestampMs()
    end
    if not self.dragEndMs then return ACTIVE_DIM end
    local f = (getTimestampMs() - self.dragEndMs) / FADE_MS
    if f >= 1 then
        self.dragEndMs = nil
        return ACTIVE_DIM
    end
    return 1 - (1 - ACTIVE_DIM) * f
end

function KnoxContainerWindow.isOpen(item)
    for _, w in ipairs(KnoxContainerWindow.list) do
        if w.item == item then return w end
    end
    return nil
end

function KnoxContainerWindow:new(host, item, playerNum, preview)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.host = host
    o.item = item
    o.playerNum = playerNum
    o.previewOnly = preview
    o.background = false
    o.moveWithMouse = false   -- moved by its header, see KnoxWindowDrag
    return o
end

function KnoxContainerWindow:player()
    if self.previewOnly then return nil end
    return getSpecificPlayer(self.playerNum)
end

function KnoxContainerWindow:createChildren()
    self.headerH = T.sectionH + 4
    self.view = KnoxGridView:new(T.pad, self.headerH + T.pad, self.item:getInventory(), self.playerNum, self.previewOnly)
    self.view:initialise()
    self:addChild(self.view)
    self:fitToView()
end

function KnoxContainerWindow:capacityMeters(ui, player, right)
    local L = self.view.layout
    self.meterSt = self.meterSt or {}
    return KnoxInventoryPanel.capacityMeters(ui, self.meterSt, L, player, right, FRAME_PX,
        METER_CUBES, self.headerH - FRAME_PX, L.free and 0 or KnoxGrid.cellsOf(L), not self.previewOnly and self.view)
end

function KnoxContainerWindow:fitToView(infoW)
    -- Reserve some space for a scrolling name even when the grid is narrow.
    infoW = infoW or -self:capacityMeters(nil, self:player(), 0)
    self.headerInfoW = math.max(infoW, self.headerInfoW or 0)
    local titleW = T.measure(T.fontCaps, T.upper(self.item:getDisplayName()))
    local _, _, buttonW = self:closeRect()
    local controlsW = self.headerH + buttonW + 4 + self.headerInfoW + 24
    self.headerSortSpace = true
    local nameW = math.min(titleW, math.max(T.cell * 2, T.cell * 5 - controlsW))
    self:setWidth(math.max(self.view:getWidth() + T.pad * 2, controlsW + nameW))
    self:setHeight(self.headerH + self.view:getHeight() + T.pad * 2)
    -- a window wider than its grid (a long name): the grid in the middle, not
    -- against the left edge with empty room on the right
    self.view:setX(self:centredX())
end

function KnoxContainerWindow:centredX()
    return math.floor((self:getWidth() - self.view:getWidth()) / 2)
end

function KnoxContainerWindow:markAllDirty()
    for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
end

function KnoxContainerWindow:closeRect()
    return KnoxThread.closeRect(self:getWidth(), self.headerH)
end

function KnoxContainerWindow:sortRect()
    local x, y, w, h = self:closeRect()
    return x - w - 4, y, w, h
end

--- Called by the screen before it draws its children (changing the children
--- list while they are being drawn is not safe): closes windows whose bag
--- went out of reach or was put on (then it is a section of the inventory
--- column), brings a clicked window to the front.
function KnoxContainerWindow.updateAll()
    local copy = {}
    for _, w in ipairs(KnoxContainerWindow.list) do table.insert(copy, w) end
    for _, w in ipairs(copy) do
        local player = w:player()
        local inv = w.item:getInventory()
        local reachable = inv and player and KnoxActions.isReachable(inv, player)
        if not reachable and player and w.nestedRoot then
            reachable = KnoxNestedTransfer.refreshWindow(w, player)
        end
        if not reachable or KnoxGrid.isEquippedNow(w.item, player) then
            w:close()
        elseif w.raise then
            w.raise = false
            w.host:removeChild(w)
            w.host:addChild(w)
        end
    end
end

--- Thread from the bag's tile to this window (see KnoxThread); the active
--- window's is bright.
function KnoxContainerWindow:drawThread()
    local sx, sy, sw, sh = KnoxThread.sourceRect(self.item, self.view)
    KnoxThread.draw(self, sx, sy, sw, sh, self.headerH, KnoxContainerWindow.active == self)
end

function KnoxContainerWindow:prerender()
    local player = self:player()
    local inv = self.item:getInventory()
    if not inv or (not player and not self.previewOnly) then return end

    local L = self.view.layout
    local info = #L.overflow > 0 and getText("IGUI_Knox_Overflow", #L.overflow) or nil
    -- Being searched: show how many items have been found so far.
    if KnoxSearch and KnoxSearch.busy(inv) then info = getText("IGUI_Knox_Searching", KnoxSearch.found(), inv:getItems():size()) end
    local infoW = -self:capacityMeters(nil, player, 0)
    if info then infoW = infoW + 10 + T.measure(T.fontText, info) end
    if not self.headerSortSpace or infoW > (self.headerInfoW or 0) or self.view:getX() ~= self:centredX()
        or self.view:getHeight() + self.headerH + T.pad * 2 ~= self:getHeight()
        or self.view:getWidth() + T.pad * 2 > self:getWidth() then
        self:fitToView(infoW)
    end

    if not self.previewOnly then
        -- just opened: it unfolds out of the bag's tile
        if KnoxThread.unfold(self, KnoxThread.sourceRect(self.item, self.view)) then return end
        self:drawThread()
    end
    local w, h = self:getWidth(), self:getHeight()
    local hl = self.previewOnly and ACTIVE_DIM or self:highlight()
    KnoxThread.drawWindow(self, w, h, self.headerH, hl)
    local lit = not self.previewOnly and KnoxActions.quickLit and KnoxActions.quickLit()
    if lit and lit[inv] then T.tileFrame(self, 0, 0, w, h, T.color.ok, 1, FRAME_PX) end

    local cx, cy, cw, ch = self:closeRect()
    local sx, sy, sw, sh = self:sortRect()
    -- Centre both labels in the visible header, below the top frame.
    local headerInkH = self.headerH - FRAME_PX
    local infoLeft = self:capacityMeters(self, player, sx - 8)
    if info then
        infoRect[1], infoRect[4] = infoLeft - 10, headerInkH
        infoLabel.font = T.fontText
        infoLeft = infoRect[1] - T.label(self, info, infoRect, #L.overflow > 0 and T.color.bad or T.color.dim, infoLabel)
    end
    -- (a long name slides to its end and back - no "...": the author, 2026-10-18)
    local title = T.upper(self.item:getDisplayName())
    local _, titleY = T.inkOrigin(title, 8, FRAME_PX, 0, headerInkH, T.fontCaps)
    self.titleSt = self.titleSt or {}
    T.marquee(self, self.titleSt, title, 8, titleY, infoLeft - 16, T.color.text, T.fontCaps)

    local closeHover = self:isMouseOver() and T.inRect(self:getMouseX(), self:getMouseY(), {cx, cy, cw, ch})
    T.closeButton(self, cx, cy, cw, closeHover, FRAME_PX)
    local mx, my = self:getMouseX(), self:getMouseY()
    local sortHover = not self.previewOnly and self:isMouseOver() and mx >= sx and mx < sx + sw and my >= sy and my < sy + sh
    sortIconRect[1], sortIconRect[2], sortIconRect[3], sortIconRect[4] = sx, sy, sw, sh
    T.tileFrame(self, sx, sy, sw, sh, sortHover and T.color.accent or T.color.tileEdge, 1, FRAME_PX)
    KnoxLootPanel.drawIcon(self, sortIconRect, "sort", sortHover and T.color.accent or T.color.text, 1, true)
    if sortHover then KnoxLootPanel.drawHeaderHint(self, getText("IGUI_Knox_SortFull"), 0, sx, sy, sw) end
end

-- Settings preview, 2026-11-23: render the bag and its grid with no input,
-- live mouse polling, or tooltip requests. Items belong to this detached bag.
local function previewNoInput() return false end
local function previewDraw(element, draw, owner)
    local clip = owner.previewClip
    if not clip then return end
    local ox, oy = element:getAbsoluteX() - owner.host:getAbsoluteX(), element:getAbsoluteY() - owner.host:getAbsoluteY()
    element:setStencilRect(clip[1] - ox, clip[2] - oy, clip[3], clip[4])
    draw(element)
    element:clearStencilRect()
end

function KnoxContainerWindow.newPreview(host, item)
    if not item then return end
    local win = KnoxContainerWindow:new(host, item, 0, true)
    win:initialise()
    win:instantiate()
    local view = win.view
    view.prerender, view.isMouseOver, view.updateTooltip = previewNoInput, previewNoInput, previewNoInput
    view.onMouseDown, view.onMouseUp, view.onRightMouseUp = previewNoInput, previewNoInput, previewNoInput
    view.onMouseMove, view.onMouseUpOutside, view.onMouseMoveOutside = previewNoInput, previewNoInput, previewNoInput
    view.onMouseWheel = previewNoInput
    view:setWantMouseEvents(false)
    view.render = function(v) previewDraw(v, KnoxGridView.render, win) end
    win.prerender = function(o) previewDraw(o, KnoxContainerWindow.prerender, o) end
    host:addChild(win)
    return win
end

function KnoxContainerWindow:onMouseDown(x, y)
    if self.foldMs then return true end   -- folding away: no longer there to click
    local cx, cy, cw, ch = self:closeRect()
    if x >= cx and x < cx + cw and y >= cy and y < cy + ch then
        self:close()
        return true
    end
    self:activate()
    local sx, sy, sw, sh = self:sortRect()
    if x >= sx and x < sx + sw and y >= sy and y < sy + sh then
        if not KnoxDrag.isActive() then KnoxOrder.sort(self.view) end
        return true
    end
    if y < self.headerH then
        KnoxWindowDrag.begin(self, x, y, self.headerH)
    elseif self.host.startSelectionBand then
        self.host:startSelectionBand()
    end
    return true
end

KnoxWindowDrag.install(KnoxContainerWindow)

--- Right click on the header: Sort, its rule, the layout (KnoxOrder).
function KnoxContainerWindow:onRightMouseUp(x, y)
    if KnoxDrag.isActive() or not self.view or y >= self.headerH then return true end
    local menu = ISContextMenu.get(self.view.playerNum, self:getAbsoluteX() + x, self:getAbsoluteY() + y)
    KnoxOrder.addMenu(menu, self.view)
    return true
end

function KnoxContainerWindow:onMouseWheel(del)
    return true
end

function KnoxContainerWindow:close()
    for i, w in ipairs(KnoxContainerWindow.list) do
        if w == self then table.remove(KnoxContainerWindow.list, i) break end
    end
    if KnoxContainerWindow.active == self then
        -- the most recently opened of the remaining windows takes over
        local list = KnoxContainerWindow.list
        KnoxContainerWindow.active = list[#list]
    end
    if KnoxUISound then KnoxUISound.bag(self.item, false) end
    -- (it folds back into the bag's tile, then goes)
    T.fold(self, function(w)
        w:setVisible(false)
        KnoxGrid.releaseView(w.view)
        w.host:removeChild(w)
    end)
end

--- Open the window of a bag, or close it when it is already open.
function KnoxContainerWindow.toggle(item, playerNum)
    local open = KnoxContainerWindow.isOpen(item)
    if open then
        open:close()
        return
    end
    local host = KnoxScreen and KnoxScreen.instance
    if not host or not item:getInventory() then return end
    local w = KnoxContainerWindow:new(host, item, playerNum)
    if isClient and isClient() and KnoxNestedTransfer and KnoxNestedTransfer.trackWindow then
        KnoxNestedTransfer.trackWindow(w)
    end
    w:initialise()
    w:instantiate()
    -- next to the cursor, kept on screen
    local sw, sh = host:getWidth(), host:getHeight()
    local x = math.min(sw - w:getWidth() - 8, getMouseX() - host:getAbsoluteX() + T.cell)
    local y = math.min(sh - w:getHeight() - 8, getMouseY() - host:getAbsoluteY() - math.floor(T.cell / 2))
    w:setX(math.max(8, x))
    w:setY(math.max(8, y))
    host:addChild(w)
    w.openedMs = getTimestampMs()
    if KnoxUISound then KnoxUISound.bag(item, true) end
    table.insert(KnoxContainerWindow.list, w)
    KnoxContainerWindow.active = w   -- a new window is the active one (already on top)
end

function KnoxContainerWindow.closeAll()
    local copy = {}
    for _, w in ipairs(KnoxContainerWindow.list) do table.insert(copy, w) end
    for _, w in ipairs(copy) do w:close() end
end
