-- Fit a sight, hand the gun to another survivor and remove the sight.
-- B42 saves the part with the weapon, including its original bag's cell.
local H, N, W = KnoxHome, KnoxNet, KnoxWeaponParts
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
KnoxTheme.on = function() return true end
KnoxTheme.switch = KnoxTheme.on
-- Capture the wakeup before the first H.note (home_actions.lua).
Events.OnTick = {Add = function(f) homeTick = f end, Remove = function(f) if f == homeTick then homeTick = nil end end}
KnoxFootprint.get = function() return 1, 1 end
KnoxEquip.wearLoc = function() return "" end
local bagId, gunId, partId = 55000, 55001, 55002
local key = "i" .. tostring(bagId)
local function held(bag)
    local cells = H.heldIn({key = key, container = bag:getInventory()}, owner)
    for _, cell in ipairs(cells or {}) do if cell.item:getID() == partId then return true end end
    return false
end
local message, ack
sendClientCommand = function(p, module, command, args)
    check(p == owner and module == "Knox" and not message, "request sender")
    message = {cmd = command, args = wireCommand(args)}
end
sendServerCommand = function(p, module, command, args)
    check(module == "Knox" and command == "weaponPart" and args.id == gunId, "weapon ack")
    ack = p
end
local function send(who, kind)
    useWorld("S")
    check(message and message.cmd == kind, "missing " .. kind)
    N.onClientCommand("Knox", kind, who, message.args)
    message = nil
end
local function fit(role, who, off)
    useWorld(role)
    local inv = owner:getInventory()
    local gun = inv:getItemWithID(gunId)
    local part = off and gun:getWeaponPart("Scope") or inv:getItemWithID(partId)
    check(part and part:getID() == partId and W.request(owner, gun, part, off), "request from owner")
    ack = nil
    send(who, "weaponPart")
    check(ack == who and deliver() == 2, "one weapon and one part packet")
    useWorld(role)
    check(gun:getWeaponPart("Scope") ~= part and inv:containsID(partId) == off, "native weapon fields")
end
local function move(role, src, dest, id)
    useWorld(role)
    local a, b = src(), dest()
    local action = ISInventoryTransferUtil.newInventoryTransferAction(owner, a:getItemWithID(id), a, b)
    check(getmetatable(action) == ISInventoryTransferAction and not action.knoxVehicle, "native handoff")
    local token = nativeTransaction(action, "Done")
    check(isItemTransactionDone(token) and not isItemTransactionRejected(token), "native handoff ack")
    removeItemTransaction(token, false)
    useWorld("S")
    check(deliver() == 2, "handoff packets")
end
local function inv() return owner:getInventory() end
local function shared() return shelf end

useWorld("S")
local pockets = player0:getInventory()
local part = spawn(pockets, "Scope", partId)
part:getModData().knox = {k = key, x = 1, y = 2, r = 0}
sendAddItemToContainer(pockets, spawn(pockets, "Bag", bagId))
sendAddItemToContainer(pockets, spawn(pockets, "Pistol", gunId))
sendAddItemToContainer(pockets, part)
check(deliver() == 3, "sight fixture")
useWorld("A")
local bag = inv():getItemWithID(bagId)
local loose = inv():getItemWithID(partId)
H.note(loose, owner)
check(held(bag), "original survivor's home")
N.flush()
send(player0, "items")
check(part:getModData().knoxH.k == key and deliver() == 0, "private home")
fit("A", player0, false)
check(not loose:getContainer() and not held(bag), "no silhouette for installed part")
local fitted = inv():getItemWithID(gunId):getWeaponPart("Scope")
check(fitted and fitted:getID() == partId and fitted:getModData().knoxH.k == key, "installed fields")
move("A", inv, shared, gunId)
local saved = savedCopy(shelf):getItemWithID(gunId):getWeaponPart("Scope")
check(saved:getID() == partId and saved:getModData().knoxH.k == key, "saved part and bag")
move("A", inv, shared, bagId)
useWorld("A")
H.releasePlayer(owner)
move("B", shared, inv, gunId)
fit("B", player1, true)
local removed = inv():getItemWithID(partId)
check(removed:getModData().knoxH.k == key and removed ~= loose, "new copy reached the other survivor")
check(not held(shelf:getItemWithID(bagId)) and not removed:getModData().knoxH and not H.homes[removed],
    "no cross-player silhouette")
N.flush()
send(player1, "items")
check(not player1:getInventory():getItemWithID(partId):getModData().knoxH
    and not player0:getInventory():containsID(partId) and deliver() == 0, "cleared home persisted")
