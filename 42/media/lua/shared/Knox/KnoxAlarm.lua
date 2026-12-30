-- Author, 2026-12-30. B42's alarm packets address a loose world item or
-- a clock directly in the player's pockets. Keep a clock in its bag or
-- cupboard and let the server set it there, without taking it out first.
require "TimedActions/ISBaseTimedAction"
require "Knox/KnoxNestedTransfer"

KnoxAlarm = KnoxAlarm or ISBaseTimedAction:derive("KnoxAlarm")
local A, X = KnoxAlarm, KnoxNestedTransfer
A.__index = A

-- These names also tell NetTimedAction which fields to send.
function A:new(character, root, request)
    local o = ISBaseTimedAction.new(self, character)
    o.root, o.request = root, request
    return o
end

function A.onGround(player, item)
    return X.onGround(player, item)
end

-- Capture the exact path and the old setting when opening the dialog.
-- Another player may move the bag or change the alarm before we confirm.
function A.capture(player, alarm)
    local root, path = X.address(alarm:getContainer(), player:getInventory())
    if not root then return end
    return A:new(player, root, {path = path, id = alarm:getID(), kind = alarm:getFullType(),
        oldHour = alarm:getHour(), oldMinute = alarm:getMinute(), oldOn = alarm:isAlarmSet()})
end

local function integer(v, lo, hi)
    return type(v) == "number" and v >= lo and v <= hi and v == math.floor(v)
end

local function check(self)
    local player, root, r = self.character, self.root, self.request
    if not player or not instanceof(player, "IsoPlayer") or player:isDead() or player:isAsleep()
            or (isServer() and getPlayerByOnlineID(player:getOnlineID()) ~= player)
            or type(r) ~= "table" or not integer(r.id, -2147483648, 2147483647)
            or type(r.on) ~= "boolean" or not integer(r.hour, 0, 23)
            or not integer(r.minute, 0, 59) or r.minute % 10 ~= 0 then return end
    local obj = X.owner(player, root)
    if not obj then return end
    local c, top = X.resolve(root, r.path)
    if not c or c == player:getInventory() then return end
    local a = c:getItemWithID(r.id)
    if not a or a:getContainer() ~= c or a:getWorldItem() or a:getFullType() ~= r.kind
            or not (instanceof(a, "AlarmClock") or instanceof(a, "AlarmClockClothing"))
            or not c:isRemoveItemAllowed(a) or a:getIsCraftingConsumed()
            or a:getHour() ~= r.oldHour or a:getMinute() ~= r.oldMinute or a:isAlarmSet() ~= r.oldOn then return end
    return a, c, top, obj
end

function A:isValid()
    -- The replacement packet can arrive just before the Done packet.
    return self.started or check(self) ~= nil
end

function A:start() self.started = true end

function A:getDuration()
    if not isServer() then return -1 end
    self.checked = check(self)
    return 1
end

function A:serverStop() self.checked = nil end

function A:complete()
    local before = self.checked
    self.checked = nil
    if not before or not isServer() then return false end
    local alarm, c, top, obj = check(self)
    if alarm ~= before then return false end
    local r = self.request
    alarm:setAlarmSet(r.on)
    alarm:setHour(r.hour)
    alarm:setMinute(r.minute)
    if obj == self.character then
        -- Carried bags have their own network address. Do not replace a
        -- worn backpack or invalidate its other contents.
        sendReplaceItemInContainer(c, alarm, alarm)
    else
        -- Replacing a watch on a body takes it off. Publish the equipped
        -- item in place, or the whole outer bag for a nested clock.
        X.publish(self.root, top or alarm, obj)
    end
    return true
end

return A
