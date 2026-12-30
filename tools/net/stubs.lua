-- Events are driven explicitly, including the first welcome after a death.
require = function() end
local function event()
    local e = {count = 0}
    function e.Add(fn) e.fire, e.count = fn, e.count + 1 end
    function e.Remove(fn) if e.fire == fn then e.fire, e.count = nil, e.count - 1 end end
    return e
end
isServer = function() return true end
Events = {OnTick = event(), OnGameStart = event(), OnCreatePlayer = event(), OnCharacterDeath = event()}
-- Simulate a previous script on the dedicated server.
KnoxNet = {onCharacterDeath = function() error("stale death handler") end}
Events.OnCharacterDeath.Add(KnoxNet.onCharacterDeath)
