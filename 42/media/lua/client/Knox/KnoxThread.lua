-- The thread from an item's tile or slot to a window about it (bag window,
-- inspect window): right-angled segments, a small square at each end. It
-- leaves the tile from the side facing the window (any of the four), so it
-- never crosses the tile's icon. A window draws it first thing in its
-- prerender, so the window covers its own end of it.

require "Knox/KnoxTheme"

KnoxThread = KnoxThread or {}
local T = KnoxTheme
KnoxThread.FRAME = 3

function KnoxThread.closeRect(w, headerH)
    local gap = 4
    local inset = KnoxThread.FRAME + gap
    local s = headerH - inset - gap
    return w - s - inset, inset, s, s
end

function KnoxThread.drawWindow(win, w, h, headerH, highlight)
    local frame = KnoxThread.FRAME
    win:drawRect(4, 6, w, h, 0.45, 0, 0, 0)
    T.rect(win, 0, 0, w, h, T.color.window)
    T.rect(win, 0, 0, w, headerH, T.color.header)
    T.rect(win, 0, headerH, w, frame, T.color.border)
    T.tileFrame(win, 0, 0, w, h, T.color.hoverEdge, 1, frame)
    if highlight > 0 then T.tileFrame(win, 0, 0, w, h, T.color.accent, highlight, frame) end
end

function KnoxThread.unfold(win, sx, sy, sw, sh)
    return T.unfold(win, sx, sy, sw, sh, KnoxThread.FRAME)
end

function KnoxThread.isOpenFor(item)
    if not item then return false end
    return (KnoxContainerWindow and KnoxContainerWindow.isOpen(item))
        or (KnoxInspectWindow and KnoxInspectWindow.isOpen(item))
        or (KnoxSplitDialog and KnoxSplitDialog.isOpen(item))
        or (KnoxFluidWindow and KnoxFluidWindow.isOpen(item))
        or (KnoxFluidInfo and KnoxFluidInfo.isOpen(item))
        or (KnoxAlarmWindow and KnoxAlarmWindow.isOpen(item))
end

local function absRect(el)
    return el:getAbsoluteX(), el:getAbsoluteY(), el:getWidth(), el:getHeight()
end

local function visible(ui)
    -- B42 getIsVisible only tests this element, even on a hidden tab.
    if ui.isReallyVisible then return ui:isReallyVisible() end
    return ui:getIsVisible()
end

local function tileRect(v, e)
    local x, y, w, h = v:tileRect(e)
    if not x then return end
    y = v:getAbsoluteY() + y - 1
    local area = v.parent
    if area and area.knoxWindow then
        local top = area:getAbsoluteY()
        if y + h + 1 <= top or y >= top + area:getHeight() then return end
    end
    return v:getAbsoluteX() + x - 1, y, w + 1, h + 1
end

local function contains(e, item)
    if not e or e.reserved then return false end
    if e.item == item then return true end
    local items = e.items
    if items and items[2] then
        for i = 1, #items do if items[i] == item then return true end end
    end
    return false
end

-- Author, 2026-12-30. GridView already indexes the displayed tiles. Read
-- current cells and geometry, never cached screen pixels. A merged stack
-- can still contain the item after another one became its representative.
local function hasTally(L)
    if L.tally then for _ in pairs(L.tally) do return true end end
end

local function inView(v, item, skip)
    if not v or v == skip or not v.layout or not visible(v) then return end
    local L = v.layout
    local shown = v.shown and v.shown[item]
    if shown and L.cellAt then
        local e = L:cellAt(shown.x, shown.y)
        if contains(e, item) then return tileRect(v, e) end
    elseif v.shown and not shown and not L.transient then
        if not hasTally(L) then return end
        local c = item.getContainer and item:getContainer()
        if c and v.container and c ~= v.container then return end
    end
    -- A slot number holds no item or view alive. Validate it on every
    -- use, including layouts that were rearranged without a rebuild.
    local list, index = L.placed, L.threadSlot
    if index and contains(list[index], item) then return tileRect(v, list[index]) end
    for i = 1, #list do
        if contains(list[i], item) then
            L.threadSlot = i
            return tileRect(v, list[i])
        end
    end
end

local EMPTY = {}
--- Where an item is shown on screen, as an absolute rect: a grid tile, an
--- equipment slot or a quick slot. nil when not shown. 'skipView' = a grid
--- view not to look in (a bag window's own grid).
function KnoxThread.sourceRect(item, skipView)
    if not item then return end
    -- Same priority as allViews, without rebuilding collapsed grids or
    -- copying lists for every open window on every frame.
    local news = KnoxActions.newsViews
    if news then
        for i = 1, #news do
            local x, y, w, h = inView(news[i], item, skipView)
            if x then return x, y, w, h end
        end
        return
    end
    local s = KnoxScreen and KnoxScreen.instance
    local sections = s and s.inventory and s.inventory.sections
    if sections then
        local player = s:player()
        local active = player and KnoxActions.activeContainer(player)
        for i = #sections, 1, -1 do
            local v = sections[i].view
            if v.container == active then
                local x, y, w, h = inView(v, item, skipView)
                if x then return x, y, w, h end
            end
        end
        for i = 1, #sections do
            local v = sections[i].view
            if v.container ~= active then
                local x, y, w, h = inView(v, item, skipView)
                if x then return x, y, w, h end
            end
        end
    end
    if s and s.loot then
        local x, y, w, h = inView(s.loot.view, item, skipView)
        if x then return x, y, w, h end
    end
    local windows = KnoxContainerWindow and KnoxContainerWindow.list or EMPTY
    for i = 1, #windows do
        local x, y, w, h = inView(windows[i].view, item, skipView)
        if x then return x, y, w, h end
    end
    if not s then return end
    if s.equipment then
        for _, sl in ipairs(s.equipment.slots or EMPTY) do
            if visible(sl) then
                for _, it in ipairs(sl:items()) do
                    -- (held in both hands: from the both hands' slot, not the faint hands)
                    if it == item and (sl.kind ~= "hand" or sl:liveItem() == item) then return absRect(sl) end
                end
            end
        end
    end
    local back = s.equipment and s.equipment.backSlot
    if back and visible(back) and back:item() == item then return absRect(back) end
    for _, q in ipairs(s.quickSlots or EMPTY) do
        if q:item() == item and visible(q) then return absRect(q) end
    end
    return nil
end

--- Draw the thread from the source rect to window `win` (local coordinates
--- of `win`). `active`: bright, else softer.
function KnoxThread.draw(win, sx, sy, sw, sh, headerH, active)
    if not sx then return end
    local ax, ay = win:getAbsoluteX(), win:getAbsoluteY()
    local w, h = win:getWidth(), win:getHeight()
    local inset = 10

    -- gaps between the tile and the window on each axis (negative = overlap)
    local gapRight = ax - (sx + sw)
    local gapLeft = sx - (ax + w)
    local gapBelow = ay - (sy + sh)
    local gapAbove = sy - (ay + h)
    local gapX = math.max(gapRight, gapLeft)
    local gapY = math.max(gapBelow, gapAbove)
    if gapX <= 0 and gapY <= 0 then return end   -- the window covers the tile

    local x1, y1, x2, y2, horizontal
    if gapX >= gapY then
        horizontal = true
        x1 = gapRight > 0 and (sx + sw) or sx
        y1 = sy + math.floor(sh / 2)
        x2 = gapRight > 0 and ax or (ax + w)
        y2 = ay + math.floor(headerH / 2)
    else
        horizontal = false
        x1 = sx + math.floor(sw / 2)
        y1 = gapBelow > 0 and (sy + sh) or sy
        x2 = math.max(ax + inset, math.min(ax + w - inset, x1))
        y2 = gapBelow > 0 and ay or (ay + h)
    end
    x1, y1, x2, y2 = x1 - ax, y1 - ay, x2 - ax, y2 - ay

    local c, a, t = T.color.accent, active and 0.9 or 0.35, KnoxThread.FRAME
    local half = math.floor(t / 2)
    -- Match the line's parity so both sides have the same pixel margin.
    local nodeSize = 6 + t % 2
    local nodeHalf = math.floor(nodeSize / 2)
    local sourceX, sourceY = x1 - nodeHalf, y1 - nodeHalf
    -- Mirror the source node at the window edge. For an odd node, its extra
    -- pixel goes on the opposite side so the two visible ends match.
    local nodeX, nodeY = x2 - nodeHalf, y2 - nodeHalf
    if horizontal then
        nodeX = x2 - (nodeSize - nodeHalf)
    else
        nodeY = y2 - (nodeSize - nodeHalf)
    end

    -- Let the middle segment fill both corners. The ends stop at its edges,
    -- so the translucent segments don't overlap or stick out at the bends.
    if horizontal then
        if x1 > x2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
        local mid = math.floor((x1 + x2) / 2)
        win:drawRect(x1 - half, y1 - half, mid - x1, t, a, c.r, c.g, c.b)
        win:drawRect(mid - half, math.min(y1, y2) - half, t, math.abs(y2 - y1) + t, a, c.r, c.g, c.b)
        win:drawRect(mid - half + t, y2 - half, x2 - mid, t, a, c.r, c.g, c.b)
    else
        if y1 > y2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
        local mid = math.floor((y1 + y2) / 2)
        win:drawRect(x1 - half, y1 - half, t, mid - y1, a, c.r, c.g, c.b)
        win:drawRect(math.min(x1, x2) - half, mid - half, math.abs(x2 - x1) + t, t, a, c.r, c.g, c.b)
        win:drawRect(x2 - half, mid - half + t, t, y2 - mid, a, c.r, c.g, c.b)
    end
    local pa = active and 1 or 0.5
    win:drawRect(sourceX, sourceY, nodeSize, nodeSize, pa, c.r, c.g, c.b)
    win:drawRect(nodeX, nodeY, nodeSize, nodeSize, pa, c.r, c.g, c.b)
end

return KnoxThread
