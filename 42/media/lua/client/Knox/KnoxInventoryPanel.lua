-- "Inventory" column: the pockets and every worn or held bag, each as a grid.
-- Scrolls with the mouse wheel when the bags don't fit the column.

require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxGridView"

KnoxInventoryPanel = ISPanel:derive("KnoxInventoryPanel")

local T = KnoxTheme
-- the grid a little under its header: its compartments' frame lies outside its outer
-- lines, and the no-room mask 2 px round them - flush under the header they took its
-- last line (the author, 2026-10-21: the grid went onto the backpack's header again)
local GRID_TOP = 2
local REFRESH_MS = 500
local HEADER_FRAME = 3
local HEADER_BUTTON_INSET = HEADER_FRAME + 3
local HEADER_BUTTON_STYLE = {thickness = 3, centreY = true, turnAngle = -math.pi / 2}
local HEADER_TEXT_STYLE = {align = "right"}
local HEADER_TEXT_RECT = {0, 0, 0, 0}
local EMPTY = {}
local buttonLists = {}

local function headerHeight()
    return T.sectionH + 4
end

local function round1(v)
    return tostring(math.floor(v * 10 + 0.5) / 10)
end
KnoxInventoryPanel.round1 = round1

--- Width the column needs: the widest grid we expect (8 columns) plus padding.
function KnoxInventoryPanel.columnWidth()
    return T.pad * 2 + 8 * T.cell + 1
end

--- Width of every section's header: the whole column, however narrow the grid
--- under it is (the pockets are four cells wide, a fanny pack two).
function KnoxInventoryPanel.headerW()
    return 8 * T.cell + 1 + KnoxGridView.FRAME_OUTSET * 2
end

function KnoxInventoryPanel.headerX()
    return T.pad - KnoxGridView.FRAME_OUTSET
end

function KnoxInventoryPanel:new(x, y, w, h, playerNum)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.background = false
    o.sections = {}
    o.signature = ""
    o.lastCheckMs = 0
    o.contentH = 0
    return o
end

function KnoxInventoryPanel:player()
    return getSpecificPlayer(self.playerNum)
end

-- Order of the sections: the player's own (dragging a header), kept in the
-- character's modData as container keys. Keys of bags not worn now stay in the
-- list, so a bag put on again comes back to its place; a bag never placed goes
-- after the others. Without an order: pockets first, then bags as they lie.
local MAX_ORDER = 64

local function orderList(player)
    -- (in a game with others: the character's own, kept by the server - KnoxNet)
    if KnoxNet and KnoxNet.mp() then return KnoxNet.order() end
    local md = player:getModData()
    if type(md.knoxOrder) ~= "table" then md.knoxOrder = {} end
    return md.knoxOrder
end

--- Containers on the character: pockets and worn or held bags, in the player's order.
function KnoxInventoryPanel:collectContainers()
    local player = self:player()
    local inv = player:getInventory()
    local list = {{container = inv, title = getText("IGUI_Knox_Pockets"), pockets = true}}
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if instanceof(item, "InventoryContainer") and KnoxGrid.isEquippedNow(item, player) and item:getInventory() then
            table.insert(list, {container = item:getInventory(), title = item:getDisplayName(), bag = item})
        end
    end
    local rank = {}
    for i, key in ipairs(orderList(player)) do rank[key] = i end
    for i, c in ipairs(list) do
        c.key = KnoxGrid.containerKey(c.container, player)
        c.rank = rank[c.key] or (1000 + i)   -- never placed: after the placed ones, as they lie
    end
    table.sort(list, function(a, b) return a.rank < b.rank end)
    return list
end

--- Move section `s` to stand before the section at index `at` (past the last: to the end).
function KnoxInventoryPanel:moveSection(s, at)
    local player = self:player()
    local order = orderList(player)
    -- every shown section in the list, in the order shown (new ones come last)
    local known = {}
    for _, k in ipairs(order) do known[k] = true end
    for _, sec in ipairs(self.sections) do
        if not known[sec.key] then table.insert(order, sec.key) end
    end
    local before = self.sections[at] and self.sections[at].key or nil
    for i = #order, 1, -1 do
        if order[i] == s.key then table.remove(order, i) end
    end
    local pos = #order + 1
    if before then
        for i, k in ipairs(order) do
            if k == before then pos = i break end
        end
    end
    table.insert(order, pos, s.key)
    -- forget the oldest bags not worn now when the list grows long
    local shown = {}
    for _, sec in ipairs(self.sections) do shown[sec.key] = true end
    for i = #order, 1, -1 do
        if #order <= MAX_ORDER then break end
        if not shown[order[i]] then table.remove(order, i) end
    end
    if KnoxNet and KnoxNet.mp() then KnoxNet.orderChanged() end
    self:rebuildSections()
    getSoundManager():playUISound("UIActivateButton")
end

local function signatureOf(list, player)
    local parts = {}
    for _, c in ipairs(list) do
        local cols, rows, limit = KnoxGrid.getSize(c.container, player)
        table.insert(parts, KnoxGrid.containerKey(c.container, player) .. ":" .. cols .. "x" .. rows .. "/" .. (limit or 0))
    end
    return table.concat(parts, "|")
end

-- Collapsed sections show only their header (the button at its right end),
-- by container, for the whole game session.
KnoxInventoryPanel.collapsed = KnoxInventoryPanel.collapsed or {}

-- (not isCollapsed: ISUIElement:drawRect draws nothing when self.isCollapsed is set)
function KnoxInventoryPanel:sectionCollapsed(container)
    return KnoxInventoryPanel.collapsed[KnoxGrid.containerKey(container, self:player())] == true
end

local function foldChevron(s, now)
    local goal = s.collapsed and 1 or 0
    if s.chevronMs then
        local t = T.anim((now - s.chevronMs) / T.FOLD_CHEVRON_MS, "anim.fold")
        if t < 1 then return s.chevronFrom + (goal - s.chevronFrom) * T.easeInOut(t) end
        s.chevronMs = nil
    end
    return goal
end

--- Fold or unfold a section: its grid rolls up under its header or comes out
--- from under it (relayout, `foldMs`), the sections under it follow. The
--- sections are not rebuilt for it (that dropped the animation, and a grid
--- unfolded that way could lie over the next header for a moment).
function KnoxInventoryPanel:toggleCollapsed(container)
    local key = KnoxGrid.containerKey(container, self:player())
    KnoxInventoryPanel.collapsed[key] = not KnoxInventoryPanel.collapsed[key] or nil
    for _, s in ipairs(self.sections) do
        if s.view.container == container then
            local now = getTimestampMs()
            s.chevronFrom = foldChevron(s, now)
            s.chevronMs = now
            s.collapsed = KnoxInventoryPanel.collapsed[key] == true
            -- (turned back half-way: from where it is now)
            s.foldFrom = s.shown or (headerHeight() + (s.collapsed and s.viewH + GRID_TOP or 0))
            s.foldMs = now
            s.appearMs = nil
            s.view:setVisible(false)
            if not s.collapsed then
                -- a folded grid doesn't follow what happens in its bag: up to date first
                s.view:rebuild()
                s.viewH = s.view:getHeight()
            end
        end
    end
    self:relayout()
end

--- How far right a section's grid stands: a bag with compartments in the middle
--- under its header (symmetric, as its compartments are); a plain grid at its left.
local function gridOffset(shape, viewW)
    if not shape then return 0 end
    return math.max(0, math.floor((8 * T.cell + 1 - viewW) / 2))
end

local SECTION_MS = 190
local SECTION_TRANSITION_MS = 300

local function sectionTransitionOn()
    return knoxSectionDrawStart and knoxSectionDrawFinish and T.animOn("anim.fold")
end

function KnoxInventoryPanel:rebuildSections()
    -- what was there, to tell what has come and what has gone
    local old, oldKeys = {}, {}
    for _, s in ipairs(self.sections) do
        oldKeys[s.key] = s
        table.insert(old, s)
        KnoxGrid.releaseView(s.view)
        s.view:setVisible(false)
    end
    self.sections = {}

    local player = self:player()
    local list = self:collectContainers()
    self.signature = signatureOf(list, player)

    local now = getTimestampMs()
    local newKeys = {}
    for _, c in ipairs(list) do
        local view = KnoxGridView:new(T.pad, 0, c.container, self.playerNum)
        view:initialise()
        self:addChild(view)
        local collapsed = self:sectionCollapsed(c.container)
        view:setVisible(not collapsed)
        local s = {view = view, title = c.title, pockets = c.pockets, bag = c.bag, key = c.key, x = T.pad, y = 0,
                   collapsed = collapsed, viewH = view:getHeight()}
        local previous = oldKeys[c.key]
        if previous then
            s.appearMs = previous.appearMs
        elseif #old > 0 and c.bag and sectionTransitionOn() then
            s.appearMs = now
        end
        -- (it stood elsewhere before: it slides from there - see relayout)
        if previous then s.fromY, s.moveMs = previous.y, now end
        newKeys[c.key] = true
        table.insert(self.sections, s)
    end
    -- Retain removed views for drawing only, outside the live sections.
    self.ghosts = self.ghosts or {}
    for i = #self.ghosts, 1, -1 do
        local g = self.ghosts[i]
        if not g.view or not g.transitionMs or newKeys[g.key] then
            if g.view then self:removeChild(g.view) end
            table.remove(self.ghosts, i)
        else
            g.at = math.min(g.at, #self.sections + 1)
        end
    end
    local at = 1
    for _, o in ipairs(old) do
        if newKeys[o.key] then
            at = at + 1
            self:removeChild(o.view)
        elseif o.bag and sectionTransitionOn() then
            o.at, o.transitionMs = at, now
            o.transitionFrom = o.appearK or 1
            table.insert(self.ghosts, o)
        else
            self:removeChild(o.view)
        end
    end
    self:setScrollChildren(true)
    self:relayout()
end

--- Sections placed one under the other (a grid grew or shrank: overflow rows;
--- a section is unfolding or folding away: every frame until it is done).
function KnoxInventoryPanel:relayout()
    local now = getTimestampMs()
    local headerH = headerHeight()
    self.sectionHeaderH = headerH
    local y = T.pad
    local busy = false
    local keep = {}
    for i = 1, #self.sections + 1 do
        for _, g in ipairs(self.ghosts or {}) do
            if g.at == i then
                local t = (g.transitionMs and sectionTransitionOn())
                    and (now - g.transitionMs) / SECTION_TRANSITION_MS or 1
                if t < 1 then
                    local k = g.transitionFrom * (1 - T.easeInOut(t))
                    local full = headerH + (g.collapsed and 0 or g.view:getHeight() + GRID_TOP)
                    g.y, g.shown, g.k = y, math.floor(full * k + 0.5), k
                    g.view:setY(y + headerH + GRID_TOP)
                    y = y + g.shown + math.floor(T.gap * k + 0.5)
                    busy = true
                    table.insert(keep, g)
                elseif g.view then
                    self:removeChild(g.view)
                end
            end
        end
        local s = self.sections[i]
        if s then
            s.y = y
            s.viewH = s.view:getHeight()
            local full = headerH + (s.collapsed and 0 or s.viewH + GRID_TOP)
            local shown = full
            s.appearK = nil
            if s.foldMs then
                -- Keep the child out of input until the fold ends. Its visible
                -- part is drawn under the header by prerender.
                local t = T.anim((now - s.foldMs) / SECTION_MS, "anim.fold")
                if t >= 1 then
                    s.foldMs, s.foldFrom = nil, nil
                    s.view:setVisible(not s.collapsed)
                else
                    local k = 1 - (1 - t) * (1 - t)
                    shown = math.floor(s.foldFrom + (full - s.foldFrom) * k + 0.5)
                    s.view:setVisible(false)
                    busy = true
                end
            elseif s.appearMs then
                local t = sectionTransitionOn() and (now - s.appearMs) / SECTION_TRANSITION_MS or 1
                if t >= 1 then
                    s.appearMs = nil
                    s.view:setVisible(not s.collapsed)
                else
                    s.appearK = T.easeInOut(t)
                    shown = math.floor(full * s.appearK + 0.5)
                    s.view:setVisible(false)
                    busy = true
                end
            end
            s.shown = shown
            -- changed places (the player moved a section): it slides to the new one
            if s.moveMs then
                local t = T.anim((now - s.moveMs) / SECTION_MS, "anim.fold")
                if t >= 1 or s.fromY == y then
                    s.moveMs = nil
                else
                    local k = 1 - (1 - t) * (1 - t)
                    s.y = math.floor(s.fromY + (y - s.fromY) * k + 0.5)
                    busy = true
                end
            end
            s.view:setY(s.y + headerH + GRID_TOP)
            local gx = s.x + gridOffset(s.view.layout.shape, s.view:getWidth())
            if s.view:getX() ~= gx then s.view:setX(gx) end
            y = y + shown + (s.appearK and math.floor(T.gap * s.appearK + 0.5) or T.gap)
        end
    end
    self.ghosts = keep
    self.animating = busy
    self.contentH = y
    self:setScrollHeight(self.contentH)
    self:clampScroll()
end
function KnoxInventoryPanel:markAllDirty()
    for _, s in ipairs(self.sections) do s.view:markDirty() end
end

function KnoxInventoryPanel:createChildren()
    self:rebuildSections()
end

function KnoxInventoryPanel:clampScroll()
    local minY = math.min(0, self:getHeight() - self.contentH)
    local ys = self:getYScroll()
    if ys < minY then self:setYScroll(minY) elseif ys > 0 then self:setYScroll(0) end
end

function KnoxInventoryPanel:onMouseWheel(del)
    self:setYScroll(self:getYScroll() - del * T.cell)
    self:clampScroll()
    return true
end

-- A bag's header says how full it is with two rows of cubes (the author's
-- choice, 2026-10-20 - "4x7+10 1.3/19" told the grid's shape, not how much
-- room is left): ten cubes are the whole bag, as many light up as it is full
-- (one at least while anything is in it), the numbers right of them. Cells
-- in sand; the weight in green, sand from 50 % of the limit, red from 80 %.
-- Pockets have no weight limit of their own: cells only.
local METER_CUBES = 10
local meterLabelRect = {}
local meterLabelOpts = {}

--- Cells of a grid in all (its shape's, or its columns and rows).
local function totalCells(L)
    if L.shape then return L.shape.cells end
    if L.limit then return L.limit end
    return L.cols * (L.baseRows or L.rows)
end

--- One meter: `n` of METER_CUBES lit in `c`, then `text`; drawn leftwards
--- from `right`, in the middle of a header at `y`. Returns its left edge.
--- How many cubes are lit as shown: it eases toward `lit` (a cube comes up or
--- goes out over about a fifth of a second), kept in `st`.
local function shownLit(st, key, lit)
    local now = getTimestampMs()
    local was = st[key]
    local msKey = key == "w" and "wMs" or (key == "c" and "cMs" or key .. "Ms")
    local ms = st[msKey] or now
    st[msKey] = now
    if was == lit then return lit end
    if not T.animOn("anim.bars") then
        st[key] = lit
        return lit
    end
    was = was or 0   -- (a bag just shown: its cubes fill up from none)
    was = was + (lit - was) * (1 - math.exp(-math.min(100, now - ms) / 70))
    if math.abs(lit - was) < 0.002 then was = lit end
    st[key] = was
    return was
end

--- (`n` cubes; `ui` nil: only where it would end; `st`, `key`: where the cubes'
--- easing is kept)
local function meter(ui, right, y, frac, text, c, n, st, key, h, ink)
    local headerMeter = h ~= nil
    h = h or T.sectionH
    local f = T.fontText
    local tw = T.measure(f, text)
    local x = right - tw
    if ui then
        meterLabelRect[1], meterLabelRect[2], meterLabelRect[3], meterLabelRect[4] = x, y, tw, h
        meterLabelOpts.font, meterLabelOpts.inkRef = f, headerMeter and "0" or nil
        T.label(ui, text, meterLabelRect, ink or T.color.dim, meterLabelOpts)
    end
    local cs = math.max(5, math.floor(T.sectionH * 0.22))
    local gap = 2
    local w = n * cs + (n - 1) * gap
    x = x - 6 - w
    if not ui then return x end
    local lit = 0
    if frac > 0 then lit = math.max(1, math.min(n, math.ceil(frac * n - 1e-6))) end
    -- (in fractions of the meter, so that 10 cubes turning to 5 is not a jump)
    local shown = shownLit(st, key, lit / n) * n
    local cy = y + math.floor((h - cs) / 2 + (headerMeter and 0.5 or 0))
    for i = 0, n - 1 do
        local cx = x + i * (cs + gap)
        T.rect(ui, cx, cy, cs, cs, T.color.border)
        local a = math.max(0, math.min(1, shown - i))
        if a > 0 then T.rect(ui, cx, cy, cs, cs, c, a) end
    end
    return x
end
KnoxInventoryPanel.meter = meter   -- (the news post's live backpack, KnoxNewsLive: the same cubes - 2026-11-15)

-- Author, 2026-12-26: preview the loose weight, even on a refused drop.
-- An item moved out of a nested bag already counts towards its parent's weight.
local function incomingKg(e, dest, count)
    local c = e.item:getContainer()
    for i = 1, 32 do
        if not c then break end
        if c == dest then return 0 end
        local holder = c:getContainingItem()
        c = holder and holder:getContainer()
    end
    local kg = 0
    for i = #e.items - count + 1, #e.items do
        kg = kg + KnoxGrid.weightOf(e.items[i])
    end
    return kg
end

local function previewKg(view, st)
    local e = KnoxDrag and KnoxDrag.entity
    if not e or not view or view.previewOnly or not view:isMouseOver() then
        if st.dragItem then st.dragItem, st.dragTarget, st.dragStart = nil, nil, nil end
        return nil
    end
    local target = view:entityUnderMouse()
    local now = getTimestampMs()
    if st.dragItem == e.item and st.dragTarget == (target and target.item)
            and st.dragStart == KnoxDrag.extras and now - st.dragMs < 200 then
        return st.dragKg
    end
    st.dragItem, st.dragTarget, st.dragStart, st.dragMs = e.item, target and target.item, KnoxDrag.extras, now
    st.dragKg = nil
    local dest = view.container
    if dest:getContainingItem() == e.item then return nil end
    local room = #KnoxDrag.extras == 0 and KnoxGrid.mergeRoom(e, target) or 0
    if target and room == 0 and (KnoxDrag.bagUnderMouse(view) or KnoxDrag.magTarget(view)
            or KnoxDrag.partTarget(view) or KnoxDrag.radioTarget(view)) then return nil end
    local kg = incomingKg(e, dest, room > 0 and room or #e.items)
    for _, extra in ipairs(KnoxDrag.extras) do
        kg = kg + incomingKg(extra.entity, dest, #extra.entity.items)
    end
    if kg > 0 then st.dragKg = kg end
    return st.dragKg
end

function KnoxInventoryPanel.capacityMeters(ui, st, L, player, right, y, n, h, used, view)
    if not ui then st.addKg = previewKg(view, st) end
    local wt = L.container:getCapacityWeight()
    local cap = player and L.container:getEffectiveCapacity(player) or L.container:getCapacity()
    local ink
    if st.addKg then
        wt = wt + st.addKg
        ink = wt > cap + 0.0001 and T.color.badText or T.color.good
    end
    local frac = cap > 0 and wt / cap or 0
    local c = frac >= 0.8 and T.color.bad or (frac >= 0.5 and T.color.capacityMid or T.color.good)
    if ink then c = ink == T.color.badText and T.color.bad or ink end
    -- Both the measuring and the drawing pass need this same string. Read
    -- the live weight for each, format only on a change (author, 2026-12-30).
    local unit = getText("IGUI_Knox_Kg")
    if st.weight ~= wt or st.capacity ~= cap or st.unit ~= unit then
        st.weight, st.capacity, st.unit = wt, cap, unit
        st.weightLabel = round1(wt) .. "/" .. round1(cap) .. " " .. T.upper(unit)
    end
    local text = st.weightLabel
    local weightUI = ui
    -- Author, 2026-12-26: draw only the forecast over the dimmed header.
    -- Leaving a hole in the mask also lit up the background and the frame.
    if ui and ink and st.deferWeight then
        st.previewInk, st.previewRight, st.previewText = ink, right, text
        st.previewFrac, st.previewColor, st.previewCubes = frac, c, n
        weightUI = nil
    end
    local x = meter(weightUI, right, y, frac, text, c, n, st, "w", h, ink)
    -- no limit (KnoxGrid.free): the weight alone - the cells have no end to count to (the author 2026-11-15)
    if L.free then return x end
    x = x - 12
    local total = math.max(1, totalCells(L))
    if st.used ~= used or st.total ~= total then
        st.used, st.total = used, total
        st.cellLabel = used .. "/" .. total
    end
    return meter(ui, x, y, used / total, st.cellLabel, T.color.accent, n, st, "c", h)
end

local function meters(ui, s, L, player, right, y, n)
    return KnoxInventoryPanel.capacityMeters(ui, s.meterSt, L, player, right, y, n, headerHeight(), s.cellsUsed or 0, not s.collapsed and s.view)
end

local function drawMeters(ui, s, L, player, right, y)
    local now = getTimestampMs()
    if s.pockets then
        local view = s.view
        if s.collapsed and not s.foldMs and now - (view.builtMs or 0) > REFRESH_MS then
            view:rebuild()
            view.builtMs = now
            L = view.layout
        end
        -- The game's inventory also contains worn gear. Count only items
        -- that actually occupy tiles in the pockets grid.
        if s.countedLayout ~= L then
            local used = 0
            for _, e in ipairs(L.placed) do
                if not e.ghost and not e.reserved and not e.overflow then
                    used = used + e.w * e.h
                end
            end
            s.countedLayout, s.cellsUsed = L, used
        end
        local count = ui.pocketsCountText or totalCells(L)
        if s.pocketTotal ~= count or s.pocketUsed ~= s.cellsUsed then
            s.pocketTotal, s.pocketUsed = count, s.cellsUsed
            s.pocketText = (s.cellsUsed or 0) .. "/" .. count
        end
        local text = s.pocketText
        local font, h = T.fontText, headerHeight()
        HEADER_TEXT_STYLE.font = font
        HEADER_TEXT_RECT[1], HEADER_TEXT_RECT[2], HEADER_TEXT_RECT[4] = right, y, h
        local width = T.label(ui, text, HEADER_TEXT_RECT, T.color.dim, HEADER_TEXT_STYLE)
        local x = right - width
        if ui:isMouseOver() then
            local mx, my = ui:getMouseX(), ui:getMouseY()
            if mx >= x and mx < right and my >= y + HEADER_FRAME and my < y + h - HEADER_FRAME then
                local left, _, edge = T.inkBox(font, text)
                if mx >= x + left and mx < x + edge then
                    ui.pocketsSizeHover = s
                end
            end
        end
        return x
    end
    -- Read the live grid when visible, or refresh the count periodically when folded.
    if L.free then
        -- No cells meter. Recheck the count if the limit is enabled again.
        s.cellsMs = nil
    elseif now - (s.view.prerenderMs or 0) <= 250 then
        s.cellsUsed = KnoxGrid.cellsOf(L)
    elseif not s.cellsMs or now - s.cellsMs > 250 then
        s.cellsMs = now
        s.cellsUsed = KnoxGrid.usedCells(L.container)
    end
    -- ten cubes a meter; five (a fifth each) where ten would cut the bag's name
    local n = METER_CUBES
    local need = T.measure(T.fontCaps, T.upper(s.title or "")) + 26
    if meters(nil, s, L, player, right, y, n) - s.x < need then n = 5 end
    return meters(ui, s, L, player, right, y, n)
end

local function drawFoldingGrid(panel, view, height)
    if height <= 0 then return end
    local x = view:getAbsoluteX() - panel:getAbsoluteX()
    local y = view:getAbsoluteY() - panel:getAbsoluteY()
    local outset = KnoxGridView.FRAME_OUTSET
    local left = math.max(-outset, -x)
    local right = math.min(view:getWidth() + outset, panel:getWidth() - x)
    local top = math.max(-outset, -y)
    local bottom = math.min(height, panel:getHeight() - y)
    if right <= left or bottom <= top then return end

    -- UIElement skips drawing when hidden. Show it only for these draw calls;
    -- it stays hidden for normal child rendering and input dispatch.
    local element = view.javaObject
    element:setVisible(true)
    view:setStencilRect(left, top, right - left, bottom - top)
    view:renderGrid(bottom)
    -- Fade towards the moving edge, narrowing the band near the natural bottom
    -- so the grid's own frame comes back smoothly at the end of the fold.
    local fade = math.min(28, view:getHeight() - height, height - top)
    local c = T.color.window
    for i = math.max(0, height - bottom), fade - 1 do
        local a = 1 - i / fade
        view:drawRect(left, height - i - 1, right - left, 1, a * a, c.r, c.g, c.b)
    end
    view:clearStencilRect()
    view:repaintStencilRect(left, top, right - left, bottom - top)
    element:setVisible(false)
end

-- The stationary buttons are the same for many frames. During a transition
-- they must stay inside the section's own transform (author, 2026-12-30).
local function headerButtons(self, s, now, index)
    local b = self:collapseRect(s)
    local sr = self:sortRect(s, b)
    local cr = self:compactRect(s, b)
    local er = self:eyeRect(s, cr or sr)
    local hot = nil
    if index and self:isMouseOver() then
        local mx, my = self:getMouseX(), self:getMouseY()
        if T.inRect(mx, my, b) then hot = b
        elseif T.inRect(mx, my, sr) then hot = sr
        elseif cr and T.inRect(mx, my, cr) then hot = cr
        elseif er and T.inRect(mx, my, er) then hot = er end
    end
    local turn, eye = foldChevron(s, now), er and KnoxOrder.ghostK()
    local right = (er or cr or sr)[1] - 6
    local buttons
    if index and not s.chevronMs and (not eye or eye == 1 or eye == 0) then
        buttons = buttonLists[index]
        if not buttons then
            buttons = T.newList()
            buttonLists[index] = buttons
        end
        if T.listDraw(self, buttons, b[1], b[2], b[3], turn, cr ~= nil, eye, hot) then return right end
    end
    HEADER_BUTTON_STYLE.turn = turn
    T.iconButton(self, b, turn >= 0.5 and "right" or "down", hot == b, HEADER_BUTTON_STYLE)
    T.tileFrame(self, sr[1], sr[2], sr[3], sr[4], hot == sr and T.color.accent or T.color.tileEdge, 1, HEADER_BUTTON_STYLE.thickness)
    if KnoxLootPanel and KnoxLootPanel.drawIcon then
        KnoxLootPanel.drawIcon(self, sr, "sort", hot == sr and T.color.accent or T.color.text, 1, true)
    end
    if cr then
        T.tileFrame(self, cr[1], cr[2], cr[3], cr[4], hot == cr and T.color.accent or T.color.tileEdge, 1, HEADER_BUTTON_STYLE.thickness)
        if KnoxLootPanel and KnoxLootPanel.drawIcon then
            KnoxLootPanel.drawIcon(self, cr, "compact", hot == cr and T.color.accent or T.color.text)
        end
    end
    if er then
        T.tileFrame(self, er[1], er[2], er[3], er[4], hot == er and T.color.accent or T.color.tileEdge, 1, HEADER_BUTTON_STYLE.thickness)
        KnoxOrder.drawEye(self, er, hot == er and T.color.accent or T.color.text, eye, 1, true)
    end
    if buttons then T.listEnd(buttons) end
    return right
end

local function drawSectionHeader(self, s, headerH, player, isActive, hover, box, now, transitioning, index)
    local L = s.view.layout
    local hx, vw = KnoxInventoryPanel.headerX(), KnoxInventoryPanel.headerW()
    local sy = s.y
    T.rect(self, hx, sy, vw, headerH, T.color.header, T.bgAlpha())
    if hover == s and not isActive then self:drawRect(hx, sy, vw, headerH, 0.05, 1, 1, 1) end
    local lit = not transitioning and KnoxActions.quickLit and KnoxActions.quickLit()
    if lit and lit[L.container] then
        T.target(self, hx, sy, vw, headerH, T.color.ok, 1, HEADER_FRAME)
    elseif isActive then
        T.tileFrame(self, hx, sy, vw, headerH, T.color.accent, 1, HEADER_FRAME)
    end
    -- how full it is: cubes of the cells and of the weight (see drawMeters);
    -- a note goes left of them (things that did not fit), or instead of them
    -- (a bag being searched: KnoxSearch)
    local info
    local searching = KnoxSearch and KnoxSearch.busy(L.container)
    if searching then
        info = getText("IGUI_Knox_Searching", KnoxSearch.found(), L.container:getItems():size())
    elseif #L.overflow > 0 then
        info = getText("IGUI_Knox_Overflow", #L.overflow)
    end
    -- collapse button at the right end, the info left of it
    local infoRight = headerButtons(self, s, now, index)
    if not s.pockets then
        s.meterSt = s.meterSt or {}
        s.meterSt.previewInk, s.meterSt.deferWeight = nil, not transitioning
    end
    if not searching then
        infoRight = drawMeters(self, s, L, player, infoRight, sy) - (info and 10 or 0)
    end
    local infoW = 0
    if info then
        HEADER_TEXT_STYLE.font = T.fontText
        HEADER_TEXT_RECT[1], HEADER_TEXT_RECT[2], HEADER_TEXT_RECT[4] = infoRight, sy, headerH
        infoW = T.label(self, info, HEADER_TEXT_RECT, searching and T.color.dim or T.color.bad, HEADER_TEXT_STYLE)
    end
    -- (a long container's name slides instead of being cut with a dot - the author,
    -- 2026-10-21; on the height the layout kit would put it at)
    local title = T.upper(s.title)
    local _, tyInk = T.inkOrigin(title, hx + 8, sy, 0, headerH, T.fontCaps)
    if transitioning then
        local fitted = T.fit(title, T.fontCaps, infoRight - hx - infoW - 18)
        T.text(self, fitted, hx + 8, tyInk, isActive and T.color.accent or T.color.text, T.fontCaps, 1)
        return
    end
    self.titleSt = self.titleSt or {}
    local tst = self.titleSt[s.title]
    if not tst then
        tst = {}
        self.titleSt[s.title] = tst
    end
    T.marquee(self, tst, title, hx + 8, tyInk, infoRight - hx - infoW - 18, isActive and T.color.accent or T.color.text, T.fontCaps, 1, box)
end

-- Scale the real header and grid around the top centre of the section. The
-- inventory's outer stencil stays in place. The visible bounds are mapped
-- back into unscaled grid space so scrolling does not hide incoming rows.
local function drawSectionTransition(self, s, k, headerH, player, isActive, now)
    if k <= 0 or not knoxSectionDrawStart or not knoxSectionDrawFinish then return end
    local panelTop = self:getAbsoluteY()
    local y = panelTop + self:getYScroll() + s.y
    local x = self:getAbsoluteX() + self:getXScroll() + KnoxInventoryPanel.headerX() + KnoxInventoryPanel.headerW() / 2
    local first = knoxSectionDrawStart()
    drawSectionHeader(self, s, headerH, player, isActive, nil, nil, now, true)
    if not s.collapsed then
        local view = s.view
        local gridTop = view:getAbsoluteY()
        local top = y + (panelTop - y) / k - gridTop
        local bottom = y + (panelTop + self:getHeight() - y) / k - gridTop
        if top < view:getHeight() and bottom > 0 then
            local element = view.javaObject
            element:setVisible(true)
            local ok, err = pcall(view.renderGrid, view, math.min(view:getHeight(), bottom), math.max(0, top))
            element:setVisible(false)
            if not ok then error(err) end
        end
    end
    knoxSectionDrawFinish(first, x, y, k)
end

function KnoxInventoryPanel:prerender()
    local now = getTimestampMs()
    if now - self.lastCheckMs > REFRESH_MS then
        self.lastCheckMs = now
        local player = self:player()
        self.pocketsCountText = player and tostring(KnoxGrid.pocketCells(player)) or nil
        if signatureOf(self:collectContainers(), player) ~= self.signature then
            self:rebuildSections()
        end
    end

    local headerH = headerHeight()
    if self.animating or self.sectionHeaderH ~= headerH then
        self:relayout()
    else
        for _, s in ipairs(self.sections) do
            if s.view:getHeight() ~= s.viewH then
                self:relayout()
                break
            end
        end
    end

    -- the stencil is in panel coordinates; drawing below is in scrolled content
    -- coordinates (the engine adds the scroll)
    self:setStencilRect(0, 0, self:getWidth(), self:getHeight())
    local box = self.clipBox or {0, 0, 0, 0}
    self.clipBox = box
    box[3], box[4] = self:getWidth(), self:getHeight()

    local player = self:player()
    local active = KnoxActions.activeContainer(player)
    local hover = self:isMouseOver() and self:sectionAtHeader(self:getMouseX(), self:getMouseY())
    self.pocketsSizeHover = nil
    for _, g in ipairs(self.ghosts or EMPTY) do
        if g.shown and g.shown > 0 then
            drawSectionTransition(self, g, g.k, headerH, player, g.wasActive, now)
        end
    end
    for i, s in ipairs(self.sections) do
        local isActive = s.view.container == active
        s.wasActive = isActive
        if s.appearK then
            drawSectionTransition(self, s, s.appearK, headerH, player, isActive, now)
        else
            if s.foldMs then drawFoldingGrid(self, s.view, s.shown - headerH - GRID_TOP) end
            drawSectionHeader(self, s, headerH, player, isActive, hover, box, now, false, i)
        end
    end
end

--- The collapse button of a section's header, in content coordinates.
function KnoxInventoryPanel:collapseRect(s)
    local inset = HEADER_BUTTON_INSET
    local bs = headerHeight() - 2 * inset
    local r = s.collapseR or {}
    s.collapseR = r
    r[1], r[2], r[3], r[4] = KnoxInventoryPanel.headerX() + KnoxInventoryPanel.headerW() - bs - inset, s.y + inset, bs, bs
    return r
end

local function previousButton(r, b)
    r[1], r[2], r[3], r[4] = b[1] - b[3] - 4, b[2], b[3], b[4]
    return r
end

--- The Sort button, left of the collapse button.
function KnoxInventoryPanel:sortRect(s, b)
    s.sortR = s.sortR or {}
    return previousButton(s.sortR, b or self:collapseRect(s))
end

--- The Compact button (KnoxOrder.compact) left of Sort - only with no limit (KnoxGrid.free),
--- else nil. (Kept on the section: asked every frame.)
function KnoxInventoryPanel:compactRect(s, b)
    if not (s.view.layout and s.view.layout.free) then return nil end
    b = b or self:collapseRect(s)
    local r = s.compactR or {}
    s.compactR = r
    r[1], r[2], r[3], r[4] = b[1] - (b[3] + 4) * 2, b[2], b[3], b[4]
    return r
end

--- The eye (the layout's silhouettes shown or hidden) left of Sort (of Compact), or nil
--- when the container has no layout.
function KnoxInventoryPanel:eyeRect(s, previous)
    -- (whether there is a layout, asked of the container's holder a few times a
    -- second, not every frame for every header; at once when one is saved or forgotten)
    local now = getTimestampMs()
    if s.layoutStamp ~= KnoxOrder.stamp or now - (s.layoutMs or 0) > 500 then
        s.layoutStamp, s.layoutMs = KnoxOrder.stamp, now
        s.hasLayout = KnoxOrder.layoutOf(s.view.container) ~= nil
    end
    if not s.hasLayout then return nil end
    s.eyeR = s.eyeR or {}
    return previousButton(s.eyeR, previous or self:compactRect(s) or self:sortRect(s))
end

--- Section whose header is at x,y: content coordinates, as the game gives them to
--- onMouseDown and getMouseY (the scroll already taken off - it was taken off
--- twice, and with the column scrolled the clicks hit the wrong bag: EvilToaster's
--- report, 2026-10-16).
function KnoxInventoryPanel:sectionAtHeader(x, y)
    local hx = KnoxInventoryPanel.headerX()
    if x < hx or x >= hx + KnoxInventoryPanel.headerW() then return nil end
    for _, s in ipairs(self.sections) do
        if not s.appearMs and y >= s.y and y < s.y + headerHeight() then return s end
    end
    return nil
end

-- A click on a header makes that container the active one; dragging a worn
-- bag's header takes the bag off (drop it on a grid, like any worn item).
local DRAG_START_PX = 5

function KnoxInventoryPanel:onMouseDown(x, y)
    local s = self:sectionAtHeader(x, y)
    if s and T.inRect(x, y, self:collapseRect(s)) then
        self.press = nil
        self:toggleCollapsed(s.view.container)
        getSoundManager():playUISound("UIActivateButton")
        return true
    end
    if s and T.inRect(x, y, self:sortRect(s)) then
        self.press = nil
        KnoxOrder.sort(s.view)
        return true
    end
    local cr = s and self:compactRect(s)
    if cr and T.inRect(x, y, cr) then
        self.press = nil
        KnoxOrder.compact(s.view)
        return true
    end
    local er = s and self:eyeRect(s)
    if er and T.inRect(x, y, er) then
        self.press = nil
        KnoxOrder.toggleGhosts()
        return true
    end
    self.press = s and {section = s, x = getMouseX(), y = getMouseY()} or nil
    if not s and self.parent and self.parent.startSelectionBand then
        self.parent:startSelectionBand()
    end
    return true
end

--- Slot a worn or held bag is taken from (for its move).
local function slotOf(bag, player)
    if bag == player:getPrimaryHandItem() then return "hand1" end
    if bag == player:getSecondaryHandItem() then return "hand2" end
    return KnoxEquip.wearTarget(bag)
end

function KnoxInventoryPanel:onMouseMove(dx, dy)
    local p = self.press
    if not p or KnoxDrag.isActive() or not isMouseButtonDown(0) then return end
    if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) < DRAG_START_PX then return end
    self.press = nil
    local bag = p.section.bag
    if bag then
        KnoxDrag.startFromBody(bag, slotOf(bag, self:player()))
    else
        self.moving = p.section   -- the pockets: they can only change their place
    end
end

-- Reordering: a section's header dragged (a bag's, as the bag itself, or the
-- pockets') and let go over a header, the gap above one or the free space
-- under the last section stands it there. Let go over a grid, a bag goes in
-- as before; anywhere else it is taken off as before.

--- The section being dragged by its header, or nil.
function KnoxInventoryPanel:movingSection()
    if self.moving then return self.moving end
    if KnoxDrag.isActive() and KnoxDrag.entity.fromBody then
        for _, s in ipairs(self.sections) do
            if s.bag and s.bag == KnoxDrag.entity.item then return s end
        end
    end
    return nil
end

--- Index the moved section would be put before (past the last: the end) for
--- the mouse at local x, y, or nil when it isn't over a place for it or the
--- order would not change.
function KnoxInventoryPanel:insertAt(s, x, y)
    if not self:isMouseOver() or x < 0 or x >= self:getWidth() then return nil end
    local cy = y
    local at = nil
    for i, sec in ipairs(self.sections) do
        if cy >= sec.y - T.gap and cy < sec.y + headerHeight() then at = i break end
    end
    if not at and cy >= self.contentH - T.gap then at = #self.sections + 1 end
    if not at then return nil end
    for i, sec in ipairs(self.sections) do
        if sec == s and (at == i or at == i + 1) then return nil end   -- stays where it is
    end
    return at
end

function KnoxInventoryPanel:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

-- Free space under the last grid: dropping a bag or clothes there puts it on.
local WEAR_ZONE_FRAME = 3

--- The dragged item, when it could be put on from here.
function KnoxInventoryPanel:wearableDragged()
    if not KnoxDrag.isActive() or KnoxDrag.entity.fromBody then return nil end
    local item = KnoxDrag.entity.item
    if KnoxEquip.wearLoc(item) == "" or KnoxGrid.isEquippedNow(item, self:player()) then return nil end
    return item
end

--- The free area in content coordinates {x, y, w, h}, or nil when there is none.
function KnoxInventoryPanel:wearZone()
    local y = self.contentH
    -- Match the gap below the grid's visible edge to the gap above the
    -- column's inner edge. The viewport already ends a pad above the column.
    local inset = math.max(0, T.gap - KnoxGridView.FRAME_OUTSET + WEAR_ZONE_FRAME - T.pad)
    local bottom = self:getHeight() - self:getYScroll() - inset
    if bottom - y < T.cell then return nil end
    return {T.pad, y, self:getWidth() - T.pad * 2, bottom - y}
end

function KnoxInventoryPanel:mouseInWearZone(z)
    return z and self:isMouseOver() and T.inRect(self:getMouseX(), self:getMouseY(), z)
end

function KnoxInventoryPanel:onMouseUp(x, y)
    local moving = self:movingSection()
    if moving then
        local at = self:insertAt(moving, x, y)
        self.moving = nil
        self.press = nil
        if at then
            if KnoxDrag.isActive() then KnoxDrag.cancel() end
            self:moveSection(moving, at)
            return true
        end
    end
    local item = self:wearableDragged()
    if item then
        if not KnoxDrag.canEquip(self:player()) then KnoxDrag.cancel() return true end
        local over = self:mouseInWearZone(self:wearZone())
        local source = KnoxDrag.sourceInfo()
        KnoxDrag.cancel()
        if over then KnoxActions.equipWithReturn(self:player(), item, source, "wear") end
        return true
    end
    local p = self.press
    self.press = nil
    if p and not KnoxDrag.isActive() then
        KnoxActions.setActive(p.section.view.container, self.playerNum)
        getSoundManager():playUISound("UIActivateButton")
    end
    return true
end

function KnoxInventoryPanel:onMouseUpOutside(x, y)
    self.press = nil
    self.moving = nil
end

--- Right click on a header: Sort, its rule and the layout (KnoxOrder); move
--- the section up, down or to the top.
function KnoxInventoryPanel:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end   -- (an item is held: the button may turn it, see KnoxDragLayer)

    local s = self:sectionAtHeader(x, y)
    if not s then return true end
    -- (at the mouse on the screen: x, y are in the scrolled content)
    local menu = ISContextMenu.get(self.playerNum, getMouseX(), getMouseY())
    KnoxOrder.addMenu(menu, s.view)
    if #self.sections < 2 then return true end
    local idx = 1
    for i, sec in ipairs(self.sections) do
        if sec == s then idx = i end
    end
    local panel = self
    local function option(text, at, enabled)
        local o = menu:addOption(getText(text), panel, function() panel:moveSection(s, at) end)
        if not enabled then o.notAvailable = true end
    end
    option("IGUI_Knox_MoveTop", 1, idx > 1)
    option("IGUI_Knox_MoveUp", idx - 1, idx > 1)
    option("IGUI_Knox_MoveDown", idx + 2, idx < #self.sections)
    return true
end

--- While a header is dragged: a sand bar where the section would go; the
--- pockets' header follows the mouse as a faded plate.
function KnoxInventoryPanel:drawMoving()
    if self.moving and not isMouseButtonDown(0) then self.moving = nil end   -- let go over a grid
    local s = self:movingSection()
    if not s then return end
    local c = T.color.accent
    local x, w = KnoxInventoryPanel.headerX(), KnoxInventoryPanel.headerW()
    local at = self:insertAt(s, self:getMouseX(), self:getMouseY())
    if at then
        local y
        if self.sections[at] then
            y = self.sections[at].y - math.floor(T.gap / 2)
        else
            y = self.contentH - math.floor(T.gap / 2)
        end
        self:drawRect(x, y - 2, w, 4, 1, c.r, c.g, c.b)
        self:drawRect(x, y - 6, 3, 12, 1, c.r, c.g, c.b)
        self:drawRect(x + w - 3, y - 6, 3, 12, 1, c.r, c.g, c.b)
    end
    -- the dragged section's own header dims while it is being moved
    local headerH = headerHeight()
    self:drawRect(x, s.y, w, headerH, 0.45, 0, 0, 0)
    if self.moving then
        local my = self:getMouseY() - math.floor(headerH / 2)
        T.rect(self, x, my, w, headerH, T.color.header, 0.85 * T.bgAlpha())
        T.tileFrame(self, x, my, w, headerH, c, 1, HEADER_FRAME)
        T.text(self, T.upper(s.title), x + 8, my + math.floor((headerH - T.fontH(T.fontCaps)) / 2), T.color.accent, T.fontCaps)
    end
end

--- The mouse over the pockets' size: where their cells come from (bare hands
--- and each piece of clothing with pockets), on a plate under the header.
function KnoxInventoryPanel:drawPocketsHint(now)
    local s = self.pocketsSizeHover
    if not s or KnoxDrag.isActive() or self.moving or isMouseButtonDown(0) then
        self.pocketsHintMs = nil
        return
    end
    self.pocketsHintMs = self.pocketsHintMs or now
    local t = T.anim(math.min(1, (now - self.pocketsHintMs) / 160), "anim.tips")
    local a = 1 - (1 - t) * (1 - t)
    if a <= 0 then return end
    local list = KnoxGrid.pockets(self:player())
    local f = T.fontText
    local fh = T.fontH(f)
    local w = 0
    for _, row in ipairs(list) do
        w = math.max(w, T.measure(f, row[1]) + T.measure(f, tostring(row[2])) + 24)
    end
    w = w + 16
    local h = #list * (fh + 2) + 12
    local headerRight = KnoxInventoryPanel.headerX() + KnoxInventoryPanel.headerW()
    local x, y = headerRight - w, s.y + headerHeight() + 2 + math.floor(6 * (1 - a) + 0.5)
    T.rect(self, x, y, w, h, T.color.window, a)
    T.tileFrame(self, x, y, w, h, T.color.accent, a, HEADER_FRAME)
    local ty = y + 6
    for i, row in ipairs(list) do
        T.text(self, row[1], x + 8, ty, i == 1 and T.color.dim or T.color.text, f, a)
        T.textRight(self, tostring(row[2]), x + w - 8, ty, T.color.accent, f, a)
        ty = ty + fh + 2
    end
end

--- While something is dragged: the grids it has no place in at all (not
--- allowed there, or no room whichever way it is turned) go dim, so the eye
--- goes to the ones that take it. Asked a few times a second, not every frame.
function KnoxInventoryPanel:drawNoRoom()
    local active = KnoxDrag.isActive()
    for _, s in ipairs(self.sections) do s.view.knoxNoRoom = false end
    if not active then return end
    local e = KnoxDrag.entity
    local player = self:player()
    local now = getTimestampMs()
    for _, s in ipairs(self.sections) do
        local c = s.view.container
        if e.item:getContainer() ~= c or e.fromBody then
            local f = s.fit
            if not f or f.item ~= e.item or now - f.ms > 300 then
                local ok = KnoxDrag.allowedIn(e.item, c, player) == true
                if ok then ok = s.view.layout:findFree(e) ~= nil or KnoxDrag.joinTarget(s.view.layout, e) ~= nil end
                f = {item = e.item, ms = now, ok = ok}
                s.fit = f
            end
            if not f.ok then
                -- the header plate here; the grid darkens itself, on its own cells
                -- and compartments (KnoxGridView:drawNoRoomMask)
                local x, w = KnoxInventoryPanel.headerX(), KnoxInventoryPanel.headerW()
                self:drawRect(x, s.y, w, headerHeight(), 0.55, 0.03, 0.03, 0.03)
                if not s.collapsed then s.view.knoxNoRoom = true end
            end
        end
        local st = s.meterSt
        if st and st.previewInk then
            meter(self, st.previewRight, s.y, st.previewFrac, st.previewText, st.previewColor,
                st.previewCubes, st, "w", headerHeight(), st.previewInk)
            st.previewInk = nil
        end
    end
end

--- Where the grids go on past the column's edge (scrolled), they fade into the
--- column (T.edgeFades; `dt`: ms since the last frame).
function KnoxInventoryPanel:drawEdgeFades(dt)
    -- (inside the column's frame: its left and right edges stay as they are; the
    -- column is as wide as this panel and starts where it does)
    T.edgeFades(self, self.contentH, 1, self:getWidth() - 2, dt)
end

function KnoxInventoryPanel:render()
    local now = getTimestampMs()
    self:drawMoving()
    self:drawNoRoom()
    self:drawPocketsHint(now)
    -- dragging a bag or clothes: the free area offers to put it on
    -- (it comes in and goes out over a moment, not at once)
    local z = self:wearableDragged() and self:wearZone()
    local dt = math.min(100, now - (self.wearMs or now))
    self.wearMs = now
    local shown = self.wearShown or 0
    -- the nearer the held thing is brought to it, the brighter it is: faint
    -- from across the screen, full when the thing is over it
    local want = 0
    if z then
        local mx, my = self:getMouseX(), self:getMouseY()
        local dx = math.max(z[1] - mx, 0, mx - (z[1] + z[3]))
        local dy = math.max(z[2] - my, 0, my - (z[2] + z[4]))
        local far = math.sqrt(dx * dx + dy * dy) / (T.cell * 9)
        want = 0.25 + 0.75 * (1 - math.min(1, far))
    end
    shown = shown + (want - shown) * T.anim(math.min(1, dt / 70))
    if shown < 0.02 and not z then shown = 0 end
    self.wearShown = shown
    if z then self.wearRect = z else z = self.wearRect end
    if z and shown > 0 then
        local hot = self:wearableDragged() ~= nil and self:mouseInWearZone(z)
        local c = T.color.accent
        self:drawRect(z[1], z[2], z[3], z[4], (hot and 0.14 or 0.05) * shown, c.r, c.g, c.b)
        T.tileFrame(self, z[1], z[2], z[3], z[4], c, (hot and 1 or 0.45) * shown, WEAR_ZONE_FRAME)
        local ink = hot and T.color.accent or T.color.dim
        T.inkCentre(self, T.upper(getText("IGUI_Knox_DropToWear")), z[1], z[2], z[3], z[4],
            ink.r, ink.g, ink.b, shown, T.fontCaps)
    end
    self:drawEdgeFades(dt)
    self:clearStencilRect()
    -- scroll bar when the content is taller than the column: from the level of the
    -- first section's header down, in the middle of the strip right of the headers
    -- (air on both sides, not against the column's edge)
    local h = self:getHeight()
    if self.contentH > h then
        local top = T.pad
        local trackH = h - top
        local barH = math.max(T.cell, math.floor(trackH * h / self.contentH))
        local barY = top + math.floor(-self:getYScroll() / (self.contentH - h) * (trackH - barH))
        local left = KnoxInventoryPanel.headerX() + KnoxInventoryPanel.headerW()
        local bx = left + math.floor((self:getWidth() - left - 3) / 2)
        local c = T.color.tileEdge
        self:drawRect(bx, barY - self:getYScroll(), 3, barH, 1, c.r, c.g, c.b)
    end
end
