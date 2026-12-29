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
    if z.scale == scale and z.java == T.javaFonts and z.font == T.fontText then return end
    z.scale, z.java, z.font = scale, T.javaFonts, T.fontText
    local function px(n) return math.max(1, round(n * scale)) end
    local function font(style, size, fallback)
        if T.javaFonts then return T.makeFont(style, px(size)) end
        return T.gameFontUpTo and T.gameFontUpTo(px(size) + 2) or fallback
    end
    z.name, z.count = font("body", 16, T.fontText), font("head", 14, T.fontTile)
    z.title, z.meta = font("title", 16, T.fontHeader), font("body", 14, T.fontTile)
    z.caption, z.detail = font("body", 13, T.fontTile), font("title", 20, T.fontHeader)
    z.key, z.verb = font("title", 14, T.fontTile), font("body", 15, T.fontText)
    z.width, z.head, z.row = px(335), px(22), px(56)
    z.sight, z.above, z.gap, z.left = px(12), px(14), px(26), px(10)
    z.cellH, z.ic, z.big, z.mark, z.cover = px(54), px(21), px(23), px(13), px(20)
    z.cap, z.keyW, z.space, z.dot = px(17), px(19), px(6), px(17)
    z.one, z.two, z.three, z.four, z.five, z.six, z.eight = px(1), px(2), px(3), px(4), px(5), px(6), px(8)
    z.gridY, z.extra, z.foot, z.detailH = px(27), px(107), px(24), px(76)
    z.tipY, z.moreY, z.line, z.small = px(31), px(58), px(21), px(17)
    z.icY, z.captionY, z.heading = px(18), px(33), px(24)
    z.vignetteW, z.vignetteH = px(176), px(148)
    z.pill, z.tabH = px(18), px(13)
end

local S
local function words()
    if not S then
        S = {
            dot = string.char(183), join = "  " .. string.char(183) .. "  ",
            more = getText("IGUI_Knox_VPWheel"), scan = getText("IGUI_Knox_VPScan"),
            fold = "Esc   " .. getText("IGUI_Knox_VPFold"), group = getText("IGUI_Knox_VPGroup"),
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

local function corners(ui, x, y, w, h, z, c, a)
    local l, t = z.eight, z.two
    for i = 0, 1 do
        local u, v = x + i * (w - t), y + i * (h - t)
        T.rect(ui, u, y, t, l, c, a)
        T.rect(ui, u, y + h - l, t, l, c, a)
        T.rect(ui, x, v, l, t, c, a)
        T.rect(ui, x + w - l, v, l, t, c, a)
    end
end

-- Bounds at the two edges of every column also drive the demo hit test.
-- Round the endpoints, not each width: the fifth tile must end on the panel.
local function edge(z, cols, i)
    return round(z.width * (0.5 + (i - cols * 0.5) / 5))
end

function M.tileAt(L, z, x, y)
    if not L.grid or y < L.viewY or y >= L.viewY + L.viewH then return nil end
    local row = math.floor((y - L.viewY) / z.row)
    for i = 1, L.cols do
        if x >= edge(z, L.cols, i - 1) + z.two and x < edge(z, L.cols, i) - z.two then
            local j = L.first + row * 5 + i - 1
            if j <= L.last then return j end
        end
    end
end

function M.layout(p, z, now, animated)
    local n, L, sel = #p.pick, p.L, p.sel
    L.grid = p.expanded and n > 0
    L.ph, L.hasFoot = z.head, p.hintCount > 0
    L.more = not L.grid and not p.locked and (n > 1 or (n > 0 and sel == 0)) and not (p.loot and (p.count > 0 or p.scan))
    L.cols = L.grid and math.min(5, n) or 0
    if L.grid then
        -- Scroll by whole rows only, keeping a visible choice in its place.
        local row = math.floor(math.max(0, sel - 1) / 5)
        local top = math.min(math.max(0, math.ceil(n / 5) - 2), L.top or 0)
        L.top = math.max(row - 1, math.min(row, top))
        L.first = L.top * 5 + 1
        L.last = math.min(n, L.first + 9)
        L.viewY, L.viewH = z.gridY, math.min(2, math.ceil(n / 5)) * z.row
        L.H = z.extra + L.viewH
        L.footY = L.H - z.foot
        if sel ~= L.selected or n ~= L.total then
            L.selected, L.total, L.chosenAt = sel, n, now
            L.position = n > 10 and (sel .. " / " .. n) or nil
        end
    else
        L.top, L.first, L.last, L.selected = 0, 1, 0, nil
        L.viewY, L.viewH = z.gridY, 0
        L.footY = z.tipY
        L.H = L.hasFoot and z.tipY + z.line or z.head
        if L.more then L.H = L.H + z.gridY end
    end
    L.open = L.grid and animated and p.openGridAt and M.smooth((now - p.openGridAt) / 157) or 1
    L.lift = round(z.six * (1 - L.open))
    L.focus = L.grid and animated and M.smooth((now - L.chosenAt) / 145) or 1
end

local function header(ui, p, z, x, y, a)
    local C, L, s = T.color, p.L, words()
    local side = p.sub or (p.loot and p.countText)
    local back = L.grid and s.fold or nil
    local room = z.width - z.eight
    if back then
        local bw = math.min(math.ceil(T.measure(z.meta, back)), math.floor(room * 0.34))
        L.backX = z.width - z.four - bw
        label(ui, T.fit(back, z.meta, bw), x + L.backX, y, bw, z.head, C.text, z.meta, a, "right")
        room = room - bw - z.left
    end
    local extra = L.grid and L.position or nil
    if extra then
        local ew = math.ceil(T.measure(z.meta, extra))
        room = room - ew - z.left
        label(ui, extra, x + z.four + room, y, ew, z.head, C.accent, z.meta, a, "right")
        room = room - z.four
    end
    local pic = p.tex or p.icon
    local iconW = pic and z.gap or 0
    local suffix = side and T.fit(side, z.meta, math.floor(room * 0.47))
    local tail = suffix and math.ceil(T.measure(z.meta, suffix)) + z.dot or 0
    local title = T.fit(p.title or "", z.title, math.max(0, room - tail - iconW))
    local w = math.ceil(T.measure(z.title, title))
    local tx = x + (L.grid and z.four or round((z.width - w - tail - iconW) / 2))
    if pic then
        local tint = not p.tex and C.accent or nil
        ui:drawTextureScaledAspect(pic, tx, y + round((z.head - z.cover) / 2), z.cover, z.cover, a,
            tint and tint.r or 1, tint and tint.g or 1, tint and tint.b or 1)
        tx = tx + iconW
    end
    label(ui, title, tx, y, w, z.head, C.bright, z.title, a, "left")
    if suffix then
        label(ui, s.dot, tx + w, y, z.dot, z.head, C.accent, z.meta, a)
        label(ui, suffix, tx + w + z.dot, y, tail - z.dot, z.head, p.locked and C.badText or C.text, z.meta, a, "left")
    end
end

-- Use the configured key labels and reserve room for all three verbs. Take
-- all stays at the end even when an item gains or loses its use binding.
local caps, widths = {}, {}
local function keys(ui, p, z, x, y, now, a, animated)
    local C, n, used = T.color, p.hintCount, 0
    if n < 1 then return end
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
        local r = p.pick[p.sel]
        local risk = not p.expanded and r and (r.danger or r.locked) and n == 1
        label(ui, T.fit(p.shownLabels[i], z.verb, w), tx, y, w, z.line, risk and C.badText or C.bright, z.verb, a, "left")
        p.hintAt[i * 2 - 1], p.hintAt[i * 2] = x, tx + w
        x = tx + w + z.dot
    end
end

local fallback, haze
local function tile(ui, p, z, r, x, y, w, sel, a, now, animated)
    local C = T.color
    local tone = (r.crossed or r.danger or r.locked) and C.badText or C.accent
    local disabled = r.kind == "act" and not (r.on or r.grp or r.locked)
    if animated and r.enterMs then a = a * M.smooth((now - r.enterMs) / 220) end
    if r.parent and animated then
        local state = r.kind == "act" and p.groups[r.parent] or p.bags[r.parent]
        if state then a = a * M.smooth(state.k) end
    end
    bevel(ui, x, y, w, z.cellH, z.two, C.cell, (sel and 0.76 or 0.56) * a)
    if sel then
        T.rect(ui, x, y, w, z.cellH, tone, 0.19 * a)
        corners(ui, x, y, w, z.cellH, z, tone, a)
    end
    local size = sel and z.ic + round((z.big - z.ic) * p.L.focus) or z.ic
    local ix, iy = x + round((w - size) / 2), y + z.icY - round(size / 2)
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
    if r.crossed and KnoxCrossed then KnoxCrossed.draw(ui, ix + size - z.six, iy - z.five, z.mark, a) end
    if r.ntext then
        local tw = math.min(w - z.four, math.max(z.pill, math.ceil(T.measure(z.caption, r.ntext)) + z.four))
        local tx, ty = math.min(ix + size - z.left, x + w - z.two - tw), iy + size - z.eight
        bevel(ui, tx, ty, tw, z.tabH, z.two, C.cell, a * 0.91)
        label(ui, T.fit(r.ntext, z.caption, tw), tx, ty, tw, z.tabH, C.bright, z.caption, a)
    end
    if r.parent then
        bevel(ui, ix - z.five, iy - z.two, z.five, z.five, z.two, C.accent, a)
    end
    if r.grp or r.bag then
        local st = r.grp and p.groups[r.grp] or p.bags[r.bag]
        T.rect(ui, ix + size, iy + z.two, z.six, z.one, C.accent, a)
        if not (st and st.to) then T.rect(ui, ix + size + z.three, iy, z.one, z.six, C.accent, a) end
    end
    local col = (sel or r.crossed or r.danger or r.locked) and tone or C.text
    label(ui, T.fit(r.name, z.caption, w - z.two), x + z.one, y + z.captionY, w - z.two, z.small, col, z.caption, ia)
    if r.index and not p.ghost and not p.pendingAt and p.src.actionProgress then
        local progress = p.src.actionProgress(r.index)
        if progress and progress > 0 then
            T.rect(ui, x, y + z.cellH - z.two, round(w * math.min(1, progress)), z.two, C.accent, a)
        end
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
        r.meta = (prefix and prefix .. s.join or "") .. r.wtext .. (suffix and s.join .. suffix or "")
        r.binding = key
    end
    local st = r.bag and p.bags[r.bag]
    if st and st.to and r.contents then return r.contents, C.accent end
    return r.meta, r.crossed and C.badText or C.text
end

local function caption(ui, p, z, x, y, r, a)
    if not r then return end
    local C = T.color
    local meta, color = detail(p, r)
    local offset = (meta or r.req) and 0 or z.eight
    local title = T.fit(r.name, z.detail, z.width)
    local tone = (r.crossed or r.danger or r.locked) and C.badText or C.bright
    label(ui, title, x, y + offset + round(z.three * (1 - p.L.focus)), z.width, z.heading,
        tone, z.detail, a * (0.82 + 0.18 * p.L.focus))
    if r.req then requirements(ui, z, r, x, y + z.gap, a)
    elseif meta then label(ui, T.fit(meta, z.meta, z.width), x, y + z.gap, z.width, z.small, color, z.meta, a) end
end

function M.draw(ui, p, z, x, y, now, a, animated)
    if a < 0.01 then return end
    local C, L = T.color, p.L
    y, a = y + L.lift, a * (0.7 + 0.3 * L.open)
    if haze == nil then haze = getTexture("media/ui/firstrun/shadow.png") or false end
    if haze then
        local w = L.grid and z.width + z.vignetteW or round(z.width * 1.14)
        local h = L.H + (L.grid and z.vignetteH or round(z.vignetteH / 2))
        ui:drawTextureScaled(haze, x + round((z.width - w) / 2), y + round((L.H - h) / 2), w, h,
            a * (L.grid and 0.88 or 0.8), 0.024, 0.043, 0.067)
    end
    header(ui, p, z, x, y, a)
    if L.grid then
        for i = L.first, L.last do
            local j = i - L.first
            local left = edge(z, L.cols, j % 5)
            local w = edge(z, L.cols, j % 5 + 1) - left
            tile(ui, p, z, p.pick[i], x + left + z.two, y + L.viewY + math.floor(j / 5) * z.row,
                w - 2 * z.two, p.sel == i, a, now, animated)
        end
        caption(ui, p, z, x, y + L.H - z.detailH, p.pick[p.sel], a)
    elseif L.more then
        label(ui, T.fit(words().more, z.meta, z.width), x, y + L.H - z.line, z.width, z.small, C.accent, z.meta, a)
    end
    if L.hasFoot then keys(ui, p, z, x, y + L.footY, now, a, animated) end
end

-- Author's concept 05: a held bag marks time around the sight. The first
-- quarter is the hold threshold, the rest is the actual transfer.
local white
local ringX, ringY = {}, {}
for i = 0, 32 do
    local angle = math.pi * i / 16
    ringX[i], ringY[i] = math.sin(angle), -math.cos(angle)
end
function M.holdRing(ui, z, x, y, progress, a)
    if white == nil then white = getTexture("media/white.png") or false end
    if not white then return end
    local C = T.color
    local outer, inner = 17 * z.scale, 15 * z.scale
    for i = 1, 32 do
        local dx, dy, u, v = ringX[i - 1], ringY[i - 1], ringX[i], ringY[i]
        local lit = i <= 32 * progress
        T.quad(ui, white, x + dx * inner, y + dy * inner, x + dx * outer, y + dy * outer,
            x + u * outer, y + v * outer, x + u * inner, y + v * inner, lit and C.accent or C.cell, lit and a or a * 0.66)
    end
end

return KnoxCrosshairLook
