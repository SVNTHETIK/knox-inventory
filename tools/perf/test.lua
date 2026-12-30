-- KnoxPerf outside the game (tools/perf/test.ps1, run twice: perf=1 and perf=0).
-- On: Knox's handlers are timed, the others are not; Add / Remove stay paired (the
-- game's list doesn't grow over many adds and removes); results pass unchanged;
-- Knox's drawing is wrapped from the first menu or game; the 10 s block is written.
-- Off: nothing of the game's is touched.

local pass, fail = 0, 0
local function check(name, ok, detail)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (detail and (" : " .. tostring(detail)) or "")) end
end

local P = KnoxPerf
local knox = function(fn, line) return knoxFile(fn, "client/Knox/KnoxMain.lua", line) end

if perf ~= "1" then
    check("off: the counter is off", P ~= nil and P.on == false)
    check("off: Events.OnTick.Add is the game's own", Events.OnTick.Add == ORIGINAL_ADD)
    local h = knox(function() end, 10)
    Events.OnTick.Add(h)
    check("off: a Knox handler goes to the game as it is", LISTS.OnTick[1] == h)
    check("off: nothing written", FILES["knox_perf.txt"] == nil)
    P.mark("x")
    check("off: a mark writes nothing", FILES["knox_perf.txt"] == nil)
    check("off: no detailed mode", P.setDetail == nil)
    check("off: no event tracking", P.timers == nil and P.origAdd == nil and P.refresh == nil)
    local original = knox(function() return true end, 12)
    KnoxScreen = {render = original}
    KnoxCrosshairLayer = {render = original}
    fire("OnMainMenuEnter")
    fire("OnPreUIDraw")
    fire("OnGameStart")
    fire("OnPreUIDraw")
    fire("OnPostUIDraw")
    fire("OnSave")
    fire("OnDisconnect")
    check("off: no frame work or method wrapping", NOW_US == 0 and KnoxScreen.render == original)
    check("off: no Viewpoint or menu counter", KnoxCrosshairLayer.render == original and P.METHODS == nil and P.MIXED == nil)
    check("off: no output at shutdown", FILES["knox_perf.txt"] == nil)
    print("perf off: " .. pass .. " pass, " .. fail .. " fail")
    if fail > 0 then error("Perf tests failed") end
    return
end

check("on: the counter is on", P.on == true)
check("on: events taken over", Events.OnTick.Add ~= ORIGINAL_ADD)
check("on: the file has its header", string.find(FILES["knox_perf.txt"] or "", "=== KnoxPerf on", 1, true) ~= nil)
local own = #LISTS.OnPreUIDraw
check("on: the counter's own frame handler is there, not wrapped as Knox's", own == 1 and P.knoxHandlers == 0, own)
-- (its handlers of a frame's parts, 2026-10-28: set aside - the checks below count OnTick's list)
check("on: the counter's own tick and UI-end handlers", #LISTS.OnTick == 1 and #LISTS.OnPostUIDraw == 1, #LISTS.OnTick)
local ownTick, ownPost = LISTS.OnTick[1], LISTS.OnPostUIDraw[1]
table.remove(LISTS.OnTick, 1)

-- Knox's handler wrapped, a foreign one passed through
local calls = 0
local h1 = knox(function(a, b) calls = calls + 1 return a + b, nil, "x" end, 169)
local f1 = foreignFile(function() end)
Events.OnTick.Add(h1)
Events.OnTick.Add(f1)
local list = LISTS.OnTick
check("Knox's handler: the game gets a wrapper", #list == 2 and list[1] ~= h1 and type(list[1]) == "function")
check("foreign handler: the game gets it as it is", list[2] == f1)
check("one Knox handler counted", P.knoxHandlers == 1, P.knoxHandlers)
local r1, r2, r3 = list[1](2, 3)
local n = select("#", list[1](2, 3))
check("results pass unchanged (nil in the middle too)", r1 == 5 and r2 == nil and r3 == "x" and n == 3, tostring(r1) .. " " .. tostring(n))
check("the handler ran", calls == 2, calls)
local rec = P.recs["KnoxMain.lua:169 OnTick"]
check("its record: name, calls, time", rec ~= nil and rec.calls == 2 and rec.us > 0, rec and rec.calls)

-- an error inside passes on as without the counter
local bad = knox(function() error("boom") end, 200)
Events.OnTick.Add(bad)
local ok, err = pcall(LISTS.OnTick[#LISTS.OnTick])
check("an error in a Knox handler passes on", not ok and string.find(tostring(err), "boom", 1, true) ~= nil, err)
check("failed calls are timed too", P.recs["KnoxMain.lua:200 OnTick"].calls == 1)
Events.OnTick.Remove(bad)

-- the same handler twice (the game keeps both), removed one at a time
local h2 = knox(function() end, 300)
Events.OnTick.Add(h2)
Events.OnTick.Add(h2)
check("the same handler twice: two entries, one wrapper", #list == 4 and list[3] == list[4], #list)
Events.OnTick.Remove(h2)
check("removed once: one left", #list == 3, #list)
Events.OnTick.Remove(h2)
check("removed twice: none left", #list == 2, #list)
Events.OnTick.Remove(h2)
check("removed once more: nothing else goes", #list == 2 and list[1] ~= nil and list[2] == f1, #list)

-- Remove then Add, many times (KnoxSearchSound, KnoxSaveGuard, KnoxMenuScene do so): no pile-up
local w = knox(function() end, 400)
for _ = 1, 500 do
    Events.OnTick.Remove(w)
    Events.OnTick.Add(w)
end
check("Remove + Add x500: the handler is there once", #list == 3, #list)
for _ = 1, 500 do
    Events.OnTick.Add(w)
    Events.OnTick.Remove(w)
end
check("Add + Remove x500: still once", #list == 3, #list)
Events.OnTick.Remove(w)
check("and gone after its Remove", #list == 2, #list)
check("Knox's registrations back to one", P.knoxHandlers == 1, P.knoxHandlers)
local names = 0
for _ in pairs(P.recs) do names = names + 1 end
check("records: one per handler, not per add", names == 4, names)

-- a handler that takes itself off (KnoxSearch markKit, KnoxMenuMusic intoGameTick)
local selfOff
selfOff = knox(function() Events.OnTick.Remove(selfOff) end, 500)
Events.OnTick.Add(selfOff)
fire("OnTick", 1, 1)
check("a handler that removes itself is gone", #list == 2, #list)

-- Menu precedes OnGameStart. Even B42 rawget can find a base's render.
local parent = {render = knox(function() return "base" end, 680)}
parent.__index = parent
KnoxMenuScene = setmetatable({prerender = knox(function() return "menu" end, 681)}, parent)
local first = KnoxMenuScene.prerender
check("detail: not before the first UI", P.setDetail(true) == false and P.detail == false)
fire("OnMainMenuEnter")
local boot = knox(function() NOW_US = NOW_US + 83900 end, 691)
Events.OnTick.Add(boot)
LISTS.OnTick[#LISTS.OnTick]()
Events.OnTick.Remove(boot)
fire("OnPreUIDraw")
local init = FILES["knox_perf.txt"]
check("boot time marked outside UI", string.find(init, "\tbefore-ui\tknox_ms=83.9", 1, true)
    and string.find(init, "KnoxMain.lua:691 OnTick 1x 83901us", 1, true), init)
check("startup is not a zero-frame T sample", not string.find(init, "\tframes=0\t", 1, true))
check("first menu already measured", first ~= KnoxMenuScene.prerender and KnoxMenuScene:prerender() == "menu")
parent.render = knox(function() return "new" end, 682)
check("no inherited wrapper pinned to a child on B42", KnoxMenuScene:render() == "new" and P.wrapped == 1, P.wrapped)
local menuWrap = KnoxMenuScene.prerender

-- A game-only method can appear later. A Java helper can too.
local base = {render = foreignFile(function() return "base" end)}
KnoxScreen = setmetatable({prerender = knox(function() return "knox" end, 703)}, {__index = base})
ISHotbar = {render = foreignFile(function() return "game" end)}
local before, hotbarBefore = KnoxScreen.prerender, ISHotbar.render
local snapshot = function(x) return x, nil, false end
knoxGridSnapshot = snapshot
fire("OnGameStart")
fire("OnPreUIDraw")
check("Knox's prerender wrapped", KnoxScreen.prerender ~= before and KnoxScreen.prerender() == "knox")
check("an inherited render not wrapped into Knox's table", rawget(KnoxScreen, "render") == nil)
check("the game's own hotbar render not wrapped", ISHotbar.render == hotbarBefore)
check("wrapped once", P.wrapped == 3 and knoxGridSnapshot ~= snapshot, P.wrapped)
local javaWrap = knoxGridSnapshot
fire("OnGameStart")
fire("OnPreUIDraw")
local value, hole, flag = knoxGridSnapshot(menuWrap)
check("a second game start wraps nothing again", P.wrapped == 3 and KnoxMenuScene.prerender == menuWrap
    and javaWrap == knoxGridSnapshot and P.recs["knoxGridSnapshot (Java)"].calls == 1, P.wrapped)
check("Java helper results pass unchanged", value == menuWrap and hole == nil and flag == false)

-- the 10 s block
FILES["knox_perf.txt"] = ""
list[1](1, 1)
ownTick()
fire("OnPreUIDraw")
ownPost()
ownTick()
NOW_US = NOW_US + 11000000
fire("OnPreUIDraw")
local out = FILES["knox_perf.txt"] or ""
check("startup not attributed to the first UI frame", string.find(out, "\tknox_slow8=0\tknox_slow16=0", 1, true)
    and not string.find(out, "KnoxMain.lua:691", 1, true), out)
check("block: frames line", string.find(out, "\nT\t", 1, true) ~= nil or string.sub(out, 1, 2) == "T\t", out)
check("block: the handler's line", string.find(out, "KnoxMain.lua:169 OnTick", 1, true) ~= nil, out)
check("block: the prerender's line", string.find(out, "KnoxScreen.prerender", 1, true) ~= nil, out)
check("block: sizes line", string.find(out, "C\t", 1, true) ~= nil, out)
check("block: the frame in three parts", string.find(out, "\tframe_us=tick>ui ", 1, true) ~= nil, out)
check("block: handlers per event", string.find(out, "E\tOnTick=1/3", 1, true) ~= nil, out)
check("block: window counters start again", P.recs["KnoxMain.lua:169 OnTick"].calls == 0)
P.mark("reload 1")
check("a mark is written", string.find(FILES["knox_perf.txt"], "M\t", 1, true) ~= nil)

-- Knox's own time in a frame and the UI's longest part (2026-10-28: "no frame over
-- 33 ms because of Knox"): a Knox handler of 20 ms in one frame, a UI of 40 ms
local slowH = knox(function() NOW_US = NOW_US + 20000 end, 600)
Events.OnTick.Add(slowH)
FILES["knox_perf.txt"] = ""
fire("OnPreUIDraw")
ownPost()
ownTick()
LISTS.OnTick[#LISTS.OnTick]()
fire("OnPreUIDraw")
NOW_US = NOW_US + 40000
ownPost()
ownTick()
NOW_US = NOW_US + 11000000
fire("OnPreUIDraw")
local out2 = FILES["knox_perf.txt"] or ""
check("Knox's frame: its longest", string.find(out2, "\tknox_max_ms=20.0\t", 1, true) ~= nil, out2)
check("Knox's frame: over 8 and 16 ms once", string.find(out2, "\tknox_slow8=1\tknox_slow16=1", 1, true) ~= nil, out2)
check("the UI's longest part and its slow frames", string.find(out2, "\tui_max_ms=40.0\tui_slow16=1\tui_slow33=1\t", 1, true) ~= nil, out2)
Events.OnTick.Remove(slowH)

-- the detailed mode: Knox's helpers timed, the drawing calls counted - inside Knox only;
-- everything as it was once it is off
ISUIElement = {drawRect = foreignFile(function() return "drawn" end)}
KnoxTheme = {measure = knox(function(_, s) return #s end, 572)}
getText = function(k) return k end
local drawOrig, measureOrig, getTextOrig = ISUIElement.drawRect, KnoxTheme.measure, getText
local drawer = knox(function() ISUIElement.drawRect({}) ISUIElement.drawRect({}) end, 700)
Events.OnTick.Add(drawer)
check("detail: off at first", P.detail == false)
check("detail: switched on", P.setDetail(true) == true and P.detail == true)
check("detail: a helper of Knox's timed, its result the same", KnoxTheme.measure ~= measureOrig and KnoxTheme.measure(nil, "abc") == 3)
check("detail: the game's drawing wrapped, its result the same", ISUIElement.drawRect ~= drawOrig and ISUIElement.drawRect({}) == "drawn")
check("detail: the game's getText timed", getText ~= getTextOrig and getText("x") == "x")
check("detail: on twice changes nothing", P.setDetail(true) == true and ISUIElement.drawRect({}) == "drawn")
FILES["knox_perf.txt"] = ""
LISTS.OnTick[#LISTS.OnTick]()
NOW_US = NOW_US + 11000000
fire("OnPreUIDraw")
local out3 = FILES["knox_perf.txt"] or ""
check("detail: two draws inside Knox, none of those outside", string.find(out3, "D\trect=2.0 ", 1, true) ~= nil, out3)
check("detail: the handler's line has its draws", string.find(out3, "KnoxMain.lua:700 OnTick\td=2.0", 1, true) ~= nil, out3)
check("detail: the block says so", string.find(out3, "\tdetail=on", 1, true) ~= nil, out3)
check("detail: the game's getText called by the game is not counted", string.find(out3, "getText", 1, true) == nil, out3)
-- parts of a slow function (the grids' long builds, 2026-10-29): time and n= a call
local t0 = P.now()
local t1 = P.part("part: test a", t0, 10)
P.part("part: test a", t1, 30)
P.addPart("part: test b", 5)
FILES["knox_perf.txt"] = ""
NOW_US = NOW_US + 11000000
fire("OnPreUIDraw")
local out4 = FILES["knox_perf.txt"] or ""
check("parts: a part's line, two calls, n a call", string.find(out4, "\t2\t[%d.]+\t[%d.]+\tpart: test a\tn=20.0") ~= nil, out4)
check("parts: one without n has none", string.find(out4, "\t1\t5\t5\tpart: test b\r\n", 1, true) ~= nil, out4)
check("detail: switched off", P.setDetail(false) == false and P.detail == false)
check("detail: all put back", ISUIElement.drawRect == drawOrig and KnoxTheme.measure == measureOrig and getText == getTextOrig)
check("detail: switching off marked", string.find(FILES["knox_perf.txt"], "\tdetail off", 1, true) ~= nil, FILES["knox_perf.txt"])
Events.OnTick.Remove(drawer)

-- A failed nested call must not charge the next game's draw to Knox.
do
    local marker = {}
    local failDraw = knox(function()
        ISUIElement.drawRect({})
        error(marker)
    end, 760)
    Events.OnTick.Add(failDraw)
    P.setDetail(true)
    local returned, message = pcall(LISTS.OnTick[#LISTS.OnTick])
    check("error object survives a timed call", not returned and message == marker, message)
    ISUIElement.drawRect({})
    getText("game")
    FILES["knox_perf.txt"] = ""
    NOW_US = NOW_US + 11000000
    fire("OnPreUIDraw")
    local failed = FILES["knox_perf.txt"]
    check("failure restores depth before the next game call", string.find(failed, "D\trect=1.0 ", 1, true)
        and not string.find(failed, "getText (game", 1, true), failed)
    check("failed call has the draw it did make", string.find(failed, "KnoxMain.lua:760 OnTick\td=1.0", 1, true), failed)
    P.setDetail(false)
    Events.OnTick.Remove(failDraw)
end

-- A second mod can install a wrapper while Detail is on. Its captured
-- old counter must stay dormant when we turn Detail on again.
do
    local function drawIcon() ISInventoryItem.renderItemIcon(ISUIElement) end
    ISUIElement.drawItemIcon = foreignFile(function() end)
    ISInventoryItem = {renderItemIcon = foreignFile(function(ui) ui:drawItemIcon() end)}
    Events.OnTick.Add(knox(drawIcon, 770))
    P.setDetail(true)
    local old = ISUIElement.drawItemIcon
    local outer = foreignFile(function(...) return old(...) end)
    ISUIElement.drawItemIcon = outer
    P.setDetail(false)
    check("foreign wrapper preserved on switch off", ISUIElement.drawItemIcon == outer)
    P.setDetail(true)
    LISTS.OnTick[#LISTS.OnTick]()
    FILES["knox_perf.txt"] = ""
    NOW_US = NOW_US + 11000000
    fire("OnPreUIDraw")
    local icons = FILES["knox_perf.txt"]
    check("one icon picture per handler and overall", string.find(icons, "KnoxMain.lua:770 OnTick\td=1.0", 1, true)
        and string.find(icons, "tex=1.0 text=0.0 icon=1.0 tiles=0.0 all=1.0", 1, true), icons)
    Events.OnTick.Remove(drawIcon)
    P.setDetail(false)
end

do
    local open, closes = KnoxStorage.writer, 0
    KnoxStorage.writer = function()
        return {write = function() error("write failed") end,
            close = function() closes = closes + 1 error("close failed") end}
    end
    local wrote = pcall(P.mark, "failed write")
    check("failed write still closes once", wrote and closes == 1)
    KnoxStorage.writer = function() error("open failed") end
    check("failed open cannot break the game", pcall(P.mark, "failed open"))
    KnoxStorage.writer = open
    FILES["knox_perf.txt"] = ""
    P.mark("retry")
    check("recording recovers", string.find(FILES["knox_perf.txt"], "\tretry", 1, true))
end

-- A time-zone/clock change cannot fake a sample, a slow writer cannot
-- become the next frame's hitch. A damaged stats response stays local.
do
    FILES["knox_perf.txt"] = ""
    NOW_MS = NOW_MS + 80000000
    ownPost()
    fire("OnPreUIDraw")
    check("wall clock change has no effect on ten seconds", FILES["knox_perf.txt"] == "")
    local stats, writer = knoxPerfStats, KnoxStorage.writer
    KnoxStorage.writer = function(...)
        NOW_US = NOW_US + 130000
        return writer(...)
    end
    knoxPerfStats = function() return "1\t2\t3\t5\t?\t6\t7\t8" end
    NOW_MS, NOW_US = 1, NOW_US + 11000000
    ownPost()
    fire("OnPreUIDraw")
    check("bad GC sample does not break the block", string.find(FILES["knox_perf.txt"], "\tgc=?\t", 1, true))
    knoxPerfStats, KnoxStorage.writer = stats, writer
    P.setDetail(true)
    FILES["knox_perf.txt"] = ""
    ownPost()
    ownTick()
    fire("OnPreUIDraw")
    list[1](1, 1)
    ownPost()
    fire("OnSave")
    local save = FILES["knox_perf.txt"]
    check("save includes the last partial sample", string.find(save, "KnoxMain.lua:169 OnTick", 1, true)
        and string.find(save, "until=save", 1, true) and P.detail, save)
    check("writer delay excluded from gap", string.find(save, "\tfreeze100=0", 1, true), save)
    fire("OnSave")
    check("no duplicate last sample", FILES["knox_perf.txt"] == save)
    fire("OnPreUIDraw")
    ownPost()
    fire("OnDisconnect")
    check("disconnect closes detail and flushes", not P.detail and ISUIElement.drawRect == drawOrig
        and string.find(FILES["knox_perf.txt"], "until=disconnect", 1, true))
end

do
    local old = KnoxGrid
    local rule = knoxFile(function() return true end, "shared/Knox/KnoxGrid.lua", 282)
    KnoxGrid = {isStackable = rule}
    P.refresh()
    local timer = KnoxGrid.isStackable
    check("timed rule can use the native collector", timer ~= rule and P.rules[timer] == rule)
    P.refresh()
    check("timer identity survives refresh", timer == KnoxGrid.isStackable and P.rules[timer] == rule)
    KnoxGrid.isStackable = function() return false end
    P.refresh()
    check("custom stacking never bypassed", not P.rules[KnoxGrid.isStackable] and not P.rules[timer])
    KnoxGrid = old
end

do
    -- A Viewpoint frame including nested choices and their drawing. Time
    -- delegated to the game is visible on its own row, outside Knox's sum.
    local marker = {}
    local function vp(fn, line) return knoxFile(fn, "client/Knox/KnoxCrosshair.lua", line) end
    local function look(fn, line) return knoxFile(fn, "client/Knox/KnoxCrosshairLook.lua", line) end
    KnoxCrosshairLook = {
        layout = look(function(...) NOW_US = NOW_US + 3000 return ... end, 21),
        draw = look(function(...) NOW_US = NOW_US + 4000 ISUIElement.drawRect({}) return ... end, 22)
    }
    KnoxCrosshair = {
        build = vp(function(...) NOW_US = NOW_US + 2000 return ... end, 11),
        step = vp(function(...) NOW_US = NOW_US + 1000 return KnoxCrosshairLook.layout(KnoxCrosshair.build(...)) end, 12),
        paint = vp(function(...) NOW_US = NOW_US + 500 return KnoxCrosshairLook.draw(...) end, 13)
    }
    KnoxCrosshairLayer = {render = vp(function(...) return KnoxCrosshair.paint(KnoxCrosshair.step(...)) end, 14)}
    MainScreen = {render = knox(function(...) NOW_US = NOW_US + 90000 return KnoxCrosshairLayer.render(...) end, 800)}
    local render, step, draw = KnoxCrosshairLayer.render, KnoxCrosshair.step, KnoxCrosshairLook.draw
    P.refresh()
    fire("OnPreUIDraw")
    check("regular mode times Viewpoint's layer alone", KnoxCrosshairLayer.render ~= render
        and KnoxCrosshair.step == step and KnoxCrosshairLook.draw == draw)
    local function same(...) return select("#", ...) == 4 and select(1, ...) == marker
        and select(2, ...) == nil and select(3, ...) == false and select(4, ...) == nil end
    check("regular layer results incl trailing nil", same(KnoxCrosshairLayer.render(marker, nil, false, nil)))
    local layer = "KnoxCrosshairLayer.render (KnoxCrosshair.lua:14)"
    check("Viewpoint captured without OnPostRender", P.recs[layer] and P.recs[layer].calls == 1)
    fire("OnSave")
    P.setDetail(true)
    P.refresh()
    fire("OnPreUIDraw")
    check("detail mode times Viewpoint parts", KnoxCrosshair.step ~= step and KnoxCrosshairLook.draw ~= draw)
    check("all detailed results incl trailing nil", same(MainScreen.render(marker, nil, false, nil)))
    for _, name in ipairs({layer, "KnoxCrosshair.step (KnoxCrosshair.lua:12)", "KnoxCrosshair.build (KnoxCrosshair.lua:11)",
            "KnoxCrosshair.paint (KnoxCrosshair.lua:13)", "KnoxCrosshairLook.layout (KnoxCrosshairLook.lua:21)",
            "KnoxCrosshairLook.draw (KnoxCrosshairLook.lua:22)"}) do
        local r = P.recs[name]
        check(name .. " timed once", r and r.calls == 1 and r.us > 0)
    end
    FILES["knox_perf.txt"] = ""
    fire("OnSave")
    local block = FILES["knox_perf.txt"]
    check("all Viewpoint steps reach the actual report", string.find(block, layer, 1, true)
        and string.find(block, "KnoxCrosshair.step (", 1, true) and string.find(block, "KnoxCrosshair.build (", 1, true)
        and string.find(block, "KnoxCrosshair.paint (", 1, true) and string.find(block, "KnoxCrosshairLook.draw (", 1, true)
        and string.find(block, "KnoxCrosshairLook.layout (", 1, true))
    check("nested Viewpoint steps not added to Knox total", string.find(block, "knox_max_ms=10.5\tknox_slow8=1\tknox_slow16=0", 1, true), block)
    check("delegation to the game separately labelled", string.find(block, "MainScreen.render (KnoxMain.lua:800, includes game)", 1, true))
    check("one actual draw inside a stack of timings", string.find(block, "D\trect=1.0 ", 1, true), block)
    P.setDetail(false)
    check("Viewpoint helpers restored", KnoxCrosshair.step == step and KnoxCrosshairLook.draw == draw)
end

do
    -- Many equal entries and a long already sorted list: no deep recursion.
    for i = 1, 2300 do P.addPart("part: ordered " .. i, 2300 - i) end
    fire("OnPreUIDraw")
    ownPost()
    FILES["knox_perf.txt"] = ""
    fire("OnMainMenuEnter")
    local block = FILES["knox_perf.txt"]
    check("all 2300 ordered parts kept", string.find(block, "part: ordered 1\r\n", 1, true)
        and string.find(block, "part: ordered 2300\r\n", 1, true))
end

print("perf on: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("Perf tests failed") end
