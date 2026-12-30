-- Ctrl+click selection of several tiles, across every grid on the screen.
-- Stored by item, so it survives grids being rebuilt.

KnoxSelect = KnoxSelect or {}
local S = KnoxSelect

S.items = {}   -- item -> true (every member of a selected stack)
-- (toggles counted: S.items changed in place - a grid's ready list of quiet tiles,
-- KnoxGridView renderGrid, is written anew; a new selection is a new S.items)
S.toggles = S.toggles or 0

function S.isSelected(entity)
    return entity ~= nil and S.items[entity.item] == true
end

function S.toggle(entity)
    local on = not S.isSelected(entity)
    for _, it in ipairs(entity.items) do
        if on then S.items[it] = true else S.items[it] = nil end
    end
    S.toggles = S.toggles + 1
end

function S.clear()
    S.items = {}
    S.band = nil
end

function S.newBand(x, y)
    if not (isKeyDown(Keyboard.KEY_LCONTROL) or isKeyDown(Keyboard.KEY_RCONTROL)) then
        S.clear()
    end
    local base = {}
    for it in pairs(S.items) do base[it] = true end
    return {x0 = x, y0 = y, mx = getMouseX(), my = getMouseY(), base = base, active = false}
end

function S.isEmpty()
    for _ in pairs(S.items) do return false end
    return true
end

--- The tiles an action on `entity` (in `view`) applies to, as {entity, view}:
--- the whole selection when the entity is part of it, else just the entity.
--- `views` = all grid views to look in.
function S.group(entity, view, views)
    if not S.isSelected(entity) then return {{entity = entity, view = view}} end
    -- The same bag may be open in two views. Keep the clicked copy, and
    -- never queue the same tile twice (audit, 2026-12-13).
    -- A rebuild can split a stack or change its first item. Use a single
    -- layout per container even when the stale copy has a different leader.
    local out, seen, visited = {}, {}, {}
    local clicked = view and view.layout and view.layout.container
    for _, candidate in ipairs(views) do
        local c = candidate.layout and candidate.layout.container
        local v = c and c == clicked and view or candidate
        if v.layout and not visited[c or v] then
            visited[c or v] = true
            for _, e in ipairs(v.layout.placed) do
                -- A selected stack can acquire an unknown member while a
                -- different tile is clicked. Recheck the whole stack for
                -- the game's context menu as well as a move (2026-12-30).
                if S.isSelected(e) and not seen[e.item] and KnoxDrag.canMove(e, v) then
                    out[#out + 1] = {entity = e, view = v}
                    seen[e.item] = true
                end
            end
        end
    end
    return out
end

return KnoxSelect
