-- Author's SP/MP audit, 2026-12-30. Chokes affect the input to B42's
-- ballistics calculations. Range travels on the wire, spread does not.
local W = KnoxWeaponParts
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
local function expect(gun, spread, range, id)
    local part = gun and gun:getWeaponPart("Canon")
    check(gun and math.abs(gun:getProjectileSpread() - spread) < 0.000001, "spread " .. spread)
    check(gun:getMaxRange() == range and (part and part:getID() or nil) == id, "range and choke identity")
end

local client, server = sendClientCommand, sendServerCommand
local msg, ack
sendClientCommand = function(p, module, name, args)
    check(owner == p and module == "Knox" and name == "weaponPart" and not msg, "choke intent")
    msg = wireCommand(args)
end
sendServerCommand = function(p, module, name, args)
    check(module == "Knox" and name == "weaponPart" and args.id == msg.gun.id, "choke ack")
    ack = p
end
local function inv() return owner:getInventory() end
local function shared() return shelf end
local function fit(role, id, looseId, onBody)
    useWorld(role)
    local gun = (onBody and corpse or inv()):getItemWithID(id)
    local part = looseId and inv():getItemWithID(looseId) or gun:getWeaponPart("Canon")
    check(gun and part and W.request(owner, gun, part, not looseId), "fit/remove " .. role)
    useWorld("S")
    local actor = role == "A" and player0 or player1
    check(W.server(actor, msg) and ack == actor, "server accepted change")
    msg, ack = nil, nil
    check(deliver() == 2, "one weapon and one part packet")
end
local function move(role, src, dest, id)
    useWorld(role)
    local a, b = src(), dest()
    local action = ISInventoryTransferUtil.newInventoryTransferAction(owner, a:getItemWithID(id), a, b)
    check(getmetatable(action) == ISInventoryTransferAction, "native weapon transfer")
    local token = nativeTransaction(action, "Done")
    check(isItemTransactionDone(token) and not isItemTransactionRejected(token), "native delivery")
    removeItemTransaction(token, false)
    useWorld("S")
    check(deliver() == 2, "handoff packets")
end

useWorld("S")
local a, b = player0:getInventory(), player1:getInventory()
local id, full, improved = 56001, 56002, 56003
local gun = spawn(a, "Shotgun", id)
check(gun:isRangeFalloff() and gun:isRanged() and gun:getProjectileCount() == 9, "shotgun template")
sendAddItemToContainer(a, gun)
sendAddItemToContainer(a, spawn(a, "ChokeTubeFull", full))
sendAddItemToContainer(b, spawn(b, "ChokeTubeImproved", improved))
check(deliver() == 3, "shotgun fixture")
fit("A", id, full)
expect(gun, .6, 14, full)
useWorld("A")
expect(inv():getItemWithID(id), .6, 14, full)
-- Reloads, ammo and duplicate syncs must not add another modifier.
useWorld("S")
syncHandWeaponFields(player0, gun)
syncHandWeaponFields(player0, gun)
check(deliver() == 2, "duplicate syncs")
useWorld("A")
expect(inv():getItemWithID(id), .6, 14, full)
move("A", inv, shared, id)
expect(savedCopy(shelf, true):getItemWithID(id), .6, 14, full)
for _, role in ipairs({"A", "B"}) do
    useWorld(role)
    expect(shelf:getItemWithID(id), .6, 14, full)
end

-- Reload an actual shelf on the dedicated server without Java, then
-- deliver the fresh instance to both clients and hand it to the other owner.
useWorld("S")
local saved = savedCopy(shelf)
local loaded = saved:getItemWithID(id)
saved:Remove(loaded)
shelf:Remove(shelf:getItemWithID(id))
check(shelf:AddItem(loaded) == loaded, "reloaded shelf")
sendReplaceItemInContainer(shelf, loaded, loaded)
check(deliver() == 1, "shelf refresh")
for _, role in ipairs({"A", "B"}) do
    useWorld(role)
    expect(shelf:getItemWithID(id), .6, 14, full)
end
move("B", shared, inv, id)
useWorld("B")
expect(inv():getItemWithID(id), .6, 14, full)
fit("B", id)
expect(b:getItemWithID(id), 1, 12)
useWorld("B")
expect(inv():getItemWithID(id), 1, 12)
fit("B", id, improved)
expect(b:getItemWithID(id), .8, 13, improved)
useWorld("B")
expect(inv():getItemWithID(id), .8, 13, improved)
-- A deliberately customized spread on this instance must survive sync.
inv():getItemWithID(id):setProjectileSpread(.93)
fit("B", id)
expect(b:getItemWithID(id), 1, 12)
useWorld("B")
expect(inv():getItemWithID(id), .93, 12)

-- A held corpse gun receives an in-place part refresh, not a new instance.
useWorld("S")
local bodyId, bodyPart = 56004, 56005
sendAddItemToContainer(corpse, spawn(corpse, "DoubleBarrelShotgun", bodyId))
sendAddItemToContainer(a, spawn(a, "ChokeTubeImproved", bodyPart))
check(deliver() == 2, "body shotgun fixture")
local held, hands = {}, {}
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    held[role] = corpse:getItemWithID(bodyId)
    hands[role] = corpse:getParent():getPrimaryHandItem()
    corpse:getParent():setPrimaryHandItem(held[role])
end
fit("A", bodyId, bodyPart, true)
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    expect(held[role], .4, 16, bodyPart)
end
fit("A", bodyId, nil, true)
for _, role in ipairs({"S", "A", "B"}) do
    useWorld(role)
    expect(held[role], .6, 15)
    check(corpse:getParent():getPrimaryHandItem() == held[role], "body kept gun")
    corpse:getParent():setPrimaryHandItem(hands[role])
end

-- A real NetTimedAction reaches a separate server VM. Cross the two
-- menus in both directions after a reload without server Java hooks.
local function native(gunId, partId, cancel, mode)
    useWorld("A")
    local g = inv():getItemWithID(gunId)
    local action = partId and ISUpgradeWeapon:new(owner, g, inv():getItemWithID(partId))
            or ISRemoveWeaponUpgrade:new(owner, g, "Canon")
    check(action:isValid(), "native upgrade valid")
    local remote = request(action)
    check(execute(remote, cancel) == (not cancel and mode ~= "deny"), "native upgrade result")
    local empty = cancel or mode == "deny" or mode == "noop"
    check(deliver() == (empty and 0 or 2), "native upgrade packets")
end
local function reload(gunId, base)
    useWorld("S")
    local copy = savedCopy(a)
    local g = copy:getItemWithID(gunId)
    copy:Remove(g)
    a:Remove(a:getItemWithID(gunId))
    check(a:AddItem(g) == g, "dedicated load")
    -- Simulate the B42.23 missing modifier also when running these tests
    -- under a Java test agent, which would otherwise fix the server too.
    g:setProjectileSpread(base)
    sendReplaceItemInContainer(a, g, g)
    check(deliver() == 1, "loaded weapon delivered")
    return g
end
for i, kind in ipairs({"Shotgun", "DoubleBarrelShotgun"}) do
    local base, range = i == 1 and 1 or .6, i == 1 and 12 or 15
    local gunId = 57100 + i * 10
    local first, second = gunId + 1, gunId + 2
    useWorld("S")
    sendAddItemToContainer(a, spawn(a, kind, gunId))
    sendAddItemToContainer(a, spawn(a, "ChokeTubeFull", first))
    sendAddItemToContainer(a, spawn(a, "ChokeTubeImproved", second))
    check(deliver() == 3, "mixed upgrade fixture")
    fit("A", gunId, first)
    local g = reload(gunId, base)
    native(gunId, nil, true)
    expect(g, base, range + 2, first)
    useWorld("A")
    expect(inv():getItemWithID(gunId), base - .4, range + 2, first)
    native(gunId)
    expect(g, base, range)
    useWorld("A")
    expect(inv():getItemWithID(gunId), base, range)
    check(inv():getItemWithID(first) and a:getItemWithID(first), "original choke returned")
    fit("A", gunId, second)
    expect(g, base - .2, range + 1, second)
    useWorld("A")
    expect(inv():getItemWithID(gunId), base - .2, range + 1, second)
    native(gunId)
    expect(g, base, range)
    native(gunId, second)
    g = reload(gunId, base)
    native(gunId)
    expect(g, base, range)
    useWorld("A")
    expect(inv():getItemWithID(gunId), base, range)
    native(gunId, first)
    g = reload(gunId, base)
    fit("A", gunId)
    expect(g, base, range)

    -- A preceding mod may refuse, handle a no-op, set a custom value or
    -- return a replacement. Only the vanilla success is ours to repair.
    native(gunId, first)
    g = reload(gunId, base)
    for _, mode in ipairs({"noop", "deny", "calibrated"}) do
        g:getModData().testRemoval = mode
        native(gunId, nil, false, mode)
        if mode == "calibrated" then expect(g, .73, range)
        else expect(g, base, range + 2, first) end
    end
    g:getModData().testRemoval = nil
    g:setProjectileSpread(base)
    native(gunId, first)
    g = reload(gunId, base)
    g:setProjectileSpread(.93)
    native(gunId)
    expect(g, 1.33, range)
    g:setProjectileSpread(base)
    native(gunId, first)
    g = reload(gunId, base)
    g:getModData().testRemoval = "disabled"
    native(gunId, nil, false, "disabled")
    expect(g, base + .4, range)
    g:getModData().testRemoval = nil
    g:setProjectileSpread(base)
    native(gunId, first)
    g = reload(gunId, base)
    g:getModData().testRemoval = "refund"
    native(gunId, nil, false, "refund")
    expect(g, base + .4, range)
    check(not a:getItemWithID(first), "foreign refund did not return the original")
end
sendClientCommand, sendServerCommand = client, server

-- SP, standard templates, with and without Java. Simulate an existing
-- B42.23 save missing the modifier and an external change on the same type.
useWorld("S")
local oldS, oldC = isServer, isClient
isServer, isClient = function() return false end, function() return false end
for i, spread in ipairs({.2, .6, .93}) do
    local gunId, partId = 56100 + i, 56200 + i
    local shotgun = spawn(a, "DoubleBarrelShotgun", gunId)
    local choke = spawn(a, "ChokeTubeFull", partId)
    check(W.request(player0, shotgun, choke, false), "SP install")
    expect(shotgun, .2, 17, partId)
    local copy = savedCopy(a, i == 1):getItemWithID(gunId)
    if i == 1 then expect(copy, .2, 17, partId) else copy:setProjectileSpread(spread) end
    a:Remove(shotgun)
    copy:getContainer():Remove(copy)
    a:AddItem(copy)
    check(W.request(player0, copy, copy:getWeaponPart("Canon"), true), "SP detach")
    expect(copy, i == 3 and 1.33 or .6, 15)
end
isServer, isClient = oldS, oldC
