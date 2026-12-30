-- The generator's rules that are Knox's, not the game's (shared: alone they run here,
-- in a game with others on the server).
--
-- A worn generator doesn't always start (the author, 2026-10-22, with the generator
-- window - mockup 17): the chance it fails is (0.6 - condition) / 0.6, at most 80 %
-- (30 % condition: half the pulls). From 60 % up it starts every time. The same rule
-- for every start - the Knox window's cord and the game's own menu (the author: "ок"
-- to one rule): the game's own was a coin flip at 50 % condition and below.
--
-- Working the generator from its window (the author, 2026-10-22, after the first
-- runs: each of the game's actions took the character so long that the window and the
-- character never matched): while the window is open the character crouches at the
-- generator in one endless action (KnoxGeneratorUse - the game's own "Loot" crouch, as
-- its generator actions have), and what is done in the window is done at once:
--   start  the cord's pull (the chance above)      switch   RUN or OFF
--   plug   the HOUSE lever (to plug in: Electricity 3 or the generator magazine read,
--          as the game's menu asks)
--   fuel   a can poured a little at a time (the window sends a portion every 250 ms)
-- Closing the window ends the action; walking off or any other action ends it and
-- closes the window. With others the window sends the command to the server, which
-- checks it, does it and answers ("result"); the generator's own sync tells everyone.

require "Knox/KnoxPerf"   -- (first: Knox's performance counter times the handlers this file adds, when dev.perf=1)
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISActivateGenerator"
require "Knox/KnoxCommandOrder"

KnoxGenerator = KnoxGenerator or {}
local G = KnoxGenerator
G.MODULE = "KnoxGen"
G.POUR = 0.3        -- litres a portion (1.2 L a second: a full can in a few seconds)

--- The chance a start fails, 0..0.8, for a condition of 0..100 (the game's).
function G.failChance(condition)
    local c = (tonumber(condition) or 0) / 100
    return math.max(0, math.min(0.8, (0.6 - c) / 0.6))
end

--- May the character plug a generator into a house? (the game's menu: Electricity 3,
--- or the generator magazine read)
function G.canPlug(player)
    return player:getPerkLevel(Perks.Electricity) >= 3 or player:isRecipeActuallyKnown("Generator")
end

-- Author, 2026-12-30. Remember the load before stopping. Keep polling at
-- the same rate but don't split, classify and rejoin unchanged appliances.
function G.capture(gen, lines)
    local md = gen:getModData()
    local use = gen:getTotalPowerUsing() or 0
    if use > 0 then md.knoxLoad = use end
    local list = gen:getItemsPowered()
    if not list then return end
    lines = lines or {}
    local n = list:size()
    local changed = lines.joined == nil or lines.joined ~= md.knoxPowered or n ~= #lines
    for i = 1, n do
        local line = list:get(i - 1) or ""
        if lines[i] ~= line then lines[i], changed = line, true end
    end
    if changed then
        for i = #lines, n + 1, -1 do lines[i] = nil end
        lines.joined = table.concat(lines, "\n")
        md.knoxPowered = lines.joined
    end
end

-- Only the server broadcasts the object's modData. A client replaces
-- neither another player's switch position nor unrelated fields.
local function setSwitch(gen, on)
    local md = gen:getModData()
    if md.knoxSwitch == on then return end
    md.knoxSwitch = on
    if isServer() then gen:transmitModData() end
end

local complete = ISActivateGenerator.complete
function ISActivateGenerator:complete()
    local gen = self.generator
    if not gen then return complete(self) end
    if not self.activate then
        if gen:isActivated() then G.capture(gen) end
        local result = complete(self)
        if not gen:isActivated() then setSwitch(gen, false) end
        return result
    end
    if ZombRandFloat(0, 1) < G.failChance(gen:getCondition()) then
        gen:failToStart()
        self.knoxFailed = true
    else
        gen:setActivated(true)
        setSwitch(gen, true)
    end
    gen:sync()
    return true
end

-- The window's commands ---------------------------------------------------------------

local function petrolIn(item)
    local fc = item and not item:isHidden() and not item:getIsCraftingConsumed() and item:getFluidContainer()
    return fc and fc:contains(Fluid.Petrol) and fc or nil
end

local function integer(v)
    return type(v) == "number" and v >= -2147483648 and v <= 2147483647 and v == math.floor(v)
end

-- The same reach check as B42's ISTakeGenerator, including walls.
local function canUse(player, sq)
    if not sq or player:isDead() or player:isAsleep() or player:getVehicle() then return false end
    local here = player:getCurrentSquare()
    return here and here:getZ() == sq:getZ() and here:canReachTo(sq)
        and SafeHouse.isSafehouseAllowInteract(sq, player)
end

--- Do `cmd` to `gen` for `player`, where the world is kept. Returns what came of it:
--- {ok = true} or {ok = false, why = "..."}, for the start its chance, for the fuel what
--- is left in the can and whether the tank is full.
function G.apply(player, gen, cmd, args)
    if not gen or gen:getObjectIndex() == -1 then return {ok = false, why = "gone"} end
    args = args or {}
    if cmd == "start" then
        if gen:isActivated() then return {ok = false, why = "running"} end
        if gen:getModData().knoxSwitch ~= true or gen:getFuel() <= 0 or gen:getCondition() <= 0
                or not gen:isConnected() then return {ok = false, why = "cant"} end
        local chance = G.failChance(gen:getCondition())
        if ZombRandFloat(0, 1) < chance then
            gen:failToStart()
            gen:sync()
            return {ok = false, why = "fail", chance = chance}
        end
        gen:setActivated(true)
        setSwitch(gen, true)
        gen:sync()
        return {ok = true}
    elseif cmd == "switch" then
        if type(args.on) ~= "boolean" then return {ok = false, why = "switch"} end
        if not args.on and gen:isActivated() then
            G.capture(gen)
            gen:setActivated(false)
            gen:sync()
        end
        setSwitch(gen, args.on)
        return {ok = true}
    elseif cmd == "plug" then
        if type(args.plug) ~= "boolean" then return {ok = false, why = "plug"} end
        local plug = args.plug == true
        if gen:isActivated() then return {ok = false, why = "running"} end
        if plug and not G.canPlug(player) then return {ok = false, why = "skill"} end
        gen:setConnected(plug)
        gen:sync()
        return {ok = true}
    elseif cmd == "fuel" then
        if not integer(args.id) then return {ok = false, why = "nopetrol"} end
        local item = player:getInventory():getItemWithIDRecursiv(args.id)
        local fc = petrolIn(item)
        if not fc then return {ok = false, why = "nopetrol"} end
        local room = gen:getMaxFuel() - gen:getFuel()
        if room <= 0.001 then return {ok = false, why = "full"} end
        local take = math.min(G.POUR, fc:getAmount(), room)
        if take <= 0 then return {ok = false, why = "empty"} end
        fc:adjustAmount(fc:getAmount() - take)
        item:syncItemFields()
        gen:setFuel(gen:getFuel() + take)
        gen:sync()
        return {ok = true, left = fc:getAmount(), full = gen:getFuel() >= gen:getMaxFuel() - 0.001}
    end
    return {ok = false, why = "unknown"}
end

--- From the window: alone, done here and its outcome returned; with others, sent to
--- the server (nil returned - the answer comes as "result", G.onServerCommand).
function G.act(player, gen, cmd, args, request, order)
    local sq = gen:getSquare()
    if gen:getObjectIndex() < 0 or not canUse(player, sq) then return {ok = false, why = "gone"} end
    if isClient() then
        args = args or {}
        args.x, args.y, args.z = sq:getX(), sq:getY(), sq:getZ()
        args.index, args.request = gen:getObjectIndex(), request
        if order and cmd ~= "fuel" then KnoxCommandOrder.stamp(order, args, 2500) end
        sendClientCommand(player, G.MODULE, cmd, args)
        return nil
    end
    return G.apply(player, gen, cmd, args)
end

local function target(player, args)
    local here = player:getCurrentSquare()
    local gen
    if here and args.z == here:getZ() and math.abs(args.x - here:getX()) <= 1
            and math.abs(args.y - here:getY()) <= 1 then
        local sq = getCell():getGridSquare(args.x, args.y, args.z)
        if canUse(player, sq) then gen = sq:getGenerator() end
    end
    if gen and gen:getObjectIndex() ~= args.index then gen = nil end
    return gen
end

local function apply(player, args)
    -- Answer even if the generator is gone so pouring and its sound stop.
    local res = G.apply(player, target(player, args), args.cmd, args)
    res.cmd, res.request = args.cmd, args.request
    sendServerCommand(player, G.MODULE, "result", res)
end

-- A pull can arrive ahead of the switch or the connection that allowed
-- it. Drain those controls in order, even after the window has closed.
local recent = {}
local function copy(player, a)
    if not target(player, a) then return end
    local q = {x = a.x, y = a.y, z = a.z, index = a.index, cmd = a.cmd, request = a.request, switch = a.cmd == "switch"}
    if type(a.on) == "boolean" then q.on = a.on end
    if type(a.plug) == "boolean" then q.plug = a.plug end
    return q
end

function G.onClientCommand(module, command, player, args)
    if module ~= G.MODULE or not player or not isServer() or type(args) ~= "table" then return end
    if command ~= "start" and command ~= "switch" and command ~= "plug" and command ~= "fuel" then return end
    if not integer(args.x) or not integer(args.y) or not integer(args.z)
            or not integer(args.index) or not integer(args.request) then return end
    args.cmd = command
    if command == "fuel" or args.n == nil then apply(player, args)
    else KnoxCommandOrder.receive(recent, player, args, 2500, copy, apply) end
end

function G.onServerCommand(module, command, args)
    if module ~= G.MODULE or command ~= "result" or type(args) ~= "table" then return end
    local w = KnoxGeneratorWindow and KnoxGeneratorWindow.instance
    if not w or not w.onResult or not integer(args.request) then return end
    if args.cmd == "fuel" then
        if not w.pour or w.pour.request ~= args.request then return end
    elseif args.cmd == "switch" then
        if w.switchRequest ~= args.request then return end
    elseif args.cmd == "plug" then
        if w.plugRequest ~= args.request then return end
    elseif w.request ~= args.request then return end
    w:onResult(args.cmd, args)
end

if Events then
    if Events.OnClientCommand then Events.OnClientCommand.Add(G.onClientCommand) end
    if Events.OnServerCommand then Events.OnServerCommand.Add(G.onServerCommand) end
end

-- At the generator: one endless action while its window is open --------------------------

KnoxGeneratorUse = ISBaseTimedAction:derive("KnoxGeneratorUse")
local U = KnoxGeneratorUse

--- The Knox window open on this generator (client side; nil on the server).
local function windowOf(gen, player)
    local w = KnoxGeneratorWindow and KnoxGeneratorWindow.instance
    if w and w.player == player and w.gen == gen and not w.foldMs then return w end
    return nil
end

function U:isValid()
    return self.generator ~= nil and self.generator:getObjectIndex() ~= -1
end

function U:waitToStart()
    self.character:faceThisObject(self.generator)
    return self.character:shouldBeTurning()
end

function U:start()
    self:setActionAnim("Loot")
    self.character:SetVariable("LootPosition", "Low")
end

--- Pouring a can (the window's): the game's own refuelling - its animation, the can in
--- the hands, as ISAddFuel shows it (the author, 2026-10-22: "as it was before"); nil:
--- back to the crouch, with what the hands hold.
function U:pouring(item)
    if item then
        self:setActionAnim("refuelgascan")
        self:setOverrideHandModels(item:getStaticModel(), nil)
    else
        self:setActionAnim("Loot")
        self.character:SetVariable("LootPosition", "Low")
        self:setOverrideHandModels(self.character:getPrimaryHandItem(), self.character:getSecondaryHandItem())
    end
end

function U:update()
    self.character:faceThisObject(self.generator)
    if isServer() then return end
    -- the window closed, or another action waits behind this one: done
    local q = ISTimedActionQueue.getTimedActionQueue(self.character)
    if not windowOf(self.generator, self.character) or (q and q.queue and #q.queue > 1) then self:forceComplete() end
end

--- Over in any way: the window goes with it.
local function closeWindow(self)
    local w = windowOf(self.generator, self.character)
    if w then w:close() end
end

function U:stop()
    closeWindow(self)
    ISBaseTimedAction.stop(self)
end

function U:perform()
    closeWindow(self)
    ISBaseTimedAction.perform(self)
end

function U:new(character, generator)
    local o = ISBaseTimedAction.new(self, character)
    o.generator = generator
    o.maxTime = -1
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end

return KnoxGenerator
