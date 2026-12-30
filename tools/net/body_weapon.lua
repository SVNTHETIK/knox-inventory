-- Author's MP audit, 2026-12-30. An observer beyond looting distance
-- already has the corpse. Do not lose the gun or its slot when syncing.
local W = KnoxWeaponParts
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
local gunId, partId = 55701, 55702
local roles, guns = {"S", "A", "B"}, {}
local command, response = sendClientCommand, sendServerCommand
local packet, replies = nil, 0
sendClientCommand = function(p, module, name, args)
    check(p == owner and module == "Knox" and name == "weaponPart" and not packet, "body part request")
    packet = wireCommand(args)
end
sendServerCommand = function(p, module, name, args)
    check(module == "Knox" and name == "weaponPart" and args.id == gunId, "body part reply")
    replies = replies + 1
end
useWorld("S")
local square = player1:getCurrentSquare()
player1:setCurrentSquare(far)
check(not KnoxNestedTransfer.accessible(player1, corpse), "observer is outside reach")
local gun = spawn(corpse, "Pistol", gunId)
local part = spawn(player0:getInventory(), "Scope", partId)
part:getModData().knoxH = {k = "i552", x = 1, y = 2, r = 0}
gun:getModData().label = "held"
sendAddItemToContainer(corpse, gun)
sendAddItemToContainer(player0:getInventory(), part)
check(deliver() == 2, "body fixture")
for _, role in ipairs(roles) do
    useWorld(role)
    local g = corpse:getItemWithID(gunId)
    guns[role] = g
    corpse:getParent():setSecondaryHandItem(g)
    check(corpse:getParent():isEquipped(g), "body holds gun " .. role)
end
local function fit(off)
    useWorld("A")
    local g = guns.A
    local scope = off and g:getWeaponPart("Scope") or owner:getInventory():getItemWithID(partId)
    check(scope and W.request(owner, g, scope, off) and packet, "body weapon request")
    useWorld("S")
    local previous = replies
    check(W.server(player0, packet) and replies == previous + 1, "body weapon change")
    check(not W.server(player0, packet) and replies == previous + 1, "duplicate body command")
    packet = nil
    check(deliver() == 2, "one public snapshot plus private part")
    for _, role in ipairs(roles) do
        useWorld(role)
        local current = corpse:getItemWithID(gunId)
        check(current == guns[role] and corpse:getParent():getSecondaryHandItem() == current, "hand retained " .. role)
        local s = current:getWeaponPart("Scope")
        check((not s) == off and (not s or (s:getID() == partId and s:getModData().knoxH.k == "i552")), "scope " .. role)
        check(not current:getModData().knoxBodySnapshot and current:getModData().label == "held", "item data " .. role)
    end
end
fit(false)
useWorld("S")
player1:setCurrentSquare(square)
check(savedCopy(corpse):getItemWithID(gunId):getWeaponPart("Scope"):getID() == partId, "equipped scope saved")
fit(true)
useWorld("S")
check(player0:getInventory():containsID(partId) and not player1:getInventory():containsID(partId), "one loose scope")
sendClientCommand, sendServerCommand = command, response
