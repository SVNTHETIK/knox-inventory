-- A preceding compatibility layer. Untagged actions use B42's actual
-- complete. Special cases below verify the server leaves their choices
-- and extra return values alone (author's MP audit, 2026-12-30).
local complete = ISRemoveWeaponUpgrade.complete
function ISRemoveWeaponUpgrade:complete(...)
    local gun = self.weapon
    local mode = gun:hasModData() and gun:getModData().testRemoval
    if not mode then return complete(self, ...) end
    if mode == "noop" then return true, mode end
    if mode == "deny" then return false, mode end
    if mode == "refund" then
        -- A replacement part instead of returning the original.
        gun:detachWeaponPart(self.character, gun:getWeaponPart(self.partType))
        syncHandWeaponFields(self.character, gun)
        local inv = self.character:getInventory()
        local replacement = inv:AddItem("Base.ChokeTubeImproved")
        sendAddItemToContainer(inv, replacement)
        return true, mode
    end
    local done = complete(self, ...)
    if mode == "calibrated" then gun:setProjectileSpread(.73) end
    return done, mode
end

-- A later wrapper must remain in place on reload and still see the
-- preceding wrapper's extra results, even on a refusal.
function checkRemovalResult()
    local prior = ISRemoveWeaponUpgrade.complete
    function ISRemoveWeaponUpgrade:complete(...)
        local gun = self.weapon
        local mode = gun:hasModData() and gun:getModData().testRemoval
        if not mode then return prior(self, ...) end
        local server = isServer
        if mode == "disabled" then isServer = function() return false end end
        local done, tag = prior(self, ...)
        isServer = server
        assert(tag == mode, "lost removal result")
        return done
    end
end
