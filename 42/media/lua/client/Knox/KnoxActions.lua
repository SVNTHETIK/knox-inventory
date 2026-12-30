-- Actions on tiles that aren't plain drags: quick transfer (Shift+click),
-- take all, sort, split a stack, Alt+click on a single item.

require "TimedActions/ISWearClothing"
require "TimedActions/ISClothingExtraAction"
require "Knox/KnoxGrid"
require "Knox/KnoxDrag"
require "Knox/KnoxSelect"
require "Knox/KnoxOrder"

KnoxActions = KnoxActions or {}
local A = KnoxActions

local function screen()
    return KnoxScreen and KnoxScreen.instance
end

local function say(player, key)
    if HaloTextHelper and HaloTextHelper.addBadText then
        HaloTextHelper.addBadText(player, getText(key))
    end
end

-- Active container: the pockets or one worn bag, chosen by a click on its
-- header in the inventory column (like picking a bag in the game's own
-- inventory). Quick moves and "Take all" fill it first; the game's own
-- "Grab" options use it too. Kept in the save (the author, 2026-10-29: after a
-- load it was the pockets again): its container key, as the sections' order -
-- in the character's modData, in a game with others by the server (KnoxNet).
local AGAIN_MS = 1000   -- a bag remembered and not worn (yet): looked for again after this

local function savedKey(player)
    if KnoxNet and KnoxNet.mp() then return KnoxNet.activeKey() end
    return player:getModData().knoxActive
end

--- The active container of this character (the one remembered, once it is worn), or nil.
local function activeOf(player)
    if not player then return A.active end
    local now = getTimestampMs()
    if A.activeFor ~= player or (A.active == nil and A.activeRetry and now >= A.activeRetry) then
        -- (in a game with others the server's answer comes after the start: asked again then)
        if KnoxNet and KnoxNet.mp() and not KnoxNet.ready then return nil end
        A.activeFor, A.active, A.activeRetry = player, nil, nil
        local key = savedKey(player)
        if key then
            for _, c in ipairs(KnoxInventoryPanel.collectContainers({player = function() return player end})) do
                if c.key == key and not c.pockets then A.active = c.container break end
            end
            if not A.active then A.activeRetry = now + AGAIN_MS end
        end
    end
    return A.active
end

--- The active container if it is still on the character, else the pockets.
function A.activeContainer(player)
    local s = screen()
    local active = activeOf(player)
    if active and s and s.inventory then
        for _, sec in ipairs(s.inventory.sections) do
            if sec.view.container == active then return active end
        end
    end
    return player:getInventory()
end

--- The bag chosen, the screen open or not (a magazine goes back to it from the world);
--- nil: none chosen, or no longer on the character.
function A.activeBag(player)
    local active = activeOf(player)
    -- (a news post's pretend character, a Lua table: none - the game's question takes a real one)
    if active and type(player) ~= "table" and active:isInCharacterInventory(player) then return active end
    return nil
end

function A.setActive(container, playerNum)
    A.active = container
    local player = getSpecificPlayer(playerNum)
    if player then
        A.activeFor, A.activeRetry = player, nil
        local key = (container and container ~= player:getInventory()) and KnoxGrid.containerKey(container, player) or nil
        if KnoxNet and KnoxNet.mp() then KnoxNet.setActiveKey(key) else player:getModData().knoxActive = key end
    end
    -- the game's inventory window follows, silently
    local page = getPlayerInventory(playerNum)
    if page and container then
        page.inventory = container
        if page.inventoryPane then page.inventoryPane.inventory = container end
    end
end

-- The author, 2026-12-25: auto-select the first worn bag when all the player
-- had was pockets. Remember the transition even with the Knox screen closed.
local hadBags = {}   -- local player number: Kahlua keeps even weak keys

local function equipmentChanged(player, initialise)
    if not player or not instanceof(player, "IsoPlayer") or not player:isLocalPlayer() then return end
    local inv = player:getInventory()
    if not inv then return end
    local pn = player:getPlayerNum()
    local items = inv:getItems()
    local bag, container
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if instanceof(item, "InventoryContainer") and KnoxGrid.isEquippedNow(item, player) then
            local contents = item:getInventory()
            if contents then
                if bag then
                    hadBags[pn] = true
                    return
                end
                bag, container = item, contents
            end
        end
    end
    local first = hadBags[pn] == false and bag ~= nil
    hadBags[pn] = bag ~= nil
    if not initialise and first and KnoxTheme.on("inventory") and player:getWornItems():contains(bag) then
        A.setActive(container, player:getPlayerNum())
        local s = screen()
        if s and s.inventory and s:player() == player then s.inventory.lastCheckMs = 0 end
    end
end

-- B42 raises OnClothingUpdated in perform, before complete sets the worn bag.
-- Read the settled slots once, including when the inventory UI is closed.
local changedPlayers = {}
local function readChangedEquipment()
    Events.OnTick.Remove(readChangedEquipment)
    for _, player in ipairs(changedPlayers) do equipmentChanged(player, false) end
    table.wipe(changedPlayers)
end

local function onEquipmentChanged(player)
    if not player or not instanceof(player, "IsoPlayer") or not player:isLocalPlayer() then return end
    for _, changed in ipairs(changedPlayers) do
        if changed == player then return end
    end
    if #changedPlayers == 0 then Events.OnTick.Add(readChangedEquipment) end
    table.insert(changedPlayers, player)
end

local function onCreatePlayer(_, player)
    equipmentChanged(player, true)
end

function A.knoxHotReload()
    for pn = 0, getNumActivePlayers() - 1 do equipmentChanged(getSpecificPlayer(pn), true) end
end

Events.OnCreatePlayer.Add(onCreatePlayer)
Events.OnGameStart.Add(A.knoxHotReload)
Events.OnClothingUpdated.Add(onEquipmentChanged)
Events.OnEquipPrimary.Add(onEquipmentChanged)
Events.OnEquipSecondary.Add(onEquipmentChanged)
KnoxTheme.offInGame(Events.OnCreatePlayer, onCreatePlayer, "inventory")
KnoxTheme.offInGame(Events.OnClothingUpdated, onEquipmentChanged, "inventory")
KnoxTheme.offInGame(Events.OnEquipPrimary, onEquipmentChanged, "inventory")
KnoxTheme.offInGame(Events.OnEquipSecondary, onEquipmentChanged, "inventory")

--- Grid views of the character (pockets, bags), the active container first.
function A.playerViews()
    local s = screen()
    local out = {}
    if s and s.inventory then
        local active = A.activeContainer(s:player())
        for _, sec in ipairs(s.inventory.sections) do
            -- a collapsed grid is hidden and doesn't refresh itself
            local v = sec.view
            if not v:getIsVisible() and getTimestampMs() - (v.builtMs or 0) > 250 then
                v:rebuild()
                v.builtMs = getTimestampMs()
            end
            if sec.view.container == active then table.insert(out, 1, sec.view) else table.insert(out, sec.view) end
        end
    end
    return out
end

function A.lootViews()
    local s = screen()
    if s and s.loot and s.loot.view then return {s.loot.view} end
    return {}
end

--- Grids of the open container windows (bags opened from a grid).
function A.windowViews()
    local out = {}
    for _, w in ipairs(KnoxContainerWindow and KnoxContainerWindow.list or {}) do
        if w.view then table.insert(out, w.view) end
    end
    return out
end

function A.allViews()
    -- A live news post can sit over an open inventory. Keep selections
    -- and drags inside the post, with a list the caller may modify.
    if A.newsViews then
        local out = {}
        for i, v in ipairs(A.newsViews) do out[i] = v end
        return out
    end
    local out = A.playerViews()
    for _, v in ipairs(A.lootViews()) do table.insert(out, v) end
    for _, v in ipairs(A.windowViews()) do table.insert(out, v) end
    return out
end

--- On the character's side (pockets, worn bags, anything nested in them)?
local function isPlayerView(view)
    local player = view:player()
    return KnoxGrid.onCharacter(view.container, player)
end

--- Can the character reach this container right now: on them, in one of the
--- surroundings containers, or nested (at any depth) in one of those?
function A.isReachable(container, player)
    local s = screen()
    local inv = player:getInventory()
    local roots = s and s.loot and s.loot.containers
    if KnoxNewsLive and player == KnoxNewsLive.player then roots = A.newsViews end
    local c = container
    for _ = 1, 32 do
        if not c then return false end
        if c == inv then return true end
        if roots then
            for i = 1, #roots do
                local entry = roots[i]
                if entry.container == c then return not entry.locked end
            end
        end
        local holder = c:getContainingItem()
        if not holder then return false end
        c = holder:getContainer()
    end
    return false
end

--- A view of `views` that may take `e` (not its own container).
local function takes(v, e, player)
    return e.item:getContainer() ~= v.layout.container and KnoxDrag.allowedIn(e.item, v.layout.container, player)
end

-- During a single batch new tiles are reservations, never stack targets.
-- Index only the original tiles in their original order. Capacity, state,
-- search and locks are still checked for each move (audit, 2026-12-13).
local NO_STACKS = {}
local function targetsFor(batch, L, e)
    if not batch then return L.placed end
    local stacks = batch[L]
    if not stacks then
        stacks = {}
        batch[L] = stacks
        for _, t in ipairs(L.placed) do
            if not t.ghost and not t.reserved and not t.overflow then
                local ft = t.item:getFullType()
                local a = stacks[ft]
                if not a then a = {} stacks[ft] = a end
                a[#a + 1] = t
            end
        end
    end
    return stacks[e.item:getFullType()] or NO_STACKS
end

--- Some of tile `e` into stacks of its kind that have room for some but not
--- all of it, in any of `views`: those moves are made here. Returns what is
--- left of `e` (a tile of its own, or `e` itself when nothing went).
--- Asked for by the author (2026-10-15): a quick move tops up the stack the
--- character has - in the pockets or any bag - before it takes a new place.
local function topUp(views, e, player, source, batch)
    if #e.items <= 1 or not KnoxGrid.isStackable(e.item) then return e end
    for _, v in ipairs(views) do
        if takes(v, e, player) then
            local L = v.layout
            for _, t in ipairs(targetsFor(batch, L, e)) do
                local room = 0
                if not t.overflow and not KnoxGrid.pending[t.item] and not A.isLocked(t) and not (KnoxSearch and KnoxSearch.unseen(t.item, t)) then
                    room = KnoxGrid.mergeRoom(e, t)
                end
                local part, rest
                if room > 0 and room < #e.items then
                    part, rest = {}, {}
                    for i, it in ipairs(e.items) do
                        if i <= room then table.insert(part, it) else table.insert(rest, it) end
                    end
                    -- (no limit: and weight for them left in it, the batch's sent counted - KnoxDrag.weightRoom)
                    if not KnoxDrag.weightRoom(L, {items = part}, player) then room = 0 end
                end
                if room > 0 and room < #e.items then
                    local tile = {item = part[1], items = part, w = e.w, h = e.h, fromBody = e.fromBody}
                    KnoxGrid.setStackId(part, t.item:getModData().knoxS, tile)
                    t.joinN = (t.joinN or 0) + #part
                    KnoxDrag.moveTo(player, tile, source, L, t.x, t.y, t.r)
                    e = {item = rest[1], items = rest, w = e.w, h = e.h, r = e.r, fromBody = e.fromBody, slotId = e.slotId}
                end
            end
        end
    end
    return e
end

--- Find a place for a tile and hold it there so the next tile of the same
--- batch goes elsewhere: a stack of its kind with room for all of it, in any
--- of `views` first; else the first of `views` that has a free place for it.
local function placeIn(views, e, player, batch)
    local stackable = KnoxGrid.isStackable(e.item)
    for _, v in ipairs(views) do
        if stackable and takes(v, e, player) then
            local t = KnoxDrag.weightRoom(v.layout, e, player)
                and KnoxDrag.joinTarget(v.layout, e, targetsFor(batch, v.layout, e))
            if t then
                KnoxGrid.setStackId(e.items, t.item:getModData().knoxS, e)
                t.joinN = (t.joinN or 0) + #e.items
                return v, t.x, t.y, t.r
            end
        end
    end
    for _, v in ipairs(views) do
        local L = v.layout
        if e.item:getContainer() ~= L.container and KnoxDrag.allowedIn(e.item, L.container, player) then
            -- Already checked every stack above.
            local x, y, r, joined = KnoxDrag.settle(L, e, player, NO_STACKS)
            if x then
                if not joined then
                    local w, h = KnoxGrid.dims(e, r)
                    L:occupy({item = e.item, items = e.items, w = w, h = h, reserved = true}, x, y, 0)
                end
                return v, x, y, r
            end
        end
    end
    return nil
end

--- The admin power "Unlimited Carry": the game drops the weight limit, Knox its
--- cells too - what has no place goes into the pockets all the same and lies in
--- the grid's "doesn't fit" row (Brice's report, 2026-10-17: things could be
--- picked up as objects but not looted).
function A.unlimited(player)
    local ok, on = pcall(function() return player:isUnlimitedCarry() end)
    return ok and on == true
end

--- Into the pockets with no place (A.unlimited): the game's own transfers.
local function carryAnyway(player, e)
    local inv = player:getInventory()
    for _, item in ipairs(e.items) do
        if item:getContainer() ~= inv then
            ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(player, item, item:getContainer(), inv))
        end
    end
    return true
end

-- Big things (2026-10-19: a stone from a search, the parts of a bed for building,
-- ~4 players): a thing no grid of the character could hold even empty is taken
-- in both hands, as the game carries heavy things - it is on the character for
-- building and crafting, and in no grid.

--- Could a w x h tile lie in this grid if it were empty (in one of its compartments)?
local function couldHold(container, player, w, h)
    local shape = KnoxGrid.shapeOf(container, player)
    if shape then
        local function inPart(p, bw, bh)
            if bw > p.w or bh > p.h then return false end
            if not shape.free or p.rect then return true end
            -- a compartment of any form: somewhere all the block's cells are its own
            for y = p.ly, p.ly + p.h - bh do
                for x = p.lx, p.lx + p.w - bw do
                    local all = true
                    for yy = y, y + bh - 1 do
                        for xx = x, x + bw - 1 do
                            if shape.mask[yy * shape.cols + xx] ~= p then all = false break end
                        end
                        if not all then break end
                    end
                    if all then return true end
                end
            end
            return false
        end
        for _, p in ipairs(shape.parts) do
            if inPart(p, w, h) or inPart(p, h, w) then return true end
        end
        return false
    end
    local cols, rows = KnoxGrid.getSize(container, player)
    if KnoxGrid.free() then return math.min(w, h) <= cols end   -- (no limit: the grid grows down, only its width counts)
    return (w <= cols and h <= rows) or (h <= cols and w <= rows)
end

-- picked up furniture this heavy is carried, never packed: a fridge (the author,
-- 2026-10-21: its weight-sized tile fitted an empty backpack, so "Take" said "No
-- room" and picking it up put it into the pockets)
A.FURNITURE_HANDS_KG = 20

local function heavyFurniture(item)
    return instanceof(item, "Moveable") and not instanceof(item, "Radio")
        and math.max(item:getWeight() or 0, item:getActualWeight() or 0) >= A.FURNITURE_HANDS_KG
end

--- Must the thing be carried in the hands rather than packed (heavy furniture)?
function A.mustCarry(item) return item ~= nil and heavyFurniture(item) end

--- Is the thing too big for every grid the character has (pockets, worn bags)?
function A.tooBig(player, item)
    if heavyFurniture(item) then return true end
    local w, h = KnoxFootprint.get(item)
    local list = KnoxInventoryPanel.collectContainers({player = function() return player end})
    for _, c in ipairs(list) do
        if couldHold(c.container, player, w, h) then return false end
    end
    return true
end

--- Take a thing in both hands (into the main inventory first).
function A.carryInHands(player, item)
    local inv = player:getInventory()
    if item:getContainer() ~= inv then
        ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(player, item, item:getContainer(), inv))
    end
    ISTimedActionQueue.add(ISEquipWeaponAction:new(player, item, 50, true, true))
    return true
end

--- A tile that goes to the character but fits no grid: carried in the hands.
function A.carryIfTooBig(player, e)
    if not e or #e.items ~= 1 or isForceDropHeavyItem(e.item) then return false end
    if KnoxGrid.isEquippedNow(e.item, player) or not A.tooBig(player, e.item) then return false end
    return A.carryInHands(player, e.item)
end

--- Move tile `e` into `views` as a quick move does: stacks of its kind are
--- topped up first, the rest goes onto a stack with room for it or a free
--- place. Also return the unsent part for a key ring's fallback.
local function moveInto(views, e, player, source, toPlayer, batch)
    if toPlayer and #e.items == 1 and A.mustCarry(e.item) and not KnoxGrid.isEquippedNow(e.item, player) then
        return A.carryInHands(player, e.item)
    end
    local rest = topUp(views, e, player, source, batch)
    local tv, x, y, r = placeIn(views, rest, player, batch)
    if not tv then
        if toPlayer and A.unlimited(player) then return carryAnyway(player, rest) end
        if toPlayer and A.carryIfTooBig(player, rest) then return true end
        return false, rest
    end
    KnoxDrag.moveTo(player, rest, source, tv.layout, x, y, r)
    return true
end

-- Locks: a locked tile stays where it is - Take all, Sort, the quick moves and
-- "all of this kind" leave it alone. Dragging it by hand still works. Kept in
-- the items' modData (knoxLock), so it lasts.

-- (in a game with others a lock is the player's own - the author, 2026-10-20: kept
-- by the server per character, KnoxNet; others see the thing unlocked)
function A.itemLocked(item)
    if not item then return false end
    if KnoxNet and KnoxNet.mp() then return KnoxNet.isLocked(item) end
    return item:getModData().knoxLock == true
end

-- A different player (or a manual merge) may have joined a free stack
-- to a locked one. Sorting and automatic joins leave that tile in place.
-- Read the actual items on a command: neither count nor lead ID is enough.
function A.isLocked(entity)
    if not entity then return false end
    local items = entity.items
    if not items or not items[2] then return A.itemLocked(entity.item) end
    if knoxStackLocked and items[8] then
        local net = KnoxNet and KnoxNet.mp() and KnoxNet
        local locks = net and net.me and net.me.locks or nil
        if not net or locks then
            local locked = knoxStackLocked(items, locks)
            if locked ~= nil then return locked end
        end
    end
    for i = 1, #items do
        if A.itemLocked(items[i]) then return true end
    end
    return false
end

-- The inventory, search results and both Viewpoint panels must agree,
-- even when only one item is left (author's audit, 2026-12-30).
function A.inTakeAll(item, player)
    return not A.itemLocked(item) and not (item.isUnwanted and item:isUnwanted(player))
end

function A.toggleLock(entity)
    local on = not A.isLocked(entity)
    -- a tile of its own: other items of its kind must not slip into a locked stack
    if on then KnoxDrag.ownTile(entity, true) end
    local net = KnoxNet and KnoxNet.mp()
    for _, it in ipairs(entity.items) do
        if net then KnoxNet.setLocked(it, on) else it:getModData().knoxLock = on or nil end
    end
    getSoundManager():playUISound("UIActivateButton")
end

--- The key rings the character carries (not worn ones only: anywhere on them).
local function keyRings(player)
    local out, seen = {}, {}
    local function walk(inv, depth)
        if depth >= 32 or seen[inv] then return end
        seen[inv] = true
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if instanceof(it, "InventoryContainer") and not it:isHidden() and not KnoxGrid.pending[it] then
                local inner = it:getInventory()
                if inner then
                    if string.find(it:getFullType(), "KeyRing", 1, true) then table.insert(out, inner) end
                    walk(inner, depth + 1)
                end
            end
        end
    end
    walk(player:getInventory(), 0)
    return out
end

--- Shift+click on a key (Falco, 2026-10-19): onto a key ring the character
--- carries, when it is not on one of theirs yet - a key on a ring found in the world
--- goes onto the character's own too (the author, 2026-11-13). Of several rings, one
--- that holds a key of the same kind comes first.
local function keyRingViews(e, player, dry)
    if not instanceof(e.item, "Key") then return nil end
    local from = e.item:getContainer()
    local own = keyRings(player)
    for _, inv in ipairs(own) do
        if inv == from then return nil end
    end
    local kind = e.item:getFullType()
    local rings, other = {}, {}
    for _, inv in ipairs(own) do
        if inv:isItemAllowed(e.item) then
            local list = other
            local items = inv:getItems()
            for i = 0, items:size() - 1 do
                if items:get(i):getFullType() == kind then list = rings break end
            end
            table.insert(list, {container = inv, layout = KnoxGrid.build(inv, player, dry)})
        end
    end
    for _, v in ipairs(other) do table.insert(rings, v) end
    if #rings > 0 then return rings end
end

local function toKeyRing(e, view, player)
    local rings = keyRingViews(e, player)
    if not rings then return false, e end
    return moveInto(rings, e, player, KnoxDrag.sourceOf(e, view), false)
end

-- A hover or a walk check must not change the stack, even temporarily.
-- In MP a speculative stack ID used to be queued for the server.
local function firstFit(views, e, player)
    if not views then return end
    local free
    for _, v in ipairs(views) do
        local L = v.layout
        if takes(v, e, player) and KnoxDrag.weightRoom(L, e, player) then
            if KnoxDrag.joinTarget(L, e) then return v end
            if not free and L:findFree(e) then free = v end
        end
    end
    return free
end

-- Author 2026-12-30. Shift+click looks for the same type on the opposite
-- side, including known contents of closed bags. Never open a container
-- or start a search for a hint. Build extra grids only on a real match.
local function quickSide(base, toPlayer, player, dry, batch)
    local s = screen()
    local side = {base = base, roots = {}, known = {}, dry = dry, batch = batch}
    local function add(c, view, parent, holder)
        if not c or side.known[c] then return end
        local depth = parent and parent.depth + 1 or 0
        if depth >= 32 then return end   -- the same limit as isReachable
        local b = {container = c, view = view, parent = parent, holder = holder, depth = depth}
        side.known[c] = b
        table.insert(side.roots, b)
    end
    for _, v in ipairs(base) do add(v.container, v) end
    if not toPlayer and s and s.loot then
        for _, entry in ipairs(s.loot.containers or {}) do
            local c = entry.container
            -- Never turn a move into an unsolicited drop on the ground.
            if not entry.locked and c:getType() ~= "floor" and not KnoxGrid.onCharacter(c, player) then add(c) end
        end
    end
    local i = 1
    while i <= #side.roots do
        local b = side.roots[i]
        local items = b.container:getItems()
        -- Closed bags with no matching kind need neither a layout nor a
        -- second scan for each selected tile (audit, 2026-12-30).
        if batch and not b.view then b.kinds = {} end
        for j = 0, items:size() - 1 do
            local it = items:get(j)
            if b.kinds and not it:isHidden() and not (KnoxSearch and KnoxSearch.unseen(it)) then
                b.kinds[it:getFullType()] = true
            end
            if instanceof(it, "InventoryContainer") and not it:isHidden() and not KnoxGrid.pending[it]
                    and not (KnoxSearch and KnoxSearch.unseen(it)) then
                add(it:getInventory(), nil, b, it)
            end
        end
        i = i + 1
    end
    return side
end

local function quickGrid(b, ft, player, dry)
    if b.grid then return b.grid end
    if b.kinds and not b.kinds[ft] then return nil end
    local c = b.container
    local v = b.view or KnoxGrid.liveGrids[c]
    if v and v.layout and v.layout.container == c and not v.dirty and v.layout.itemCount == c:getItems():size() then
        b.grid = v
        return v
    end
    local items = c:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it:getFullType() == ft and not it:isHidden() and not (KnoxSearch and KnoxSearch.unseen(it)) then
            b.grid = {container = c, layout = KnoxGrid.build(c, player, dry)}
            return b.grid
        end
    end
end

local function quickMatch(side, e, player)
    local ft = e.item:getFullType()
    local partial, spare
    for _, b in ipairs(side.roots) do
        local v = quickGrid(b, ft, player, side.dry)
        local L = v and v.layout
        if L then
            local checked
            for _, t in ipairs(targetsFor(side.batch, L, e)) do
                if not t.ghost and not t.reserved and not t.overflow and t.item:getFullType() == ft
                        and not KnoxGrid.pending[t.item] and not A.isLocked(t)
                        and not (KnoxSearch and KnoxSearch.unseen(t.item, t)) then
                    if not checked then
                        if not takes(v, e, player) or not KnoxDrag.weightRoom(L, e, player) then break end
                        if not spare and not partial and L:findFree(e) then spare = b end
                        checked = true
                    end
                    local room = KnoxGrid.mergeRoom(e, t)
                    if room >= #e.items then return b, true end
                    if room > 0 then partial = partial or b end
                end
            end
        end
    end
    return partial or spare, false
end

-- Only the hovered tile requests a hint. Reuse it across frames and
-- recheck the actual grids on click, including earlier batch reservations.
local hint = {lit = {}}

-- A view owns its whole inventory screen. Do not retain it through the
-- last hover after closing, or carry this character across a respawn.
function A.releaseViews()
    hint.item, hint.view, hint.frame, hint.matched = nil, nil, nil, false
    table.wipe(hint.lit)
    if KnoxEquip and KnoxEquip.releaseHints then KnoxEquip.releaseHints() end
    if KnoxGrid.releaseHover then KnoxGrid.releaseHover() end
end

function A.releasePlayer(player)
    A.releaseViews()
    hadBags[player:getPlayerNum()] = nil
    if A.activeFor == player then A.active, A.activeFor, A.activeRetry = nil, nil, nil end
    for i = #changedPlayers, 1, -1 do
        if changedPlayers[i] == player then
            table.remove(changedPlayers, i)
            if #changedPlayers == 0 then Events.OnTick.Remove(readChangedEquipment) end
        end
    end
    if KnoxGrid.releasePlayer then KnoxGrid.releasePlayer(player) end
    if KnoxHome and KnoxHome.releasePlayer then KnoxHome.releasePlayer(player) end
    if KnoxHotbarSwap and KnoxHotbarSwap.releasePlayer then KnoxHotbarSwap.releasePlayer(player) end
    if KnoxSlotPicker and KnoxSlotPicker.reset then KnoxSlotPicker.reset() end
end

-- Another player can regroup a shared stack without seeing our personal
-- locks. Split only if needed. No ghost of a tile that stays on the shelf.
local function takePortion(e, player, all)
    if not all and not A.isLocked(e) then return e end
    local part
    for i, it in ipairs(e.items) do
        if all and not A.inTakeAll(it, player) or not all and A.itemLocked(it) then
            if not part then
                if #e.items == 1 then return nil end
                part = {}
                for j = 1, i - 1 do part[j] = e.items[j] end
            end
        elseif part then
            part[#part + 1] = it
        end
    end
    if not part then return e end
    if #part > 0 then return {item = part[1], items = part, w = e.w, h = e.h, r = e.r, part = true} end
end

function A.quickHint(e, view)
    if A.newsViews or not e or e.ghost or e.reserved or KnoxDrag.entity then return end
    local now = getTimestampMs()
    local recent = hint.frame and KnoxGrid.frame - hint.frame <= 1
    hint.frame = KnoxGrid.frame
    if recent and hint.item == e.item and hint.view == view and hint.epoch == KnoxGrid.pendingEpoch and now - hint.ms < 350 then return end
    hint.item, hint.view, hint.ms = e.item, view, now
    hint.matched, hint.epoch = false, KnoxGrid.pendingEpoch
    table.wipe(hint.lit)
    local player = view:player()
    if not player then return end
    e = takePortion(e, player)
    if not e then return end
    local toPlayer = not isPlayerView(view)
    if toPlayer and A.mustCarry(e.item) then return end
    local ring = toPlayer and firstFit(keyRingViews(e, player, true), e, player)
    if ring then
        local c = ring.container
        hint.matched = true
        for i = 1, 32 do
            hint.lit[c] = true
            local holder = c:getContainingItem()
            if not holder then break end
            hint.lit[holder] = true
            c = holder:getContainer()
            if not c then break end
        end
        return
    end
    local side = quickSide(toPlayer and A.playerViews() or A.lootViews(), toPlayer, player, true)
    local b = quickMatch(side, e, player)
    hint.matched = b ~= nil
    while b do
        hint.lit[b.container] = true
        if b.holder then hint.lit[b.holder] = true end
        b = b.parent
    end
end

function A.quickLit()
    if not A.newsViews and hint.matched and hint.frame and KnoxGrid.frame - hint.frame <= 1 and not KnoxDrag.entity then return hint.lit end
end

local function quickViews(side, e, player)
    local b, whole = quickMatch(side, e, player)
    if not b then return side.base end
    local views = {b.grid}
    if not whole then
        for _, v in ipairs(side.base) do
            if v.container ~= b.container then table.insert(views, v) end
        end
    end
    return views
end

--- Shift+click: preserve the direction of each selected tile. Only matching
--- containers extend the usual destinations. Keep the dedicated key-ring path.
function A.quickTransfer(entity, view, player)
    if A.newsViews then return end
    hint.frame = nil
    local group = KnoxSelect.group(entity, view, A.allViews())
    local failed = 0
    local batch = #group > 1 and {}
    local bags, loot
    for _, g in ipairs(group) do
        local toPlayer = not isPlayerView(g.view)
        local e = takePortion(g.entity, player)
        if e and KnoxDrag.canMove(e, g.view) then
            local sent, rest = false, e
            if toPlayer then sent, rest = toKeyRing(e, g.view, player) end
            if not sent then
                if toPlayer then bags = bags or quickSide(A.playerViews(), true, player, false, batch)
                else loot = loot or quickSide(A.lootViews(), false, player, false, batch) end
                local targets = quickViews(toPlayer and bags or loot, rest, player)
                if not moveInto(targets, rest, player, KnoxDrag.sourceOf(rest, g.view), toPlayer, batch) then
                    failed = failed + 1
                end
            end
        end
    end
    if failed > 0 then say(player, "IGUI_Knox_NoRoom") end
    KnoxSelect.clear()
    for _, v in ipairs(A.allViews()) do v:markDirty() end
end

--- Everything in the open surroundings container into the pockets and bags.
function A.takeAll(view, player)
    local failed = 0
    local views, batch = A.playerViews(), #view.layout.placed > 1 and {}
    for _, e in ipairs(view.layout.placed) do
        -- (a container being searched: only what has been found)
        if KnoxDrag.canMove(e, view) and not (KnoxSearch and KnoxSearch.isHidden(e.item, e)) then
            local take = takePortion(e, player, true)
            if take and not moveInto(views, take, player, KnoxDrag.sourceOf(take, view), true, batch) then failed = failed + 1 end
        end
    end
    if failed > 0 then say(player, "IGUI_Knox_NoRoom") end
    for _, v in ipairs(A.allViews()) do v:markDirty() end
end

--- Move tiles of any containers (the search's "found" window: they lie in
--- different ones, opened or not) into the first of `views` that takes each.
--- A tile's source is not drawn as a faded copy (no grid of it may be shown).
--- @return number failed
function A.moveTiles(tiles, views, player, all)
    local failed, batch = 0, #tiles > 1 and {}
    for _, e in ipairs(tiles) do
        if KnoxDrag.canMove(e) then
            local take = takePortion(e, player, all)
            if take and not moveInto(views, take, player, nil, nil, batch) then failed = failed + 1 end
        end
    end
    if failed > 0 then say(player, "IGUI_Knox_NoRoom") end
    for _, v in ipairs(A.allViews()) do v:markDirty() end
    return failed
end

-- Taking with no Knox screen open: Viewpoint's Grab (its loot panel, one thing
-- or all) and the game's own "Grab" on things on the ground. They put
-- everything into the pockets, room or not: the things lay there red, "doesn't
-- fit" (pascal's report, 2026-10-15). Now each thing goes where a quick move
-- would put it - onto a stack of its kind, else the first grid with room - and
-- what has no room stays where it is ("No room"). What a search has not found
-- is not taken.

--- The character's own grids: the screen's when it is open (unless `fresh`),
--- else built here - the active container first, as with the screen open (the
--- author, 2026-10-29: with the screen closed Knox's crosshair panel put things
--- into the pockets, past the backpack chosen).
local function ownViews(player, fresh)
    local s = screen()
    if not fresh and s and s.inventory then return A.playerViews() end
    local out = {}
    local list = KnoxInventoryPanel.collectContainers({player = function() return player end})
    for _, c in ipairs(list) do
        local v = {layout = KnoxGrid.build(c.container, player, fresh)}
        if c.container == activeOf(player) then table.insert(out, 1, v) else table.insert(out, v) end
    end
    return out
end

local function tileOf(item)
    local w, h = KnoxFootprint.get(item)
    return {item = item, items = {item}, w = w, h = h}
end

--- Take `items` (a Lua list) into the pockets and bags. `walk(item)` queues the
--- way to the first thing taken (false: it can't be reached); it is asked only
--- when something has room, so a full character doesn't walk for nothing.
--- @return number taken
function A.grab(player, items, walk)
    local seen, unique = {}, {}
    for _, item in ipairs(items) do
        if item and not unique[item] and not (KnoxSearch and KnoxSearch.unseen(item))
                and not (KnoxGrid.pending[item] and KnoxGrid.pendingOf(item)) then
            unique[item] = true
            table.insert(seen, item)
        end
    end
    if #seen == 0 then return 0 end
    -- (a dry run on grids of their own: does anything have room?)
    local dry, first = ownViews(player, true)
    for _, item in ipairs(seen) do
        local e = tileOf(item)
        if firstFit(keyRingViews(e, player, true), e, player) or firstFit(dry, e, player)
                or (not isForceDropHeavyItem(item) and A.tooBig(player, item)) then
            first = item
            break
        end
    end
    if not first and A.unlimited(player) then first = seen[1] end
    if not first then
        say(player, "IGUI_Knox_NoRoom")
        return 0
    end
    if not walk(first) then return 0 end
    local views, batch = ownViews(player), #seen > 1 and {}
    local taken, failed = 0, 0
    for _, item in ipairs(seen) do
        -- (a key onto a key ring the character carries, as Shift+click puts it - a body
        -- searched from Viewpoint's panel put it into the backpack; the author 2026-11-08)
        local e = tileOf(item)
        if toKeyRing(e, nil, player) or moveInto(views, e, player, nil, true, batch) then taken = taken + 1 else failed = failed + 1 end
    end
    if failed > 0 then say(player, "IGUI_Knox_NoRoom") end
    for _, v in ipairs(A.allViews()) do v:markDirty() end
    return taken
end

--- Repack a grid by the player's rule and layout (see KnoxOrder).
function A.sort(view)
    KnoxOrder.sort(view)
end

--- Split `count` items off a stack into a tile of their own, at the first
--- free place of the same grid.
function A.split(entity, view, count, player)
    local n = #entity.items
    if count < 1 or count >= n then return end
    local part = {}
    for i = n - count + 1, n do table.insert(part, entity.items[i]) end
    A.takeOut(entity, part, view, player)
end

--- Take these items of a stack out into a tile of their own, at the first free
--- place of the same grid (the stack's quick pick panel: that key, that tape).
function A.takeOut(entity, part, view, player)
    -- Another player can take, split or add things while the dialog is
    -- open. All selected members must still share a real tile, and only
    -- the current grid knows whether the target cells are still free.
    if #part == 0 or not view.container then return end
    local layout = KnoxGrid.build(view.container, player, true)
    local wanted, current = {}
    for _, it in ipairs(part) do wanted[it] = true end
    for _, tile in ipairs(layout.placed) do
        if not tile.ghost and not tile.reserved and #tile.items > #part then
            local leader, count = false, 0
            for _, it in ipairs(tile.items) do
                if it == entity.item then leader = true end
                if wanted[it] then count = count + 1 end
            end
            if leader and count == #part then current = tile break end
        end
    end
    if not current then return end
    local e = {item = part[1], items = part, w = current.w, h = current.h}
    local x, y, r = layout:findFree(e)
    if not x then
        say(player, "IGUI_Knox_NoRoom")
        return
    end
    KnoxGrid.setStackId(part, KnoxGrid.newStackId())
    KnoxGrid.writePlace(e, layout.key, x, y, r)
    KnoxGridView.flashItems(part)   -- where the new stack went
    view:markDirty()
end

-- Wear can finish after the inventory has closed. Reuse the game's live
-- list of reachable containers then, never a saved list from the old screen.
local function canReturnTo(dest, player)
    if screen() then return A.isReachable(dest, player) end
    local page = getPlayerLoot(player:getPlayerNum())
    if not page then return false end
    page:refreshBackpacks()
    local root = dest:getOutermostContainer() or dest
    for _, b in ipairs(page.backpacks or {}) do
        if b.inventory == root then return true end
    end
    return false
end

--- Put a displaced item in the grid the new one came from (the author, 2026-12-26).
local function returnDisplacedItem(player, item, incoming, source)
    local dest = source.container
    -- In MP picking up the new jacket replaces its whole bag on this
    -- client. Return the old one only to that same path (Ryen, 2026-12-26).
    if source.nestedRoot then
        dest = KnoxNestedTransfer.resolve(source.nestedRoot, source.nestedPath)
        if not dest then return end
    end
    local from = item:getContainer()
    if from ~= player:getInventory() or KnoxGrid.isEquippedNow(item, player) or KnoxGrid.pendingOf(item) then return end
    -- A second key press or a vanilla menu can already have asked to
    -- equip the previous item again. Do not send it away after that.
    local queue = ISTimedActionQueue.queues and ISTimedActionQueue.queues[player]
    for _, step in ipairs(queue and queue.queue or {}) do
        if step.item == item and (step.Type == "ISWearClothing" or step.Type == "ISClothingExtraAction"
                or step.Type == "ISEquipWeaponAction" or step.Type == "ISAttachItemHotbar") then return end
    end
    if not KnoxGrid.onCharacter(dest, player) then
        if item:isFavorite() or not canReturnTo(dest, player) then return end
        local root = dest:getOutermostContainer() or dest
        local parent = root:getParent()
        if parent and instanceof(parent, "IsoThumpable") and parent:isLockedToCharacter(player) then return end
        if dest:getType() == "floor" and player:getVehicle() then return end
    end
    if not KnoxDrag.allowedIn(item, dest, player) then return end

    local layout = KnoxGrid.build(dest, player, true)
    if layout.key ~= source.key then return end
    local w, h = KnoxFootprint.get(item)
    local e = {item = item, items = {item}, w = w, h = h}
    local x, y, r = source.x, source.y, source.r
    local at = layout:cellAt(x, y)
    local ignore
    if at and at.held and at.item == incoming then
        ignore = at
    elseif from == dest then
        -- The pockets may have already placed the old item across some of
        -- the target cells, even when its top-left cell is elsewhere.
        for _, placed in ipairs(layout.placed) do
            if placed.item == item and #placed.items == 1 then
                ignore = placed
                break
            end
        end
    end
    local dw, dh = KnoxGrid.dims(e, r)
    local function fits(width, height)
        return (layout.free or y + height <= layout.baseRows) and layout:fits(x, y, width, height, ignore)
    end
    -- A shirt taken from an editor stack freed one place inside it,
    -- even when the bag has no spare cells (audit, 2026-12-30).
    local join = at and at.x == x and at.y == y and not A.isLocked(e)
        and KnoxDrag.joinTarget(layout, e, {at})
    if join then
        r = join.r
        KnoxGrid.setStackId(e.items, join.item:getModData().knoxS, from ~= dest and e or nil)
    elseif not fits(dw, dh) then
        if not fits(dh, dw) then
            if from == dest then return end   -- already in this container
            x, y, r = layout:findFree(e, ignore)
        else
            r = 1 - r
        end
    end
    if not x then return end
    if not join then KnoxDrag.ownTile(e) end
    KnoxDrag.moveTo(player, e, nil, layout, x, y, r)
    if from == dest then
        for _, v in ipairs(A.allViews()) do
            if v.layout and v.layout.container == dest then v:markDirty() end
        end
    end
    return true
end

--- In solo B42 calls perform before complete. Only complete changes the slots.
local function watchEquipReturn(action, player, source, wear)
    if isClient() and KnoxNestedTransfer and KnoxNestedTransfer.trackBag then
        KnoxNestedTransfer.trackBag(source, source.container, player)
    end
    -- An explicit grid drop has the exact cell, including an unsaved rotation.
    if action.knoxReturnSource then
        action.knoxReturnSource(source)
        return
    end
    action.knoxReturnSource = function(origin) source = origin end
    local variant = action.Type == "ISClothingExtraAction"
    local displaced, primary, secondary
    local function remember()
        -- B42 can replace the selected copy while its pickup is queued.
        local item = action.item
        if not item then return end
        if variant then
            -- A variant can go on a different body location (e.g. the other wrist).
            local worn = player:getWornItems()
            displaced = {}
            for i = 0, worn:size() - 1 do displaced[i + 1] = worn:get(i):getItem() end
        elseif wear then
            displaced = KnoxEquip.replacedBy(player, item, true)
        end
        if not source.quickHand and (not wear or variant or item:hasTag(ItemTag.REPLACE_PRIMARY)) then
            primary = player:getPrimaryHandItem()
            if not wear then secondary = player:getSecondaryHandItem() end
        end
    end
    local function returnItems(incoming)
        if variant then
            -- The game replaces the original object. Match only a newly worn
            -- instance of the requested type, not a second copy already worn.
            incoming = nil
            local worn = player:getWornItems()
            for i = 0, worn:size() - 1 do
                local it = worn:get(i):getItem()
                if it:getFullType() == action.extra or it:getType() == action.extra then
                    local known = false
                    for _, old in ipairs(displaced) do
                        if old == it then known = true break end
                    end
                    if not known then incoming = it break end
                end
            end
            if incoming and not incoming:hasTag(ItemTag.REPLACE_PRIMARY) then primary = nil end
        end
        if not incoming or not KnoxGrid.isEquippedNow(incoming, player) then return end
        if KnoxHome and KnoxHome.note and source and not source.nestedRoot
                and KnoxGrid.onCharacter(source.container, player) then
            KnoxHome.note(incoming, player, source)
        end
        if displaced then
            for _, other in ipairs(displaced) do
                if not variant or not player:isEquippedClothing(other) then
                    if returnDisplacedItem(player, other, incoming, source) then incoming = nil end
                    if primary == other then primary = nil end
                end
            end
        end
        -- A held silhouette can cover the first transfer's reservation.
        -- Only one of the two displaced hand items may reuse those cells.
        if primary and returnDisplacedItem(player, primary, incoming, source) then incoming = nil end
        if secondary and secondary ~= primary then returnDisplacedItem(player, secondary, incoming, source) end
    end
    if not isClient() then
        local complete = action.complete
        function action:complete()
            remember()
            local result = complete(self)
            if result then returnItems(self.item) end
            return result
        end
        return
    end
    -- On a client the server owns complete and start may rebind the item.
    remember()
    local start, perform = action.start, action.perform
    function action:start()
        remember()
        return start(self)
    end
    function action:perform()
        local result = perform(self)
        returnItems(self.item)
        return result
    end
end

-- Author, 2026-12-26: catch both B42 wear actions at construction, before
-- queued transfers run. A change to an already worn item frees no grid cell.
local function watchWear(action, player, item)
    if action and item and item:getContainer() and instanceof(player, "IsoPlayer")
            and Knox and Knox.forPlayer(player:getPlayerNum()) and player == getSpecificPlayer(player:getPlayerNum())
            and KnoxEquip and KnoxEquip.wearSourceOf and not KnoxGrid.isEquippedNow(item, player) then
        local source = KnoxEquip.wearSourceOf(item, player)
        if source then watchEquipReturn(action, player, source, true) end
    end
    return action
end

-- MP report, Jesus, 2026-12-26: NetTimedAction reads the named parameters
-- of new as action field keys, in order. Keep the game's exact names here.
local newWear = ISWearClothing.new
function ISWearClothing:new(character, item, ...)
    return watchWear(newWear(self, character, item, ...), character, item)
end

local newVariant = ISClothingExtraAction.new
function ISClothingExtraAction:new(character, item, extra, ...)
    return watchWear(newVariant(self, character, item, extra, ...), character, item)
end

--- Alt+click and drops onto equipment slots return displaced items to the source grid.
function A.equipWithReturn(player, item, source, kind, primary)
    local queues = ISTimedActionQueue and ISTimedActionQueue.queues
    local before = queues and queues[player]
    local n0 = before and #before.queue or 0
    local wear = kind == "wear"
    if wear then
        KnoxEquip.wearItem(player, item, source)
    elseif kind == "both" then
        KnoxEquip.equipBoth(player, item, source)
    else
        KnoxEquip.equipHand(player, item, primary, source)
    end
    -- Move sources use `key`; saved grid places use `k`.
    if queues and source and source.kind == "grid" and source.container
        and KnoxGrid.validPlace({k = source.key, x = source.x, y = source.y}) then
        local queued = queues[player]
        local q = queued and queued.queue
        local action = q and #q > n0 and q[#q]
        if action and action.item == item and action.Type == (wear and "ISWearClothing" or "ISEquipWeaponAction") then
            watchEquipReturn(action, player, source, wear)
        end
    end
end

--- Alt+click: a stack opens the split dialog (a stack of two has nothing to
--- choose and splits 1 + 1 at once); a single item is put on or taken in hand
--- when it can be.
function A.alt(entity, view, player)
    if #entity.items == 2 then
        A.split(entity, view, 1, player)
        return
    end
    if #entity.items > 2 then
        KnoxSplitDialog.open(entity, view, player)
        return
    end
    local item = entity.item
    local source = KnoxDrag.sourceOf(entity, view)
    if KnoxEquip.wearLoc(item) ~= "" then
        A.equipWithReturn(player, item, source, "wear")
    elseif instanceof(item, "HandWeapon") then
        local kind = (item:isTwoHandWeapon() or item:isRequiresEquippedBothHands()) and "both" or "hand"
        A.equipWithReturn(player, item, source, kind, true)
    end
end

-- Furniture picked up with the game's furniture mode ("Pick up") goes straight
-- into the main inventory - the pockets. Heavy furniture is then taken into the
-- hands, as Knox's own "Take" does (the author, 2026-10-21: a fridge).
require "Moveables/ISMoveableSpriteProps"
if ISMoveableSpriteProps and not ISMoveableSpriteProps.knoxHooked then
    ISMoveableSpriteProps.knoxHooked = true
    local pickUp = ISMoveableSpriteProps.pickUpMoveable
    function ISMoveableSpriteProps:pickUpMoveable(character, square, createItem, forceAllow)
        local inv = instanceof(character, "IsoPlayer") and character:getInventory() or nil
        local before = inv and inv:getItems():size() or 0
        local res = pickUp(self, character, square, createItem, forceAllow)
        if inv and Knox and Knox.forPlayer and Knox.forPlayer(character:getPlayerNum()) then
            local items = inv:getItems()
            for i = before, items:size() - 1 do
                local it = items:get(i)
                if A.mustCarry(it) and not KnoxGrid.isEquippedNow(it, character) then
                    A.carryInHands(character, it)
                    break
                end
            end
        end
        return res
    end
end

return KnoxActions
