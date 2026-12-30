-- What the character knows of a magazine (the author, 2026-10-31): how many rounds are
-- in a magazine is not shown; a spare one becomes known once it has been in the gun,
-- loaded or unloaded - by any way, the game's menus too. A flag in the magazine's mod
-- data, so it lasts with the save and goes with the magazine; one that is found is
-- not known.
--
-- A magazine taken out of a gun is a new item (ISEjectMagazine:unloadAmmo): it is known
-- as it is made, before the game sends it to the client. In a game with others the
-- actions' rounds are moved on the server, which keeps the flag and sends it round.

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISEjectMagazine"
require "TimedActions/ISInsertMagazine"
require "TimedActions/ISLoadBulletsInMagazine"
require "TimedActions/ISUnloadBulletsFromMagazine"

KnoxMagKnown = KnoxMagKnown or {}
local K = KnoxMagKnown

-- Numbers of rounds hidden from magazines and guns (set by KnoxRMenu at the game's start:
-- the menu on R is the way to see them, so with it off all is as in the game).
K.hide = K.hide or false   -- keep the current R menu setting on DEV reload

--- Does the character know how many rounds this magazine has?
function K.is(mag)
    return mag:hasModData() and mag:getModData().knoxMag == true
end

--- It is known from now on.
function K.mark(mag, player)
    local md = mag:getModData()
    if md.knoxMag == true then return end
    md.knoxMag = true
    -- Only the owner can look up a carried magazine. A nearby character
    -- need not even have the containing bag (MP audit, 2026-12-30).
    if player and isServer() and mag:getOutermostContainer() == player:getInventory() then
        sendServerCommand(player, "Knox", "magKnown", {id = mag:getID(), kind = mag:getFullType()})
    end
end

-- Author, 2026-12-30. B42 destroys a magazine on insertion and issues a
-- different item on ejection. Remember a destination only for the magazine
-- the game actually took, never when the action was just put in the queue.
local function validId(id)
    return type(id) == "number" and id >= -2147483648 and id <= 2147483647 and id == math.floor(id)
end

function K.confirm(player, args)
    if not player or player:isDead() or not validId(args.id) or type(args.kind) ~= "string" then return end
    local mag = player:getInventory():getItemWithIDRecursiv(args.id)
    if mag and mag:getFullType() == args.kind then K.mark(mag) end
end

-- A hint after a successful insert. The server independently checks the
-- weapon, the consumed magazine ID and the bag in the sender's inventory.
-- A delayed packet after a swap cannot change the next magazine's home.
function K.serverBag(player, a)
    if type(a) ~= "table" or not validId(a.gun) or not validId(a.mag) or not validId(a.bag)
            or not player or player:isDead() then return end
    local gun = player:getPrimaryHandItem()
    if not gun or not instanceof(gun, "HandWeapon") or gun:getID() ~= a.gun
            or not gun:isContainsClip() or not gun:hasModData() then return end
    local md = gun:getModData()
    if md.knoxMagIn ~= a.mag then return end
    local inv = player:getInventory()
    local bag = inv:getItemWithIDRecursiv(a.bag)
    if not bag or not instanceof(bag, "InventoryContainer") or bag:getOutermostContainer() ~= inv then return end
    md.knoxMagIn, md.knoxMagFrom = nil, a.bag
end

local function ejected(player, gun, mag)
    if not player or not mag or mag:getContainer() ~= player:getInventory() or gun:isContainsClip() then return end
    local md = gun:getModData()
    local from = md.knoxMagFrom
    md.knoxMagIn, md.knoxMagFrom = nil, nil
    if isServer() then
        sendServerCommand(player, "Knox", "magOut", {id = mag:getID(), kind = mag:getFullType(), bag = from})
    elseif KnoxLoad and KnoxLoad.magOut then
        KnoxLoad.magOut(player, mag, from)
    end
end

-- (only once: the Lua reloaded, the actions would be wrapped twice)
if not K.hooked then
    K.hooked = true

    local loadAmmo = ISInsertMagazine and ISInsertMagazine.loadAmmo
    if loadAmmo then
        function ISInsertMagazine:loadAmmo(...)
            local gun, mag = self.gun, self.magazine
            local r = loadAmmo(self, ...)
            if gun and mag and gun:isContainsClip() then
                local md = gun:getModData()
                md.knoxMagFrom = self.knoxMagFrom
                md.knoxMagIn = isServer() and mag:getID() or nil
            end
            return r
        end
    end

    -- the game makes the new magazine and sends it in one go: the item it asks for is
    -- marked as it is made
    local unloadAmmo = ISEjectMagazine.unloadAmmo
    function ISEjectMagazine:unloadAmmo(...)
        local gun = self.gun
        local kind = gun and gun.getMagazineType and gun:getMagazineType()
        if not kind then return unloadAmmo(self, ...) end
        local make, made = instanceItem
        _G.instanceItem = function(ft, ...)
            local it = make(ft, ...)
            if it and ft == kind then
                K.mark(it)
                made = it
            end
            return it
        end
        local ok, result = pcall(unloadAmmo, self, ...)
        _G.instanceItem = make
        if ok then
            ejected(self.character, gun, made)
            return result
        end
        print("[Knox] taking a magazine out: " .. tostring(result))
    end

    local function markOn(cls, round)
        local animEvent = cls.animEvent
        function cls:animEvent(event, parameter, ...)
            local mag = event == round and self.magazine
            local before = mag and mag:getCurrentAmmoCount()
            local result = animEvent(self, event, parameter, ...)
            -- B42 can ignore a repeated or late animation event. In MP
            -- only the server moves the round and syncs the flag (2026-12-30).
            if mag and mag:getCurrentAmmoCount() ~= before then K.mark(mag, self.character) end
            return result
        end
    end
    markOn(ISLoadBulletsInMagazine, "InsertBullet")
    markOn(ISUnloadBulletsFromMagazine, "RemoveBullet")

    -- (an empty one is unloaded at once, with no round to come out: known just the same.
    -- One with rounds only from the first round out - begun and stopped at once, it tells
    -- nothing; QA 2026-10-31)
    local start = ISUnloadBulletsFromMagazine.start
    function ISUnloadBulletsFromMagazine:start()
        local r = start(self)
        local mag = self.magazine
        if mag and mag:getCurrentAmmoCount() == 0 then K.mark(mag, self.character) end
        return r
    end
    -- (in a game with others start() is the client's: the flag set there is the client's alone,
    -- and an empty one was found out again after a reload. The server starts it too, and it sends
    -- the flag round - QA, 2026-11-04)
    local serverStart = ISUnloadBulletsFromMagazine.serverStart
    if serverStart then
        function ISUnloadBulletsFromMagazine:serverStart()
            local mag = self.magazine
            if mag and mag:getCurrentAmmoCount() == 0 then K.mark(mag, self.character) end
            return serverStart(self)
        end
    end
end

return KnoxMagKnown
