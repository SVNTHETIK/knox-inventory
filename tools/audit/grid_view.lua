-- Author, 2026-12-30. No drawing or input, just the real view's
-- periodic checks of a live container in the game's own Lua VM.
ISUIElement = {}
function ISUIElement:derive() return setmetatable({}, {__index = self}) end
function ISUIElement:new() return {} end
function ISUIElement:setWidth(n) self.width = n end
function ISUIElement:setHeight(n) self.height = n end
function isMouseButtonDown() return false end
function getSpecificPlayer(id) assert(id == 0) return owner end
Events.OnWeaponSwing = {Add = function() end}
KnoxTheme.cell = 32
function KnoxTheme.switch(k) return k == "grid.free" end
KnoxOrder = {silhouettes = function() end}
KnoxDrag = {isActive = function() return false end}
