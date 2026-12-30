-- Developer tools on game Kahlua. Inject expected script and file errors,
-- then check the next run and the state that belongs to the player.
local out, pass, fail = print, 0, 0
local function check(name, ok)
    if ok then pass = pass + 1
    else fail = fail + 1 out("FAIL " .. name) end
end
local function quiet() end
print = quiet -- expected failures within the developer's self-test
local tick = Events.OnTick
local function drain()
    local n = 0
    while tick.fn and n < 100 do
        n = n + 1
        clock = clock + 1000
        tick.fn()
    end
    assert(not tick.fn, "stuck tick")
end
local function reload(name)
    local body = readfile(CLIENT .. "/" .. name .. ".lua")
    local f, err = loadstring(body, name .. ".lua")
    assert(f, err)
    return f()
end
local M, ST, MM = KnoxMeasure, KnoxSelfTest, KnoxMenuMusic
local panel = setmetatable({testRect = function() return {100, 10, 20, 20} end}, {__index = KnoxDevPanel})
local function button()
    local _, text = panel:measureRect()
    return text
end
writes, closes, stops, requests = 0, 0, 0, 0
local model = knoxMeasureModel
knoxMeasureModel = nil
M.run()
check("no Java is an error, not a finished export", not tick.fn and not M.last and M.failed and button() == "Measure: fail")
knoxMeasureModel = model
loadScripts(251)
M.run()
M.run()
check("single run, same progress", tick.fn and M.progress() == 0 and not M.failed and button() == "Measure 0%")
local previous, increasing = 0, true
while M.isRunning() and clock < 90000 do
    local p = M.progress()
    if p < previous or p > 100 then increasing = false end
    previous = p
    clock = clock + 1000
    tick.fn()
end
local data = report("knox_measure.txt")
check("progress, timeout and shutdown", increasing and not M.isRunning() and not tick.fn and M.last and button() == "Measure: done")
check("obsolete and failed scripts skipped", not data:find("Base.Test2|", 1, true) and not data:find("Base.Test3|", 1, true))
check("file includes parsed rows, former and last chunk", data:find("Base.Test1|normal|cat x !|", 1, true)
    and data:find("Base.Test251|1,2,3,4|", 1, true))
check("complete, measured once and timed out once", data:find("# DONE items=249 measured=248 models=249 modelsFailed=1 itemsFailed=1", 1, true)
    and requests == 269 and writes == 1 and closes == 1)
for _, failure in ipairs({"item", "model", "open", "write", "save", "throw", "resize"}) do
    loadScripts(4)
    ioError, throwItem, throwModel = failure, failure == "item", failure == "model"
    M.run()
    if failure == "resize" then loadScripts(5) end
    drain()
    check("measurement releases tick, closes writer on " .. failure, not M.isRunning() and M.failed and not M.last and writes == closes)
end
ioError, throwItem, throwModel = nil, false, false
M.run()
tick.fn()
M = reload("KnoxMeasure")
check("reload cancels an active measurement", not tick.fn and not M.isRunning())
loadScripts(0)
M.run()
drain()
check("measurement can restart after failure", M.last and not M.failed and report("knox_measure.txt"):find("# DONE items=0", 1, true))

local player0 = player
MM.carTune, MM.carStations, MM.carTitle, MM.carAllowed, MM.carOpenWindow = quiet, quiet, quiet, quiet, quiet
local playing, list = {kind = "file"}, {{name = "live"}}
MM.playing, MM.ended, MM.list, MM.at, MM.ctx = playing, true, list, 1, "menu"
KnoxTheme.settings["car.music"] = "mine"
local previousTarget = {items = {}, list = {}, playerNum = 0}
KnoxContextMenu.target = previousTarget
local original = KnoxGrid.build
local actual, wet = 0, 0
function KnoxGrid.build(c, p, dry, ...)
    if c == player0:getInventory() then
        actual = actual + 1
        if not dry then wet = wet + 1 end
    end
    return original(c, p, dry, ...)
end
local function musicOK()
    return MM.list == list and MM.at == 1 and MM.playing == playing and MM.ended and MM.ctx == "menu"
        and MM.carStations == quiet and MM.carTune == quiet and stops == 0 and KnoxTheme.settings["car.music"] == "mine"
end
local function selftest()
    ST.run(0)
    ST.run(0)
    drain()
    assert(ST.last and not ST.isRunning())
    return ST.last
end
writes, closes = 0, 0
local result = selftest()
if result.fail ~= 0 then
    for msg in report("Knox_selftest.txt"):gmatch("[^\r\n]+") do if msg:find("^FAIL") then out(msg) end end
end
check("regular run tests real menu, grid and radio", result.fail == 0 and result.pass >= 50 and result.skip > 0)
check("batch report is complete with all handles closed", writes < result.pass and writes == closes and
    report("Knox_selftest.txt"):find("DONE pass=" .. result.pass .. " fail=0", 1, true))
check("real pockets only read", actual >= 3 and wet == 0)
check("detached context menu and submenus", KnoxContextMenu.target == previousTarget and getPlayerContextMenu(0).subOptionNums == 0)
check("radio exercise does not touch the live track", musicOK())
mp, KnoxNet, KnoxTheme.settings["grid.free"] = true, {scale = 75}, "1"
check("MP free grid with a three-cell allowance", selftest().fail == 0 and wet == 0)
mp, KnoxNet, KnoxTheme.settings["grid.free"] = false, nil, nil
local prev = MM.prev
MM.prev = function() error("radio fault") end
check("throwing station change restores the player and reports a failure", selftest().fail == 1 and musicOK())
MM.prev = prev
throwTip = true
check("tooltip state restored on exception", selftest().fail == 1 and tooltip == false)
throwTip = false
ioError = "write"
check("report failure is visible once and its writer is closed", selftest().fail == 1 and writes == closes)
ioError = nil
local version = knoxJavaVersion
disabled, knoxJavaVersion, KnoxTheme.javaFonts = true, nil, false
local missing = selftest()
check("missing Java reports missing version and skips disabled screens", missing.fail == 2 and missing.skip > result.skip)
disabled, knoxJavaVersion, KnoxTheme.javaFonts = false, version, true
local s = {playerNum = 0, tab = "Health"}
function s:getWidth() self.tab = "Equipment" error("screen fault") end
function s:setTab(tab) self.tab = tab end
function s:close() self.closed = true KnoxScreen.instance = nil end
inventoryOn, KnoxScreen.instance = true, s
check("error restores an open tab", selftest().fail == 1 and s.tab == "Health" and not s.closed)
KnoxScreen.instance = nil
function Knox.open(pn, c, silent) assert(silent) KnoxScreen.instance = s end
check("error closes a test-only screen", selftest().fail == 1 and s.closed and not KnoxScreen.instance)
inventoryOn = false
for _, reason in ipairs({"death", "leave", "replacement"}) do
    ST.run(0)
    dead = reason == "death"
    if reason == "leave" then player = nil elseif reason == "replacement" then player = {} end
    tick.fn()
    check(reason .. " cancels test", not ST.isRunning() and not tick.fn and ST.last.cancelled)
    player, dead = player0, false
end
ST.run(0)
ST = reload("KnoxSelfTest")
check("reload releases test state", not ST.isRunning() and not tick.fn and selftest().fail == 0)
print = out
print("DONE pass=" .. pass .. " fail=" .. fail)
