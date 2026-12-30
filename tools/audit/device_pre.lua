-- Present when the game's menu is loaded before the Knox hook.
ISInventoryPaneContextMenu = {}
function ISInventoryPaneContextMenu.onSetAlarm()
    ISInventoryPaneContextMenu.vanilla = true
end
ISBaseTimedAction = {derive = ISPanel.derive}
function ISBaseTimedAction.new(class, character)
    return setmetatable({character = character, maxTime = -1}, class)
end
