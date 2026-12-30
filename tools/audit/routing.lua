-- The real start handlers, including the legacy all-off switch, partial
-- modules, keyboard fallback and delayed furniture placement (audit, 2026-12-13).
local T, p = KnoxTheme, PLAYER
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else print("FAIL " .. variant .. ": " .. name) fail = fail + 1 end
end
local all = variant == "all"
local active = variant ~= "old" and variant ~= "absent"
local devices = all or variant == "partial"
KnoxGrid.liveGrids = {stale = true}
Events.OnMainMenuEnter.run()
check("no last world", not KnoxGrid.liveGrids.stale and listClears == 1)
Events.OnGameStart.run()
check("Java gate", T.active == active and messages == (active and 0 or 2))
check("inventory switch", T.on("inventory") == all)
check("device switches", T.on("devices") == devices and T.on("fluids") == devices)
check("menu independent", T.on("menu") == active)
check("legacy switch", T.settings["module.ingame"] == nil)
check("idle hooks removed", #Events.OnTick.list == (all and 1 or 0))
local hasFrame = false
for _,fn in ipairs(Events.OnPreUIDraw.list) do if fn == KnoxGrid.onFrame then hasFrame = true end end
check("shared grid frame", hasFrame == devices)
check("stock windows", getPlayerInventory():getIsVisible() ~= all and getPlayerLoot():getIsVisible() ~= all)
check("only first player", not Knox.forPlayer(1))
local function data() return {} end
local tv,radio = {getDeviceData = data, kind = "IsoTelevision"}, {getDeviceData = data, kind = "Radio"}
local fluid = {valid = true, isValid = function(self) return self.valid end}
check("TV", ISRadioWindow.activate(p,tv) == (devices and "tv" or "stock"))
check("radio", ISRadioWindow.activate(p,radio) == (devices and "radio" or "stock"))
check("unknown device", ISRadioWindow.activate(p,{}) == "stock")
check("pouring", ISFluidTransferUI.OpenPanel(p,fluid,true) == (devices and "knox" or "stock"))
check("fluid info", ISFluidInfoUI.OpenPanel(p,fluid) == (devices and "knox" or "stock"))
fluid.valid = false
check("invalid container", ISFluidTransferUI.OpenPanel(p,fluid,true) == "stock" and ISFluidInfoUI.OpenPanel(p,fluid) == "stock")
JoypadState = {players = {true}}
check("controller", not Knox.forPlayer(0) and ISRadioWindow.activate(p,radio) == "stock")
JoypadState = nil
Knox.tutorial = true
check("tutorial", not Knox.forPlayer(0) and ISRadioWindow.activate(p,radio) == "stock")
Knox.tutorial = nil
local bagSounds = 0
KnoxUISound = {inventory = function(player, screen)
    if player == p then bagSounds = bagSounds + 1 end
    screen.bagCloseSound = "CloseBag"
end}
-- A late Java swap must leave the current session on its installed hooks.
if variant == "old" or variant == "all" then
    local java = knoxJavaVersion
    knoxJavaVersion = function() return active and T.JAVA_NEEDED - 1 or T.JAVA_NEEDED end
    T.refreshJavaAvailability()
    check("late Java swap waits for restart", T.active == active and T.javaVersion == knoxJavaVersion())
    knoxJavaVersion = java
end
Events.OnKeyPressed.run(41)
check("single key recipient", stockKeys == (all and 0 or 1) and modKeys == (all and 1 or 0))
check("opening the inventory sounds once", bagSounds == (all and 1 or 0))
if all then
    local refresh = T.refresh
    T.refresh = function() end
    Events.OnResolutionChange.run()
    T.refresh = refresh
    check("rebuilding stays quiet and keeps the matching close", bagSounds == 1 and KnoxScreen.instance.bagCloseSound == "CloseBag")
    Events.OnContainerUpdate.run()
    check("container change", KnoxScreen.instance.dirty and KnoxLootPanel.dirty)
    local oldSearch, resets = KnoxSearch, 0
    KnoxSearch = {resetCharacter = function() resets = resets + 1 end}
    Events.OnPlayerDeath.run({isLocalPlayer = function() return false end})
    check("other player", KnoxScreen.instance ~= nil and resets == 0)
    Events.OnPlayerDeath.run(p)
    check("dead closes and clears the local search", not KnoxScreen.instance and resets == 1)
    KnoxSearch = oldSearch
    local trunk = {}
    local loot = getPlayerLoot()
    loot.forceSelectedContainer = trunk
    loot:setVisible(true)
    check("world/trunk choice", not loot:getIsVisible() and KnoxScreen.instance.target == trunk)
    check("entering with loot sounds once", bagSounds == 2)
    Knox.open(0, trunk)
    check("retargeting an open screen stays quiet", bagSounds == 2)
    local q = ISTimedActionQueue.queues[p].queue
    local function chair()
        return {source = {}, getContainer = function(self) return self.source end}
    end
    local function tick() Events.OnTick.run() end
    local place = ISMoveableContextMenu.openMovableCursor
    local a = chair()
    place(a,p)
    check("take from a bag", not KnoxScreen.instance and #q == 1 and #opened == 0)
    q[1] = nil
    tick() tick() tick()
    check("interruption", #opened == 0 and #Events.OnTick.list == 1)
    place(a,p)
    clock = clock + 70000
    tick()
    a.source, q[1] = p:getInventory(), nil
    tick()
    check("placement after a long pause", opened[1] == a and #opened == 1)
    opened = {}
    local merged = chair()
    place(merged,p)
    q[1] = {queueList = {{items = {a}}, {items = {merged}}}}
    clock = clock + 70000
    tick()
    merged.source, q[1] = p:getInventory(),nil
    tick()
    check("merged transfer after pause", #opened == 1 and opened[1] == merged and #Events.OnTick.list == 1)
    opened = {}
    local stale = chair()
    place(stale,p)
    q[1] = {item = a}
    clock = clock + 70000
    tick()
    check("unrelated action does not extend timeout", #opened == 0 and #Events.OnTick.list == 1)
    q[1] = nil
    local b = chair()
    place(b,p)
    b.source, q[1], p.dead = p:getInventory(), nil, true
    tick()
    check("death at arrival", #opened == 0 and #Events.OnTick.list == 1)
    p.dead = false
    opened = {}
    local c = chair()
    place(c,p)
    place(a,p)
    c.source, q[1] = p:getInventory(), nil
    tick()
    check("latest request owns cursor", #opened == 1 and opened[1] == a)
    opened = {}
    p.hand = a
    place(a,p)
    check("free hands first", #q == 1 and #opened == 0)
    q[1],p.hand = nil,nil
    tick()
    check("ready from hand", #opened == 1 and opened[1] == a and #Events.OnTick.list == 1)
    -- A failed screen must leave the game's windows and the other modules usable.
    KnoxScreen.toggle = function() error("simulated panel failure") end
    local log, reason = print
    print = function(line) reason = line end
    local good = Knox.open(0)
    print = log
    check("failure logged", reason and string.find(reason, "simulated panel failure"))
    check("fallback inventory", not good and not Knox.forPlayer(0) and loot:getIsVisible() and getPlayerInventory():getIsVisible())
    check("independent window unaffected", ISRadioWindow.activate(p,radio) == "radio")
    Events.OnKeyPressed.run(41)
    check("key forwarded once", stockKeys == 1)
end
print("routing " .. variant .. ": " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("routing regressions") end
