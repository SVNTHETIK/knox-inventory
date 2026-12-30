-- Pouring between two fluid containers, in Knox's look - it takes the place
-- of the game's ISFluidTransferUI wherever the game opens that (an item's
-- context menu, a rain barrel or a sink in the world...). The game's own
-- rules and action do the work: FluidContainer.CanTransfer / GetTransferReason
-- / Transfer (also on a copy, for the preview), ISFluidTransferAction.
--
-- Source on the left, target on the right, each a slot and a tank: the fluid
-- in its color, what leaves the source shaded, what the target gets lit in the
-- color the mix will have. In the middle: swap, the amount (presets, slider,
-- wheel), the pour button that fills with the action's progress in the game.
-- A slot of an item offers the carried containers that fit it in the quick
-- pick panel when the mouse is over it (as the equipment slots), takes a tile
-- dragged from a Knox grid, and is cleared with a right click.

require "ISUI/ISPanel"
require "Fluids/ISFluidContainer"
require "Knox/KnoxTheme"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxThread"
require "Knox/KnoxSlotPicker"
require "Knox/KnoxBattery"

KnoxFluidWindow = KnoxFluidWindow or ISPanel:derive("KnoxFluidWindow")
local F = KnoxFluidWindow
local T = KnoxTheme

local inRect = T.inRect

-- Helpers --------------------------------------------------------------------------

local function fluidOf(side)
    return side.wrap and side.wrap:getFluidContainer() or nil
end

local function ownerItem(side)
    local o = side.wrap and side.wrap:getOwner()
    if o and instanceof(o, "InventoryItem") then return o end
    return nil
end

local function colorOf(fc, out)
    local c = fc and fc:getColor()
    local r, g, b
    if c then r, g, b = c:getRedFloat(), c:getGreenFloat(), c:getBlueFloat()
    else r, g, b = T.color.liquid.r, T.color.liquid.g, T.color.liquid.b end
    if out.r == r and out.g == g and out.b == b then return out, false end
    out.r, out.g, out.b = r, g, b
    return out, true
end

local function amountText(fc, v)
    if fc and fc:isHiddenAmount() then return getText("Fluid_Unknown") end
    return FluidUtil.getAmountFormatted(v)
end

-- Author, 2026-12-30. B42's validateContainer also accepts another
-- player's inventory, or the same ID after the object was replaced.
local function carried(player, it, exact)
    if exact then return KnoxBattery.available(player, it) end
    return it:getOutermostContainer() == player:getInventory() and not it:getIsCraftingConsumed()
end

function F.available(player, wrap, exact)
    if not ISFluidUtil.validateContainer(wrap) then return false end
    local owner = wrap:getOwner()
    if not owner then return false end
    local source = owner
    if wrap:isResource() then source = wrap:getFluidResource() end
    if not source or source:getFluidContainer() ~= wrap:getFluidContainer() then return false end
    if instanceof(owner, "InventoryItem") then
        return carried(player, owner, exact)
    end
    local sq = owner.getSquare and owner:getSquare()
    local d = ISFluidUtil.isoMaxPanelDist + 0.5
    return sq and math.floor(player:getZ()) == sq:getZ() and math.abs(player:getX() - sq:getX()) <= d
        and math.abs(player:getY() - sq:getY()) <= d and SafeHouse.isSafehouseAllowInteract(sq, player)
end

local function pourable(left, right, it)
    if it == left or it == right then return false end
    local fc = it:getFluidContainer()
    return fc and fc:canPlayerEmpty()
end

-- A slot as the quick pick panel sees it: where it is on screen.
local SlotRef = {}
SlotRef.__index = SlotRef
function SlotRef:rect() return self.win:slotRect(self.side) end
function SlotRef:getAbsoluteX() return self.win:getAbsoluteX() + self:rect()[1] end
function SlotRef:getAbsoluteY() return self.win:getAbsoluteY() + self:rect()[2] end
function SlotRef:getWidth() return self:rect()[3] end
function SlotRef:getHeight() return self:rect()[4] end

-- Window ------------------------------------------------------------------------------

function KnoxFluidWindow:new(player, container, source)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.player = player
    o.playerNum = player and player:getPlayerNum() or 0
    o.home = container
    -- as the game: the container goes left when it was asked as the source or has fluid in it
    local left = source or not container:getFluidContainer():isEmpty()
    o.left = {wrap = left and container or nil, color = {}}
    o.right = {wrap = (not left) and container or nil, color = {}}
    o.mixedColor = {}
    o.frac = 1
    o.amount, o.maxPour, o.canPour = 0, 0, false
    o.background = false
    o.moveWithMouse = false
    return o
end

function KnoxFluidWindow:createChildren()
    local c, pad = self.previewCell or T.cell, T.pad
    local L = {}
    L.headerH = T.sectionH + 4
    L.colW = math.floor(c * 3.4)
    L.midW = math.floor(c * 5)
    L.slotS = math.floor(c * 1.5)
    L.tankW = math.floor(c * 1.1)
    L.tankH = math.floor(c * 3.4)
    L.btnH = math.floor(c * 0.62 + 0.5)
    local ft, fc = T.fontH(T.fontText), T.fontH(T.fontCaps)
    L.top = L.headerH + pad
    L.capY = L.top
    L.slotY = L.capY + fc + 6
    L.nameY = L.slotY + L.slotS + 4
    L.tankY = L.nameY + ft + pad
    L.amountY = L.tankY + L.tankH + 6
    L.errY = L.amountY + ft + pad
    L.errH = ft + 8
    L.btnY = L.errY + L.errH + pad
    L.w = pad * 4 + L.colW * 2 + L.midW
    L.h = L.btnY + L.btnH + pad
    L.leftX = pad
    L.midX = pad * 2 + L.colW
    L.rightX = pad * 3 + L.colW + L.midW
    -- Fixed until the next layout, even when the contents swap (audit, 2026-12-13).
    local offset = math.floor((L.colW - L.slotS) / 2)
    L.slotLeft = {L.leftX + offset, L.slotY, L.slotS, L.slotS}
    L.slotRight = {L.rightX + offset, L.slotY, L.slotS, L.slotS}
    self.L = L
    self.previewRects = nil
    self:setWidth(L.w)
    self:setHeight(L.h)
end

function KnoxFluidWindow:slotRect(side)
    return side == self.left and self.L.slotLeft or self.L.slotRight
end

function KnoxFluidWindow:other(side)
    return side == self.left and self.right or self.left
end

--- Can this item go into that side? (as the game's verify: pourable, carried, not the other side's)
function KnoxFluidWindow:accepts(side, item)
    if self.locked or self.foldMs or not item or not self:isItemSide(side) then return false end
    local fc = item:getFluidContainer()
    return fc and fc:canPlayerEmpty() and item ~= ownerItem(self:other(side)) and carried(self.player, item, true) or false
end

--- Is this item in one of the open fluid window's slots? (its tile or slot
--- gets the sand frame, as the items of the other windows)
function F.isOpen(item)
    local w = F.instance
    return w ~= nil and item ~= nil and (ownerItem(w.left) == item or ownerItem(w.right) == item)
end

--- The slot's stand-in for the quick pick panel.
function KnoxFluidWindow:refOf(side)
    if not side.ref then
        side.ref = setmetatable({win = self, side = side}, SlotRef)
        side.ref.pick = function(it) self:setSide(side, it) end
    end
    return side.ref
end

--- Carried containers that can go into this side (kept for half a second).
function KnoxFluidWindow:candidates(side)
    local now, epoch = getTimestampMs(), KnoxGrid and KnoxGrid.pendingEpoch
    local inv = self.player:getInventory()
    if side.cands and side.inv == inv and side.epoch == epoch and now - side.candsMs < 500 then return side.cands end
    local out = {}
    if not self.locked and self:isItemSide(side) then
        KnoxBattery.collect(inv, 0, out, pourable, ownerItem(self.left), ownerItem(self.right))
    end
    side.cands, side.candsMs, side.inv, side.epoch = out, now, inv, epoch
    return out
end

--- Does this side take items? (a barrel or a sink stays where it is)
function KnoxFluidWindow:isItemSide(side)
    return not side.wrap or ownerItem(side) ~= nil
end

function KnoxFluidWindow:setSide(side, item)
    if item and (self.foldMs or not self:accepts(side, item)) then return end
    if side.copy then FluidContainer.DisposeContainer(side.copy) side.copy = nil end
    side.cands = nil
    self:other(side).cands = nil
    side.wrap = item and ISFluidContainer:new(item:getFluidContainer()) or nil
    self.frac = 1
    self.previewFrom, self.previewTo, self.checkedFrac = nil, nil, nil
end

function KnoxFluidWindow:swap()
    self.left, self.right = self.right, self.left
    self.frac = 1
    self.previewFrom, self.previewTo, self.checkedFrac = nil, nil, nil
    getSoundManager():playUISound("UIActivateButton")
end

-- Frame: checks, amounts, preview ------------------------------------------------------

function KnoxFluidWindow:validate(exact)
    if self.preview then
        -- The demo owns both containers. Only its controls can change their contents.
        if self.previewStarted or self.checkedFrac == self.frac then return true end
        self.checkedFrac = self.frac
    else
        -- (the character dead: it goes, as the TV's and the radio's windows do)
        if not T.windowPlayer(self.player, self.playerNum) then
            self:close()
            return false
        end
        -- an item that left the inventory leaves its slot (the world container closes the window)
        for i = 1, 2 do
            local side = i == 1 and self.left or self.right
            if side.wrap and not F.available(self.player, side.wrap, exact) then
                if side.wrap == self.home then self:close() return false end
                self:setSide(side, nil)
            end
        end
        if self.action and not ISTimedActionQueue.hasAction(self.action) then self.action = nil end
    end
    self.locked = self.action ~= nil or self.previewStarted ~= nil

    local from, to = fluidOf(self.left), fluidOf(self.right)
    local _, fromChanged = colorOf(from, self.left.color)
    local _, toChanged = colorOf(to, self.right.color)
    self.canPour, self.maxPour, self.amount, self.error = false, 0, 0, nil
    local sourceLevel, targetLevel, sourceFluid, targetFluid
    if from and to and from ~= to and FluidContainer.CanTransfer(from, to) then
        sourceLevel, targetLevel = from:getAmount(), to:getAmount()
        sourceFluid, targetFluid = from:getPrimaryFluid(), to:getPrimaryFluid()
        self.maxPour = FluidUtil.roundTransfer(math.min(sourceLevel, to:getCapacity() - targetLevel))
        self.amount = FluidUtil.roundTransfer(self.maxPour * self.frac)
        self.canPour = self.amount > 0 and not self.locked
    elseif from or to then
        self.error = FluidContainer.GetTransferReason(from, to)
    end
    -- the target's look after pouring: the game's transfer on a copy of it
    -- Compare identities and levels directly. A concatenated string also
    -- confused distinct amounts and target levels (audit, 2026-12-13).
    if to and from and self.amount > 0 and (not self.preview or not self.locked)
        and (fromChanged or toChanged or sourceFluid ~= self.sourceFluid or targetFluid ~= self.targetFluid
            or from ~= self.previewFrom or to ~= self.previewTo or self.amount ~= self.previewPour
            or sourceLevel ~= self.sourceLevel or targetLevel ~= self.targetLevel) then
        self.previewFrom, self.previewTo, self.previewPour = from, to, self.amount
        self.sourceLevel, self.targetLevel = sourceLevel, targetLevel
        self.sourceFluid, self.targetFluid = sourceFluid, targetFluid
        if not self.right.copy then self.right.copy = to:copy() end
        self.right.copy:copyFluidsFrom(to)
        FluidContainer.Transfer(from, self.right.copy, self.amount, true)
        colorOf(self.right.copy, self.mixedColor)
    elseif self.amount == 0 then
        self.previewFrom = nil
    end
    return true
end

-- Drawing -----------------------------------------------------------------------------

--- A tank: the fluid from the bottom in its color; `newRatio` the level after
--- pouring (source: what leaves is shaded; target: what comes is lit in `newColor`).
local function drawTank(ui, x, y, w, h, fc, newRatio, newColor, bad, col)
    T.rect(ui, x, y, w, h, T.color.cell)
    local ratio = 0
    if fc and fc:getCapacity() > 0 and not fc:isHiddenAmount() then ratio = math.min(1, fc:getAmount() / fc:getCapacity()) end
    local fh = math.floor(h * ratio)
    if fh > 0 then ui:drawRect(x, y + h - fh, w, fh, 0.85, col.r, col.g, col.b) end
    if newRatio then
        local nh = math.floor(h * math.max(0, math.min(1, newRatio)))
        local a = 0.45 + 0.25 * math.sin(getTimestampMs() / 1000 * math.pi * 1.6)
        if nh < fh then
            ui:drawRect(x, y + h - fh, w, fh - nh, 0.6, 0.04, 0.05, 0.05)   -- what leaves
        elseif nh > fh then
            local nc = newColor or col
            ui:drawRect(x, y + h - nh, w, nh - fh, a, nc.r, nc.g, nc.b)       -- what comes
        end
        T.rect(ui, x, y + h - nh - 1, w, 2, T.color.accent)
    end
    -- quarter marks
    for i = 1, 3 do
        local my = y + h - math.floor(h * i / 4)
        T.rect(ui, x, my, math.floor(w / 4), 1, T.color.tileFrame)
        T.rect(ui, x + w - math.floor(w / 4), my, math.floor(w / 4), 1, T.color.tileFrame)
    end
    T.tileFrame(ui, x, y, w, h, bad and T.color.bad or T.color.tileFrame)
end

-- (the tank and the fluid's colour and amounts, for the container's info window too: KnoxFluidInfo)
F.drawTank, F.colorOf, F.amountText = drawTank, colorOf, amountText

--- Swap mark: two arrows, one over the other, pointing opposite ways.
local function swapArrows(ui, cx, cy, s, c)
    for k = -1, 1, 2 do
        local y = cy + k * math.floor(s / 2)
        local dir = k
        T.rect(ui, cx - s, y - 1, s * 2, 2, c)
        for i = 0, math.floor(s / 2) do
            local tip = dir < 0 and (cx - s + i) or (cx + s - i)
            ui:drawRect(tip, y - i - 1, 2, 2, 1, c.r, c.g, c.b)
            ui:drawRect(tip, y + i - 1, 2, 2, 1, c.r, c.g, c.b)
        end
    end
end

function KnoxFluidWindow:drawSide(side, x, caption, mx, my)
    local L, pad = self.L, T.pad
    local fc = fluidOf(side)
    local over = self:mouseOverWindow(mx, my)
    T.caps(self, caption, x + math.floor((L.colW - T.measure(T.fontCaps, T.upper(caption))) / 2), L.capY, T.color.dim)

    -- slot: the item's icon, the world object's picture, or "+" to choose
    local r = self:slotRect(side)
    local hot = over and inRect(mx, my, r)
    T.rect(self, r[1], r[2], r[3], r[4], T.color.cell)
    local item = ownerItem(side)
    if item then
        T.rect(self, r[1], r[2], r[3], r[4], T.category[T.categoryOf(item)])
        local s = math.floor(r[3] * 0.8)
        ISInventoryItem.renderItemIcon(self, item, r[1] + math.floor((r[3] - s) / 2), r[2] + math.floor((r[4] - s) / 2), 1, s, s)
        if hot and not self.preview and not KnoxDrag.isActive() then KnoxTooltip.want(item, self.playerNum) end
    elseif side.wrap then
        local owner = side.wrap:getOwner()
        local tex = owner and owner.getTextureName and owner:getTextureName() and getTexture(owner:getTextureName())
        if tex then self:drawTextureScaledAspect(tex, r[1] + 2, r[2] + 2, r[3] - 4, r[4] - 4, 1, 1, 1, 1) end
    end
    -- the quick pick panel of carried containers, as the equipment slots
    local offered = 0
    local ref = self:refOf(side)
    local open = not self.preview and KnoxSlotPicker.isOpenFor(ref)
    if not self.preview and self:isItemSide(side) and not self.locked and not KnoxDrag.isActive() and (hot or open) then
        local cands = self:candidates(side)
        offered = #cands
        if hot and not side.wrap then
            -- an empty slot: how many fit
            local c = offered > 0 and T.color.accent or T.color.dim
            T.textCentre(self, tostring(offered), r[1] + math.floor(r[3] / 2),
                r[2] + math.floor((r[4] - T.fontH(T.fontHeader)) / 2), c, T.fontHeader)
        end
        if hot and offered > 0 then
            -- the source's panel opens to the left, the target's to the right, over the window
            local where = side == self.left and "left" or "right"
            KnoxSlotPicker.want(ref, caption, cands, ref.pick, where, self.playerNum, self, true)
        end
    elseif not side.wrap then
        -- an empty slot at rest: a faint "+"
        local s = math.floor(r[3] / 5)
        local cx, cy = r[1] + math.floor(r[3] / 2), r[2] + math.floor(r[4] / 2)
        T.rect(self, cx - s, cy - 1, s * 2, 2, T.color.dim)
        T.rect(self, cx - 1, cy - s, 2, s * 2, T.color.dim)
    end
    local edge = (item or side.wrap) and T.color.tileFrame or T.color.tileEdge
    if hot and not side.wrap or (hot and item) then edge = T.color.tileHover end
    if not self.preview and KnoxDrag.isActive() and hot then
        local ok = self:accepts(side, KnoxDrag.entity.item)
        local c = ok and T.color.ok or T.color.bad
        self:drawRect(r[1], r[2], r[3], r[4], 0.22, c.r, c.g, c.b)
        edge = c
    end
    T.tileFrame(self, r[1], r[2], r[3], r[4], edge)
    if offered > 0 and not side.wrap then T.target(self, r[1], r[2], r[3], r[4]) end

    -- name, tank, amount
    local name = fc and fc:getTranslatedContainerName() or getText("IGUI_Knox_FluidChoose")
    T.textCentre(self, T.fit(name, T.fontText, L.colW), x + math.floor(L.colW / 2), L.nameY, fc and T.color.text or T.color.dim, T.fontText)
    local tx = x + math.floor((L.colW - L.tankW) / 2)
    local newRatio, newColor = nil, nil
    if fc and self.amount > 0 and fc:getCapacity() > 0 and (not self.preview or not self.locked) then
        if side == self.left then
            newRatio = (fc:getAmount() - self.amount) / fc:getCapacity()
        else
            newRatio = (fc:getAmount() + self.amount) / fc:getCapacity()
            newColor = side.copy and self.mixedColor or nil
        end
    end
    -- which tank is the reason it can't pour (as the game marks its panels)
    local bad = false
    if self.error then
        local f, t = fluidOf(self.left), fluidOf(self.right)
        if not f or f:isEmpty() then bad = side == self.left
        elseif not t or t:isFull() then bad = side == self.right
        else bad = true end
    end
    drawTank(self, tx, L.tankY, L.tankW, L.tankH, fc, newRatio, newColor, bad, side.color)
    if fc then
        local text = amountText(fc, fc:getAmount()) .. " / " .. amountText(fc, fc:getCapacity())
        T.textCentre(self, text, x + math.floor(L.colW / 2), L.amountY, T.color.dim, T.fontText)
    end
end

function KnoxFluidWindow:rects()
    if self.previewRects and self.rectEpoch == T.listEpoch then return self.previewRects end
    local L, pad = self.L, T.pad
    local R = {}
    local mx, mw = L.midX, L.midW
    R.swap = {mx + math.floor(mw * 0.15), L.slotY + math.floor((L.slotS - L.btnH) / 2), math.floor(mw * 0.7), L.btnH}
    local y = L.tankY + T.fontH(T.fontText) + pad
    local pw = math.floor((mw - 3 * 4) / 4)
    R.presets = {}
    for i, f in ipairs({0.25, 0.5, 0.75, 1}) do
        table.insert(R.presets, {mx + (i - 1) * (pw + 4), y, pw, L.btnH, f})
    end
    R.track = {mx, y + L.btnH + pad, mw, math.max(12, math.floor((self.previewCell or T.cell) / 3))}
    local tr = R.track
    R.trackHit = {tr[1] - 6, tr[2] - 6, tr[3] + 12, tr[4] + 12}
    R.amountY = R.track[2] + R.track[4] + pad
    local pourT, closeT = getText("Fluid_Transfer"), getText("Fluid_Close")
    local pw2, cw = T.buttonW(pourT), T.buttonW(closeT)
    R.close = {L.w - pad - cw, L.btnY, cw, L.btnH, closeT}
    R.pour = {L.w - pad * 2 - cw - pw2, L.btnY, pw2, L.btnH, pourT}
    R.x = {KnoxThread.closeRect(L.w, L.headerH)}
    self.previewRects, self.rectEpoch = R, T.listEpoch
    return R
end

function KnoxFluidWindow:mouseOverWindow(x, y)
    if self.preview then return self.previewHit and inRect(x, y, self.previewClip) end
    return self:isMouseOver()
end

function KnoxFluidWindow:prerender()
    if not self.preview and KnoxThread.unfold(self) then return end   -- opening or closing: only its plate
    if self.previewStarted then
        self:updatePreviewPour(getTimestampMs())
    end
    if not self:validate() then return end
    if not self.preview then KnoxSlotPicker.sync(self) end
    if self.dragging then
        if isMouseButtonDown(0) then self:slideTo(self:getMouseX()) else self.dragging = false end
    end
    if self.preview then
        local b = self.previewClip
        local clipped = b[2] > 0 or b[4] < self.L.h + 6
        if clipped then self:setStencilRect(b[1], b[2], b[3], b[4]) end
        self:drawContents()
        if clipped then self:clearStencilRect() end
    else self:drawContents() end
end

local presetLabels = {"25%", "50%", "75%"}
local buttonState = {}

function KnoxFluidWindow:drawContents()
    local L, pad = self.L, T.pad
    local w, h = self:getWidth(), self:getHeight()
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:mouseOverWindow(mx, my)
    local R = self:rects()

    -- threads from the items' tiles (with the Knox screen open)
    if not self.preview and KnoxScreen and KnoxScreen.instance then
        for i = 1, 2 do
            local side = i == 1 and self.left or self.right
            local item = ownerItem(side)
            if item then
                local sx, sy, sw, sh = KnoxThread.sourceRect(item)
                KnoxThread.draw(self, sx, sy, sw, sh, L.headerH, true)
            end
        end
    end

    -- plate as the other windows
    KnoxThread.drawWindow(self, w, h, L.headerH, self.knoxMove and 1 or 0.5)
    T.inkLeft(self, T.upper(getText("Fluid_Transfer_Fluids")), pad,
        KnoxThread.FRAME, L.headerH - KnoxThread.FRAME, T.color.bright)
    T.closeButton(self, R.x[1], R.x[2], R.x[3], not self.preview and over and inRect(mx, my, R.x), KnoxThread.FRAME)

    self:drawSide(self.left, L.leftX, getText("Fluid_Source"), mx, my)
    self:drawSide(self.right, L.rightX, getText("Fluid_Target"), mx, my)

    -- middle: swap, the fluid, presets, slider, amount
    local cx = L.midX + math.floor(L.midW / 2)
    local sHot = over and inRect(mx, my, R.swap) and not self.locked
    buttonState.hover, buttonState.disabled = sHot, self.locked
    T.button(self, R.swap, "", buttonState)
    -- the arrows and the caption together, centred in the button
    local swapC = sHot and T.color.accent or T.color.text
    local swapText = T.upper(getText("Fluid_Swap"))
    local s = math.floor(R.swap[4] * 0.28)
    local gap = math.floor(R.swap[4] * 0.35)
    local total = s * 2 + gap + T.measure(T.fontCaps, swapText)
    local x0 = R.swap[1] + math.floor((R.swap[3] - total) / 2)
    swapArrows(self, x0 + s, R.swap[2] + math.floor(R.swap[4] / 2), s, swapC)
    T.text(self, swapText, x0 + s * 2 + gap, R.swap[2] + math.floor((R.swap[4] - T.fontH(T.fontCaps)) / 2), swapC, T.fontCaps)

    local from = fluidOf(self.left)
    if from and from:getPrimaryFluid() then
        local fname = string.gsub(from:getUiName(), "%b()$", "")
        local col = self.left.color
        local tw = T.measure(T.fontText, fname)
        local d = math.max(8, math.floor(T.fontH(T.fontText) * 0.6))
        local x0 = cx - math.floor((tw + d + 6) / 2)
        self:drawRect(x0, L.tankY + math.floor((T.fontH(T.fontText) - d) / 2), d, d, 1, col.r, col.g, col.b)
        T.text(self, fname, x0 + d + 6, L.tankY, T.color.bright, T.fontText)
    end
    for i, p in ipairs(R.presets) do
        local label = presetLabels[i] or getText("IGUI_Knox_FluidAll")
        buttonState.hover = over and inRect(mx, my, p) and self.maxPour > 0
        buttonState.active = math.abs(self.frac - p[5]) < 0.001
        buttonState.disabled, buttonState.font = self.maxPour <= 0, T.fontTile
        T.button(self, p, label, buttonState)
    end
    local tr = R.track
    local ty = tr[2] + math.floor(tr[4] / 2) - 1
    T.rect(self, tr[1], ty, tr[3], 3, T.color.line)
    T.rect(self, tr[1], ty, math.floor(tr[3] * self.frac), 3, self.maxPour > 0 and T.color.accent or T.color.dim)
    local kx = tr[1] + math.floor(tr[3] * self.frac) - math.floor(tr[4] / 2)
    T.rect(self, kx, tr[2], tr[4], tr[4], self.maxPour > 0 and T.color.accent or T.color.dim)
    local big = amountText(from, self.amount)
    T.textCentre(self, big, cx, R.amountY, self.amount > 0 and T.color.bright or T.color.dim, T.fontHeader)
    T.textCentre(self, getText("IGUI_Knox_FluidOfMax", amountText(from, self.maxPour)), cx,
        R.amountY + T.fontH(T.fontHeader), T.color.dim, T.fontText)

    -- why it can't pour: a red plate
    if self.error and self.error ~= "" then
        local ew = math.min(L.w - pad * 2, T.measure(T.fontText, self.error) + 20)
        local ex = math.floor((L.w - ew) / 2)
        local b = T.color.bad
        self:drawRect(ex, L.errY, ew, L.errH, 0.22, b.r, b.g, b.b)
        T.border(self, ex, L.errY, ew, L.errH, b)
        T.textCentre(self, T.fit(self.error, T.fontText, ew - 12), math.floor(L.w / 2), L.errY + 4, T.color.bright, T.fontText)
    end

    -- buttons: pour (sand), close
    buttonState.active, buttonState.font = nil, nil
    buttonState.primary, buttonState.disabled = true, not self.canPour
    buttonState.hover = over and inRect(mx, my, R.pour) and self.canPour
    T.button(self, R.pour, R.pour[5], buttonState)
    if not self.preview and self.action and self.action.action then
        local progress = math.max(0, math.min(1, self.action:getJobDelta()))
        self:drawRect(R.pour[1], R.pour[2], math.floor(R.pour[3] * progress), R.pour[4], 0.35, 1, 1, 1)
    end
    buttonState.primary, buttonState.disabled = nil, nil
    buttonState.hover = not self.preview and over and inRect(mx, my, R.close)
    T.button(self, R.close, R.close[5], buttonState)
end

-- Input ---------------------------------------------------------------------------------

function KnoxFluidWindow:slideTo(mx)
    local tr = self:rects().track
    self.frac = math.max(0, math.min(1, (mx - tr[1]) / math.max(1, tr[3])))
end

function KnoxFluidWindow:onMouseDown(x, y)
    if self.foldMs then return true end
    if not self.preview then self:bringToTop() end
    local R = self:rects()
    if inRect(x, y, R.x) or inRect(x, y, R.close) then
        if not self.preview then self:close() end
        return true
    end
    if inRect(x, y, R.pour) then self:pour() return true end
    if not self.locked then
        if inRect(x, y, R.swap) then self:swap() return true end
        for _, p in ipairs(R.presets) do
            if inRect(x, y, p) then
                self.frac = p[5]
                getSoundManager():playUISound("UIActivateButton")
                return true
            end
        end
        if inRect(x, y, R.trackHit) then
            self.dragging = true
            self:slideTo(x)
            return true
        end
        for _, side in ipairs({self.left, self.right}) do
            if inRect(x, y, self:slotRect(side)) then return true end   -- the quick pick panel does the choosing
        end
    end
    if not self.preview then KnoxWindowDrag.begin(self, x, y, self.L.headerH) end
    return true
end

KnoxWindowDrag.install(KnoxFluidWindow)

local dragStop = KnoxFluidWindow.onMouseUp
function KnoxFluidWindow:onMouseUp(x, y)
    self.dragging = false
    if self.preview then return true end
    -- a tile dropped on a slot from a Knox grid
    if KnoxDrag and KnoxDrag.isActive() then
        local item = KnoxDrag.entity.item
        for _, side in ipairs({self.left, self.right}) do
            if inRect(x, y, self:slotRect(side)) then
                if not KnoxDrag.canEquip(self.player) then KnoxDrag.cancel() return true end
                KnoxDrag.cancel()
                if item then self:setSide(side, item) end
                return true
            end
        end
    end
    return dragStop(self, x, y)
end

function KnoxFluidWindow:onRightMouseUp(x, y)
    if self.preview then return true end
    if KnoxDrag.isActive() then return true end   -- (an item is held: the button may turn it, see KnoxDragLayer)

    for _, side in ipairs({self.left, self.right}) do
        if not self.locked and ownerItem(side) and inRect(x, y, self:slotRect(side)) then
            self:setSide(side, nil)
            return true
        end
    end
    return true
end

function KnoxFluidWindow:onMouseWheel(del)
    if not self.locked and self.maxPour > 0 then
        self.frac = math.max(0, math.min(1, self.frac - del * 0.05))
    end
    return true
end

function KnoxFluidWindow:previewWheel(del, x, y)
    if self.locked or self.maxPour <= 0
        or not inRect(x, y, self:rects().trackHit) then return false end
    return self:onMouseWheel(del)
end

function KnoxFluidWindow:isKeyConsumed(key)
    return not self.preview and key == Keyboard.KEY_ESCAPE
end

function KnoxFluidWindow:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE then self:close() end
end

-- Author, 2026-12-30. Another queued action can empty a bottle or
-- replace its bag before the pour starts. B42 uses the original source
-- level to compute the transfer, so a refill could pour too much.
local function validPour(a)
    local p, l, r = a.character, a.source, a.target
    if getSpecificPlayer(a.knoxPlayer) ~= p or p:isDead() or p:getInventory() ~= a.knoxInventory
            or l:getOwner() ~= a.sourceOwner or r:getOwner() ~= a.targetOwner
            or not F.available(p, l, true) or not F.available(p, r, true) then return false end
    local from, to = l:getFluidContainer(), r:getFluidContainer()
    if not a:isStarted() and (from:getAmount() ~= a.sourceStartAmount or to:getAmount() ~= a.knoxTargetAmount
            or from:getPrimaryFluid() ~= a.knoxSourceFluid or to:getPrimaryFluid() ~= a.knoxTargetFluid) then return false end
    return a.knoxValid(a)
end

--- Pour: as the game's window (walk to a world container first; copies of the
--- containers for the action).
function KnoxFluidWindow:pour()
    if self.foldMs or not self:validate(true) or not self.canPour then return end
    if self.preview then
        self.previewStarted, self.previewAmount = getTimestampMs(), self.amount
        self.previewSourceStart = fluidOf(self.left):getAmount()
        self.locked, self.canPour = true, false
        if not T.animOn() then self:updatePreviewPour(self.previewStarted) end
        return
    end
    if not ownerItem(self.left) and not ISFluidUtil.doWalkTo(self.player, self.left.wrap) then return end
    if not ownerItem(self.right) and not ISFluidUtil.doWalkTo(self.player, self.right.wrap) then return end
    local from, to = fluidOf(self.left), fluidOf(self.right)
    if not (from and to and FluidContainer.CanTransfer(from, to)) then return end
    local l, r = self.left.wrap:copy(), self.right.wrap:copy()
    local a = ISFluidTransferAction:new(self.player, l, l:getFluidObject(), r, r:getFluidObject(), self.amount)
    a.knoxPlayer, a.knoxInventory = self.playerNum, self.player:getInventory()
    a.knoxTargetAmount, a.knoxSourceFluid, a.knoxTargetFluid = to:getAmount(), from:getPrimaryFluid(), to:getPrimaryFluid()
    a.knoxValid, a.isValid = a.isValid, validPour
    if not ISTimedActionQueue.add(a) then return end
    self.action, self.locked, self.canPour = a, true, false
    getSoundManager():playUISound("UIActivateButton")
end

function KnoxFluidWindow:close()
    if self.preview then return end
    F.lastX, F.lastY = self:getX(), self:getY()
    if KnoxSlotPicker.instance and KnoxSlotPicker.instance.host == self then KnoxSlotPicker.close() end
    for _, side in ipairs({self.left, self.right}) do
        if side.copy then FluidContainer.DisposeContainer(side.copy) side.copy = nil end
    end
    T.fold(self, function(w)
        w:setVisible(false)
        w:removeFromUIManager()
    end)
    if F.instance == self then F.instance = nil end
end

function KnoxFluidWindow:updatePreviewPour(now)
    -- Like ISFluidTransferAction:update, move the difference to the current
    -- target level. The same renderer reads the amounts from both containers.
    local progress = T.animOn() and math.min(1, (now - self.previewStarted) / 520) or 1
    local from = fluidOf(self.left)
    local remaining = self.previewSourceStart - self.previewAmount * progress
    local delta = from:getAmount() - remaining
    if delta > 0 then FluidContainer.Transfer(from, fluidOf(self.right), delta) end
    if progress >= 1 then
        self.previewStarted, self.checkedFrac, self.previewFrom, self.previewTo = nil, nil, nil, nil
    end
end

function F.newPreview(host)
    if not (instanceItem and FluidType and ISFluidContainer) then return end
    local bottle, pot = instanceItem("Base.WaterBottle"), instanceItem("Base.Pot")
    local from, to = bottle and bottle:getFluidContainer(), pot and pot:getFluidContainer()
    if not from or not to then return end
    from:Empty()
    from:addFluid(FluidType.Water, .8)
    to:Empty()
    to:addFluid(FluidType.Water, .5)
    local w = F:new(nil, ISFluidContainer:new(from), true)
    w.preview, w.previewClip, w.frac = true, {}, .5
    w.right.wrap = ISFluidContainer:new(to)
    w:initialise()
    w:instantiate()
    w:setWantMouseEvents(false)
    host:addChild(w)
    return w
end

function F:placePreview(x, y, w, h, top, bottom, hot)
    if self.previewW ~= w or self.previewH ~= h or self.previewBaseCell ~= T.cell then
        self.previewW, self.previewH, self.previewBaseCell = w, h, T.cell
        self.previewCell = T.cell
        self:createChildren()
        while self.previewCell > 24 and (self.L.w > w - 12 or self.L.h > h - 12) do
            self.previewCell = self.previewCell - 1
            self:createChildren()
        end
    end
    local px, py = x + math.floor((w - self.L.w) / 2), y + math.floor((h - self.L.h) / 2)
    if px ~= self.previewX then self.previewX = px self:setX(px) end
    if py ~= self.previewY then self.previewY = py self:setY(py) end
    local b = self.previewClip
    b[1], b[2], b[3], b[4] = 0, math.max(0, top - py), self.L.w + 4,
        math.max(0, math.min(bottom, py + self.L.h + 6) - math.max(top, py))
    self.previewHit = hot
    if self:isVisible() ~= (b[4] > 0) then self:setVisible(b[4] > 0) end
end

function F.knoxHotReload()
    local settings = KnoxSettings and KnoxSettings.instance
    local preview = settings and settings.previewGuests and settings.previewGuests.fluids
    local function clear(w)
        if w then
            w.left.color, w.right.color, w.mixedColor = {}, {}, {}
            w.previewFrom, w.previewTo, w.left.ref, w.right.ref = nil, nil, nil, nil
        end
    end
    clear(F.instance)
    clear(preview)
    if F.instance then F.instance:createChildren() end
    if preview then
        preview.previewRects, preview.previewW, preview.checkedFrac = nil, nil, nil
        if not preview.previewSourceStart then preview.previewStarted = nil end
    end
end

function F:releasePreview()
    if self.left.copy then FluidContainer.DisposeContainer(self.left.copy) self.left.copy = nil end
    if self.right.copy then FluidContainer.DisposeContainer(self.right.copy) self.right.copy = nil end
end

--- Open in place of the game's window.
function F.open(player, container, source)
    if F.instance then F.instance:close() end
    local w = F:new(player, container, source)
    w:initialise()
    w:instantiate()
    w:setWantKeyEvents(true)
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local x = F.lastX or math.floor((sw - w:getWidth()) / 2)
    local y = F.lastY or math.floor((sh - w:getHeight()) / 2)
    w:setX(math.max(0, math.min(sw - w:getWidth(), x)))
    w:setY(math.max(0, math.min(sh - w:getHeight(), y)))
    w:addToUIManager()
    F.instance = w
    return w
end

return KnoxFluidWindow
