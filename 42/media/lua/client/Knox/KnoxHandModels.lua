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
