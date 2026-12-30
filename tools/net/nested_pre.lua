-- Only the UI, action scheduling and callbacks for unrelated events are stubs.
-- NestedWire supplies independent worlds and the game's own Lua/Java bridge.
require = function() end
ISInventoryPage = {}
ISLogSystem = {logAction = function() end}
ISTradingUI = {GetUIForPlayer = function() end}
Knox = {forPlayer = function(n) return n == 0 end}
KnoxFootprint = {norm = function(loc) return string.lower(tostring(loc)) end}
KnoxTheme = {offInGame = function() end}
ISUIElement = {derive = function() return {} end}
KnoxWindowDrag = {install = function() end}
ISPanel, ISWearClothing, ISClothingExtraAction, KnoxThread = ISUIElement, {}, {}, {FRAME = 1}
local event = {Add = function() end}
Events = {OnTick = event, OnPreUIDraw = event, OnCreatePlayer = event, OnGameStart = event,
    OnClothingUpdated = event, OnEquipPrimary = event, OnEquipSecondary = event}
-- KnoxNet registers the first OnCreatePlayer callback.
Events.OnCreatePlayer = {Add = function(f) startSession = startSession or f end}
for _, name in ipairs({"ClimbThroughWindow", "ClimbOverFence", "ClimbOverWall", "Climb", "ClimbDown",
        "CloseWindow", "OpenWindow", "ForceOpen"}) do
    _G[name .. "State"] = {instance = function() return name end}
end
