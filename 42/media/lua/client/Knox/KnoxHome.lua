-- Things go back to their place (the author, 2026-11-07: "a very needed thing"; the
-- approved mockup .claude/mockups/home_place.html).
--
-- A place in Knox is kept for one container (modData knox). To put a thing into a hand,
-- on the body or the belt, to eat it, drink from it, read it, the game first moves it out
-- of its bag into the pockets (transferIfNeeded): there it got a new place, the old one was
-- written over, and once let go it stayed in the pockets. Now:
--   * the place in the bag it was taken from is kept (modData knoxH) - only when the game
--     moved it: what Knox moves (drag, Shift, Take all) writes where it goes (knoxP) and so
--     is the player's own wish; and a thing the player puts somewhere himself forgets it
--     (KnoxGrid.writePlace / writePending);
--   * while it is in a hand, or lies in the pockets busy, its place waits for it: nothing
--     else may take those cells, a grey silhouette in a dashed frame is on them
--     (KnoxGrid.build, KnoxGridView.drawHeld). Worn or on the belt it may stay for hours:
--     its place is not held then (a jacket's 2x3 hole in a bag for a day) - but it goes back
--     all the same when taken off;
--   * once it is free - out of the hands, taken off, nothing in the action queue - it goes
--     back to its cells (or the nearest free place of that bag; no room, the bag gone from
--     the character: it stays in the pockets) as a move of Knox's own.
-- A thing in the pockets put into a hand keeps its pockets' place the same way (only the
-- silhouette: it never left the pockets, the grid puts it back by itself).
--
-- Costs nothing at rest: the check runs on a tick handler that is there only for a moment
-- after a timed action of the character ends, a hand is changed or clothes are - and while
-- the queue is busy with a thing that is to go back. The switch "home" (Settings > Game).

require "Knox/KnoxTheme"
require "Knox/KnoxGrid"
require "Knox/KnoxDrag"
require "TimedActions/ISInventoryTransferAction"
require "TimedActions/ISEatFoodAction"
require "TimedActions/ISDropWorldItemAction"
require "ISUI/ISCraftingUI"
require "TimedActions/ISWashClothing"
require "Entity/TimedActions/ISHandcraftAction"

KnoxHome = KnoxHome or {}
local H = KnoxHome
local T = KnoxTheme

H.homes = H.homes or {}   -- item -> local player number: things with a place in a bag (knoxH)
H.notOn = {}   -- item -> the key of a bag found not on the character
H.CHECK_MS = 150          -- after an action, a hand or clothes: the game's own state settles first
H.BUSY_MS = 250           -- the queue still busy: looked at again so often
-- item -> true: put away out of both hands by a hotbar key (KnoxHotbarSwap) - it goes back
-- to its bag at once, no transfer time (the author 2026-11-14)
H.fast = H.fast or {}

local function on()
    return T.on("inventory") and T.switch("home")
end

--- A line in console.txt, DEV mode only (the author's bench 2026-11-10: eaten or drunk in part,
--- the thing still lands in a random cell of its bag - the offline test goes home; this shows
--- where the place is lost in the game).
function H.trace(item, what)
    if not (KnoxTestBench and KnoxTestBench.devOn and KnoxTestBench.devOn()) then return end
    local md = item and item:getModData() or {}
    local function pl(p) return type(p) == "table" and (tostring(p.k) .. " " .. tostring(p.x) .. "," .. tostring(p.y)) or "-" end
    print("[Knox] home: " .. tostring(item and item:getFullType()) .. " " .. what .. " | knox " .. pl(md.knox)
        .. " | knoxP " .. pl(md.knoxP) .. " | knoxH " .. pl(md.knoxH))
end

local function tell(item, key)
    if KnoxNet and KnoxNet.itemChanged then KnoxNet.itemChanged(item, key) end
end

--- Is `c` the pockets of a character played here?
local function pockets(c)
    for pn = 0, getNumActivePlayers() - 1 do
        local pl = getSpecificPlayer(pn)
        if pl and c == pl:getInventory() then return true end
    end
    return false
end

local function release(item)
    H.homes[item], H.fast[item], H.notOn[item] = nil, nil, nil
end

local function forget(item)
    if item:getModData().knoxH then H.trace(item, "forgotten") end
    release(item)
    local md = item:getModData()
    if md.knoxH then
        md.knoxH = nil
        tell(item, "knoxH")
    end
    -- (still in the pockets with the bag's place on it - in a hand, the screen closed: the
    -- next look would take it for a thing just taken out again. The pockets' grid gives it
    -- a place of its own.)
    local p = md.knox
    local c = item:getContainer()
    if p and (not KnoxGrid.validPlace(p) or p.k ~= "p") and c and pockets(c) then
        md.knox = nil
        tell(item, "knox")
    end
end

--- Not to go back: taken out of its bag for good (KnoxMain's "Place object").
H.forget = forget

--- The bag with this key ("i<id>") on the character, at any depth, or nil.
local function bagOn(player, key)
    local id = tonumber(string.sub(key, 2))
    if not id then return nil end
    local seen = {}
    local function look(c, depth)
        if not c or depth >= 32 or seen[c] then return nil end
        seen[c] = true
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if instanceof(it, "InventoryContainer") then
                if it:getID() == id then return it end
                local found = look(it:getInventory(), depth + 1)
                if found then return found end
            end
        end
        return nil
    end
    return look(player:getInventory(), 0)
end

-- A dropped, replaced or inherited bag keeps its ID. Do not reserve a
-- silhouette on somebody else's bag (MP audit, 2026-12-30). Only walk
-- the owner chain when a held item actually matches this grid.
local function carried(c, inv)
    for i = 1, 32 do
        local holder = c and c:getContainingItem()
        if not holder or not instanceof(holder, "InventoryContainer") or holder:getInventory() ~= c then return false end
        c = holder:getContainer()
        if not c or not c:getItems():contains(holder) then return false end
        if c == inv then return true end
    end
    return false
end

--- Worn or on the belt: may stay so for long - its place is not held (it still goes back).
local function wornOrHung(item, player)
    local slot = item:getAttachedSlot()
    if slot and slot > -1 then return true end
    local worn = player:getWornItems()
    return worn ~= nil and worn:contains(item)
end

--- A thing that is put on (clothes, a bag): its place is never held, not even on its way
--- from the bag to the body (the author's bench, 2026-11-07: "I didn't want clothes to use
--- the silhouettes"). It still goes back when taken off.
local function wearable(item)
    return KnoxEquip ~= nil and KnoxEquip.wearLoc ~= nil and KnoxEquip.wearLoc(item) ~= ""
end

local function inHand(item, player)
    return item == player:getPrimaryHandItem() or item == player:getSecondaryHandItem()
end

local function queueBusy(player)
    local queues = ISTimedActionQueue and ISTimedActionQueue.queues
    local q = queues and queues[player]
    return q ~= nil and q.queue ~= nil and #q.queue > 0
end

-- The tick ------------------------------------------------------------------------

local wakeAt, ticking = nil, false
local tick   -- (below: it removes itself)

--- Look at the things to go back within `ms`.
function H.poke(ms)
    if not on() then
        for it in pairs(H.fast) do H.fast[it] = nil end
        for it in pairs(H.notOn) do H.notOn[it] = nil end
        -- switched off: no place is kept, nothing goes back later by surprise
        for it in pairs(H.homes) do forget(it) end
        return
    end
    local at = getTimestampMs() + (ms or H.CHECK_MS)
    if not wakeAt or at < wakeAt then wakeAt = at end
    if not ticking then
        ticking = true
        Events.OnTick.Add(tick)
    end
end

-- Noting ----------------------------------------------------------------------------

--- The thing has just come into the character's pockets (KnoxGrid.build of the pockets,
--- or the look after an action): if the game took it out of a bag of the character, the
--- place it lay at there is kept to go back to.
function H.note(item, player, source)
    local md = item:getModData()
    -- A quick pick can use a bag whose grid has never been saved. The
    -- equip action knows the real cell, even after B42 replaced the item.
    local p = source and {k = source.key, x = source.x, y = source.y, r = source.r} or md.knox
    if not KnoxGrid.validPlace(p) then return end
    local old = md.knoxH
    if old and (not source or (type(old) == "table" and old.k == p.k and old.x == p.x
            and old.y == p.y and old.r == p.r)) then return end
    if md.knoxP or string.sub(p.k, 1, 1) ~= "i" then
        -- (only a thing from a bag kept back by a wanted place: the pockets' own are asked often)
        if not md.knoxH and md.knoxP and string.sub(p.k, 1, 1) == "i" then
            H.trace(item, "not noted, a wanted place")
        end
        return
    end
    if not on() or not player or item:getContainer() ~= player:getInventory() then return end
    -- (only a bag on the character: an apple eaten from a backpack on the ground stays;
    -- asked once a thing and bag - the pockets' grid asks four times a second of all it wears)
    if H.notOn[item] == p.k then return end
    if not bagOn(player, p.k) then
        H.notOn[item] = p.k
        return
    end
    md.knoxH = {k = p.k, x = p.x, y = p.y, r = p.r}
    tell(item, "knoxH")
    H.trace(item, "noted")
    H.homes[item] = player:getPlayerNum()
    H.poke()
end

-- A second native pickup may return the previous bag's copy while
-- our commands still wait. Keep only the actual source cell and ID.
function H.pickup(action)
    local it = action.item
    if not it or it:getContainer() ~= action.srcContainer or not it:hasModData() or not on() then return end
    local md = it:getModData()
    local p = md.knoxP or md.knox
    if KnoxGrid.validPlace(p) and p.k == KnoxGrid.containerKey(action.srcContainer, action.character) then
        action.knoxFrom = {id = it:getID(), ft = it:getFullType(), key = p.k, x = p.x, y = p.y, r = p.r}
    end
end

--- Every thing in the pockets: the homes after a load (modData knoxH is saved), what the
--- game has taken out with the Knox screen closed.
local function scan(player)
    local items = player:getInventory():getItems()
    local pn = player:getPlayerNum()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local md = it:getModData()
        local hp = md.knoxH
        if hp then
            -- A saved part can reach a different survivor on the gun.
            -- Restore a home only for a bag that came with it.
            if not KnoxGrid.validPlace(hp) or string.sub(hp.k, 1, 1) ~= "i"
                    or (H.homes[it] ~= pn and not bagOn(player, hp.k)) then forget(it)
            else H.homes[it] = pn end
        elseif md.knox and not md.knoxP then
            H.note(it, player)
        end
    end
end

local scanned = {}

-- Death drops the references, not the original items' saved homes.
function H.releasePlayer(player)
    local inv = player:getInventory()
    scanned[player:getPlayerNum()] = nil
    for _, entries in ipairs({H.homes, H.notOn, H.fast}) do
        for it in pairs(entries) do
            local c = it:getContainer()
            if not c or c == inv or not pockets(c) then entries[it] = nil end
        end
    end
end

-- Held places ----------------------------------------------------------------------

--- The places of grid `L` waiting for their things: {item, x, y, r, w, h}, or nil.
--- (KnoxGrid.build; the grid's things already placed)
function H.heldIn(L, player)
    if not on() then return nil end
    local out = nil
    local inv = player:getInventory()
    if L.key == "p" then
        -- a thing of the pockets in a hand: its place there
        if L.container ~= inv or not L.away then return nil end
        for _, it in ipairs(L.away) do
            local md = it:getModData()
            local p = md.knox
            -- (not one going back to a bag: its place waits there, not here)
            if KnoxGrid.validPlace(p) and p.k == "p" and not md.knoxH and inHand(it, player) and not wearable(it) then
                local w, h = KnoxFootprint.get(it)
                out = out or {}
                table.insert(out, {item = it, x = p.x, y = p.y, r = p.r == 1 and 1 or 0, w = w, h = h})
            end
        end
        return out
    end
    if string.sub(L.key, 1, 1) ~= "i" then return nil end
    local pn = player:getPlayerNum()
    if not scanned[pn] then
        scanned[pn] = true
        scan(player)
    end
    for it, who in pairs(H.homes) do
        local hp = it:getModData().knoxH
        if who == pn and KnoxGrid.validPlace(hp) and hp.k == L.key and it:getContainer() == inv
                and not wornOrHung(it, player) and not wearable(it) and inv:getItems():contains(it) then
            if not out and not carried(L.container, inv) then return nil end
            local w, h = KnoxFootprint.get(it)
            out = out or {}
            table.insert(out, {item = it, x = hp.x, y = hp.y, r = hp.r == 1 and 1 or 0, w = w, h = h})
        end
    end
    return out
end

-- Going back -------------------------------------------------------------------------

local function markViews()
    if KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:markAllDirty() end
    if KnoxActions then
        for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
    end
end

--- Where the thing lies in the pockets' grid on the screen, as a move's source (its
--- faded copy), or nil.
local function sourceIn(item, inv)
    if not KnoxActions then return nil end
    for _, v in ipairs(KnoxActions.allViews()) do
        if v.container == inv and v.layout then
            for _, e in ipairs(v.layout.placed) do
                if e.item == item and #e.items == 1 and not e.reserved then return KnoxDrag.sourceOf(e, v) end
            end
        end
    end
    return nil
end

--- Things with one home going together (a stack's leftovers): one move.
local function goBack(player, items, hp)
    local bag = bagOn(player, hp.k)
    local first = items[1]
    if not bag then
        for _, it in ipairs(items) do forget(it) end
        return
    end
    local c = bag:getInventory()
    if not KnoxDrag.allowedIn(first, c, player) then
        for _, it in ipairs(items) do forget(it) end
        return
    end
    local L = KnoxGrid.build(c, player, true)
    -- (its own silhouette is not in its way)
    local going = {}
    for _, it in ipairs(items) do going[it] = true end
    for i = #L.placed, 1, -1 do
        local e = L.placed[i]
        if e.held and going[e.item] then L:vacate(e) end
    end
    local w, h = KnoxFootprint.get(first)
    local e = {item = first, items = items, w = w, h = h}
    local r = hp.r == 1 and 1 or 0
    local dw, dh = KnoxGrid.dims(e, r)
    local x, y
    -- (no limit: its place may be under the grid's rows now - the grid grows back to it)
    if (L.free or hp.y + dh <= (L.baseRows or L.rows)) and L:fits(hp.x, hp.y, dw, dh) then
        x, y = hp.x, hp.y
        KnoxDrag.ownTile(e)
    else
        -- its cells taken. By a stack of its own kind (a stack's leftovers): onto it. By
        -- something else (put on its silhouette): as near to them as there is room - the
        -- author's bench 2026-11-08; no room at all: onto a stack of its kind anywhere
        local onIt = L:cellAt(hp.x, hp.y)
        local original = onIt and not onIt.held and {onIt}
        if original and KnoxGrid.canMerge(e, onIt) and not KnoxActions.isLocked(onIt) then
            -- The original stack wins over an earlier one of the same kind.
            x, y, r = KnoxDrag.settle(L, e, nil, original)
        else
            x, y, r = L:nearest(e, hp.x, hp.y, r)
            if x then KnoxDrag.ownTile(e) else x, y, r = KnoxDrag.settle(L, e) end
        end
    end
    if not x then
        for _, it in ipairs(items) do forget(it) end
        return
    end
    local source = #items == 1 and sourceIn(first, player:getInventory()) or nil
    if H.fast[first] then e.fast = true end
    -- When the screen stayed closed the item still carries its old
    -- bag cell. Leaving it there would retry a canceled return at the
    -- next look in the pockets (audit, 2026-12-30).
    for _, it in ipairs(items) do forget(it) end
    KnoxDrag.moveTo(player, e, source, L, x, y, r)
    markViews()
end

--- Look at the things to go back. Returns true when one waits for the queue.
local function check(player)
    local inv = player:getInventory()
    if queueBusy(player) then
        for it in pairs(H.homes) do
            if it:getContainer() == inv then return true end
        end
        return false
    end
    -- A closed inventory never redraws to release a canceled reservation.
    KnoxGrid.pendingList()
    scan(player)
    -- Take an item and then its old world bag without opening the grid.
    -- Save the real pocket cell once the queue settles. Otherwise after
    -- loading, the bag now looks like the item's original personal bag.
    local settled
    for it, key in pairs(H.notOn) do
        local c = it:getContainer()
        if c == inv then
            local md = it:getModData()
            if type(md.knox) == "table" and md.knox.k == key and not md.knoxH and not md.knoxP
                    and not (KnoxNet and KnoxNet.gridLoading) and not KnoxGrid.pendingOf(it) then
                if it:isHidden() or KnoxGrid.isEquippedNow(it, player) then forget(it)
                elseif not settled then
                    settled = true
                    KnoxGrid.build(inv, player)
                end
            end
            if type(md.knox) ~= "table" or md.knox.k ~= key then H.notOn[it] = nil end
        elseif not c or not pockets(c) then
            H.notOn[it] = nil
        end
    end
    for it in pairs(H.fast) do
        if not H.homes[it] then
            local c = it:getContainer()
            if not c or c == inv or not pockets(c) then H.fast[it] = nil end
        end
    end
    local groups, order = nil, nil
    for it in pairs(H.homes) do
        local hp = it:getModData().knoxH
        local c = it:getContainer()
        local bag = c and c ~= inv and c:getContainingItem() or nil
        if c and c ~= inv and pockets(c) then
            -- Another local player's own scan handles their pockets.
        elseif not KnoxGrid.validPlace(hp) then
            forget(it)
        elseif bag and "i" .. tostring(bag:getID()) == hp.k then
            -- put back into its bag by the game itself (after eating or drinking part of it):
            -- the bag's grid puts it home, or as near as it can (KnoxGrid.build - readPlace)
            H.homes[it] = nil
            if carried(c, inv) then
                H.trace(it, "back by the game")
                KnoxGrid.build(c, player)
                markViews()
            end
        elseif not c and instanceof(it, "WeaponPart") and not it:getWorldItem() then
            -- A fitted part keeps its own data on the gun, not a held cell.
            release(it)
        elseif c ~= inv then
            -- put elsewhere, used up, dropped: nothing to go back
            forget(it)
        elseif not wornOrHung(it, player) and not inHand(it, player) and not KnoxGrid.pendingOf(it) then
            groups = groups or {}
            order = order or {}
            -- Members of one former stack can differ after use, e.g.
            -- newly wet or damaged clothing, and the limit can change.
            local g, key
            if KnoxGrid.isStackable(it) then
                key = hp.k .. "|" .. tostring(hp.x) .. "|" .. tostring(hp.y)
                    .. (H.fast[it] and "|f|" or "|s|") .. KnoxGrid.stackKey(it)
                g = groups[key]
                if g and #g.items >= KnoxGrid.stackLimit(it) then g = nil end
            end
            if not g then
                g = {hp = hp, items = {}}
                if key then groups[key] = g end
                table.insert(order, g)
            end
            table.insert(g.items, it)
        end
    end
    if order then
        for _, g in ipairs(order) do
            goBack(player, g.items, g.hp)
        end
    end
    return false
end

tick = function()
    if getTimestampMs() < wakeAt then return end
    local again = false
    if on() then
        for pn = 0, getNumActivePlayers() - 1 do
            local player = getSpecificPlayer(pn)
            if player and not player:isDead() and check(player) then again = true end
        end
    else
        -- switched off: no place is kept, nothing goes back later by surprise
        for it in pairs(H.homes) do forget(it) end
    end
    if again then
        wakeAt = getTimestampMs() + H.BUSY_MS
    else
        wakeAt = nil
        ticking = false
        Events.OnTick.Remove(tick)
    end
end

-- When to look ------------------------------------------------------------------------

local function mine(character)
    return character ~= nil and instanceof(character, "IsoPlayer") and character:isLocalPlayer()
end

-- Author, 2026-12-29: after fetching matches B42 checks the queued
-- smoke as a meal and clears the queue if full. Keep the usual start
-- and lighter consumption, only exempt smokables from that fullness check.
if ISEatFoodAction and ISEatFoodAction.isValidStart then
    local validStart = ISEatFoodAction.isValidStart
    function ISEatFoodAction:isValidStart()
        local ok = validStart(self)
        if ok or not self.item or not KnoxFootprint.isSmoke(self.item)
                or not mine(self.character) or not T.on("inventory") then return ok end
        return self.character:getMoodles():getMoodleLevel(MoodleType.FOOD_EATEN) >= 3
    end
end

-- Author, 2026-12-26: a floor transfer loses the surface and offset. Wait
-- until Eat.complete has run (after perform in solo), then use Place Item.
-- An empty optional step must finish normally so later transfers survive.
local WorldMeal = ISBaseTimedAction:derive("KnoxWorldMealReturn")

function WorldMeal:isValid() return true end

local function mealResult(step, inv)
    local food = inv:getItemById(step.foodId)
    if food then return food end
    if not step.emptyType or not step.before then return nil end
    local items, found = inv:getItems(), nil
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it:getFullType() == step.emptyType and not step.before[it:getID()] then
            if found then return nil end
            found = it
        end
    end
    return found
end

function WorldMeal:perform()
    local player = self.character
    local sq = getCell():getGridSquare(self.x, self.y, self.z)
    local here = player:getCurrentSquare()
    if on() and sq and here and not player:getVehicle() and not player:isDead()
            and (sq == here or (sq:isAdjacentTo(here) and not sq:isBlockedTo(here))) then
        local inv = player:getInventory()
        local item = mealResult(self, inv)
        -- Author's error, 2026-12-26: only Moveable has CanBeDroppedOnFloor.
        if item and item:getContainer() == inv
                and (not instanceof(item, "Moveable") or item:CanBeDroppedOnFloor())
                and not KnoxGrid.isEquippedNow(item, player) and not KnoxGrid.pendingOf(item) then
            local place = ISDropWorldItemAction:new(player, item, sq, self.ox, self.oy, self.oz, self.rz, false)
            -- B42 treats this very square as adjacent too. Keep checking
            -- access if the player moves during the placement.
            place.isPlaceItem = true
            if place:isValid() then
                if not isClient() and self.extended then
                    local complete = place.complete
                    local rx, ry = self.rx, self.ry
                    function place:complete()
                        local ok = complete(self)
                        local wi = ok and self.item:getWorldItem()
                        if wi then
                            self.item:setWorldXRotation(rx)
                            self.item:setWorldYRotation(ry)
                            wi:setExtendedPlacement(true)
                        end
                        return ok
                    end
                end
                self:addAfter(place)
            end
        end
    end
    ISBaseTimedAction.perform(self)
end

local function queueWorldMeal(player, item, wi, eat)
    local sq = wi:getSquare()
    local step = ISBaseTimedAction.new(WorldMeal, player)
    step.maxTime = 1
    step.stopOnWalk, step.stopOnRun, step.stopOnAim = false, false, false
    step.foodId = item:getID()
    step.x, step.y, step.z = sq:getX(), sq:getY(), sq:getZ()
    step.ox, step.oy, step.oz = wi:getOffX(), wi:getOffY(), wi:getOffZ()
    step.extended = wi:isExtendedPlacement()
    step.rx, step.ry, step.rz = item:getWorldXRotation(), item:getWorldYRotation(), item:getWorldZRotation()
    local empty = item:getReplaceOnUse()
    if empty and empty ~= "" then
        step.emptyType = moduleDotType(item:getModule(), empty)
        -- Snapshot at the meal, not at menu click: earlier meals may leave
        -- other identical pots in the inventory.
        local start = eat.start
        function eat:start()
            local items = player:getInventory():getItems()
            step.before = {}
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if it:getFullType() == step.emptyType then step.before[it:getID()] = true end
            end
            return start(self)
        end
    end
    return ISTimedActionQueue.add(step)
end

local originalReturn = ISCraftingUI.ReturnItemToOriginalContainer
function ISCraftingUI.ReturnItemToOriginalContainer(player, item)
    local wi = item and item.getWorldItem and item:getWorldItem()
    if wi and instanceof(wi, "IsoWorldInventoryObject") and wi:getSquare()
            and mine(player) and on() and instanceof(item, "Food") then
        local q = ISTimedActionQueue.queues[player]
        for i = q and #q.queue or 0, 1, -1 do
            local a = q.queue[i]
            if a.Type == "ISEatFoodAction" and a.item == item then
                if queueWorldMeal(player, item, wi, a) then return end
                break
            end
        end
    end
    return originalReturn(player, item)
end

-- The author, 2026-12-26: B42 can start putting food back before Eat
-- consumes it. On the next validity check the game marks it dontAdd,
-- but update would forceStop and clear every transfer behind it. Finish
-- just this optional return as an empty step, as start does for dontAdd.
if ISInventoryTransferAction then
    local valid = ISInventoryTransferAction.isValid
    function ISInventoryTransferAction:isValid()
        local ok = valid(self)
        if not self.allowMissingItems or (ok and not self.dontAdd) then return ok end
        if not self.item or not self.action or isClient()
                or not mine(self.character) or not T.on("inventory") then return ok end
        if self.srcContainer ~= self.character:getInventory() or not self.destContainer then return ok end
        -- A consumed crafting ingredient fails even before vanilla sets dontAdd.
        if (ok and self.dontAdd) or (not ok and self.item:getIsCraftingConsumed()
                and not self.srcContainer:contains(self.item)) then
            self.dontAdd = true
            self.action:setTime(0)
            return true
        end
        return ok
    end
end

-- The author, 2026-12-25: a successful wash joins an existing stack.
-- Washing can clean the original item or replace it with a new one.
function H.noteWash(action)
    if not T.on("inventory") or not mine(action.character) then return end
    if instanceof(action.item, "Clothing") or instanceof(action.item, "InventoryContainer") then return end
    local ft = action.item:getItemAfterCleaning()
    if not ft then return end
    local before = {}
    local items = action.character:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it:getFullType() == ft then before[it:getID()] = true end
    end
    action.knoxWashType, action.knoxWashBefore = ft, before
end

function H.washResult(action)
    if action.knoxWashHandled or not T.on("inventory") or not mine(action.character) then return nil end
    -- In solo the old DEV perform hook can still ask before complete cleans the item.
    local queue = ISTimedActionQueue.queues[action.character]
    if not isClient() and queue and queue.queue[1] == action then return nil end
    local inv, original = action.character:getInventory(), action.item
    local ft, before = action.knoxWashType, action.knoxWashBefore
    if inv:contains(original) then
        if not before then return original end
        return nil
    end
    -- Network updates can replace the wrapper but keep the dirty item's
    -- ID. Never attribute a different clean arrival to that input.
    if not before or inv:getItemById(original:getID()) then return nil end
    local result
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it:getFullType() == ft and not before[it:getID()] then
            if result then return nil end   -- cannot distinguish the wash result from another arrival
            result = it
        end
    end
    return result
end

function H.stackWashed(player, item)
    if not item or not KnoxGrid.isStackable(item) or KnoxGrid.isEquippedNow(item, player)
            or KnoxGrid.pendingOf(item) then return end
    local inv = player:getInventory()
    if item:getContainer() ~= inv then return end
    local w, h = KnoxFootprint.get(item)
    local e = {item = item, items = {item}, w = w, h = h}
    if KnoxActions.isLocked(e) then return end

    local function join(container, layout)
        local onto = KnoxDrag.joinTarget(layout, e)
        if not onto then return false end
        KnoxGrid.setStackId(e.items, onto.item:getModData().knoxS, container ~= inv and e or nil)
        if container == inv then
            KnoxGrid.writePlace(e, layout.key, onto.x, onto.y, onto.r)
        else
            KnoxDrag.moveTo(player, e, sourceIn(item, inv), layout, onto.x, onto.y, onto.r)
        end
        markViews()
        return true
    end

    local pockets = KnoxGrid.build(inv, player, true)
    for _, tile in ipairs(pockets.placed) do
        if #tile.items > 1 then
            for _, member in ipairs(tile.items) do
                if member == item then return end   -- already in a compatible stack
            end
        end
    end
    if join(inv, pockets) then return end

    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local bag = items:get(i)
        if instanceof(bag, "InventoryContainer") and KnoxGrid.isEquippedNow(bag, player) then
            local container = bag:getInventory()
            if container and KnoxDrag.allowedIn(item, container, player)
                    and join(container, KnoxGrid.build(container, player, true)) then return end
        end
    end
end

if ISWashClothing and not ISWashClothing.knoxStackHooked then
    ISWashClothing.knoxStackHooked = true
    local start, perform = ISWashClothing.start, ISWashClothing.perform
    ISWashClothing.start = function(self, ...)
        if isClient() then H.noteWash(self) end
        return start(self, ...)
    end
    ISWashClothing.perform = function(self, ...)
        if not isClient() then return perform(self, ...) end
        local item = H.washResult(self)
        local result = perform(self, ...)
        H.stackWashed(self.character, item)
        return result
    end
end

if ISWashClothing and not ISWashClothing.knoxStackCompleteHooked then
    ISWashClothing.knoxStackCompleteHooked = true
    local complete = ISWashClothing.complete
    ISWashClothing.complete = function(self, ...)
        -- In solo play the successful completion adds the replacement
        -- synchronously. Take the snapshot here, next to the actual change.
        H.noteWash(self)
        local result = complete(self, ...)
        if result then
            local clean = H.washResult(self)
            if clean then
                self.knoxWashHandled = true
                H.stackWashed(self.character, clean)
            end
        end
        return result
    end
end

-- In B42.23 multiplayer performRecipe runs on the server. Match one clean
-- output in our pockets on success, without guessing on delay or a batch
-- that changed two inputs (audit, 2026-12-30).
if ISHandcraftAction and not ISHandcraftAction.knoxWashClientHooked then
    ISHandcraftAction.knoxWashClientHooked = true
    local start, perform = ISHandcraftAction.start, ISHandcraftAction.perform
    ISHandcraftAction.start = function(self, ...)
        local r = start(self, ...)
        if isClient() and self.craftStarted and T.on("inventory") and mine(self.character)
                and self.craftRecipe and self.craftRecipe:getName() == "CleanBandage" and self.items then
            local dirty
            for i = 0, self.items:size() - 1 do
                local it = self.items:get(i)
                if it and it:getItemAfterCleaning() then
                    if dirty then return r end
                    dirty = it
                end
            end
            if dirty and KnoxGrid.onCharacter(dirty:getContainer(), self.character) then
                self.knoxClean = {character = self.character, item = dirty}
                H.noteWash(self.knoxClean)
            end
        end
        return r
    end
    ISHandcraftAction.perform = function(self, ...)
        if not self.knoxClean then return perform(self, ...) end
        local clean = H.washResult(self.knoxClean)
        self.knoxClean = nil
        local r = perform(self, ...)
        H.stackWashed(self.character, clean)
        return r
    end
end

if ISHandcraftAction and not ISHandcraftAction.knoxStackCleaningHooked then
    ISHandcraftAction.knoxStackCleaningHooked = true
    local performRecipe = ISHandcraftAction.performRecipe
    ISHandcraftAction.performRecipe = function(self, ...)
        -- Cleaning with carried water is a recipe, not ISWashClothing.
        -- Snapshot the inventory so an earlier output from the same craft
        -- cannot be mistaken for this result during a batch.
        local player = self.character
        if not (T.on("inventory") and mine(player) and self.craftRecipe
                and self.craftRecipe:getName() == "CleanBandage" and self.logic) then
            return performRecipe(self, ...)
        end
        local items = player:getInventory():getItems()
        local before = {}
        for i = 0, items:size() - 1 do before[items:get(i):getID()] = true end
        local result = performRecipe(self, ...)
        local outputs = ArrayList.new()
        self.logic:getCreatedOutputItems(outputs)
        for i = 0, outputs:size() - 1 do
            local clean = outputs:get(i)
            if not before[clean:getID()] then H.stackWashed(player, clean) end
        end
        return result
    end
end

-- B42 keeps just the last item when several native pickups merge.
-- All arrivals from this same outside bag precede the next action.
local function pickedOutside(inv, bag)
    local key = "i" .. tostring(bag:getID())
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local md = it:hasModData() and it:getModData()
        if md and type(md.knox) == "table" and md.knox.k == key and not md.knoxP and not md.knoxH then
            H.notOn[it] = key
        end
    end
end

-- every timed action of the character that ends (done or stopped): taking into a hand,
-- out of it, off the belt, off the body, eating, drinking, reading, moving
if ISBaseTimedAction and not ISBaseTimedAction.knoxHomeHooked then
    ISBaseTimedAction.knoxHomeHooked = true
    local perform, stop = ISBaseTimedAction.perform, ISBaseTimedAction.stop
    ISBaseTimedAction.perform = function(self, ...)
        local r = perform(self, ...)
        if mine(self.character) then
            -- A temporary arrival can immediately join a stack in the
            -- pockets that already has a place. Capture the old bag now.
            if self.Type == "ISInventoryTransferAction" and self.item and self.srcContainer
                    and self.srcContainer:getContainingItem() and self.destContainer == self.character:getInventory()
                    and on() then
                local from = self.knoxFrom
                if from and from.id == self.item:getID() and from.ft == self.item:getFullType()
                        and self.item:getContainer() == self.destContainer then
                    local md = self.item:getModData()
                    if type(md.knoxP) == "table" and md.knoxP.k == from.key then
                        md.knoxP = nil
                        tell(self.item, "knoxP")
                    end
                    H.note(self.item, self.character, from)
                elseif not carried(self.srcContainer, self.destContainer) then
                    pickedOutside(self.destContainer, self.srcContainer:getContainingItem())
                elseif self.item:hasModData() then
                    H.note(self.item, self.character)
                end
            elseif self.Type == "KnoxNestedTransfer" and self.request
                    and self.destContainer == self.character:getInventory() and on() then
                -- This route to pockets always starts outside the player.
                -- The very next action could pick up that same bag.
                for _, id in ipairs(self.request.ids) do
                    local it = self.destContainer:getItemWithID(id)
                    local md = it and it:hasModData() and it:getModData()
                    if md and not md.knoxP and not md.knoxH and KnoxGrid.validPlace(md.knox)
                            and string.sub(md.knox.k, 1, 1) == "i" then H.notOn[it] = md.knox.k end
                end
            end
            H.poke()
        end
        return r
    end
    ISBaseTimedAction.stop = function(self, ...)
        local r = stop(self, ...)
        if mine(self.character) then H.poke() end
        return r
    end
end

-- a hand changed or clothes put on / off without a timed action (a key, another mod)
local function onEquip(character)
    if mine(character) then H.poke() end
end
Events.OnEquipPrimary.Add(onEquip)
Events.OnEquipSecondary.Add(onEquip)
Events.OnClothingUpdated.Add(onEquip)
T.offInGame(Events.OnEquipPrimary, onEquip, "inventory")
T.offInGame(Events.OnEquipSecondary, onEquip, "inventory")
T.offInGame(Events.OnClothingUpdated, onEquip, "inventory")

-- (a new game or a load: the pockets are looked at anew)
Events.OnGameStart.Add(function()
    H.homes = {}
    H.notOn, H.fast = {}, {}
    scanned = {}
    H.poke(1000)
end)

KnoxGrid.noteHome = H.note
KnoxGrid.heldIn = H.heldIn
