-- Author, 2026-12-30. A B42 SyncIsoObject from a client replaces the whole
-- stove and restarts its timer. Send just the chosen control to the server.
-- Its ordinary IsoStove sync still updates everyone, including vanilla UI.
require "Knox/KnoxCommandOrder"

KnoxStove = KnoxStove or {}
local S = KnoxStove

local function integer(v)
    return type(v) == "number" and v >= -2147483648 and v <= 2147483647 and v == math.floor(v)
end

function S.canUse(player, sq)
    if not sq or player:isDead() or player:isAsleep() or player:getVehicle() then return false end
    local here = player:getCurrentSquare()
    -- B42 checks adjacency, same floor, doors, walls and windows here.
    return here and here:canReachTo(sq)
        and (not (isClient() or isServer()) or SafeHouse.isSafehouseAllowInteract(sq, player))
end

-- Only B42 dial stops. The server has no UI or KnoxTheme.
local stove = {0, 1, 2, 3, 4, 5, 10, 15, 20, 25, 30, 40, 50, 60, 90, 120}
local microwave = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 30, 45, 60}
local function validTime(v, micro)
    if not integer(v) then return false end
    for _, minutes in ipairs(micro and microwave or stove) do
        if v == minutes * 60 then return true end
    end
    return false
end

local function validTemp(v, micro)
    if not integer(v) then return false end
    if micro then return v >= 50 and v <= 130 and (v - 50) % 20 == 0 end
    return v >= 0 and v <= 300 and v % 50 == 0
end

-- A second click can be in flight while the first one re-anchors the clock
-- or Toggle supplies B42's first-use defaults. Only accept that exact chain
-- from the same window and player, for as long as its result still stands.
-- No player, square, item or incoming table is retained.
local recent = {}
local function remember(q, oven, temp, timer, now, r)
    r = r or {x = q.x, y = q.y, z = q.z, index = q.index, sprite = q.sprite}
    r.at, r.n, r.on = now, q.n, oven:Activated()
    r.field, r.anchor = q.field, q.wheel or q.n
    r.temp, r.time = oven:getMaxTemperature(), oven:getTimer()
    if q.field == "temp" then r.oldTemp = nil
    elseif r.temp ~= temp then r.oldTemp = temp end
    if q.field == "time" then r.oldTimes = nil
    elseif r.time ~= timer then
        r.oldTimes = r.oldTimes or {}
        r.oldTimes[timer] = true
    end
    return r
end

local function target(player, q)
    local here = player:getCurrentSquare()
    if not here or q.z ~= here:getZ() or math.abs(q.x - here:getX()) > 1
            or math.abs(q.y - here:getY()) > 1 then return end
    local sq = getCell():getGridSquare(q.x, q.y, q.z)
    if not S.canUse(player, sq) then return end
    local objects = sq:getObjects()
    if q.index >= objects:size() then return end
    local oven = objects:get(q.index)
    if not oven or not instanceof(oven, "IsoStove") or oven:getObjectIndex() ~= q.index
            or not oven:getContainer() or oven:isBroken() or oven:isMicrowave() ~= q.micro
            or (oven:getSpriteName() or "") ~= q.sprite then return end
    return oven
end

local function apply(player, q, now, r, previous)
    local oven = target(player, q)
    if not oven or oven:Activated() ~= q.on then return end
    local temp, timer = oven:getMaxTemperature(), oven:getTimer()
    if r and (now - r.at >= 1500 or r.n ~= previous or r.x ~= q.x or r.y ~= q.y or r.z ~= q.z or r.index ~= q.index
            or r.sprite ~= q.sprite or r.on ~= q.on or r.temp ~= temp or r.time ~= timer) then r = nil end
    if q.field == "power" then
        if not oven:getContainer():isPowered() then return end
        oven:Toggle()
        return remember(q, oven, temp, timer, now, r)
    end
    local elapsed = q.on and timer > 0 and oven:isRunningFor() or 0
    if timer > 0 and elapsed >= timer then return end
    -- A later wheel stop can overtake earlier ones. Only bridge the gap
    -- while the same operator's exact result is still on the same dial.
    local turn = q.wheel and r and q.wheel == r.anchor and q.field == r.field
    if q.field == "temp" then
        if q.value == temp then return turn and remember(q, oven, temp, timer, now, r) or nil end
        if not turn and q.before ~= temp and not (r and r.oldTemp ~= nil and q.before == r.oldTemp) then return end
        -- syncIsoObject receives secondsTimer and calls setActivated even if
        -- already on. Anchor everyone to the server's *remaining* seconds.
        if elapsed > 0 then oven:setTimer(timer - elapsed) end
        oven:setMaxTemperature(q.value)
    elseif q.field == "time" then
        if q.value == timer and elapsed <= 0 then return turn and remember(q, oven, temp, timer, now, r) or nil end
        if not turn and q.before ~= timer and not (r and r.oldTimes and r.oldTimes[q.before]) then return end
        oven:setTimer(q.value)
        -- B42 updates a zeroed microwave to off next tick. Sending it as
        -- active would instead give connected clients another 60 seconds.
        if q.micro and q.on and q.value == 0 then
            oven:Toggle()
            return remember(q, oven, temp, timer, now, r)
        end
    else
        return
    end
    oven:sync()
    oven:syncSpriteGridObjects(false, true)
    return remember(q, oven, temp, timer, now, r)
end

local function valid(q)
    if type(q) ~= "table" or not integer(q.x) or not integer(q.y) or not integer(q.z) or not integer(q.index)
            or q.index < 0 or type(q.sprite) ~= "string" or #q.sprite > 256 or type(q.on) ~= "boolean"
            or type(q.micro) ~= "boolean" then return false end
    if q.field == "power" then return q.before == q.on and q.value == (not q.on) end
    if q.field == "temp" then return type(q.before) == "number" and validTemp(q.value, q.micro) end
    return q.field == "time" and integer(q.before) and validTime(q.value, q.micro)
end

local function copy(player, q)
    if not target(player, q) then return end
    return {x = q.x, y = q.y, z = q.z, index = q.index, sprite = q.sprite,
        micro = q.micro, on = q.on, field = q.field, before = q.before, value = q.value, switch = q.field == "power"}
end

function S.server(player, q)
    if not isServer() or not player or not valid(q) then return end
    if q.wheel ~= nil and (q.field == "power" or (q.micro and q.on and q.field == "time" and q.value == 0)) then return end
    KnoxCommandOrder.receive(recent, player, q, 1500, copy, apply, q.wheel)
end

return KnoxStove
