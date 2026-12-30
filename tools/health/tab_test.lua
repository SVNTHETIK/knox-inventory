-- The Health tab through its states, on the stub game of tab_stubs.lua (tools/health/test.ps1,
-- 2026-11-10): healthy, a bleeding deep cut, the card under the mouse, the part on the table, a step
-- played to the end, the quick treatment left to the character, Esc, the kit (a click, a double click),
-- the right button (menus, turning), glass with a fracture under a dirty bandage, the mini-games off,
-- a game with others. Only that the tab's Lua goes through without an error and does what it says.

local P, W, G, Model, Care = KnoxHealthPanel, KnoxHealthWounds, KnoxHealthGames, KnoxHealthModel, KnoxHealthCare
local updateModel = Model.update
local pass = 0

local function check(name, ok, info)
    if ok then pass = pass + 1
    else
        FAIL = FAIL + 1
        say("FAIL " .. name .. (info and (": " .. tostring(info)) or ""))
    end
end

-- B42.23 has no BodyDamage:getTemperature. Keep the optional older getter.
do
    local stats, p, protected, errors = CharacterStat, newPlayer(), pcall, 0
    local value, danger = KnoxHealthData.temperature(p)
    check("temperature from CharacterStat", value == "36.9" and danger == 0)
    CharacterStat = nil
    pcall = function(f, ...)
        local ok, answer = protected(f, ...)
        if not ok then errors = errors + 1 end
        return ok, answer
    end
    local unavailable = KnoxHealthData.temperature(p)
    pcall = protected
    check("missing temperature source needs no caught Lua error", unavailable == nil and errors == 0, errors)
    p.getBodyDamage = function() return {getTemperature = function() return 39 end} end
    value, danger = KnoxHealthData.temperature(p)
    check("legacy temperature getter", value == "39.0" and danger == 0.5)
    CharacterStat = stats
end

-- the model and the game's menus: not this test's
local AV = {dir = nil}
function AV:setDirection(d) self.dir = d end
function AV:isMouseOver() return false end
Model.create = function(parent) parent:addChild(AV) return AV end
Model.update = function() end
Care.openMenu = function(player, bp) MENUS[#MENUS + 1] = "part:" .. bp:getType().name end

PLAYER = newPlayer()
local panel = P:new(0, 0, 1880, 928, 0, nil)
panel:initialise()
panel:createChildren()
panel:shown()

local function has(s)
    for _, d in ipairs(DRAWN) do if d == s or string.find(d, s, 1, true) then return true end end
    return false
end

local function frame(dt)
    dt = dt or 1 / 60
    NOW = NOW + math.floor(dt * 1000 + 0.5)
    RUN_ACTIONS(dt)
    DRAWN = {}
    local ok, err = pcall(function()
        panel:prerender()
        panel:render()
    end)
    if not ok then
        FAIL = FAIL + 1
        say("FAIL frame: " .. tostring(err))
        error("stop")
    end
end

local function frames(n, dt) for _ = 1, n do frame(dt) end end

local function hitOf(kind, a)
    for i = 1, panel.nHits do
        local r = panel.hitPool[i]
        if r.kind == kind and (a == nil or r.a == a) then return r end
    end
    return nil
end

local function click(x, y, right)
    MX, MY = x, y
    frame()
    if right then
        panel:onRightMouseDown(x, y)
        panel:onRightMouseUp(x, y)
    else
        BUTTONS[0] = true
        panel:onMouseDown(x, y)
        BUTTONS[0] = false
        panel:onMouseUp(x, y)
    end
    frame()
end

local function clickHit(kind, a, right)
    local r = hitOf(kind, a)
    if not r then
        check("a place to click: " .. kind .. " " .. tostring(a), false)
        return false
    end
    click(r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2), right)
    return true
end

-- where a part is on the model (the panel at 0,0; the cell 48: the model's box as drawBody puts it)
local function partXY(index)
    local s, fx, fy = Model.frame(384 + 59, 64, 350, 800)
    local x, y = Model.partPoint(index, s, fx, fy)
    return math.floor(x + 0.5), math.floor(y + 0.5)
end

local bp = PLAYER.parts[4]   -- ForeArm_R (index 3)

-- 1. nothing wrong ------------------------------------------------------------------------------
frames(3)
check("healthy: the list says no wounds", has("IGUI_KNOXHP_NOWOUNDSTITLE"))
check("healthy: the state's title", has("IGUI_KNOXHP_STATE"))
check("healthy: the trend is fine", has("IGUI_KNOXHP_TRENDFINE"))
check("healthy: the kit's groups", has("IGUI_KNOXHP_G_WRAP") and has("IGUI_KNOXHP_G_PILLS"))
check("healthy: the organism rows", has("IGUI_KnoxHP_Stat_hunger") and has("36IGUI_KnoxHP_Decimal9"))

-- 2. a bleeding deep cut on the right forearm ------------------------------------------------------
bp.f.isDeepWounded, bp.f.getDeepWoundTime, bp.f.getBleedingTime, bp.f.getHealth = true, 10, 5, 62
PLAYER.health = 80
PLAYER.moods.BLEEDING, PLAYER.moods.PAIN, PLAYER.moods.STRESS = 2, 2, 1
panel.dirty = true
frames(3)
local recs = W.parts(PLAYER)
check("a wound: one record", #recs == 1, #recs)
local rec = recs[1]
local ids = ""
for _, s in ipairs(rec.steps) do ids = ids .. s.id .. "," end
check("a deep cut: clean, stitch, bandage", ids == "clean,stitch,bandage,", ids)
check("a deep cut: bleeding look", rec.look.style == "bleed", rec.look.style)
check("the list row: its part", has("FOREARM_R"))
check("the list row: next step", has("IGUI_KnoxHP_Next") and has("igui_knoxhp_step_clean"))
check("the list row: the tag", has("IGUI_KNOXHP_TAG_BLEED"))
check("the trend: worse", has("IGUI_KNOXHP_TRENDWORSE"))
check("the moodles drawn", has("M_BLEEDING") and has("M_PAIN"))
check("a row's picture", SCENES[101] ~= nil and SCENES[101].view == 2)
check("the loss caption", has("IGUI_KnoxHP_LossAll(20)"))

-- 3. the card under the mouse ------------------------------------------------------------------------
local x, y = partXY(3)
MX, MY = x, y
frames(2)
check("hover: the part found", panel.hoverPart == 3, panel.hoverPart)
frames(12)
check("hover: the card", has("IGUI_KNOXHP_PARTHP") and SCENES[2] ~= nil and SCENES[2].view == 1)
check("hover: the card's keys", has("IGUI_KnoxHP_ToTable"))
-- a part with nothing wrong: its card says so
local hx, hy = partXY(8)
MX, MY = hx, hy
frames(12)
check("hover healthy: the card says none", has("IGUI_KnoxHP_CardNone"), panel.hoverPart)

-- 4. on the table ------------------------------------------------------------------------------------
click(x, y)
check("click: the part on the table", panel.sel == 3, panel.sel)
frames(2)
check("table: the back button", has("IGUI_KNOXHP_ALLWOUNDS"))
check("table: the picture", SCENES[1] ~= nil and SCENES[1].view == 0)
check("table: the steps", has("IGUI_KNOXHP_STEP_CLEAN") and has("IGUI_KNOXHP_STEP_STITCH"))
check("table: quick button", has("IGUI_KNOXHP_QUICKTREAT"))
check("table: the step's item", has("n_alcoholwipes"))
check("table: the note", has("IGUI_KnoxHP_QuickGames"))

-- 5. the step played to the end: the action done at once ------------------------------------------------
clickHit("step", 1)
check("step: a session", G.session(PLAYER) ~= nil)
check("step: the action queued", Q.queue[1] ~= nil and Q.queue[1].name == "disinfect", Q.queue[1] and Q.queue[1].name)
check("step: the game started", GAME ~= nil and GAME.kind == 0)
frames(3)
check("step: its normal time set (8 s at first aid 2)", Q.queue[1] and Q.queue[1].maxTime == math.floor(8 * 0.94 * 60 + 0.5),
    Q.queue[1] and Q.queue[1].maxTime)
check("step: the game's lines", has("IGUI_KNOXHP_HOWCLEAN") and has("IGUI_KnoxHP_ShakeYes"))
check("step: the bottom hints with Esc", panel:hintsStamp() == "health+esc" and #panel:hints() == 5)
-- clicks elsewhere wait
clickHit("quick")
check("step: the quick button waits", #Q.queue == 1)
PLAY_WIN = true
frames(5)
check("won: the action forced", DONE_ACTIONS[#DONE_ACTIONS] == "disinfect" and bp.f.getAlcoholLevel == 10)
frames(120)
check("won: the session over", G.session(PLAYER) == nil)
PLAY_WIN = false
frames(2)
rec = panel.D.byIndex[3]
check("won: the step done", rec.steps[1].done == true)
check("won: next is stitch", rec.cur and rec.cur.id == "stitch", rec.cur and rec.cur.id)

-- 6. quick treatment, not played: the character finishes each step in its time ------------------------
clickHit("quick")
check("quick: started", G.session(PLAYER) ~= nil and Q.queue[1] and Q.queue[1].name == "stitch")
local guard = 0
while (G.session(PLAYER) or #Q.queue > 0) and guard < 4000 do
    frame(1 / 30)
    guard = guard + 1
end
frames(3)
rec = panel.D.byIndex[3]
check("quick: stitched and bandaged", bp.f.stitched == true and bp.f.bandaged == true, tostring(bp.f.stitched) .. "/" .. tostring(bp.f.bandaged))
check("quick: nothing left", rec and rec.cur == nil, rec and rec.cur and rec.cur.id)
check("quick: the button says nothing to do", has("IGUI_KNOXHP_BTNNOTHING"))
check("quick: games auto", GAMES_STARTED == 3, GAMES_STARTED)

-- 7. Esc: a step stops, then the table empties ----------------------------------------------------------
bp.f.bandaged, bp.f.getBandageLife = true, 0   -- (the bandage dirty)
panel.dirty = true
frames(2)
rec = panel.D.byIndex[3]
check("dirty bandage: unb first", rec.cur and rec.cur.id == "unb", rec.cur and rec.cur.id)
clickHit("step", 1)
check("unb: started", G.session(PLAYER) ~= nil)
check("esc: stops the step", panel:escape() == true and G.session(PLAYER) == nil and #Q.queue == 0)
check("esc: the game gone", GAME == nil)
check("esc: then the table", panel:escape() == true and panel.sel == nil)
check("esc: then the screen's", panel:escape() == false)

-- 8. the kit ------------------------------------------------------------------------------------------
click(x, y)
frames(2)
local tileBand
for i = 1, panel.nHits do
    local r = panel.hitPool[i]
    if r.kind == "kit" and r.a == "Base.Bandage" then tileBand = r end
end
check("kit: the bandage's tile", tileBand ~= nil)
if tileBand then
    MX, MY = tileBand.x + 5, tileBand.y + 5
    frames(3)
    check("kit: its box", has("N_BANDAGE") and has("IGUI_KnoxHP_Desc_Bandage"))
end
local tilePills
for i = 1, panel.nHits do
    local r = panel.hitPool[i]
    if r.kind == "kit" and r.a == "Base.Pills" then tilePills = r end
end
check("kit: the pills' tile", tilePills ~= nil)
if tilePills then
    MX, MY = tilePills.x + 5, tilePills.y + 5
    frames(2)
    check("kit: pills say take", has("IGUI_KnoxHP_Take"))
    panel:onMouseDown(MX, MY) panel:onMouseUp(MX, MY)
    NOW = NOW + 100
    panel:onMouseDown(MX, MY) panel:onMouseUp(MX, MY)
    check("kit: a double click takes a pill", #TAKEN == 1)
end
-- a click on the kit's thing does the step on the table (the dirty bandage off: a fresh one next)
bp.f.bandaged = false
panel.dirty = true
frames(2)
check("bandage off: bandage next", panel.D.byIndex[3].cur and panel.D.byIndex[3].cur.id == "bandage")
if tileBand then
    click(tileBand.x + 5, tileBand.y + 5)
    check("kit: the step with the clicked thing", G.session(PLAYER) ~= nil and Q.queue[1] and Q.queue[1].name == "bandage"
        and Q.queue[1].args[5] == true and Q.queue[1].item.type == "Bandage", Q.queue[1] and Q.queue[1].name)
    panel:escape()
end
-- the right button on it: the game's menu of the thing
if tileBand then
    click(tileBand.x + 5, tileBand.y + 5, true)
    check("kit: right button, the thing's menu", MENUS[#MENUS] == "item", MENUS[#MENUS])
end

-- 9. the right button on the body: the part's menu; held and dragged: turned --------------------------
panel:escape()
frames(2)
click(x, y, true)
check("rmb: the part's menu", MENUS[#MENUS] == "part:ForeArm_R", MENUS[#MENUS])
MX, MY = x, y
frame()
BUTTONS[1] = true
panel:onRightMouseDown(x, y)
MX = x + 90
frames(2)
BUTTONS[1] = false
local before = #MENUS
panel:onRightMouseUp(MX, MY)
check("rmb drag: turned", AV.dir ~= nil and AV.dir ~= "S", AV.dir)
check("rmb drag: no menu", #MENUS == before)
frames(2)
check("turned: no part under the mouse (hit map from the front only)", panel.hoverPart == nil)
AV.knoxDir = nil
AV.dir = "S"
MX, MY, BUTTONS[1] = x, y, true
panel:onRightMouseDown(x, y)
MX = x - 40
frames(2)
BUTTONS[1] = false
panel:onRightMouseUp(MX, MY)
check("rmb drag left wraps past south", AV.dir == "SE", AV.dir)
AV.knoxDir, AV.dir = nil, "S"

-- 10. glass and a fracture under a dirty bandage, on the leg ---------------------------------------------
local leg = PLAYER.parts[14]   -- LowerLeg_R (13)
leg.f.haveGlass, leg.f.getFractureTime, leg.f.isCut, leg.f.getCutTime, leg.f.getHealth = true, 30, true, 5, 70
leg.f.bandaged, leg.f.getBandageLife = true, 0
panel.dirty = true
frames(2)
local lrec = panel.D.byIndex[13]
local lids = ""
for _, s in ipairs(lrec.steps) do lids = lids .. s.id .. "," end
check("glass+fracture: the steps", lids == "unb,tw,clean,bandage,splint,", lids)
panel:select(13)
frames(3)
check("glass+fracture: the table", has("IGUI_KNOXHP_STEP_UNB"))
check("glass+fracture: a list of two", #panel.D.recs == 2)

-- 11. the mini-games off -------------------------------------------------------------------------------
SWITCH["health.games"] = false
local started = GAMES_STARTED
clickHit("step", 1)
check("games off: a step without a game", G.session(PLAYER) ~= nil and GAMES_STARTED == started)
frames(3)
check("games off: the game's own time", Q.queue[1] and Q.queue[1].maxTime == 150, Q.queue[1] and Q.queue[1].maxTime)
check("games off: the step says doing", has("IGUI_KnoxHP_StepDoing"))
guard = 0
while G.session(PLAYER) and guard < 2000 do frame(1 / 30) guard = guard + 1 end
check("games off: done", leg.f.bandaged == false and G.session(PLAYER) == nil)
SWITCH["health.games"] = nil

-- 12. a game with others: no stretching, no early end -----------------------------------------------------
CLIENT = true
panel.dirty = true
frames(2)
lrec = panel.D.byIndex[13]
check("mp: glass next", lrec.cur and lrec.cur.id == "tw", lrec.cur and lrec.cur.id)
clickHit("step", 2)
frames(3)
check("mp: the game's own time", Q.queue[1] and Q.queue[1].maxTime == 150 and GAME and GAME.van == 150 / 60)
PLAY_WIN = true
frames(5)
check("mp: won, not forced", Q.queue[1] ~= nil and not Q.queue[1].forced)
PLAY_WIN = false
guard = 0
while G.session(PLAYER) and guard < 2000 do frame(1 / 30) guard = guard + 1 end
check("mp: done in its time", leg.f.haveGlass == false)
CLIENT = false

-- 13. back to the list, scrolled; the healed part off the list ------------------------------------------
clickHit("back")
check("back: the list", panel.sel == nil)
panel:onMouseWheel(1)
frames(3)
bp.f.isDeepWounded, bp.f.getBleedingTime, bp.f.bandaged, bp.f.stitched, bp.f.getDeepWoundTime = false, 0, false, false, 0
bp.f.getAlcoholLevel = 0
panel.dirty = true
frames(3)
check("healed: off the list", panel.D.byIndex[3] == nil and #panel.D.recs == 1)

-- 14. the order is advice, not a lock (the author 2026-11-11): a bandage before the cleaning -------------
local up = PLAYER.parts[6]
up.f.isDeepWounded, up.f.getDeepWoundTime, up.f.getBleedingTime = true, 10, 5
panel.dirty = true
frames(3)
panel:select(5)
frames(3)
local urec = panel.selRec
local bi
for i, s in ipairs(urec and urec.steps or {}) do if s.id == "bandage" then bi = i end end
check("order: cleaning first", urec and urec.cur and urec.cur.id == "clean", urec and urec.cur and urec.cur.id)
check("order: bandage open now", bi and panel.D.sel.steps[bi].state == "free", bi and panel.D.sel.steps[bi].state)
Q.queue = {}
clickHit("step", bi)
frames(2)
check("order: bandage before cleaning", Q.queue[1] and Q.queue[1].name == "bandage", Q.queue[1] and Q.queue[1].name)
panel:escape()
frames(2)

-- 15. a done step clicked is taken back, with its game (the author 2026-11-11) ---------------------------
local arm = PLAYER.parts[3]   -- ForeArm_L (2)
arm.f.scratched, arm.f.getScratchTime, arm.f.getFractureTime = true, 5, 30
arm.f.bandaged, arm.f.getBandageLife, arm.f.getSplintFactor = true, 1, 1
Q.queue = {}
panel.dirty = true
frames(2)
panel:select(2)
frames(3)
local arec = panel.selRec
local abi, asi
for i, s in ipairs(arec and arec.steps or {}) do
    if s.id == "bandage" then abi = i end
    if s.id == "splint" then asi = i end
end
check("undo: bandage and splint done", abi and asi and arec.steps[abi].done and arec.steps[asi].done)
check("undo: they can be taken back", abi and panel.D.sel.steps[abi].undo == true and panel.D.sel.steps[asi].undo == true)
clickHit("step", abi)
check("undo: the bandage off queued", Q.queue[1] and Q.queue[1].name == "bandage" and Q.queue[1].args[5] == false,
    Q.queue[1] and Q.queue[1].name)
check("undo: the bandage-off game, a clean bandage", GAME and GAME.kind == 3 and GAME.item == "band", GAME and GAME.kind)
check("undo: a session", G.session(PLAYER) ~= nil and G.session(PLAYER).step == "xbandage")
PLAY_WIN = true
frames(5)
frames(120)
PLAY_WIN = false
check("undo: the bandage off", arm.f.bandaged == false and G.session(PLAYER) == nil)
frames(2)
clickHit("step", asi)
check("undo: the splint-off game on the fracture", GAME and GAME.kind == 7 and GAME.wk == 5, GAME and (GAME.kind .. "/" .. GAME.wk))
check("undo: the picture pinned to the fracture", panel.selRec and panel.selRec.kind == "fracture", panel.selRec and panel.selRec.kind)
PLAY_WIN = true
frames(5)
frames(120)
PLAY_WIN = false
check("undo: the splint off", arm.f.getSplintFactor == 0 and G.session(PLAYER) == nil, arm.f.getSplintFactor)
check("undo: the picture free again", KnoxHealthWounds.force[PLAYER] == nil)

-- Author, 2026-12-30. Changes between the tab's refreshes and between
-- network acknowledgements must not apply the wrong care or item.
do
    local p = newPlayer()
    local part = p.parts[4]
    part.f.isDeepWounded, part.f.getDeepWoundTime = true, 10
    local one = Care.kit(PLAYER)
    local two = Care.kit(p)
    check("respawn: no kit from the previous character", one ~= two and two == Care.kit(p))
    local hidden = p.pocket[1]
    KnoxSearch = {needs = function() return true end, unseen = function(it) return it == hidden end}
    Care.dropKitCache(p)
    local band = Care.stepItem(Care.reachable(p), "bandage")
    check("unknown bandage not recommended", band == p.bagItems[1])
    check("kit refuses an unknown bandage", not Care.doStep(p, part, "bandage", hidden))
    KnoxSearch = nil
    hidden.container = nil
    check("cached click after a transfer", not Care.doStep(p, part, "bandage", hidden))
    p.pocket[2].consumed = true
    check("pill already consumed", not Care.take(p, p.pocket[2]))
    local queue = Q.queue
    Q.queue = {{bodyPart=part, getJobDelta=function() error("timer not created") end}}
    local original = getPlayerInfoPanel
    getPlayerInfoPanel = function() return {healthView = {character=p}} end
    check("progress waits for the Java action", Care.partProgress(p, part) == nil)
    getPlayerInfoPanel, Q.queue = original, queue
    part.f.bandaged, part.f.getBandageLife = true, 0
    check("old bandage", W.record(p, 3, part).cur.id == "unb")
    part.f.bandaged = false
    W.record(p, 3, part)
    part.f.bandaged, part.f.getBandageLife = true, 1
    W.record(p, 3, part)
    part.f.getBandageLife = 0
    check("a second dirty bandage can be removed", W.record(p, 3, part).cur.id == "unb")
    part.f.bandaged, part.f.stitched = false, true
    local r = W.record(p, 3, part)
    CLIENT = true
    SWITCH["health.games"] = false
    check("MP: undo stitch begins", G.start(panel, p, r, "xstitch"))
    W.record(p, 3, part)
    RUN_ACTIONS(3)
    G.tick(p)
    local again
    for _, step in ipairs(W.record(p, 3, part).steps) do
        if step.id == "stitch" then again = not step.done end
    end
    check("MP: stitch reopens after completion", again and not G.session(p))
    CLIENT, SWITCH["health.games"] = false, nil
    local start = knoxWoundGameStart
    knoxWoundGameStart = function() return false end
    G.start(panel, p, r, "bandage")
    RUN_ACTIONS(0.1)
    G.tick(p)
    check("game start declined: vanilla timer", not G.session(p).games and Q.queue[1].maxTime == 150)
    G.cancel(p)
    knoxWoundGameStart = start
    G.start(panel, p, r, "bandage")
    Events.OnPlayerDeath.callback(p)
    check("death releases the session and canvas", not G.session(p) and not GAME)
    Q.queue = {}
    part.f.haveGlass, part.f.haveBullet = true, true
    check("glass prevents premature stitches", not Care.stepCan(Care.reachable(p), part, "stitch"))
    local quick = Care.quickTreat(p, part, true)
    check("the same tweezers can remove glass and a bullet", quick[1] == "ContextMenu_Remove_Glass" and quick[2] == "ContextMenu_Remove_Bullet")
    p.pocket = {}
    p.inv.items = p.pocket
    for i = 1, 4001 do
        local it = item(string.format("Medical%05d", i))
        it.container = p.inv
        p.pocket[i] = it
    end
    Care.dropKitCache(p)
    local kit = Care.kit(p)
    check("large sorted kit", #kit == 4001 and kit[1].item == p.pocket[1] and kit[4001].item == p.pocket[4001])
end

-- Author's audit, 2026-12-30. A dry list cannot catch a second transfer
-- from a bag that will no longer contain the tool when the action begins.
do
    local oldClient, oldCU, oldDone, oldQueue = CLIENT, CasualtiesUndead, DONE_ACTIONS, Q.queue
    local menu = ISInventoryPaneContextMenu
    local getContainers, transfer = menu.getContainers, menu.transferIfNeeded
    for _, mp in ipairs({false, true}) do
        CLIENT, CasualtiesUndead, DONE_ACTIONS, Q.queue = mp, nil, {}, {}
        local p, label = newPlayer(), mp and "MP " or "SP "
        local part, shelf = p.parts[3], newPlayer().inv
        local bag = shelf.items[#shelf.items]
        shelf.items, p.inv.items = {bag}, {}
        local tool = item("Tweezers", {container=bag.inv})
        bag.inv.items = {tool}
        part.f.haveGlass, part.f.haveBullet = true, true
        menu.getContainers = function() return list({p.inv, shelf}) end
        menu.transferIfNeeded = function(actor, it)
            local source = it:getContainer()
            if source == actor.inv then return end
            ISTimedActionQueue.add({name="move", item=it, maxTime=1, effect=function()
                if it:getContainer() ~= source or not source:contains(it) then
                    ISTimedActionQueue.clear()
                    return
                end
                for i, v in ipairs(source.items) do
                    if it == v then table.remove(source.items, i) break end
                end
                table.insert(actor.inv.items, it)
                it.container = actor.inv
            end})
        end
        local function finish()
            for i = 1, 10 do RUN_ACTIONS(3) end
            local order = table.concat(DONE_ACTIONS, " ")
            DONE_ACTIONS = {}
            return order
        end
        local preview = Care.quickTreat(p, part, true)
        check(label .. "no transfer on preview", #preview == 2 and #Q.queue == 0)
        Care.quickTreat(p, part, false)
        check(label .. "one transfer for both extractions", #Q.queue == 3 and Q.queue[1].item == tool)
        ISTimedActionQueue.clear()
        Care.quickTreat(p, part, false)
        check(label .. "new request after cancellation", finish() == "move glass bullet" and p.inv:contains(tool)
            and not part:haveGlass() and not part:haveBullet() and #Q.queue == 0)
        part.f.haveGlass, part.f.haveBullet = true, true
        Care.quickTreat(p, part, false)
        check(label .. "pocket tool needs no transfer", finish() == "glass bullet")
        part.f.haveGlass, part.f.haveBullet = true, true
        CasualtiesUndead = {}
        Care.quickTreat(p, part, false)
        check(label .. "CU still queues one step", finish() == "glass" and part:haveBullet())
        CasualtiesUndead = nil
        local first = item("Bandage", {bandage=2, container=bag.inv})
        local second = item("Bandage", {bandage=4, container=bag.inv})
        bag.inv.items, p.inv.items = {first, second}, {}
        part.f.haveBullet, part.f.getBurnTime, part.f.isNeedBurnWash = false, 5, true
        Care.quickTreat(p, part, false)
        check(label .. "identical types still transfer distinct items", #Q.queue == 4
            and Q.queue[1].item == first and Q.queue[3].item == second and finish() == "move burn move bandage")
        local plank = item("Plank", {container=bag.inv})
        local sheet = item("RippedSheets", {container=bag.inv})
        bag.inv.items, p.inv.items = {plank, sheet}, {}
        part.f.getFractureTime = 5
        Care.quickTreat(p, part, false)
        check(label .. "two supplies for one splint", finish() == "move move splint"
            and p.inv:contains(plank) and p.inv:contains(sheet))
    end
    CLIENT, CasualtiesUndead, DONE_ACTIONS, Q.queue = oldClient, oldCU, oldDone, oldQueue
    menu.getContainers, menu.transferIfNeeded = getContainers, transfer
end

do
    -- Both a cached click and the automatic choice must skip a bag being
    -- moved. B42 may still list the bag itself as a second inventory page.
    local oldClient, oldSearch, oldGrid, oldSafe = CLIENT, KnoxSearch, KnoxGrid, SafeHouse
    local containers = ISInventoryPaneContextMenu.getContainers
    for _, mp in ipairs({false, true}) do
        CLIENT = mp
        local p, label = newPlayer(), mp and "MP " or "SP "
        local part = p.parts[3]
        part.f.scratched, part.f.getScratchTime = true, 5
        p.pocket[1].type, p.pocket[1].bandage = "RippedSheets", 1
        local outer = p.pocket[#p.pocket]
        local function nest(bag)
            local other = newPlayer()
            local child = other.pocket[#other.pocket]
            child.container, bag.inv.items = bag.inv, {child}
            return child
        end
        local middle = nest(outer)
        local inner = nest(middle)
        local band = inner.inv.items[1]
        local function best() return Care.stepItem(Care.reachable(p), "bandage") end
        local function listed()
            for _, row in ipairs(Care.kit(p)) do if row.item == band then return true end end
        end
        ISInventoryPaneContextMenu.getContainers = function() return list({p.inv, outer.inv, inner.inv}) end
        KnoxGrid = {pending = {}, pendingEpoch = 0}
        check(label .. "known nested bandage", listed() and Care.inKit(p, band) and best() == band)
        local function refused(why)
            check(label .. why, not Care.doStep(p, part, "bandage", band) and #Q.queue == 0 and best() == p.pocket[1])
        end
        middle.hidden = true
        refused("hidden ancestor")
        middle.hidden, outer.consumed = false, true
        refused("consumed ancestor")
        outer.consumed, outer.inv.blocked = false, middle
        refused("locked ancestor")
        outer.inv.blocked, inner.inv.blocked = nil, band
        refused("locked bandage")
        inner.inv.blocked = nil
        KnoxSearch = {needs = function() return true end, unseen = function(it) return it == middle end}
        refused("unsearched ancestor")
        KnoxSearch = nil
        KnoxGrid.pending[outer], KnoxGrid.pendingEpoch = {}, 1
        refused("moving backpack")
        check(label .. "old kit invalidated by transfer", not listed())
        KnoxGrid.pending[outer], KnoxGrid.pending[band], KnoxGrid.pendingEpoch = nil, {}, 2
        refused("moving medicine")
        KnoxGrid.pending[band], KnoxGrid.pendingEpoch = nil, 3
        check(label .. "kit after canceled move", listed())
        local replacement = item("Bandage", {bandage=4, container=inner.inv})
        inner.inv.items[1] = replacement
        check(label .. "replaced item retains stale pointer", not Care.inKit(p, band) and best() == replacement)
        local a = Care.doStep(p, part, "bandage", replacement)
        check(label .. "new object selected exactly", a and a.item == replacement and #Q.queue == 1)
        Q.queue = {}
        middle.inv.items = {}
        check(label .. "detached bag still listed", not Care.inKit(p, replacement) and best() == p.pocket[1])
        local function zero() return 0 end
        local sq = {getX=zero, getY=zero, getZ=zero}
        p.getCurrentSquare = function() return sq end
        SafeHouse = {isSafehouseAllowLoot=function() return true end}
        inner.container = nil
        inner.world = {getItem=function() return inner end, getWorldObjectIndex=zero, getSquare=function() return sq end}
        check(label .. "bag on the floor before floor page", not Care.inKit(p, replacement) and best() == replacement)
        inner.world.getWorldObjectIndex = function() return -1 end
        check(label .. "removed floor bag", best() == p.pocket[1])
        local floor = newPlayer().inv
        local loose = item("Bandage", {bandage=4, container=floor})
        loose.world = {getItem=function() return loose end, getWorldObjectIndex=zero, getSquare=function() return sq end}
        floor.items, floor.kind = {loose}, "floor"
        ISInventoryPaneContextMenu.getContainers = function() return list({p.inv, floor}) end
        check(label .. "valid loose bandage", best() == loose)
        loose.container = nil
        check(label .. "floor transfer needs a source", best() == p.pocket[1])
        local other = newPlayer()
        loose.container = other.inv
        table.insert(other.pocket, loose)
        check(label .. "other survivor picked up the bandage", best() == p.pocket[1])
        loose.container = floor
        loose.world.getWorldObjectIndex = function() return -1 end
        check(label .. "removed loose bandage", best() == p.pocket[1])
        loose.world.getWorldObjectIndex = zero
        SafeHouse.isSafehouseAllowLoot = function() return false end
        check(label .. "safehouse rules for loose bandage", best() == (mp and p.pocket[1] or loose))
        loose.world.getSquare = function() return nil end
        check(label .. "floor square unloaded", best() == p.pocket[1])
        floor.items = {}
        local bag = middle
        for i = 3, 12 do bag = nest(bag) end
        check(label .. "twelve nested bags", Care.inKit(p, bag.inv.items[1]) and best() == bag.inv.items[1])
        bag = nest(bag)
        check(label .. "kit depth limit", not Care.inKit(p, bag.inv.items[1]) and best() == p.pocket[1])
    end
    CLIENT, KnoxSearch, KnoxGrid, SafeHouse = oldClient, oldSearch, oldGrid, oldSafe
    ISInventoryPaneContextMenu.getContainers = containers
end

do
    -- Replacement while an old treatment is suspended. A delayed death
    -- callback must not stop another player's mini-game or clear the queue.
    local was, client, enabled = PLAYER, CLIENT, SWITCH["health.games"]
    CLIENT, SWITCH["health.games"] = true, true
    local old, fresh = newPlayer(), newPlayer()
    local function start(p)
        PLAYER = p
        local f = p.parts[4].f
        f.isDeepWounded, f.getDeepWoundTime, f.getBleedingTime = true, 10, 5
        P:new(0, 0, 1880, 928, 0, {}):quick(p, 3)
        check("active treatment before replacement", G.session(p) and GAME and #Q.queue == 1)
    end
    start(old)
    local first = GAME
    local created = Events.OnCreatePlayer.callback
    if created then created(1, newPlayer()) created(0, old) end
    check("unrelated creation keeps action", GAME == first and G.session(old))
    PLAYER = fresh
    if created then created(0, fresh) end
    check("replacement discards stale treatment", not G.session(old) and not GAME)
    check("replacement leaves the timed action alone", #Q.queue == 1)
    Q.queue = {}
    start(fresh)
    local current = GAME
    Events.OnPlayerDeath.callback(old)
    check("late death cannot stop new canvas", GAME == current and G.session(fresh) and #Q.queue == 1)
    G.cancel(fresh)
    PLAYER, CLIENT, SWITCH["health.games"] = was, client, enabled
end

do
    -- Real model update and paint layer generation, only the game drawing
    -- and the survivor's Java descriptor are stand-ins.
    local function noop() end
    local function zero() return 0 end
    local p, framesBuilt, id = newPlayer(), 0, 1000000000
    local it = {getID = function() return id end, getBodyLocation = function() return "underwear_bottom" end}
    local worn = list({{getItem = function() return it end}})
    p.getWornItems, p.getHumanVisual = function() return worn end, noop
    local av = {getX=zero, getY=zero, getWidth=zero, getHeight=zero, javaObject={},
        setSurvivorDesc=function() framesBuilt=framesBuilt+1 end, setDirection=noop, setAnimSetName=noop, setState=noop}
    SurvivorFactory = {CreateSurvivor=function() return {setFemale=noop, setWornItem=noop,
        getHumanVisual=function() return {copyFrom=noop} end, getWornItems=function() return {clear=noop} end} end}
    instanceItem = function() return it end
    knoxHealthPaint, knoxAvatarMirror = noop, noop
    local view = {looks = {}}
    local function update() NOW = NOW + 16 updateModel(av, p, 0, 0, 0, 0, view) end
    for i=1,20 do update() end
    check("model retained", framesBuilt == 1, framesBuilt)
    id = id + 1
    update()
    check("worn item replaced", framesBuilt == 2, framesBuilt)
    p.parts[1].f.bandaged = true
    update()
    p.parts[17].f.stitched = true
    update()
    p.parts[12].f.getSplintFactor = 1
    update()
    check("all three treatment flags refresh the model", framesBuilt == 5, framesBuilt)
    view.hoverPart = 12
    update()
    local layer = av.knoxE.layers
    check("hover produces a layer", #layer > 0)
    view.hoverPart = nil
    for i=1,60 do update() end
    check("hover fades out and reuses the buffer", layer == av.knoxE.layers and #layer == 0)
end

-- Tab closed in mid-procedure. Reopening must finish on the current panel
-- without retaining the old screen, restarting the action or bypassing MP.
do
    local was, client, start = PLAYER, CLIENT, knoxWoundGameStart
    local enabled = SWITCH["health.games"]
    for i = 1, 4 do
        PLAYER, CLIENT = newPlayer(), i % 2 == 0
        SWITCH["health.games"] = true
        if i > 2 then knoxWoundGameStart = nil end
        local p, label = PLAYER, "reopen " .. i .. ": "
        local f = p.parts[4].f
        f.isDeepWounded, f.getDeepWoundTime, f.getBleedingTime, f.getHealth = true, 10, 5, 62
        local screen = {}
        local first = P:new(0, 0, 1880, 928, 0, screen)
        first:quick(p, 3)
        local s = G.session(p)
        check(label .. "single action", s and #Q.queue == 1 and s.mp == CLIENT)
        check(label .. "old panel released", not luaHolds(G.cur, first) and not luaHolds(G.cur, screen))
        local nextPanel = P:new(0, 0, 1880, 928, 0, {})
        local completed, count = 0, #DONE_ACTIONS
        nextPanel.stepOver = function(self, session, done)
            if session.player == p and done then completed = completed + 1 end
            P.stepOver(self, session, done)
        end
        for n = 1, 15 do
            RUN_ACTIONS(3)
            NOW = NOW + 3000
            G.tick(p, 0, 0, false, false, 0.1, nextPanel)
            if not G.session(p) then break end
        end
        check(label .. "new panel gets every result", completed == 3, completed)
        check(label .. "no duplicate steps", #DONE_ACTIONS == count + 3 and f.bandaged and f.stitched
            and not G.session(p) and #Q.queue == 0, #DONE_ACTIONS - count)
        local rec = W.record(p, 3, p.parts[4])
        check(label .. "manual action", G.start(first, p, rec, "xbandage"))
        check(label .. "manual panel released", not luaHolds(G.cur, first))
        nextPanel.gameDown = true
        check(label .. "cancel on current panel", nextPanel:escape() and not nextPanel.gameDown
            and not G.session(p) and #Q.queue == 0)
    end
    PLAYER, CLIENT, knoxWoundGameStart, SWITCH["health.games"] = was, client, start, enabled
end

say(string.format("health tab: %d passed, %d failed", pass, FAIL))
