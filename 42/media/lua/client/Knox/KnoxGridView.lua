-- One container drawn as a grid of cells with item tiles.

require "ISUI/ISUIElement"
require "ISUI/ISInventoryItem"
require "ISUI/ISToolTipInv"
require "ISUI/ISInventoryPaneContextMenu"
require "Knox/KnoxTheme"
require "Knox/KnoxThread"
require "Knox/KnoxGrid"
require "Knox/KnoxDrag"
require "Knox/KnoxReasonIcons"
require "Knox/KnoxTooltip"
require "Knox/KnoxSelect"
require "Knox/KnoxActions"
require "Knox/KnoxControls"
require "Knox/KnoxWeaponParts"

KnoxGridView = ISUIElement:derive("KnoxGridView")

local T = KnoxTheme
local DRAG_START_PX = 5
local DOUBLE_CLICK_MS = 350
-- (counted up when a tile's look changes in a way its own grid can't see - a thing
-- settles into a new place or flashes, the mouse lifts a tile, a thing's window opens
-- or shuts: the grids' ready lists of quiet tiles are written anew - renderGrid,
-- the inventory's FPS stage 3, 2026-10-29)
local tilesEpoch = 0

function KnoxGridView:new(x, y, container, playerNum, preview)
    local o = ISUIElement:new(x, y, 1, 1)
    setmetatable(o, self)
    self.__index = self
    o.container = container
    o.playerNum = playerNum
    o.previewOnly = preview
    -- A hotbar inspect click may still be held when its inventory opens.
    o.mmbWas = isMouseButtonDown(2)
    o.layout = nil
    o.dirty = true
    o.press = nil
    o.lastClickMs = 0
    o.lastClickEntity = nil
    if not preview and playerNum == 0 and KnoxNet and KnoxNet.floorLayout and KnoxNet.mp() then
        KnoxNet.floorLayout(container, true) end
    o:rebuild()
    return o
end

function KnoxGridView:player()
    if self.previewOnly then return nil end
    return getSpecificPlayer(self.playerNum)
end

function KnoxGridView:markDirty()
    self.dirty = true
end

-- (a tile's settling is cleared when it is drawn done; one never drawn again -
-- its grid closed, out of sight - was kept for the rest of the game)
local settlePruneMs = 0
local settleMode = {}
local function pruneSettle(now)
    if now - settlePruneMs < 2000 then return end
    settlePruneMs = now
    for item, ms in pairs(KnoxGridView.settle) do
        if now - ms > 1000 then
            KnoxGridView.settle[item], settleMode[item] = nil, nil
        end
    end
end

local function rebuildPlaces(self, before, now)
    -- a tile that has come to a new place (dropped, arrived, re-packed) settles
    -- into it for a moment instead of just being there: see drawTile
    -- (a place as a number, not a string - a floor of 300 things looked over four times
    -- a second made one for each tile: the author's detailed bench 2026-10-29)
    local was = self.places
    local sorted = self.knoxSorted
    self.knoxSorted = nil
    local canSettle = not sorted or not T.animOn or T.animOn("anim.sort")
    local places = {}
    for _, e in ipairs(self.layout.placed) do
        if not e.ghost and not e.reserved then
            local key = (e.y * 4096 + e.x) * 2 + (e.r == 1 and 1 or 0)
            places[e.item] = key
            if canSettle and was and before and was[e.item] ~= key then
                KnoxGridView.settle[e.item] = now
                settleMode[e.item] = sorted and "anim.sort" or nil
                tilesEpoch = tilesEpoch + 1   -- (the same thing in another grid settles too)
            end
        end
    end
    self.places = places
    -- ...and one that is gone from the grid (taken, used up; the faded copy of
    -- a thing whose move has ended) doesn't just vanish: it fades out where it was
    -- (the copy of a thing still there kept and brought up to date, not made anew -
    -- only a gone one's goes to `leaving`, as it was)
    local shown, oldShown = {}, self.shown
    for _, e in ipairs(self.layout.placed) do
        if not e.reserved then
            local c = oldShown and oldShown[e.item]
            if c then
                c.x, c.y, c.r, c.w, c.h, c.from = e.x, e.y, e.r, e.w, e.h, e.ghost and 0.4 or 1
            else
                c = {item = e.item, items = {e.item}, x = e.x, y = e.y, r = e.r, w = e.w, h = e.h,
                     ghost = true, from = e.ghost and 0.4 or 1}
            end
            shown[e.item] = c
        end
    end
    if canSettle and self.shown and before then
        self.leaving = self.leaving or {}
        for item, old in pairs(self.shown) do
            if not shown[item] and #self.leaving < 40 then
                old.ms = now
                table.insert(self.leaving, old)
            end
        end
    end
    self.shown = shown
end

-- Idle look-overs of a large bag or shelf (author, 2026-12-30). Even a
-- same-size replacement must rebuild. The appearance is checked separately
-- below. Always refresh the answers about search and saved layouts.
local function checkStacks(L, record)
    local items = L.gridCheck
    if not items then return true end
    if record then
        if #items == 0 then L.gridCheck = nil return true end
        L.gridKeys = {}
    end
    -- Same item, changed food, ammo, print or fluid state. Ask the
    -- original Lua rules about these items only. Their limits and sizes
    -- are fixed per type while the editor's rule set is unchanged.
    for i, it in ipairs(items) do
        local ft = it:getFullType()
        local key = KnoxGrid.isStackable(it, ft) and KnoxGrid.stackKey(it, ft) or false
        if record then L.gridKeys[i] = key
        elseif L.gridKeys[i] ~= key then return false end
    end
    return true
end

local function sameGrid(self, L, player)
    if not L or not L.gridSnapshot or not knoxGridSnapshot or self.knoxSorted or self.dirty
            or L.container ~= self.container or L.rulesEpoch ~= KnoxFootprint.rulesEpoch
            or KnoxDrag.isActive() or #KnoxGrid.pendingList() > 0 or self.epoch ~= KnoxGrid.pendingEpoch
            or not KnoxGrid.standardRules() then return false end
    local c = self.container
    if L.key ~= KnoxGrid.containerKey(c, player) or (L.free == true) ~= (KnoxGrid.free() == true)
            or L.shape ~= KnoxGrid.shapeOf(c, player) then return false end
    local cols, rows, limit = KnoxGrid.getSize(c, player)
    if cols ~= L.cols or rows ~= (L.minRows or L.baseRows) or limit ~= L.limit then return false end
    if KnoxGrid.heldIn and KnoxGrid.heldIn(L, player) then return false end
    for _, e in ipairs(L.placed) do
        if e.reserved or e.ghost or e.joinN then return false end
    end
    return knoxGridSnapshot(L, c, player, KnoxFootprintData, false) and checkStacks(L, false)
end

local function rememberGrid(self, L, player)
    if not knoxGridSnapshot or not player or self.previewOnly or L.itemCount < 64 or L.key == "p"
            or type(self.container) == "table" or type(player) == "table" or not KnoxFootprintData
            or L.transient or L.away or L.moved or L.bagWait or #L.overflow > 0
            or KnoxGrid.fixedSize[self.container] or KnoxGrid.freeSize[self.container]
            or not KnoxGrid.standardRules() then return end
    for _, e in ipairs(L.placed) do
        if e.reserved or e.ghost or e.joinN then return end
    end
    L.gridCheck = {}
    if knoxGridSnapshot(L, self.container, player, KnoxFootprintData, true) then checkStacks(L, true)
    else L.gridCheck = nil end
end

-- Even an unchanged bag used to recreate the icons of 161 visible stones
-- on each look-over. Keep only a fully replayable list of plain singletons.
-- Food below the window still ages. It gets fresh draw data on first sight.
local function staticIcons(L, record)
    if not knoxGridIcons or not L.gridSnapshot or #L.placed ~= L.itemCount then return false end
    if KnoxSearch and (KnoxSearch.container or KnoxSearch.needs(L.container)) then return false end
    local net = KnoxNet and KnoxNet.mp()
    if net and not KnoxNet.ready then return false end
    return knoxGridIcons(L, net and KnoxNet.me.locks or nil, record)
end

function KnoxGridView:rebuild(lookOnly)
    local before, player = self.layout, self:player()
    local Pf = KnoxPerf
    local pt = Pf and Pf.detail and Pf.now()
    local same = lookOnly and sameGrid(self, before, player)
    if pt and lookOnly and before and before.gridSnapshot then
        pt = Pf.part(same and "part: grid contents unchanged" or "part: grid contents changed", pt, before.itemCount)
    end
    if same then
        before.frame = KnoxGrid.frame
        local run = self.tileRun
        if not (run and run.ok and run.mode == "play" and run.layout == before
                and run.staticEpoch == T.listEpoch and run.staticIcons and staticIcons(before, false)) then
            if run then run.ok, run.staticIcons = false, false end
            for _, e in ipairs(before.placed) do e.draw, e.kinds = nil, nil end
        end
    else
        self.layout = KnoxGrid.build(self.container, player, false, true)
        if pt then pt = Pf.now() end
        rememberGrid(self, self.layout, player)
        if pt then pt = Pf.part("part: grid remember contents", pt) end
    end
    self.dirty = false
    -- (the grid of a bag is up: the grid around the bag takes its cells from this build -
    -- KnoxGrid.bagFootprint, 2026-10-29)
    if not self.previewOnly then KnoxGrid.liveGrids[self.container] = self end
    local now = getTimestampMs()
    pruneSettle(now)
    if not same then rebuildPlaces(self, before, now) end
    if pt then pt = Pf.part("part: grid rebuild 1 settling, leaving", pt, #self.layout.placed) end
    local aged = 0
    -- Things lying in a cupboard, a fridge or an oven don't age, thaw or cook
    -- on their own in the game's data: the game brings them up to date when
    -- its own inventory list looks at them (ISInventoryPane: updateAge,
    -- updateWetness). Ours does the same, or a tile showed the state the food
    -- was in when the container was opened.
    for _, e in ipairs(self.layout.placed) do
        if not e.ghost and not e.reserved then
            local first = e.item
            if instanceof(first, "Food") then
                for _, it in ipairs(e.items) do it:updateAge() end
                aged = aged + #e.items
            elseif instanceof(first, "Clothing") then
                first:updateWetness()
                aged = aged + 1
            end
        end
    end
    if pt then pt = Pf.part("part: grid rebuild 2 food age, clothes wet", pt, aged) end
    -- What the character has in its pockets, or sees in a container already
    -- looked into, is known: put down and opened again, it is not searched for
    -- (KnoxSearch). A bag on the character is not looked into by being on it:
    -- one picked up and put on without a look is searched in its section
    -- (it showed all at once: a player's remark, 2026-10-14). What the
    -- character packed into it itself was known before it went in.
    if KnoxSearch then
        local c, player = self.container, self:player()
        if player and c == player:getInventory() then
            KnoxSearch.markIn(c)   -- (these things only, not what is in a bag among them)
        elseif c:getType() == "floor" or (KnoxLootPanel and KnoxLootPanel.isSeen(c)) then
            -- (a tile whose things are all known has nothing to mark: its look-up whether
            -- it is hidden - a few looks at the game - spared; a floor of 300 things, up
            -- to 1.3 ms a rebuild: the author's detailed bench 2026-10-29)
            for _, e in ipairs(self.layout.placed) do
                if not e.ghost and not e.reserved then
                    local all = true
                    for _, it in ipairs(e.items) do
                        if not KnoxSearch.known[it] then all = false break end
                    end
                    if not all and not KnoxSearch.isHidden(e.item) then
                        for _, it in ipairs(e.items) do
                            if not KnoxSearch.known[it] then KnoxSearch.markKnown(it) end
                        end
                    end
                end
            end
        elseif KnoxSearch.needs and KnoxSearch.needs(c) then
            for _, e in ipairs(self.layout.placed) do
                if not e.ghost and not e.reserved and #e.items > 1 then e.searchTail = 2 end
            end
        end
    end
    if pt then pt = Pf.part("part: grid rebuild 3 searched, known", pt) end
    -- the places of the player's layout waiting for their things (KnoxOrder)
    local okS, silh = pcall(KnoxOrder.silhouettes, self.layout)
    self.silhouettes = okS and silh or nil
    if pt then pt = Pf.part("part: grid rebuild 4 layout's places", pt) end
    local W, H = self:pxSize()
    self:setWidth(W + 1)
    -- (no limit, once drawn: the height eases to the new rows in renderGrid - growPx)
    local Lr = self.layout
    if not (self.gB and Lr and Lr.free and not Lr.shape and T.animOn("anim.fold")) then self:setHeight(H + 1) end
    if pt then Pf.part("part: grid rebuild 5 size", pt) end
end

-- Cells and pixels ------------------------------------------------------------
-- A grid is cells of T.cell pixels, row after row - but a bag with compartments
-- (KnoxBagShapes) has each compartment where its row puts it on screen, a narrow
-- gap between them, and the rows of what doesn't fit under them all. Everything
-- that turns a cell into pixels or back goes through these.

-- A three-pixel outer frame, independent of the player's cell lines (2026-12-11).
KnoxGridView.FRAME_OUTSET = 2

local function gridFrame(ui, x, y, w, h, strength, compartment)
    local outset = KnoxGridView.FRAME_OUTSET
    local frameW, frameH = w + 1 + outset * 2, h + 1 + outset * 2
    if ui.previewOnly then
        T.tileFrame(ui, x - outset, y - outset, frameW, frameH, T.color.border, strength, 3)
    elseif compartment then
        T.border(ui, x - outset, y - outset, frameW, frameH, T.color.tileEdge, 0.55 * strength)
        T.tileFrame(ui, x - 1, y - 1, w + 3, h + 3, T.color.line, T.gridLineAlpha() * strength, 2)
    else
        T.tileFrame(ui, x - outset, y - outset, frameW, frameH, T.color.line, T.gridLineAlpha() * strength, 3)
    end
end

function KnoxGridView.drawRectGrid(ui, x, y, w, h, cs, strength, compartment, cellAlpha)
    if w <= 0 or h <= 0 then return end
    T.rect(ui, x, y, w, h, T.color.cell, cellAlpha or T.gridAlpha() * strength)
    local lw, la = T.gridLine(), T.gridLineAlpha() * strength
    local lo = math.floor((lw - 1) / 2)
    local line = T.color.line
    for dx = cs, w - 1, cs do ui:drawRect(x + dx - lo, y, lw, h, la, line.r, line.g, line.b) end
    for dy = cs, h - 1, cs do ui:drawRect(x, y + dy - lo, w, math.min(lw, h - dy + lo), la, line.r, line.g, line.b) end
    gridFrame(ui, x, y, w, h, strength, compartment)
end

--- A bag's compartments, empty, at x,y of `ui` with cells `cs` pixels: each a
--- little grid of its own (the cells, their lines in the player's thickness) in a
--- frame. `clipH`: only that many pixels from the top (a section unrolling);
--- `strength`: how solid (0..1). Shared by the grid, the inventory column's
--- unrolling sections and the hero's bag in the camp (KnoxMenuBag).
function KnoxGridView.drawShape(ui, x, y, shape, cs, clipH, strength, cellAlpha)
    local g = KnoxBagShapes.geometry(shape, cs)
    strength = strength or 1
    cellAlpha = cellAlpha or T.gridAlpha() * strength
    local limit = clipH and (y + clipH) or nil
    if shape.free then
        -- drawn cell by cell (KnoxBagShapes.MASKS): each cell, its lines, and the
        -- compartment's frame along the sides where it ends
        local cols = shape.cols
        local line = T.color.line
        local lw, la = T.gridLine(), T.gridLineAlpha() * strength
        local lo = math.floor((lw - 1) / 2)
        for yy = 0, shape.rows - 1 do
            for xx = 0, cols - 1 do
                local p = shape.mask[yy * cols + xx]
                if p then
                    local px, py = x + g.colX[xx], y + g.rowY[yy]
                    local ph = cs
                    if limit then ph = math.min(cs, limit - py) end
                    if ph > 0 then
                        T.rect(ui, px, py, cs, ph, T.color.cell, cellAlpha)
                        local idx = yy * cols + xx
                        local left = xx == 0 or shape.mask[idx - 1] ~= p
                        local right = xx == cols - 1 or shape.mask[idx + 1] ~= p
                        local top = yy == 0 or shape.mask[idx - cols] ~= p
                        local bottom = ph < cs or yy == shape.rows - 1 or shape.mask[idx + cols] ~= p
                        local fx, fw = px - (left and 2 or 0), cs + (left and 2 or 0) + (right and 3 or 0)
                        local inset = top and 1 or 0
                        if left then ui:drawRect(px - 2, py + inset, 3, ph - inset, la, line.r, line.g, line.b) end
                        if right then ui:drawRect(px + cs, py + inset, 3, ph - inset, la, line.r, line.g, line.b) end
                        if top then
                            ui:drawRect(fx, py - 2, fw, 3, la, line.r, line.g, line.b)
                        else
                            ui:drawRect(px, py - lo, cs, lw, la, line.r, line.g, line.b)
                        end
                        if not left then ui:drawRect(px - lo, py, lw, ph, la, line.r, line.g, line.b) end
                        if bottom then ui:drawRect(fx, py + ph, fw, 3, la, line.r, line.g, line.b) end
                    end
                end
            end
        end
        return
    end
    for p, o in pairs(g.parts) do
        local px, py = x + o.x, y + o.y
        local pw, ph = p.w * cs, p.h * cs
        if limit then ph = math.min(ph, limit - py) end
        KnoxGridView.drawRectGrid(ui, px, py, pw, ph, cs, strength, true, cellAlpha)
    end
end

--- The rows of what didn't fit (x, y, w, h: from line to line): a red tint and a
--- red frame 2 px thick on all four sides, inside its lines.
function KnoxGridView.drawOverflow(ui, x, y, w, h, a)
    local bad = T.color.bad
    ui:drawRect(x, y, w, h, 0.10 * a, bad.r, bad.g, bad.b)
    ui:drawRectBorder(x, y, w + 1, h + 1, 0.9 * a, bad.r, bad.g, bad.b)
    ui:drawRectBorder(x + 1, y + 1, w - 1, h - 1, 0.9 * a, bad.r, bad.g, bad.b)
end

--- The bag's compartments on screen (KnoxBagShapes.geometry), or nil for one grid.
function KnoxGridView:geo()
    local shape = self.layout and self.layout.shape
    return shape and KnoxBagShapes.geometry(shape, T.cell) or nil
end

--- The rows drawn: the layout's - with no limit (KnoxGrid.free), while a held thing over the
--- zone reaches below them, down to its bottom: the grid shows how far it will grow (mockup
--- free_grid.html G1, the author 2026-11-15; set by the drop's highlight, kept for a frame).
function KnoxGridView:shownRows()
    local L = self.layout
    local g = self.growRows
    if g and L.free and g > L.rows and (self.growFrame or -2) >= KnoxGrid.frame - 1 then return g end
    return L.rows
end

--- The grid's size in pixels (without the closing line).
function KnoxGridView:pxSize()
    local cs, L = T.cell, self.layout
    local g = self:geo()
    if not g then return L.cols * cs, self:shownRows() * cs end
    local over = L.rows - (L.baseRows or L.rows)
    return math.max(g.w, g.ovW), (over > 0 and (g.ovY + over * cs) or g.h)
end

-- No limit: the grid grows and shrinks smoothly (the author 2026-11-15: "чтобы сетка расширялась
-- и уменьшалась с анимацией") - its height and the zone's top line ease to the new rows, as
-- long as a thing takes to settle (T.TILE_SETTLE_MS); the bags below follow the height.
local GROW_MS = 160

--- No limit: the height (px) and the zone's top (px) to draw this frame, eased towards `H`
--- and `top`; true while easing. Kept on the view in plain fields (no table each frame).
function KnoxGridView:growPx(H, top)
    if not self.gB or not T.animOn("anim.fold") then
        self.gA, self.gB, self.tA, self.tB, self.gMs = H, H, top, top, 0
        return H, top, false
    end
    local now = getTimestampMs()
    local k = (now - self.gMs) / GROW_MS
    local e = 1
    if k < 1 then local r = 1 - k; e = 1 - r * r * r end
    local h = self.gA + (self.gB - self.gA) * e
    local t = self.tA + (self.tB - self.tA) * e
    if H ~= self.gB or top ~= self.tB then
        self.gA, self.tA, self.gB, self.tB, self.gMs = h, t, H, top, now
    end
    h, t = math.floor(h + 0.5), math.floor(t + 0.5)
    return h, t, h ~= H or t ~= top
end

--- Top-left pixel of cell x,y (nil between a bag's compartments).
function KnoxGridView:cellPx(x, y)
    local cs, L = T.cell, self.layout
    if not L.shape then return x * cs, y * cs end
    return KnoxBagShapes.cellPx(L.shape, cs, x, y, L.baseRows or L.rows)
end

--- The rectangle a w x h block at x,y is drawn in: x, y, w, h (inside its lines),
--- or nil when its corner is between compartments.
function KnoxGridView:blockRect(x, y, w, h)
    local px, py = self:cellPx(x, y)
    if not px then return nil end
    local cs = T.cell
    return px + 1, py + 1, w * cs - 1, h * cs - 1
end

--- The rectangle of a tile.
function KnoxGridView:tileRect(e)
    local w, h = KnoxGrid.dims(e, e.r)
    return self:blockRect(e.x, e.y, w, h)
end

--- The cell under pixel x,y of the grid, or nil (a gap between compartments).
function KnoxGridView:cellAtPx(mx, my)
    local cs, L = T.cell, self.layout
    local g = self:geo()
    if not g then return math.floor(mx / cs), math.floor(my / cs) end
    if my >= g.h then
        -- the rows under them (centred under the compartments, a gap above them)
        if my < g.ovY or mx < g.ovX or mx >= g.ovX + g.ovW then return nil end
        return math.floor((mx - g.ovX) / cs), (L.baseRows or L.rows) + math.floor((my - g.ovY) / cs)
    end
    return KnoxBagShapes.cellAtPx(L.shape, cs, mx, my)
end

--- A place of the layout whose thing is missing: the thing's picture, pale,
--- on a faint plate of its category, so the eye sees what is not there.
function KnoxGridView:drawSilhouette(en, a)
    a = a or 1
    local x, y, pw, ph = self:tileRect(en)
    if not x then return end
    T.rect(self, x, y, pw, ph, T.category[en.c or "misc"] or T.category.misc, 0.35 * a)
    T.border(self, x, y, pw, ph, T.color.tileEdge, 0.6 * a)
    local tex = en.tex and getTexture(en.tex)
    if tex then
        local side = math.floor(math.min(pw, ph) * 0.85)
        self:drawTextureScaledAspect(tex, x + math.floor((pw - side) / 2), y + math.floor((ph - side) / 2), side, side,
            0.22 * a, 0.85, 0.85, 0.85)
    end
end

-- A place waiting for its thing (KnoxHome: taken into a hand, being eaten, ...), as the
-- approved mockup .claude/mockups/home_place.html (the author, 2026-11-07: option C's dashed
-- frame with option A's silhouette): a grey plate, a dashed edge, the thing's icon in grey.
local HELD_PLATE = {r = 0x2a / 255, g = 0x2d / 255, b = 0x2c / 255}
local HELD_DASH = {r = 0x6e / 255, g = 0x73 / 255, b = 0x70 / 255}

--- One side's dashes, `len` px from `at`, `th` thick: each side on its own, starting and
--- ending with a dash so that every corner is closed; what is left over goes to the middle
--- dashes (the critic, 2026-11-07). Dash 4, gap 3 at a cell of 48. (no table: drawn every frame)
local function dashSide(self, at, fixed, len, horizontal, dash, gap, th, c, a)
    local n = math.max(1, math.floor((len + gap) / (dash + gap) + 0.5))
    local ink = len - gap * (n - 1)
    local base = math.floor(ink / n)
    local extra = ink - base * n
    local from = math.floor((n - extra) / 2)
    local p = at
    for i = 0, n - 1 do
        local d = base + ((i >= from and i < from + extra) and 1 or 0)
        if horizontal then
            self:drawRect(p, fixed, d, th, a, c.r, c.g, c.b)
        else
            self:drawRect(fixed, p, th, d, a, c.r, c.g, c.b)
        end
        p = p + d + gap
    end
end

function KnoxGridView:drawHeld(e)
    local x, y, pw, ph = self:tileRect(e)
    if not x then return end
    -- the thing's own picture, as its tile draws it, under a veil of the plate's grey over the
    -- whole place: the plate ends as the mockup's (0.55), the picture faded and greyed with it.
    -- (the grey picture Knox makes - T.greyIcon - came out jagged, a stray dotted square round
    -- it: the author's bench, 2026-11-07; a veil over the picture alone hid the grid line under it)
    T.rect(self, x, y, pw, ph, HELD_PLATE, 0.2)
    local tex = T.itemTexture(e.item)
    if tex then
        local side = math.floor(math.min(pw, ph) * 0.85)
        self:drawTextureScaledAspect(tex, x + math.floor((pw - side) / 2), y + math.floor((ph - side) / 2), side, side, 0.5, 1, 1, 1)
    end
    T.rect(self, x, y, pw, ph, HELD_PLATE, 0.45)
    local k = T.cell / 48
    -- (2 px at 1080p: 1 px was lost - the author's bench, 2026-11-07)
    local th = math.max(1, math.floor(2 * k + 0.5))
    local dash, gap = math.max(2, math.floor(4 * k + 0.5)), math.max(2, math.floor(3 * k + 0.5))
    dashSide(self, x, y, pw, true, dash, gap, th, HELD_DASH, 0.9)
    dashSide(self, x, y + ph - th, pw, true, dash, gap, th, HELD_DASH, 0.9)
    dashSide(self, y, x, ph, false, dash, gap, th, HELD_DASH, 0.9)
    dashSide(self, y, x + pw - th, ph, false, dash, gap, th, HELD_DASH, 0.9)
end

function KnoxGridView:cellUnderMouse()
    local cx, cy = self:cellAtPx(self:getMouseX(), self:getMouseY())
    -- (in a gap between a bag's compartments: no cell - one far outside the grid)
    if not cx then return -100, -100 end
    return cx, cy
end

function KnoxGridView:entityUnderMouse()
    if not self:isMouseOver() then return nil end
    local cx, cy = self:cellUnderMouse()
    local e = self.layout:cellAt(cx, cy)
    if e and (e.ghost or e.reserved) then return nil end   -- a move in progress can't be grabbed
    if e and KnoxSearch and KnoxSearch.isHidden(e.item, e) then return nil end   -- not found yet
    return e, cx, cy
end

--- Top-left cell where the dragged tile would land.
function KnoxGridView:dropCell()
    local cx, cy = self:cellUnderMouse()
    local x, y = cx - KnoxDrag.grabX, cy - KnoxDrag.grabY
    local L = self.layout
    if cx < 0 or cx >= L.cols or cy < 0 or (not L.free and cy >= (L.baseRows or L.rows)) then return x, y end

    -- Keep a tile whose grabbed cell is over the grid inside its side edges.
    -- In a divided bag, use the compartment under the cursor.
    local left, right = 0, L.cols
    if L.shape then
        local part = L.shape.mask[cy * L.cols + cx]
        if not part then return x, y end
        left, right = part.lx, part.lx + part.w
    end
    local w, h = KnoxDrag.dims()
    if L.limit and y >= 0 and y + h == (L.baseRows or L.rows) then
        right = math.min(right, L.limit - (y + h - 1) * L.cols)
    end
    if w <= right - left then x = math.max(left, math.min(x, right - w)) end
    return x, y
end

-- Updates -------------------------------------------------------------------

-- Taking an item in hand or putting clothes on doesn't change the container,
-- so the grid is also rebuilt every so often.
local REBUILD_MS = 250

--- The panel asked for with the mouse on a tile of magazines (the author, 2026-11-05 and
--- 2026-11-06): they are checked from now on, the stripes give way to their level at once.
function KnoxGridView.checkMags(e)
    local K = KnoxMagKnown
    if not K then return end
    local any = false
    for _, it in ipairs(e.items) do
        if not K.is(it) then
            K.mark(it)
            any = true
        end
    end
    if any then e.draw = nil end
end

-- Magazines whose rounds the panel told (Shift) keep them on their tile until the character
-- fires a shot (the author 2026-11-14). Kept in memory only: a load starts with none.
KnoxGridView.magSeen = KnoxGridView.magSeen or {}

--- Have all of this tile's magazines been looked at since the last shot?
function KnoxGridView.magsSeen(e)
    local seen = KnoxGridView.magSeen
    for _, it in ipairs(e.items) do
        if not seen[it] then return false end
    end
    return true
end

--- The panel shows this tile's rounds: its magazines are remembered.
function KnoxGridView.seeMags(e)
    local seen, changed = KnoxGridView.magSeen, false
    for _, it in ipairs(e.items) do
        if not seen[it] then
            seen[it] = true
            changed = true
        end
    end
    if changed then tilesEpoch = tilesEpoch + 1 end
end

--- A shot: what was seen is not known any more.
function KnoxGridView.forgetMags()
    for _ in pairs(KnoxGridView.magSeen) do
        KnoxGridView.magSeen = {}
        tilesEpoch = tilesEpoch + 1
        return
    end
end

local function onSwing(chr, weapon)
    if instanceof(chr, "IsoPlayer") and chr:isLocalPlayer() and weapon and instanceof(weapon, "HandWeapon")
            and weapon:isRanged() then
        KnoxGridView.forgetMags()
    end
end
Events.OnWeaponSwing.Add(onSwing)

--- Rounds in a tile's magazines and what they can hold, while their panel is up.
function KnoxGridView.magRounds(e)
    local n, cap = 0, 0
    for _, it in ipairs(e.items) do
        n = n + it:getCurrentAmmoCount()
        cap = cap + it:getMaxAmmo()
    end
    return n, cap
end

function KnoxGridView:prerender()
    local now = getTimestampMs()
    local over = self.hovered
    if over and over.draw and over.draw.mag and KnoxLoad and KnoxLoad.counting(over.item) and not KnoxDrag.isActive() then
        KnoxGridView.checkMags(over)
    end
    self.prerenderMs = now   -- (the grid is up and built: its bag's meter counts by it, KnoxInventoryPanel)
    -- the middle button has no event of its own: its press is looked for
    local mmb = isMouseButtonDown(2)
    if mmb and not self.mmbWas and self:isMouseOver() and not KnoxDrag.isActive() then
        local e = self:entityUnderMouse()
        local act = e and KnoxControls.actionFor("mouse", KnoxControls.mods() .. "mmb")
        if act then self:doAction(act, e) end
    end
    self.mmbWas = mmb
    -- A grid that takes long to build (a floor of hundreds of things, a big
    -- shelf) is built less often: a change waits a few of its build times, the
    -- look-over without a change waits 40 of them. Built every 250 ms whatever
    -- it cost, such grids took the game down to a few frames a second.
    local since = now - (self.builtMs or 0)
    local cost = self.buildCost or 0
    -- (`bagWait`: a bag's tile in it waited for the bag's own grid - built again at once)
    local changed = self.dirty or self.container:getItems():size() ~= self.layout.itemCount
        or self.epoch ~= KnoxGrid.pendingEpoch or self.layout.bagWait == true
    if (changed and since >= cost * 4) or since > math.max(REBUILD_MS, cost * 40) then
        -- (the detailed counter: why - a change, or the look-over every REBUILD_MS; n= cells)
        local Pf = KnoxPerf
        if Pf and Pf.detail then
            Pf.addPart(changed and "part: grid rebuild, a change" or "part: grid rebuild, look-over", 0,
                self.layout and self.layout.itemCount or 0)
        end
        self:rebuild(not changed)
        local done = getTimestampMs()
        self.buildCost = done - now
        self.builtMs = done
        self.epoch = KnoxGrid.pendingEpoch
    end
end

-- Drawing -------------------------------------------------------------------

-- Search by name (the field in the screen's top bar): what matches gets a sand
-- frame, the rest is dimmed; containers say how many things in them match.

--- The text searched for (lower case), or nil when nothing is.
function KnoxGridView.query()
    local q = KnoxScreen and KnoxScreen.instance and KnoxScreen.search
    if q == nil or q == "" then return nil end
    return q
end

--- Does the thing's name hold the text?
function KnoxGridView.hit(item, q)
    return string.find(T.lower(item:getDisplayName() or ""), q, 1, true) ~= nil
end

--- A tile matches when any of its things does (a stack of keys: one of them).
function KnoxGridView.entityHit(e, q)
    for _, it in ipairs(e.items) do
        if KnoxGridView.hit(it, q) then return true end
    end
    return false
end

-- How far each tile is lit up or dimmed by the search, 0..1, moving towards
-- what it should be over a moment - typing a letter more doesn't snap the
-- grids from one look to another. Kept by item; dropped once at rest with no
-- search on.
local fxOf = {}
local FX_MS = 160          -- time to come on or go off
local fxCount = 0

--- {hit, dim, flashMs} of a tile's thing; `on` = a search is on, `found` = it matches.
function KnoxGridView.searchFx(item, on, found)
    local st = fxOf[item]
    if not st and not on then return nil end   -- nothing searched, nothing going on: no state (and no clock asked, every tile every frame)
    local now = getTimestampMs()
    if not st then
        st = {hit = 0, dim = 0, ms = now}
        fxOf[item] = st
        fxCount = fxCount + 1
    end
    local wantHit = (on and found) and 1 or 0
    local wantDim = (on and not found) and 1 or 0
    local step = math.min(1, (now - st.ms) / FX_MS)
    st.ms = now
    if not T.animOn or T.animOn() then
        st.hit = st.hit + math.max(-step, math.min(step, wantHit - st.hit))
        st.dim = st.dim + math.max(-step, math.min(step, wantDim - st.dim))
    else
        st.hit, st.dim = wantHit, wantDim
    end
    -- (it has just begun to match: the frame flares once)
    if wantHit == 1 and not st.wasHit then st.flashMs = now end
    st.wasHit = wantHit == 1
    if not on and st.hit <= 0 and st.dim <= 0 then
        fxOf[item] = nil
        fxCount = fxCount - 1
        return nil
    end
    -- (a search typed over a huge base: the table is let go of now and then)
    if fxCount > 3000 and not on then fxOf, fxCount = {}, 0 end
    -- eased for the eye (kept on the state: no new table every frame)
    local h, d = st.hit, st.dim
    st.out = st.out or {}
    st.out.hit, st.out.dim, st.out.flashMs = h * h * (3 - 2 * h), d * d * (3 - 2 * d), st.flashMs
    return st.out
end

-- (counted a few times a second, not every frame: a shop has hundreds of things)
local countCache, countQ = {}, nil
local COUNT_MS = 300

--- How many things in the container (and in bags inside it) match - not
--- counting what a search has not found yet.
function KnoxGridView.countIn(container, q)
    if not container or not q then return 0 end
    -- (another text: the counts of the last one go - kept, they held every
    -- container looked at during any search of the game)
    if q ~= countQ then countCache, countQ = {}, q end
    local now = getTimestampMs()
    local c = countCache[container]
    if c and c.q == q and now - c.ms < COUNT_MS then return c.n end
    local n = 0
    local function walk(inv, depth)
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if not (KnoxSearch and KnoxSearch.unseen(it)) then
                if KnoxGridView.hit(it, q) then n = n + 1 end
                if depth < 3 and instanceof(it, "InventoryContainer") and it:getInventory() then walk(it:getInventory(), depth + 1) end
            end
        end
    end
    walk(container, 1)
    countCache[container] = {q = q, ms = now, n = n}
    return n
end

-- A stack just split off lights up for a few seconds, so it's clear where it went.
local FLASH_MS = 5000
KnoxGridView.flash = {}   -- item -> time it stops
KnoxGridView.settle = {}  -- item -> time it came to its place
KnoxGridView.fresh = {}   -- item -> true: come since the screen was last open, not looked at yet
KnoxGridView.lastClicks = {}   -- container -> {ms, mods, type}: the last click on a tile there

function KnoxGridView.flashItems(items)
    local now = getTimestampMs()
    local untilMs = now + FLASH_MS
    for it, stop in pairs(KnoxGridView.flash) do
        if stop <= now then KnoxGridView.flash[it] = nil end   -- ones never drawn again
    end
    for _, it in ipairs(items) do KnoxGridView.flash[it] = untilMs end
    tilesEpoch = tilesEpoch + 1
end

local function drawFlash(ui, e, x, y, w, h)
    local stop = KnoxGridView.flash[e.item]
    if not stop then return end
    local left = stop - getTimestampMs()
    if left <= 0 then
        for _, it in ipairs(e.items) do KnoxGridView.flash[it] = nil end
        return
    end
    -- quick pulses, fading out over the last second
    local fade = math.min(1, left / 1000)
    local p = 0.5 + 0.5 * math.sin(getTimestampMs() / 1000 * math.pi * 3)
    local c = T.color.accent
    ui:drawRect(x, y, w, h, (0.10 + 0.14 * p) * fade, c.r, c.g, c.b)
    T.tileFrame(ui, x, y, w, h, c, (0.55 + 0.45 * p) * fade)
end

--- Has the player read this book / magazine / map, or seen / heard this tape
--- or disc? (as the game's inventory list marks it)
local function checkDone(item, player)
    if item:IsLiterature() and ISInventoryPane.isLiteratureRead(nil, player, item) then return true end
    if item:getMediaData() and (item:hasBeenSeen(player) or item:hasBeenHeard(player)) then return true end
    return instanceof(item, "MapItem") and player:hasReadMap(item)
end

-- answers kept for a second: a bookshop shelf has hundreds of tiles
local doneCache, doneMs = {}, 0
local function isDone(item, player)
    if not player then return false end
    local now = getTimestampMs()
    if now - doneMs > 1000 then doneCache, doneMs = {}, now end
    local v = doneCache[item]
    if v == nil then
        v = checkDone(item, player)
        doneCache[item] = v
    end
    return v
end

-- The favorite's star: a smooth white picture (media/ui/knox_star.png, made by
-- tools\make_star.ps1) drawn in the skin's main colour - not the game's yellow
-- star, and not pixels (both turned down by the author, 2026-10-15).
local starTex = nil

--- A read / watched mark: the tile's top right corner folded down in sand,
--- like a dog-eared page (inside the 2 px frame, flat like the rest).
local function drawDone(ui, x, y, w, alpha)
    local d = math.max(8, math.floor(T.cell / 4))
    local c = T.color.accent
    local right, top = x + w - 2, y + 2
    for i = 0, d - 1 do
        local len = d - i                       -- rows get shorter: a triangle
        ui:drawRect(right - len, top + i, len, 1, 0.9 * alpha, c.r, c.g, c.b)
    end
end

--- What a tile shows that changes slowly - its category's color, cooking,
--- wear, uses or liquid, freshness, read, locked: asked of the game once per
--- grid build (a tile is a new table each build) instead of every frame. A
--- floor of 270 things drew ~60 tiles with some 30 calls into the game each,
--- every frame: 180 FPS fell to 130 (the author's test, 2026-10-15).
-- Shared with Viewpoint's visible item tiles (author 2026-12-30).
function KnoxGridView.itemAppearance(d, item, items)
    d.cat = T.category[T.categoryOf(item)]
    d.cookBase, d.cookBar, d.cookFrac = T.cookState(item)
    d.frozen = d.cookBar == T.COOK_BLUE
    d.heat, d.heatK = T.heatState(item)   -- a pot of water on the stove: red as it heats
    -- (frozen, cooking, hot: the category's colour itself takes the tint, so its glow does too -
    -- a tint laid over the tile flattened the glow; the author 2026-11-14)
    if d.cookBase then d.cat = T.tintCat(d.cat, d.cookBase, 0.22) end
    if d.heat then d.cat = T.tintCat(d.cat, d.heat, 0.6 * d.heatK) end
    d.cookBase = nil
    d.broken = item:isBroken()
    d.gun = instanceof(item, "HandWeapon")   -- (its parts: gunParts)
    -- how high its colour is filled (T.tileFill, condition_v3, the author, 2026-10-31):
    -- a stack of batteries, tape...: what is left in all of them together
    local kind = T.levelKind(item)
    d.mag = kind == "m"
    if kind == "u" and items and not d.broken then
        local sum = 0
        for _, it in ipairs(items) do sum = sum + it:getCurrentUsesFloat() end
        d.level = sum / math.max(1, #items)
    elseif kind == "m" and items and #items > 1 then
        -- a stack of magazines: what is left in all of them, stripes if any is not checked
        local sum = 0
        for _, it in ipairs(items) do
            local l = T.magLevel(it)
            if l == T.LEVEL_UNKNOWN then sum = nil break end
            sum = sum + l
        end
        d.level = sum and sum / #items or T.LEVEL_UNKNOWN
    else
        d.level = T.itemLevel(item, kind)
    end
end

function KnoxGridView:tileInfo(e)
    local d = e.draw
    if d then return d end
    local item = e.item
    d = {}
    KnoxGridView.itemAppearance(d, item, e.items)
    -- the icon: as ISInventoryItem.renderItemIcon draws it (a thing with a liquid
    -- mask is drawn opaque, whatever the tile's fade)
    d.hasTex = item:getTex() ~= nil
    local wi = item:getWorldItem()
    local fc = item:getFluidContainer() or (instanceof(wi, "IsoWorldInventoryObject") and wi:getFluidContainer())
    d.iconOpaque = fc and (item:getTextureFluidMask() or item:getTextureColorMask()) and true or false
    d.mixed = not e.ghost and #e.items > 1 and #KnoxGridView.kindsOf(e) > 1
    d.done = isDone(item, self:player())
    -- the game's Favorite mark (its context menu): a star in the corner, as the
    -- game's own inventory shows it (it showed nothing: Sharp, 2026-10-15)
    if KnoxCrossed and KnoxCrossed.mode then KnoxCrossed.tile(d, item, e, self.layout) end
    d.fav = item:isFavorite() == true
    d.locked = not e.ghost and KnoxActions.isLocked(e)
    if instanceof(item, "Food") then
        if item:isRotten() then d.freshColor = T.color.bad
        elseif not item:isFresh() and item:getOffAgeMax() < 1000000000 then d.freshColor = T.color.warn end
    end
    e.draw = d
    return d
end

-- Stacks of the character's own that a thing could join -----------------------------
-- The mouse on a thing lying around (in the surroundings, a bag window, the
-- Found window) or a thing held: the character's stacks of its kind light up,
-- green while there is room in them, red when they are full (the author's
-- wish, 2026-10-15). Things that don't stack show nothing.

local probeMs, probeE = -1, nil

--- The tile whose kind is looked for this frame, or nil.
function KnoxGridView.probe()
    local now = getTimestampMs()
    if now == probeMs then return probeE end
    probeMs, probeE = now, nil
    local e = KnoxDrag.entity
    if not e then
        for _, v in ipairs(KnoxActions.lootViews()) do
            if v.hovered and v:getIsVisible() then e = v.hovered end
        end
        if not e then
            for _, v in ipairs(KnoxActions.windowViews()) do
                if v.hovered and v:getIsVisible() and not v:isMine() then e = v.hovered end
            end
        end
        local fw = KnoxFoundWindow and KnoxFoundWindow.instance
        if not e and fw and fw.hoverTile and not fw.hoverMine then e = fw.hoverTile end
    end
    if e and not e.ghost and KnoxGrid.isStackable(e.item) then probeE = e end
    return probeE
end

--- Does this grid lie on the character (pockets, a worn or carried bag)?
function KnoxGridView:isMine()
    local p = self:player()
    return KnoxGrid.onCharacter(self.container, p)
end

function KnoxGridView:drawStackHints(top, bottom)
    -- The enclosing bag stays visible even when its matching stack is
    -- several windows deep (author 2026-12-30).
    local lit = KnoxActions.quickLit and KnoxActions.quickLit()
    if lit and not self.previewOnly then
        for _, e in ipairs(self.layout.placed) do
            if lit[e.item] and not e.ghost and not e.reserved and e.y < bottom then
                local x, y, w, h = self:tileRect(e)
                if x then T.target(self, x, y, w, h, T.color.ok, 1, 3) end
            end
        end
    end
    local probe = KnoxGridView.probe()
    if not probe or not self:isMine() then return end
    local ft = probe.item:getFullType()
    for _, e in ipairs(self.layout.placed) do
        if not e.ghost and not e.reserved and not e.overflow and e.item ~= probe.item and e.y < bottom
                and e.item:getFullType() == ft and KnoxGrid.isStackable(e.item) then
            local _, h = KnoxGrid.dims(e, e.r)
            local x, y, pw, ph = self:tileRect(e)
            if e.y + h > top and x then
                -- Same mark as the tile. Do not rescan its stack every frame.
                local locked = e.draw and e.draw.locked
                if locked == nil then locked = KnoxActions.isLocked(e) end
                local room = locked and 0 or KnoxGrid.mergeRoom(probe, e)
                local c = room > 0 and T.color.ok or T.color.bad
                self:drawRect(x, y, pw, ph, 0.18, c.r, c.g, c.b)
                T.tileFrame(self, x, y, pw, ph, c, 1, 3)
            end
        end
    end
end

-- The tile under the mouse rises a little, with a small hop as the mouse comes
-- onto it, and settles back when it leaves (the author's wish, 2026-10-15).
-- item -> {k = 0..1 how far up, want, ms, hop = when it was hovered, view}
KnoxGridView.lift = {}
local lifts = KnoxGridView.lift
local LIFT_MS = 110      -- up or down
local HOP_MS = 200       -- the hop over the rise

function KnoxGridView:updateLift()
    local now = getTimestampMs()
    local animOn = not T.animOn or T.animOn()
    local h = self.hovered
    local hov = (animOn and h and not h.ghost and not KnoxDrag.isActive()
        and not KnoxSelect.band and not (self.band and self.band.active)) and h.item or nil
    if hov then
        local st = lifts[hov]
        if not st then
            st = {k = 0, ms = now, view = self}
            lifts[hov] = st
            tilesEpoch = tilesEpoch + 1   -- (a grid showing the same container lifts it too)
        end
        if st.want ~= 1 then
            st.want = 1
            st.hop = now
        end
    end
    for item, st in pairs(lifts) do
        if st.view == self then
            if item ~= hov then st.want = 0 end
            local step = math.min(100, now - st.ms) / LIFT_MS
            st.ms = now
            if st.k < st.want then st.k = math.min(st.want, st.k + step) else st.k = math.max(st.want, st.k - step) end
            if st.k <= 0 and st.want == 0 then lifts[item] = nil end
        end
    end
end

--- How many pixels the tile of `item` is lifted right now (0: it lies flat).
function KnoxGridView.liftPx(item)
    local st = lifts[item]
    if not st then return 0 end
    -- (its grid is gone or hidden: nothing brings it down any more)
    if getTimestampMs() - st.ms > 300 then
        lifts[item] = nil
        return 0
    end
    local k = st.k * st.k * (3 - 2 * st.k)
    local hop = 0
    if st.want == 1 and st.hop then
        local t = (getTimestampMs() - st.hop) / HOP_MS
        if t < 1 then hop = 0.7 * math.sin(math.pi * t) end
    end
    return math.floor(math.max(2, T.cell * 0.05) * (k + hop) + 0.5)
end

-- A gun's parts on its tile (weapon_parts.html variant A, the author 2026-11-14): small cells
-- in its top left corner, down a standing gun, along a lying one; the mouse on a cell shows
-- that part's tooltip, a click takes it off.
KnoxGridView.partsEpoch = KnoxGridView.partsEpoch or 0
local PARTS_RECHECK_MS = 1000   -- (a part put on or off by another mod, or the server)
-- B42 keeps even "weak" keys. Drop the dimensions with the screen, and bound a long
-- look at custom weapons while keeping one measurement per texture (audit 2026-12-30).
local partInk, inkCount = {}, 0
function KnoxGridView.releasePartIcons()
    if inkCount > 0 then partInk, inkCount = {}, 0 end
end

--- The parts on the tile's gun (a Lua list, kept in its draw info), or nil.
local function gunParts(d, item)
    if not d.gun then return nil end
    local now = getTimestampMs()
    if d.partsAt == KnoxGridView.partsEpoch and now - d.partsMs < PARTS_RECHECK_MS then return d.parts end
    d.partsAt, d.partsMs = KnoxGridView.partsEpoch, now
    local list = item:getAllWeaponParts()
    local n = list and list:size() or 0
    if n == 0 then
        d.parts = nil
        return nil
    end
    local t = d.parts or {}
    for i = 1, n do t[i] = list:get(i - 1) end
    for i = n + 1, #t do t[i] = nil end
    d.parts = t
    return t
end

--- The cells' size, their distance from the tile's edge and between them (16, 4, 2 at 48).
local function partGeo()
    local k = T.cell / 48
    return math.max(12, math.floor(16 * k + 0.5)), math.max(2, math.floor(4 * k + 0.5)), math.max(1, math.floor(2 * k + 0.5))
end

--- Which of the tile's part cells (1..) is under the mouse, from where they were drawn; or nil.
local function partIndex(view, d)
    if not d.pN or d.pN == 0 or KnoxDrag.isActive() then return nil end
    local along, across = view:getMouseY() - d.pY, view:getMouseX() - d.pX
    if not d.pVert then along, across = across, along end
    if along < 0 or across < 0 or across >= d.pM then return nil end
    local i = math.floor(along / d.pStep)
    if i >= d.pN or along - i * d.pStep >= d.pM then return nil end
    return i + 1
end

--- Draw the parts' cells on a tile lying at x, y (lifted as it is); where they went is kept
--- in its draw info for the mouse (no table made: drawn every frame). The cell under the
--- mouse lights up as a tile does (the author 2026-11-14).
local function drawParts(ui, d, x, y, pw, ph, a)
    local parts = d.parts
    local hot = parts and ((d.slotOver and partIndex(ui, d))
        or (ui.hovered and ui.hovered.draw == d and partIndex(ui, d)))
    d.pN = 0
    if not parts then return end
    local m, off, gap = partGeo()
    local vertical = ph > pw
    local room = (vertical and ph or pw) - off * 2
    local n = math.min(#parts, math.floor((room + gap) / (m + gap)))
    d.pN, d.pX, d.pY, d.pM, d.pStep, d.pVert = n, x + off, y + off, m, m + gap, vertical
    local plate = T.COUNT_PLATE
    for i = 1, n do
        local cx = vertical and x + off or x + off + (i - 1) * (m + gap)
        local cy = vertical and y + off + (i - 1) * (m + gap) or y + off
        ui:drawRect(cx, cy, m, m, a, plate.r, plate.g, plate.b)
        local fr = i == hot and T.color.tileHover or T.color.tileFrame
        if i == hot then ui:drawRect(cx, cy, m, m, 0.06 * a, 1, 1, 1) end
        ui:drawRectBorder(cx, cy, m, m, a, fr.r, fr.g, fr.b)
        local tex = T.itemTexture(parts[i])
        if tex then
            -- (the picture's visible pixels in the middle of the cell, not its whole file: a
            -- laser's is only in its lower half - the critic 2026-11-14)
            local ink = partInk[tex]
            if not ink then
                if inkCount >= 512 then KnoxGridView.releasePartIcons() end
                ink = {w = tex:getWidth(), h = tex:getHeight(), size = math.max(tex:getWidthOrig(), tex:getHeightOrig(), 1)}
                partInk[tex] = ink
                inkCount = inkCount + 1
            end
            local s = (m - 2) / ink.size
            local iw, ih = math.max(1, math.floor(ink.w * s + 0.5)), math.max(1, math.floor(ink.h * s + 0.5))
            ui:drawTextureScaled(tex, cx + 1 + math.floor((m - 2 - iw) / 2), cy + 1 + math.floor((m - 2 - ih) / 2), iw, ih, a)
        end
    end
end

--- A gun's parts in a body slot (the back, a hand, both hands - the author 2026-11-14: "в этих
--- же слотах не отображаются надетые модификации"): the same cells along its bottom left
--- corner (the top left has the slot's name). `d`: the slot's own draw info, kept by it.
function KnoxGridView.slotParts(ui, d, item, x, y, w, h, a)
    if d.item ~= item then
        d.item, d.parts, d.partsAt, d.pN = item, nil, nil, 0
        d.gun = item ~= nil and instanceof(item, "HandWeapon")
    end
    if not d.gun then return end
    gunParts(d, item)
    d.slotOver = ui:isMouseOver()
    local m, off = partGeo()
    drawParts(ui, d, x, y + h - m - off * 2, w, m + off * 2, a)
end

--- The part whose cell is under the mouse in a body slot (KnoxGridView.slotParts' `d`), or nil:
--- its tooltip, its cell lit, a click takes it off - as on a tile (the author 2026-11-14).
function KnoxGridView.slotPartAt(ui, d)
    if not d or not d.gun or not ui:isMouseOver() then return nil end
    local i = partIndex(ui, d)
    return i and d.parts and d.parts[i] or nil
end

--- The part whose cell is under the mouse (the hovered tile's), and its gun; or nil.
function KnoxGridView:partUnderMouse()
    local e = self.hovered
    local d = e and not e.ghost and e.draw
    local i = d and partIndex(self, d)
    local part = i and d.parts and d.parts[i]
    if not part then return nil end
    return part, e.item
end

--- Take the part directly off its gun.
function KnoxGridView:removePart(part, weapon)
    KnoxGridView.takePartOff(self:player(), part, weapon)
end

-- a part put on or taken off: the tiles look again (the action's end, as the game runs it)
local function partsChanged()
    KnoxGridView.partsEpoch = KnoxGridView.partsEpoch + 1
    tilesEpoch = tilesEpoch + 1
end
KnoxGridView.partsChanged = partsChanged   -- (the news post's live guns put parts on and off themselves: KnoxNewsLive)
for _, cls in ipairs({ISUpgradeWeapon, ISRemoveWeaponUpgrade}) do
    if cls and cls.complete and not cls.knoxPartsHooked then
        cls.knoxPartsHooked = true
        local complete = cls.complete
        cls.complete = function(self, ...)
            local r = complete(self, ...)
            partsChanged()
            return r
        end
    end
end

-- Parts on and off at once (the author 2026-11-14: "ставились и снимались мгновенно, не
-- требуя каких-либо временных затрат"): no timed action, no screwdriver taken, the gun not
-- carried to the pockets - the end of the game's own actions (ISUpgradeWeapon:complete,
-- ISRemoveWeaponUpgrade:complete), done here. The part taken off goes to the main inventory,
-- as there.
local function viewsDirty()
    partsChanged()
    -- Detaching is instant, so no timed action wakes the return to a
    -- carried bag if the inventory closes before the next grid rebuild.
    if KnoxHome and KnoxHome.poke then KnoxHome.poke() end
    for _, v in ipairs(KnoxActions and KnoxActions.allViews() or {}) do v:markDirty() end
    ISInventoryPage.renderDirty = true
end
KnoxGridView.weaponPartsChanged = viewsDirty

--- Take the part off its gun, now.
function KnoxGridView.takePartOff(player, part, weapon)
    if not KnoxWeaponParts.request(player, weapon, part, true) then return false end
    if not isClient() then viewsDirty() end
    return true
end

--- Put the part on the gun, now (from wherever on the character it lies).
function KnoxGridView.putPartOn(player, weapon, part)
    if not KnoxWeaponParts.request(player, weapon, part, false) then return false end
    if not isClient() then viewsDirty() end
    return true
end

--- Nothing is happening to this tile this frame (not hovered, picked, searched,
--- settling, flashing, in use, its window open...): the Java part may draw it
--- (knoxDrawTiles), exactly as drawTile would. Only Lua tables are looked at here.
function KnoxGridView:isQuiet(e)
    local item = e.item
    if self.hovered == e or lifts[item] then return false end
    if KnoxGridView.settle[item] or KnoxGridView.flash[item] or KnoxGridView.fresh[item] then return false end
    if KnoxGridView.query() or fxOf[item] then return false end
    if KnoxSearch and KnoxSearch.on() and KnoxSearch.stateOf(item, e) then return false end
    if KnoxDrag.entity and KnoxGridView.isDragged(e) then return false end
    if KnoxSelect.isSelected(e) then return false end
    if KnoxContextMenu and KnoxContextMenu.isTarget(item) then return false end
    if KnoxThread.isOpenFor(item) then return false end
    if KnoxSlotPicker and KnoxSlotPicker.isOffered(item) then return false end
    if KnoxLoad and KnoxLoad.shown[item] then return false end   -- (lit up, or fading out)
    if KnoxLoad and KnoxLoad.opened == item then return false end   -- (its rounds told, its panel up)
    if KnoxGrid.useOf(e.items) then return false end
    -- (a favorite's star, the heat tint and a frozen tile's blue frame are drawn
    -- here, not by the Java part: the frame showed only under the mouse - 2026-10-18)
    -- (a broken thing's grey icon and a magazine's stripes too: few, and not worth the Java part's time)
    local d = self:tileInfo(e)
    if d.crossed or d.fav or d.heat or d.frozen or d.broken or d.level == T.LEVEL_UNKNOWN then return false end
    if d.mag and KnoxGridView.magsSeen(e) then return false end   -- (its rounds on a plate: drawn here)
    if gunParts(d, item) then return false end   -- (its parts' cells: drawn here)
    return true
end

function KnoxGridView:drawTile(e, alpha)
    local cs = T.cell
    local x, y, pw, ph = self:tileRect(e)
    if not x then return end
    local item = e.item
    -- a container being searched: what is not found yet is not shown, what is
    -- being found is a plate filling up (see KnoxSearch)
    if KnoxSearch and not e.ghost then
        local st, frac = KnoxSearch.stateOf(item, e)
        if st == "current" then KnoxSearch.drawCurrent(self, x, y, pw, ph, frac, 1, 3) end
        if st then return end
    end
    -- just come to this place: it drops into it from a little above, fading in
    local came = KnoxGridView.settle[item]
    if came and not e.ghost then
        local t = T.anim((getTimestampMs() - came) / T.TILE_SETTLE_MS, settleMode[item] or "anim.settle")
        if t < 0 then return end          -- (its turn hasn't come: a grid opening row by row)
        if t >= 1 then
            KnoxGridView.settle[item], settleMode[item] = nil, nil
        else
            local dy, opacity = T.tileSettle(t, cs)
            y = y - dy
            alpha = alpha * opacity
        end
    end
    -- a search by name is on: what is not looked for dims, what is lights up
    -- (both over a moment, as the text is typed: see KnoxGridView.searchFx)
    local q = not e.ghost and KnoxGridView.query()
    local found = q and KnoxGridView.entityHit(e, q)
    local sfx = not e.ghost and KnoxGridView.searchFx(item, q ~= nil and q ~= false, found)
    if sfx then alpha = alpha * (1 - 0.78 * sfx.dim) end
    local hovered = self.hovered == e and not KnoxDrag.isActive()
    local d = self:tileInfo(e)
    -- lifted under the mouse: a soft shadow where it lies, the tile above it
    local lp = not e.ghost and KnoxGridView.liftPx(item) or 0
    if lp > 0 then
        self:drawRect(x + 2, y + 3, pw - 2, ph - 2, 0.35 * alpha, 0, 0, 0)
        y = y - lp
    end
    -- never above the grid's top edge: lifted or settling, a tile of the first row
    -- went over the bag's header (the author, 2026-10-19)
    if y < 0 then y = 0 end

    T.tileFill(self, x, y, pw, ph, d.level, d.crossed and KnoxCrossed.color or d.cat, alpha)
    -- (food frozen, cooking, done, burning; hot or cold: in d.cat itself - tileInfo)
    if d.cookBar then
        local fh = math.floor(ph * d.cookFrac + 0.5)
        if fh > 0 then
            local b = d.cookBar
            self:drawRect(x, y + ph - fh, pw, fh, 0.5 * alpha, b.r, b.g, b.b)
            self:drawRect(x, y + ph - fh, pw, math.min(2, fh), 0.95 * alpha, b.r, b.g, b.b)
        end
    end
    if hovered then self:drawRect(x, y, pw, ph, 0.06 * alpha, 1, 1, 1) end
    -- (the frame's colour, for the count's plate that goes on from it - the author 2026-11-13)
    local frameC = T.color.tileFrame
    local contextTarget = not e.ghost and KnoxContextMenu and KnoxContextMenu.isTarget(item)
    if e.ghost and not e.from then
        -- being moved (the faded copy where it was): a sand frame, not faded with
        -- it, so the eye finds what is on its way (the author's wish, 2026-10-15).
        -- (`from`: a tile fading out where a thing has just gone - not this)
        T.tileFrame(self, x, y, pw, ph, T.color.accent, 0.9, 3)
        frameC = T.color.accent
    elseif contextTarget then
        KnoxContextMenu.drawTarget(self, x, y, pw, ph, 3)
    elseif not e.ghost and KnoxThread.isOpenFor(item) then
        T.itemWindowHighlight(self, x, y, pw, ph, KnoxThread.FRAME)
        frameC = T.color.accent
    elseif KnoxSelect.isSelected(e) and not e.ghost then
        T.tileFrame(self, x, y, pw, ph, T.color.accent, alpha, 3)
        frameC = T.color.accent
    elseif e.overflow then
        T.tileFrame(self, x, y, pw, ph, T.color.bad, alpha)   -- doesn't fit the grid: take it out
        frameC = T.color.bad
    elseif d.frozen then
        frameC = hovered and T.FROZEN_HOVER or T.FROZEN_FRAME
        T.tileFrame(self, x, y, pw, ph, frameC, alpha, hovered and 3 or 2)
    else
        frameC = hovered and T.color.tileHover or T.color.tileFrame
        T.tileFrame(self, x, y, pw, ph, frameC, alpha, hovered and 3 or 2)
    end

    -- icon: square, centered in the tile (no name: it is in the tooltip)
    local side = math.floor(math.min(pw, ph) * 0.85)
    -- being moved: the thing trembles in its steady frame, as if being taken in
    -- hand - a small uneven shake of its own for each thing, so several moves
    -- don't shake in step (the author's wish, 2026-10-15)
    local jx, jy = 0, 0
    if e.ghost and not e.from and (not T.animOn or T.animOn()) then
        jx, jy = T.itemShake(getTimestampMs(), e.x or 0, e.y or 0)
    end
    -- a count shown (magazines with their panel: rounds in them / what they can hold - the author,
    -- 2026-11-05; by the key's press, and on with the mouse on the panel, 2026-11-06):
    -- the picture a little up over its plate (the author 2026-11-13)
    local magShown = d.mag and KnoxLoad and ((hovered and KnoxLoad.panelFor == item) or KnoxLoad.opened == item)
    if magShown then
        KnoxGridView.seeMags(e)
    elseif d.mag and not e.ghost and KnoxGridView.magsSeen(e) then
        magShown = true   -- (looked at since the last shot: still told - the author 2026-11-14)
    end
    if magShown or #e.items > 1 then jy = jy - T.countLift(cs) end
    -- (what ISInventoryItem.renderItemIcon does, with its questions to the game asked once: tileInfo)
    if d.hasTex then
        local ix, iy = x + math.floor((pw - side) / 2) + jx, y + math.floor((ph - side) / 2) + jy
        if d.broken then
            T.brokenIcon(self, item, ix, iy, side, alpha)
        elseif d.iconOpaque and e.from then
            -- fading out where it has just gone from: a thing with a liquid mask
            -- (a water bottle) can't be drawn faded with its liquid, and stood
            -- whole on a vanishing tile - a bare icon left behind for a moment
            -- (the author's test, 2026-10-15). Its plain picture fades with the tile.
            self:drawTextureScaledAspect(T.itemTexture(item), ix, iy, side, side, alpha, 1, 1, 1)
        else
            self.javaObject:DrawItemIcon(item, ix, iy, d.iconOpaque and 1.0 or alpha, side, side)
        end
    end

    -- the gun's parts in small cells in its corner (weapon_parts.html A, the author 2026-11-14)
    if d.gun then
        gunParts(d, item)
        drawParts(self, d, x, y, pw, ph, alpha)
    end

    -- a stack's count on its plate in the corner (stack_count.html R2, the author 2026-11-13)
    if magShown then
        local n, cap = KnoxGridView.magRounds(e)
        T.tileCount(self, x, y, pw, ph, tostring(n), tostring(cap), n > 0 and T.color.bright or T.color.bad, frameC, alpha)
    elseif #e.items > 1 then
        -- (in sand: not all alike - the mouse on it shows them one by one)
        T.tileCount(self, x, y, pw, ph, tostring(#e.items), nil, d.mixed and T.color.accent or T.color.bright, frameC, alpha)
    end


    -- Crossed: keep the mark on the right, with the favorite to its left (author, 2026-12-27).
    local crossSpace = 0
    if d.crossed and not e.ghost then
        local n = math.max(12, math.floor(cs * 0.30 + 0.5))
        local pad = math.max(2, math.floor(cs * 0.055))
        KnoxCrossed.draw(self, x + pw - n - 3 - pad, y + 3 + pad, n, alpha)
        crossSpace = n + pad + 2
    end
    -- read / watched already
    if d.done then drawDone(self, x, y, pw, alpha) end
    -- the game's favorite: a star in the top right corner (left of the read mark),
    -- drawn as the padlock is - pixels of the skin's main colour, not the game's
    -- yellow picture (the author, 2026-10-15)
    if d.fav then
        starTex = starTex or getTexture("media/ui/knox_star.png")
        if starTex then
            local s = math.max(12, math.floor(cs * 0.27))
            local sx = x + pw - s - 4 - crossSpace - (d.done and math.max(8, math.floor(cs / 4)) or 0)
            local c = T.color.accent
            self:drawTextureScaledAspect(starTex, sx, y + 4, s, s, alpha, c.r, c.g, c.b)
        end
    end
    -- come since the screen was last open and not looked at yet: a sand dot in
    -- the bottom left corner, until the mouse has been on the tile
    if not e.ghost and KnoxGridView.fresh[item] then
        local c = T.color.accent
        local d = math.max(6, math.floor(cs / 7))
        self:drawRect(x + 4, y + ph - d - 6, d, d, alpha, c.r, c.g, c.b)
    end
    -- locked: a small sand padlock in the top left corner
    if d.locked then
        local c = T.color.accent
        local u = math.max(2, math.floor(cs / 22 + 0.5))
        local lx, ly = x + 4, y + 4
        self:drawRect(lx + u, ly, u * 3, u, alpha, c.r, c.g, c.b)
        self:drawRect(lx + u, ly, u, u * 2, alpha, c.r, c.g, c.b)
        self:drawRect(lx + u * 3, ly, u, u * 2, alpha, c.r, c.g, c.b)
        self:drawRect(lx, ly + u * 2, u * 5, u * 3, alpha, c.r, c.g, c.b)
    end

    -- looked for by name: a warm sand light over the tile and a sand frame,
    -- coming on smoothly; the moment it starts to match, the frame flares once
    if sfx and sfx.hit > 0.01 then
        local c = T.color.accent
        local h = sfx.hit
        self:drawRect(x, y, pw, ph, 0.10 * h * alpha, c.r, c.g, c.b)
        T.tileFrame(self, x, y, pw, ph, c, h * alpha)
        local fl = sfx.flashMs and (getTimestampMs() - sfx.flashMs) / 450 or 1
        if fl < 1 then
            local k = (1 - fl) * (1 - fl)
            -- (a second, brighter frame inside the first, and a light wash, fading)
            T.border(self, x + 2, y + 2, pw - 4, ph - 4, T.color.bright, 0.8 * k * alpha)
            self:drawRect(x, y, pw, ph, 0.16 * k * alpha, c.r, c.g, c.b)
        end
    end
    -- offered by the quick pick panel of a hovered empty slot; pointed at from a
    -- cell of the magazine / battery panel: the sand frame of the panel's own
    -- cell (the author, 2026-10-30)
    if not e.ghost and KnoxSlotPicker and KnoxSlotPicker.isOffered(item) then
        local p = KnoxSlotPicker.instance
        if p.load or p.battery then
            T.tileFrame(self, x, y, pw, ph, T.color.accent, KnoxSlotPicker.offerA)
        else
            T.target(self, x, y, pw, ph, KnoxSlotPicker.offerColor, KnoxSlotPicker.offerA, 3)
        end
    -- fits the magazine, gun, rounds, part or flashlight under the mouse (KnoxLoad:
    -- the bright T.fits, fading in and out, 2026-10-30)
    elseif not e.ghost and KnoxLoad and KnoxLoad.litA > 0 and KnoxLoad.shown[item] then
        T.fits(self, x, y, pw, ph, KnoxLoad.litA, 3)
    end
    if not e.ghost then drawFlash(self, e, x, y, pw, ph) end

    -- an action using the item (eating, bandaging, reading...): fills up like a move
    if not e.ghost then
        local use = KnoxGrid.useOf(e.items)
        if use then T.inUse(self, x, y, pw, ph, use) end
    end

    -- food freshness dot
    local fc = d.freshColor
    if fc then
        local s = math.max(4, math.floor(cs / 10))
        self:drawRect(x + 3, y + 3, s, s, alpha, fc.r, fc.g, fc.b)
    end
end

--- The grid's rows that are on the screen and inside the element holding it:
--- first row, the row after the last.
function KnoxGridView:visibleRows()
    -- (a bag with compartments: a few dozen cells - all of it; its rows on screen
    -- don't follow its cells' rows)
    if self.layout and self.layout.shape then return 0, self.layout.rows end
    local cs = T.cell
    local ay = self:getAbsoluteY()
    local y0, y1 = 0, getCore():getScreenHeight()
    local holder = self.parent
    if holder then
        local py = holder:getAbsoluteY()
        y0, y1 = math.max(y0, py), math.min(y1, py + holder:getHeight())
    end
    return math.floor((y0 - ay) / cs), math.ceil((y1 - ay) / cs)
end

--- The dark laid over a grid the dragged thing has no place in at all (set by
--- KnoxInventoryPanel:drawNoRoom): on its own cells and compartments, lines and
--- frames - not a box from the column's edge, which missed a bag's side pockets
--- and darkened the empty room beside a narrow grid (the author, 2026-10-20).
function KnoxGridView:drawNoRoomMask()
    local cs, L = T.cell, self.layout
    local function dim(x, y, w, h) self:drawRect(x, y, w, h, 0.55, 0.03, 0.03, 0.03) end
    local g = self:geo()
    if not g then
        local w, h = self:pxSize()
        dim(-2, -2, w + 5, h + 5)
        return
    end
    local shape = L.shape
    if shape.free then
        -- cell by cell, each with its line on the left and top; the compartment's
        -- last line and frame on its right and bottom
        local cols = shape.cols
        for yy = 0, shape.rows - 1 do
            for xx = 0, cols - 1 do
                local p = shape.mask[yy * cols + xx]
                if p then
                    local right = xx + 1 >= cols or shape.mask[yy * cols + xx + 1] ~= p
                    local below = yy + 1 >= shape.rows or shape.mask[(yy + 1) * cols + xx] ~= p
                    local left = xx == 0 or shape.mask[yy * cols + xx - 1] ~= p
                    local above = yy == 0 or shape.mask[(yy - 1) * cols + xx] ~= p
                    local x0, y0 = g.colX[xx] - (left and 2 or 0), g.rowY[yy] - (above and 2 or 0)
                    local x1, y1 = g.colX[xx] + cs + (right and 3 or 0), g.rowY[yy] + cs + (below and 3 or 0)
                    dim(x0, y0, x1 - x0, y1 - y0)
                end
            end
        end
    else
        for p, o in pairs(g.parts) do dim(o.x - 2, o.y - 2, p.w * cs + 5, p.h * cs + 5) end
    end
    local base = L.baseRows or L.rows
    if L.rows > base then dim(g.ovX - 2, g.ovY - 2, g.ovW + 5, (L.rows - base) * cs + 5) end
end

-- Ready lists of the grids (the inventory's FPS, stage 3 - the author, 2026-10-29): a
-- grid's cells and its quiet tiles are drawn by Java from a list (T.listDraw). Grids
-- come and go - a bag window, the loot panel's grid made anew for each container -
-- and Java keeps every list it is given: they come from a pool, a grid keeping its
-- own and taking the one left longest ago when it has none.
local LIST_POOL = 64
local listPool = {}

local function gridList(self, field)
    local L = self[field]
    local f = KnoxGrid.frame
    if L and L.owner == self then
        L.used = f
        return L
    end
    local best = nil
    if #listPool < LIST_POOL then
        best = T.newList()
        listPool[#listPool + 1] = best
    else
        for i = 1, LIST_POOL do
            local c = listPool[i]
            if c.used < f - 1 and (not best or c.used < best.used) then best = c end
        end
        -- (more grids on the screen than lists: this one is drawn by Lua)
        if not best then return nil end
    end
    T.liveLists[best] = true   -- even an empty view may borrow a list without recording
    best.owner, best.used = self, f
    self[field] = best
    return best
end

-- The things whose bag or inspect window is open (their tiles get a sand frame):
-- when they change, the lists of quiet tiles are written anew.
local winSeen, winN = {}, 0

local function seeWindows(list, n)
    for i = 1, #list do
        n = n + 1
        local it = list[i].item
        if winSeen[n] ~= it then
            winSeen[n] = it
            tilesEpoch = tilesEpoch + 1
        end
    end
    return n
end

local function checkWindows()
    local n = 0
    if KnoxContainerWindow and KnoxContainerWindow.list then n = seeWindows(KnoxContainerWindow.list, n) end
    if KnoxInspectWindow and KnoxInspectWindow.list then n = seeWindows(KnoxInspectWindow.list, n) end
    if n ~= winN then
        for i = n + 1, winN do winSeen[i] = nil end
        winN = n
        tilesEpoch = tilesEpoch + 1
    end
end

--- Nothing is going on that a tile's own check (isQuiet) sees only tile by tile:
--- nothing held, no search by name, no container being searched, no menu, pick
--- panel, split, fluid or alarm window up, nothing in use, no selection frame being
--- drawn - and the lists are on. Then a tile found quiet stays so until the grid is
--- built again, the mouse goes to another tile, a thing's window opens or shuts, or
--- the selection or the new things' marks change (renderGrid's key).
local function calmNow(self)
    if not T.listsOn() or not knoxDrawTiles or (KnoxTestBench and KnoxTestBench.luaTiles) then return false end
    if KnoxDrag.entity or KnoxGridView.query() or (KnoxSearch and KnoxSearch.container) then return false end
    if KnoxSelect.band or (self.band and self.band.active) then return false end
    -- (no `next` in the game's Lua)
    for _ in pairs(KnoxGrid.useNow) do return false end
    local t = KnoxContextMenu and KnoxContextMenu.target
    if t then
        local menu = getPlayerContextMenu(t.playerNum)
        if menu and menu:isAnyVisible() then return false end
    end
    if (KnoxSlotPicker and KnoxSlotPicker.instance) or (KnoxSplitDialog and KnoxSplitDialog.instance)
            or (KnoxFluidWindow and KnoxFluidWindow.instance) or (KnoxFluidInfo and KnoxFluidInfo.instance)
            or (KnoxAlarmWindow and KnoxAlarmWindow.instance) then
        return false
    end
    checkWindows()
    return true
end

--- One tile of the grid's loop (renderGrid) drawn as it is now - or "quiet" (the
--- Java part draws it with the others: `quietOk`) or "raised" (lifted: drawn after
--- the others, or the tile above would cover its top).
local function drawEntry(self, e, quietOk)
    if e.held then
        self:drawHeld(e)
    elseif e.reserved then
        -- cells an item is coming to: only a breathing frame, no item yet
        local rx, ry, rw, rh = self:tileRect(e)
        if rx then
            T.target(self, rx, ry, rw, rh, nil, nil, 3)
            -- several moves at once: this one's turn in a sand square
            local rec = KnoxGrid.pending[e.item]
            local turn = rec and KnoxGrid.orderOf(rec)
            if turn then T.turnBadge(self, rx + 1, ry + 1, turn) end
        end
    elseif e.ghost then
        self:drawTile(e, 0.4)
        local _, p = KnoxGrid.pendingOf(e.item)
        local rx, ry, rw, rh = self:tileRect(e)
        if p and rx then T.progress(self, rx, ry, rw, rh, p) end
    elseif quietOk and self:isQuiet(e) then
        return "quiet"
    elseif lifts[e.item] then
        return "raised"
    else
        self:drawTile(e, KnoxGridView.isDragged(e) and 0.3 or 1)
    end
    return nil
end

function KnoxGridView:render()
    self:renderGrid()
    if self.knoxNoRoom then self:drawNoRoomMask() end
end

--- No limit (KnoxGrid.free): the zone under the things, down to row `rows` - "put a thing here
--- and the grid grows" (mockup free_grid.html Z1, the author 2026-11-15): thin sand stripes, a
--- sand line on its top, a plus in its middle - not while a thing is held over the grid (under
--- the held tile it read as a cross on it: the critic 2026-11-15).
function KnoxGridView:drawZone(H, y)
    local L, cs = self.layout, T.cell
    if H <= y then return end
    local W, h = L.cols * cs, H - y
    local a = T.color.accent
    -- (stripes up to the right, 11 px apart along a row, 3 lit: ~8 and ~2 px across, as the mockup's;
    -- the texture is whole rows high and only its top part is drawn: while the grid eases, its
    -- height changes every frame and no new texture is made for each)
    local th = math.max(1, math.ceil((h - 1) / cs)) * cs
    local hatch = knoxHatchStripes and knoxHatchStripes(W - 1, th, 11, 3)
    if hatch and h > 1 then
        self.javaObject:DrawSubTextureRGBA(hatch, 0, 0, W - 1, h - 1, 1, y + 1, W - 1, h - 1, a.r, a.g, a.b, 0.13)
    end
    self:drawRect(0, y, W + 1, math.min(3, h), 0.6, a.r, a.g, a.b)
    if not (KnoxDrag.entity and self:isMouseOver()) then
        local arm, th = math.max(4, math.floor(cs / 5)), math.max(2, math.floor(cs / 20))
        local cx, cy = math.floor(W / 2), y + math.floor(h / 2)
        local ht = math.floor(th / 2)
        self:drawRect(cx - arm, cy - ht, arm * 2, th, 0.7, a.r, a.g, a.b)
        self:drawRect(cx - ht, cy - arm, th, arm * 2, 0.7, a.r, a.g, a.b)
    end
end

-- Pockets can end in a partial row. Trace the step around the usable cells,
-- including the step back out if the grid has overflow rows (2026-12-11).
local function drawPartialGrid(ui, W, H, cols, cs, limit, base)
    local whole = math.floor(limit / cols)
    local part = limit - whole * cols
    local y, w = whole * cs, part * cs
    local endY = base * cs
    local fill = T.gridAlpha()
    T.rect(ui, 0, 0, W, y, T.color.cell, fill)
    T.rect(ui, 0, y, w, cs, T.color.cell, fill)
    if endY < H then T.rect(ui, 0, endY, W, H - endY, T.color.cell, fill) end

    local c, la = T.color.line, T.gridLineAlpha()
    local lw = T.gridLine()
    local lo = math.floor((lw - 1) / 2)
    -- Centre the 3 px step on the same cell axes as the dividers it
    -- continues. Keep the outside edges at their usual outset (author, 2026-12-26).
    local edge = w - 1
    local stepY = y - 1
    local stepEnd = endY < H and endY - 1 or endY
    for i = 1, cols - 1 do
        local x = i * cs - lo
        local h = i < part and endY or stepY
        if h > 0 then ui:drawRect(x, 0, lw, h, la, c.r, c.g, c.b) end
        if endY < H then
            local start = i < part and endY or stepEnd + 3
            ui:drawRect(x, start, lw, H - start, la, c.r, c.g, c.b)
        end
    end
    for dy = cs, y - cs, cs do ui:drawRect(0, dy - lo, W, lw, la, c.r, c.g, c.b) end
    if y > 0 then ui:drawRect(0, y - lo, edge, lw, la, c.r, c.g, c.b) end
    if endY < H then
        ui:drawRect(0, endY - lo, edge, lw, la, c.r, c.g, c.b)
        for dy = endY + cs, H - cs, cs do ui:drawRect(0, dy - lo, W, lw, la, c.r, c.g, c.b) end
    end

    ui:drawRect(-2, -2, (y > 0 and W or edge) + 5, 3, la, c.r, c.g, c.b)
    ui:drawRect(-2, 1, 3, H - 1, la, c.r, c.g, c.b)
    if y > 0 then
        ui:drawRect(W, 1, 3, stepY - 1, la, c.r, c.g, c.b)
        ui:drawRect(edge, stepY, W - edge + 3, 3, la, c.r, c.g, c.b)
    end
    local stepTop = y > 0 and stepY + 3 or 1
    ui:drawRect(edge, stepTop, 3, stepEnd - stepTop, la, c.r, c.g, c.b)
    if endY < H then
        ui:drawRect(edge, stepEnd, W - edge + 3, 3, la, c.r, c.g, c.b)
        ui:drawRect(W, stepEnd + 3, 3, H - stepEnd - 3, la, c.r, c.g, c.b)
    end
    ui:drawRect(-2, H, (endY < H and W or edge) + 5, 3, la, c.r, c.g, c.b)
end

local function drawDropRect(ui, x, y, w, h, color)
    T.rect(ui, x, y, w, h, color, 0.22)
    T.tileFrame(ui, x, y, w, h, color, 1, 3)
end

function KnoxGridView:renderGrid(foldBottom, foldTop)
    local cs = T.cell
    local L = self.layout
    local rows = self:shownRows()
    local W, H = L.cols * cs, rows * cs
    -- (no limit: the height follows the rows shown - a held thing's growth comes and goes -
    -- eased; while easing the cells are drawn by hand, not from the ready list)
    local zoneY, easing = 0, false
    if L.free and not L.shape then
        H, zoneY, easing = self:growPx(H, math.max(L.minRows, L.bottom) * cs)
        if self:getHeight() ~= H + 1 then self:setHeight(H + 1) end
    else
        self.gB = nil
    end

    local base = L.free and rows or (L.baseRows or L.rows)
    local g = self:geo()
    -- (the cells, their lines and the rows of what doesn't fit look the same as long
    -- as the grid's size does: drawn once into a ready list, then by Java - stage 3)
    local CL = not foldBottom and gridList(self, "cellsList")
    if not (CL and not easing and T.listDraw(self, CL, L.cols, rows, base, L.limit or false, L.shape or false)) then
        if g then
            -- a bag with compartments: each its own little grid in a frame, a gap
            -- between them (KnoxBagShapes); the rows of what doesn't fit under them all
            KnoxGridView.drawShape(self, 0, 0, L.shape, cs, nil, 1)
            if L.rows > base then
                local ox, ow, oh = g.ovX, g.ovW, (L.rows - base) * cs
                KnoxGridView.drawRectGrid(self, ox, g.ovY, ow, oh, cs, 1)
                KnoxGridView.drawOverflow(self, ox, g.ovY, ow, oh, 1)
            end
        elseif not L.limit then
            KnoxGridView.drawRectGrid(self, 0, 0, W, H, cs, 1)
        else
            -- the last row of the grid is not whole (the pockets: as many cells as
            -- the clothes give): `part` cells after `whole` rows; the rest of that
            -- row is no part of the grid and is left empty
            drawPartialGrid(self, W, H, L.cols, cs, L.limit, base)
        end
        -- overflow rows (items the grid had no room for): red tint, a red line on top
        if L.rows > base and not g then
            KnoxGridView.drawOverflow(self, 0, base * cs, W, (L.rows - base) * cs, 1)
        end
        if CL then T.listEnd(CL) end
    end
    if L.free and not L.shape then self:drawZone(H, zoneY) end

    if foldBottom then
        self.hovered = nil
    else
        self.hovered = self:entityUnderMouse()
        if self.hovered and not self.previewOnly and KnoxActions.quickHint then KnoxActions.quickHint(self.hovered, self) end
        self:updateLift()
        self:offerKinds()
        self:offerBattery()
        self:offerLoad()
    end
    local dragged = KnoxDrag.entity
    -- only the rows that can be seen: the grid lies in a scrolled column (or
    -- window) that shows a part of it, and a long one has hundreds of tiles
    local top, bottom
    if foldTop and not g then
        top, bottom = math.floor(foldTop / cs), math.ceil(foldBottom / cs)
    else
        top, bottom = self:visibleRows()
        if foldBottom and not g then bottom = math.min(bottom, math.ceil(foldBottom / cs)) end
    end
    self.quiet = self.quiet or {}
    local quiet, nq = self.quiet, 0
    local raised, nr = self.raised, 0
    -- (the eye by the Sort button hides them: they fade as it closes)
    local gk = (self.silhouettes and #self.silhouettes > 0) and KnoxOrder.ghostK() or 0
    if gk > 0.01 then
        for _, en in ipairs(self.silhouettes) do
            local _, sh = KnoxGrid.dims(en, en.r)
            -- (not where a tile is just being dragged over or comes to: those cells aren't free any more)
            if en.y + sh > top and en.y < bottom and not L:cellAt(en.x, en.y) then self:drawSilhouette(en, gk) end
        end
    end
    if foldBottom then
        -- The parent clips the live cells and tiles at the moving fold edge.
        for _, e in ipairs(L.placed) do
            local _, eh = KnoxGrid.dims(e, e.r)
            if e.y + eh > top and e.y < bottom and drawEntry(self, e, false) == "raised" then
                self:drawTile(e, KnoxGridView.isDragged(e) and 0.3 or 1)
            end
        end
        return
    end
    -- (the Java part draws a grid's cells in rows: not a bag's compartments)
    local quietOk = not g and knoxDrawTiles and not (KnoxTestBench and KnoxTestBench.luaTiles)
    -- A calm grid (calmNow) keeps the tiles it found quiet, with their stack counts, in
    -- a ready list until it is built again (stage 3, the author, 2026-10-29: the check
    -- of 91 tiles of a floor took ~1 ms a frame); the others - under the mouse,
    -- settling, flashing, marked, on their way - are drawn live as the loop draws them,
    -- in its order. A bag with compartments draws its tiles one by one: its list holds
    -- them all, and is kept only while all of them in sight are quiet.
    if KnoxCrossed and KnoxCrossed.mode then KnoxCrossed.refresh(self, L) end
    local TL = calmNow(self) and gridList(self, "tilesList") or nil
    local run = self.tileRun
    local mode = nil   -- "play": from the list; "write": the loop, the list written; nil: the loop as ever
    if TL then
        if not run then
            run = {loud = {}, nl = 0, nq = 0, stamp = 0}
            self.tileRun = run
        end
        local rows, hov = top * 100000 + bottom, self.hovered or false
        -- (what fits the thing under the mouse, lit green: those tiles aren't quiet - the list kept them
        -- unlit till something else changed, then they came at full strength - QA, 2026-11-04)
        local lit = KnoxLoad and KnoxLoad.shown or false
        local opened = KnoxLoad and KnoxLoad.opened or false
        if run.ok and run.opened == opened and run.list == TL and run.layout == L and run.rows == rows and run.hov == hov
                and run.epoch == tilesEpoch and run.sel == KnoxSelect.items and run.toggles == KnoxSelect.toggles
                and run.fresh == KnoxGridView.fresh and run.lit == lit then
            mode = run.mode
        else
            run.ok, run.list, run.layout, run.rows, run.hov, run.opened = true, TL, L, rows, hov, opened
            run.epoch, run.sel, run.toggles, run.fresh, run.lit = tilesEpoch, KnoxSelect.items, KnoxSelect.toggles, KnoxGridView.fresh, lit
            run.stamp = run.stamp + 1
            run.nl = 0
            mode = "write"
            if g then
                for _, e in ipairs(L.placed) do
                    local _, eh = KnoxGrid.dims(e, e.r)
                    if e.y + eh > top and e.y < bottom and (e.reserved or e.ghost or not self:isQuiet(e)) then
                        mode = nil
                        break
                    end
                end
            end
            run.mode = mode
        end
    elseif run then
        run.ok = false
    end
    if mode == "play" and not g then
        local loud = run.loud
        for i = 1, run.nl do
            local e = loud[i]
            local what = drawEntry(self, e, quietOk)
            if what == "quiet" then
                -- (quiet since - its flash or its settling over: drawn as the Java part
                -- draws it, and the list is written anew next frame)
                self:drawTile(e, 1)
                run.ok = false
            elseif what == "raised" then
                if not raised then raised = {} self.raised = raised end
                nr = nr + 1
                raised[nr] = e
            end
        end
        nq = run.nq
    else
        -- (a bag with compartments, all quiet: its whole loop is the list)
        local whole = mode ~= nil and g ~= nil
        if not (whole and T.listDraw(self, TL, run.stamp)) then
            local remember = mode == "write" and not g
            local loud, nl = run and run.loud, 0
            for _, e in ipairs(L.placed) do
                local _, eh = KnoxGrid.dims(e, e.r)
                if e.y + eh > top and e.y < bottom then   -- (else out of sight)
                    local what = drawEntry(self, e, quietOk)
                    if what == "quiet" then
                        nq = nq + 1
                        quiet[nq] = e
                    else
                        if what == "raised" then
                            if not raised then raised = {} self.raised = raised end
                            nr = nr + 1
                            raised[nr] = e
                        end
                        if remember then
                            nl = nl + 1
                            loud[nl] = e
                        end
                    end
                end
            end
            if remember then
                for i = nl + 1, #loud do loud[i] = nil end
                run.nl = nl
            end
            if whole then
                T.listEnd(TL)
                run.mode = TL.ok and "play" or nil
            end
        end
    end
    -- the quiet tiles in one call to the Java part (KnoxTiles.java), then
    -- their stack counts here (text) - from the ready list while the grid is calm
    local listed = mode ~= nil and not g
    if nq > 0 and not (listed and T.listDraw(self, TL, run.stamp)) then
        knoxDrawTiles(self.javaObject, quiet, nq, cs, T.color)
        for i = 1, nq do
            local e = quiet[i]
            local d = e.draw
            if #e.items > 1 then
                local x, y, pw, ph = self:tileRect(e)
                T.tileCount(self, x, y, pw, ph, tostring(#e.items), nil,
                    d.mixed and T.color.accent or T.color.bright, e.overflow and T.color.bad or T.color.tileFrame, 1)
            end
        end
        if listed then
            T.listEnd(TL)
            run.mode = TL.ok and "play" or nil
        end
    end
    if mode == "write" and not g then
        run.nq = nq
        if nq == 0 then run.mode = "play" end
        run.staticIcons = L.gridSnapshot and nq > 0 and run.nl == 0 and run.mode == "play" and staticIcons(L, true)
        run.staticEpoch = T.listEpoch
    end
    for i = nq + 1, #quiet do quiet[i] = nil end
    for i = 1, nr do
        local e = raised[i]
        raised[i] = nil
        self:drawTile(e, KnoxGridView.isDragged(e) and 0.3 or 1)
    end
    self:drawStackHints(top, bottom)

    -- tiles fading out where a thing has just gone from
    if self.leaving and #self.leaving > 0 then
        local nowMs = getTimestampMs()
        local leaving, keep = self.leaving, 0
        local n = #leaving
        for i = 1, n do
            local old = leaving[i]
            local t = T.anim((nowMs - old.ms) / 170, "anim.settle")
            -- (not over a tile that has taken its cells meanwhile)
            if t < 1 and not L:cellAt(old.x, old.y) then
                self:drawTile(old, old.from * (1 - t) * (1 - t))
                keep = keep + 1
                leaving[keep] = old
            end
        end
        for i = keep + 1, n do leaving[i] = nil end
    end

    -- where the dragged tile would land: a same-type stack under the cursor
    -- lights up whole (merge), else the footprint at the cursor
    if dragged and self:isMouseOver() then
        local x, y = self:dropCell()
        local w, h = KnoxDrag.dims()
        local merge = KnoxDrag.mergeTarget(self)
        local magTile, mag
        if not merge then magTile, mag = KnoxDrag.magTarget(self) end
        -- (a part onto a gun: it lights up, the part will go on it - the author 2026-11-14)
        if not merge and not magTile then magTile = KnoxDrag.partTarget(self) end
        if not merge and not magTile then magTile, mag = KnoxDrag.radioTarget(self) end
        local bag = not merge and not magTile and KnoxDrag.bagUnderMouse(self)
        local ok, why
        if magTile then
            -- rounds onto a magazine: it lights up, they will go in
            x, y = magTile.x, magTile.y
            w, h = KnoxGrid.dims(magTile, magTile.r)
            ok, why = true, nil
        elseif merge then
            x, y = merge.x, merge.y
            w, h = KnoxGrid.dims(merge, merge.r)
            ok, why = KnoxDrag.canDrop(L, x, y, self:player(), merge)
        elseif bag then
            -- onto a bag: the bag lights up, green when the item fits inside
            x, y = bag.x, bag.y
            w, h = KnoxGrid.dims(bag, bag.r)
            local fits, inside, _, _, _, bagWhy = KnoxDrag.intoBag(bag, self:player())
            ok, why = fits, bagWhy
            -- (it may go in, but no place is left in it)
            if not ok and not why and inside then why = "IGUI_Knox_NoRoom" end
        else
            ok, why = KnoxDrag.canDrop(L, x, y, self:player(), merge)
            if not ok and not why then
                local x2, y2, rotated = KnoxDrag.tryDropFallback(self, x, y, self:player())
                if x2 then
                    ok, why = true, nil
                    x, y = x2, y2
                    w, h = KnoxDrag.dims()
                    if rotated then KnoxDrag.rotate() end
                end
            end
            -- (the cells are taken, and no other place in the grid is free: no room.
            -- Not within its own grid - rearranging a full bag)
            if not ok and not why and L.container ~= (KnoxDrag.source and KnoxDrag.source.layout and KnoxDrag.source.layout.container)
                    and KnoxDrag.noPlaceIn(L) then
                why = "IGUI_Knox_NoRoom"
            end
        end
        -- (walked away with it in hand: red, the drop is refused - KnoxDrag.tooFarFor)
        if ok and KnoxDrag.tooFarFor(self:player(), mag and mag:getContainer() or bag and bag.item:getInventory() or L.container) then
            ok, why = false, "IGUI_Knox_TooFar"
        end
        -- no limit: a footprint reaching below the grid's rows draws the grid down to its bottom (G1)
        if L.free and ok and not merge and not magTile and not bag and y + h > L.rows then
            self.growRows, self.growFrame = y + h, KnoxGrid.frame
        end
        local c = ok and T.color.ok or T.color.bad
        -- clip the highlight to the grid
        local x0, y0 = math.max(0, x), math.max(0, y)
        local x1, y1 = math.min(L.cols, x + w), math.min(self:shownRows(), y + h)
        if x1 > x0 and y1 > y0 and g then
            -- a bag with compartments: the footprint's cells that are cells of
            -- it, each lit (one block when it is all in one compartment)
            local hx, hy, hw, hh = self:blockRect(x0, y0, x1 - x0, y1 - y0)
            local p0, p1 = L:partAt(x0, y0), L:partAt(x1 - 1, y1 - 1)
            if hx and p0 and p0 == p1 then
                drawDropRect(self, hx, hy, hw, hh, c)
            else
                for yy = y0, y1 - 1 do
                    for xx = x0, x1 - 1 do
                        local qx, qy, qw, qh = self:blockRect(xx, yy, 1, 1)
                        if qx and (yy >= base or L:partAt(xx, yy)) then drawDropRect(self, qx, qy, qw, qh, c) end
                    end
                end
            end
        elseif x1 > x0 and y1 > y0 then
            drawDropRect(self, x0 * cs + 1, y0 * cs + 1, (x1 - x0) * cs - 1, (y1 - y0) * cs - 1, c)
        end
        -- refused, and there are words for why: the plate by the held tile says it
        -- (KnoxDragLayer:drawReason), kept to the grid's sides
        if not ok and why then
            local ax = self:getAbsoluteX() + self:getXScroll()
            KnoxDrag.setHint(why, ax, ax + L.cols * cs + 1)
        end
    end

    self:drawBand()
    self:updateTooltip()
end

-- Drag layer: a 0x0 element kept on top of every window. It draws the
-- dragged tile at the cursor and shows the item tooltip; being 0x0 it never
-- takes a mouse click.
KnoxDragLayer = ISUIElement:derive("KnoxDragLayer")

function KnoxDragLayer:new()
    local o = ISUIElement:new(0, 0, 0, 0)
    setmetatable(o, self)
    self.__index = self
    return o
end

function KnoxDragLayer:prerender()
    KnoxDrag.update()
    -- the held item turned by a mouse button, when the player has set it so
    -- (the buttons are looked at here: any window may lie under the cursor)
    local rmb, mmb = isMouseButtonDown(1), isMouseButtonDown(2)
    if KnoxDrag.isActive() then
        if (rmb and not self.rmbWas and KnoxControls.isRotateButton("rmb"))
                or (mmb and not self.mmbWas and KnoxControls.isRotateButton("mmb")) then
            KnoxDrag.turn()
        end
    end
    self.rmbWas, self.mmbWas = rmb, mmb
    self:bringToTop()
    -- (the live grid of a news post applies it itself, before the UI is drawn: KnoxNewsLive)
    if not self.noTooltip then KnoxTooltip.apply() end
end

-- Inertia: the held tile follows the cursor as a weight on a spring - a
-- bandage keeps up with it, an axe or a full bag lags behind and sways a little
-- as the mouse stops (the author's wish, 2026-10-15). Only the picture lags:
-- where the thing goes is still where the cursor is.

--- What the held tile (and what comes along with it) weighs.
local function heldWeight(e)
    local sum = 0
    local function add(t)
        for _, it in ipairs(t.items or {t.item}) do sum = sum + KnoxGrid.weightOf(it) end
    end
    add(e)
    for _, ex in ipairs(KnoxDrag.extras or {}) do add(ex.entity) end
    return sum
end

-- A very heavy thing being dragged (a generator, 40 kg) shakes, as if hard to
-- hold up: from 15 kg on, harder with the weight, full at 40 - an uneven
-- tremble with now and then a jolt (the author's wish, 2026-10-15).
local STRAIN_FROM, STRAIN_FULL = 15, 40

--- dx, dy of the shake for a load of `kg`; 0, 0 when light or animations are off.
function KnoxGridView.strain(kg)
    if not kg or kg < STRAIN_FROM or (T.animOn and not T.animOn("anim.sway")) then return 0, 0 end
    local k = math.min(1, (kg - STRAIN_FROM) / (STRAIN_FULL - STRAIN_FROM))
    local amp = 1 + 2 * k                       -- 1..3 px
    local t = getTimestampMs() / 1000
    local dx = 0.55 * math.sin(t * 31) + 0.35 * math.sin(t * 47 + 1.3) + 0.25 * math.sin(t * 13 + 0.4)
    local dy = 0.5 * math.sin(t * 37 + 2.1) + 0.35 * math.sin(t * 23 + 0.7)
    -- a jolt every second or so: the arms give for a moment
    local j = math.sin(t * 5.3) * math.sin(t * 2.9)
    if j > 0.8 then dy = dy + (j - 0.8) * 5 end
    return math.floor(dx * amp + 0.5), math.floor(dy * amp + 0.5)
end

--- The point the tile is drawn at: the cursor, or a spring's end behind it.
function KnoxDragLayer:follow(e)
    local mx, my = getMouseX(), getMouseY()
    if T.animOn and not T.animOn("anim.sway") then return mx, my end
    local now = getTimestampMs()
    local st = self.inertia
    if not st or st.entity ~= e then
        -- (heavier: a softer spring - it reaches the cursor later and swings more)
        local wgt = heldWeight(e)
        -- (a bandage: about 31 - it follows close; an axe of 3 kg: about 18; a pack of 15 kg: about 9.
        -- Tuned with the author, 2026-10-15: the first try had too little inertia, the
        -- second too much; this is halfway between them, each weight's lag about
        -- the middle of the two.)
        local omega = math.max(7, math.min(32, 32 / math.sqrt(1 + wgt * 0.7)))
        st = {entity = e, px = mx, py = my, vx = 0, vy = 0, ms = now, omega = omega, zeta = 0.56}
        self.inertia = st
    end
    local dt = math.min(0.05, (now - st.ms) / 1000)
    st.ms = now
    local steps = math.max(1, math.ceil(dt / 0.008))
    local hstep = dt / steps
    local om, z = st.omega, st.zeta
    for _ = 1, steps do
        st.vx = st.vx + (om * om * (mx - st.px) - 2 * z * om * st.vx) * hstep
        st.vy = st.vy + (om * om * (my - st.py) - 2 * z * om * st.vy) * hstep
        st.px = st.px + st.vx * hstep
        st.py = st.py + st.vy * hstep
    end
    return math.floor(st.px + 0.5), math.floor(st.py + 0.5)
end

-- The reason plate (option A in the style "Чертёж", the author 2026-10-28):
-- the held tile over a place it can't go, and caught up with the cursor (the
-- author: only then) - a plate over the held tile says why, with a picture
-- (tools/reason_icons). Over the tile, not the red footprint: over a big bag the
-- footprint is the bag, and the plate lay on the tile (the author, 2026-10-28).
-- Below the tile, clear of the arrow, when the screen's top is too near; kept
-- to the grid's sides and the screen. In 120 ms, out in 170.
-- Mockup: .claude/mockups/drop_reason.
local REASON_ICON = {IGUI_Knox_TooFar = "far", IGUI_Knox_NoRoom = "full", IGUI_Knox_BagGrowsNoRoom = "grow"}
local CURSOR_H = 27            -- Knox's arrow (knox_cursor.png) below its point
local SHADOW = {r = 0, g = 0, b = 0}
local reasonBand, reasonOpts = {0, 0, 0, 0}, {align = "centre"}
local reasonTexts, reasonPaths = {}, {}

-- the picture's size for the plate: the largest made that is no bigger than half a cell
local function reasonSize()
    local want = math.max(20, math.floor(T.cell * 0.5 + 0.5))
    local sizes = KnoxReasonIcons and KnoxReasonIcons.sizes
    if not sizes then return nil end
    local best = sizes[1]
    for i = 1, #sizes do
        if sizes[i] <= want then best = sizes[i] end
    end
    return best
end

local function reasonTex(name, size)
    local byName = reasonPaths[name]
    if not byName then
        byName = {}
        reasonPaths[name] = byName
    end
    local p = byName[size]
    if not p then
        local stem = "media/ui/knoxreason/" .. name .. "_" .. size
        p = {stem .. "_base.png", stem .. "_mark.png"}
        byName[size] = p
    end
    return T.readyTex(p[1]), T.readyTex(p[2])
end

--- `x, y, w, h`: the held tile on the screen (without its shake).
function KnoxDragLayer:drawReason(settled, x, y, w, h)
    local k = KnoxDrag.hint
    local now = getTimestampMs()
    local st = self.reasonState
    if not st then
        st = {a = 0, ms = now, why = nil, x = 0, y = 0, w = 0, h = 0, left = 0, right = 0, mouseY = 0}
        self.reasonState = st
    end
    local dt = now - st.ms
    st.ms = now
    if k.frame == KnoxDrag.frame and k.why and settled then
        if st.why ~= k.why then st.why, st.a = k.why, 0 end
        st.x, st.y, st.w, st.h = x, y, w, h
        st.left, st.right, st.mouseY = k.left, k.right, getMouseY()
        st.a = math.min(1, st.a + dt / 120)
    else
        st.a = math.max(0, st.a - dt / 170)
    end
    if st.a <= 0 or not st.why then return end

    local text = reasonTexts[st.why]
    if not text then
        text = getText(st.why)
        reasonTexts[st.why] = text
    end
    local font, pad = T.fontText, T.pad
    local left, _, right = T.inkBox(font, text)
    local tw = right - left
    local name = REASON_ICON[st.why]
    local size = name and reasonSize()
    local m = size and KnoxReasonIcons[name] and KnoxReasonIcons[name][size]
    local gap = math.floor(pad / 2)
    local bh = math.max(T.fontH(font), m and size or 0) + pad
    local bw = pad + (m and (m.w + gap) or 0) + tw + pad
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local bx = st.x + math.floor((st.w - bw) / 2)
    bx = math.max(st.left + 1, math.min(bx, st.right - 1 - bw))
    bx = math.max(0, math.min(bx, sw - bw))
    -- (above the "+N" badge of things held along with it, when there is one)
    local badge = #KnoxDrag.extras > 0 and T.fontTileH + 2 or 0
    local by = st.y - badge - gap - bh
    if by < 0 then by = math.min(sh - bh, math.max(st.y + st.h + gap, st.mouseY + CURSOR_H + 2)) end
    local a = st.a
    T.rect(self, bx + 4, by + 6, bw, bh, SHADOW, 0.45 * a)
    T.rect(self, bx, by, bw, bh, T.color.window, 0.97 * a)
    if st.why == "IGUI_Knox_NoRoom" then
        T.tileFrame(self, bx, by, bw, bh, T.color.bad, a, 3)
    else
        T.border(self, bx, by, bw, bh, T.color.bad, a)
    end
    local tx = bx + pad
    if m then
        local base, mark = reasonTex(name, size)
        local iy = by + math.floor((bh - (m.bottom - m.top + 1)) / 2) - m.top
        local c, r = T.color.text, T.color.bad
        if base then self:drawTextureScaled(base, tx, iy, m.w, m.h, 0.92 * a, c.r, c.g, c.b) end
        if mark then self:drawTextureScaled(mark, tx, iy, m.w, m.h, a, r.r, r.g, r.b) end
        tx = tx + m.w + gap
    end
    reasonBand[1], reasonBand[2], reasonBand[3], reasonBand[4] = tx, by, tw, bh
    reasonOpts.font, reasonOpts.a = font, a
    T.label(self, text, reasonBand, T.color.text, reasonOpts)
end

function KnoxDragLayer:render()
    if KnoxQuickSlot and KnoxQuickSlot.drawMove then KnoxQuickSlot.drawMove(self) end   -- (a quick slot moved with Alt)
    local e = KnoxDrag.entity
    if not e then
        self.inertia = nil
        KnoxDrag.frame = KnoxDrag.frame + 1
        return
    end
    local cs = T.cell
    local w, h = KnoxDrag.dims()
    local fx, fy = self:follow(e)
    local x = fx - KnoxDrag.grabX * cs - math.floor(cs / 2)
    local y = fy - KnoxDrag.grabY * cs - math.floor(cs / 2)
    local ui = self
    local pw, ph = w * cs - 1, h * cs - 1
    -- just turned with the key: it swings from the shape it had (the same
    -- tile lying the other way, held by the same cell) into the new one
    local t = KnoxDrag.turnedMs and T.anim((getTimestampMs() - KnoxDrag.turnedMs) / 130, "anim.sway") or 1
    if t < 1 then
        local k = 1 - (1 - t) * (1 - t)
        local x0 = fx - KnoxDrag.grabY * cs - math.floor(cs / 2)
        local y0 = fy - KnoxDrag.grabX * cs - math.floor(cs / 2)
        local pw0, ph0 = h * cs - 1, w * cs - 1
        x = math.floor(x0 + (x - x0) * k + 0.5)
        y = math.floor(y0 + (y - y0) * k + 0.5)
        pw = math.floor(pw0 + (pw - pw0) * k + 0.5)
        ph = math.floor(ph0 + (ph - ph0) * k + 0.5)
    end
    -- a heavy thing shakes, tile and all (the tile itself, not what is selected
    -- along with it: one heavy thing shakes)
    local kg = 0
    for _, it in ipairs(e.items or {e.item}) do kg = kg + KnoxGrid.weightOf(it) end
    local sx, sy = KnoxGridView.strain(kg)
    local restX, restY = x, y
    x, y = x + sx, y + sy
    T.dragTile(ui, e.item, x, y, pw, ph, not e.part and e.draw or nil, 0.85)
    T.tileFrame(ui, x, y, pw, ph, T.color.accent, 1, 3)
    local side = math.floor(math.min(pw, ph) * 0.72)
    ISInventoryItem.renderItemIcon(ui, e.item, x + math.floor((pw - side) / 2), y + math.floor((ph - side) / 2), 0.9, side, side)
    -- more selected tiles coming along
    local n = #KnoxDrag.extras
    if n > 0 then
        local text = "+" .. n
        local tw = T.measure(T.fontTile, text) + 8
        T.rect(ui, x + pw - tw, y - T.fontTileH - 2, tw, T.fontTileH + 2, T.color.accent)
        T.drawText(ui, text, x + pw - tw + 4, y - T.fontTileH - 1, 0.08, 0.08, 0.08, 1, T.fontTile)
    end
    -- caught up with the cursor: the reason plate may show (the author: not before)
    local st = self.inertia
    local settled = math.abs(fx - getMouseX()) <= 1 and math.abs(fy - getMouseY()) <= 1
        and (not st or (T.animOn and not T.animOn("anim.sway")) or math.abs(st.vx) + math.abs(st.vy) < 40)
    self:drawReason(settled, restX, restY, pw, ph)
    KnoxDrag.frame = KnoxDrag.frame + 1
end

--- Is this tile being dragged (itself or as part of the selection)?
function KnoxGridView.isDragged(e)
    if not KnoxDrag.entity then return false end
    if KnoxDrag.entity.part then return false end   -- some of a stack: the stack stays as it is
    if e.item == KnoxDrag.entity.item then return true end
    for _, ex in ipairs(KnoxDrag.extras) do
        if ex.entity.item == e.item then return true end
    end
    return false
end

-- Tooltip -------------------------------------------------------------------

-- Kinds in a stack -------------------------------------------------------------
-- A stack joins items of one type, but they need not be alike: keys to
-- different doors, a skill tape and a film, a full battery and a flat one. Such
-- a stack shows its kinds in the quick pick panel (KnoxSlotPicker.wantStack)
-- when the quick items' key (Shift) is pressed over it, as a magazine's panel - the
-- author 2026-11-13: "для всех выпадающих списков стопок сделаем его появление на
-- SHIFT" (it came on the mouse resting there); a kind is dragged or clicked out from there.

local KINDS_HOVER_MS = 120   -- (not for a mouse just passing over the grid)

--- What sets one item of a stack apart from the others (same text = alike).
local function kindOf(item)
    local s = item:getDisplayName() or ""
    local key = item:getKeyId()
    if key and key ~= -1 then s = s .. "|k" .. tostring(key) end
    local media = item:getMediaData()
    if media then s = s .. "|m" .. tostring(media:getId()) end
    if item:IsDrainable() then s = s .. "|u" .. tostring(math.floor(item:getCurrentUsesFloat() * 100 + 0.5)) end
    return s
end

--- The stack's items by kind: a list of lists, in the stack's order (kept on
--- the tile; a tile is made anew when its grid is rebuilt).
function KnoxGridView.kindsOf(e)
    if e.kinds then return e.kinds end
    local out, byKind = {}, {}
    if #e.items > 1 then
        for _, it in ipairs(e.items) do
            local k = kindOf(it)
            local g = byKind[k]
            if not g then
                g = {}
                byKind[k] = g
                table.insert(out, g)
            end
            table.insert(g, it)
        end
    end
    e.kinds = out
    return out
end

-- the hovered stack's place on the screen, for the panel to open beside it
local TileRef = {}
TileRef.__index = TileRef
function TileRef:rect()
    local x, y, w, h = self.view:tileRect(self.e)
    if not x then return 0, 0, T.cell - 1, T.cell - 1 end
    return x, y, w, h
end
function TileRef:getAbsoluteX() return self.view:getAbsoluteX() + (self:rect()) end
function TileRef:getAbsoluteY()
    local _, y = self:rect()
    return self.view:getAbsoluteY() + y
end
function TileRef:getWidth()
    local _, _, w = self:rect()
    return w
end
function TileRef:getHeight()
    local _, _, _, h = self:rect()
    return h
end

--- Some items of stack `e` as a tile of their own (not placed anywhere yet).
local function partOf(e, items)
    return {item = items[1], items = items, w = e.w, h = e.h, x = e.x, y = e.y, r = e.r, part = true}
end

function KnoxGridView:offerKinds()
    local e = self.hovered
    local ref = self.kindsRef
    if not e or e.ghost or KnoxDrag.isActive() or KnoxSelect.band or (self.band and self.band.active)
            or #KnoxGridView.kindsOf(e) < 2 then
        if ref and not KnoxSlotPicker.isOpenFor(ref) then self.kindsRef = nil end
        return
    end
    local now = getTimestampMs()
    if not ref or ref.item ~= e.item then
        ref = setmetatable({view = self, item = e.item, sinceMs = now}, TileRef)
        self.kindsRef = ref
    end
    ref.e = e   -- (the grid may have been rebuilt: the tile is a new table)
    if not KnoxSlotPicker.isOpenFor(ref) and (not KnoxLoad or KnoxLoad.panelFor ~= e.item or now - ref.sinceMs < KINDS_HOVER_MS) then return end
    local view = self
    KnoxSlotPicker.wantStack(ref, getText("IGUI_Knox_StackKinds"), KnoxGridView.kindsOf(e), function(what, items, mods)
        local stack = ref.e
        local part = partOf(stack, items)
        local player = view:player()
        if what == "drag" then
            local w, h = KnoxGrid.dims(part, part.r)
            KnoxDrag.start(part, view, math.floor((w - 1) / 2), math.floor((h - 1) / 2))
            return
        end
        -- a click with keys held does what it does on a tile (Shift: to the other
        -- side; the right button: its menu...); a plain one takes the kind out
        -- into a tile of its own, next to the stack
        local act = KnoxControls.actionFor("mouse", (mods or "") .. (what == "rmb" and "rmb" or "lmb"))
        if act and act ~= "select" and act ~= "alt" then
            view:doAction(act, part)
        elseif what == "click" then
            KnoxActions.takeOut(stack, items, view, player)
        end
        for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
    end, self.playerNum)
end

require "Knox/KnoxBattery"

--- A radio, walkie-talkie or battery-operated light.
function KnoxGridView.batteryOf(item)
    return KnoxBattery.state(item) or nil
end

local function batteryFits(container, player, outgoing, replacement)
    return container:isItemAllowed(outgoing)
        and ((replacement and replacement:getContainer() == container) or container:hasRoomFor(player, outgoing))
end

local function batteryStackIn(container, player, tile, replacement, fallback)
    if container ~= fallback and not container:getFirstType("Base.Battery") then return nil end
    if not batteryFits(container, player, tile.item, replacement) then return nil end
    local layout = KnoxGrid.build(container, player, true)
    local stack = KnoxDrag.joinTarget(layout, tile)
    if stack then return stack, layout end
    -- A swap frees one place even in a full stack (the author, 2026-12-25).
    if replacement and replacement:getContainer() == container then
        for _, e in ipairs(layout.placed) do
            if not e.ghost and not e.held and not e.reserved and not e.overflow and not KnoxActions.isLocked(e)
                    and e.item:getFullType() == tile.item:getFullType() and (e.joinN or 0) == 0
                    and not KnoxGrid.pending[e.item] and not (KnoxSearch and KnoxSearch.unseen(e.item))
                    and KnoxGrid.stateOf(e.item) == KnoxGrid.stateOf(tile.item) then
                for _, member in ipairs(e.items) do
                    if member == replacement then return e, layout end
                end
            end
        end
    end
    return nil, layout
end

-- Quick items prefer a battery stack in the pockets, then in a carried bag.
local function batteryDestination(player, tile, fallback, replacement)
    local inv = player:getInventory()
    local stack, layout = batteryStackIn(inv, player, tile, replacement, fallback)
    if stack then return inv, stack, layout.key end
    local saved = inv == fallback and layout
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local bag = items:get(i)
        if instanceof(bag, "InventoryContainer") and KnoxGrid.isEquippedNow(bag, player)
                and KnoxBattery.usable(inv, bag) then
            local c = bag:getInventory()
            if c then
                stack, layout = batteryStackIn(c, player, tile, replacement, fallback)
                if stack then return c, stack, layout.key end
                if c == fallback then saved = layout end
            end
        end
    end
    -- Reuse the dry layout when the same pockets or bag just had no stack.
    if saved then layout = saved
    else
        stack, layout = batteryStackIn(fallback, player, tile, replacement, fallback)
        if not layout then return nil end
        if stack then return fallback, stack, layout.key end
    end
    tile.w, tile.h = KnoxFootprint.get(tile.item)
    local x, y, r = KnoxGrid.placeNew(layout, tile)
    if x then return fallback, {x = x, y = y, r = r}, layout.key end
    return nil
end

local function placeBattery(tile, battery, stack, key)
    tile.item, tile.items[1] = battery, battery
    if stack.item then
        KnoxGrid.setStackId(tile.items, stack.item:getModData().knoxS)
    else
        KnoxDrag.ownTile(tile, true)
    end
    KnoxGrid.writePlace(tile, key, stack.x, stack.y, stack.r)
end

local function takeRadioBattery(device, player, fallback, replacement)
    local outgoing = instanceItem("Base.Battery")
    if not outgoing then return false end
    outgoing:setCurrentUses(math.floor(outgoing:getMaxUses() * device:getPower()))
    local tile = {item = outgoing, items = {outgoing}}
    local dest, stack, key = batteryDestination(player, tile, fallback, replacement)
    if not dest then return false end

    -- DeviceData spawns the real battery with its saved charge and appends it.
    -- Give that item the stack's saved position, including split-off stacks.
    local items = dest:getItems()
    local n = items:size()
    device:getBattery(dest)
    if items:size() == n + 1 then
        local battery = items:get(n)
        if battery:getFullType() == "Base.Battery" and battery:getContainer() == dest then
            placeBattery(tile, battery, stack, key)
            return true
        end
    end
    return false
end

-- The author, 2026-12-25: use the same charge transfer as RemoveBattery
-- and InsertBattery, with the torch left in its container in solo play.
local function torchBatteryHere(player, item, remove, battery)
    local container = item:getContainer()
    local has = item:getCurrentUsesFloat() > 0
    if remove and not has then return false end
    local source = battery and battery:getContainer()

    local outgoing, tile, dest, stack, key
    if has then
        outgoing = instanceItem("Base.Battery")
        if not outgoing then return false end
        outgoing:setCurrentUsesFrom(item)
        tile = {item = outgoing, items = {outgoing}}
        dest, stack, key = batteryDestination(player, tile, player:getInventory(), battery)
        if not dest or not dest:AddItem(outgoing) then return false end
    end

    if source then
        source:DoRemoveItem(battery)
        if source:contains(battery) then
            if outgoing then dest:DoRemoveItem(outgoing) end
            return false
        end
        item:setCurrentUsesFrom(battery)
        source:setDrawDirty(true)
    else
        item:setCurrentUsesFloat(0)
    end
    if has then item:setActivated(false) end
    container:setDrawDirty(true)
    if stack then placeBattery(tile, outgoing, stack, key) end
    return true
end

-- Quick items in solo play: the radio stays where it is.
local function radioBatteryHere(player, item, container, remove, battery)
    local device = item:getDeviceData()
    if not device or not device:getIsBatteryPowered() then return end
    local has = device:getHasBattery()
    if remove and not has then return end

    if has and not takeRadioBattery(device, player, container, battery) then return false end
    if remove then return true end
    local src = battery:getContainer()
    device:addBattery(battery)
    return device:getHasBattery() and not src:contains(battery)
end

function KnoxGridView.batteryAct(player, item, remove, battery)
    if not player or not item or player:isDead() or getSpecificPlayer(player:getPlayerNum()) ~= player then return false end
    local c = item:getContainer()
    if not c or not KnoxActions.isReachable(c, player) then return false end
    local radio = instanceof(item, "Radio")
    if KnoxNet.mp() or (radio and c:getType() == "floor") then
        return KnoxBattery.queue(player, item, remove, battery)
    end
    if not KnoxBattery.available(player, item, true) or (remove and battery)
            or (not remove and not KnoxBattery.cell(player, battery)) then return false end
    if radio then return radioBatteryHere(player, item, c, remove, battery) end
    if KnoxBattery.state(item) then return torchBatteryHere(player, item, remove, battery) end
    return false
end

--- The fullest battery of `list`, or nil.
local function fullest(list)
    local best, bp = nil, -1
    for _, it in ipairs(list or {}) do
        local p = it:getCurrentUsesFloat() or 0
        if p > bp then best, bp = it, p end
    end
    return best
end

local function pickBattery(ref, what, battery)
    local player = ref.view:player()
    if player ~= ref.player or ref.item:getContainer() ~= ref.container then return end
    local status = KnoxBattery.state(ref.item)
    if not status or status.has ~= ref.battery.has then return end
    if what == "take" then
        KnoxGridView.batteryAct(player, ref.item, true, nil)
    elseif what == "put" then
        local it = battery or fullest(ref.battery.spares)
        if it then KnoxGridView.batteryAct(player, ref.item, false, it) end
    end
    ref.battery.spares = nil
    for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
end

--- A thing under the mouse offers its battery slot next to it.
function KnoxGridView:offerBattery()
    local e, ref = self.hovered, self.batteryRef
    -- A non-drainable item other than a radio cannot acquire a battery
    -- while hovered. Forget it on the next change of tile.
    if self.batteryMiss then
        if e and self.batteryMiss == e.item and not ref then return end
        self.batteryMiss = nil
    end
    local picker = KnoxSlotPicker.instance
    -- The picker remembers a cell number on mouse down. Keep the same
    -- object in that cell until release, even across a list refresh.
    if ref and picker and picker.owner == ref and picker.press then return end
    local same = ref and e and ref.item == e.item and ref.container == self.container
    local b, ordinary
    if e and not e.ghost and not e.reserved and #e.items == 1 and not KnoxDrag.isActive()
            and not KnoxSelect.band and not (self.band and self.band.active) then
        b, ordinary = KnoxBattery.state(e.item, same and ref.battery)
        if ordinary then self.batteryMiss = e.item end
    end
    if not b then
        if ref and not KnoxSlotPicker.isOpenFor(ref) then self.batteryRef = nil end
        return
    end
    local now = getTimestampMs()
    if not same then
        ref = setmetatable({view = self, item = e.item, sinceMs = now, container = self.container, battery = b}, TileRef)
        self.batteryRef = ref
    end
    ref.e = e
    if not KnoxSlotPicker.isOpenFor(ref) and (not KnoxLoad or KnoxLoad.panelFor ~= e.item or now - ref.sinceMs < KINDS_HOVER_MS) then return end
    if not b.act then
        ref.player = self:player()
        b.act = function(what, battery) pickBattery(ref, what, battery) end
    end
    -- Author, 2026-10-29. Show the carried spares fullest first. Keep
    -- the sorted list between refreshes while the same light is hovered.
    if not b.spares or now - ref.sparesMs > 500 or ref.epoch ~= KnoxGrid.pendingEpoch then
        local spares, charge = {}, {}
        local inv = ref.player:getInventory()
        local list = inv:getAllTypeRecurse("Base.Battery")
        for i = 0, list:size() - 1 do
            local it = list:get(i)
            local src = it:getContainer()
            if src and KnoxBattery.usable(src, it)
                    and (src == inv or KnoxBattery.available(ref.player, src:getContainingItem())) then
                spares[#spares + 1] = it
                charge[it] = it:getCurrentUsesFloat() or 0
            end
        end
        KnoxSort(spares, function(x, y) return charge[x] > charge[y] end)
        local charges = {}
        for i, it in ipairs(spares) do charges[i] = charge[it] end
        b.spares, b.charges, ref.sparesMs, ref.epoch = spares, charges, now, KnoxGrid.pendingEpoch
    end
    KnoxSlotPicker.wantBattery(ref, getText("IGUI_Knox_Battery"), b, self.playerNum)
end

--- A thing under the mouse: what fits it lights up green in the grids; a magazine
--- or a gun gets its panel next to it (KnoxLoad, the author, 2026-10-30).
function KnoxGridView:offerLoad()
    if not KnoxLoad then return end
    local e = self.hovered
    if not e or e.ghost or KnoxDrag.isActive() or KnoxSelect.band or (self.band and self.band.active) then return end
    -- (the mouse on a part's cell: the part, not the gun - nothing for the gun lights up, 2026-11-14)
    if self:partUnderMouse() then return end
    KnoxLoad.hover(e.item)
    -- (a stack showing its kinds keeps its own panel)
    if self.kindsRef and KnoxSlotPicker.isOpenFor(self.kindsRef) then return end
    KnoxLoad.follow(self.loadRef, e)
    local ref = self.loadRef
    if not ref or ref.item ~= e.item then
        ref = setmetatable({view = self, item = e.item, sinceMs = getTimestampMs()}, TileRef)
        self.loadRef = ref
    end
    ref.e = e
    KnoxLoad.offer(ref, e.item, self:player(), self.playerNum, "right")
end

function KnoxGridView:updateTooltip()
    if KnoxSelect.band or (self.band and self.band.active) then return end   -- drawing a selection frame
    -- (a stack showing its kinds: each of them has its tooltip in the panel; till the
    -- key opens it, the stack's own tooltip with the key's hint - 2026-11-13)
    if self.hovered and self.kindsRef and self.kindsRef.item == self.hovered.item
            and KnoxSlotPicker.isOpenFor(self.kindsRef) then
        for _, it in ipairs(self.hovered.items) do KnoxGridView.fresh[it] = nil end
        return
    end
    -- (the mouse on a cell of a gun's part: that part's own tooltip - the author 2026-11-14)
    local part = self:partUnderMouse()
    if part then
        KnoxTooltip.want(part, self.playerNum)
        return
    end
    if self.hovered then
        -- (a thing with its battery or magazine panel up, or the key for it held:
        -- no tooltip, it lay over the panel's cells - the author, 2026-10-30; the
        -- cells have theirs)
        local e = self.hovered
        local stack = not e.ghost and #e.items > 1 and #KnoxGridView.kindsOf(e) > 1
        local has = stack or (self.batteryRef ~= nil and self.batteryRef.item == e.item)
            or (KnoxLoad ~= nil and not e.ghost and KnoxLoad.panelOf(e.item) ~= nil)
        KnoxTooltip.want(e.item, self.playerNum, KnoxLoad ~= nil and KnoxLoad.tipQuiet(e.item, has), stack)
        for _, it in ipairs(self.hovered.items) do KnoxGridView.fresh[it] = nil end   -- seen
    end
end

function KnoxGridView:onMouseWheel(del)
    if self.parent and self.parent.onMouseWheel then return self.parent:onMouseWheel(del) end
    return false
end

-- Mouse ---------------------------------------------------------------------

local function mouseTile(view, e)
    -- The controller may take over before the next screen tick closes
    -- the inventory. The live news grids have their own character.
    if not view.previewOnly and not KnoxActions.newsViews and Knox and Knox.forPlayer
            and not Knox.forPlayer(view.playerNum) then return false end
    return KnoxDrag.canMove(e, view)
end

--- What a gesture on a tile does is the player's to set (KnoxControls): do the action.
function KnoxGridView:doAction(id, e)
    if not mouseTile(self, e) then return end
    local player = self:player()
    if id == "select" then
        KnoxSelect.toggle(e)
    elseif id == "quickMove" then
        KnoxActions.quickTransfer(e, self, player)
    elseif id == "alt" then
        KnoxActions.alt(e, self, player)
    elseif id == "open" then
        self:onDoubleClick(e)
    elseif id == "menu" then
        self:openMenu(e, self:getMouseX(), self:getMouseY())
    elseif id == "inspect" then
        KnoxInspectWindow.openFor(e.item, self.playerNum)
    end
end

function KnoxGridView:onMouseDown(x, y)
    -- a click in a bag window's grid makes that window the active one
    if self.parent and self.parent.activate then self.parent:activate() end
    local e, cx, cy = self:entityUnderMouse()
    -- (a plain click on a gun's part takes it off: no drag, no select - the author 2026-11-14)
    local part = self:partUnderMouse()
    if part and KnoxControls.mods() == "" then
        self.pressPart = part
        return true
    end
    self.pressPart = nil
    if e then
        self.press = {entity = e, x = getMouseX(), y = getMouseY(), cx = cx - e.x, cy = cy - e.y,
                      mods = KnoxControls.mods()}
    else
        -- on an empty cell: a click drops the selection, a drag draws a
        -- selection frame (as on the Windows desktop); with Ctrl it adds
        local screen = KnoxScreen and KnoxScreen.instance
        local parent = self.parent and self.parent.knoxWindow or self.parent
        local containerWindow = parent and KnoxContainerWindow and KnoxContainerWindow.isOpen(parent.item) == parent
        if screen and screen.startSelectionBand and (parent == screen.inventory
                or (screen.loot and self == screen.loot.view) or containerWindow) then
            screen:startSelectionBand()
        else
            self.band = KnoxSelect.newBand(self:getMouseX(), self:getMouseY())
        end
    end
    return true
end

-- Selection frame --------------------------------------------------------------

local BAND_START_PX = 5

--- Follow the mouse while the frame is drawn: every tile it touches is selected.
function KnoxGridView:updateBand()
    local b = self.band
    if not b then return end
    if not isMouseButtonDown(0) then
        self.band = nil
        return
    end
    if not b.active then
        if math.abs(getMouseX() - b.mx) + math.abs(getMouseY() - b.my) < BAND_START_PX then return end
        b.active = true
    end
    local W, H = self:pxSize()
    b.x1 = math.max(0, math.min(W, self:getMouseX()))
    b.y1 = math.max(0, math.min(H, self:getMouseY()))
    local x0, x1 = math.min(b.x0, b.x1), math.max(b.x0, b.x1)
    local y0, y1 = math.min(b.y0, b.y1), math.max(b.y0, b.y1)
    local sel = {}
    for it in pairs(b.base) do sel[it] = true end
    self:addBandItems(sel, x0, y0, x1, y1)
    KnoxSelect.items = sel
end

function KnoxGridView:addBandItems(sel, x0, y0, x1, y1)
    if x0 >= x1 or y0 >= y1 then return end
    for _, e in ipairs(self.layout.placed) do
        -- (not what a search has not found yet: a frame over it took it along)
        if not e.ghost and not e.reserved and not (KnoxSearch and KnoxSearch.isHidden(e.item, e)) then
            local ex0, ey0, ew, eh = self:tileRect(e)
            if ex0 and ex0 < x1 and ex0 + ew > x0 and ey0 < y1 and ey0 + eh > y0 then
                for _, it in ipairs(e.items) do sel[it] = true end
            end
        end
    end
end

function KnoxGridView.drawSelectionBand(ui, b, ox, oy)
    if not b or not b.active or not b.x1 then return end
    local x, y = math.min(b.x0, b.x1) - ox, math.min(b.y0, b.y1) - oy
    local w, h = math.abs(b.x1 - b.x0), math.abs(b.y1 - b.y0)
    if w <= 0 or h <= 0 then return end
    local c = T.color.accent
    ui:drawRect(x, y, w, h, 0.10, c.r, c.g, c.b)
    if math.min(w, h) <= 6 then
        T.rect(ui, x, y, w, h, c, 0.9)
    else
        T.tileFrame(ui, x, y, w, h, c, 0.9, 3)
    end
end

function KnoxGridView:drawBand()
    KnoxGridView.drawSelectionBand(self, self.band, 0, 0)
end

-- A remote take or a stack change can happen between press and release.
-- Match this press against the live grid. Two distinct presses may still
-- click two different items of the same kind (MP audit, 2026-12-30).
local function heldTile(view, press)
    local old, layout = press.entity, view.layout
    local e = layout and layout:cellAt(old.x, old.y)
    if not e or e.item ~= old.item or not mouseTile(view, e) then return end
    if e ~= old then
        if #e.items ~= #old.items then return end
        for i, it in ipairs(e.items) do if it ~= old.items[i] then return end end
    end
    return e
end

function KnoxGridView:onMouseMove(dx, dy)
    if self.band then self:updateBand() return end
    local p = self.press
    if p and not KnoxDrag.isActive() and isMouseButtonDown(0) then
        if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) >= DRAG_START_PX then
            p.entity = heldTile(self, p)
            if not p.entity then self.press = nil return end
            -- a selected tile drags the rest of the selection along
            local extras = {}
            if KnoxSelect.isSelected(p.entity) then
                for _, g in ipairs(KnoxSelect.group(p.entity, self, KnoxActions.allViews())) do
                    if g.entity.item ~= p.entity.item then table.insert(extras, g) end
                end
            end
            KnoxDrag.start(p.entity, self, p.cx, p.cy, extras)
            self.press = nil
        end
    end
end

function KnoxGridView:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function KnoxGridView:onMouseUp(x, y)
    if self.band then
        self.band = nil
        return true
    end
    if KnoxDrag.isActive() then
        local tx, ty = self:dropCell()
        KnoxDrag.drop(self, tx, ty, self:player())
        self:markDirty()
        if self.parent and self.parent.markAllDirty then self.parent:markAllDirty() end
        return true
    end
    local pp = self.pressPart
    self.pressPart = nil
    if pp then
        local part, weapon = self:partUnderMouse()
        if part == pp then self:removePart(part, weapon) end
        return true
    end
    local p = self.press
    self.press = nil
    if p then
        p.entity = heldTile(self, p)
        if not p.entity then
            if self.container then KnoxGridView.lastClicks[self.container] = nil end
            return true
        end
        -- the second click of a double click, with the same keys held, on a tile
        -- of the same kind (the first may have moved the very tile away)
        local now = getTimestampMs()
        local kind = p.entity.item:getFullType()
        local last = KnoxGridView.lastClicks[self.container]
        if last and last.mods == p.mods and last.type == kind and now - last.ms < DOUBLE_CLICK_MS then
            local act2 = KnoxControls.actionFor("mouse", p.mods .. "lmb2")
            if act2 then
                KnoxGridView.lastClicks[self.container] = nil
                self:doAction(act2, p.entity)
                return true
            end
        end
        -- (only the last click is kept: the table no longer grows with every
        -- container clicked - SΞNSΞI's report, 2026-10-28)
        KnoxGridView.lastClicks = {[self.container] = {ms = now, mods = p.mods, type = kind}}
        -- a click with what was held when it began: its own action
        local act = KnoxControls.actionFor("mouse", p.mods .. "lmb")
        if act then
            self:doAction(act, p.entity)
            return true
        end
        if p.mods == "" and not KnoxSelect.isSelected(p.entity) then KnoxSelect.clear() end
    end
    return true
end

function KnoxGridView:onMouseUpOutside(x, y)
    self.press = nil
    self.pressPart = nil
    self.band = nil
end

function KnoxGridView:onDoubleClick(e)
    -- a bag, box or kit: open (or close) its window
    if instanceof(e.item, "InventoryContainer") and e.item:getInventory() then
        KnoxContainerWindow.toggle(e.item, self.playerNum)
        return
    end
    local page = getPlayerInventory(self.playerNum)
    if page and page.inventoryPane then
        page.inventoryPane:doContextualDblClick(e.item)
    end
end

function KnoxGridView:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end   -- (an item is held: the button may turn it, see KnoxDragLayer)

    local e = self:entityUnderMouse()
    if not e then return true end
    local act = KnoxControls.actionFor("mouse", KnoxControls.mods() .. "rmb")
    if act then self:doAction(act, e) end
    return true
end

--- The game's item menu for a tile (for the whole selection, if the tile is in it).
function KnoxGridView:openMenu(e, x, y)
    local player = self:player()
    local isInInv = self.container:isInCharacterInventory(player)
    -- a selected tile: the menu works on the whole selection
    local items, entries = {}, {}
    for _, g in ipairs(KnoxSelect.group(e, self, KnoxActions.allViews())) do
        local list = g.entity.items
        for _, it in ipairs(list) do table.insert(items, it) end
        -- a stack goes to the game's menu as its own list does it: one entry,
        -- a group whose first item is there twice (its header). Given item by
        -- item, the menu counted a stack as many things and left out what it
        -- offers for one thing only ("Merge all" of thread, renaming a key...).
        if #list == 1 then
            table.insert(entries, list[1])
        else
            local group = {list[1]}
            for _, it in ipairs(list) do table.insert(group, it) end
            table.insert(entries, {items = group, count = #list, name = list[1]:getName(),
                                   cat = list[1]:getDisplayCategory() or list[1]:getCategory()})
        end
    end
    if #entries == 0 then return true end
    if KnoxContextMenu then KnoxContextMenu.setTarget(items, self.playerNum) end
    ISInventoryPaneContextMenu.createMenu(self.playerNum, isInInv, entries,
        self:getAbsoluteX() + x, self:getAbsoluteY() + y)
    return true
end

-- Invalidate recorded grid cells when DEV reloads their painter.
function KnoxGridView.knoxHotReload()
    T.listEpoch = T.listEpoch + 1
end
