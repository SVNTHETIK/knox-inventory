-- A bag inside furniture (Ryen, 2026-12-26). Keep the inventory action's
-- place in the queue, its callbacks, animation and sounds. The shared action
-- has a complete method, so B42 handles acknowledgement and cancellation.
require "Knox/KnoxNestedTransfer"
require "TimedActions/ISInventoryTransferAction"

local X = KnoxNestedTransfer
local Transfer = ISInventoryTransferAction

function X.route(player, src, dest)
    if not player or not src or not dest or src == dest or not isClient or not isClient()
            or not (src:getContainingItem() or dest:getContainingItem())
            or player ~= getSpecificPlayer(0)
            or not Knox or not Knox.forPlayer(player:getPlayerNum()) then return end
    local inv = player:getInventory()
    local a, from = X.address(src, inv)
    local b, to = X.address(dest, inv)
    if not a or not b or ((a == inv or #from == 0) and (b == inv or #to == 0)) then return end
    return a, from, b, to
end

function X.wrap(action)
    if not action.item or not action.queueList or getmetatable(action) ~= Transfer then return end
    local player, dest = action.character, action.destContainer
    local a, from, b, to = X.route(player, action.srcContainer, dest)
    if not a then return end
    action.fromRoot, action.toRoot = a, b
    action.request = {from = from, to = to, ids = {action.item:getID()}, kind = action.item:getFullType()}
    -- Preserve the drop even if a different player's snapshot replaces
    -- this copy between selecting the cell and the action reaching the front.
    local md = action.item:getModData()
    local want = md.knoxP and KnoxNet.accept("knoxP", md.knoxP)
    if want and want.k == KnoxGrid.containerKey(dest, player) then
        local stack = KnoxNet.accept("knoxS", md.knoxS)
        if stack ~= false then action.request.places = {{p = want, s = stack or "-"}} end
    end
    action.maxTime, action.loopedAction = -1, false
    setmetatable(action, X)
end

X.setAllowMissingItems = Transfer.setAllowMissingItems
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
    local src = X.resolve(self.fromRoot, req.from)
    local dest = X.resolve(self.toRoot, req.to)
    local item = src and src:getItemWithID(req.ids[1])
    if not item or not dest or item:getFullType() ~= req.kind or item:getContainer() ~= src
            or not X.accessible(self.character, self.fromRoot)
            or not X.accessible(self.character, self.toRoot) then return false end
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
    if self.onCompleteFunc or self.item:getWeight() >= 0.1005 or instanceof(self.item, "InventoryContainer") then return end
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
    local root = c == self.srcContainer and self.fromRoot or self.toRoot
    self.selectedContainer = root
    Transfer.doActionAnim(self, root)
end

function X:start()
    group(self)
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
    finish(self)
    ISBaseTimedAction.stop(self)
end

function X:perform()
    finish(self)
    table.remove(self.queueList, 1)
    local dest = X.resolve(self.toRoot, self.request.to)
    local arrived = dest and dest:getItemWithID(self.request.ids[1])
    if arrived then self.item, self.destContainer = arrived, dest end
    Transfer.playTransferCompleteSound(self, self.item)
    if instanceof(self.item, "Radio") then self.character:updateEquippedRadioFreq() end
    if self.onCompleteFunc and arrived then
        local args = self.onCompleteArgs
        self.srcContainer = X.resolve(self.fromRoot, self.request.from) or self.srcContainer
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
    local root, path = X.address(c, inv)
    if root and root ~= inv and #path > 0 then
        record.nestedRoot, record.nestedPath = root, path
    end
end

function X.trackWindow(w)
    X.trackBag(w, w.item:getInventory(), w:player())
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
    local current = X.resolve(w.nestedRoot, w.nestedPath)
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
    w.view:rebuild()
    w:markAllDirty()
    return true
end
