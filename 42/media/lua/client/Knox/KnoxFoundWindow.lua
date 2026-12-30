-- "Found": everything the search by name has found, in one window, grouped by
-- where it lies - so that nobody has to go through the containers one by one.
-- Opened by the button next to the search field (KnoxScreen). A group per
-- container: the surroundings' ones first (only those looked into, as their
-- numbers in the list), then the character's own bags, a bag inside another
-- as a group of its own. "Take all" puts everything found around into the
-- character's bags.
--
-- The tiles are the real things, shown here: dragged out, they move from where
-- they lie; Shift+click takes one to the other side; the right button gives
-- its menu; a double click uses it (or opens a bag). The window follows the
-- search as it is typed and closes when it is emptied.

require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxGridView"
require "Knox/KnoxActions"
require "Knox/KnoxWindowDrag"

KnoxFoundWindow = ISPanel:derive("KnoxFoundWindow")
local W = KnoxFoundWindow
local T = KnoxTheme

W.instance = nil
local COLS = 8                -- cells across
local REBUILD_MS = 300        -- what is found is gathered again this often
local DRAG_START_PX = 5
local DOUBLE_CLICK_MS = 350
local MAX_DEPTH = 3           -- same depth as KnoxGridView.countIn, including the root

--- Containers to look in, in order: {container, name, mine}. When only the
--- button needs a number, count on this walk instead (audit, 2026-12-30).
local function sources(screen, player, q)
    local out, seen, n = not q and {}, {}, 0
    local function add(c, name, mine, depth)
        if not c or seen[c] then return end
        seen[c] = true
        if out then
            table.insert(out, {container = c, name = name, mine = mine})
            if depth >= MAX_DEPTH then return end
        end
        -- the bags lying in it, each a group of its own
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            local bag = depth < MAX_DEPTH and instanceof(it, "InventoryContainer")
            if (q or bag) and not it:isHidden() and not (KnoxSearch and KnoxSearch.unseen(it)) then
                local hit = q and KnoxGridView.hit(it, q)
                if (hit or bag) and not KnoxGrid.isEquippedNow(it, player) then
                    if hit then n = n + 1 end
                    if bag then add(it:getInventory(), out and it:getDisplayName(), mine, depth + 1) end
                end
            end
        end
    end
    -- around: only what has been looked into (nobody knows what is in the rest)
    local loot = screen.loot
    for _, c in ipairs(loot and loot.containers or {}) do
        local cont = c.container
        if cont and not c.locked and (cont:getType() == "floor" or KnoxLootPanel.isSeen(cont)) then
            add(cont, c.name, false, 1)
        end
    end
    -- the character's: the pockets and every bag on it, by the inventory column's titles
    for _, s in ipairs(screen.inventory and screen.inventory.sections or {}) do
        add(s.view.container, s.title, true, 1)
    end
    return out or n
end

function W:new(screen, playerNum)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.screen = screen
    o.playerNum = playerNum
    o.background = false
    o.moveWithMouse = false   -- moved by its header, see KnoxWindowDrag
    o.groups = {}
    o.tileBounds, o.closeBounds, o.takeBounds, o.takeStyle = {}, {}, {}, {}
    o.total = 0
    o.scroll = 0
    o.builtMs = 0
    return o
end

function W:player()
    return getSpecificPlayer(self.playerNum)
end

-- (asked a dozen times a frame: kept while the sizes stay; only read)
local metricsOf
function W:metrics()
    local mm = metricsOf
    if mm and mm.cell == T.cell and mm.pad == T.pad then return mm end
    local m = {cell = T.cell, pad = T.pad}
    metricsOf = m
    -- (taller than a bag window's: bigger buttons, plates and title - asked 2026-10-14)
    m.frame = 2                    -- the window's frame, drawn inside its edge
    m.headerH = math.floor(T.cell * 0.72 + 0.5) + m.frame
    m.headH = m.headerH - m.frame  -- the header's own band, under the frame
    m.barH = math.floor(T.cell * 0.6 + 0.5)   -- a group's title bar
    m.w = COLS * T.cell + 1 + T.pad * 2
    return m
end

-- Author's audit, 2026-12-30. Occupied cells only grow while packing one
-- group. For each size, resume after its last fit. The row below the
-- bottom is always free, even in a search longer than 201 rows.
local function place(occ, nextSlot, rows, w, h)
    local size = h * COLS + w
    local first = nextSlot[size] or 0
    local row = math.floor(first / COLS)
    local start = first - row * COLS
    for y = row, rows do
        for x = start, COLS - w do
            local free = true
            for yy = y, y + h - 1 do
                for xx = x, x + w - 1 do
                    if occ[yy * COLS + xx] then free = false break end
                end
                if not free then break end
            end
            if free then
                for yy = y, y + h - 1 do
                    for xx = x, x + w - 1 do occ[yy * COLS + xx] = true end
                end
                nextSlot[size] = y * COLS + x + w
                return x, y
            end
        end
        start = 0
    end
end

local function bigger(a, b)
    local sa, sb = a.w * a.h, b.w * b.h
    if sa ~= sb then return sa > sb end
    return a.item:getFullType() < b.item:getFullType()
end

-- A stack can hold keys with different names. The button counts only
-- matching, known items. Take, drag and the right-click menu must use
-- exactly those items, without changing the stack or its grid.
local function foundTile(e, q, container, old)
    if e.reserved then return end
    local items = e.items
    local part
    for i, it in ipairs(items) do
        if not (KnoxSearch and KnoxSearch.unseen(it)) and KnoxGridView.hit(it, q) then
            if part then part[#part + 1] = it end
        elseif not part then
            if #items == 1 then return end
            part = {}
            for k = 1, i - 1 do part[k] = items[k] end
        end
    end
    items = part or items
    if not items[1] then return end
    -- This is a new, read-only grid, even when nothing in it changed.
    -- Keep only an exact match, including every member in the same order.
    if old and old.item == items[1] and #old.items == #items and old.part == (part ~= nil)
            and old.w == e.w and old.h == e.h and old.r == e.r and old.ghost == e.ghost
            and old.x == e.x and old.y == e.y and not old.stackUndo then
        local same = true
        for i = 2, #items do
            if old.items[i] ~= items[i] then same = false break end
        end
        if same then return old end
    end
    if not part then
        local snapshot = {}
        for i = 1, #items do snapshot[i] = items[i] end
        items = snapshot
    end
    return {item = items[1], items = items, w = e.w, h = e.h, r = e.r, ghost = e.ghost,
        x = e.x, y = e.y, part = part ~= nil, sourceContainer = container}
end

-- The groups live on from one gathering to the next (by their container), so
-- that what changes moves instead of jumping: a thing that is gone fades out
-- where it lay, a new one settles in, a group no longer there fades out as the
-- ones under it slide up, a new group fades in. A thing being moved (a drag,
-- Take all) is shown as the grids show it - faded, with the move's progress -
-- until the move is done.
local FADE_MS = 200          -- a group or a thing coming or going
local SETTLE_MS = 160        -- a new thing dropping into its cell
local SLIDE_MS = 90          -- groups sliding to their new places (the time constant)

--- Gather what is found, now, and lay it out.
function W:rebuild()
    local q = self.previewSources and self.previewQuery or KnoxGridView.query()
    local player = self:player()
    local now = getTimestampMs()
    self.builtMs = now
    self.query = q
    self.canTake = false
    local old, oldBy, fresh = self.groups, {}, {}
    for _, g in ipairs(old) do oldBy[g.container] = g end
    if q and (player or self.previewSources) then
        for _, src in ipairs(self.previewSources or sources(self.screen, player)) do
            local L = KnoxGrid.build(src.container, player, true)
            local o = oldBy[src.container]
            local same = o and not o.gone and o.inputs
            local inputs = {}
            for _, e in ipairs(L.placed) do
                -- (a thing on its way out of here: its faded copy, which the grid
                -- also shows; what is on its way in shows where it comes from)
                local previous = same and o.inputs[#inputs + 1]
                local tile = foundTile(e, q, src.container, previous)
                if tile then
                    if not src.mine and not tile.ghost then self.canTake = true end
                    if tile ~= previous then same = false end
                    inputs[#inputs + 1] = tile
                end
            end
            if same and #inputs == #o.inputs then
                o.src = src
                fresh[#fresh + 1] = o
            elseif #inputs > 0 then
                -- biggest first, packed into a strip as wide as the window
                local tiles = {}
                for i = 1, #inputs do tiles[i] = inputs[i] end
                KnoxSort(tiles, bigger)
                local occ, nextSlot, rows, n = {}, {}, 0, 0
                for _, e in ipairs(tiles) do
                    local w, h = KnoxGrid.dims(e, e.r)
                    if w > COLS then w, h = h, w end
                    w = math.min(w, COLS)
                    e.fx, e.fy = place(occ, nextSlot, rows, w, h)
                    e.fw, e.fh = w, h
                    rows = math.max(rows, e.fy + h)
                    n = n + #e.items
                end
                table.insert(fresh, {src = src, inputs = inputs, tiles = tiles, rows = rows, n = n,
                    countText = tostring(n), container = src.container})
            end
        end
    end
    -- carry the groups over: what they showed, where they are, how solid
    local seen = {}
    for _, g in ipairs(fresh) do
        local o = oldBy[g.container]
        seen[g.container] = true
        if o and o ~= g and not o.gone then
            g.y, g.a, g.plate = o.y, o.a, o.plate
            g.leaving = o.leaving or {}
            g.arrive = o.arrive or {}
            local was, has = {}, {}
            for _, e in ipairs(o.tiles) do was[e.item] = e end
            for _, e in ipairs(g.tiles) do has[e.item] = e end
            for i = #g.leaving, 1, -1 do
                if has[g.leaving[i].e.item] then table.remove(g.leaving, i) end
            end
            for item, e in pairs(was) do
                if not has[item] then
                    g.arrive[item] = nil
                    table.insert(g.leaving, {e = e, ms = now})
                end
            end
            for item in pairs(has) do
                if not was[item] then g.arrive[item] = now end
            end
        elseif o ~= g then
            g.a, g.leaving, g.arrive = 0, {}, {}   -- (a new group: fades in where it belongs)
        end
    end
    -- groups that are gone stay a moment, fading, where they were
    local merged = fresh
    for i, o in ipairs(old) do
        if not seen[o.container] then
            if not o.gone then o.gone, o.goneMs = true, now end
            -- after the group that was before it, if it is still there
            local at = 1
            for k = i - 1, 1, -1 do
                local before = old[k].container
                for mi, mg in ipairs(merged) do
                    if mg.container == before then at = mi + 1 break end
                end
                if at > 1 then break end
            end
            table.insert(merged, math.min(at, #merged + 1), o)
        end
    end
    self.groups = merged
    self.total = 0
    for _, g in ipairs(merged) do
        if not g.gone then self.total = self.total + g.n end
    end
end

--- A group's height: its bar, its cells, the gap under it.
local function groupH(m, g)
    return m.barH + g.rows * T.cell + 1 + T.pad
end

--- Every frame: groups fade in or out and slide to their places; the window
--- follows the height of what it holds, up to the screen, then scrolls.
function W:animate()
    local m = self:metrics()
    local now = getTimestampMs()
    local dt = math.max(0, math.min(100, now - (self.animMs or now)))
    self.animMs = now
    local instant = T.animOn and not T.animOn("anim.found")
    local fade = instant and 1 or math.min(1, dt / FADE_MS)
    local k = instant and 1 or math.min(1, dt / SLIDE_MS)
    local keep = 0
    local y = 0
    for _, g in ipairs(self.groups) do
        if g.gone then
            g.a = math.max(0, (g.a or 1) - fade)
        else
            g.a = math.min(1, (g.a or 0) + fade)
        end
        if not (g.gone and g.a <= 0) then
            keep = keep + 1
            self.groups[keep] = g
            if g.y == nil then g.y = y end
            g.y = g.y + (y - g.y) * k
            if math.abs(y - g.y) < 0.5 then g.y = y end
            -- (a group going takes less and less room)
            local share = g.gone and (g.a * g.a) or 1
            y = y + groupH(m, g) * share
        end
    end
    for i = #self.groups, keep + 1, -1 do self.groups[i] = nil end
    self.contentH = y
    local maxH = self.previewMaxH or self.screen:getHeight() - self:getY() - T.cell
    local h = m.headerH + T.pad + math.max(T.cell, math.floor(y + 0.5))
    self:setWidth(m.w)
    self:setHeight(math.max(m.headerH + T.cell, math.min(h, maxH)))
    self.scroll = math.max(0, math.min(self.scroll, self.contentH - (self:getHeight() - m.headerH - T.pad)))
end

--- Number of things found, for the button (counted by the window's own rule).
function W.count(screen)
    local w = W.instance
    local q = KnoxGridView.query()
    if w and w.screen == screen and w.query == q then return w.total end
    local player = screen:player()
    if not q or not player then return 0 end
    return sources(screen, player, q)
end

-- Geometry ---------------------------------------------------------------------------

-- The header: the title starts where the groups' names do; its buttons sit at
-- the window's right edge (inside the 2 px frame) and keep the bar's margin
-- (T.barMargin) above, below, between them and from that edge.

--- Right edge of the groups' count plates (and of the header's close cross).
function W:rightEdge()
    local m = self:metrics()
    return T.pad + COLS * T.cell + 1 - T.barMargin(m.barH)
end

function W:closeRect()
    local m = self:metrics()
    local mg = T.barMargin(m.headH)
    local s = m.headH - mg * 2
    local r = self.closeBounds
    r[1], r[2], r[3], r[4] = self:getWidth() - m.frame - mg - s, m.frame + mg, s, s
    return r
end

--- "Take all": as tall as the close cross, a margin left of it.
function W:takeRect(c)
    c = c or self:closeRect()
    local mg = T.barMargin(self:metrics().headH)
    local text = T.upper(getText("IGUI_Knox_TakeFound"))
    -- (its caption with the same room each side as above and below it)
    local pad = math.floor(c[4] * 0.5 + 0.5)
    local w = T.measure(T.fontCaps, text) + pad * 2
    local r = self.takeBounds
    r[1], r[2], r[3], r[4] = c[1] - mg - w, c[2], w, c[4]
    return r, text
end

--- Top-left of the group's tiles area and of a tile, in the window.
function W:tileRect(g, e, r)
    local m = self:metrics()
    local x = T.pad + e.fx * T.cell + 1
    local y = m.headerH + T.pad + math.floor((g.y or 0) + 0.5) + m.barH + e.fy * T.cell + 1 - self.scroll
    r = r or {}
    r[1], r[2], r[3], r[4] = x, y, e.fw * T.cell - 1, e.fh * T.cell - 1
    return r
end

local function inBody(w, mx, my)
    return not w.foldMs and not w.previewSources and mx >= 0 and mx < w:getWidth()
        and my >= w:metrics().headerH + 1 and my < w:getHeight()
end

function W:tileAt(mx, my)
    if not inBody(self, mx, my) then return nil end
    local m = self:metrics()
    local x = mx - T.pad - 1
    if x < 0 or x >= COLS * T.cell then return nil end
    local y = my - m.headerH - T.pad - m.barH - 1 + self.scroll
    for _, g in ipairs(self.groups) do
        local dy = y - math.floor((g.y or 0) + 0.5)
        if not g.gone and dy >= 0 and dy < g.rows * T.cell then
            for _, e in ipairs(g.tiles) do
                -- (a thing being moved can't be taken: as in the grids)
                if not e.ghost and dy >= e.fy * T.cell and dy < (e.fy + e.fh) * T.cell - 1
                        and x >= e.fx * T.cell and x < (e.fx + e.fw) * T.cell - 1 then return e, g end
            end
        end
    end
    return nil
end

--- The card of a group in the window: {x, y, w, h}.
function W:cardRect(g)
    local m = self:metrics()
    local gy = m.headerH + T.pad + math.floor((g.y or 0) + 0.5) - self.scroll
    return {T.pad, gy, COLS * T.cell + 1, m.barH + g.rows * T.cell + 1}
end

--- The group whose card is at mx, my (a thing held over it goes into its container).
function W:groupAt(mx, my)
    if not inBody(self, mx, my) then return nil end
    for _, g in ipairs(self.groups) do
        if not g.gone and T.inRect(mx, my, self:cardRect(g)) then return g end
    end
    return nil
end

-- A remote player can take the stack, its bag, or the container itself
-- between scans. Verify the source at the action, not just at mouse-down.
local function reachable(g, player)
    if not player or g.gone or not KnoxActions.isReachable(g.container, player) then return false end
    local mine = g.container == player:getInventory() or g.container:isInCharacterInventory(player)
    return mine == g.src.mine
end

local function current(e, g, player, checked)
    if not KnoxDrag.canMove(e, g) or (not checked and not reachable(g, player)) then return false end
    for _, it in ipairs(e.items) do
        if it:isHidden() or KnoxGrid.isEquippedNow(it, player) or (KnoxSearch and KnoxSearch.unseen(it)) then
            return false
        end
    end
    return true
end

--- Things around to take (not on the character already, not being moved).
function W:aroundTiles()
    local out = {}
    local player = self:player()
    for _, g in ipairs(self.groups) do
        if not g.src.mine and reachable(g, player) then
            for _, e in ipairs(g.tiles) do
                if current(e, g, player, true) then table.insert(out, e) end
            end
        end
    end
    return out
end
-- Drawing ----------------------------------------------------------------------------

local function drawTile(ui, e, r, hover, a)
    a = a or 1
    local item = e.item
    -- being moved: faded, with the move's progress over it (as the grids show it)
    if e.ghost then a = a * 0.4 end
    local picked = not e.ghost and KnoxSelect.isSelected(e)
    -- (the category's glow, as on the grids' tiles - it stayed flat here, the author 2026-11-14)
    T.tileFill(ui, r[1], r[2], r[3], r[4], 1, T.category[T.categoryOf(item)], a)
    local c = T.color.accent
    -- (every tile here has a sand frame - it was found; a picked one is lit
    -- and framed in white over it)
    ui:drawRect(r[1], r[2], r[3], r[4], (picked and 0.22 or 0.08) * a, c.r, c.g, c.b)
    if hover then ui:drawRect(r[1], r[2], r[3], r[4], 0.06 * a, 1, 1, 1) end
    local side = math.floor(math.min(r[3], r[4]) * 0.85)
    -- (a stack: the picture a little up over its count's plate - the author 2026-11-13)
    local up = #e.items > 1 and T.countLift() or 0
    ISInventoryItem.renderItemIcon(ui, item, r[1] + math.floor((r[3] - side) / 2), r[2] + math.floor((r[4] - side) / 2) - up, a, side, side)
    local fc = (hover or picked) and T.color.bright or c
    T.tileFrame(ui, r[1], r[2], r[3], r[4], fc, a)
    if #e.items > 1 then
        T.tileCount(ui, r[1], r[2], r[3], r[4], tostring(#e.items), nil, T.color.bright, fc, a)
    end
    if e.ghost then
        local _, p = KnoxGrid.pendingOf(e.item)
        if p then T.progress(ui, r[1], r[2], r[3], r[4], p) end
    end
end
function W:prerender()
    self.knoxAnimKey = "anim.found"
    local q = self.previewSources and self.previewQuery or KnoxGridView.query()
    -- the search emptied: it folds back into its button
    if not q and not self.previewSources and not self.foldMs then self:close() end
    local br = self.previewAnchor or (self.screen.foundRect and self.screen:foundRect())
    local sx = br and (self.screen:getAbsoluteX() + br[1])
    local sy = br and (self.screen:getAbsoluteY() + br[2])
    if self.foldMs then
        T.unfold(self, sx, sy, br and br[3], br and br[4])
        return
    end
    local now = getTimestampMs()
    if q ~= self.query or now < self.builtMs or now - self.builtMs > REBUILD_MS then self:rebuild() end
    self:animate()
    -- it unfolds out of its button on the top bar
    if T.unfold(self, sx, sy, br and br[3], br and br[4]) then return end

    local m = self:metrics()
    local w, h = self:getWidth(), self:getHeight()
    local ft = T.fontH(T.fontText)
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()
    self:drawRect(4, 6, w, h, 0.45, 0, 0, 0)
    T.rect(self, 0, 0, w, h, T.color.window)
    T.rect(self, 0, 0, w, m.headerH, T.color.header)
    T.rect(self, 0, m.headerH, w, 1, T.color.border)
    T.tileFrame(self, 0, 0, w, h, T.color.accent)

    -- header: the title with what is searched, how much is found (a plate as
    -- the surroundings' list has), Take all, close
    local cr = self:closeRect()
    local tr, takeText = self:takeRect(cr)
    local canTake = self.canTake
    local takeHot = over and T.inRect(mx, my, tr) and canTake
    self.takeStyle.hover, self.takeStyle.disabled = takeHot, not canTake
    T.button(self, tr, "", self.takeStyle)
    if takeHot then T.tileFrame(self, tr[1], tr[2], tr[3], tr[4], T.color.accent) end   -- (sand frames are 2 px)
    local tc = takeHot and T.color.accent or T.color.text
    T.inkCentre(self, takeText, tr[1], tr[2], tr[3], tr[4], tc.r, tc.g, tc.b, canTake and 1 or 0.3, T.fontCaps)
    T.closeButton(self, cr[1], cr[2], cr[3], over and T.inRect(mx, my, cr))
    self.totalPlate = self.totalPlate or {}
    -- (a pixel inside the buttons' height above and below: a solid plate looks
    -- taller than a framed button of the same size)
    local px = T.countPlate(self, self.totalPlate, tostring(self.total), tr[1] - T.barMargin(m.headH), m.frame, m.headH, self.total > 0, 1)
    local term = self.previewQuery or (self.screen.searchBox and self.screen.searchBox:getText()) or ""
    local title = T.upper(getText("IGUI_Knox_FoundTitle", term))
    -- (from where the groups' names start)
    -- (in the header's band under the frame, in the tabs' bigger capitals)
    T.inkLeft(self, T.fit(title, T.fontTab, px - T.pad - 8 - 12), T.pad + 8, m.frame, m.headH, T.color.text, T.fontTab)
    -- the groups, clipped to the body
    local bodyY = m.headerH + 1
    self:setStencilRect(0, bodyY, w, h - bodyY)
    self.hoverTile = nil
    if self.total == 0 and #self.groups == 0 then
        T.textCentre(self, getText("IGUI_Knox_FoundNone"), math.floor(w / 2), bodyY + T.pad + math.floor((T.cell - ft) / 2), T.color.dim, T.fontText)
    end
    local r = self.tileBounds
    local cell = T.cell
    for _, g in ipairs(self.groups) do
        local ga = g.a or 1
        ga = ga * ga * (3 - 2 * ga)
        local gy = m.headerH + T.pad + math.floor(g.y + 0.5) - self.scroll
        local gx, gw = T.pad, COLS * T.cell + 1
        local gh = m.barH + g.rows * T.cell + 1
        local visible = gy < h + 2 and gy + gh > bodyY - 2
        if visible then
            -- each container a card of its own: a title bar (its name, its count
            -- on a plate) over a grid of cells, framed, a gap to the next one
            T.rect(self, gx, gy, gw, m.barH, T.color.header, ga)
            T.rect(self, gx, gy + m.barH - 1, gw, 1, T.color.border, ga)
            g.plate = g.plate or {}
            local px = T.countPlate(self, g.plate, g.countText, self:rightEdge(), gy, m.barH, true, nil, ga)
            local name = T.upper(g.src.name or "?")
            if g.src.mine then name = name .. "  " .. T.upper(getText("IGUI_Knox_FoundMine")) end
            -- (the character's own containers in sand: name and card frame - the author's wish, 2026-10-15)
            T.inkLeft(self, T.fit(name, T.fontCaps, px - gx - 16), gx + 8, gy, m.barH, g.src.mine and T.color.accent or T.color.text, T.fontCaps, ga)
            -- the cells, lined as a grid is
            local ay = gy + m.barH
            T.rect(self, gx, ay, gw, g.rows * T.cell + 1, T.color.cell, T.gridAlpha() * ga)
            local line, la = T.color.line, T.gridLineAlpha() * ga
            for i = 0, COLS do self:drawRect(gx + i * T.cell, ay, 1, g.rows * T.cell + 1, la, line.r, line.g, line.b) end
            local first = math.max(0, math.floor((bodyY - ay) / cell))
            local last = math.min(g.rows, math.floor((h - ay) / cell))
            for j = first, last do self:drawRect(gx, ay + j * cell, gw, 1, la, line.r, line.g, line.b) end
            for _, e in ipairs(g.tiles) do
                local y = ay + e.fy * cell + 1
                local ta = ga
                -- just come: it drops into its cell from a little above, fading in
                local came = g.arrive and g.arrive[e.item]
                if came then
                    local t = T.anim(math.min(1, (now - came) / SETTLE_MS), "anim.found")
                    if t >= 1 then
                        g.arrive[e.item] = nil
                    else
                        local k = (1 - t) * (1 - t)
                        y = y - math.floor(cell * 0.22 * k + 0.5)
                        ta = ta * (0.35 + 0.65 * t)
                    end
                end
                if y < h and y + e.fh * cell - 1 > bodyY then
                    r[1], r[2], r[3], r[4] = gx + e.fx * cell + 1, y, e.fw * cell - 1, e.fh * cell - 1
                    local hover = not g.gone and not e.ghost and over and my >= bodyY and my < h
                        and T.inRect(mx, my, r) and not KnoxDrag.isActive()
                    if hover then self.hoverTile, self.hoverMine = e, g.src.mine end
                    drawTile(self, e, r, hover, ta)
                end
            end
        elseif not g.plate or g.plate.text ~= g.countText then
            -- A count starts rolling when it changes even while scrolled away.
            g.plate = g.plate or {}
            T.countPlate(self, g.plate, g.countText, self:rightEdge(), gy, m.barH, true, nil, ga)
        end
        -- gone from it: fading out where it lay
        local stay = 0
        for _, l in ipairs(g.leaving) do
            local t = T.anim(math.min(1, (now - l.ms) / FADE_MS), "anim.found")
            if t < 1 then
                self:tileRect(g, l.e, r)
                if r[2] < h and r[2] + r[4] > bodyY then
                    local k = (1 - t) * (1 - t)
                    drawTile(self, l.e, r, false, ga * k)
                end
                stay = stay + 1
                g.leaving[stay] = l
            end
        end
        for j = #g.leaving, stay + 1, -1 do g.leaving[j] = nil end
        if visible then
            if self.previewSources then
                local edge = g.src.mine and T.color.accent or T.color.tileEdge
                T.tileFrame(self, gx - 2, gy - 2, gw + 4, gh + 4, edge, ga, 3)
            elseif g.src.mine then
                T.tileFrame(self, gx, gy, gw, gh, T.color.accent, ga)
            else
                T.border(self, gx, gy, gw, gh, T.color.tileEdge, ga)
            end
            -- a thing held over the card: let go, it goes into that container
            -- (green: it may, red: it may not - no room, a bag into a bag...)
            if KnoxDrag.isActive() and not g.gone and over and my >= bodyY and my < h
                    and mx >= gx and mx < gx + gw and my >= gy and my < gy + gh then
                local dc = KnoxDrag.canDropInto(g.container, self:player()) and T.color.ok or T.color.bad
                self:drawRect(gx, gy, gw, gh, 0.16, dc.r, dc.g, dc.b)
                T.tileFrame(self, gx, gy, gw, gh, dc)
            end
        end
    end
    -- the selection frame being drawn
    local b = self.band
    if b and b.active and b.x1 then
        local c = T.color.accent
        local x0, y0 = math.min(b.x0, b.x1), math.min(b.y0, b.y1)
        local bw, bh = math.abs(b.x1 - b.x0), math.abs(b.y1 - b.y0)
        self:drawRect(x0, y0, bw, bh, 0.10, c.r, c.g, c.b)
        self:drawRectBorder(x0, y0, bw, bh, 0.9, c.r, c.g, c.b)
    end
    self:clearStencilRect()
    if self.hoverTile and not (b and b.active) then KnoxTooltip.want(self.hoverTile.item, self.playerNum) end
end

-- Selection, as in the grids: Ctrl+click picks a tile, a frame drawn from an
-- empty place picks every tile it touches (with Ctrl: adds to what is picked).
-- The picked things are KnoxSelect's, the same as the grids' (asked for by the
-- author, 2026-10-15).

local BAND_START_PX = 5

--- The window's tiles that are picked, as {e, g}.
function W:picked()
    local out = {}
    local player = self:player()
    for _, g in ipairs(self.groups) do
        if not g.gone then
            for _, e in ipairs(g.tiles) do
                if KnoxSelect.isSelected(e) and current(e, g, player) then table.insert(out, {e = e, g = g}) end
            end
        end
    end
    return out
end

function W:updateBand()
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
    local m = self:metrics()
    b.x1 = math.max(0, math.min(self:getWidth(), self:getMouseX()))
    b.y1 = math.max(m.headerH + 1, math.min(self:getHeight(), self:getMouseY()))
    local x0, x1 = math.min(b.x0, b.x1), math.max(b.x0, b.x1)
    local y0, y1 = math.min(b.y0, b.y1), math.max(b.y0, b.y1)
    local sel = {}
    for it in pairs(b.base) do sel[it] = true end
    for _, g in ipairs(self.groups) do
        if not g.gone then
            for _, e in ipairs(g.tiles) do
                if not e.ghost then
                    local r = self:tileRect(g, e, self.tileBounds)
                    if r[1] < x1 and r[1] + r[3] > x0 and r[2] < y1 and r[2] + r[4] > y0
                            and current(e, g, self:player()) then
                        for _, it in ipairs(e.items) do sel[it] = true end
                    end
                end
            end
        end
    end
    KnoxSelect.items = sel
end

-- Mouse -------------------------------------------------------------------------------

function W:onMouseDown(x, y)
    if self.foldMs or self.previewSources or x < 0 or y < 0 or x >= self:getWidth() or y >= self:getHeight() then return true end
    local m = self:metrics()
    if T.inRect(x, y, self:closeRect()) then
        self:close()
        return true
    end
    if self.query ~= KnoxGridView.query() then return true end
    local tr = self:takeRect()
    if T.inRect(x, y, tr) then
        local tiles = self:aroundTiles()
        if #tiles > 0 then
            getSoundManager():playUISound("UIActivateButton")
            KnoxActions.moveTiles(tiles, KnoxActions.playerViews(), self:player(), true)
            self.builtMs = 0
        end
        return true
    end
    local e, g = self:tileAt(x, y)
    if e then
        self.press = {e = e, g = g, x = getMouseX(), y = getMouseY(), mods = KnoxControls.mods(), query = self.query}
        return true
    end
    if y < m.headerH + 1 then
        KnoxWindowDrag.begin(self, x, y, m.headerH)
        return true
    end
    -- an empty place: a click drops what is picked, a drag draws a frame (with Ctrl it adds)
    local ctrl = isKeyDown(Keyboard.KEY_LCONTROL) or isKeyDown(Keyboard.KEY_RCONTROL)
    if not ctrl then KnoxSelect.clear() end
    local base = {}
    for it in pairs(KnoxSelect.items) do base[it] = true end
    self.band = {x0 = x, y0 = y, mx = getMouseX(), my = getMouseY(), base = base, active = false}
    return true
end

--- A tile of the window, as a tile from nowhere in particular (it lies in its
--- own container, which may not be shown: no faded copy is left there).
local function asPart(e)
    return {item = e.item, items = e.items, w = e.w, h = e.h, r = e.r, part = true,
        sourceContainer = e.sourceContainer}
end

function W:onMouseMove(dx, dy)
    KnoxWindowDrag.update(self)   -- (moved by its header)
    if self.band then
        self:updateBand()
        return
    end
    local p = self.press
    if not p or KnoxDrag.isActive() then return end
    if not isMouseButtonDown(0) then
        self.press = nil
        return
    end
    if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) < DRAG_START_PX then return end
    self.press = nil
    if p.query ~= KnoxGridView.query() or not current(p.e, p.g, self:player()) then return end
    local part = asPart(p.e)
    local w, h = KnoxGrid.dims(part, part.r)
    -- a picked tile takes the rest of what is picked here along
    local extras = {}
    if KnoxSelect.isSelected(p.e) then
        for _, s in ipairs(self:picked()) do
            if s.e.item ~= p.e.item then table.insert(extras, {entity = asPart(s.e)}) end
        end
    end
    KnoxDrag.start(part, nil, math.floor((w - 1) / 2), math.floor((h - 1) / 2), extras)
end

function W:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function W:onMouseUpOutside(x, y)
    KnoxWindowDrag.stop(self)
    self.press = nil
    self.band = nil
end

function W:onMouseUp(x, y)
    KnoxWindowDrag.stop(self)
    if self.foldMs or self.previewSources then return true end
    if self.band then
        self.band = nil
        return true
    end
    if KnoxDrag.isActive() then
        -- let go over a card: into that card's container, at its first free place
        -- (or onto a stack of its kind there); anywhere else in the window: nothing
        local g = self:groupAt(x, y)
        if g and reachable(g, self:player()) then
            KnoxDrag.dropInto(g.container, self:player())
            for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
            self.builtMs = 0
        end
        return true
    end
    local p = self.press
    self.press = nil
    if not p then return true end
    local player = self:player()
    if not inBody(self, x, y) or p.query ~= KnoxGridView.query() or not current(p.e, p.g, player) then return true end
    local now = getTimestampMs()
    local act = KnoxControls.actionFor("mouse", p.mods .. "lmb")
    if self.lastClick and self.lastClick.e == p.e.item and now - self.lastClick.ms < DOUBLE_CLICK_MS then
        act = KnoxControls.actionFor("mouse", p.mods .. "lmb2") or act
        self.lastClick = nil
    else
        self.lastClick = {e = p.e.item, ms = now}
    end
    if act == "select" then
        KnoxSelect.toggle(p.e)
    elseif act == "quickMove" then
        -- to the other side: what is around into the character's bags, the
        -- character's own into the container open in the surroundings (a
        -- picked tile: everything picked here, each to its other side)
        local list = KnoxSelect.isSelected(p.e) and self:picked() or {{e = p.e, g = p.g}}
        local around, mine = {}, {}
        for _, s in ipairs(list) do table.insert(s.g.src.mine and mine or around, s.e) end
        if #around > 0 then KnoxActions.moveTiles(around, KnoxActions.playerViews(), player) end
        if #mine > 0 then KnoxActions.moveTiles(mine, KnoxActions.lootViews(), player) end
        KnoxSelect.clear()
        self.builtMs = 0
    elseif act == "open" then
        if instanceof(p.e.item, "InventoryContainer") and p.e.item:getInventory() then
            KnoxContainerWindow.toggle(p.e.item, self.playerNum)
        else
            local page = getPlayerInventory(self.playerNum)
            if page and page.inventoryPane then page.inventoryPane:doContextualDblClick(p.e.item) end
        end
    elseif act == "inspect" then
        KnoxInspectWindow.openFor(p.e.item, self.playerNum)
    end
    return true
end

function W:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end
    local e, g = self:tileAt(x, y)
    if not e then return true end
    local player = self:player()
    if self.query ~= KnoxGridView.query() or not current(e, g, player) then return true end
    local list = e.items
    local entry = list[1]
    if #list > 1 then
        -- a stack as the game's own list gives it: one entry, its first thing twice
        local group = {list[1]}
        for _, it in ipairs(list) do table.insert(group, it) end
        entry = {items = group, count = #list, name = list[1]:getName(), cat = list[1]:getDisplayCategory() or list[1]:getCategory()}
    end
    if KnoxContextMenu then KnoxContextMenu.setTarget(list, self.playerNum) end
    ISInventoryPaneContextMenu.createMenu(self.playerNum, g.container:isInCharacterInventory(player) or g.container == player:getInventory(),
        {entry}, getMouseX(), getMouseY())
    return true
end

function W:onMouseWheel(del)
    local m = self:metrics()
    local view = self:getHeight() - m.headerH - T.pad
    self.scroll = math.max(0, math.min(self.scroll + del * T.cell, math.max(0, self.contentH - view)))
    return true
end

-- Life ------------------------------------------------------------------------------------

function W:close()
    if W.instance == self then W.instance = nil end
    self.press, self.band, self.lastClick = nil, nil, nil
    T.fold(self, function(w)
        w:setVisible(false)
        w.screen:removeChild(w)
    end)
end

-- Settings demo, 2026-11-23: the real grouping and result window over
-- a fixture with its own detached containers and search term.
function W.newPreview(host, fixture, query)
    local w = W:new(host, 0)
    w.previewSources, w.previewQuery = fixture, query
    w.player = function() return nil end
    w:initialise()
    w:instantiate()
    w:rebuild()
    w:animate()
    host:addChild(w)
    return w
end

--- Open the window under the button, or close it when it is open.
function W.toggle(screen)
    if W.instance then
        W.instance:close()
        return
    end
    if not KnoxGridView.query() then return end
    local w = W:new(screen, screen.playerNum)
    w:initialise()
    w:instantiate()
    local br = screen:foundRect()
    w:setX(math.max(8, math.min(br[1], screen:getWidth() - w:metrics().w - 8)))
    w:setY(screen.topH + 8)
    w:rebuild()
    -- (opening: everything there at once - the window itself unfolds)
    for _, g in ipairs(w.groups) do g.a, g.arrive = 1, {} end
    w:animate()
    screen:addChild(w)
    w.openedMs = getTimestampMs()
    W.instance = w
end

return KnoxFoundWindow
