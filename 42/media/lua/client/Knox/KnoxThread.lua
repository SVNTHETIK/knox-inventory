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

--- Where an item is shown on screen, as an absolute rect: a grid tile, an
--- equipment slot or a quick slot. nil when not shown. `skipView` = a grid
--- view not to look in (a bag window's own grid).
function KnoxThread.sourceRect(item, skipView)
    for _, v in ipairs(KnoxActions.allViews()) do
        if v ~= skipView and v:getIsVisible() and v.layout then
            for _, e in ipairs(v.layout.placed) do
                if e.item == item and not e.reserved then
                    -- (a bag with compartments puts the tile where its compartment is)
                    local tx, ty, tw, th = v:tileRect(e)
                    if tx then return v:getAbsoluteX() + tx - 1, v:getAbsoluteY() + ty - 1, tw + 1, th + 1 end
                end
            end
        end
    end
    local s = KnoxScreen and KnoxScreen.instance
    if not s then return nil end
    if s.equipment then
        for _, sl in ipairs(s.equipment.slots or {}) do
            if sl:getIsVisible() then
                for _, it in ipairs(sl:items()) do
                    -- (held in both hands: from the both hands' slot, not the faint hands)
                    if it == item and (sl.kind ~= "hand" or sl:liveItem() == item) then return absRect(sl) end
                end
            end
        end
    end
    local back = s.equipment and s.equipment.backSlot
    if back and back:getIsVisible() and back:item() == item then return absRect(back) end
    for _, q in ipairs(s.quickSlots or {}) do
        if q:item() == item then return absRect(q) end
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
