-- Nested world bags (Ryen, 2026-12-26, MP audit 2026-12-30). Keep the inventory action's
-- place in the queue, its callbacks, animation and sounds. The shared action
-- has a complete method, so B42 handles acknowledgement and cancellation.
require "Knox/KnoxNestedTransfer"
require "TimedActions/ISInventoryTransferAction"

local X = KnoxNestedTransfer
local Transfer = ISInventoryTransferAction

local function vehiclePart(root, path)
    if not root or #path > 1 then return end
    local part = root:getVehiclePart()
    if part and part:getItemContainer() == root and part:getVehicle() then
        return {v = part:getVehicle():getId(), i = part:getIndex(), bag = path[1]}
    end
end

-- Direct parts and first-level bags work with B42's own transfer. It leaves
-- the server's mass stale. Ask it to check once per completed batch,
-- before perform removes its transaction and starts the next batch.
-- B42 reports *both* Done and Reject for an unknown transaction ID.
local function vehiclePerformed(self)
    local id, player = self.transactionId, self.character
    local batch = self.queueList and self.queueList[1]
    local item = batch and batch.items and batch.items[1]
    if item and id and id ~= 0 and isClient() and player == getSpecificPlayer(0)
            and Knox and Knox.forPlayer(player:getPlayerNum())
            and isItemTransactionDone(id) and not isItemTransactionRejected(id) then
        local parts = self.knoxVehicle
        pcall(sendClientCommand, player, KnoxNet.MODULE, "vehicleBag",
            {id = item:getID(), from = parts.from, to = parts.to})
    end
    return Transfer.perform(self)
end

function X.route(player, src, dest, action)
    if not player or not src or not dest or src == dest or not isClient or not isClient()
            or not (src:getContainingItem() or dest:getContainingItem()
                or (action and (src:getVehiclePart() or dest:getVehiclePart())))
            or player ~= getSpecificPlayer(0)
            or not Knox or not Knox.forPlayer(player:getPlayerNum()) then return end
    local inv = player:getInventory()
    local a, from = X.address(src, inv)
    local b, to = X.address(dest, inv)
    if not b and X.needsPath(a, from, inv) and KnoxNestedFloor.list(dest) then
        return a, from, a, {}, player:getVehicle() and "door" or "drop"
    end
    if not a and X.needsPath(b, to, inv) and KnoxNestedFloor.list(src) then
        return b, {}, b, to, "take"
    end
    if not a or not b or not (X.needsPath(a, from, inv) or X.needsPath(b, to, inv)) then
        if action and a == inv and dest == inv and KnoxHome and KnoxHome.pickup then KnoxHome.pickup(action) end
        if action and action.perform == Transfer.perform then
            local source, target = vehiclePart(a, from), vehiclePart(b, to)
            if source or target then
                action.knoxVehicle = {from = source, to = target}
                action.perform = vehiclePerformed
            end
        end
        return
    end
    return a, from, b, to
end

function X.wrap(action)
    if not action.item or not action.queueList or getmetatable(action) ~= Transfer then return end
    local player, dest = action.character, action.destContainer
    local a, from, b, to, floor = X.route(player, action.srcContainer, dest, action)
    if not a then return end
    action.fromRoot, action.toRoot = a, b
    action.request = {from = from, to = to, ids = {action.item:getID()}, kind = action.item:getFullType(), floor = floor}
    if floor == "take" then
        local world = action.item:getWorldItem()
        local sq = world and world:getSquare()
        if sq then action.request.x, action.request.y, action.request.z = sq:getX(), sq:getY(), sq:getZ() end
    end
    -- Preserve the drop even if a different player's snapshot replaces
    -- this copy between selecting the cell and the action reaching the front.
    local md = action.item:getModData()
    local want = md.knoxP and KnoxNet.accept("knoxP", md.knoxP)
    if want and want.k == KnoxGrid.containerKey(dest, player) then
        local stack = KnoxNet.accept("knoxS", md.knoxS)
        if stack ~= false then
            if floor and floor ~= "take" then action.localDrop = {place = want, stack = stack}
            else action.request.places = {{p = want, s = stack or "-"}} end
        end
    end
    action.maxTime, action.loopedAction = -1, false
    setmetatable(action, X)
end

X.setAllowMissingItems = Transfer.setAllowMissingItems

-- B42 queues an optional return after eating or crafting. The server
-- has already consumed the item, so there is no transaction to start.
-- Choose a client-only step before LuaTimedActionNew inspects complete.
-- A real request still uses the normal validation, ack and cancellation.
local EmptyReturn = ISBaseTimedAction:derive("KnoxEmptyReturn")
EmptyReturn.__index = EmptyReturn
function EmptyReturn:isValid() return true end

function X:begin()
    local req = self.request
    if self.allowMissingItems and req and not req.floor and not req.places and #req.ids == 1
            and not self.onCompleteFunc and not self.started and self.item and not self.item:getContainer()
            and self.srcContainer == self.character:getInventory() and not self.srcContainer:containsID(req.ids[1]) then
        self.maxTime = 1
        setmetatable(self, EmptyReturn)
    end
    return ISBaseTimedAction.begin(self)
end

X.getExtraLogData = Transfer.getExtraLogData
X.getTimeDelta = Transfer.getTimeDelta
X.isAlreadyTransferred = Transfer.isAlreadyTransferred
X.waitToStart = Transfer.waitToStart
X.getTransferCompleteSoundName = Transfer.getTransferCompleteSoundName

-- A preceding move can replace the source, target and item even before
-- this action starts. Remember which callback arguments follow them.
function X:setOnComplete(func, ...)
    Transfer.setOnComplete(self, func, ...)
    local fields = {}
    for i = 1, 8 do
        local arg = self.onCompleteArgs[i]
        if arg == self.item then fields[i] = "item"
        elseif arg == self.destContainer then fields[i] = "destContainer"
        elseif arg == self.srcContainer then fields[i] = "srcContainer" end
    end
    self.callbackFields = fields
end

-- A previous transfer may have replaced the entire bag on this client.
-- Rebind by the same path and ID only. Once started, let the server decide:
-- its remove packet normally arrives just before its Done packet.
function X:isValid()
    if self.started then return true end
    local req = self.request
    local take = req.floor == "take"
    local drop = req.floor and not take
    local src = take and self.srcContainer or X.resolve(self.fromRoot, req.from)
    local dest = drop and self.destContainer or X.resolve(self.toRoot, req.to)
    local item = src and src:getItemWithID(req.ids[1])
    if not item or not dest or item:getFullType() ~= req.kind or item:getContainer() ~= src
            or not X.accessible(self.character, self.fromRoot)
            or (self.toRoot ~= self.fromRoot and not X.accessible(self.character, self.toRoot)) then return false end
    if req.floor and (not KnoxNestedFloor.allowed(item)
            or (take and KnoxNestedFloor.pickup(self.character, req) ~= item)
            or (req.floor == "door" and not KnoxNestedFloor.exitSquare(self.character, self.character:getVehicle()))) then
        return false
    end
    if src ~= self.srcContainer then KnoxGrid.rebindNested(self.srcContainer, src) end
    if dest ~= self.destContainer then KnoxGrid.rebindNested(self.destContainer, dest) end
    self.srcContainer, self.destContainer, self.item = src, dest, item
    self.queueList[1].items[1] = item
    -- Unpacking onto the same shelf adds neither weight nor items. B42's
    -- Lua limit counts the whole shelf and adds the item a second time.
    if X.unpackFits(src, dest, item) then
        local trade = ISTradingUI.GetUIForPlayer(self.character)
        return not (trade and trade:isVisible()) and not item:getIsCraftingConsumed()
            and dest:isItemAllowed(item) and src:isRemoveItemAllowed(item)
            and (not dest:hasRoomFor(self.character, item)
                or isItemTransactionConsistent(item, src, dest, nil, self.character))
    end
    return Transfer.isValid(self) and not self.dontAdd
end

-- As in the game's transfer queue, one trip for up to 20 light items of
-- one type. Never swallow a callback or cross another action in the queue.
local function group(self)
    if self.request.floor or self.onCompleteFunc or self.item:getWeight() >= 0.1005
            or instanceof(self.item, "InventoryContainer") then return end
    local q = ISTimedActionQueue.getTimedActionQueue(self.character).queue
    if q[1] ~= self then return end
    local ids, items = self.request.ids, self.queueList[1].items
    while #ids < X.BATCH do
        local nextAction = q[2]
        if not nextAction or getmetatable(nextAction) ~= X or nextAction.onCompleteFunc
                or nextAction.allowMissingItems ~= self.allowMissingItems
                or nextAction.request.kind ~= self.request.kind or not nextAction:isValid()
                or nextAction.srcContainer ~= self.srcContainer or nextAction.destContainer ~= self.destContainer
                or nextAction.item:getWeight() >= 0.1005 then break end
        local id = nextAction.request.ids[1]
        for i = 1, #ids do if ids[i] == id then return end end
        table.remove(q, 2)
        table.insert(ids, id)
        table.insert(items, nextAction.item)
        if nextAction.request.places then
            self.request.places = self.request.places or {}
            self.request.places[#ids] = nextAction.request.places[1]
        end
    end
end

-- Use the cupboard's height and facing, even when the inner bag has no parent.
function X:doActionAnim(c)
    local root = self.request.floor and KnoxNestedFloor.list(c) and c
        or (c == self.srcContainer and self.fromRoot or self.toRoot)
    self.selectedContainer = root
    Transfer.doActionAnim(self, root)
end

-- Author's audit, 2026-12-30. A car can already be several tiles away
-- when the Done packet arrives. AddItemToMap sends OnObjectAdded with the
-- exact world object. Match it to a successful action, in either order.
-- Only this client's choice of cell waits. Never defer a callback or move.
if X.clearDoorDrops then X.clearDoorDrops() end
local drops, count, nextCheck, added, expire

function X.clearDoorDrops()
    if not drops then return end
    for _, d in pairs(drops) do d.world = nil end
    drops = nil
    Events.OnObjectAdded.Remove(added)
    Events.OnTick.Remove(expire)
end

local function release(d)
    if not drops or not d or not d.at or drops[d.id] ~= d then return end
    drops[d.id], d.world, count = nil, nil, count - 1
    if count == 0 then X.clearDoorDrops() end
end

local function live(d, now)
    local p = getSpecificPlayer(0)
    return p and p:getOnlineID() == d.who and not p:isDead() and d.life == KnoxNet.lastLife
        and now >= d.at and now < d.at + 30000 and Knox.forPlayer(0)
end

local function restore(d, world)
    local it = world and world:getItem()
    local c = it and it:getContainer()
    local sq = world and world:getSquare()
    if not it or it:getID() ~= d.id or it:getFullType() ~= d.kind or it:getWorldItem() ~= world
            or not sq or getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ()) ~= sq
            or world:getWorldObjectIndex() < 0 or (c and not KnoxNestedFloor.list(c)) then return end
    local md = it:getModData()
    md.knoxP, md.knoxS, md.knoxH = d.place, d.stack, nil
    ISInventoryPage.renderDirty = true
    return it
end

added = function(world)
    if not drops or not instanceof(world, "IsoWorldInventoryObject") then return end
    local it = world:getItem()
    local d = it and drops[it:getID()]
    if d and it:getFullType() == d.kind and live(d, getTimestampMs()) then
        if d.world and d.world ~= world then release(d) return end
        if d.done then release(d) restore(d, world) else d.world = world end
    end
end

expire = function()
    if not drops then return end
    local now = getTimestampMs()
    if now < nextCheck and now >= nextCheck - 500 then return end
    nextCheck = now + 500
    for _, d in pairs(drops) do if not live(d, now) then release(d) end end
end

local function watchDrop(player, d)
    if not (Events and Events.OnObjectAdded and Events.OnTick) then return end
    if drops then release(drops[d.id]) end
    if not drops then
        drops, count, nextCheck = {}, 0, 0
        Events.OnObjectAdded.Add(added)
        Events.OnTick.Add(expire)
    end
    if count >= 64 then return end
    d.at, d.who, d.life = getTimestampMs(), player:getOnlineID(), KnoxNet.lastLife
    drops[d.id], count = d, count + 1
end

local function confirmed(d)
    if not drops or drops[d.id] ~= d then return end
    if not live(d, getTimestampMs()) then release(d) return end
    if not d.world then d.done = true return end
    local world = d.world
    release(d)
    return restore(d, world)
end

-- Author's audit, 2026-12-30. These two shortcuts normally call the
-- game's Drop. Leave another mod's replacement in charge. Resolve the
-- game root from a shared B42 file, not just a filename a mod can reuse.
local function sourceOf(fn)
    if type(fn) == "function" and instanceof(fn, "LuaClosure") then
        return string.lower(string.gsub(getFilenameOfClosure(fn) or "", "\\", "/"))
    end
end

function X.canDropFromUI(player, mouseUp)
    if not player or not player:getVehicle() or player ~= getSpecificPlayer(0) or not Knox.forPlayer(0)
            or not getFilenameOfClosure or not ISDropVehicleItemAction then return false end
    local path = sourceOf(ISBaseTimedAction.new)
    local root = path and string.match(path, "^(.*media/lua/)shared/timedactions/isbasetimedaction%.lua$")
    if not root then return false end
    local c = ISInventoryPaneContextMenu
    local file = root .. "client/isui/isinventorypanecontextmenu.lua"
    return sourceOf(c.dropItem) == file
        and sourceOf(ISDropVehicleItemAction.new) == root .. "shared/timedactions/isdropvehicleitemaction.lua"
        and (not mouseUp or (sourceOf(c.onDropItems) == file and sourceOf(c.createMenu) == file
            and sourceOf(ISInventoryPane.getActualItems) == root .. "client/isui/isinventorypane.lua"
            and sourceOf(mouseUp) == root .. "client/isui/iscontextmenu.lua"))
end

-- B42 sends Equip and SyncClothing before the timed action reply, on
-- another ordered channel. A previous action can also change the slot.
local function beginRelease(self)
    local p, it = self.character, self.item
    if (self.knoxPrimary and p:getPrimaryHandItem() ~= it)
            or (self.knoxSecondary and p:getSecondaryHandItem() ~= it)
            or (self.knoxWorn and p:getWornItems():getLocation(it) ~= self.knoxWorn)
            or it:getContainer() ~= p:getInventory() or not KnoxNestedFloor.allowed(it) then
        ISTimedActionQueue.getTimedActionQueue(p):resetQueue()
        return
    end
    return self.knoxBegin(self)
end

local function finishRelease(self)
    self.knoxDone = true
    return self.knoxPerform(self)
end

-- Vanilla StartAction may start synchronously inside Queue.add. Prepare a
-- normal vehicle drop first and use a derived action only for Knox.
-- Keep the usual timing, sounds, request order and place-one sound chain.
function X.dropFromCar(player, item, key, x, y, r)
    if not KnoxDoorDrop or not ISDropVehicleItemAction or player ~= getSpecificPlayer(0)
            or not Knox.forPlayer(player:getPlayerNum()) then return false end
    local src, inv = item:getContainer(), player:getInventory()
    if not src or item:isFavorite() or item:getIsCraftingConsumed() or player:isDead() or player:isAsleep()
            or src:getItemWithID(item:getID()) ~= item or item:getWorldItem() then return true end
    if src ~= inv then
        local root, path = X.address(src, inv)
        if not root or not X.accessible(player, root) or X.resolve(root, path) ~= src then return true end
    end
    local special = not KnoxNestedFloor.allowed(item) or item:getType() == "CandleLit"
        or item:getType() == "Lantern_HurricaneLit" or item:hasTag(ItemTag.LIT_LANTERN)
    if special and not key then return false end
    local car = player:getVehicle()
    local sq, door, seat, window = KnoxNestedFloor.exitSquare(player, car)
    if not sq or not KnoxNestedFloor.doorReach(player, sq) or not ISTransferAction:canDropOnFloor(sq, player) then
        return true
    end
    -- Vanilla has special handling for these. Don't intercept it.
    if special then return false end
    player:removeAttachedItem(item)
    local release
    local hand = player:isHandItem(item)
    local slot = player:isEquippedClothing(item) and player:getWornItems():getLocation(item)
    if hand then
        release = ISUnequipAction:new(player, item, 1, "drop")
    else
        -- Keep the game's choice of action and duration for worn items.
        local q = slot and ISTimedActionQueue.getTimedActionQueue(player)
        local at = q and #q.queue + 1
        ISInventoryPaneContextMenu.unequipItem(item, player:getPlayerNum())
        local u = q and q.queue[at]
        if u and getmetatable(u) == ISUnequipAction and u.item == item and u.character == player then release = u end
    end
    if release then
        release.knoxPrimary = player:getPrimaryHandItem() == item
        release.knoxSecondary = player:getSecondaryHandItem() == item
        release.knoxWorn = slot
        release.knoxBegin, release.knoxPerform = release.begin, release.perform
        release.begin, release.perform = beginRelease, finishRelease
        if hand then ISTimedActionQueue.add(release) end
    end
    ISInventoryPaneContextMenu.transferIfNeeded(player, item)
    local a = ISDropVehicleItemAction.new(KnoxDoorDrop, player, item, car, door, sq)
    a.Type = ISDropVehicleItemAction.Type
    a.panel, a.window, a.fromBag = door:getDoor(), window, src ~= inv
    a.spec = {car = car:getId(), key = car:getKeyId(), seat = seat, door = door:getId(), z = sq:getZ(),
        id = item:getID(), kind = item:getFullType()}
    if release then
        a.knoxRelease = release
        if slot then a.spec.worn = true end
        if release.knoxPrimary then a.spec.primary = true end
        if release.knoxSecondary then a.spec.secondary = true end
    end
    if key then
        local want = KnoxNet.accept("knoxP", {k = key, x = x, y = y, r = r})
        local stack = KnoxNet.accept("knoxS", item:getModData().knoxS)
        if want and stack ~= false then a.localDrop = {id = a.spec.id, kind = a.spec.kind, place = want, stack = stack} end
    end
    ISTimedActionQueue.add(a)
    return true
end

function X.localCarDrop(d, world)
    if Knox.forPlayer(0) then restore(d, world) end
end

if KnoxDoorDrop then
    function KnoxDoorDrop:start()
        ISDropVehicleItemAction.start(self)
        self.readyToDrop = true
        if isClient() and self.localDrop then watchDrop(self.character, self.localDrop) end
    end

    function KnoxDoorDrop:stop()
        self.readyToDrop = nil
        release(self.localDrop)
        ISDropVehicleItemAction.stop(self)
    end

    function KnoxDoorDrop:perform()
        if isClient() and self.localDrop then confirmed(self.localDrop) end
        ISDropVehicleItemAction.perform(self)
    end
end

local function atDoor(self, item)
    local p = self.character
    if not item or not self.callbackDoor or p ~= getSpecificPlayer(0) or p:isDead() or p:isAsleep() then return false end
    local sq, door, seat, window = KnoxNestedFloor.exitSquare(p, p:getVehicle())
    local world = item:getWorldItem()
    return X.accessible(p, self.fromRoot) and world and sq and world:getSquare() == sq and self.callbackDoor == door
        and self.callbackKey == p:getVehicle():getKeyId() and self.callbackPanel == door:getDoor()
        and self.callbackSeat == seat and self.callbackWindow == window and KnoxNestedFloor.doorReach(p, sq)
end

function X:start()
    group(self)
    if self.request.floor == "door" then
        if self.localDrop then
            self.localDrop.id, self.localDrop.kind = self.request.ids[1], self.request.kind
            watchDrop(self.character, self.localDrop)
        end
        if self.onCompleteFunc then
            local _, door, seat, window = KnoxNestedFloor.exitSquare(self.character, self.character:getVehicle())
            self.callbackDoor, self.callbackSeat, self.callbackWindow = door, seat, window
            if door then self.callbackKey, self.callbackPanel = self.character:getVehicle():getKeyId(), door:getDoor() end
        end
    end
    self.started = true
    Transfer.startActionAnim(self)
    local sound = Transfer.getTransferStartSoundName(self)
    if sound then self.character:getEmitter():playSound(sound) end
    self.loopSound = self.character:getEmitter():playSound("RummageInInventory")
    self.loopSoundNoTrigger = true
end

function X:update()
    local c = self.selectedContainer
    local obj = c and c:getParent()
    if obj and not self.character:isSittingOnFurniture() then self.character:faceThisObject(obj) end
    self.item:setJobDelta(self:getJobDelta())
    self.character:setMetabolicTarget(Metabolics.LightWork)
end

local function finish(self)
    Transfer.stopLoopingSound(self)
    self.item:setJobDelta(0)
    ISInventoryPage.renderDirty = true
end

function X:stop()
    release(self.localDrop)
    finish(self)
    ISBaseTimedAction.stop(self)
end

function X:perform()
    finish(self)
    table.remove(self.queueList, 1)
    local dest, arrived
    if self.request.floor and self.request.floor ~= "take" then
        dest = self.destContainer
        local d = self.localDrop
        if d and d.at then
            arrived = confirmed(d)
        else
            arrived = KnoxNestedFloor.arrived(self.character, self.request)
            if arrived and d then
                local md = arrived:getModData()
                md.knoxP, md.knoxS, md.knoxH = d.place, d.stack, nil
            end
        end
    else
        dest = X.resolve(self.toRoot, self.request.to)
        arrived = dest and dest:getItemWithID(self.request.ids[1])
    end
    if arrived then self.item, self.destContainer = arrived, dest end
    Transfer.playTransferCompleteSound(self, self.item)
    if instanceof(self.item, "Radio") then self.character:updateEquippedRadioFreq() end
    if self.onCompleteFunc and arrived and (self.request.floor ~= "door" or atDoor(self, arrived)) then
        local args = self.onCompleteArgs
        if self.request.floor ~= "take" then
            self.srcContainer = X.resolve(self.fromRoot, self.request.from) or self.srcContainer
        end
        if self.callbackFields then
            for i, field in pairs(self.callbackFields) do args[i] = self[field] end
        end
        self.onCompleteFunc(args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8])
    end
    ISBaseTimedAction.perform(self)
end

-- ReplaceInventoryItemInContainer sends the outer bag and its contents
-- together. Keep an open window or an equipment return on the same bag.
function X.trackBag(record, c, player)
    if not player or not c or not c:getContainingItem() then return end
    local inv = player:getInventory()
    local root, path, top = X.address(c, inv)
    if root and root ~= inv and #path > 0 then
        record.nestedRoot, record.nestedPath = root, path
        return top
    end
end

function X.trackWindow(w)
    local top = X.trackBag(w, w.item:getInventory(), w:player())
    if top and instanceof(w.nestedRoot:getParent(), "IsoDeadBody") then
        -- Add can replace the whole inventory without replacing this bag.
        -- Detached inner bags will still appear reachable through the old one.
        w.bodyBag, w.bodyInventory = top, top:getInventory()
    end
end

-- A preceding transfer may finish while the mouse is still held over a
-- different item. Keep the grab offset, rotation and selected quantity.
local function rebindTile(tile, c)
    if not c then return false end
    for i, old in ipairs(tile.items) do
        local item = c:getItemWithID(old:getID())
        if not item or item:getFullType() ~= old:getFullType() then return false end
        if tile.item == old then tile.item = item end
        tile.items[i] = item
    end
    return tile.item:getContainer() == c
end

local function rebindDrag(view, current)
    local drag = KnoxDrag
    if not drag or not drag.entity then return end
    if drag.source == view and not rebindTile(drag.entity, current) then drag.cancel() return end
    for _, extra in ipairs(drag.extras) do
        if extra.view == view and not rebindTile(extra.entity, current) then drag.cancel() return end
    end
end

-- Ctrl and box selections also use item instances as keys. Keep the
-- selection in other windows and discard only items that have gone.
local function selection(items, old, current)
    local changed
    for item in pairs(items) do
        if item:getContainer() == old then changed = true break end
    end
    if not changed then return items end
    local fresh = {}
    for item in pairs(items) do
        if item:getContainer() ~= old then
            fresh[item] = true
        elseif current then
            local now = current:getItemWithID(item:getID())
            if now and now:getFullType() == item:getFullType() then fresh[now] = true end
        end
    end
    return fresh
end

function X.refreshWindow(w, player)
    local current, top = X.resolve(w.nestedRoot, w.nestedPath)
    if current and not KnoxActions.isReachable(current, player) then current = nil end
    local old = w.view.container
    if current == old then return false end
    rebindDrag(w.view, current)
    if KnoxSelect then
        KnoxSelect.items = selection(KnoxSelect.items, old, current)
        local band = KnoxSelect.band
        if band and band.base then band.base = selection(band.base, old, current) end
    end
    if not current then return false end
    KnoxGrid.rebindNested(old, current)
    KnoxGrid.liveGrids[old] = nil
    w.item, w.view.container = current:getContainingItem(), current
    if w.bodyBag then w.bodyBag, w.bodyInventory = top, top:getInventory() end
    w.view:rebuild()
    w:markAllDirty()
    return true
end
