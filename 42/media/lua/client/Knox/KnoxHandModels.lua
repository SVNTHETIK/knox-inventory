-- What the character holds while drinking, for containers the game gives no
-- model for the hand.
--
-- The game shows a bottle in the hand by the item's StaticModel. Some two
-- dozen things that hold a liquid have none (a hair dye bottle washed out and
-- filled with water, perfume, cologne, disinfectant, the crafted bottle, a hot
-- water bottle, a trophy cup...): the character drank from an empty hand, in
-- the world and on the Knox screen alike. For those the model the item lies on
-- the ground with is put in the hand instead.

require "TimedActions/ISDrinkFluidAction"
require "Knox/KnoxTheme"

if not KnoxTheme.on("inventory") then return end

-- A dedicated B42.23 server sends the empty bottle before the final
-- action reply (measured at 97% in two MP test runs, 2026-12-30).
-- If valid() fails here, the game stops the whole queue before update()
-- can see the reply. Only keep a started full drink of this exact bottle
-- valid. B42 still owns completion, rejection and manual cancellation.
local valid = ISDrinkFluidAction.isValid
function ISDrinkFluidAction:isValid()
    local ok = valid(self)
    if ok or not self.knoxFullDrink or self.knoxFullDrink ~= self.action then return ok end
    local player, item = self.character, self.item
    if not isClient() or not KnoxTheme.on("inventory") or not player:isLocalPlayer() or player:isDead()
            or not self.action:isStarted() or not self.fluidContainer:isEmpty() then return false end
    local inv = player:getInventory()
    return item:getContainer() == inv and item:getFluidContainer() == self.fluidContainer
        and item:getJobDelta() > 0 and inv:contains(item)
end

-- Author, 2026-12-29: B42 rounds a tiny remainder down to zero. If the
-- last sip empties the bottle before the timer ends, the next isValid
-- stops the whole queue, including transfers from unrelated containers.
-- Finish in the same solo update. The game still performs the action and
-- returns the bottle; complete() calls updateEat(1) with nothing left.
local drink = ISDrinkFluidAction.updateEat
function ISDrinkFluidAction:updateEat(delta)
    local before = self.consumedRatio
    local result = drink(self, delta)
    if delta < 1 and self.startRatio and before and before < self.startRatio
            and self.consumedRatio >= self.startRatio and self.action and not isClient()
            and KnoxTheme.on("inventory") and self.character:isLocalPlayer()
            and self.item:getContainer() == self.character:getInventory()
            and self.item:getFluidContainer() == self.fluidContainer and self.fluidContainer:isEmpty() then
        self:forceComplete()
        if KnoxHome and KnoxHome.trace then KnoxHome.trace(self.item, "last sip finished before timer") end
    end
    return result
end

local start = ISDrinkFluidAction.start

function ISDrinkFluidAction:start()
    start(self)
    if not (KnoxTheme and KnoxTheme.on("inventory")) then return end
    local item = self.item
    if not item then return end
    self.knoxFullDrink = nil
    if isClient() and self.action and self.character:isLocalPlayer() and self.Type == "ISDrinkFluidAction"
            and self.startRatio and self.startRatio > 0 and self.targetConsumedRatio == self.startRatio
            and item:getContainer() == self.character:getInventory()
            and item:getFluidContainer() == self.fluidContainer and not self.fluidContainer:isEmpty() then
        self.knoxFullDrink = self.action
    end
    local own = item:getStaticModel()
    if own and own ~= "" then return end                 -- the game has shown it itself
    local world = item:getWorldStaticModel()
    if not world or world == "" then return end
    local eat = item:getEatType()
    if eat == "Pot" or eat == "PotForged" then
        self:setOverrideHandModelsString(world, nil)     -- (pots are drunk from with the right hand)
    else
        self:setOverrideHandModelsString(nil, world)
    end
end
