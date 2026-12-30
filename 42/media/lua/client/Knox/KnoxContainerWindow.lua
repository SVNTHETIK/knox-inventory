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

KnoxContainerWindow = KnoxContainerWindow or ISPanel:derive("KnoxContainerWindow")
-- On a DEV reload keep our windows, never an inherited ISPanel member.
if type(rawget(KnoxContainerWindow, "list")) ~= "table" then KnoxContainerWindow.list = {} end

local T = KnoxTheme

-- The window clicked last (title, grid, or just opened) is the active one:
-- sand frame, bright while being dragged, fading to a softer sand after.
-- Author, 2026-12-30. Every quiet tile asks this question. Index the live
-- items only and follow their replacements (a nested bag in MP).
local byItem, focus = {}, 0
for _, w in ipairs(KnoxContainerWindow.list) do
    byItem[w.item] = w
    focus = math.max(focus, w.focus or 0)
end
local FADE_MS = 500
local ACTIVE_DIM = 0.5
local FRAME_PX = KnoxThread.FRAME
local sortIconRect = {0, 0, 0, 0}
local METER_CUBES = 5
local infoRect = {0, FRAME_PX, 0, 0}
local infoLabel = {align = "right"}

function KnoxContainerWindow:activate()
    if self.foldMs or self.previewOnly then return end
    focus = focus + 1
    self.focus = focus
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
    return byItem[item]
end

function KnoxContainerWindow:new(host, item, playerNum, preview)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.host = host
    o.item = item
    o.playerNum = playerNum
    o.previewOnly = preview
    if not preview then o.actor = getSpecificPlayer(playerNum) end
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

-- Only an oversized bag needs a viewport. Like the surroundings column,
-- scroll the parent so B42 clips mouse input and computes the same absolute
-- tile coordinates for drags, selection, the thread and Java draw lists.
local Area = ISPanel:derive("KnoxContainerScroll")

function Area:activate() self.knoxWindow:activate() end
function Area:markAllDirty() self.knoxWindow:markAllDirty() end
function Area:onMouseWheel(del) return self.knoxWindow:onMouseWheel(del) end

function Area:prerender()
    local edge = T.pad - FRAME_PX
    local y = self:getYScroll()
    local top = y == 0 and edge or 0
    local bottom = y == -self.limit and edge or 0
    self:setStencilRect(-edge, -top, self:getWidth() + edge * 2, self:getHeight() + top + bottom)
end

function Area:render()
    self:clearStencilRect()
end

local function scrollTo(area, y)
    y = math.max(-area.limit, math.min(0, y))
    if y == area:getYScroll() then return end
    area:setYScroll(y)
    -- The pointer need not move when scrolling a box selection.
    if KnoxSelect and KnoxSelect.band then KnoxSelect.band.windowCount = nil end
end

local function fitGrid(win)
    local v, area = win.view, win.area
    local vw, vh = v:getWidth(), v:getHeight()
    local x, y = win:centredX(), win.headerH + T.pad
    local h = vh
    if not win.previewOnly then
        win.hostW, win.hostH = win.host:getWidth(), win.host:getHeight()
        h = math.min(vh, math.max(T.cell, win.hostH - 16 - y - T.pad))
    end
    win.viewW, win.viewH = vw, vh
    win:setHeight(y + h + T.pad)
    if h < vh then
        if not area then
            area = ISPanel.new(Area, x, y, vw, h)
            win.area, area.knoxWindow, area.background = area, win, false
            area:initialise()
            win:addChild(area)
            area:setScrollChildren(true)
            area:addChild(v)
            v:setX(0)
            v:setY(0)
        else
            area:setX(x)
            area:setWidth(vw)
            area:setHeight(h)
        end
        area.limit = vh - h
        area:setScrollHeight(vh)
        scrollTo(area, area:getYScroll())
    else
        if area then
            scrollTo(area, 0)
            win:addChild(v)
            win:removeChild(area)
            win.area = nil
        end
        v:setX(x)
        v:setY(y)
    end
end

function KnoxContainerWindow:fitToView(infoW)
    local oldW, oldH, hostW, hostH = self:getWidth(), self:getHeight(), self.hostW, self.hostH
    -- Reserve some space for a scrolling name even when the grid is narrow.
    infoW = infoW or -self:capacityMeters(nil, self:player(), 0)
    self.headerInfoW = math.max(infoW, self.headerInfoW or 0)
    local titleW = T.measure(T.fontCaps, T.upper(self.item:getDisplayName()))
    local _, _, buttonW = self:closeRect()
    local controlsW = self.headerH + buttonW + 4 + self.headerInfoW + 24
    local nameW = math.min(titleW, math.max(T.cell * 2, T.cell * 5 - controlsW))
    self:setWidth(math.max(self.view:getWidth() + T.pad * 2, controlsW + nameW))
    fitGrid(self)
    if self.openedMs and not self.previewOnly then
        if oldW ~= self:getWidth() or hostW ~= self.hostW then self.fitX = true end
        if oldH ~= self:getHeight() or hostH ~= self.hostH then self.fitY = true end
    end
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

-- A bag can move to another accessible root with the window open. Keep
-- tracking its new path in MP, including a move of an enclosing bag. Old
-- inventories can still point back at their owners after a replacement.
local function connected(w, player)
    if not player or (w.actor and (player ~= w.actor or player:isDead())) then return false end
    local bag, links = w.item, w.links
    local inv = bag:getInventory()
    if not inv or (w.view and inv ~= w.view.container) then return false end
    if not links then return KnoxActions.isReachable(inv, player) end
    local changed
    for i = 1, 31 do
        local c = bag:getContainer()
        if not c or (not c:contains(bag) and not bag:getWorldItem()) then return false end
        if links[i] ~= c then links[i], changed = c, true end
        local outer = c:getContainingItem()
        if not outer then
            if not KnoxActions.isReachable(c, player) then return false end
            if changed or links[i + 1] then
                for j = #links, i + 1, -1 do links[j] = nil end
                w.nestedRoot, w.nestedPath, w.bodyBag, w.bodyInventory = nil, nil, nil, nil
                KnoxNestedTransfer.trackWindow(w)
            end
            return true
        end
        if outer:getInventory() ~= c then return false end
        bag = outer
    end
    return false
end

local function stillHere(w, player)
    if connected(w, player) and not (w.bodyBag and w.bodyBag:getInventory() ~= w.bodyInventory) then return true end
    if not player or not w.nestedRoot or (w.actor and (player ~= w.actor or player:isDead())) then return false end
    local old = w.item
    if not KnoxNestedTransfer.refreshWindow(w, player) then return false end
    -- The transfer code rebinds a drag in progress. A press that has not
    -- yet become a drag still points into the detached grid.
    w.view.press, w.view.pressPart = nil, nil
    local indexed = byItem[old] == w
    if indexed then byItem[old] = nil end
    if old:getFullType() ~= w.item:getFullType() or (byItem[w.item] and byItem[w.item] ~= w) then return false end
    if w.links and not connected(w, player) then return false end
    if indexed then byItem[w.item] = w end
    return true
end

--- Called by the screen before it draws its children (changing the children
--- list while they are being drawn is not safe): closes windows whose bag
--- went out of reach or was put on (then it is a section of the inventory
--- column), brings a clicked window to the front.
function KnoxContainerWindow.updateAll()
    local list = KnoxContainerWindow.list
    if not list[1] then return end
    local drag = KnoxDrag
    for i = #list, 1, -1 do
        local w = list[i]
        local player = w:player()
        if not stillHere(w, player) or KnoxGrid.isEquippedNow(w.item, player) then
            w:close()
        else
            -- A direct transfer can replace the selected item without
            -- replacing its bag. Do not start a click or hold on the old one.
            local v = w.view
            if v.press and not v.container:contains(v.press.entity.item) then v.press = nil end
            if drag and drag.entity and drag.source == v and not v.container:contains(drag.entity.item) then
                drag.cancel()
            end
        end
    end
    local w = KnoxContainerWindow.active
    if w and w.raise then
        w.raise = false
        w.host:removeChild(w)
        w.host:addChild(w)
    end
end

function KnoxContainerWindow:prerender()
    if self.foldMs then
        KnoxThread.unfold(self, KnoxThread.sourceRect(self.item, self.view))
        return
    end
    local player = self:player()
    local inv = self.item:getInventory()
    if not inv or (not player and not self.previewOnly) then return end

    local L = self.view.layout
    local info = #L.overflow > 0 and getText("IGUI_Knox_Overflow", #L.overflow) or nil
    -- Being searched: show how many items have been found so far.
    if KnoxSearch and KnoxSearch.busy(inv) then info = getText("IGUI_Knox_Searching", KnoxSearch.found(), inv:getItems():size()) end
    local infoW = -self:capacityMeters(nil, player, 0)
    if info then infoW = infoW + 10 + T.measure(T.fontText, info) end
    if not self.unfoldHid and (infoW > (self.headerInfoW or 0)
        or self.view:getHeight() ~= self.viewH or self.view:getWidth() ~= self.viewW
        or (not self.previewOnly and (self.host:getHeight() ~= self.hostH or self.host:getWidth() ~= self.hostW))) then
        self:fitToView(infoW)
    end

    if not self.previewOnly then
        -- A growing grid or search counter may push the last row or the
        -- close button off screen. Keep the manually chosen position where
        -- it fits. Never move a header out from under the user's pointer.
        if not self.knoxMove then
            if self.fitX then
                self:setX(math.max(8, math.min(self:getX(), self.hostW - self:getWidth() - 8)))
                self.fitX = nil
            end
            if self.fitY then
                self:setY(math.max(8, math.min(self:getY(), self.hostH - self:getHeight() - 8)))
                self.fitY = nil
            end
        end
        -- just opened: it unfolds out of the bag's tile
        local x, y, w, h = KnoxThread.sourceRect(self.item, self.view)
        if KnoxThread.unfold(self, x, y, w, h) then return end
        KnoxThread.draw(self, x, y, w, h, self.headerH, KnoxContainerWindow.active == self)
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

    local over = not self.previewOnly and self:isMouseOver()
    local mx, my = over and self:getMouseX(), over and self:getMouseY()
    local closeHover = over and mx >= cx and mx < cx + cw and my >= cy and my < cy + ch
    T.closeButton(self, cx, cy, cw, closeHover, FRAME_PX)
    local sortHover = over and mx >= sx and mx < sx + sw and my >= sy and my < sy + sh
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
    win:setWantMouseEvents(false)
    view.render = function(v) previewDraw(v, KnoxGridView.render, win) end
    win.prerender = function(o) previewDraw(o, KnoxContainerWindow.prerender, o) end
    host:addChild(win)
    return win
end

function KnoxContainerWindow:onMouseDown(x, y)
    if self.previewOnly then return false end
    if self.foldMs then return true end   -- folding away: no longer there to click
    local cx, cy, cw, ch = self:closeRect()
    if x >= cx and x < cx + cw and y >= cy and y < cy + ch then
        self:close()
        return true
    end
    self:activate()
    local sx, sy, sw, sh = self:sortRect()
    if x >= sx and x < sx + sw and y >= sy and y < sy + sh then
        if not KnoxDrag.isActive() and connected(self, self:player()) then KnoxOrder.sort(self.view) end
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
    if self.previewOnly then return false end
    if self.foldMs or KnoxDrag.isActive() or not self.view or y >= self.headerH
            or not connected(self, self:player()) then return true end
    local menu = ISContextMenu.get(self.view.playerNum, self:getAbsoluteX() + x, self:getAbsoluteY() + y)
    KnoxOrder.addMenu(menu, self.view)
    return true
end

function KnoxContainerWindow:onMouseWheel(del)
    if self.previewOnly then return false end
    if self.area and not self.foldMs then scrollTo(self.area, self.area:getYScroll() - del * T.cell) end
    return true
end

function KnoxContainerWindow:close()
    if self.foldMs or self.previewOnly then return end
    KnoxWindowDrag.stop(self)
    local drag = KnoxDrag
    if drag and drag.entity then
        if drag.source == self.view then
            drag.cancel()
        else
            for _, extra in ipairs(drag.extras) do
                if extra.view == self.view then drag.cancel() break end
            end
        end
    end
    if byItem[self.item] == self then byItem[self.item] = nil end
    for i, w in ipairs(KnoxContainerWindow.list) do
        if w == self then table.remove(KnoxContainerWindow.list, i) break end
    end
    if KnoxContainerWindow.active == self then
        -- Resume searching the window that was on top before this one.
        local nextWindow
        for _, w in ipairs(KnoxContainerWindow.list) do
            if not nextWindow or (w.focus or 0) >= (nextWindow.focus or 0) then nextWindow = w end
        end
        KnoxContainerWindow.active = nextWindow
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
    if isClient and isClient() and KnoxNestedTransfer and KnoxNestedTransfer.trackWindow then w.links = {} end
    if not connected(w, w.actor) or KnoxGrid.isEquippedNow(item, w.actor)
            or (KnoxSearch and KnoxSearch.isHidden(item)) then return end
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
    byItem[item] = w
    w:activate()
    w.raise = false   -- already on top
end

function KnoxContainerWindow.closeAll()
    local list = KnoxContainerWindow.list
    for i = 1, #list do list[1]:close() end
end
