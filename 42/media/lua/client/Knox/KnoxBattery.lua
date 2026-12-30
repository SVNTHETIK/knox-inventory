-- The author's quick items, 2026-12-30. Keep B42's transfers, actions,
-- sounds and server authority. Resolve both inputs when the action is due:
-- in MP a transfer can replace the Lua object but must preserve the ID.
require "TimedActions/ISDeviceBatteryAction"
require "TimedActions/ISQueueActionsAction"
require "Knox/KnoxNestedTransfer"

KnoxBattery = KnoxBattery or {}
local B = KnoxBattery
local WAIT_MS = 20000

-- The quick pickers only offer accessible items. Check every containing
-- bag again on release, since even an intact bag may have changed hands.
function B.usable(c, it)
    return not it:isHidden() and not it:getIsCraftingConsumed() and c:isRemoveItemAllowed(it)
        and not (KnoxGrid and KnoxGrid.pending and KnoxGrid.pending[it])
        and not (KnoxSearch and KnoxSearch.unseen(it))
end

function B.available(player, it, world)
    local inv = player:getInventory()
    for _ = 0, 12 do
        local c = it and it:getContainer()
        if not c or not B.usable(c, it) then return false end
        if world and it:getWorldItem() then return KnoxNestedTransfer.onGround(player, it) ~= nil end
        if not c:contains(it) then return false end
        if c == inv then return true end
        it = c:getContainingItem()
        if not it then return world and KnoxNestedTransfer.accessible(player, c) or false end
        if not instanceof(it, "InventoryContainer") or it:getInventory() ~= c then return false end
    end
    return false
end

-- Iterate the actual bag contents once. On click, available checks the
-- selected item's current membership and every ancestor again.
function B.collect(c, depth, out, test, a, b)
    local items = c:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local candidate = test(a, b, it)
        local bag = depth < 12 and instanceof(it, "InventoryContainer")
        if (candidate or bag) and B.usable(c, it) then
            if candidate then out[#out + 1] = it end
            local inner = bag and it:getInventory()
            if inner and inner ~= c then B.collect(inner, depth + 1, out, test, a, b) end
        end
    end
end

function B.cell(player, it, world)
    return it and instanceof(it, "DrainableComboItem") and it:getFullType() == "Base.Battery"
        and B.available(player, it, world)
end

local function status(it, out)
    local has, power
    if instanceof(it, "Radio") then
        local d = it:getDeviceData()
        if not d or not d:getIsBatteryPowered() then return nil end
        has, power = d:getHasBattery(), d:getPower()
    elseif not it:IsDrainable() then
        return nil, true
    elseif it:isTorchCone() and instanceof(it, "DrainableComboItem")
            and (it:hasTag(ItemTag.FLASHLIGHT) or it:hasTag(ItemTag.USES_BATTERY)) then
        power = it:getCurrentUsesFloat() or 0
        has = power > 0
    else
        return nil
    end
    out = out or {}
    out.has, out.power = has, power
    return out
end

function B.state(it, out)
    local ok, b, ordinary = pcall(status, it, out)
    if ok then return b, ordinary end
end

-- Both B42 recipes are in-hand crafts. The character may have several
-- lights and many batteries. Never let a failed manual selection fall
-- through to automatic crafting with different ingredients.
local function craft(p, item, cell)
    local recipe = getScriptManager():getCraftRecipe(cell and "InsertBattery" or "RemoveBattery")
    if not recipe or not HandcraftLogic or not ISEntityUI then return end
    local logic = HandcraftLogic.new(p, nil, nil)
    local containers = ArrayList.new()
    containers:add(p:getInventory())
    logic:setContainers(containers)
    logic:setRecipe(recipe)
    logic:setManualSelectInputs(true)
    logic:clearManualInputs()
    local inputs = recipe:getInputs()
    if inputs:size() ~= (cell and 2 or 1) then return end
    local light, battery
    for i = 0, inputs:size() - 1 do
        local input = inputs:get(i)
        if input:getResourceType() ~= ResourceType.Item then return end
        local list = ArrayList.new()
        if not light and input:canUseItem(item, p) then
            list:add(item)
            light = true
        elseif cell and not battery and input:canUseItem(cell, p) then
            list:add(cell)
            battery = true
        else
            return
        end
        if not logic:setManualInputsFor(input, list) then return end
    end
    if not logic:canPerformCurrentRecipe() then return end
    return ISEntityUI.HandcraftStart(p, logic, false, false)
end

local function live(q)
    return getSpecificPlayer(q.slot) == q.p and not q.p:isDead() and q.p:getInventory() == q.inv
        and (not q.deadline or getTimestampMs() < q.deadline)
end

local function main(q, id, kind)
    local it = q.inv:getItemWithID(id)
    if it and it:getContainer() == q.inv and it:getFullType() == kind and B.usable(q.inv, it) then return it end
end

-- A world radio is addressed by square in B42. Do not send an action for
-- a replacement object or for a different radio on the same square.
local function resolve(q)
    if not live(q) then return end
    local item, has
    if q.square then
        item = q.device
        local data = item:getDeviceData()
        if item:getSquare() ~= q.square or item:getObjectIndex() < 0 or data ~= q.data
                or q.square:getDeviceData() ~= data or not data:getIsBatteryPowered()
                or not KnoxNestedTransfer.reachable(q.p, q.square) then return end
        has = data:getHasBattery()
    else
        item = main(q, q.id, q.kind)
        if not item then return end
        if q.held and q.p:getPrimaryHandItem() ~= item and q.p:getSecondaryHandItem() ~= item
                and q.p:getClothingItem_Back() ~= item then return end
        local b = B.state(item, q.state)
        if not b then return end
        has = b.has
    end
    local cell
    if q.cell then
        cell = main(q, q.cell, "Base.Battery")
        if not cell or not instanceof(cell, "DrainableComboItem") then return end
    end
    return item, cell, has
end

local function valid(a)
    local q = a.knoxBattery
    -- Server updates can reach the client before the action's Done.
    if q.mp and a:isStarted() then return live(q) end
    local item, cell, has = resolve(q)
    return item ~= nil and item == a.knoxDevice and cell == a.knoxCell and has == a.knoxRemove
        and a.knoxValid(a)
end

local function add(q, a)
    a.knoxBattery = q
    return ISTimedActionQueue.add(a) ~= nil
end

-- The wait is part of this player's queue. Stop, clear and death cancel
-- it together with the preceding action. No global OnTick or stale retry.
local function waitForEmpty(a)
    local item, _, has = resolve(a.knoxBattery)
    return item ~= nil and has == true
end

-- ISQueueActionsAction stops the whole queue if its callback adds no
-- actions. A stale selection must skip only its own optional insertion.
local function advance(a)
    a:beginAddingActions()
    a.addActionsFunction(a.character, unpack(a.args))
    a:endAddingActions()
    a:forceComplete()
end

-- B42.23 ItemStats can discard the last use when decoding the charge.
-- Watch the incoming count only for this character's manual insertion.
local function watch(item) knoxBatteryWatch(item, WAIT_MS) end
local function cancel(item) knoxBatteryWatch(item, 0) end
local function finish(item) knoxBatteryWatch(item, 2000) end

local function apply(player, q, second)
    local item, cell, has = resolve(q)
    if not item or (second and has) or (not second and has ~= q.has) then return false end
    local action
    local insert = not has and cell or nil
    if q.radio then
        action = ISDeviceBatteryAction:new(player, has, insert, q.square or q.id)
        if not action.deviceData or action.deviceData ~= item:getDeviceData() then return false end
    else
        action = craft(player, item, insert)
        if not action then return false end
        if q.mp and insert and knoxBatteryWatch then
            action:setOnStart(watch, item)
            action:setOnCancel(cancel, item)
            action:setOnComplete(finish, item)
        end
    end
    if second then q.deadline = nil end
    action.knoxDevice, action.knoxCell, action.knoxRemove = item, cell, has
    action.knoxValid, action.isValid = action.isValid, valid
    if not add(q, action) then return false end
    if has and cell then
        q.deadline = getTimestampMs() + WAIT_MS
        local gate = ISQueueActionsAction:new(player, apply, q, true)
        gate.start, gate.waitToStart = advance, waitForEmpty
        return add(q, gate)
    end
    return true
end

local function transfer(q, item)
    local src = item:getContainer()
    if src == q.inv then return true end
    if not src then return false end
    local a = ISInventoryTransferUtil.newInventoryTransferAction(q.p, item, src, q.inv)
    return a and add(q, a)
end

function B.queue(player, item, remove, cell, win)
    if not player or not item or player:isDead() then return false end
    local q = {p = player, slot = player:getPlayerNum(), inv = player:getInventory(), mp = KnoxNet.mp()}
    if not live(q) or (win and (win.foldMs or win.device ~= item or not win:inReach())) then return false end
    if win and win.kind ~= "InventoryItem" then
        if win.kind ~= "IsoObject" then return false end
        q.square, q.data, q.device = item:getSquare(), item:getDeviceData(), item
        if not q.square or not q.data or not q.data:getIsBatteryPowered()
                or q.square:getDeviceData() ~= q.data then return false end
        q.radio, q.has = true, q.data:getHasBattery()
    else
        q.state = B.state(item)
        if not q.state or not B.available(player, item, true) then return false end
        q.id, q.kind, q.has, q.radio = item:getID(), item:getFullType(), q.state.has, instanceof(item, "Radio")
        q.held = win ~= nil
    end
    if remove then
        if not q.has or cell then return false end
    else
        if (win and q.has) or not B.cell(player, cell, win ~= nil) then return false end
        q.cell = cell:getID()
    end
    local queue = ISTimedActionQueue.getTimedActionQueue(player).queue
    for _, action in ipairs(queue) do
        local prev = action.knoxBattery
        if prev and ((q.id and q.id == prev.id) or (q.square and q.square == prev.square)
                or (q.cell and q.cell == prev.cell)) then return false end
    end
    if not q.square and not transfer(q, item) then return false end
    if cell and not transfer(q, cell) then return false end
    if win and not win:walkTo() then return false end
    if #queue == 0 then return apply(player, q, false) end
    local gate = ISQueueActionsAction:new(player, apply, q, false)
    gate.start = advance
    return add(q, gate)
end
