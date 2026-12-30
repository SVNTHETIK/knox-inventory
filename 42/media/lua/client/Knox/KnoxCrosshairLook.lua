-- Viewpoint loot and world actions, the author's two-level inspection (vp_concepts 05), 2026-12-29.
-- One drawing for the HUD, the news demo and the options / first run cards.
-- The caller owns the list, input and clocks. Nothing here reads the live target.
require "Knox/KnoxTheme"

KnoxCrosshairLook = KnoxCrosshairLook or {}
local M, T = KnoxCrosshairLook, KnoxTheme
local function round(x) return math.floor(x + 0.5) end

function M.smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- All distances from the approved drawing are for a 48 px cell.
function M.sizes(z, scale)
    if z.scale == scale and z.java == T.javaFonts and z.font == T.fontText and z.itemSide then return end
    z.scale, z.java, z.font = scale, T.javaFonts, T.fontText
    local function px(n) return math.max(1, round(n * scale)) end
    local function font(style, size, fallback)
        if T.javaFonts then return T.makeFont(style, px(size)) end
        return T.gameFontUpTo and T.gameFontUpTo(px(size) + 2) or fallback
    end
    z.name, z.count = font("body", 16, T.fontText), font("head", 14, T.fontTile)
    z.title, z.meta = font("title", 16, T.fontHeader), font("body", 14, T.fontTile)
    z.detail = font("title", 20, T.fontHeader)
    z.key, z.verb = font("title", 14, T.fontTile), font("body", 15, T.fontText)
    z.width, z.head, z.row = px(335), px(22), px(56)
    z.sight, z.above, z.gap, z.left = px(12), px(14), px(26), px(10)
    z.ic, z.big, z.cover = px(21), px(23), px(20)
    z.itemSide, z.itemMark = px(32), px(10)
    z.cap, z.keyW, z.space, z.dot = px(17), px(19), px(6), px(17)
    z.one, z.two, z.three, z.four, z.five, z.six, z.eight = px(1), px(2), px(3), px(4), px(5), px(6), px(8)
    z.gridY, z.extra, z.foot, z.detailH = px(27), px(107), px(24), px(76)
    z.tipY, z.moreY, z.line, z.small = px(31), px(58), px(21), px(17)
    z.heading = px(24)
    z.vignetteW, z.vignetteH = px(176), px(148)
    z.pill, z.tabH = px(18), px(13)
end

local S
local function words()
    if not S then
        S = {
            dot = string.char(183), join = "  " .. string.char(183) .. "  ",
            more = getText("IGUI_Knox_VPWheel"), group = getText("IGUI_Knox_VPGroup"),
            risk = getText("IGUI_Knox_VPRisk"), danger = getText("IGUI_Knox_VPDanger"),
            locked = getText("IGUI_Knox_VPLocked"), empty = getText("IGUI_Knox_VPEmpty")
        }
    end
    return S
end

local band, opts = {}, {}
local function label(ui, s, x, y, w, h, color, f, a, align, key)
    if not s or s == "" or w <= 0 or a < 0.01 then return end
    band[1], band[2], band[3], band[4] = x, y, w, h
    opts.font, opts.a, opts.align, opts.inkRef = f, a, align or "centre", key or "H"
    T.label(ui, s, band, color, opts)
end

local function bevel(ui, x, y, w, h, d, c, a)
    T.rect(ui, x, y + d, w, h - 2 * d, c, a)
    for i = 1, d do
        T.rect(ui, x + i, y + d - i, w - i * 2, 1, c, a)
        T.rect(ui, x + i, y + h - d + i - 1, w - i * 2, 1, c, a)
    end
end

local ITEM_FRAME = 3   -- physical pixels at every HUD scale (author 2026-12-30)

-- Author 2026-12-30. Items, search and actions share one square grid.
-- Only the selected entry has a name, below the grid.
local function itemTile(r)
    return r.kind == "item" or (r.item and not r.icon)
end

function M.tileAt(L, _, x, y)
    if not L.grid or y < L.viewY or y >= L.viewY + L.viewH then return nil end
    for i = L.first, L.last do
        local b = L.cells[i - L.first + 1]
        if i ~= L.scanAt and x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then
            return L.scanAt and i > L.scanAt and i - 1 or i
        end
    end
end

-- Author 2026-12-30. The two edges share one clock. Reversing the
-- wheel mid-wrap trades the entering and leaving parts in place.
local SLIDE_MS = 145
function M.wrapProgress(L, now, dir)
    if dir then
        local elapsed = L.wrapAt and now - L.wrapAt or SLIDE_MS
        local rewind = L.wrapDir == -dir and math.max(0, SLIDE_MS - elapsed) or 0
        L.wrapAt, L.wrapDir = now - rewind, dir
    end
    if not L.wrapAt then return nil end
    local t = (now - L.wrapAt) / SLIDE_MS
    if t >= 1 then L.wrapAt = nil return nil end
    return M.smooth(t)
end

-- Author 2026-12-30. The wheel retargets the frame from its current
-- position, even when wheel ticks arrive on consecutive frames.
local function slideFrame(L, b, sel, now, animated)
    if not b or not animated then
        L.frameAt, L.frameX, L.frameY = nil, nil, nil
        L.wrapAt, L.wrapK = nil, nil
        return
    end
    if L.side ~= b.w or (sel ~= L.selected and L.wheelTo ~= sel) then L.wrapAt = nil end
    local dir = L.wheelTo == sel and L.frameX and L.side == b.w and L.wheelWrap or nil
    L.wrapK = (dir or L.wrapAt) and M.wrapProgress(L, now, dir) or nil
    if not dir and not L.frameAt and L.frameX == b.x and L.frameY == b.y and L.side == b.w then return end
    if L.frameAt then
        local t = math.max(0, 1 - (now - L.frameAt) / SLIDE_MS)
        if sel == L.selected and L.aimId == b.id then L.aimX, L.aimY = b.x, b.y end
        L.frameX = L.aimX + (L.fromX - L.aimX) * t * t
        L.frameY = L.aimY + (L.fromY - L.aimY) * t * t
        if t == 0 then L.frameAt = nil end
    end
    if dir then
        L.exitX, L.exitY = round(L.frameX), round(L.frameY)
        L.frameAt = nil
    elseif L.wheelTo == sel and L.frameX and L.side == b.w and (L.frameX ~= b.x or L.frameY ~= b.y) then
        L.fromX, L.fromY, L.frameAt = L.frameX, L.frameY, now
    elseif sel ~= L.selected or L.side ~= b.w or L.aimId ~= b.id then
        L.frameAt = nil
    end
    L.aimX, L.aimY, L.side, L.aimId = b.x, b.y, b.w, b.id
    if not L.frameAt then L.frameX, L.frameY = b.x, b.y end
end

-- Author 2026-12-30. Keep the last painted positions until every new
-- slot has found its predecessor. The list itself changes immediately.
local function placeCells(p, L, z, left, step, now, animated)
    local cells, count = L.cells, L.last - L.first + 1
    local prev = L.visibleCount or 0
    local scroll = prev > 0 and L.page ~= L.first
    local glide = animated and prev > 0 and cells[1].w == z.itemSide and not (scroll and L.wheelWrap)
    for i = 1, count do
        local b = cells[i]
        if not b then b = {} cells[i] = b end
        local at = L.first + i - 1
        local r = at ~= L.scanAt and p.pick[L.scanAt and at > L.scanAt and at - 1 or at]
        -- Action indices can change when an earlier option disappears.
        local id = r and (r.label or r.key or r)
        local x = left + ((i - 1) % 5) * step
        local y = L.viewY + math.floor((i - 1) / 5) * step
        if not glide or not id then
            b.moveAt = nil
        elseif i > prev or b.id ~= id or b.used or b.tx ~= x or b.ty ~= y then
            local old
            for j = 1, prev do
                local q = cells[j]
                if q.id == id and not q.used then old = q break end
            end
            b.moveAt = nil
            if old then
                old.used = true
                b.fromX, b.fromY, b.fromA = old.x, old.y, old.opacity
                -- At a row break enter from the adjacent end instead
                -- of crossing four icons or covering the caption.
                if old.y >= L.viewY + L.viewH or math.abs(x - old.x) > 2 * step then
                    b.fromX, b.fromY, b.fromA = x + (x > old.x and step or -step) * 0.5, y, 0
                end
                b.moveAt = now
            elseif scroll then
                b.fromX, b.fromY, b.fromA = x, y + (L.first > L.page and 1 or -1) * z.six, 0
                b.moveAt = now
            end
        else
            b.used = true
        end
        b.nextId, b.tx, b.ty = id, x, y
    end
    for i = 1, count do
        local b = cells[i]
        b.id, b.used = b.nextId, nil
        b.w, b.h = z.itemSide, z.itemSide
        if b.moveAt and now - b.moveAt >= SLIDE_MS then b.moveAt = nil end
        if b.moveAt then
            local t = M.smooth((now - b.moveAt) / SLIDE_MS)
            b.x = round(b.fromX + (b.tx - b.fromX) * t)
            b.y = round(b.fromY + (b.ty - b.fromY) * t)
            b.opacity = b.fromA + (1 - b.fromA) * t
        else
            b.x, b.y, b.opacity = b.tx, b.ty, 1
        end
    end
    for i = count + 1, prev do
        local b = cells[i]
        b.id, b.nextId, b.used, b.moveAt = nil, nil, nil, nil
    end
    L.visibleCount, L.page = count, L.first
end

-- Author 2026-12-30. Follow changes from the current shade, even if a
-- short search finishes before the first transition has settled.
local function approach(value, target, k)
    if not value or value == target or k == 1 then return target end
    value = value + (target - value) * k
    if math.abs(target - value) < 0.005 then return target end
    return value
end

function M.layout(p, z, now, animated)
    local n, L, sel = #p.pick, p.L, p.sel
    -- The active search cell has a place in the picture only. Never let
    -- the wheel, a click or an action choose an undiscovered item.
    L.scanAt = p.expanded and p.scan and (p.scanAt or n + 1) or nil
    local slots = L.scanAt and n + 1 or n
    L.grid = p.expanded and slots > 0
    L.ph, L.hasFoot = z.head, p.hintCount > 0
    L.more = not L.grid and not p.locked and (n > 1 or (n > 0 and sel == 0)) and not (p.loot and (p.count > 0 or p.scan))
    L.cols = L.grid and math.min(5, math.max(1, n + (L.scanAt and (p.scanSlots or 0) or 0))) or 0
    if L.grid then
        -- Scroll by whole rows only, keeping a visible choice in its place.
        local selected = L.scanAt and sel >= L.scanAt and sel + 1 or sel
        local row = math.floor(math.max(0, selected - 1) / 5)
        local top = math.min(math.max(0, math.ceil(slots / 5) - 2), L.top or 0)
        L.top = math.max(row - 1, math.min(row, top))
        L.first = L.top * 5 + 1
        L.last = math.min(slots, L.first + 9)
        L.cells = L.cells or {}
        L.viewY = z.gridY
        local step = z.itemSide + z.two
        local left = round((z.width - L.cols * step + z.two) / 2)
        L.viewH = L.last >= L.first + 5 and 2 * step or step
        placeCells(p, L, z, left, step, now, animated)
        L.H = z.extra + L.viewH
        L.footY = L.H - z.foot
        slideFrame(L, sel > 0 and sel <= n and L.cells[selected - L.first + 1], sel, now, animated)
        local choice = p.pick[sel]
        local key = choice and (choice.key or choice.name)
        -- New finds can also push the same selected action to a later slot.
        if not L.selected or key ~= L.choice then L.chosenAt, L.choice = now, key end
        if sel ~= L.selected or n ~= L.total then
            L.selected, L.total = sel, n
            L.position = n > 10 and (sel .. " / " .. n) or nil
        end
    else
        L.top, L.first, L.last, L.selected, L.visibleCount = 0, 1, 0, nil, 0
        L.frameAt, L.frameX, L.frameY = nil, nil, nil
        L.wrapAt, L.wrapK = nil, nil
        L.viewY, L.viewH = z.gridY, 0
        L.footY = z.tipY
        L.H = L.hasFoot and z.tipY + z.line or z.head
        if L.more then L.H = L.H + z.gridY end
    end
    L.wheelTo, L.wheelWrap = nil, nil
    L.open = p.expanded and animated and p.openGridAt and M.smooth((now - p.openGridAt) / 157) or 1
    L.lift = round(z.six * (1 - L.open))
    L.focus = L.grid and animated and M.smooth((now - L.chosenAt) / 145) or 1
    local k = animated and L.updatedAt and (1 - 0.5 ^ (math.max(0, now - L.updatedAt) / 36)) or 1
    L.updatedAt = now
    L.shadeGrid = approach(L.shadeGrid, L.grid and 1 or 0, k)
    L.shadeH = approach(L.shadeH, L.H, k)
    local pending = L.pendingSearch
    if pending == nil then pending = p.scan end
    L.pending = pending
    -- Ground loot has no container to inspect. Preview cards have no live list.
    if p.loot and not p.locked and (p.cover or not p.containers) then
        if not L.counter then L.counter = {} end
        if L.found ~= p.count then L.found, L.digits = p.count, tostring(p.count) end
        local unknown = pending and p.count == 0 and not (L.busySearch or p.scanFrac)
        local width = math.max(z.cover, math.ceil(T.measure(z.count, L.digits)) + z.left)
        L.plateW = approach(L.plateW, width, k)
        L.shown = approach(L.shown, unknown and 0 or 1, k)
        L.done = approach(L.done, pending and 0 or 1, k)
    else
        L.plateW, L.shown, L.done = nil, nil, nil
    end
end

-- Author 2026-12-30. Only overflowing titles slide, with soft edges.
local function nameBand(ui, L, key, title, x, y, w, h, color, font, a, align, outer)
    if w <= 0 or a < 0.01 then return end
    local st = L[key]
    if T.measure(font, title) > w then
        if T.animOn() then
            if not st then st = {} L[key] = st end
            local _, ty = T.inkOrigin(title, x, y, w, h, font, "H")
            T.marquee(ui, st, title, x, ty, w, color, font, a, outer, true)
            return
        end
        title = T.fit(title, font, w)
    end
    if st then st.text = nil end
    label(ui, title, x, y, w, h, color, font, a, align)
end

-- Author 2026-12-30. Same three states as the Tab surroundings list.
-- Count discovered items only, never actions or the contents of open bags.
local plateBase, plateTint = {}, {}
local function foundPlate(ui, L, z, x, y, w, a)
    local C = T.color
    local shown, done = L.shown, L.done
    if shown == 0 then
        T.rect(ui, x, y, w, z.cover, C.tileEdge, a)
        L.counter.text, L.counter.old = nil, nil
        return
    end
    local base = done == 1 and C.accent or done == 0 and C.cell or T.mixInto(plateBase, C.cell, C.accent, done)
    if shown < 1 then base = T.mixInto(plateBase, C.tileEdge, base, shown) end
    T.rect(ui, x, y, w, z.cover, base, a)
    local c = T.mixInto(plateTint, C.accent, C.ink, done)
    if done < 1 then T.tileFrame(ui, x, y, w, z.cover, C.accent, a * shown * (1 - done), ITEM_FRAME) end
    T.rollNumber(ui, L.counter, L.digits, x, y, w, z.cover, c.r, c.g, c.b, a * shown, z.count)
end

local function header(ui, p, z, x, y, a, outer)
    local C, L, s = T.color, p.L, words()
    local plateW = round(L.plateW or 0)
    local side = p.sub or (p.loot and (plateW == 0 or (p.count == 0 and not L.pending)) and p.countText)
    -- Keep the title centred even when the scroll position or a distant
    -- search cell is visible at the right edge.
    local right = z.four
    if L.scanAt and (L.scanAt < L.first or L.scanAt > L.last) then
        KnoxSearch.drawCurrent(ui, x + z.width - right - z.cover, y + z.one, z.cover, z.cover, p.scanFrac or 0, a, z.one)
        right = right + z.gap
    end
    local extra = L.grid and L.position or nil
    if extra then
        local ew = math.ceil(T.measure(z.meta, extra))
        label(ui, extra, x + z.width - right - ew, y, ew, z.head, C.accent, z.meta, a, "right")
        right = right + ew + z.left
    end
    local pic = p.tex or p.icon
    local iconW = pic and z.gap or 0
    local badgeW = plateW > 0 and plateW + z.space or 0
    local room = math.max(0, z.width - 2 * right - iconW - badgeW)
    local suffix = side and T.fit(side, z.meta, math.floor(room * 0.47))
    local tail = suffix and math.ceil(T.measure(z.meta, suffix)) + z.dot or 0
    local title = p.title or ""
    local w = math.min(math.ceil(T.measure(z.title, title)), math.max(0, room - tail))
    local span = iconW + w + tail + badgeW
    L.headLeft = round((z.width - span) / 2)
    L.headRight = L.headLeft + span
    local tx = x + L.headLeft
    if pic then
        local tint = not p.tex and C.accent or nil
        ui:drawTextureScaledAspect(pic, tx, y + round((z.head - z.cover) / 2), z.cover, z.cover, a,
            tint and tint.r or 1, tint and tint.g or 1, tint and tint.b or 1)
        tx = tx + iconW
    end
    nameBand(ui, L, "headerSlide", title, tx, y, w, z.head, C.bright, z.title, a, "left", outer)
    if suffix then
        label(ui, s.dot, tx + w, y, z.dot, z.head, C.accent, z.meta, a)
        label(ui, suffix, tx + w + z.dot, y, tail - z.dot, z.head, p.locked and C.badText or C.text, z.meta, a, "left")
    end
    if plateW > 0 then
        foundPlate(ui, L, z, x + L.headRight - plateW, y + round((z.head - z.cover) / 2), plateW, a)
    end
end

-- Use the configured key labels and reserve room for all three verbs. Take
-- all stays at the end even when an item gains or loses its use binding.
local caps, widths = {}, {}
local function keys(ui, p, z, x, y, now, a, animated)
    local C, n, used = T.color, p.hintCount, 0
    if n < 1 then return end
    local waiting = p.L.searchHints
    local r = p.pick[p.sel]
    local risk = not p.expanded and r and (r.danger or r.locked) and n == 1
    -- Author, 2026-12-30. The same three hints cost 89 us/frame at a
    -- dresser. Record only the settled HUD strip. A new target owns new
    -- hit rectangles. Never reuse these inside a preview's own recording.
    local list
    if ui == p.layer and p.src == p.LIVE and knoxListDraw then
        if a == 1 and n <= 3 and not (animated and p.pressAt and now - p.pressAt < 145) then
            list = M.keysList
            if not list then list = T.newList() M.keysList = list end
            if list.at ~= p.hintAt or list.scale ~= z.scale or list.waiting ~= waiting or list.risk ~= risk then
                list.ok, list.at, list.scale, list.waiting, list.risk = false, p.hintAt, z.scale, waiting, risk
            end
            local k, l = p.shownKeys, p.shownLabels
            if T.listDraw(ui, list, x, y, k[1], l[1], k[2], l[2], k[3], l[3]) then return end
        elseif M.keysList then
            M.keysList.ok = false
        end
    end
    if waiting then a, animated = a * 0.55, false end
    local free = z.width - z.dot * (n - 1) - n * z.space
    for i = 1, n do
        local cap = math.max(z.keyW, math.ceil(T.measure(z.key, p.shownKeys[i])) + z.eight)
        caps[i] = math.min(cap, math.floor(z.width * 0.48 / n))
        widths[i] = math.ceil(T.measure(z.verb, p.shownLabels[i]))
        free = free - caps[i]
        used = used + widths[i]
    end
    while used > free do
        local longest = 1
        for i = 2, n do if widths[i] > widths[longest] then longest = i end end
        local cut = math.min(used - free, math.max(1, widths[longest] - math.floor(free / n)))
        widths[longest], used = widths[longest] - cut, used - cut
    end
    x = x + round((free - used) / 2)
    for i = 1, n do
        local kw, w = caps[i], widths[i]
        local key = T.fit(p.shownKeys[i], z.key, kw - z.two)
        local code = i == 1 and 1 or (i == n and 2 or 4)
        local down = animated and p.pressAt and p.lastPress == code and (1 - M.smooth((now - p.pressAt) / 145)) or 0
        local ky = y + round((z.line - z.cap) / 2)
        bevel(ui, x, ky + z.two, kw, z.cap, z.two, C.cell, a * 0.94)
        ky = ky + round(z.two * down)
        bevel(ui, x, ky, kw, z.cap, z.two, i == 1 and C.accent or C.text, a * 0.96)
        T.rect(ui, x + z.two, ky, kw - 2 * z.two, 1, C.bright, a * 0.6)
        label(ui, key, x, ky, kw, z.cap, C.ink, z.key, a, "centre", key)
        local tx = x + kw + z.space
        label(ui, T.fit(p.shownLabels[i], z.verb, w), tx, y, w, z.line, risk and C.badText or C.bright, z.verb, a, "left")
        p.hintAt[i * 2 - 1], p.hintAt[i * 2] = not waiting and x or nil, tx + w
        x = tx + w + z.dot
    end
    if list then T.listEnd(list) end
end

local fallback, haze
-- Author 2026-12-30. Like the inventory, fade queued moves, but keep
-- looking through the stack for the item actually moving or in use.
local function progressOf(p, r, current, delta)
    if p.ghost or p.pendingAt or not p.src then return nil end
    if r.index and p.src.actionProgress then
        local progress = p.src.actionProgress(r.index)
        if progress and progress > 0 then return progress end
        return nil
    end
    if current == false or not r.items then return nil end
    local queued = false
    for _, it in ipairs(r.items) do
        local progress = p.src.pending(it)
        if progress then
            if progress > 0 then return progress, true end
            queued = true
        elseif it == current then
            return delta
        end
    end
    if queued then return 0, true end
end

local function tile(ui, p, z, r, x, y, b, sel, a, now, animated, current, delta, slot)
    local C = T.color
    local w, h = b.w, b.h
    local tone = (r.crossed or r.danger or r.locked) and C.badText or C.accent
    local disabled = r.kind == "act" and not (r.on or r.grp or r.locked)
    if animated and r.enterMs and now - r.enterMs < T.TILE_SETTLE_MS then
        local t = T.anim((now - r.enterMs) / T.TILE_SETTLE_MS, "anim.settle")
        local dy, opacity = T.tileSettle(t, h)
        y, a = y - dy, a * opacity
    end
    if r.parent and animated then
        local state = r.kind == "act" and p.groups[r.parent] or p.bags[r.parent]
        if state then a = a * M.smooth(state.k) end
    end
    local progress, moving = progressOf(p, r, current, delta)
    -- The wheel frame remains visible while an incoming row fades in.
    local travelling = p.L.frameAt or p.L.wrapK
    if sel and travelling then p.L.frameAlpha = moving and a * 0.4 or a end
    a = a * (b.opacity or 1)
    local overlay = a
    if moving then a = a * 0.4 end
    -- Author 2026-12-30. Item names live in the detail area only. Use
    -- the inventory's fill, including stacks, bottles and Crossed.
    local item = itemTile(r)
    if item then
        if p.src and p.src.appearance and (not r.inkAt or now - r.inkAt >= 500) then
            p.src.appearance(r)
            r.inkAt = now
        elseif not r.cat and p.src and p.src.category then
            r.cat = T.category[p.src.category(r.item)]
        end
        local cat = r.crossed and KnoxCrossed and KnoxCrossed.color or r.cat or T.category.misc
        T.tileFill(ui, x, y, w, h, r.level, cat, a)
    else
        T.rect(ui, x, y, w, h, C.cell, (sel and 0.76 or 0.56) * a)
        if sel then T.rect(ui, x, y, w, h, tone, 0.19 * a) end
    end
    -- Same solid selection frame as KnoxGridView, including frozen items (author, 2026-12-30).
    local edge = (moving or (sel and not travelling)) and C.accent or (item and r.frozen and T.FROZEN_FRAME or C.tileFrame)
    T.tileFrame(ui, x, y, w, h, edge, moving and 0.9 * overlay or a, ITEM_FRAME)
    local size = item and math.floor(w * 0.85) or (sel and z.ic + round((z.big - z.ic) * p.L.focus) or z.ic)
    local ix, iy = x + round((w - size) / 2), y + round((h - size) / 2)
    -- Author 2026-12-30. Follow the actual queue, even after the wheel
    -- moves to another stack. A queued transfer has zero progress.
    if progress and animated then
        local dx, dy = T.itemShake(now, slot % 5, math.floor(slot / 5))
        ix, iy = ix + dx, iy + dy
    end
    local ia = disabled and a * 0.55 or a
    if r.picture then
        ui:drawTextureScaledAspect(r.picture, ix, iy, size, size, ia, 1, 1, 1)
    elseif r.item and (r.kind == "item" or not r.icon) then
        p.src.icon(ui, r.item, ix, iy, ia, size)
    else
        local image = r.icon
        if not image then
            if fallback == nil then fallback = getTexture("media/ui/knoxicons/menu_here.png") or false end
            image = fallback
        end
        local tint = (sel or r.danger or r.locked) and tone or C.bright
        if image then ui:drawTextureScaledAspect(image, ix, iy, size, size, ia, tint.r, tint.g, tint.b) end
    end
    if moving then
        if progress > 0 then T.progress(ui, x, y, w, h, progress, overlay) end
    elseif progress then
        T.inUse(ui, x, y, w, h, progress, ITEM_FRAME, overlay)
    end
    if r.crossed and KnoxCrossed then KnoxCrossed.draw(ui, x + w - z.itemMark - z.two, y + z.two, z.itemMark, a) end
    if r.parent then
        bevel(ui, x + z.two, y + z.two, z.five, z.five, z.two, C.accent, a)
    end
    if r.grp or r.bag then
        local st = r.grp and p.groups[r.grp] or p.bags[r.bag]
        local bx, by = x + w - z.eight, y + h - z.eight
        T.rect(ui, bx, by + z.two, z.six, z.one, C.accent, a)
        if not (st and st.to) then T.rect(ui, bx + z.three, by, z.one, z.six, C.accent, a) end
    end
end

-- Preserve the actual list of missing tools, including its fitted "+ N more".
local function requirements(ui, z, r, x, y, a)
    local C, s = T.color, words()
    x = x + round((z.width - r.reqWidth) / 2)
    for k = 1, r.reqN do
        local part = r.req[k]
        if k > 1 then label(ui, s.dot, x + r.dotX[k], y, z.dot, z.small, C.text, z.count, a, "left") end
        label(ui, (k == 1 and r.reqCut) or part.s, x + r.reqX[k], y, z.width, z.small,
            part.bad and C.badText or C.text, z.count, a, "left")
    end
    if r.reqMore then
        label(ui, s.dot, x + r.moreDotX, y, z.dot, z.small, C.text, z.count, a, "left")
        label(ui, r.reqMore, x + r.moreX, y, z.width, z.small,
            r.reqMoreBad and C.badText or C.text, z.count, a, "left")
    end
end

local function detail(p, r)
    local s, C = words(), T.color
    if r.locked then return s.locked, C.badText end
    if r.danger then return s.danger, C.badText end
    if r.grp then return s.group, C.accent end
    if r.kind ~= "item" then return r.inside, C.accent end
    -- Binding labels may change while looking at the same bag.
    local key = r.bag and p.shownKeys[1]
    if not r.meta or key ~= r.binding then
        local suffix
        if key then suffix = getText("IGUI_Knox_VPHoldBag", key) end
        local prefix = r.crossed and s.risk or r.inside
        r.meta = (prefix and prefix .. s.join or "") .. (r.ntext and r.ntext .. s.join or "") .. r.wtext .. (suffix and s.join .. suffix or "")
        r.binding = key
    end
    local st = r.bag and p.bags[r.bag]
    if st and st.to and r.contents then return r.contents, C.accent end
    return r.meta, r.crossed and C.badText or C.text
end

local function caption(ui, p, z, x, y, r, a, outer)
    if not r then return end
    local C = T.color
    local meta, color = detail(p, r)
    local offset = (meta or r.req) and 0 or z.eight
    local tone = (r.crossed or r.danger or r.locked) and C.badText or C.bright
    nameBand(ui, p.L, "detailSlide", r.name, x, y + offset + round(z.three * (1 - p.L.focus)), z.width, z.heading,
        tone, z.detail, a * (0.82 + 0.18 * p.L.focus), "centre", outer)
    if r.req then requirements(ui, z, r, x, y + z.gap, a)
    elseif meta then label(ui, T.fit(meta, z.meta, z.width), x, y + z.gap, z.width, z.small, color, z.meta, a) end
end

-- Clip the four strokes to their own slot without changing the enclosing
-- stencil. The far stroke disappears instead of squeezing the square.
local function framePart(ui, x, y, side, shift, a)
    local w = side - math.abs(shift)
    if w <= 0 then return end
    local c, t = T.color.accent, ITEM_FRAME
    x = x + math.max(0, shift)
    T.rect(ui, x, y, w, t, c, a)
    T.rect(ui, x, y + side - t, w, t, c, a)
    local left = math.min(w, t + math.min(0, shift))
    local right = math.min(w, t - math.max(0, shift))
    if left > 0 then T.rect(ui, x, y + t, left, side - 2 * t, c, a) end
    if right > 0 then T.rect(ui, x + w - right, y + t, right, side - 2 * t, c, a) end
end

function M.draw(ui, p, z, x, y, now, a, animated, outer)
    if a < 0.01 then return end
    local C, L = T.color, p.L
    if haze == nil then haze = getTexture("media/ui/firstrun/shadow.png") or false end
    if haze then
        local k = L.shadeGrid
        local w = round(z.width * 1.14 * (1 - k) + (z.width + z.vignetteW) * k)
        local h = round(L.shadeH + z.vignetteH * (0.5 + 0.5 * k))
        ui:drawTextureScaled(haze, x + round((z.width - w) / 2), y + round((L.shadeH - h) / 2), w, h,
            a * (0.8 + 0.08 * k), 0.024, 0.043, 0.067)
    end
    header(ui, p, z, x, y, a, outer)
    local headerAlpha = a
    if L.grid then
        y, a = y + L.lift, a * L.open
        local current, delta
        if p.loot and p.src and p.src.currentItem and not p.ghost and not p.pendingAt then
            current, delta = p.src.currentItem()
        end
        for i = L.first, L.last do
            local b = L.cells[i - L.first + 1]
            local tx, ty = x + b.x, y + b.y
            if i == L.scanAt then
                -- Identical to the active inventory cell (author 2026-12-30).
                KnoxSearch.drawCurrent(ui, tx, ty, b.w, b.h, p.scanFrac or 0, a, ITEM_FRAME)
            else
                local k = L.scanAt and i > L.scanAt and i - 1 or i
                tile(ui, p, z, p.pick[k], tx, ty, b, p.sel == k, a, now, animated, current, delta, i - 1)
            end
        end
        -- Above every tile so moving left and right looks the same.
        if L.wrapK then
            local shift = round(z.itemSide * L.wrapK) * L.wrapDir
            framePart(ui, x + L.exitX, y + L.exitY, z.itemSide, shift, L.frameAlpha)
            framePart(ui, x + round(L.frameX), y + round(L.frameY), z.itemSide, shift - L.wrapDir * z.itemSide, L.frameAlpha)
        elseif L.frameAt then
            T.tileFrame(ui, x + round(L.frameX), y + round(L.frameY), z.itemSide, z.itemSide, C.accent, L.frameAlpha, ITEM_FRAME)
        end
        caption(ui, p, z, x, y + L.H - z.detailH, p.pick[p.sel], a, outer)
    elseif L.more then
        label(ui, T.fit(words().more, z.meta, z.width), x, y + L.H - z.line, z.width, z.small, C.accent, z.meta, a)
    end
    if not L.grid and L.detailSlide then L.detailSlide.text = nil end
    if L.hasFoot then keys(ui, p, z, x, y + L.footY, now, L.searchHints and headerAlpha or a, animated) end
end

return KnoxCrosshairLook
