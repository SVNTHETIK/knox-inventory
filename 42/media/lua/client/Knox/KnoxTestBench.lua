-- The test bench: a window that walks the author through the new things of a
-- release one by one. Each point says what to do and what should happen, has
-- buttons that set the scene up (a test backpack with a mess in it, a pile on
-- the floor, a line in a file) and, where it can, a check that reads the
-- result from the grids. The author marks each point "works" / "broken" and
-- may write a note; all of it goes to knox_testbench.txt for
-- Claude to read.
--
-- Opened by the DEV button of the Knox screen. The button is there when the
-- game runs with -debug, or in DEV mode: Insert switches it on and opens the
-- bench (knox_settings.txt dev=1), no -debug needed - on a computer
-- that has Zomboid/Lua/knox_dev.txt (any content) only.
--
-- Everything it makes is marked (modData knoxBench) and "Clean up" takes it away.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "ISUI/ISPanel"
require "ISUI/ISTextEntryBox"
require "Knox/KnoxTheme"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxOrder"

KnoxTestBench = KnoxTestBench or ISPanel:derive("KnoxTestBench")
local B = KnoxTestBench
local T = KnoxTheme
local REPORT = "knox_testbench.txt"
local SEL_FILE = "knox_testbench_sel.txt"   -- the point last open (the author 2026-11-10: reopened, the bench stays where it was)
local RELEASE = "1.0 BETA"

B.state = B.state or {}   -- id -> {verdict = "ok" | "bad", auto, autoOk, note}
B.dumped = B.dumped or {}
B.taken = B.taken or {}

-- The test backpack's contents: {full type, how many, own stacks}. Things a
-- game version lacks are left out.
local MESS = {
    {"Base.Axe", 1}, {"Base.KitchenKnife", 1},
    {"Base.Bullets9mm", 12},
    {"Base.Bandage", 2, true}, {"Base.Bandage", 2, true}, {"Base.Pills", 1}, {"Base.PillsBeta", 1},
    {"Base.TinnedBeans", 2}, {"Base.Crisps", 1}, {"Base.Apple", 2}, {"Base.WaterBottle", 1},
    {"Base.Hammer", 1}, {"Base.Screwdriver", 1}, {"Base.HandTorch", 1},
    {"Base.Nails", 10, true}, {"Base.Nails", 10, true}, {"Base.DuctTape", 1},
    {"Base.Tshirt_DefaultTEXTURE", 1}, {"Base.Socks_Ankle", 1},
    {"Base.Book", 1}, {"Base.Magazine", 1},
    {"Base.Spoon", 1}, {"Base.Pencil", 1},
}
local BAG = "Base.Bag_ALICEpack"

local function exists(ft) return getScriptManager():FindItem(ft) ~= nil end

local function tag(item)
    if item then item:getModData().knoxBench = true end
    return item
end

local function halo(player, key, ...)
    if player and HaloTextHelper and HaloTextHelper.addGoodText then
        HaloTextHelper.addGoodText(player, getText(key, ...))
    end
end

local function dirtyAll()
    if KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:markAllDirty() end
    if KnoxActions then
        for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
    end
end

-- The test backpack ----------------------------------------------------------------

function B.bag(player)
    if not player then return nil end
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it:getModData().knoxBenchBag then return it end
    end
    return nil
end

--- The backpack's grid: the one on the screen if it is there, else built now.
function B.layout(player)
    local bag = B.bag(player)
    if not bag then return nil end
    local inv = bag:getInventory()
    if KnoxActions then
        for _, v in ipairs(KnoxActions.allViews()) do
            if v.container == inv then
                v:rebuild()
                return v.layout, v
            end
        end
    end
    return KnoxGrid.build(inv, player), nil
end

--- Every tile of the backpack to a random place (a mess to sort).
function B.shuffle(player)
    local bag = B.bag(player)
    if not bag then return end
    local L = KnoxGrid.build(bag:getInventory(), player)
    local fresh = KnoxGrid.emptyLike(L)
    local tiles = {}
    for _, e in ipairs(L.placed) do
        if not e.ghost and not e.reserved then table.insert(tiles, e) end
    end
    for i = #tiles, 2, -1 do
        local j = ZombRand(i) + 1
        tiles[i], tiles[j] = tiles[j], tiles[i]
    end
    for _, e in ipairs(tiles) do
        local done = false
        for _ = 1, 80 do
            local r = ZombRand(2)
            local w, h = KnoxGrid.dims(e, r)
            local x, y = ZombRand(math.max(1, fresh.cols - w + 1)), ZombRand(math.max(1, fresh.baseRows - h + 1))
            if fresh:fits(x, y, w, h) then
                fresh:occupy(e, x, y, r)
                KnoxGrid.writePlace(e, L.key, x, y, r)
                done = true
                break
            end
        end
        if not done then
            local x, y, r = fresh:findFree(e)
            if x then
                fresh:occupy(e, x, y, r)
                KnoxGrid.writePlace(e, L.key, x, y, r)
            end
        end
    end
    dirtyAll()
end

function B.prepare(player, playerNum)
    local bag = B.bag(player)
    if not bag then
        local ft
        for _, b in ipairs({BAG, "Base.Bag_BigHikingBag", "Base.Bag_NormalHikingBag"}) do
            if not ft and exists(b) then ft = b end
        end
        if not ft then return end
        bag = tag(player:getInventory():AddItem(ft))
        if not bag then return end
        bag:getModData().knoxBenchBag = true
        local inv = bag:getInventory()
        for _, m in ipairs(MESS) do
            if exists(m[1]) then
                -- (some as stacks of their own: Sort must put them together)
                local stack = m[3] and KnoxGrid.newStackId() or nil
                for _ = 1, m[2] do
                    local it = tag(inv:AddItem(m[1]))
                    if it and stack then it:getModData().knoxS = stack end
                end
            end
        end
        if not player:getClothingItem_Back() then
            KnoxEquip.wearItem(player, bag, nil)
        else
            halo(player, "IGUI_KnoxTB_BackBusy")
            if KnoxContainerWindow then KnoxContainerWindow.toggle(bag, playerNum) end
        end
    end
    B.shuffle(player)
end

--- Three things out of the backpack into the pockets (their layout places stay empty).
function B.take3(player)
    local bag = B.bag(player)
    if not bag then return end
    local L = KnoxGrid.build(bag:getInventory(), player)
    local seen, n = {}, 0
    B.taken = {}
    for _, e in ipairs(L.placed) do
        local ft = e.item:getFullType()
        if n < 3 and not e.ghost and not e.reserved and not seen[ft] and not KnoxActions.isLocked(e) then
            seen[ft] = true
            n = n + 1
            for _, it in ipairs(e.items) do
                bag:getInventory():Remove(it)
                player:getInventory():AddItem(it)
                table.insert(B.taken, it)
            end
        end
    end
    dirtyAll()
end

--- Those three back into the backpack without a place picked (as a pickup does).
function B.back3(player)
    local bag = B.bag(player)
    if not bag then return end
    for _, it in ipairs(B.taken) do
        local c = it:getContainer()
        if c and c ~= bag:getInventory() then
            c:Remove(it)
            local md = it:getModData()
            md.knox, md.knoxP = nil, nil
            bag:getInventory():AddItem(it)
        end
    end
    B.taken = {}
    dirtyAll()
end

function B.addHammer(player)
    local bag = B.bag(player)
    if not bag or not exists("Base.Hammer") then return end
    B.hammer = tag(bag:getInventory():AddItem("Base.Hammer"))
    dirtyAll()
end

--- 300 things on the floor around the character.
function B.dump(player)
    local sq = player:getCurrentSquare()
    if not sq then return end
    local types = {}
    for _, m in ipairs(MESS) do
        if exists(m[1]) then table.insert(types, m[1]) end
    end
    if #types == 0 then return end
    for _ = 1, 300 do
        local s = getCell():getGridSquare(sq:getX() + ZombRand(3) - 1, sq:getY() + ZombRand(3) - 1, sq:getZ())
        if s and s:isFree(false) then
            local it = s:AddWorldInventoryItem(types[ZombRand(#types) + 1], ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
            if it then table.insert(B.dumped, tag(it)) end
        end
    end
    dirtyAll()
end

local function removeFromFloor(it)
    local wi = it:getWorldItem()
    if not wi then return end
    local sq = wi:getSquare()
    if sq then sq:transmitRemoveItemFromSquare(wi) end
    wi:removeFromWorld()
    wi:removeFromSquare()
end

function B.clearDump()
    for _, it in ipairs(B.dumped) do removeFromFloor(it) end
    B.dumped = {}
    dirtyAll()
end

-- Two bodies on one square (Sharp's report, 2026-10-15: a move queued from one
-- container showed faded copies of its things in another one). Containers of
-- one type on one square share a grid key ("w x,y,z,type"), and a move's source
-- is told by that key. Bodies are made until two on the square share it.
B.bodies = B.bodies or {}

local function bodyKey(body, player)
    local c = body and body:getContainer()
    return c and KnoxGrid.containerKey(c, player)
end

function B.removeBodies()
    for _, b in ipairs(B.bodies) do
        local sq = b:getSquare()
        if sq then sq:removeCorpse(b, false) end
    end
    B.bodies = {}
    dirtyAll()
end

function B.twoBodies(player)
    B.removeBodies()
    local at = player:getCurrentSquare()
    if not at or not createRandomDeadBody then return end
    local sq = getCell():getGridSquare(at:getX() + 1, at:getY(), at:getZ())
    if not sq or not sq:isFree(false) then sq = at end
    local byKey = {}
    for _ = 1, 8 do
        local b = createRandomDeadBody(sq, 0)
        if b then
            table.insert(B.bodies, b)
            local k = bodyKey(b, player)
            if k and byKey[k] then
                -- a pair: the other bodies go
                local pair = {byKey[k], b}
                for _, o in ipairs(B.bodies) do
                    if o ~= pair[1] and o ~= pair[2] then sq:removeCorpse(o, false) end
                end
                B.bodies = pair
                break
            end
            if k then byKey[k] = b end
        end
    end
    if #B.bodies ~= 2 then
        B.removeBodies()
        return
    end
    local stuff = {{"Base.Axe", "Base.Crowbar", "Base.Sledgehammer", "Base.Hammer"},
                   {"Base.Apple", "Base.Apple", "Base.Pencil"}}
    for i, b in ipairs(B.bodies) do
        local c = b:getContainer()
        for _, ft in ipairs(stuff[i]) do
            if exists(ft) then tag(c:AddItem(ft)) end
        end
        -- looked into: the search doesn't hide them
        if KnoxLootPanel and KnoxLootPanel.markSeen then KnoxLootPanel.markSeen(c) end
        if KnoxSearch then KnoxSearch.markIn(c) end
    end
    dirtyAll()
end

--- A generator in both hands, as the game carries it (Khudoz's report: put
--- into a car's trunk, it fell to the ground).
function B.generator(player)
    local ft = exists("Base.Generator") and "Base.Generator" or nil
    if not ft then return end
    local it = tag(player:getInventory():AddItem(ft))
    if not it then return end
    player:setPrimaryHandItem(it)
    player:setSecondaryHandItem(it)
    triggerEvent("OnClothingUpdated", player)
    dirtyAll()
end

--- A pot of tainted water in the pockets, to be boiled on a stove (the heat tint).
function B.waterPot(player)
    if not exists("Base.Pot") then return end
    local it = tag(player:getInventory():AddItem("Base.Pot"))
    local fc = it and it:getFluidContainer()
    if fc then pcall(function() fc:addFluid(FluidType.TaintedWater, fc:getCapacity()) end) end
    dirtyAll()
end

--- The test ALICE pack on the back (it gives the "bottom of the backpack" slot)
--- and a packed tent on the floor by the character (a player's report, 2026-10-15:
--- picked up, the tent hung itself on that slot and was nowhere to be seen).
function B.tent(player, playerNum)
    B.prepare(player, playerNum)
    local ft = exists("Base.CampingTentKit2_Packed") and "Base.CampingTentKit2_Packed" or nil
    local sq = player:getCurrentSquare()
    if not ft or not sq then return end
    local it = sq:AddWorldInventoryItem(ft, 0.5, 0.5, 0)
    if it then table.insert(B.dumped, tag(it)) end
    dirtyAll()
end

--- A car with a lockable trunk (its button: part TruckBed - a pickup's open bed has
--- none, in the game too) a few steps east, repaired, its key in the pocket, the
--- tank nearly dry (the fuel gauge's pump lit) - for the Knox dashboard's sedan.
--- `script`: another car (the pickup: the dashboard's other body).
function B.car(player, script)
    local sq = player:getCurrentSquare()
    local at = sq and getCell():getGridSquare(sq:getX() + 4, sq:getY(), sq:getZ())
    if not at then return end
    pcall(function()
        local car = addVehicleDebug(script or "Base.CarNormal", IsoDirections.S, nil, at)
        if not car then return end
        car:repair()
        player:getInventory():AddItem(car:createVehicleKey())
        local gas = car:getPartById("GasTank")
        if gas and gas:isContainer() then gas:setContainerContentAmount(gas:getContainerCapacity() * 0.12) end
    end)
    dirtyAll()
end

--- The dashboard's states on the car the player sits in: night (the scales' backlight
--- with the headlights), the tank at 4 % (the pump red and pulsing), hot-wired (the
--- key out, the wires in the lock).
function B.night() pcall(function() getGameTime():setTimeOfDay(23.0) end) end
function B.day() pcall(function() getGameTime():setTimeOfDay(12.0) end) end
function B.dry(player)
    local car = player:getVehicle()
    local gas = car and car:getPartById("GasTank")
    if gas and gas:isContainer() then gas:setContainerContentAmount(gas:getContainerCapacity() * 0.04) end
end
function B.hotwire(player)
    local car = player:getVehicle()
    if not car then return end
    pcall(function()
        if car:isEngineRunning() then car:shutOff() end
        car:setKeysInIgnition(false)
        car:setHotwired(true)
    end)
end

--- The generator window (2026-10-22): a generator two squares east - connected, the tank
--- at 62 %, condition 82 % (the mockup's) - and a full can of gasoline in the pockets;
--- the nearest generator worn, new, or with a nearly dry tank.
function B.nearGenerator(player)
    local w = KnoxGeneratorWindow and KnoxGeneratorWindow.instance
    if w and w.gen then return w.gen end
    local sq = player:getCurrentSquare()
    if not sq then return nil end
    for dx = -3, 3 do
        for dy = -3, 3 do
            local s = getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
            local objs = s and s:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                local o = objs:get(i)
                if instanceof(o, "IsoGenerator") then return o end
            end
        end
    end
    return nil
end
function B.genPlaced(player)
    local sq = player:getCurrentSquare()
    local at = sq and getCell():getGridSquare(sq:getX() + 2, sq:getY(), sq:getZ())
    if not at then return end
    pcall(function()
        local gen = IsoGenerator.new(instanceItem("Base.Generator"), getCell(), at)
        gen:setConnected(true)
        gen:setFuel(gen:getMaxFuel() * 0.62)
        gen:setCondition(82)
        local can = player:getInventory():AddItem("Base.PetrolCan")
        local fc = can and can:getFluidContainer()
        if fc then fc:addFluid(Fluid.Petrol, fc:getCapacity()) end
        tag(can)
    end)
    dirtyAll()
end
function B.genCondition(player, c)
    local gen = B.nearGenerator(player)
    if gen then gen:setCondition(c) end
end
function B.genDry(player)
    local gen = B.nearGenerator(player)
    if gen then gen:setFuel(gen:getMaxFuel() * 0.07) end
end

--- The health tab: one wound a button (the author, 2026-10-19: all at once left no
--- time to see what each part of the tab does), through the game's own debug
--- switches (ISHealthPanel.onCheat), and with it what treats it, into the pockets
--- (what is carried already is not given twice). The game's switches toggle: one
--- already there is left as it is. No bite (it would turn the character for real).
--- Destroyed: the right foot at 0 - its zone, the right leg (only the foot: the game
--- takes each part's loss, weighted, from the overall health; the whole leg could kill).
local WOUND_SCENES = {
    {id = "Scratch", part = "ForeArm_L", cheats = {"scratched"}, kit = {"Base.Bandage", "Base.Disinfectant"}},
    {id = "Bleed", part = "ForeArm_R", cheats = {"cut", "bleeding"}, kit = {"Base.Bandage", "Base.Bandage"}},
    {id = "Deep", part = "UpperArm_L", cheats = {"deepWound"},
     kit = {"Base.SutureNeedle", "Base.Needle", "Base.Thread", "Base.Disinfectant", "Base.Bandage"}},
    {id = "Glass", part = "Hand_R", cheats = {"glass"}, kit = {"Base.Tweezers", "Base.Bandage"}},
    {id = "Fracture", part = "UpperLeg_L", cheats = {"fracture"}, kit = {"Base.Splint", "Base.ComfreyCataplasm"}},
    {id = "Burn", part = "Head", cheats = {"burned", "burnWash"}, kit = {"Base.RippedSheets", "Base.Bandage"}},
    {id = "Bullet", part = "Groin", cheats = {"bullet"}, kit = {"Base.Tweezers", "Base.Bandage"}},
    {id = "Cut", part = "Torso_Lower", cheats = {"cut"}, kit = {"Base.Bandage", "Base.Disinfectant", "Base.PlantainCataplasm"}},
    {id = "Infect", part = "LowerLeg_L", cheats = {"scratched", "infected"},
     kit = {"Base.Disinfectant", "Base.WildGarlicCataplasm", "Base.Antibiotics", "Base.Bandage"}},
    {id = "Destroy", part = "Foot_R", zero = true, kit = {"Base.Pills"}},
}
-- is the game's switch on already (they toggle)?
local HAS = {
    scratched = function(bp) return bp:scratched() end,
    cut = function(bp) return bp:isCut() end,
    bleeding = function(bp) return bp:getBleedingTime() > 0 end,
    deepWound = function(bp) return bp:getDeepWoundTime() > 0 end,
    glass = function(bp) return bp:haveGlass() end,
    fracture = function(bp) return bp:getFractureTime() > 0 end,
    burned = function(bp) return bp:getBurnTime() > 0 end,
    burnWash = function(bp) return bp:isNeedBurnWash() end,
    bullet = function(bp) return bp:haveBullet() end,
    infected = function(bp) return bp:isInfectedWound() end,
}

local function partNamed(player, name)
    local bps = player:getBodyDamage():getBodyParts()
    for i = 0, bps:size() - 1 do
        if BodyPartType.ToString(BodyPartType.FromIndex(i)) == name then return bps:get(i) end
    end
    return nil
end

--- What treats it, into the pockets: as many of each as the scene names, less what is carried.
local function giveKit(player, list)
    local want = {}
    for _, ft in ipairs(list) do want[ft] = (want[ft] or 0) + 1 end
    for ft, n in pairs(want) do
        if exists(ft) then
            local have = 0
            pcall(function() have = player:getInventory():getCountTypeRecurse(ft) end)
            for _ = have + 1, n do tag(player:getInventory():AddItem(ft)) end
        end
    end
    dirtyAll()
end

function B.wound(player, id)
    for _, w in ipairs(WOUND_SCENES) do
        if w.id == id then
            local bp = partNamed(player, w.part)
            if bp then
                if w.zero then pcall(function() bp:SetHealth(0) end) end
                for _, what in ipairs(w.cheats or {}) do
                    local has = HAS[what]
                    local ok, on = pcall(has, bp)
                    if not (ok and on) then pcall(ISHealthPanel.onCheat, bp, what, player, nil) end
                end
            end
            giveKit(player, w.kit or {})
        end
    end
end

--- All the wounds at once (and all their things).
function B.wounds(player)
    for _, w in ipairs(WOUND_SCENES) do B.wound(player, w.id) end
end

local function woundActions()
    local list = {}
    for _, w in ipairs(WOUND_SCENES) do
        table.insert(list, {"W_" .. w.id, function(p) B.wound(p, w.id) end})
    end
    table.insert(list, {"Wounds", function(p) B.wounds(p) end})
    table.insert(list, {"Heal", function(p) B.heal(p) end})
    return list
end

--- The health tab's 3D skeleton: any part broken, one a button (the author, 2026-10-19:
--- only the left thigh could be broken, the rest of the skeleton was not to be seen).
--- A broken part under the mouse goes see-through and shows its broken bone.
local BONE_PARTS = {"Head", "Neck", "Torso_Upper", "Torso_Lower", "Groin",
                    "UpperArm_L", "UpperArm_R", "ForeArm_L", "ForeArm_R", "Hand_L", "Hand_R",
                    "UpperLeg_L", "UpperLeg_R", "LowerLeg_L", "LowerLeg_R", "Foot_L", "Foot_R"}

function B.fracture(player, part)
    local bp = partNamed(player, part)
    if bp and not HAS.fracture(bp) then pcall(ISHealthPanel.onCheat, bp, "fracture", player, nil) end
    giveKit(player, {"Base.Splint"})
end

local function boneActions()
    local list = {}
    for _, part in ipairs(BONE_PARTS) do
        table.insert(list, {"F_" .. part, function(p) B.fracture(p, part) end})
    end
    table.insert(list, {"Fractures", function(p) for _, part in ipairs(BONE_PARTS) do B.fracture(p, part) end end})
    table.insert(list, {"Heal", function(p) B.heal(p) end})
    return list
end

local function checkFractures(player)
    local n = 0
    local bps = player:getBodyDamage():getBodyParts()
    for i = 0, bps:size() - 1 do
        if bps:get(i):getFractureTime() > 0 then n = n + 1 end
    end
    return n >= 1, getText("IGUI_KnoxTB_Res_Fractures", n)
end

--- A kit for the health tab: what treats every wound above.
local KIT = {"Base.Bandage", "Base.Bandage", "Base.AlcoholBandage", "Base.RippedSheets", "Base.RippedSheets",
             "Base.Disinfectant", "Base.Needle", "Base.Thread", "Base.SutureNeedle", "Base.Tweezers", "Base.Splint",
             "Base.Pills", "Base.PillsAntiDep", "Base.PlantainCataplasm", "Base.ComfreyCataplasm"}
function B.kit(player)
    for _, ft in ipairs(KIT) do
        if exists(ft) then tag(player:getInventory():AddItem(ft)) end
    end
    dirtyAll()
end

--- Everything healed again (the game's "full health" of the whole body).
function B.heal(player)
    pcall(function() player:getBodyDamage():RestoreToFullHealth() end)
    local md = player:getModData()
    md.KnoxHeal = nil
end

local function checkHealthTab()
    local s = KnoxScreen and KnoxScreen.instance
    local ok = s ~= nil and s.tab == "Health" and s.health ~= nil and s.health:getIsVisible()
    return ok, getText(ok and "IGUI_KnoxTB_Res_HealthKnox" or "IGUI_KnoxTB_Res_HealthNo")
end

local function checkHealthWounds(player)
    local H = KnoxHealthData
    if not H then return false, "KnoxHealthData" end
    local destroyed, hurt = 0, 0
    for _, z in ipairs(H.ZONES) do
        if H.zoneState(player, z).destroyed then destroyed = destroyed + 1 end
        if H.zoneSev(player, z) > 0 then hurt = hurt + 1 end
    end
    return destroyed + hurt >= 1, getText("IGUI_KnoxTB_Res_HealthZones", hurt, destroyed)
end

local function checkDash()
    local d = KnoxDashboard and KnoxDashboard.instance
    local ok = d ~= nil and d.shownAt ~= nil and d:getIsVisible()
    return ok, getText(ok and "IGUI_KnoxTB_Res_DashKnox" or "IGUI_KnoxTB_Res_DashNo")
end

--- Own music shared in a game with others (KnoxMusicNet): has the server answered,
--- what this player shares, hears, fetches.
local function checkMusicNet()
    local MN = KnoxMusicNet
    if not MN or not MN.client() or not knoxNetHash then return false, getText("IGUI_KnoxTB_Res_MusicNetNo") end
    local answered, share, own, heard, playing, dls = MN.status()
    return answered and share == true, getText("IGUI_KnoxTB_Res_MusicNet",
        answered and (share and "share=1" or "share=0") or "-", tostring(own), heard .. " (" .. playing .. ")", tostring(dls))
end

--- Everything the bench made: off the floor, out of the pockets and bags, the backpack too.
local function busy(player)
    if KnoxGrid and #KnoxGrid.pendingList() > 0 or KnoxDrag and KnoxDrag.isActive() then return true end
    -- Placing furniture and other vanilla actions can still own the item.
    local q = ISTimedActionQueue
    if not (player and q) then return false end
    local queued = q.queues and q.queues[player]
    if queued and queued.queue and #queued.queue > 0 then return true end
    return q.isPlayerDoingAction and q.isPlayerDoingAction(player)
end

function B.cleanup(player)
    if not player then return false end
    if busy(player) then
        halo(player, "IGUI_KnoxTB_AuditBusy")
        return false
    end
    B.clearDump()
    if B.clearStuffed then B.clearStuffed() end   -- (defined further down)
    B.removeBodies()
    local kept = false
    local function walk(inv, depth)
        local items = inv:getItems()
        local gone = {}
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            -- A personal item left inside a test bag must survive cleanup
            -- along with its container (author's audit, 2026-12-13).
            local inner = instanceof(it, "InventoryContainer") and it:getInventory()
            if inner and depth < 3 then walk(inner, depth + 1) end
            if it:getModData().knoxBench then
                if inner and inner:getItems():size() > 0 then
                    kept = true
                else
                    table.insert(gone, it)
                end
            end
        end
        for _, it in ipairs(gone) do
            if it:isEquipped() or player:isEquipped(it) then player:removeWornItem(it) end
            if player:getPrimaryHandItem() == it then player:setPrimaryHandItem(nil) end
            if player:getSecondaryHandItem() == it then player:setSecondaryHandItem(nil) end
            inv:Remove(it)
        end
    end
    walk(player:getInventory(), 0)
    triggerEvent("OnClothingUpdated", player)
    B.taken = {}
    dirtyAll()
    if kept then halo(player, "IGUI_KnoxTB_AuditKept") end
    return not kept
end

--- Stacks for the quick move and the stack lights: 3 bandages in the pockets
--- (one stack), 2 more on the floor by the character.
function B.bandages(player)
    if not exists("Base.Bandage") then return end
    local stack = KnoxGrid.newStackId()
    for _ = 1, 3 do
        local it = tag(player:getInventory():AddItem("Base.Bandage"))
        if it then it:getModData().knoxS = stack end
    end
    local sq = player:getCurrentSquare()
    for _ = 1, 2 do
        local it = sq and sq:AddWorldInventoryItem("Base.Bandage", ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
        if it then table.insert(B.dumped, tag(it)) end
    end
    dirtyAll()
end

local function readLines(file)
    local out = {}
    local r = KnoxStorage.reader(file)
    if not r then return out end
    local line = r:readLine()
    while line do
        table.insert(out, line)
        line = r:readLine()
    end
    r:close()
    return out
end

--- The point the window opens on: the one open when it was closed (by id - points come and go).
local function savedSel()
    local id = readLines(SEL_FILE)[1]
    for i, p in ipairs(B.POINTS) do
        if p.id == id then return i end
    end
    return 1
end

local function saveSel(id)
    local w = KnoxStorage.writer(SEL_FILE)
    if not w then return end
    w:write(tostring(id or ""))
    w:close()
end

-- Checks: read the result from the grids -------------------------------------------

local function noBag() return false, getText("IGUI_KnoxTB_Res_NoBag") end

local function checkFloor()
    local s = KnoxScreen and KnoxScreen.instance
    local v = s and s.loot and s.loot.view
    if not v or not v.container or v.container:getType() ~= "floor" then return false, getText("IGUI_KnoxTB_Res_NoFloor") end
    -- averaged over the frames since the last check (or since the floor was opened)
    local n = math.max(1, v.profN or 0)
    local per = function(ms) return string.format("%.2f", (ms or 0) / n) end
    local fps = getAverageFPS and getAverageFPS() or 0
    local ok = ((v.profR or 0) + (v.profB or 0)) / n < 1.0
    -- (getText takes four values at most: two lines)
    local text = getText("IGUI_KnoxTB_Res_FloorCost", per(v.profR), per(v.profB), tostring(v.buildCost or 0)) .. ". "
        .. getText("IGUI_KnoxTB_Res_FloorFps", tostring(#v.layout.placed), tostring(math.floor(fps)), tostring(n))
    v.profR, v.profB, v.profN = 0, 0, 0
    return ok, text
end

-- The big check-up (2026-10-21): what it changed --------------------------------------

--- The Java part of this release (v57: the fonts without a name built per draw).
local function checkJava()
    local v = knoxJavaVersion and tonumber(knoxJavaVersion()) or nil
    local ok = v ~= nil and v >= 57 and T.active == true and T.javaFonts == true
    return ok, getText("IGUI_KnoxTB_Res_Java", tostring(v or "-"), tostring(T.active), tostring(T.javaFonts))
end

--- Things on their way now and the FPS (pressed while they move); the floor's costs too.
local function checkMoving()
    local n = 0
    for _ in pairs(KnoxGrid.pending or {}) do n = n + 1 end
    local fps = getAverageFPS and math.floor(getAverageFPS()) or 0
    local text = getText("IGUI_KnoxTB_Res_Moving", n, fps)
    local floorOk, floorText = checkFloor()
    if floorOk ~= nil and KnoxScreen and KnoxScreen.instance and KnoxScreen.instance.loot and KnoxScreen.instance.loot.view then
        text = text .. ". " .. floorText
    end
    return n >= 10 and fps >= 60, text
end

--- Has the test backpack a layout (the eye on its header)?
local function checkEye(player)
    local bag = B.bag(player)
    if not bag then return noBag() end
    local has = KnoxOrder.layoutOf(bag:getInventory()) ~= nil
    return true, getText(has and "IGUI_KnoxTB_Res_EyeYes" or "IGUI_KnoxTB_Res_EyeNo")
end

--- The generator by the character, and whether the Knox window is open on it.
local function checkGen(player)
    local gen = B.nearGenerator(player)
    if not gen then return false, getText("IGUI_KnoxTB_Res_GenNone") end
    local w = KnoxGeneratorWindow and KnoxGeneratorWindow.instance
    local open = w ~= nil and w.gen == gen
    local state = (gen:isActivated() and "running" or "stopped") .. (gen:isConnected() and ", connected" or ", not connected")
    return open, getText("IGUI_KnoxTB_Res_Gen", tostring(open), string.format("%.1f", gen:getFuel()), tostring(gen:getCondition()), state)
end

-- 1.0 BETA ---------------------------------------------------------------------------

--- On the floor by the character: what the beta stacks and splits - feathers,
--- seeds, tufts of grass (one stack each), two magazines (one full, one empty:
--- two stacks), a key ring and three keys (Shift+click puts a key on the ring).
local BETA_PILE = {{"Base.ChickenFeather", 12}, {"Base.BasilSeed", 10}, {"Base.GrassTuft", 6},
                   {"Base.9mmClip", 2}, {"Base.KeyRing", 1}, {"Base.Key1", 3}}
function B.betaPile(player)
    local sq = player:getCurrentSquare()
    if not sq then return end
    local clips = 0
    for _, m in ipairs(BETA_PILE) do
        if exists(m[1]) then
            for _ = 1, m[2] do
                local it = sq:AddWorldInventoryItem(m[1], ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
                if it then
                    table.insert(B.dumped, tag(it))
                    if m[1] == "Base.9mmClip" then
                        clips = clips + 1
                        if clips == 1 then pcall(function() it:setCurrentAmmoCount(it:getMaxAmmo()) end) end
                    end
                end
            end
        end
    end
    dirtyAll()
end

-- Performance (the author's task, 2026-10-24) ------------------------------------------
-- The counter (shared/Knox/KnoxPerf.lua) is switched by dev.perf in knox_settings.txt
-- and starts with the next load of the Lua; what it measures goes to
-- knox_perf.txt, the steps of the scenario as marks in that file.

function B.perfSet(on)
    T.settings["dev.perf"] = on and "1" or "0"
    T.saveSettings()
    halo(getSpecificPlayer(0), on and "IGUI_KnoxTB_PerfOnHalo" or "IGUI_KnoxTB_PerfOffHalo")
end

local function checkPerf()
    local v = knoxJavaVersion and tonumber(knoxJavaVersion()) or 0
    local on = KnoxPerf ~= nil and KnoxPerf.on == true
    return on and v >= 58, getText("IGUI_KnoxTB_Res_Perf", tostring(v), tostring(on), tostring(T.settings["dev.perf"] or "0"),
        tostring(KnoxPerf and KnoxPerf.wrapped or 0) .. " / " .. tostring(KnoxPerf and KnoxPerf.knoxHandlers or 0))
end

--- A mark in knox_perf.txt for a point's step: "<point> #<n>".
local marks = {}
local function mark(id)
    marks[id] = (marks[id] or 0) + 1
    if KnoxPerf then KnoxPerf.mark(id .. " #" .. marks[id]) end
    halo(getSpecificPlayer(0), "IGUI_KnoxTB_PerfMark", marks[id])
end

--- The screen opened and closed 50 times, once a second, by itself (the bench goes
--- with the screen - it is the screen's child).
local cycle = nil
local function cycleTick()
    local c = cycle
    local player = getSpecificPlayer(0)
    if not c or not player or player:isDead() or not KnoxScreen or not T.on("inventory") then
        cycle = nil
        Events.OnTick.Remove(cycleTick)
        return
    end
    local t = getTimestampMs()
    if t < c.at then return end
    c.at = t + 500
    if KnoxScreen.instance then
        KnoxScreen.instance:close()
        c.done = c.done + 1
        if c.done >= c.n then
            cycle = nil
            Events.OnTick.Remove(cycleTick)
            if KnoxPerf then KnoxPerf.mark("open/close x" .. c.n .. ": end") end
            halo(getSpecificPlayer(0), "IGUI_KnoxTB_PerfCycleDone", c.n)
        end
    else
        Knox.open(0)
        if not KnoxScreen.instance then
            cycle = nil
            Events.OnTick.Remove(cycleTick)
        end
    end
end

function B.openClose(n)
    if cycle then return end
    if KnoxPerf then KnoxPerf.mark("open/close x" .. n .. ": start") end
    cycle = {n = n, done = 0, at = getTimestampMs() + 500}
    if B.instance then B.instance:close() end
    if KnoxScreen.instance then KnoxScreen.instance:close() end
    Events.OnTick.Remove(cycleTick)
    Events.OnTick.Add(cycleTick)
end

--- A bag with a few things in it on the floor at the feet, for the crosshair
--- panel (a short press of take looks into it, a held one takes it).
function B.vpBag(player)
    local sq = player and player:getCurrentSquare()
    if not sq then return end
    local bag = sq:AddWorldInventoryItem(exists(BAG) and BAG or "Base.Bag_Schoolbag", 0.5, 0.5, 0)
    if not bag then return end
    table.insert(B.dumped, tag(bag))
    local inv = bag.getInventory and bag:getInventory()
    if inv then
        for _, ft in ipairs({"Base.Apple", "Base.WaterBottle", "Base.Pencil", "Base.Pencil", "Base.Socks"}) do
            if exists(ft) then inv:AddItem(ft) end
        end
    end
    dirtyAll()
end

--- The crosshair panel: Java part, Viewpoint's part, owned now, the switch, failed.
local function checkVpPanel()
    local v = knoxJavaVersion and tonumber(knoxJavaVersion()) or nil
    local has = KnoxCompat.vpHas("panel") == true
    local own = KnoxCrosshair ~= nil and KnoxCrosshair.owned == true
    local failed = KnoxCrosshair ~= nil and KnoxCrosshair.failed == true
    local on = T.switch("vp.panel") == true
    local ok = v ~= nil and v >= 61 and has and own == on and not failed
    return ok, getText("IGUI_KnoxTB_Res_VpPanel", tostring(v or "-"), tostring(has), tostring(on), tostring(own), tostring(failed))
end

--- The settings window (remade with pages and a scroll, 2026-10-25): open, its
--- height against the screen's, the page shown, how tall it is and how much scrolls.
local function checkSettings()
    local w = KnoxSettings and KnoxSettings.instance
    if not w or not w.L then return false, getText("IGUI_KnoxTB_Res_SettingsNone") end
    local L, sh = w.L, getCore():getScreenHeight()
    local ok = w:getHeight() <= sh - 16 and w:getWidth() <= getCore():getScreenWidth() - 16
        and L.viewH > 0 and #KnoxSettings.PAGES == 7
    for _, p in ipairs(KnoxSettings.PAGES) do
        local page = L.pages[p]
        if not page or not page.h or page.h <= 0 or not (page.cards or page.items and #page.items > 0) then
            return false, getText("IGUI_KnoxTB_AuditPage", p)
        end
    end
    return ok, getText("IGUI_KnoxTB_Res_Settings", tostring(math.floor(w:getHeight())), tostring(sh), w.page,
        tostring(L.pages[w.page].h), tostring(L.viewH), tostring(math.floor(w:maxScroll())))
end

-- the pinned post (Boosty and the roadmap, the author 2026-10-25): new again - its card
-- unread, its roadmap's opening in full; the check reads it from the news file
local function pinnedPost()
    local posts = KnoxNews and KnoxNews.load() or {}
    return posts[1] and KnoxNews.isPinned(posts[1]) and posts[1] or nil
end

local function pinnedNew()
    local p = pinnedPost()
    if p then KnoxNews.markUnseen(p) end
    T.settings["news.roadSeen"] = nil
    T.saveSettings()
end

local function checkPinned()
    local p = pinnedPost()
    for _, post in ipairs(KnoxNews.posts or {}) do if post.roadmap then p = post break end end
    local rows = p and #KnoxNews.road(p) or 0
    local _, nowI = 0, 0
    if p then _, nowI = KnoxNews.roadNow(p) end
    return p ~= nil and rows == 14 and KnoxPinned ~= nil and KnoxRoadmap ~= nil,
        getText("IGUI_KnoxTB_Res_Pinned", tostring(p ~= nil), tostring(rows), tostring(nowI or 0), tostring(p and KnoxNews.isSeen(p)))
end

local function openSettings()
    if not KnoxSettings.instance then KnoxSettings.open() end
end

-- the item editor (the author, 2026-10-25): things to edit, the window on one of them
local EDITOR_KIT = {"Base.Bag_Schoolbag", "Base.Bag_FannyPackFront", "Base.Jacket_Padded", "Base.Pistol", "Base.Pistol",
                    "Base.Nails", "Base.Nails", "Base.Pen"}

local function openEditor(p)
    if p then giveKit(p, EDITOR_KIT) end   -- (from the main menu: no one to give it to)
    if KnoxEditor then KnoxEditor.open("Base.Bag_Schoolbag") end
end

local function checkEditor()
    local w = KnoxEditor and KnoxEditor.instance
    if not w or not w.L then return false, getText("IGUI_KnoxTB_Res_EditorNone") end
    local sh = getCore():getScreenHeight()
    local t = w.store and w:target()
    local n = w.store and #w.store.list or 0
    local ok = w:getHeight() <= sh and w.ops ~= nil and #w.ops > 0
    return ok, getText("IGUI_KnoxTB_Res_Editor", tostring(math.floor(w:getHeight())), tostring(sh), tostring(n),
        t and t.name or "-", tostring(#w.ops), tostring(w:unsavedN()))
end

function B.die(player)
    if not player or player:isDead() then return end
    if KnoxPerf then KnoxPerf.mark("death by the bench") end
    if KnoxScreen.instance then KnoxScreen.instance:close() end
    pcall(function() player:Kill(nil) end)
    if not player:isDead() then pcall(function() player:setHealth(0) end) end
end

-- The points -----------------------------------------------------------------------

-- (2026-10-28: all the earlier points taken off at the author's word - they cluttered
-- the check of the new bugs; their marks: Zomboid/Lua/knox_testbench_beta9.txt.
-- Before that: knox_testbench_0987.txt, knox_testbench_beta1.txt)

-- the item editor counted an error for every bag (Foxel, Guyladriel, LBBz, 2026-10-25):
-- the game's error count before the editor opens, and after
local editorErrors0 = nil
local function errorCount()
    local ok, n = pcall(getLuaDebuggerErrorCount)
    return ok and tonumber(n) or nil
end

local function openEditorCounted(p)
    editorErrors0 = errorCount()
    openEditor(p)
end

local function checkEditorErrors()
    local n = errorCount()
    if not editorErrors0 or not n then return false, getText("IGUI_KnoxTB_Res_NoCount") end
    local w = KnoxEditor and KnoxEditor.instance
    local e = KnoxEditorData and KnoxEditorData.byType("Base.Bag_Schoolbag")
    local grp = e and e.grp or "-"
    return n == editorErrors0 and grp == "Grp_back",
        getText("IGUI_KnoxTB_Res_EdErrors", tostring(n - editorErrors0), grp, w and "+" or "-")
end

-- Stage 2 of the Steam reports (2026-10-28) ------------------------------------------

-- a white outline saved black (糕级冻雾): the options' colours; Knox's cell colour in
-- one of them is the old fault's mark (the swatch painted, then read back on "Apply")
local function checkColors()
    local cell = T.color.cell
    local ok, out = true, {}
    for _, name in ipairs({"getObjectHighlitedColor", "getWorldItemHighlightColor", "getGoodHighlitedColor",
                           "getBadHighlitedColor", "getTargetColor", "getNoTargetColor"}) do
        local okc, c = pcall(function() return getCore()[name](getCore()) end)
        if okc and c then
            local r, g, b = c:getR(), c:getG(), c:getB()
            if math.abs(r - cell.r) < 0.01 and math.abs(g - cell.g) < 0.01 and math.abs(b - cell.b) < 0.01 then ok = false end
            table.insert(out, string.format("%s %.2f/%.2f/%.2f", string.sub(name, 4, -6), r, g, b))
        end
    end
    print("[Knox] bench colours: " .. table.concat(out, ", "))
    return ok, getText("IGUI_KnoxTB_Res_Colors", table.concat(out, ", "))
end

-- eating, then a thing moved, the move cancelled (D, Love <3): the queue of actions
-- written to console.txt each time it changes, for 60 s
local watch = nil
local function queueTick()
    local w, p = watch, getSpecificPlayer(0)
    if not w or not p or getTimestampMs() > w.till then
        watch = nil
        Events.OnTick.Remove(queueTick)
        print("[Knox] bench queue: watch ends")
        return
    end
    local q = ISTimedActionQueue.getTimedActionQueue(p)
    local list = q and q.queue or {}
    local first, last = list[1], list[#list]
    if #list == w.n and first == w.first and last == w.last then return end
    w.n, w.first, w.last = #list, first, last
    local names = {}
    for i, a in ipairs(list) do names[i] = tostring(a.Type) end
    print("[Knox] bench queue " .. getTimestampMs() .. ": " .. (#names > 0 and table.concat(names, ", ") or "(empty)"))
end

function B.watchQueue()
    if not watch then Events.OnTick.Add(queueTick) end
    watch = {till = getTimestampMs() + 60000, n = -1}
    print("[Knox] bench queue: watch starts")
    halo(getSpecificPlayer(0), "IGUI_KnoxTB_WatchOn")
end

local FOOD = {"Base.Apple", "Base.Crisps", "Base.WaterBottle", "Base.TinnedBeans", "Base.TinOpener"}
local function giveFood(p) giveKit(p, FOOD) end

-- A flashlight and five batteries, each charged differently (the battery panel's
-- choice - the author, 2026-10-29).
local BATTERY_CHARGES = {0.92, 0.61, 0.4, 0.2, 0.08}
local function giveBatteries(p)
    local inv = p:getInventory()
    if inv:getCountTypeRecurse("Base.HandTorch") == 0 then tag(inv:AddItem("Base.HandTorch")) end
    for _, c in ipairs(BATTERY_CHARGES) do
        local it = tag(inv:AddItem("Base.Battery"))
        if it then pcall(function() it:setCurrentUsesFloat(c) end) end
    end
    dirtyAll()
end

--- Magazines and guns (the author, 2026-10-30): a pistol, its magazines empty and
--- with 7, rounds of it in the bag on the back (else the pockets), a shotgun and
--- shells, a revolver and its rounds, a laser; on the floor a box of the pistol's
--- rounds, a box of shells and rounds that fit none of these (.308).
local function giveGuns(p)
    local inv = p:getInventory()
    local back = p:getClothingItem_Back()
    local bag = back and back.getItemContainer and back:getItemContainer() or inv
    local function add(c, ft, n)
        local last = nil
        for _ = 1, n or 1 do
            if exists(ft) then last = tag(c:AddItem(ft)) end
        end
        return last
    end
    add(inv, "Base.Pistol")
    for _, n in ipairs({0, 7}) do
        local m = add(inv, "Base.9mmClip")
        if m then pcall(function() m:setCurrentAmmoCount(n) end) end
    end
    add(bag, "Base.Bullets9mm", 30)
    add(inv, "Base.Shotgun")
    add(inv, "Base.ShotgunShells", 12)
    add(inv, "Base.Revolver")
    add(inv, "Base.Bullets357", 12)
    add(inv, "Base.Laser")
    local sq = p:getCurrentSquare()
    if sq then
        B.dumped = B.dumped or {}
        for _, ft in ipairs({"Base.Bullets9mmBox", "Base.ShotgunShellsBox"}) do
            local it = exists(ft) and sq:AddWorldInventoryItem(ft, 0.5, 0.5, 0)
            if it then table.insert(B.dumped, tag(it)) end
        end
        for _ = 1, 20 do
            local it = exists("Base.308Bullets") and sq:AddWorldInventoryItem("Base.308Bullets", 0.4, 0.6, 0)
            if it then table.insert(B.dumped, tag(it)) end
        end
    end
    dirtyAll()
end

--- Things in every state (condition_v3, the author, 2026-10-31): a hammer at half, a
--- knife nearly worn out, a pistol at 20%, a broken screwdriver and socks, a water
--- bottle at 40%, a torch, a new knife.
local function giveWorn(p)
    local inv = p:getInventory()
    local function add(ft, frac, broken)
        local it = exists(ft) and tag(inv:AddItem(ft))
        if not it then return nil end
        if frac then pcall(function() it:setCondition(math.floor(it:getConditionMax() * frac + 0.5)) end) end
        if broken then pcall(function() it:setCondition(0) it:setBroken(true) end) end
        return it
    end
    add("Base.Hammer", 0.5)
    add("Base.KitchenKnife", 0.08)
    add("Base.Pistol", 0.2)
    add("Base.Screwdriver", nil, true)
    add("Base.Socks_Ankle", nil, true)
    add("Base.HuntingKnife")
    add("Base.HandTorch")
    local bottle = add("Base.WaterBottle")
    if bottle then
        pcall(function()
            local fc = bottle:getFluidContainer()
            fc:Empty()
            fc:addFluid("Water", fc:getCapacity() * 0.4)
        end)
    end
    dirtyAll()
end

--- For a stack: batteries at different charges, broken screwdrivers.
function B.giveWornStacks(p)
    local inv = p:getInventory()
    for _, f in ipairs({1, 0.5, 0.1}) do
        local it = exists("Base.Battery") and tag(inv:AddItem("Base.Battery"))
        if it then pcall(function() it:setCurrentUsesFloat(f) end) end
    end
    for _ = 1, 3 do
        local it = exists("Base.Screwdriver") and tag(inv:AddItem("Base.Screwdriver"))
        if it then pcall(function() it:setCondition(0) it:setBroken(true) end) end
    end
    dirtyAll()
end

-- The menu on R (ammo_live, the author, 2026-10-31): each gun as the mockup has it, in hand.
local function giveR(p, gunType, n, magType, spares, loose)
    local inv = p:getInventory()
    if not exists(gunType) then return nil end
    local gun = tag(inv:AddItem(gunType))
    pcall(function()
        if magType then gun:setContainsClip(true) end
        gun:setCurrentAmmoCount(n)
        if gun:haveChamber() then gun:setRoundChambered(true) end
    end)
    p:setPrimaryHandItem(gun)
    for _, s in ipairs(spares) do
        local m = exists(magType) and tag(inv:AddItem(magType))
        if m then
            pcall(function() m:setCurrentAmmoCount(s[1]) end)
            if s[2] then KnoxMagKnown.mark(m, p) end
        end
    end
    local at = gun:getAmmoType()
    local key = at and at:getItemKey()
    for _ = 1, loose do
        if key and exists(key) then tag(inv:AddItem(key)) end
    end
    dirtyAll()
    return gun
end

function B.giveRPistol(p)
    giveR(p, "Base.Pistol", 11, "Base.9mmClip", {{15, true}, {7, true}, {3, false}}, 47)
end

function B.giveRRifle(p)
    giveR(p, "Base.AssaultRifle", 22, "Base.556Clip", {{30, true}, {12, true}, {8, false}}, 95)
end

function B.giveRShotgun(p)
    giveR(p, "Base.Shotgun", 4, nil, {}, 19)
end

function B.giveRRevolver(p)
    giveR(p, "Base.Revolver", 5, nil, {}, 17)
end

--- Nothing in the hands: two magazines, loose rounds, a box.
function B.giveRBare(p)
    local inv = p:getInventory()
    p:setPrimaryHandItem(nil)
    p:setSecondaryHandItem(nil)
    for _, s in ipairs({{7, true}, {3, false}}) do
        local m = exists("Base.9mmClip") and tag(inv:AddItem("Base.9mmClip"))
        if m then
            pcall(function() m:setCurrentAmmoCount(s[1]) end)
            if s[2] then KnoxMagKnown.mark(m, p) end
        end
    end
    for _ = 1, 20 do
        if exists("Base.Bullets9mm") then tag(inv:AddItem("Base.Bullets9mm")) end
    end
    if exists("Base.Bullets9mmBox") then tag(inv:AddItem("Base.Bullets9mmBox")) end
    dirtyAll()
end

function B.giveRMany(p)
    local spares = {}
    for i = 1, 12 do spares[i] = {i, true} end
    giveR(p, "Base.Pistol", 11, "Base.9mmClip", spares, 30)
end

--- The gun in hand jams.
function B.jamR(p)
    local gun = p:getPrimaryHandItem()
    if gun and instanceof(gun, "HandWeapon") then gun:setJammed(true) end
end

--- Two pistols: the right hand's magazine full, the left's nearly empty.
function B.giveRTwo(p)
    local gun = giveR(p, "Base.Pistol", 15, "Base.9mmClip", {}, 0)
    local other = exists("Base.Pistol") and tag(p:getInventory():AddItem("Base.Pistol"))
    if gun and other then
        pcall(function()
            other:setContainsClip(true)
            other:setCurrentAmmoCount(2)
        end)
        p:setSecondaryHandItem(other)
    end
end

--- A pistol in hand and a magazine as found: not known, some rounds in it.
function B.giveHiddenFound(p)
    giveR(p, "Base.Pistol", 11, "Base.9mmClip", {{9, false}}, 0)
end

--- A water bottle at 40% in the inventory and one on the ground.
function B.giveWornFloor(p)
    local function fill(it)
        pcall(function()
            local fc = it:getFluidContainer()
            fc:Empty()
            fc:addFluid("Water", fc:getCapacity() * 0.4)
        end)
    end
    if not exists("Base.WaterBottle") then return end
    fill(tag(p:getInventory():AddItem("Base.WaterBottle")))
    local sq = p:getCurrentSquare()
    local it = instanceItem("Base.WaterBottle")
    fill(it)
    local w = sq and sq:AddWorldInventoryItem(it, 0.5, 0.5, 0)
    if w then table.insert(B.dumped, w) end
    dirtyAll()
end

-- a big stack moved, the game froze (sychmil): 500 bullets in one bag, an empty one
-- beside; the longest frame of the next 20 s
--- @return the full bag, the empty one
function B.ammo(player)
    local bags = {}
    for i = 1, 2 do
        local bag = tag(player:getInventory():AddItem("Base.Bag_DuffelBag"))
        if bag and i == 1 then
            for _ = 1, 500 do tag(bag:getItemContainer():AddItem("Base.Bullets9mm")) end
        end
        bags[i] = bag
    end
    dirtyAll()
    return bags[1], bags[2]
end

local hitch, hitchLast = nil, nil
local function hitchTick()
    local h, t = hitch, getTimestampMs()
    if not h then
        Events.OnTick.Remove(hitchTick)
        return
    end
    if h.prev then
        local dt = t - h.prev
        if dt > h.max then h.max = dt end
        if dt > 100 then h.long = h.long + 1 end
    end
    h.prev = t
    if t > h.till then
        hitch, hitchLast = nil, h
        Events.OnTick.Remove(hitchTick)
        print("[Knox] bench hitch: longest frame " .. h.max .. " ms, over 100 ms: " .. h.long)
        halo(getSpecificPlayer(0), "IGUI_KnoxTB_HitchDone", tostring(h.max), tostring(h.long))
    end
end

function B.hitch()
    hitchLast = nil
    if not hitch then Events.OnTick.Add(hitchTick) end
    hitch = {till = getTimestampMs() + 20000, max = 0, long = 0}
    halo(getSpecificPlayer(0), "IGUI_KnoxTB_HitchOn")
end

function B.checkHitch()
    local h = hitchLast
    if not h then return false, getText("IGUI_KnoxTB_Res_NoHitch") end
    return h.max < 250, getText("IGUI_KnoxTB_Res_Hitch", tostring(h.max), tostring(h.long))
end

-- The inventory's FPS (the author, 2026-10-28: the open screen, a big move, big
-- containers must not cost frames) - round 0, measuring: the counter's detailed
-- mode, and a piece of furniture nearby filled until its grid is full
function B.perfDetail()
    if not (KnoxPerf and KnoxPerf.setDetail) then return end
    local on = KnoxPerf.setDetail(not KnoxPerf.detail)
    halo(getSpecificPlayer(0), on and "IGUI_KnoxTB_PerfDetailOn" or "IGUI_KnoxTB_PerfDetailOff")
end

B.stuffed = B.stuffed or {}   -- {container, item}: what B.wardrobe put in
local WARDROBE = {"Base.Tshirt_DefaultTEXTURE", "Base.Socks_Ankle", "Base.Shirt_FormalWhite", "Base.Trousers_Denim",
                  "Base.Jacket_Padded", "Base.Hat_BaseballCap", "Base.Shoes_TrainerTINT", "Base.Bandage",
                  "Base.Pills", "Base.Pencil", "Base.Book", "Base.Magazine", "Base.Spoon", "Base.Nails"}

--- The biggest container of furniture within 3 squares (a wardrobe, a shelf, a counter).
local function nearFurniture(player)
    local sq = player:getCurrentSquare()
    if not sq then return nil end
    local best, bestCap = nil, -1
    for dx = -3, 3 do
        for dy = -3, 3 do
            local s = getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
            local objs = s and s:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                local o = objs:get(i)
                if not instanceof(o, "IsoDeadBody") and not instanceof(o, "IsoWorldInventoryObject") then
                    for c = 0, o:getContainerCount() - 1 do
                        local cont = o:getContainerByIndex(c)
                        local cap = cont and cont:getCapacity() or 0
                        if cap > bestCap then best, bestCap = cont, cap end
                    end
                end
            end
        end
    end
    return best
end

function B.wardrobe(player)
    local cont = player and nearFurniture(player)
    if not cont then
        halo(player, "IGUI_KnoxTB_WardrobeNone")
        return
    end
    local types = {}
    for _, ft in ipairs(WARDROBE) do
        if exists(ft) then table.insert(types, ft) end
    end
    if #types == 0 then return end
    -- things until Knox's grid of it has no free cell left (looked at every ten)
    local total, n, rounds = KnoxGrid.totalCells(cont, player), 0, 0
    while rounds < 40 and KnoxGrid.usedCells(cont) < total do
        rounds = rounds + 1
        for _ = 1, 10 do
            local it = cont:AddItem(types[ZombRand(#types) + 1])
            if it then
                table.insert(B.stuffed, {container = cont, item = tag(it)})
                n = n + 1
            end
        end
    end
    -- (looked into already: the measure is of a full one, not of its search)
    if KnoxLootPanel and KnoxLootPanel.markSeen then KnoxLootPanel.markSeen(cont) end
    halo(player, "IGUI_KnoxTB_WardrobeDone", tostring(n))
    dirtyAll()
end

function B.clearStuffed()
    for _, s in ipairs(B.stuffed) do
        if s.item:getContainer() == s.container then s.container:Remove(s.item) end
    end
    B.stuffed = {}
    dirtyAll()
end

local function checkPerfInv()
    local v = knoxJavaVersion and tonumber(knoxJavaVersion()) or 0
    local on = KnoxPerf ~= nil and KnoxPerf.on == true
    return on, getText("IGUI_KnoxTB_Res_PerfInv", tostring(on), tostring(KnoxPerf and KnoxPerf.detail == true),
        tostring(KnoxPerf and KnoxPerf.wrapped or 0), tostring(v))
end

-- The inventory's FPS measured by the bench itself (the author, 2026-10-28: the same
-- steps by hand for the fourth time): the screen closed; then open and left alone,
-- 500 bullets moved between two bags, 300 things on the floor - each of these twice
-- running, the old way and with the ready lists (T.listsOff; stage 1), so the two are
-- measured on the same scene. Each measured stretch lies between two marks in
-- knox_perf.txt ("auto: 2 idle, old" ... "auto: 2 end"); what the bench itself makes
-- (the bullets, the pile) is made outside them, and its own tick goes to the game
-- past the counter: what is measured is the inventory. The character and the mouse
-- are left alone the whole time.
local auto = nil
local AUTO_SPAN = 40000     -- a stretch measured: three whole 10 s blocks of the counter
local AUTO_SETTLE = 3000    -- (the screen or a window coming up: not measured)
local AUTO_MOVE_MAX = 20000 -- one move of the bullets, at the longest

local function autoMark(text)
    if KnoxPerf then KnoxPerf.mark("auto: " .. text) end
end

local autoTick
-- (the bench's tick straight to the game, not through the counter: not Knox's time)
local function autoTickOn(on)
    local add = KnoxPerf and KnoxPerf.origAdd and KnoxPerf.origAdd.OnTick
    local remove = KnoxPerf and KnoxPerf.origRemove and KnoxPerf.origRemove.OnTick
    if remove then remove(autoTick) else Events.OnTick.Remove(autoTick) end
    if on then
        if add then add(autoTick) else Events.OnTick.Add(autoTick) end
    end
end

--- Every tile of the full bag dropped onto the other one's tile (as a drag does it,
--- KnoxDrag's dropIntoBag): onto a stack there, else a place of its own.
local function moveAll(player, from, to)
    local w = KnoxContainerWindow and KnoxContainerWindow.isOpen(from)
    local view = (w and w.view and w.view.layout) and w.view or {layout = KnoxGrid.build(from:getInventory(), player)}
    local layout = KnoxGrid.build(to:getInventory(), player)
    local tiles = {}
    for _, e in ipairs(view.layout.placed) do
        if not e.ghost and not e.reserved then table.insert(tiles, e) end
    end
    for _, e in ipairs(tiles) do
        local x, y, r, joined = KnoxDrag.settle(layout, e)
        if x then
            KnoxDrag.moveTo(player, e, KnoxDrag.sourceOf(e, view), layout, x, y, r)
            if not joined then
                local tw, th = KnoxGrid.dims(e, r)
                layout:occupy({item = e.item, items = e.items, w = tw, h = th, reserved = true}, x, y, 0)
            end
        end
    end
end

--- The floor chosen in the surroundings list, as a click on it.
local function selectFloor(screen)
    local loot = screen and screen.loot
    if not loot then return end
    for _, c in ipairs(loot.containers or {}) do
        if c.container:getType() == "floor" then
            loot:select(c.container, true)
            return
        end
    end
end

local function lists(on)
    T.listsOff = not on or nil
end

--- The bullets back and forth between the bags until the stretch is over (a move
--- begun is waited for: the stretch ends between two moves).
local function moveLoop(a, player, _, t)
    if a.moving then
        local src = a.back and a.to or a.from
        if src:getInventory():getItems():size() > 0 and t - a.moveMs < AUTO_MOVE_MAX then return 500, true end
        a.moving, a.back, a.moves = false, not a.back, a.moves + 1
    end
    if t >= a.untilMs then return 0 end
    local src, dst = a.from, a.to
    if a.back then src, dst = a.to, a.from end
    moveAll(player, src, dst)
    a.moving, a.moveMs = true, t
    return 500, true
end

local function moveStart(name)
    return function(a, _, _, t)
        autoMark(name)
        a.untilMs, a.moves = t + AUTO_SPAN, 0
        return 0
    end
end

-- The steps in order: each does its part and says how long to wait (ms) before the
-- next one - or, with a second `true`, before it is done again.
local AUTO_STEPS = {
    function() autoMark("1 closed") return AUTO_SPAN end,
    function() autoMark("1 end") Knox.open(0) return AUTO_SETTLE end,
    function() lists(false) autoMark("2 idle, old") return AUTO_SPAN end,
    function() autoMark("2 end") lists(true) return 1000 end,
    function() autoMark("2 idle, lists") return AUTO_SPAN end,
    function(a, player) autoMark("2 end") a.from, a.to = B.ammo(player) return 1000 end,
    function(a)
        -- the full bag's window, as by hand: the stack is taken from there
        if a.from and KnoxContainerWindow and not KnoxContainerWindow.isOpen(a.from) then
            KnoxContainerWindow.toggle(a.from, 0)
        end
        lists(false)
        return AUTO_SETTLE
    end,
    moveStart("3 move, old"),
    moveLoop,
    function(a) autoMark("3 end (" .. a.moves .. " moves)") lists(true) return 1000 end,
    moveStart("3 move, lists"),
    moveLoop,
    function(a, player)
        autoMark("3 end (" .. a.moves .. " moves)")
        if KnoxContainerWindow then KnoxContainerWindow.closeAll() end
        B.dump(player)
        return 2000
    end,
    function(_, _, s) selectFloor(s) lists(false) return AUTO_SETTLE end,
    function() autoMark("4 floor, old") return AUTO_SPAN end,
    function() autoMark("4 end") lists(true) return 1000 end,
    function() autoMark("4 floor, lists") return AUTO_SPAN end,
    function() autoMark("4 end") return 0 end,
}

local function detail(on)
    if KnoxPerf and KnoxPerf.setDetail then KnoxPerf.setDetail(on) end
end

-- The same scenes once each, the ready lists on and the counter's detailed mode on
-- (stage 3, the grids - the author, 2026-10-29: what a grid's frame is made of, before
-- it is touched): the helpers' times and the draws by kind. About 2.5 minutes.
local AUTO_DETAIL = {
    function() Knox.open(0) return AUTO_SETTLE end,
    function() detail(true) autoMark("2 idle, detail") return AUTO_SPAN end,
    function(a, player) autoMark("2 end") a.from, a.to = B.ammo(player) return 1000 end,
    function(a)
        if a.from and KnoxContainerWindow and not KnoxContainerWindow.isOpen(a.from) then
            KnoxContainerWindow.toggle(a.from, 0)
        end
        return AUTO_SETTLE
    end,
    moveStart("3 move, detail"),
    moveLoop,
    function(a, player)
        autoMark("3 end (" .. a.moves .. " moves)")
        if KnoxContainerWindow then KnoxContainerWindow.closeAll() end
        B.dump(player)
        return 2000
    end,
    function(_, _, s) selectFloor(s) return AUTO_SETTLE end,
    function() autoMark("4 floor, detail") return AUTO_SPAN end,
    function() autoMark("4 end") return 0 end,
}

local function autoStop(player, mark, key)
    auto = nil
    lists(true)
    detail(false)
    autoMark(mark)
    halo(player, key)
end

function autoTick()
    local a = auto
    if not a then
        autoTickOn(false)
        return
    end
    local t = getTimestampMs()
    if t < a.at then return end
    local player = getSpecificPlayer(0)
    local s = KnoxScreen.instance
    -- (the character dead, or the screen closed by hand once it was opened: the run is off)
    if not player or player:isDead() or (a.step >= 2 and not s) then
        autoStop(player, "stopped", "IGUI_KnoxTB_AutoStopped")
        return
    end
    local fn = a.steps[a.step + 1]
    if not fn then
        if B.cleanup(player) then
            autoStop(player, "end", "IGUI_KnoxTB_AutoDone")
        else
            autoStop(player, "cleanup skipped", "IGUI_KnoxTB_AutoStopped")
        end
        return
    end
    local wait, again = fn(a, player, s, t)
    if not again then a.step = a.step + 1 end
    a.at = t + (wait or 0)
end

--- Start the run (`detailed`: the detailed one), or stop it when it goes.
function B.autoPerf(player, detailed)
    if auto then
        autoStop(player, "stopped", "IGUI_KnoxTB_AutoStopped")
        return
    end
    if not (KnoxPerf and KnoxPerf.on) then
        halo(player, "IGUI_KnoxTB_AutoNoPerf")
        return
    end
    if not B.cleanup(player) then return end
    if KnoxScreen.instance then KnoxScreen.instance:close() end
    autoMark("start")
    halo(player, "IGUI_KnoxTB_AutoOn")
    -- (5 s for the clean-up and the closing to settle before the first step)
    auto = {step = 0, at = getTimestampMs() + 5000, steps = detailed and AUTO_DETAIL or AUTO_STEPS}
    autoTickOn(true)
end

-- the menu radio's hiss went on in the game (FlamingDragon96)
local function checkHiss()
    local on = false
    pcall(function() on = getSoundManager():isPlayingUISound("KnoxRadioStatic") end)
    local inCar = getSpecificPlayer(0) ~= nil and getSpecificPlayer(0):getVehicle() ~= nil
    return not on or inCar, getText("IGUI_KnoxTB_Res_Hiss", tostring(on), tostring(T.settings["menu.radio"] or "0"), tostring(inCar))
end

-- the winter bar (the author, 2026-10-31): which scene the menu has now, how many
-- of its models were made, and which one is kept for the season
local function checkBar()
    local s = KnoxMenuScene and KnoxMenuScene.instance
    local name = s and s.Type or "-"
    local kept = "-"
    pcall(function()
        local r = KnoxStorage.reader(KnoxMenuPlace.FILE)
        if r then
            r:readLine()
            kept = string.gsub(tostring(r:readLine() or "-"), "\t", " ")
            r:close()
        end
    end)
    return s ~= nil, getText("IGUI_KnoxTB_Res_Bar", name, tostring(s and s.objects and #s.objects or 0), kept)
end

--- Things going back to their place (KnoxHome): what waits to go back, what places wait
--- in the test backpack.
local function checkHome(player)
    local L = B.layout(player)
    if not L then return noBag() end
    local held, homes = 0, 0
    for _, e in ipairs(L.placed) do
        if e.held then held = held + 1 end
    end
    for _ in pairs(KnoxHome and KnoxHome.homes or {}) do homes = homes + 1 end
    return true, getText("IGUI_KnoxTB_Res_Home", homes, held, tostring(T.switch("home")))
end

-- Furniture placed from anywhere (the author, 2026-11-09: "Place" wherever the thing is,
-- the Knox screen hides while the spot is picked). A chair as a world-sprite item, the way
-- the game's debug menu makes one. (furniture_seating_indoor_01_0 was half a red sofa - the author
-- 2026-11-10: "only one part, it cannot be placed"): the first one-tile moveable named a chair.
local function chairSprite()
    if B.chairSprite then return B.chairSprite end
    local any = nil
    for set = 1, 3 do
        for i = 0, 63 do
            local name = string.format("furniture_seating_indoor_%02d_%d", set, i)
            local spr = getSprite(name)
            local props = spr and spr:getProperties()
            if props and props:has("IsMoveAble") and spr:getSpriteGrid() == nil then
                local custom = props:has("CustomName") and props:get("CustomName") or ""
                if string.find(string.lower(custom), "chair", 1, true) then
                    B.chairSprite = name
                    return name
                end
                any = any or name
            end
        end
    end
    B.chairSprite = any
    return any
end

local function newChair()
    local spr = chairSprite()
    local it = spr and instanceItem("Moveables.Moveable")
    if it and it:ReadFromWorldSprite(spr) then return tag(it) end
    return nil
end

local function placeInBag(player, playerNum)
    if not B.bag(player) then B.prepare(player, playerNum) end
    local bag = B.bag(player)
    local it = bag and newChair()
    if it then bag:getInventory():AddItem(it) end
    dirtyAll()
end

local function placeInHands(player)
    local it = newChair()
    if not it then return end
    player:getInventory():AddItem(it)
    player:setPrimaryHandItem(it)
    player:setSecondaryHandItem(it)
    dirtyAll()
end

local function placeNear(player)
    local cont = nearFurniture(player)
    if not cont then
        halo(player, "IGUI_KnoxTB_WardrobeNone")
        return
    end
    local it = newChair()
    if it then cont:AddItem(it) end
    dirtyAll()
end

--- Where the bench's chairs are now (the check of the three place_* points).
local function checkPlace(player)
    local bag, hands, inv, near = 0, 0, 0, 0
    local function count(cont, into)
        local items = cont and cont:getItems()
        local n = 0
        for i = 0, (items and items:size() or 0) - 1 do
            local it = items:get(i)
            if it:getModData().knoxBench and instanceof(it, "Moveable") then n = n + 1 end
        end
        return into + n
    end
    local b = B.bag(player)
    bag = count(b and b:getInventory(), bag)
    inv = count(player:getInventory(), inv)
    local h = player:getPrimaryHandItem()
    if h and h:getModData().knoxBench and instanceof(h, "Moveable") then hands = 1 end
    near = count(nearFurniture(player), near)
    return true, getText("IGUI_KnoxTB_Res_Place", bag, hands, inv, near)
end

-- The hero for the menu on the game's 42.22 (the author's console 2026-11-09: it was not written
-- since the update - NoSuchMethodError; jar v150).
B.snapWritten = nil
local function checkSnap()
    local v = knoxJavaVersion and tonumber(knoxJavaVersion()) or 0
    local ok = v >= 150 and B.snapWritten == true
    local w = B.snapWritten == nil and "-" or tostring(B.snapWritten)
    return ok, getText("IGUI_KnoxTB_Res_Snap", tostring(v), w)
end

-- Mending clothes (rama 2026-11-04: looked for it in Knox's 3D "Inspect"; the game's one is named
-- "Holes and patches" now): a shirt with holes and what mends it, into the pockets.
local function sewKit(player)
    local inv = player:getInventory()
    local shirt = tag(inv:AddItem("Base.Shirt_FormalWhite"))
    if shirt and shirt.addRandomHole then
        shirt:addRandomHole()
        shirt:addRandomHole()
    end
    for _, ft in ipairs({"Base.Needle", "Base.Thread", "Base.DenimStrips", "Base.DenimStrips", "Base.DenimStrips"}) do
        if exists(ft) then tag(inv:AddItem(ft)) end
    end
    dirtyAll()
end

-- Eating and a move at once (D and Love <3, Steam, 2026-11-03: a move queued while eating shows
-- as waiting, then is cancelled when the eating ends; not seen on the bench 2026-10-28). Food that
-- leaves something behind (a can) and a drink, into the test backpack; the game prints
-- "bugged action ... cleared queue" when it drops the whole queue.
local function eatKit(player, playerNum)
    if not B.bag(player) then B.prepare(player, playerNum) end
    local bag = B.bag(player)
    if not bag then return end
    local inv = bag:getInventory()
    for _, ft in ipairs({"Base.Apple", "Base.WaterBottle", "Base.OpenBeans", "Base.Crisps"}) do
        if exists(ft) then tag(inv:AddItem(ft)) end
    end
    dirtyAll()
end

-- (all the earlier points taken off by the author, 2026-11-07: "it is all cluttered";
-- their marks are kept in Zomboid/Lua/knox_testbench_beta16.txt; the home_* points passed
-- on 2026-11-09 are kept in knox_testbench_home.txt, the ones passed 2026-11-10 in knox_testbench_1110.txt,
-- place_bag passed 2026-11-13 in knox_testbench_place.txt, the author's list of 2026-11-13
-- passed the same day in knox_testbench_list1311.txt and knox_testbench_list1311b.txt;
-- glass_red dropped: the game itself wants a thing in hand, the author kept it so;
-- count_stack passed 2026-11-14, kept in knox_testbench_count1411.txt)
-- Stacks for the count's plate (the author 2026-11-14): 12 nails alike, three keys to
-- different doors (a stack of unlike things: its count in sand).
local function giveStacks(p)
    local inv = p:getInventory()
    if exists("Base.Nails") then
        for _ = 1, 12 do tag(inv:AddItem("Base.Nails")) end
    end
    if exists("Base.Key1") then
        for i = 1, 3 do
            local k = tag(inv:AddItem("Base.Key1"))
            if k then pcall(function() k:setKeyId(7300 + i) end) end
        end
    end
    dirtyAll()
end

-- The hotbar and the gun's parts (the author 2026-11-14). A thing hung on the hotbar at once:
-- on a slot named `want` (Back) if it fits there, else on the first free one it fits.
local function hangOn(p, item, want)
    local hb = getPlayerHotbar(p:getPlayerNum())
    local kind = item and item:getAttachmentType()
    if not hb or not kind or not hb.availableSlot then return end
    local pick
    for i, slot in pairs(hb.availableSlot) do
        if not hb.attachedItems[i] and slot.def.attachments[kind] and hb:canBeAttached(slot, item) then
            if want and slot.def.name == want then pick = i break end
            pick = pick or i
        end
    end
    if not pick then return end
    local slot = hb.availableSlot[pick]
    hb:attachItem(item, slot.def.attachments[kind], pick, slot.def, false)
end

--- The hands and the back set (empties them first: what was there goes into the pockets).
local function handsBack(p, inHands, onBack, onBelt)
    if not B.bag(p) then B.prepare(p, p:getPlayerNum()) end
    local hb = getPlayerHotbar(p:getPlayerNum())
    if hb then
        for i, it in pairs(hb.attachedItems) do
            if hb.availableSlot[i] and hb.availableSlot[i].def.name == "Back" then hb:removeItem(it, false) end
        end
    end
    local inv = p:getInventory()
    p:setPrimaryHandItem(nil)
    p:setSecondaryHandItem(nil)
    if onBack and exists(onBack) then hangOn(p, tag(inv:AddItem(onBack)), "Back") end
    if onBelt and exists(onBelt) then hangOn(p, tag(inv:AddItem(onBelt)), nil) end
    if inHands and exists(inHands) then
        local it = tag(inv:AddItem(inHands))
        p:setPrimaryHandItem(it)
        p:setSecondaryHandItem(it)
    end
    if hb then hb:reloadIcons() end
    dirtyAll()
end

--- A pistol with a laser on it and a red dot beside, into the pockets.
local function gunParts(p)
    local inv = p:getInventory()
    local gun = exists("Base.Pistol") and tag(inv:AddItem("Base.Pistol"))
    if gun then pcall(function() gun:attachWeaponPart(instanceItem("Base.Laser"), true) end) end
    if exists("Base.RedDot") then tag(inv:AddItem("Base.RedDot")) end
    dirtyAll()
end

--- What the hands and the back hold now.
local function checkHands(p)
    local h = p:getPrimaryHandItem()
    local hb = getPlayerHotbar(p:getPlayerNum())
    local back = "-"
    if hb then
        for i, it in pairs(hb.attachedItems) do
            if hb.availableSlot[i] and hb.availableSlot[i].def.name == "Back" then back = it:getDisplayName() end
        end
    end
    return true, getText("IGUI_KnoxTB_Res_Hands", h and h:getDisplayName() or "-", back)
end

--- A shoulder holster worn and a double-barrel in both hands, shells in the pockets (the game's
--- own bug in loading, KnoxReloadFix).
local function holsterGun(p)
    handsBack(p, "Base.DoubleBarrelShotgun", nil, nil)
    local inv = p:getInventory()
    if exists("Base.HolsterShoulder") then
        local h = tag(inv:AddItem("Base.HolsterShoulder"))
        if h then pcall(function() p:setWornItem(h:getBodyLocation(), h) end) end
    end
    if exists("Base.ShotgunShells") then
        for _ = 1, 6 do tag(inv:AddItem("Base.ShotgunShells")) end
    end
    triggerEvent("OnClothingUpdated", p)
    dirtyAll()
end

--- Boxes of rounds into the backpack: two of 9 mm, one of shells.
local function ammoBoxes(p)
    if not B.bag(p) then B.prepare(p, p:getPlayerNum()) end
    local bag = B.bag(p)
    local inv = bag and bag:getInventory() or p:getInventory()
    for _, ft in ipairs({"Base.Bullets9mmBox", "Base.Bullets9mmBox", "Base.ShotgunShellsBox"}) do
        if exists(ft) then tag(inv:AddItem(ft)) end
    end
    dirtyAll()
end

--- A rifle in both hands with an empty magazine in it, two empty magazines and 60 rounds in
--- the backpack.
local function rifleMags(p)
    handsBack(p, "Base.AssaultRifle", nil, nil)
    local gun = p:getPrimaryHandItem()
    if gun then pcall(function() gun:setContainsClip(true) gun:setCurrentAmmoCount(0) end) end
    local bag = B.bag(p)
    local inv = bag and bag:getInventory() or p:getInventory()
    for _ = 1, 2 do
        local m = exists("Base.556Clip") and tag(inv:AddItem("Base.556Clip"))
        if m then pcall(function() m:setCurrentAmmoCount(0) end) end
    end
    if exists("Base.556Bullets") then
        for _ = 1, 60 do tag(inv:AddItem("Base.556Bullets")) end
    end
    dirtyAll()
end

-- 1.0 audit (author, 2026-12-13). These scenes only create marked
-- inventory items on an explicit click. No floor pile, time or settings
-- changes. The test containers stay in the pockets, never auto-equipped.
local audit = {}

function audit.find(player, role, ft)
    local list = player:getInventory():getItems()
    for i = 0, list:size() - 1 do
        local it = list:get(i)
        if it:getModData().knoxAudit == role and (not ft or it:getFullType() == ft) then return it end
    end
end

function audit.give(inv, ft, role)
    local it = tag(inv:AddItem(ft))
    if it then it:getModData().knoxAudit = role end
    return it
end

function audit.bag(player, ft, role)
    if audit.find(player, role) then return nil end
    if not exists(ft) or not exists("Base.Amethyst") then return nil end
    local bag = audit.give(player:getInventory(), ft, role)
    return bag and bag:getInventory()
end

-- Place a real stack on the next free cell. The first item gives us the
-- actual stack limit, including any overrides installed by the author.
function audit.stack(L, kind, n)
    local it = audit.give(L.container, "Base.Amethyst", kind)
    if not it then return false end
    local w, h = KnoxFootprint.get(it)
    local cap = KnoxGrid.stackLimit(it)
    if w ~= 1 or h ~= 1 or not KnoxGrid.isStackable(it) or cap < 6 or cap > 200 then return false end
    local e = {item = it, items = {it}, w = w, h = h}
    local x, y, r = L:findFree(e)
    if not x then return false end
    for i = 2, n or cap - 1 do
        local nextItem = audit.give(L.container, "Base.Amethyst", kind)
        if not nextItem then return false end
        e.items[i] = nextItem
    end
    local id = KnoxGrid.newStackId()
    KnoxGrid.setStackId(e.items, id)
    for _, member in ipairs(e.items) do
        local md = member:getModData()
        md.knoxAuditID = id
        md.knoxAuditX, md.knoxAuditY, md.knoxAuditR = x, y, r or 0
    end
    KnoxGrid.writePlace(e, L.key, x, y, r)
    L:occupy(e, x, y, r)
    return true
end

function audit.fillPouch(player, pouch, source)
    local G = KnoxGrid
    local L = G.build(pouch, player, true)
    if L.free or L.cols * L.rows > 100 or not audit.stack(L, "target") then return false end
    -- Fill all other cells with light 1x1 tiles, respecting shaped grids.
    local blank = {w = 1, h = 1}
    for _ = 1, L.cols * L.rows do
        local x, y, r = L:findFree(blank)
        if not x then break end
        local it = audit.give(pouch, "Base.Paperclip", "filler")
        if not it then return false end
        local w, h = KnoxFootprint.get(it)
        if w ~= 1 or h ~= 1 then return false end
        local e = {item = it, items = {it}, w = w, h = h}
        G.setStackId(e.items, G.newStackId())
        G.writePlace(e, L.key, x, y, r)
        L:occupy(e, x, y, r)
    end
    local src = G.build(source, player, true)
    return audit.stack(src, "one", 1) and audit.stack(src, "two", 1) and audit.stack(src, "five", 5)
        and pouch:hasRoomFor(player, src.placed[1].item)
end

function audit.kit(player)
    if KnoxGrid.free() then return halo(player, "IGUI_KnoxTB_AuditLimited") end
    if audit.find(player, "pouch") or audit.find(player, "source") then
        return halo(player, "IGUI_KnoxTB_AuditExists")
    end
    local pouch = audit.bag(player, "Base.Bag_FannyPackFront", "pouch")
    local src = audit.bag(player, "Base.Bag_Schoolbag", "source")
    local ok = pouch and src and exists("Base.Paperclip") and audit.fillPouch(player, pouch, src)
    dirtyAll()
    halo(player, ok and "IGUI_KnoxTB_AuditReady" or "IGUI_KnoxTB_AuditUnable")
end

function audit.pending()
    return busy(getSpecificPlayer(0))
end

function audit.checkPouch(player, moved)
    if audit.pending() then return false, getText("IGUI_KnoxTB_AuditBusy") end
    local bag, src = audit.find(player, "pouch"), audit.find(player, "source")
    if not bag or not src or KnoxGrid.free() then return false, getText("IGUI_KnoxTB_AuditNoKit") end
    local target, source = bag:getInventory(), src:getInventory()
    local cap, n, whole, count, ok = 0, 0, 0, 0, true
    for _, inv in ipairs({target, source}) do
        local L = KnoxGrid.build(inv, player, true)
        if inv == target and L:findFree({w = 1, h = 1}) then ok = false end
        for _, e in ipairs(L.placed) do
            if e.overflow or e.ghost or e.reserved then ok = false end
            for _, it in ipairs(e.items) do
                local md = it:getModData()
                if md.knoxAudit and it:getFullType() == "Base.Amethyst" then
                    count = count + 1
                    cap = KnoxGrid.stackLimit(it)
                    if inv == target then n = n + 1 end
                    if inv == target and (md.knoxAudit == "one" or md.knoxAudit == "two") and md.knoxS ~= e.item:getModData().knoxS then ok = false end
                    if md.knoxAudit == "five" and inv == source and #e.items == 5 then whole = whole + 1 end
                    if inv == source or md.knoxAudit == "target" then
                        if md.knoxS ~= md.knoxAuditID or e.x ~= md.knoxAuditX or e.y ~= md.knoxAuditY
                            or (e.r or 0) ~= md.knoxAuditR then ok = false end
                    end
                    local saved = md.knox
                    if not KnoxGrid.validPlace(saved) or saved.k ~= L.key or saved.x ~= e.x or saved.y ~= e.y
                        or (saved.r or 0) ~= (e.r or 0) then ok = false end
                    if inv == target and #e.items ~= cap - 1 + moved then ok = false end
                    if md.knoxP then ok = false end
                end
            end
        end
    end
    return ok and cap > 0 and n == cap - 1 + moved and count == cap + 6 and whole == 5,
        getText("IGUI_KnoxTB_AuditStack", n, cap, count - n, count)
end

function audit.joined(player)
    local ok, message = audit.checkPouch(player, 1)
    if ok then
        -- The transfer itself, not just the kit, must survive a save. Only
        -- the two bags made by this bench participate (QA, 2026-12-13).
        local bag, src = audit.find(player, "pouch"), audit.find(player, "source")
        local md = bag:getModData()
        if md.knoxAuditSource ~= src:getID() then
            md.knoxAuditSource = src:getID()
            audit.joinedHere = bag:getID()
        end
    end
    return ok, message
end

function audit.reloaded(player)
    local bag, src = audit.find(player, "pouch"), audit.find(player, "source")
    if not bag or not src or bag:getModData().knoxAuditSource ~= src:getID() then
        return false, getText("IGUI_KnoxTB_AuditJoinFirst")
    end
    if audit.joinedHere == bag:getID() then return false, getText("IGUI_KnoxTB_AuditReloadFirst") end
    return audit.checkPouch(player, 1)
end

-- Count actual tiles, not the grid capacity. Ignore a hand's reserved
-- silhouette but refuse a check during a transfer. Compare each item's
-- footprint to the active cell map and detect duplicate item identities.
function audit.inspect(L)
    local n, bad, seen = 0, 0, {}
    for _, e in ipairs(L.placed) do
        if not e.ghost and not e.reserved then
            local w, h = KnoxGrid.dims(e, e.r)
            if not e.overflow then
                for y = e.y, e.y + h - 1 do
                    for x = e.x, e.x + w - 1 do
                        if L:cellAt(x, y) ~= e then bad = bad + 1 end
                    end
                end
            end
            for _, it in ipairs(e.items) do
                if seen[it] then bad = bad + 1 end
                seen[it] = true
                n = n + 1
            end
        end
    end
    return n, bad
end

-- Seed an empty test bag with gaps using the real column count. Repeated
-- runs compact this bag alone. Never sort a bag holding anything else.
local STRESS_N = 600
function audit.stress(player)
    if not KnoxGrid.free() then return halo(player, "IGUI_KnoxTB_AuditFree") end
    if audit.find(player, "large") then return halo(player, "IGUI_KnoxTB_AuditExists") end
    local inv = audit.bag(player, "Base.Bag_DuffelBag", "large")
    if not inv then return halo(player, "IGUI_KnoxTB_AuditUnable") end
    local L = KnoxGrid.build(inv, player, true)
    audit.ms = nil
    for i = 0, STRESS_N - 1 do
        local it = audit.give(inv, "Base.Amethyst", "largeItem")
        if not it then return halo(player, "IGUI_KnoxTB_AuditUnable") end
        local w, h = KnoxFootprint.get(it)
        if w ~= 1 or h ~= 1 then return halo(player, "IGUI_KnoxTB_AuditUnable") end
        local e = {item = it, items = {it}}
        KnoxGrid.setStackId(e.items, KnoxGrid.newStackId())
        KnoxGrid.writePlace(e, L.key, i % L.cols, 2 * math.floor(i / L.cols) + 1, 0)
    end
    dirtyAll()
    halo(player, "IGUI_KnoxTB_AuditReady")
end

function audit.large(player)
    local bag = audit.find(player, "large")
    if not bag or not KnoxGrid.free() or audit.pending() then return end
    local inv = bag:getInventory()
    local items = inv:getItems()
    if items:size() ~= STRESS_N then return end
    for i = 0, items:size() - 1 do
        if items:get(i):getModData().knoxAudit ~= "largeItem" then return end
    end
    return KnoxGrid.build(inv, player, true)
end

function audit.compact(player)
    local L = audit.large(player)
    if not L or #L.placed ~= STRESS_N then return halo(player, "IGUI_KnoxTB_AuditNoStress") end
    local view = {layout = L, container = L.container, markDirty = function() end}
    local before = getTimestampMs()
    KnoxOrder.compact(view)
    audit.ms, audit.measured = getTimestampMs() - before, L.key
    dirtyAll()
    print("[Knox] bench: compact " .. STRESS_N .. " tiles, " .. audit.ms .. " ms")
    halo(player, "IGUI_KnoxTB_AuditTime", audit.ms)
end

function audit.checkStress(player)
    local L = audit.large(player)
    if not L then return false, getText("IGUI_KnoxTB_AuditNoStress") end
    if audit.ms == nil or audit.measured ~= L.key then return false, getText("IGUI_KnoxTB_AuditCompactFirst") end
    local n, bad = audit.inspect(L)
    for i = 0, STRESS_N - 1 do
        if not L:cellAt(i % L.cols, math.floor(i / L.cols)) then bad = bad + 1 end
    end
    return n == STRESS_N and #L.placed == n and bad == 0,
        getText("IGUI_KnoxTB_AuditDense", n, bad, tostring(audit.ms))
end

-- Check the pages at open time and count errors until the author checks.
function audit.settings()
    audit.videoErrors = errorCount()
    audit.videoOk, audit.videoText = false, nil
    openSettings()
    audit.videoOk, audit.videoText = checkSettings()
end

function audit.video()
    if not audit.videoOk then return false, audit.videoText or getText("IGUI_KnoxTB_AuditOpen") end
    local n = errorCount()
    if not n or not audit.videoErrors then return false, getText("IGUI_KnoxTB_Res_NoCount") end
    return n == audit.videoErrors, getText("IGUI_KnoxTB_AuditErrors", n - audit.videoErrors)
end

function audit.pack(player)
    if audit.find(player, "regular") then return halo(player, "IGUI_KnoxTB_AuditExists") end
    local inv = audit.bag(player, BAG, "regular")
    if not inv then return halo(player, "IGUI_KnoxTB_AuditUnable") end
    local bag = inv:getContainingItem()
    bag:getModData().knoxBenchBag = true
    for _, ft in ipairs({"Base.HandTorch", "Base.Battery", "Base.WaterBottle", "Base.Book", "Base.Pencil",
            "Base.Socks_Ankle", "Base.Shirt_FormalWhite", "Base.Bandage", "Base.Bandage", "Base.Bandage"}) do
        if not exists(ft) or not audit.give(inv, ft, "sample") then return halo(player, "IGUI_KnoxTB_AuditUnable") end
    end
    dirtyAll()
    halo(player, "IGUI_KnoxTB_AuditReady")
end

-- Save only scalar ids and coordinates, never the character or the bag.
-- Compare the real tile after the author's action (audit, 2026-12-13).
function audit.rememberTorch(player)
    audit.torch = nil
    if audit.pending() then return halo(player, "IGUI_KnoxTB_AuditBusy") end
    local bag = audit.find(player, "regular")
    if not bag then return halo(player, "IGUI_KnoxTB_AuditNeedPack") end
    local it = audit.find(player, "sample", "Base.HandTorch")
    if it and T.switch("home")
        and (it == player:getPrimaryHandItem() or it == player:getSecondaryHandItem()) then
        local hp = it:getModData().knoxH
        local L = KnoxGrid.build(bag:getInventory(), player, true)
        if KnoxGrid.validPlace(hp) and hp.k == L.key then
            audit.torch = {bag = bag:getID(), id = it:getID(), x = hp.x, y = hp.y, r = hp.r or 0}
            return halo(player, "IGUI_KnoxTB_AuditRemembered")
        end
    end
    halo(player, "IGUI_KnoxTB_AuditNeedTorch")
end

function audit.returned(player)
    if audit.pending() then return false, getText("IGUI_KnoxTB_AuditBusy") end
    local bag, mark = audit.find(player, "regular"), audit.torch
    if not mark or not bag or mark.bag ~= bag:getID() then return false, getText("IGUI_KnoxTB_AuditRemember") end
    local inv = bag:getInventory()
    local L = KnoxGrid.build(inv, player, true)
    local e = L:cellAt(mark.x, mark.y)
    local it = e and e.item
    local md = it and it:getModData()
    local ok = it and it:getID() == mark.id and it:getContainer() == inv and not md.knoxP and not md.knoxH
        and not e.ghost and not e.reserved and not e.held and not e.overflow
        and e.x == mark.x and e.y == mark.y and (e.r or 0) == mark.r
        and it ~= player:getPrimaryHandItem() and it ~= player:getSecondaryHandItem()
    return ok or false, getText(ok and "IGUI_KnoxTB_AuditSame" or "IGUI_KnoxTB_AuditMissing", mark.x + 1, mark.y + 1)
end

function audit.matches(player)
    if audit.pending() then return false, getText("IGUI_KnoxTB_AuditBusy") end
    local bag = audit.find(player, "regular")
    local inv = bag and bag:getInventory()
    local saved = inv and KnoxOrder.layoutOf(inv)
    if not saved or #saved.e == 0 then return false, getText("IGUI_KnoxTB_AuditNoLayout") end
    local L = KnoxGrid.build(inv, player, true)
    local matches, seen = 0, {}
    for _, slot in ipairs(saved.e) do
        if type(slot) == "table" and type(slot.x) == "number" and type(slot.y) == "number" then
            local e = L:cellAt(slot.x, slot.y)
            if e and not seen[e] and not e.ghost and not e.reserved and e.item:getFullType() == slot.t
                and e.x == slot.x and e.y == slot.y and (e.r or 0) == (slot.r or 0) then
                matches, seen[e] = matches + 1, true
            end
        end
    end
    return matches == #saved.e, getText("IGUI_KnoxTB_AuditLayout", matches, #saved.e)
end

-- Stage a displaced light in the tagged backpack only. Sorting is left
-- to the real bag window, including its refresh (author, 2026-12-14).
function audit.displace(player)
    if audit.pending() then return halo(player, "IGUI_KnoxTB_AuditBusy") end
    local bag = audit.find(player, "regular")
    if not bag then
        audit.pack(player)
        bag = audit.find(player, "regular")
    end
    if not bag then return end
    local inv = bag:getInventory()
    local items = inv:getItems()
    if items:size() ~= 10 then return halo(player, "IGUI_KnoxTB_AuditFresh") end
    for i = 0, items:size() - 1 do
        if items:get(i):getModData().knoxAudit ~= "sample" then return halo(player, "IGUI_KnoxTB_AuditFresh") end
    end
    local L = KnoxGrid.build(inv, player)
    for _, e in ipairs(L.placed) do
        if e.item:getFullType() == "Base.HandTorch" and not e.overflow and not KnoxActions.isLocked(e) then
            local x, y, r = L:findFree(e)
            if not x then break end
            if KnoxOrder.layoutOf(inv) then
                if not audit.matches(player) then return halo(player, "IGUI_KnoxTB_AuditSortFirst") end
            else
                KnoxOrder.saveLayout({layout = L, container = inv, markDirty = function() end})
                if not audit.matches(player) then break end
            end
            audit.shifted = {bag = bag:getID(), id = e.item:getID(), x = e.x, y = e.y, r = e.r or 0}
            KnoxGrid.writePlace(e, L.key, x, y, r)
            dirtyAll()
            return halo(player, "IGUI_KnoxTB_AuditShifted", e.x + 1, e.y + 1)
        end
    end
    halo(player, "IGUI_KnoxTB_AuditFresh")
end

function audit.template(player)
    local bag, pos = audit.find(player, "regular"), audit.shifted
    if not bag or not pos or bag:getID() ~= pos.bag then return false, getText("IGUI_KnoxTB_AuditPrepare") end
    local ok, text = audit.matches(player)
    if not ok then return false, text end
    local e = KnoxGrid.build(bag:getInventory(), player, true):cellAt(pos.x, pos.y)
    if not e or e.item:getID() ~= pos.id or e.x ~= pos.x or e.y ~= pos.y or (e.r or 0) ~= pos.r then
        return false, getText("IGUI_KnoxTB_AuditSortFirst")
    end
    return true, text
end

function audit.afterSort(player)
    local L = audit.large(player)
    if not L then return false, getText("IGUI_KnoxTB_AuditNoStress") end
    local n, bad = audit.inspect(L)
    local e = L.placed[1]
    local cap = e and KnoxGrid.stackLimit(e.item) or 0
    local expected = cap > 0 and math.ceil(STRESS_N / cap) or 0
    for _, tile in ipairs(L.placed) do
        if tile.overflow or #tile.items > cap then bad = bad + 1 end
    end
    return n == STRESS_N and #L.placed == expected and bad == 0,
        getText("IGUI_KnoxTB_AuditMerged", n, #L.placed, expected)
end

function audit.water(player)
    if audit.pending() then return halo(player, "IGUI_KnoxTB_AuditBusy") end
    local old, pot = audit.find(player, "bottle"), audit.find(player, "pan")
    if old or pot then
        if not (old and pot and old:getFluidContainer() and pot:getFluidContainer() and KnoxFluidWindow and ISFluidContainer) then
            return halo(player, "IGUI_KnoxTB_AuditNoWater")
        end
        local w = KnoxFluidWindow.open(player, ISFluidContainer:new(old:getFluidContainer()), true)
        w:setSide(w.right, pot)
        return
    end
    if not (KnoxFluidWindow and ISFluidContainer and FluidType and exists("Base.WaterBottle") and exists("Base.Pot")) then
        return halo(player, "IGUI_KnoxTB_AuditUnable")
    end
    local inv = player:getInventory()
    local bottle = audit.give(inv, "Base.WaterBottle", "bottle")
    local pan = audit.give(inv, "Base.Pot", "pan")
    local left, right = bottle and bottle:getFluidContainer(), pan and pan:getFluidContainer()
    dirtyAll()
    if not (left and right and left:getCapacity() >= 0.8 and right:getCapacity() >= 0.8) then
        return halo(player, "IGUI_KnoxTB_AuditUnable")
    end
    -- Only the two new test items are filled/emptied.
    left:Empty()
    right:Empty()
    left:addFluid(FluidType.Water, 0.8)
    if math.abs(left:getAmount() - 0.8) > 0.0005 then return halo(player, "IGUI_KnoxTB_AuditUnable") end
    local w = KnoxFluidWindow.open(player, ISFluidContainer:new(left), true)
    w:setSide(w.right, pan)
end

function audit.poured(player)
    if audit.pending() then return false, getText("IGUI_KnoxTB_AuditBusy") end
    local bottle, pan = audit.find(player, "bottle"), audit.find(player, "pan")
    local left, right = bottle and bottle:getFluidContainer(), pan and pan:getFluidContainer()
    if not (left and right) then return false, getText("IGUI_KnoxTB_AuditNoWater") end
    local a, b = math.floor(left:getAmount() * 1000 + 0.5), math.floor(right:getAmount() * 1000 + 0.5)
    return a == 400 and b == 400, getText("IGUI_KnoxTB_AuditWater", a, b)
end

-- Only situations that need real input, a save or a visible frame (author, 2026-12-14).
B.POINTS = {
    {group = "av", id = "audit_video", menu = true, actions = {{"Settings", audit.settings}}, check = audit.video},
    {group = "ap", id = "audit_bag", actions = {{"AuditKit", audit.kit}}, check = audit.joined},
    {group = "ap", id = "audit_reload", check = audit.reloaded},
    {group = "ai", id = "audit_template", actions = {{"AuditShift", audit.displace}}, check = audit.template},
    {group = "ai", id = "audit_home", actions = {{"AuditPack", audit.pack}, {"AuditMark", audit.rememberTorch}}, check = audit.returned},
    {group = "ai", id = "audit_water", actions = {{"AuditWater", audit.water}}, check = audit.poured},
    {group = "at", id = "audit_stress", actions = {{"AuditLarge", audit.stress}, {"AuditCompact", audit.compact}}, check = audit.checkStress},
    {group = "at", id = "audit_merge", check = audit.afterSort},
}

-- The report ----------------------------------------------------------------------

local function clean(s) return (string.gsub(tostring(s or ""), "[|\r\n]", " ")) end

function B.save()
    local w = KnoxStorage.writer(REPORT)
    if not w then return end
    w:write("Knox test bench " .. RELEASE .. " | mod " .. tostring(Knox and Knox.VERSION or "?") .. " | ms " .. getTimestampMs() .. "\r\n")
    w:write("id|verdict|auto ok|auto|note\r\n")
    local written = {}
    local function record(id, s)
        written[id] = true
        w:write(id .. "|" .. (s.verdict or "-") .. "|" .. (s.autoOk == nil and "-" or tostring(s.autoOk)) .. "|"
            .. clean(s.auto) .. "|" .. clean(s.note) .. "\r\n")
    end
    for _, p in ipairs(B.POINTS) do record(p.id, B.state[p.id] or {}) end
    for id, s in pairs(B.state) do
        if not written[id] and (s.verdict or s.auto or (s.note and s.note ~= "")) then record(id, s) end
    end
    w:close()
end

--- The marks of an earlier run (the window may be closed and opened again, the game left).
local loaded = false
local function load()
    if loaded then return end
    loaded = true
    for _, line in ipairs(readLines(REPORT)) do
        local id, verdict, autoOk, auto, note = string.match(line, "^([%w_]+)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
        if id and id ~= "id" then
            local okv = nil
            if autoOk == "true" then okv = true elseif autoOk == "false" then okv = false end
            B.state[id] = {verdict = verdict ~= "-" and verdict or nil, autoOk = okv,
                           auto = auto ~= "" and auto or nil, note = note}
        end
    end
end

-- The window -----------------------------------------------------------------------

function B:new(playerNum)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.background = false
    o.moveWithMouse = false
    o.sel = 1
    return o
end

function B:player() return getSpecificPlayer(self.playerNum) end

--- The list's rows: a caption row where the group changes, then the points
--- ({group = key} or {point = i}); rowOf[i] is point i's row.
function B:buildRows()
    self.rows, self.rowOf = {}, {}
    local was = nil
    for i, p in ipairs(B.POINTS) do
        if p.group and p.group ~= was then table.insert(self.rows, {group = p.group}) end
        was = p.group
        table.insert(self.rows, {point = i})
        self.rowOf[i] = #self.rows
    end
end

function B:createChildren()
    load()
    self.sel = savedSel()
    self:buildRows()
    local c, pad = T.cell, T.pad
    self.headerH = T.sectionH + 4
    self.listW = math.floor(c * 4.6)
    self.rowH = math.floor(c * 0.55)
    -- (no taller than 12 cells - the list scrolls with the wheel: with every point shown the
    -- window outgrew the screen and covered the game, the author 2026-10-22)
    local footH = (T.fontH(T.fontText) + 2) * 3 + T.fontTileH * 2
    local listH = self.headerH + pad + #self.rows * (self.rowH + 2) + pad + footH
    local w, h = math.floor(c * 15), math.max(math.floor(c * 11.5), math.min(listH + pad, math.floor(c * 12)))
    self.listTop = self.headerH + pad
    self.listBottom = h - pad - footH
    self.visRows = math.max(1, math.floor((self.listBottom - self.listTop + 2) / (self.rowH + 2)))
    self.scroll = 0
    self:setWidth(w)
    self:setHeight(h)
    local boxFont = T.gameFont(T.fontText)
    self.noteH = T.fontH(boxFont) + 8
    self.paneX = self.listW + pad * 2
    self.paneW = w - self.paneX - pad
    self.note = ISTextEntryBox:new("", self.paneX, h - pad - self.noteH, self.paneW, self.noteH)
    self.note.font = boxFont
    self.note:initialise()
    self.note:instantiate()
    self:addChild(self.note)
    self:showNote()
end

function B:point() return B.POINTS[self.sel] end

function B:stateOf(id)
    B.state[id] = B.state[id] or {}
    return B.state[id]
end

function B:showNote()
    self.btns, self.verdicts = nil, nil   -- ignore stale buttons before the new point renders
    -- (no points at all - every one passed and taken out: the window opens empty; it fell
    -- on its first frame, the author 2026-11-14)
    if not self:point() then return end
    local s = self:stateOf(self:point().id)
    self.note:setText(s.note or "")
    self.noteWas = s.note or ""
end

function B:closeRect()
    local s = self.headerH - 8
    return {self:getWidth() - s - 4, 4, s, s}
end

--- The header's buttons, right to left from Close: Clean up, Items.
function B:headerButtons()
    local cr = self:closeRect()
    local out, x = {}, cr[1] - T.pad
    -- (the tiles drawn by the Java part or all by Lua: to compare the two by eye)
    local tiles = getText(B.luaTiles and "IGUI_KnoxTB_TilesLua" or "IGUI_KnoxTB_TilesJava")
    for _, b in ipairs({{"cleanup", getText("IGUI_KnoxTB_Cleanup")}, {"items", getText("IGUI_KnoxTB_Items")}, {"tiles", tiles}}) do
        local bw = T.buttonW(b[2])
        x = x - bw
        table.insert(out, {x, cr[2], bw, cr[4], b[2], id = b[1]})
        x = x - T.pad
    end
    return out
end

function B:rowRect(i)
    return {T.pad, self.listTop + (i - 1 - self.scroll) * (self.rowH + 2), self.listW, self.rowH}
end

--- Is row i in the list's window (scrolled to)?
function B:rowShown(i)
    return i > self.scroll and i <= self.scroll + self.visRows
end

function B:scrollTo(point)
    local i = self.rowOf[point] or point
    -- (the group's caption shown too when its first point is scrolled to)
    local cap = self.rows[i - 1]
    local top = (cap and cap.group) and i - 1 or i
    local most = math.max(0, #self.rows - self.visRows)
    if top <= self.scroll then self.scroll = top - 1 elseif i > self.scroll + self.visRows then self.scroll = i - self.visRows end
    self.scroll = math.max(0, math.min(most, self.scroll))
end

function B:prerender()
    local w, h, pad = self:getWidth(), self:getHeight(), T.pad
    local ft, fc = T.fontH(T.fontText), T.fontH(T.fontCaps)
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()
    -- the note: saved as it is typed
    local text = self.note:getText() or ""
    if text ~= self.noteWas and self:point() then
        self.noteWas = text
        self:stateOf(self:point().id).note = text
        B.save()
    end

    self:drawRect(4, 6, w, h, 0.45, 0, 0, 0)
    T.rect(self, 0, 0, w, h, T.color.window)
    T.rect(self, 0, 0, w, self.headerH, T.color.header)
    T.tileFrame(self, 0, 0, w, h, T.color.accent)
    T.caps(self, getText("IGUI_KnoxTB_Title", RELEASE), 8, math.floor((self.headerH - fc) / 2), T.color.bright)
    local cr = self:closeRect()
    T.closeButton(self, cr[1], cr[2], cr[3], over and T.inRect(mx, my, cr))
    for _, b in ipairs(self:headerButtons()) do
        T.button(self, b, b[5], {hover = over and T.inRect(mx, my, b), font = T.fontTile})
    end

    -- the list: a mark (green works, red broken, grey not yet), the number, the name
    if self.sel ~= self.shownSel and self:point() then
        self.shownSel = self.sel
        self:scrollTo(self.sel)
        saveSel(self:point().id)
    end
    for ri, row in ipairs(self.rows) do
        if self:rowShown(ri) and row.group then
            -- the caption: which report the points below check, and a line after it
            local r = self:rowRect(ri)
            local cap = T.fit(T.upper(getText("IGUI_KnoxTB_G_" .. row.group)), T.fontTile, r[3] - 8)
            local ty = r[2] + r[4] - T.fontTileH - 3
            T.text(self, cap, r[1] + 2, ty, T.color.accent, T.fontTile)
            T.rect(self, r[1], r[2] + r[4] - 1, r[3], 1, T.color.accent)
        elseif self:rowShown(ri) then
            local i, p = row.point, B.POINTS[row.point]
            local r = self:rowRect(ri)
            local s = B.state[p.id] or {}
            local on = i == self.sel
            T.rect(self, r[1], r[2], r[3], r[4], on and T.color.header or T.color.cell)
            if over and T.inRect(mx, my, r) and not on then self:drawRect(r[1], r[2], r[3], r[4], 0.05, 1, 1, 1) end
            T.border(self, r[1], r[2], r[3], r[4], on and T.color.accent or T.color.border)
            local mc = (s.verdict == "ok" and T.color.ok) or (s.verdict == "bad" and T.color.bad) or T.color.tileEdge
            local d = math.floor(r[4] * 0.36)
            T.rect(self, r[1] + 6, r[2] + math.floor((r[4] - d) / 2), d, d, mc)
            local name = i .. ". " .. getText("IGUI_KnoxTB_" .. p.id)
            T.text(self, T.fit(name, T.fontText, r[3] - d - 18), r[1] + d + 12, r[2] + math.floor((r[4] - ft) / 2),
                on and T.color.bright or T.color.text, T.fontText)
        end
    end
    -- the scroll bar: where the shown rows are in the whole list
    if #self.rows > self.visRows then
        local tx, th = pad + self.listW + 3, self.listBottom - self.listTop
        T.rect(self, tx, self.listTop, 3, th, T.color.cell)
        local ty = self.listTop + math.floor(th * self.scroll / #self.rows)
        T.rect(self, tx, ty, 3, math.max(8, math.floor(th * self.visRows / #self.rows)), T.color.tileEdge)
    end
    local done = 0
    for _, p in ipairs(B.POINTS) do
        if (B.state[p.id] or {}).verdict then done = done + 1 end
    end
    local ly = self.listBottom + pad
    T.text(self, getText("IGUI_KnoxTB_Done", done, #B.POINTS), pad, ly, T.color.dim, T.fontText)
    local rl = T.wrap(getText("IGUI_KnoxTB_Report", KnoxStorage.folder()), T.fontTile, self.listW)
    for _, l in ipairs(rl) do
        ly = ly + T.fontTileH + 2
        T.text(self, l, pad, ly, T.color.dim, T.fontTile)
    end

    -- the point: name, what to do, what should happen, its buttons, the check, the marks
    local p = self:point()
    if not p then
        self.btns, self.verdicts = nil, nil
        return
    end
    local s = self:stateOf(p.id)
    local x, y, pw = self.paneX, self.headerH + pad, self.paneW
    T.caps(self, getText("IGUI_KnoxTB_" .. p.id .. "_Title"), x, y, T.color.accent)
    y = y + fc + pad
    local function block(label, key)
        T.text(self, T.upper(getText(label)), x, y, T.color.dim, T.fontTile)
        y = y + T.fontTileH + 4
        for _, l in ipairs(T.wrap(getText(key), T.fontText, pw)) do
            T.text(self, l, x, y, T.color.text, T.fontText)
            y = y + ft + 2
        end
        y = y + pad
    end
    block("IGUI_KnoxTB_Do", "IGUI_KnoxTB_" .. p.id .. "_Do")
    block("IGUI_KnoxTB_Want", "IGUI_KnoxTB_" .. p.id .. "_Want")
    -- the buttons: the scene's, then Check
    self.btns = {}
    local bh = math.floor(T.cell * 0.6)
    local bx = x
    -- (in rows: a point with many scenes - the health tab's wounds, one each - wraps)
    local function place(bw)
        if bx > x and bx + bw > x + pw then
            bx = x
            y = y + bh + 6
        end
        local at = bx
        bx = bx + bw + 6
        return at
    end
    -- (in the main menu - no player - only the points marked menu get their buttons)
    local canRun = p.menu or self:player() ~= nil
    if not canRun and (p.actions or p.check) then
        T.text(self, getText("IGUI_KnoxTB_NeedGame"), x, y, T.color.dim, T.fontText)
        y = y + ft + pad
    end
    for _, a in ipairs(canRun and p.actions or {}) do
        local label = getText("IGUI_KnoxTB_A_" .. a[1])
        local bw = T.buttonW(label) + pad * 2
        local at = place(bw)
        table.insert(self.btns, {at, y, bw, bh, label, fn = a[2]})
    end
    if canRun and p.check then
        local label = getText("IGUI_KnoxTB_Check")
        local bw = T.buttonW(label) + pad * 2
        local at = place(bw)
        table.insert(self.btns, {at, y, bw, bh, label, check = true})
    end
    for _, b in ipairs(self.btns) do
        T.button(self, b, b[5], {hover = over and T.inRect(mx, my, b), primary = b.check, font = T.fontTile})
    end
    if #self.btns > 0 then y = y + bh + pad end
    if s.auto then
        for _, l in ipairs(T.wrap(s.auto, T.fontText, pw)) do
            T.text(self, l, x, y, s.autoOk and T.color.ok or T.color.bad, T.fontText)
            y = y + ft + 2
        end
    end
    -- the marks and the note, at the bottom
    local vy = self.note:getY() - pad - bh - ft - 6
    local vw = math.floor((pw - 6) / 2)
    self.verdicts = {
        {x, vy, vw, bh, getText("IGUI_KnoxTB_Works"), v = "ok"},
        {x + vw + 6, vy, vw, bh, getText("IGUI_KnoxTB_Broken"), v = "bad"},
    }
    for _, b in ipairs(self.verdicts) do
        local chosen = s.verdict == b.v
        T.button(self, b, b[5], {hover = over and T.inRect(mx, my, b), primary = chosen and b.v == "ok", font = T.fontTile})
        if chosen and b.v == "bad" then
            T.rect(self, b[1], b[2], b[3], b[4], T.color.bad, 0.35)
            T.border(self, b[1], b[2], b[3], b[4], T.color.bad)
        end
    end
    T.text(self, getText("IGUI_KnoxTB_Note"), x, self.note:getY() - ft - 4, T.color.dim, T.fontText)
end

function B:onMouseDown(x, y)
    if T.inRect(x, y, self:closeRect()) then
        self:close()
        return true
    end
    for _, b in ipairs(self:headerButtons()) do
        if T.inRect(x, y, b) then
            if b.id == "items" and KnoxDevPanel and self:player() then
                -- (the items panel lives on the Knox screen: opened for it when closed)
                if not KnoxScreen.instance then Knox.open(self.playerNum) end
                if KnoxScreen.instance then KnoxDevPanel.toggle(KnoxScreen.instance, self.playerNum) end
            elseif b.id == "cleanup" then
                B.cleanup(self:player())
            elseif b.id == "tiles" then
                B.luaTiles = not B.luaTiles
            end
            getSoundManager():playUISound("UIActivateButton")
            return true
        end
    end
    for ri, row in ipairs(self.rows) do
        if row.point and self:rowShown(ri) and T.inRect(x, y, self:rowRect(ri)) then
            self.sel = row.point
            self:showNote()
            getSoundManager():playUISound("UIActivateButton")
            return true
        end
    end
    local p = self:point()
    for _, b in ipairs(self.btns or {}) do
        if T.inRect(x, y, b) then
            getSoundManager():playUISound("UIActivateButton")
            if b.check then
                local ok, text = p.check(self:player())
                local s = self:stateOf(p.id)
                s.autoOk, s.auto = ok == true, text
                B.save()
            elseif b.fn then
                local s = self:stateOf(p.id)
                s.autoOk, s.auto = nil, nil
                b.fn(self:player(), self.playerNum)
            end
            return true
        end
    end
    for _, b in ipairs(self.verdicts or {}) do
        if T.inRect(x, y, b) then
            local s = self:stateOf(p.id)
            s.verdict = s.verdict ~= b.v and b.v or nil
            B.save()
            getSoundManager():playUISound("UIActivateButton")
            -- marked: on to the next point not marked yet
            if s.verdict then
                for k = 1, #B.POINTS do
                    local j = (self.sel + k - 1) % #B.POINTS + 1
                    if not (B.state[B.POINTS[j].id] or {}).verdict then
                        self.sel = j
                        self:showNote()
                        break
                    end
                end
            end
            return true
        end
    end
    KnoxWindowDrag.begin(self, x, y, self.headerH)
    return true
end

KnoxWindowDrag.install(B)

function B:onRightMouseUp(x, y) return true end
function B:onMouseWheel(del)
    if self:getMouseX() < T.pad + self.listW + 8 then
        self.scroll = math.max(0, math.min(math.max(0, #self.rows - self.visRows), self.scroll + (del > 0 and 1 or -1)))
    end
    return true
end

function B:close()
    B.save()
    self:setVisible(false)
    self:removeFromUIManager()
    if B.instance == self then B.instance = nil end
end

-- AlwaysOnTop is shared by settings and other windows. Move the DEV
-- bench to the end of the actual draw/input list after the engine sorts it.
local function keepBenchOnTop()
    local bench = B.instance
    if not bench or not bench.javaObject or not bench:getIsVisible() then return end
    local element = bench.javaObject
    local ui = UIManager.getUI()
    local last = ui:size() - 1
    if last < 1 or ui:get(last) == element then return end
    for i = last - 1, 0, -1 do
        if ui:get(i) == element then
            for j = i, last - 1 do ui:set(j, ui:get(j + 1)) end
            ui:set(last, element)
            return
        end
    end
end
Events.OnPreUIDraw.Add(keepBenchOnTop)

-- A window of its own over everything, not a child of the Knox screen: it stays
-- when the inventory is closed, and opens in the game's main menu too (the author
-- 2026-10-28)
function B.toggle(playerNum)
    if B.instance then
        B.instance:close()
        return
    end
    T.ensure()   -- (the main menu: the theme may not be set up yet)
    local p = B:new(playerNum or 0)
    p:initialise()
    p:instantiate()
    -- at the right of the screen: the inventory stays in view behind it
    p:setX(getCore():getScreenWidth() - p:getWidth() - T.cell)
    p:setY(math.floor((getCore():getScreenHeight() - p:getHeight()) / 2))
    p:addToUIManager()
    p:setAlwaysOnTop(true)   -- (the main menu and the Knox screen come up on a click)
    B.instance = p
end

-- Main menu <-> game: the screen's windows are thrown away there, and the cell and
-- fonts change - the bench left open is made anew in the next one
local function reopen()
    -- A new world cannot inherit a completed measurement from the previous one.
    audit.joinedHere, audit.torch, audit.videoOk, audit.shifted = nil, nil, nil, nil
    audit.ms, audit.measured = nil, nil
    if cycle then cycle = nil Events.OnTick.Remove(cycleTick) end
    if hitch then hitch = nil Events.OnTick.Remove(hitchTick) end
    hitchLast = nil
    local b = B.instance
    if not b then return end
    local sel, scroll = b.sel, b.scroll
    b:close()
    B.toggle(0)
    if B.instance then
        B.instance.sel, B.instance.scroll = sel, scroll
        B.instance:showNote()
    end
end
function B.knoxHotReload()
    if B.instance then
        B.instance:close()
        B.toggle(0)
    end
end
Events.OnMainMenuEnter.Add(reopen)
Events.OnGameStart.Add(reopen)

-- DEV mode: Insert (no -debug needed) - only
-- where Zomboid/Lua/knox_dev.txt exists (the author's computer): the bench
-- hands out things, and players must not stumble on it.
local devFile = nil
local function devAllowed()
    if devFile == nil then
        local r = KnoxStorage.reader("knox_dev.txt")
        devFile = r ~= nil
        if r then r:close() end
    end
    return devFile
end

function B.devOn()
    -- (filming: no DEV button in the shot - KnoxStudio)
    if KnoxStudio and KnoxStudio.active then return false end
    return isDebugEnabled() or (T.settings.dev == "1" and devAllowed())
end

B.devAllowed = devAllowed

-- Insert (the author's wish, 2026-10-15; was Ctrl+Shift+D): DEV mode on and the
-- bench opened - in the game the Knox screen too, when it is closed; pressed
-- again, the bench closes. Only where knox_dev.txt is (or with -debug). In the
-- main menu the bench alone (and its DEV part on the menu's Knox plate).
Events.OnKeyPressed.Add(function(key)
    if key ~= Keyboard.KEY_INSERT or not (devAllowed() or isDebugEnabled()) then return end
    if T.settings.dev ~= "1" then
        T.settings.dev = "1"
        T.saveSettings()
    end
    if B.instance then
        B.instance:close()
        return
    end
    -- Insert still opens the bench with vanilla inventory or a missing jar.
    if KnoxScreen and not KnoxScreen.instance and Knox and Knox.forPlayer and Knox.forPlayer(0) then Knox.open(0) end
    B.toggle(KnoxScreen and KnoxScreen.instance and KnoxScreen.instance.playerNum or 0)
end)

return B
