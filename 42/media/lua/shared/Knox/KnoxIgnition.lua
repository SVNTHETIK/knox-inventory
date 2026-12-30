-- Author, 2026-12-30. B42's server takes an ignition key only from the
-- driver's main inventory or a key ring there. Let B42 move a deeper key
-- before calling its dashboard. Its ignition commands take local effect
-- immediately, so check the server's copy before remembering or returning
-- the key. A missing reply never replays an action or creates an item.

require "Knox/KnoxNestedTransfer"

KnoxIgnition = KnoxIgnition or {}
local I = KnoxIgnition
local X = KnoxNestedTransfer
local WAIT = 5000

local function driving(p, v, id, key)
    return p and v and not p:isDead() and not p:isAsleep() and p:getVehicle() == v
        and v:getId() == id and v:getKeyId() == key and getVehicleById(id) == v
        and v:isDriver(p) and not v:isHotwired()
end

local function same(k, q)
    return k and instanceof(k, "Key") and k:getID() == q.id and k:getKeyId() == q.key
        and k:getFullType() == q.kind and not k:getIsCraftingConsumed()
end

local function matches(p, v, q)
    local inv = p:getInventory()
    local k = inv:getItemWithID(q.id)
    if q.put then return not k and v:isKeysInIgnition() and same(v:getCurrentKey(), q) end
    return not v:isKeysInIgnition() and same(k, q) and k:getContainer() == inv
end

local function number(n, lo, hi)
    -- Kahlua's runtime modulo truncates the quotient to int32. A real
    -- timestamp in milliseconds can exceed it by three orders of magnitude.
    return type(n) == "number" and n >= lo and n <= hi and n == math.floor(n)
end

-- B42 saves the server's copy of this character. Retain the origin on
-- that copy as well as on the driver, never on a vehicle another player
-- may take. A vehicle's live network ID changes across restarts.
local function remember(p, q, at)
    local md = p:getModData()
    local origins = md.knoxIgnitionOrigins
    if type(origins) ~= "table" then origins = {}; md.knoxIgnitionOrigins = origins end
    -- Old cars can be scrapped or taken by another player.
    local count, oldest, when = 0
    for id, o in pairs(origins) do
        count = count + 1
        local t = type(o) == "table" and tonumber(o.at) or 0
        if not when or t < when then oldest, when = id, t end
    end
    local id = tostring(q.id)
    if count >= 32 and not origins[id] then origins[oldest] = nil end
    local path = {}
    for i = 1, #q.path do path[i] = q.path[i] end
    origins[id] = {key=q.key, kind=q.kind, path=path, at=at}
end

local function saveOrigin(p, a)
    local inv = p:getInventory()
    local c = X.resolve(inv, a.path)
    if a.put then
        if not c or c == inv then return false end
        remember(p, a, getTimestampMs())
        return true
    end
    local origins = p:getModData().knoxIgnitionOrigins
    local id = tostring(a.id)
    local o = type(origins) == "table" and origins[id]
    if type(o) ~= "table" or o.key ~= a.key or o.kind ~= a.kind then return false end
    origins[id] = nil
    return c ~= nil and c ~= inv and c == X.resolve(inv, o.path)
end

-- Acknowledge only what the server already sees. No item or vehicle
-- mutation, no client-provided player, only a bounded bag path in the
-- driver's own inventory, re-resolved by the server before persistence.
function I.server(p, a)
    if type(a) ~= "table" or type(a.put) ~= "boolean" or not number(a.n, 1, 9007199254740991)
            or not number(a.veh, 0, 32767) or not number(a.id, -2147483648, 2147483647)
            or not number(a.key, -2147483648, 2147483647) or type(a.kind) ~= "string" or #a.kind > 180 then return end
    local v = p:getVehicle()
    local ok = driving(p, v, a.veh, a.key) and matches(p, v, a) and saveOrigin(p, a)
    sendServerCommand(p, "Knox", "ignition", {n=a.n, id=a.id, veh=a.veh, key=a.key, put=a.put, ok=ok == true})
end

-- Client ----------------------------------------------------------------------

local function usable(item)
    return not item:getIsCraftingConsumed() and not item:isHidden() and not (KnoxSearch and KnoxSearch.unseen(item))
end

local function deep(c, id, level)
    local items = c:getItems()
    local last = items:size() - 1
    -- Same priority as KnoxCarKey.find in solo: a loose key in this
    -- bag wins over a duplicate in a ring earlier in the list.
    if level > 0 then
        for i = 0, last do
            local item = items:get(i)
            if instanceof(item, "Key") and item:getKeyId() == id and item:getContainer() == c
                    and usable(item) and c:isRemoveItemAllowed(item) then return item end
        end
    end
    if level >= X.DEPTH then return end
    for i = 0, last do
        local item = items:get(i)
        if instanceof(item, "InventoryContainer") and item:getContainer() == c
                and usable(item) and c:isRemoveItemAllowed(item) then
            local inner = item:getInventory()
            if inner and inner ~= c then
                local k = deep(inner, id, level + 1)
                if k then return k end
            end
        end
    end
end

-- Only while hovering the ignition. Recheck everything on the actual click.
function I.hint(p, v)
    local t = getTimestampMs()
    if I.car ~= v or I.player ~= p or t >= (I.untilMs or 0) then
        I.car, I.player, I.untilMs = v, p, t + 100
        I.found = deep(p:getInventory(), v:getKeyId(), 0)
    end
    return I.found
end

local function clear(q)
    if I.pending == q then I.pending = nil end
end

function I.cancel(d)
    if I.pending and I.pending.d == d then I.pending = nil end
    I.car, I.player, I.found = nil, nil, nil
end

function I.expire(d, now, clicked)
    local q = I.pending
    if not q or q.d ~= d then return end
    if q.n then
        if now - q.at > WAIT then clear(q) end
    elseif q.action and (clicked or now >= (q.checkAt or 0)) then
        -- Clearing a queued, not-yet-started action doesn't call stop().
        q.checkAt = now + 250
        local list = ISTimedActionQueue.getTimedActionQueue(q.p).queue
        for i = 1, #list do if list[i] == q.action then return end end
        clear(q)
    end
end

local function live(q)
    local d = q.d
    return I.pending == q and d.shownAt and d.vehicle == q.v and d.character == q.p
        and driving(q.p, q.v, q.veh, q.key) and q.p:getInventory() == q.inv
        and X.resolve(q.inv, q.path) == q.bag
end

local function idle(v)
    return not v:isKeysInIgnition() and not v:isEngineRunning() and not v:isEngineStarted()
end

local function confirm(q)
    if not live(q) or not matches(q.p, q.v, q) then clear(q); return end
    q.at = getTimestampMs()
    I.last = math.max(q.at, (I.last or 0) + 1)
    q.n = I.last
    sendClientCommand(q.p, "Knox", "ignition",
        {n=q.n, veh=q.veh, key=q.key, id=q.id, kind=q.kind, put=q.put, path=q.path})
end

local function arrived(q)
    if I.pending ~= q or not q.action then return end
    q.action = nil
    if not q.put or not live(q) or not idle(q.v) then clear(q); return end
    -- ISInventoryTransferAction finishes only after isItemTransactionDone.
    -- Read the item which actually arrived. A different matching key might
    -- have appeared in a top-level key ring while the move was queued.
    local k = q.inv:getItemWithID(q.id)
    if not same(k, q) or k:getContainer() ~= q.inv or q.inv:haveThisKeyId(q.key) ~= k
            or not usable(k) or not q.inv:isRemoveItemAllowed(k) then clear(q); return end
    q.d:game("onClickKeys")
    confirm(q)
end

local function valid(a)
    local q = a.knoxIgnition
    if not live(q) or not idle(q.v) then return false end
    if not a.started and (a.srcContainer:getItemWithID(q.id) ~= a.item or not same(a.item, q)
            or not usable(a.item)) then return false end
    return a.knoxValid(a)
end

local function stop(a)
    clear(a.knoxIgnition)
    return a.knoxStop(a)
end

local function move(q, item, src, dest)
    if not live(q) or src == dest or not src:isRemoveItemAllowed(item)
            or not dest:isItemAllowed(item) or not dest:hasRoomFor(q.p, item) then clear(q); return end
    local a = ISInventoryTransferUtil.newInventoryTransferAction(q.p, item, src, dest)
    if not a or not a.setOnComplete then clear(q); return end
    q.action, q.at = a, getTimestampMs()
    a.knoxIgnition, a.knoxValid, a.knoxStop = q, a.isValid, a.stop
    a.isValid, a.stop = valid, stop
    a:setOnComplete(arrived, q)
    ISTimedActionQueue.add(a)
end

function I.reply(a)
    local q = I.pending
    if not q or not q.n or q.n ~= a.n or q.id ~= a.id or q.veh ~= a.veh
            or q.key ~= a.key or q.put ~= a.put then return end
    q.n = nil
    if a.ok ~= true or getTimestampMs() - q.at > WAIT or not live(q) or not matches(q.p, q.v, q) then
        clear(q)
    elseif q.put then
        remember(q.p, q, q.at)
        clear(q)
    else
        move(q, q.inv:getItemWithID(q.id), q.inv, q.bag)
    end
end

-- true means the click was handled here. Native pockets, rings, starting
-- and stopping the engine still use the game's own controls directly.
function I.click(d, right)
    I.expire(d, getTimestampMs(), true)
    local prev = I.pending
    if prev then
        if live(prev) then return true end
        clear(prev)
    end
    local p, v = d.character, d.vehicle
    if v:isHotwired() or v:isEngineRunning() or v:isEngineStarted() then return false end
    if not d.shownAt or not driving(p, v, v:getId(), v:getKeyId()) then return true end
    local inv, k, path, bag = p:getInventory()
    if right then
        k = v:getCurrentKey()
        if not k then return false end
        local origins = p:getModData().knoxIgnitionOrigins
        local id = tostring(k:getID())
        local o = type(origins) == "table" and origins[id]
        if type(o) ~= "table" or o.key ~= v:getKeyId() or k:getKeyId() ~= o.key or o.kind ~= k:getFullType() then return false end
        origins[id] = nil
        path, bag = o.path, X.resolve(inv, o.path)
        if not bag or bag == inv then return false end
    else
        if v:isKeysInIgnition() or inv:haveThisKeyId(v:getKeyId()) then return false end
        k = deep(inv, v:getKeyId(), 0)
        if not k then return false end
        bag = k:getContainer()
        local root
        root, path = X.address(bag, inv)
        if root ~= inv or bag == inv then return true end
    end
    local q = {d=d, p=p, v=v, veh=v:getId(), key=v:getKeyId(), id=k:getID(), kind=k:getFullType(),
        inv=inv, bag=bag, path=path, put=not right}
    I.pending = q
    if right then
        d:game("onClickKeys")
        confirm(q)
    else
        move(q, k, bag, inv)
    end
    return true
end

return KnoxIgnition
