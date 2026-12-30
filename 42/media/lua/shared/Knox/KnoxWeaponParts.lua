-- Author, 2026-11-14: put a part on or take it off instantly, in place.
-- B42's syncHandWeaponFields and container notifications are server-only.
-- A client-side laser disappeared from the pistol on its next move (MP
-- audit, 2026-12-30). Send an intent, never a weapon or its statistics.
require "Knox/KnoxNestedTransfer"

KnoxWeaponParts = KnoxWeaponParts or {}
local W, X = KnoxWeaponParts, KnoxNestedTransfer
local EMPTY = {}

local function number(n, lo, hi)
    return type(n) == "number" and n >= lo and n <= hi and n == math.floor(n)
end

local function matches(item, r)
    return item and item:getID() == r.id and item:getFullType() == r.kind
end

local function describe(item)
    return {id = item:getID(), kind = item:getFullType()}
end

local function contained(c, item)
    return c and item:getContainer() == c and not item:getWorldItem()
        and c:getItemWithID(item:getID()) == item and c:isRemoveItemAllowed(item)
end

-- A window can outlive its contents. Recheck the whole path on both
-- clients and SP, so walking away never reports an accepted change.
local function checkedRoot(p, item)
    local c = item:getContainer()
    if not contained(c, item) then return end
    local root, path = X.address(c, p:getInventory())
    if root and X.owner(p, root) and X.resolve(root, path) == c then return root, path end
end

-- A gun on the ground is not in the temporary "floor" list on the server.
-- Elsewhere send the exact root, then direct child IDs as for transfers.
local function location(p, item)
    local r = describe(item)
    local world = item:getWorldItem()
    local sq
    if world then
        if not X.onGround(p, item) then return end
        r.loose, sq = true, world:getSquare()
    else
        local inv = p:getInventory()
        local root, path = checkedRoot(p, item)
        if not root then return end
        if #path > 0 then r.path = path end
        if root == inv then r.mine = true return r end
        local part = root:getVehiclePart()
        if part then
            r.vehicle, r.slot = part:getVehicle():getId(), part:getId()
            return r
        end
        local bag = root:getContainingItem()
        local owner = bag and bag:getWorldItem() or root:getParent()
        if not owner then return end
        sq = owner:getSquare()
        if bag then r.bag = bag:getID()
        elseif instanceof(owner, "IsoDeadBody") then r.body = owner:getObjectIDAsLong()
        else r.object, r.index = owner:getObjectIndex(), owner:getContainerIndex(root) end
    end
    if not sq then return end
    r.x, r.y, r.z = sq:getX(), sq:getY(), sq:getZ()
    return r
end

local function address(p, r)
    if r.mine == true then return p:getInventory() end
    if r.vehicle then
        if not number(r.vehicle, -32768, 32767) or type(r.slot) ~= "string" or #r.slot > 128 then return end
        local v = getVehicleById(r.vehicle)
        local part = v and v:getPartById(r.slot)
        if part then return part:getItemContainer() end
        return
    end
    local here = p:getCurrentSquare()
    if not here or not number(r.x, here:getX() - 1, here:getX() + 1)
            or not number(r.y, here:getY() - 1, here:getY() + 1) or r.z ~= here:getZ() then return end
    local sq = getCell():getGridSquare(r.x, r.y, r.z)
    if not sq then return end
    if r.loose == true or r.bag then
        local list = sq:getWorldObjects()
        for i = 0, list:size() - 1 do
            local world = list:get(i)
            local it = world:getItem()
            if it and it:getWorldItem() == world then
                if r.loose == true and matches(it, r) and X.onGround(p, it) then return nil, world end
                if r.bag == it:getID() and instanceof(it, "InventoryContainer") then return it:getInventory() end
            end
        end
    elseif r.body then
        local list = sq:getDeadBodys()
        for i = 0, list:size() - 1 do
            local body = list:get(i)
            if body:getObjectIDAsLong() == r.body then return body:getContainer() end
        end
    else
        local list = sq:getObjects()
        if not number(r.object, 0, list:size() - 1) then return end
        local obj = list:get(r.object)
        if number(r.index, 0, obj:getContainerCount() - 1) then return obj:getContainerByIndex(r.index) end
    end
end

local function resolve(p, r)
    if type(r) ~= "table" or not number(r.id, -2147483648, 2147483647) then return end
    local root, world = address(p, r)
    if world then return {item = world:getItem(), world = world} end
    local owner = root and X.owner(p, root)
    if not owner then return end
    local c, top = X.resolve(root, r.path or EMPTY)
    local item = c and c:getItemWithID(r.id)
    if not matches(item, r) or not contained(c, item) then return end
    return {item = item, c = c, root = root, owner = owner, top = root ~= p:getInventory() and top or nil}
end

local function current(p, item)
    if item:getWorldItem() then return X.onGround(p, item) ~= nil end
    local root = checkedRoot(p, item)
    return root ~= nil, root
end

local function weigh(root)
    local part = root and root:getVehiclePart()
    if part then part:setContainerContentAmount(root:getCapacityWeight()) end
end

local function allowed(p, gun, part, off)
    if not instanceof(gun, "HandWeapon") or not instanceof(part, "WeaponPart")
            or gun:isHidden() or gun:getIsCraftingConsumed() or part:getIsCraftingConsumed() then return false end
    local fitted = gun:getWeaponPart(part:getPartType())
    if off then return fitted == part and part:canDetach(p, gun) end
    return not fitted and not gun:isBroken() and not part:isHidden() and part:canAttach(p, gun)
end

-- A dedicated server may have no Java hooks. In B42.23 load keeps the
-- choke but loses its spread. Detach then subtracts a modifier that wasn't
-- applied. Recognize only that exact vanilla starting value (audit, 30 Dec).
local function unloadedChoke(gun, part)
    local choke = part:getFullType()
    if choke ~= "Base.ChokeTubeFull" and choke ~= "Base.ChokeTubeImproved" then return end
    local kind = gun:getFullType()
    if kind ~= "Base.Shotgun" and kind ~= "Base.DoubleBarrelShotgun" then return end
    if gun:getModID() ~= "pz-vanilla" or part:getModID() ~= "pz-vanilla" then return end
    local script = gun:getScriptItem()
    local base = script and script.getProjectileSpread and script:getProjectileSpread()
    -- B42.23 doesn't expose Item.projectileSpread to Lua. Use the script
    -- floats as a fallback, avoiding InstanceItem (RNG and creation hooks).
    if not base then base = kind == "Base.Shotgun" and 1 or 0.6000000238418579 end
    if gun:getProjectileSpread() ~= base or part:getSpreadModifier() >= 0 then return end
    local parts = gun:getAllWeaponParts()
    for i = 0, parts:size() - 1 do
        local other = parts:get(i)
        if other ~= part and other:getSpreadModifier() ~= 0 then return end
    end
    return base
end

local function restoreSpread(gun, part, base)
    if base and math.abs(gun:getProjectileSpread() + part:getSpreadModifier() - base) < 0.0000001 then
        gun:setProjectileSpread(base)
    end
end

local function change(p, gun, part, off)
    local inv = p:getInventory()
    if off then
        -- A stale part cell (double click, replacement from another player)
        -- must never manufacture a second loose copy.
        if inv:getItemWithIDRecursiv(part:getID()) then return false end
        local base = unloadedChoke(gun, part)
        gun:detachWeaponPart(p, part)
        if gun:getWeaponPart(part:getPartType()) then return false end
        if inv:AddItem(part) ~= part then
            gun:attachWeaponPart(p, part)
            return false
        end
        restoreSpread(gun, part, base)
    else
        local c, world = part:getContainer(), part:getWorldItem()
        if world then
            if not X.onGround(p, part) then return false end
        elseif not c or c:getItemWithID(part:getID()) ~= part or not c:isRemoveItemAllowed(part) then return false end
        gun:attachWeaponPart(p, part)
        if gun:getWeaponPart(part:getPartType()) ~= part then return false end
        if world then
            local sq = world:getSquare()
            DesignationZoneAnimal.removeItemFromGround(world)
            sq:transmitRemoveItemFromSquare(world)
            sq:removeWorldObject(world)
            part:setWorldItem(nil)
        end
        if c then
            c:Remove(part)
            if c:getItemWithID(part:getID()) == part then
                gun:detachWeaponPart(p, part)
                return false
            end
        end
        if p:getPrimaryHandItem() == part then p:setPrimaryHandItem(nil) end
        if p:getSecondaryHandItem() == part then p:setSecondaryHandItem(nil) end
    end
    return true
end

local function publishGun(p, g)
    if g.world then
        g.world:sendObjectChange(IsoObjectChange.SWAP_ITEM)
    elseif g.owner == p then
        syncHandWeaponFields(p, g.item)
    else
        -- Use B42's recipient list for the loaded area, not the one-cell
        -- reach check for the actor. Preserve a gun held by the body.
        X.publish(g.root, g.top or g.item, g.owner)
    end
end

function W.server(p, a)
    if not isServer() or not p or p:isDead() or p:isAsleep() or getPlayerByOnlineID(p:getOnlineID()) ~= p
            or type(a) ~= "table" or type(a.off) ~= "boolean" or type(a.part) ~= "table" then return false end
    local g = resolve(p, a.gun)
    if not g or not instanceof(g.item, "HandWeapon") then return false end
    local part, src
    if a.off then
        local fitted = g.item:getAllWeaponParts()
        for i = 0, fitted:size() - 1 do
            local it = fitted:get(i)
            if matches(it, a.part) then part = it break end
        end
    else
        src = resolve(p, a.part)
        part = src and src.item
    end
    if not part then return false end
    local ok, can = pcall(allowed, p, g.item, part, a.off)
    if not ok or not can or not change(p, g.item, part, a.off) then return false end
    if src and not src.world then
        if src.top then
            if src.top ~= g.top then X.publish(src.root, src.top, src.owner) end
        else
            sendRemoveItemFromContainer(src.c, part)
            if src.owner ~= p then src.owner:flagForHotSave() end
        end
    end
    publishGun(p, g)
    if a.off then sendAddItemToContainer(p:getInventory(), part) end
    if g.root then X.vehicleWeight(g.root, g.owner) end
    if src and src.root and src.root ~= g.root then X.vehicleWeight(src.root, src.owner) end
    sendServerCommand(p, "Knox", "weaponPart", {id = g.item:getID()})
    return true
end

function W.request(p, gun, part, off)
    if not p or not gun or not part or p:isDead() or p:isAsleep() then return false end
    local ok, can = pcall(allowed, p, gun, part, off)
    if not ok or not can then return false end
    if isClient() then
        local weapon = location(p, gun)
        local source = off and describe(part) or location(p, part)
        if not weapon or not source then return false end
        sendClientCommand(p, "Knox", "weaponPart", {gun = weapon, part = source, off = off})
        return true
    end
    local valid, weapon = current(p, gun)
    if not valid then return false end
    local source
    if not off then
        valid, source = current(p, part)
        if not valid then return false end
    end
    if not change(p, gun, part, off) then return false end
    weigh(weapon)
    if source ~= weapon then weigh(source) end
    return true
end

-- The vanilla context menu runs its own timed action on the dedicated
-- server. A removal there after loading used to leave +0.4 even for the
-- next installation through Knox (author's MP audit, 2026-12-30).
if isServer and isServer() then
    if not ISRemoveWeaponUpgrade then require "TimedActions/ISRemoveWeaponUpgrade" end
    local remove = ISRemoveWeaponUpgrade
    if remove and remove.complete then
        -- Keep the original result, including other mods' extra returns.
        local function finished(inv, gun, part, base, modifier, ...)
            local success = ...
            if success == true and gun:getContainer() == inv and inv:getItemWithID(gun:getID()) == gun
                    and not gun:getWeaponPart("Canon") and part:getContainer() == inv
                    and inv:getItemWithID(part:getID()) == part and part:getSpreadModifier() == modifier then
                restoreSpread(gun, part, base)
            end
            return ...
        end

        -- Refresh the helper on a script reload without nesting wrappers
        -- or replacing another mod's later hook.
        if not rawget(remove, "knoxCheckChoke") then
            local complete = remove.complete
            remove.complete = function(self, ...)
                if self.partType ~= "Canon" or not isServer() then return complete(self, ...) end
                return remove.knoxCheckChoke(complete, self, ...)
            end
        end
        remove.knoxCheckChoke = function(complete, self, ...)
            local gun, actor = self.weapon, self.character
            if self.Type == "ISRemoveWeaponUpgrade" and gun and actor and instanceof(gun, "HandWeapon")
                    and instanceof(actor, "IsoPlayer") then
                local inv, part = actor:getInventory(), gun:getWeaponPart("Canon")
                if part and gun:getContainer() == inv and inv:getItemWithID(gun:getID()) == gun
                        and not inv:getItemWithID(part:getID()) then
                    local base = unloadedChoke(gun, part)
                    if base then
                        return finished(inv, gun, part, base, part:getSpreadModifier(), complete(self, ...))
                    end
                end
            end
            return complete(self, ...)
        end
    end
end

return W
