-- The menu's frame itself: what H, Tab, the swipe and the narrator's look do to one another. The game is
-- a stub (stubs.lua), the three scene files real. What it looks like in the game this cannot say.
KnoxMenuPlace.month = function() return 11 end
local pass, fail = 0, 0
local function ok(name, cond, info)
    if cond then pass = pass + 1
    else fail = fail + 1; say("FAIL " .. name .. (info ~= nil and (": " .. tostring(info)) or "")) end
end
local function rectMid(r) return r[1] + r[3] / 2, r[2] + r[4] / 2 end
local THREE = {{rel = "a"}, {rel = "b"}, {rel = "c"}}
local function scenes()
    local n = 0
    for _, e in ipairs(TOP) do if e.Type == "KnoxMenuScene" or e.Type == "KnoxMenuBar" then n = n + 1 end end
    return n
end
local s, n

-- the narrator's look ---------------------------------------------------------------------
local function bar(author)
    setSaves(THREE)
    AUTHOR = author
    startMenu("bar")
    seconds(4)
    return KnoxMenuScene.instance
end
local function hurries() return CALLS.hurry or 0 end

-- 23 Dec. Temporary Santa clothes are per save and menu visit. Red (false)
-- must survive a delayed XML reload and cannot leak into the camp.
do
    local roll, ready = ZombRand, knoxMenuSantaReady
    ZombRand = function(a,b) if a == 2 and not b then return 0 end return roll(a,b) end
    knoxMenuSantaReady = function() return false end
    setSaves(THREE)
    startMenu("bar")
    seconds(1)
    local first = KnoxMenuScene.barColours
    CALLS.santa = {}
    ZombRand, knoxMenuSantaReady = roll, ready
    seconds(4)
    for i, save in ipairs(THREE) do
        local look = CALLS.santa["kb_hero" .. i]
        ok("late XML keeps the red suit " .. i, look and look.rel == save.rel and look.green == false)
    end
    local nextBar = bar(false)
    ok("fresh colour selection on re-entry", KnoxMenuScene.barColours ~= first)
    for i, save in ipairs(THREE) do
        ok("green suit selected " .. i, nextBar.heroAt[i].santaGreen == true)
    end
    CALLS.santa = nil
    startMenu("camp")
    seconds(4)
    ok("camp keeps saved clothes", CALLS.santa == nil)
end

-- Resting over an element still counts as idle. H is independent.
do
    local prev, choice, hoverAlpha = knoxMenuUiAlpha, KnoxTheme.choice, KnoxTheme.menuHoverAlpha
    local last = 1
    knoxMenuUiAlpha = function(a) last = a end
    KnoxTheme.menuHoverAlpha = function() return 1 end
    for _, place in ipairs({"camp","bar"}) do
        for _, mode in ipairs({"show","hover","hide"}) do
            KnoxTheme.choice = function() return mode end
            startMenu(place)
            seconds(2)
            local sc = KnoxMenuScene.instance
            MX, MY = 35, 930
            seconds(5.5)
            ok("idle transition " .. place .. mode, last > 0 and last < 1, last)
            seconds(1)
            ok("idle leaves input " .. place .. mode, last == 0 and not sc.uiOff and not KnoxMenuScene.uiHidden, last)
            if place == "camp" then MX = 36 else fire("OnKeyStartPressed", 42) end
            seconds(.32)
            ok("wake " .. place .. mode, last == 1, last)
            KnoxMenuNewsReader = {instance = {}}
            seconds(7)
            ok("reader stays " .. place .. mode, last == 1, last)
            KnoxMenuNewsReader = nil
        end
    end
    knoxMenuUiAlpha, KnoxTheme.choice, KnoxTheme.menuHoverAlpha = prev, choice, hoverAlpha
end

-- Applying game settings must invalidate the cache even when Knox's choice is unchanged.
MainOptions = {apply = function(self, closeAfter) self.called = (self.called or 0) + 1; return closeAfter end}
local function applied(scene)
    scene.wmOpacity, scene.wmOff = 0, true
    ok("Apply keeps options open", MainOptions:apply(false) == false)
    ok("Apply invalidates both watermark paths", scene.wmOpacity == nil and scene.wmOff == nil)
    scene.wmOpacity = .4
    ok("Accept keeps return value", MainOptions:apply(true) == true)
    ok("Accept invalidates hover", scene.wmOpacity == nil and MainOptions.called == 2)
end

-- B: the author's PC alone (the author, 2026-11-04)
s = bar(false)
applied(s)
-- Author, 2026-12-21. The miniature must not write a depth sample on the ceiling.
ok("idle narrator outside the scene", s.eyes.y < -100)
n = BITE_STARTS
tap("KEY_B")
ok("no file of the author's: B does nothing", BITE_STARTS == n and not s.eyes.busy)
s = bar(true)
tap("KEY_B")
ok("the author's file: B starts it", BITE_STARTS == n + 1 and s.eyes.busy == true)

-- the menu goes for it and comes back (the author, 2026-11-04)
seconds(1)
ok("the menu goes away for the look", s.uiOff == true and MainScreen.instance.visible == false)
ok("that isn't H", KnoxMenuScene.uiHidden == false)
tap("KEY_H")
ok("H does nothing while he looks", KnoxMenuScene.uiHidden == false)
BITE = false
seconds(1)
ok("over: the menu back", s.uiOff == false and s.uiAway == false and MainScreen.instance.visible == true)
ok("over: nothing dimmed", s.menuK == 1, s.menuK)

ok("after inspection the narrator is offstage again", s.eyes.y < -100)
tap("KEY_B")
seconds(0.7)
ok("second inspection brings the narrator back", s.eyes.busy and math.abs(s.eyes.y) < 10)
BITE = false
seconds(1)
ok("second inspection ended cleanly", not s.eyes.busy and s.eyes.y < -100 and not s.uiOff)
-- no hints, and a click only cuts it short
s = bar(true)
local h1 = s.heroAt[1]
MX, MY = rectMid(s:rectOf(h1))
seconds(1)
ok("at rest: the hero under the mouse", s.hover == h1, s.hover and s.hover.id)
tap("KEY_B")
frame(2)
ok("in the look: no hero pointed at", s.hover == nil, s.hover and s.hover.id)
seconds(1)
ok("in the look: no hero's card", not s.card.visible)
n = hurries()
LOADS = {}
BUTTONS[0] = true
frame(2)
BUTTONS[0] = nil
frame(2)
ok("a click cuts it short", hurries() == n + 1, hurries())
ok("that click does nothing else", s.mode == "idle" and #LOADS == 0, s.mode)
BUTTONS[1] = true
frame(2)
BUTTONS[1] = nil
frame(2)
ok("nor the right one", not s.ctxMenu)
BITE = false
seconds(1)
ok("over: the hero under the mouse again", s.hover == h1, s.hover and s.hover.id)

-- the same with the menu put away by H: it stays away, the hints go and come back
s = bar(true)
h1 = s.heroAt[1]
tap("KEY_H")
seconds(1)
ok("H: the menu away", s.uiOff == true)
MX, MY = rectMid(s:rectOf(h1))
seconds(1)
ok("H: a hero's hint still there", s.hover == h1, s.hover and s.hover.id)
tap("KEY_B")
frame(2)
ok("H, in the look: no hint", s.hover == nil, s.hover and s.hover.id)
BITE = false
seconds(1)
ok("H, over: the hint back", s.hover == h1, s.hover and s.hover.id)
ok("H, over: the menu still away", KnoxMenuScene.uiHidden == true and s.uiOff == true and MainScreen.instance.visible == false)

-- the radio
s = bar(true)
local radio = {}
KnoxRadioCard = {track = function(r, hover) radio.up, radio.hover = true, hover end, hide = function() radio.up = false end}
MX, MY = rectMid(s:radioRect())
frame(3)
ok("the radio's card at rest", s.radioHover == true and radio.up == true and radio.hover == true)
tap("KEY_B")
frame(2)
ok("in the look: no radio's card", s.radioHover == false and radio.up == false)
BITE = false
frame(3)
ok("over: the radio's card back", s.radioHover == true and radio.up == true)
-- Bar only, 13 Dec. Substitute a hit on the radio silhouette. The camera, menu
-- gating and clicks are the real ones. Geometry and skinning run in Java.
do
    local old, inHand, starts, lastKeys = knoxBarInspect, false, 0, 0
    knoxBarInspect = function(scene, x, y, start, keys, dt)
        lastKeys = keys
        if start then starts, inHand = starts + 1, true end
        if keys == 64 then inHand = false end
        return inHand and 2 or 1
    end
    MOUSE_FREE = false
    clickAt(MX, MY)
    MOUSE_FREE = true
    ok("plush: no click through the menu", starts == 0)
    frame(2)
    ok("plush: blocks the radio behind it", s.plushHover and not s.radioHover and not radio.up)
    clickAt(MX, MY)
    seconds(1)
    ok("plush: one pickup, away without H", starts == 1 and s.inspecting and s.uiOff and not KnoxMenuScene.uiHidden)
    tap("KEY_TAB")
    tap("KEY_H")
    tap("KEY_B")
    tap("KEY_W")
    ok("plush: cannot begin a walk with the toy in hand", not s.walking)
    ok("plush: keeps camera", s.inspecting and not s.switchK and not s.eyes.busy and not KnoxMenuScene.uiHidden)
    KEYS.KEY_Q, KEYS.KEY_LEFT = true, true
    frame()
    ok("plush: combined rotation", lastKeys == 18)
    KEYS.KEY_Q, KEYS.KEY_LEFT = nil, nil
    tap("KEY_ESCAPE")
    seconds(1)
    ok("plush: Esc restores the menu", not s.inspecting and not s.uiOff and not s.uiAway and s.menuK == 1)
    tap("KEY_H")
    seconds(1)
    clickAt(MX, MY)
    ok("plush: available with H", starts == 2 and s.inspecting)
    tap("KEY_RETURN")
    seconds(1)
    ok("plush: Enter preserves H", not s.inspecting and s.uiOff and KnoxMenuScene.uiHidden)
    knoxBarInspect = old
    tap("KEY_H")
    seconds(1)
    ok("plush: ordinary radio again", s.radioHover and radio.up)
end
KnoxRadioCard = nil

-- the garland's switch
s = bar(true)
local lit = {}
local lit0 = knoxBarSwitchLit
knoxBarSwitchLit = function(on) table.insert(lit, on) end
-- (the view turns after the mouse: aimed again till it rests on the switch)
for _ = 1, 120 do
    MX, MY = rectMid(s:switchRect())
    frame(1)
end
ok("the switch lit at rest", s.switchHover == true and lit[#lit] == true)
tap("KEY_B")
frame(2)
ok("in the look: the switch not lit", s.switchHover == false and lit[#lit] == false)
BITE = false
seconds(1)
ok("over: the switch lit again", s.switchHover == true and lit[#lit] == true)
do
    local prevSet, prevVersion, prevPower = knoxWinterSet, knoxJavaVersion, knoxBarGarland
    local old = s.garlandSaved()
    local mode, powered
    knoxJavaVersion = function() return "220" end
    knoxWinterSet = function(prefs) mode = prefs.garlandProgram end
    knoxBarGarland = function(on) powered = on end
    s:flipGarland(false)
    for _, i in ipairs({0, 5, 6, 7, 8, 9, 10}) do
        ok("garland switch advances " .. i, s:pressSwitch(true, false) and powered and mode == i)
        s:pressSwitch(false, true)
        ok("garland quick off " .. i, powered == false)
        s:pressSwitch(false, true)
        ok("garland resumes " .. i, powered and mode == i)
    end
    s:pressSwitch(true, false)
    ok("garland off after final program", not powered)
    s:pressSwitch(true, false)
    ok("garland cycle restarts steady", powered and mode == 0)
    s:flipGarland(old)
    knoxWinterSet, knoxJavaVersion, knoxBarGarland = prevSet, prevVersion, prevPower
end
knoxBarSwitchLit = lit0

-- a keepsake on the floor
s = bar(true)
h1 = s.heroAt[1]
local keep0 = KnoxMenuKeep
KnoxMenuKeep = {list = {{obj = true, type = "Base.Spoon", x = h1.x, z = h1.z}}, modelOf = function() return nil end}
MX, MY = s:toScreen(h1.x, 0.05, h1.z)
frame(3)
ok("a keepsake under the mouse at rest", s.keepHover ~= nil)
tap("KEY_B")
frame(2)
ok("in the look: no keepsake lit", s.keepHover == nil)
BITE = false
frame(3)
ok("over: the keepsake lit again", s.keepHover ~= nil)
KnoxMenuKeep = keep0

-- what comes in the middle of it
for name, open in pairs({
    ["Knox's settings"] = function() KnoxSettings = {instance = {}} end,
    ["the item editor"] = function() KnoxEditor = {instance = {}} end,
    ["a news post"] = function() KnoxMenuNewsReader = {instance = {}} end,
    ["a dialog"] = function() UIManager.isModalVisible = function() return true end end,
}) do
    s = bar(true)
    tap("KEY_B")
    n = hurries()
    open()
    frame(2)
    ok(name .. " in the middle: cut short", hurries() == n + 1, hurries())
    UIManager.isModalVisible = function() return false end
    BITE = false
    frame(2)
end
s = bar(true)
tap("KEY_B")
seconds(1)
n = hurries()
tap("KEY_TAB")
ok("Tab in the look: cut short", hurries() == n + 1, hurries())
BITE = false
seconds(4)
ok("Tab in the look: the camp up, the menu back", KnoxMenuScene.instance.Type == "KnoxMenuScene" and scenes() == 1
    and MainScreen.instance.visible == true and not KnoxMenuScene.instance.uiOff, MainScreen.instance.visible)

-- B with the radio's card up under the mouse: nothing (QA, 2026-11-04)
s = bar(true)
local card = {visible = false}
KnoxRadioCard = {instance = {getIsVisible = function() return card.visible end},
    track = function(_, over) if over or card.visible then card.visible = true end end,
    hide = function() card.visible = false end}
MX, MY = rectMid(s:radioRect())
frame(3)
MX, MY = 5, 5
MOUSE_FREE = false
frame(2)
n = BITE_STARTS
tap("KEY_B")
frame(3)
ok("B with the radio's card under the mouse: no look", BITE_STARTS == n, BITE_STARTS - n)
ok("B with the radio's card under the mouse: the card stays", card.visible == true)
MOUSE_FREE = nil
card.visible = false
KnoxRadioCard = nil
frame(2)
tap("KEY_B")
frame(3)
ok("the card gone: B starts it", BITE_STARTS == n + 1, BITE_STARTS - n)
BITE = false
seconds(1)

-- the frame failing every time in the look, before the look's own part: the menu back, H alive (QA, 2026-11-04)
s = bar(true)
tap("KEY_B")
seconds(1)
ok("in the look: the menu away", s.uiAway == true and s.uiOff == true)
local errs0 = #ERRS
KnoxMenuNewsCards = setmetatable({}, {__index = function() error("boom in the news cards") end})
seconds(0.5)
ok("failing every frame: the frame told it", #ERRS > errs0, #ERRS)
ok("failing every frame: the menu back", s.uiAway == false and MainScreen.instance.visible == true, MainScreen.instance.visible)
tap("KEY_H")
frame(2)
ok("failing every frame: H works", KnoxMenuScene.uiHidden == true)
KnoxMenuNewsCards = nil
BITE = false
seconds(1)

-- The camera switch blocks the narrator's view and restores the menu mid-look (author, 2026-11-30).
s = bar(true)
tap("KEY_B")
seconds(1)
ok("camera on: narrator view hides the menu", s.uiOff == true)
ANIM_ON = false
seconds(1)
ok("camera off during the look: menu restored", MainScreen.instance.visible == true and not s.uiOff)
BITE = false

-- The transition is immediate when all animations are off (author, 2026-11-30).
s = bar(true)
ANIM_ON = false
n = BITE_STARTS
tap("KEY_B")
seconds(1)
ok("no animations: no narrator view", BITE_STARTS == n and not s.uiOff)
tap("KEY_TAB")
BITE = false
seconds(2)
ok("no animations, Tab: the menu stays visible", MainScreen.instance.visible == true and not KnoxMenuScene.instance.uiOff)

-- it doesn't start of itself over anything
local function autoStarts(setup, teardown)
    setSaves(THREE)
    AUTHOR = false
    startMenu("bar")
    STEP = 100
    seconds(5)
    MX, MY = 5, 5
    setup()
    BITE_STARTS = 0
    seconds(600)
    local c = BITE_STARTS
    BITE = false
    teardown()
    STEP = 16
    return c
end
local nothing = function() end
ok("left alone: he looks (600 s)", autoStarts(nothing, nothing) >= 1)
ok("Knox's settings open: he doesn't", autoStarts(function() KnoxSettings = {instance = {}} end, function() KnoxSettings = nil end) == 0)
ok("the item editor open: he doesn't", autoStarts(function() KnoxEditor = {instance = {}} end, function() KnoxEditor = nil end) == 0)
ok("a news post open: he doesn't", autoStarts(function() KnoxMenuNewsReader = {instance = {}} end, function() KnoxMenuNewsReader = nil end) == 0)
ok("the game's screens over the menu: he doesn't", autoStarts(function() MainScreen.instance.bottomPanel:setVisible(false) end, nothing) == 0)
ok("a dialog: he doesn't", autoStarts(function() UIManager.isModalVisible = function() return true end end,
    function() UIManager.isModalVisible = function() return false end end) == 0)
ok("the mouse on a hero: he doesn't", autoStarts(function()
    MX, MY = rectMid(KnoxMenuScene.instance:rectOf(KnoxMenuScene.instance.heroAt[1]))
end, nothing) == 0)
ok("the mouse on the radio: he doesn't", autoStarts(function()
    KnoxRadioCard = {track = nothing, hide = nothing}
    MX, MY = rectMid(KnoxMenuScene.instance:radioRect())
end, function() KnoxRadioCard = nil end) == 0)
-- (the radio's card stays up by itself while the mouse is on it, and the mouse isn't the scene's there: QA, 2026-11-04)
card = {visible = false}
ok("the radio's card up, the mouse on it: he doesn't", autoStarts(function()
    KnoxRadioCard = {instance = {getIsVisible = function() return card.visible end},
        track = function(_, over) if over or card.visible then card.visible = true end end,
        hide = function() card.visible = false end}
    MX, MY = rectMid(KnoxMenuScene.instance:radioRect())
    frame(3)
    MX, MY = 5, 5
    MOUSE_FREE = false
end, function() MOUSE_FREE = nil end) == 0)
ok("and the card stays", card.visible == true)
KnoxRadioCard = nil
ok("the mouse on the menu's buttons: he doesn't", autoStarts(function() MOUSE_FREE = false end, function() MOUSE_FREE = nil end) == 0)

-- the look hook goes off with the scene, and with no scene there too (a Lua reset, QA 2026-11-04)
s = bar(false)
local cleared, clear0 = 0, knoxMenuLookClear
knoxMenuLookClear = function() cleared = cleared + 1 end
KnoxMenuScene.instance = nil
KnoxMenuScene.destroy()
ok("no scene: the look hook cleared all the same", cleared == 1, cleared)
knoxMenuLookClear = clear0
AUTHOR = false

-- Tab, H and the look at random, quickly ---------------------------------------------------
local seed = 12345
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n end
for run = 1, 4 do
    setSaves(THREE)
    AUTHOR = true
    startMenu(run % 2 == 0 and "camp" or "bar")
    if run == 4 then ANIM_ON = false end
    seconds(3)
    for i = 1, 3000 do
        local k = rnd(40)
        if k == 0 then KEYS["KEY_TAB"] = not KEYS["KEY_TAB"] end
        if k == 1 then KEYS["KEY_H"] = not KEYS["KEY_H"] end
        if k == 2 then KEYS["KEY_B"] = not KEYS["KEY_B"] end
        if k == 3 then BITE = false end
        frame(1)
    end
    KEYS = {}
    BITE = false
    seconds(6)
    local inst = KnoxMenuScene.instance
    ok("run " .. run .. ": no error in a frame", #ERRS == 0, ERRS[1])
    ok("run " .. run .. ": swipe over", KnoxMenuScene.swipe == nil)
    ok("run " .. run .. ": one scene on the UI", scenes() == 1, scenes())
    ok("run " .. run .. ": nothing left queued", #Events.OnPreUIDraw.list == 0, #Events.OnPreUIDraw.list)
    ok("run " .. run .. ": the menu visible iff not hidden", MainScreen.instance.visible == (not KnoxMenuScene.uiHidden), tostring(MainScreen.instance.visible) .. " hidden=" .. tostring(KnoxMenuScene.uiHidden))
    ok("run " .. run .. ": the skin is the scene's", (inst.Type == "KnoxMenuBar" and SKIN == "ice") or (inst.Type == "KnoxMenuScene" and SKIN == "sand"), tostring(inst.Type) .. "/" .. tostring(SKIN))
end

AUTHOR = false

-- an error in the middle of the frame --------------------------------------------------------
setSaves(THREE)
startMenu("bar")
seconds(3)
s = KnoxMenuScene.instance
local b0, e0 = CALLS.begin, CALLS.finish
HEROBOOM = true
frame(3)
HEROBOOM = false
frame(3)
ok("told once", #ERRS == 1, #ERRS)
ok("the frame goes on after", CALLS.begin - b0 >= 3)


-- the bar can't be: back to the camp ---------------------------------------------------------
setSaves(THREE)
TOP = {}
FILES = {["knox_menu_place.txt"] = {"KP1", "bar\twinter"}}
makeMain()
NEAR, ERRS, LOADS = {}, {}, {}
KEYS, BUTTONS = {}, {}
BAR_LOADS, BAR_FAILED, IN_MENU, POSED_ST, ANIM_ON = false, false, true, 2, true
KnoxMenuScene.instance, KnoxMenuScene.swipe, KnoxMenuScene.barFailed = nil, nil, nil
Events.OnPreUIDraw.list = {}
fire("OnMainMenuEnter")
seconds(3)
s = KnoxMenuScene.instance
ok("no pack: the camp", s.Type == "KnoxMenuScene", s.Type)
ok("no pack: sand", SKIN == "sand", SKIN)
ok("no pack: flagged", KnoxMenuScene.barFailed == true)
tap("KEY_TAB")
seconds(2)
ok("no pack: Tab does nothing", KnoxMenuScene.instance == s and KnoxMenuScene.swipe == nil)
setSaves(THREE)
startMenu("bar")
seconds(3)
BAR_FAILED = true
seconds(1)
BAR_FAILED = false
s = KnoxMenuScene.instance
ok("the video card refuses: the camp", s.Type == "KnoxMenuScene", s.Type)
ok("the video card refuses: flagged", KnoxMenuScene.barFailed == true)
ok("the video card refuses: nothing queued", #Events.OnPreUIDraw.list == 0)
-- it refuses in the middle of a swipe to the bar
setSaves(THREE)
startMenu("camp")
seconds(3)
KEYS["KEY_TAB"] = true
frame(4)
KEYS["KEY_TAB"] = nil
BAR_FAILED = true
seconds(1)
BAR_FAILED = false
seconds(2)
s = KnoxMenuScene.instance
ok("refuses mid swipe: the camp", s.Type == "KnoxMenuScene", s.Type)
ok("refuses mid swipe: over", KnoxMenuScene.swipe == nil and scenes() == 1, scenes())


-- a resolution change and the game's start in a swipe ------------------------------------------
setSaves(THREE)
startMenu("bar")
seconds(3)
KEYS["KEY_TAB"] = true
frame(10)
KEYS["KEY_TAB"] = nil
ok("in a swipe", KnoxMenuScene.swipe ~= nil)
fire("OnResolutionChange")
seconds(1)
ok("resolution: swipe gone", KnoxMenuScene.swipe == nil)
ok("resolution: one scene", scenes() == 1, scenes())
ok("resolution: no error", #ERRS == 0, ERRS[1])
setSaves(THREE)
startMenu("bar")
seconds(3)
KEYS["KEY_TAB"] = true
frame(10)
KEYS["KEY_TAB"] = nil
fire("OnGameStart")
ok("game's start: no scene left", scenes() == 0, scenes())
ok("game's start: no skin of the menu", SKIN == nil, SKIN)


-- 13 Dec, author. WalkTest covers the body and camera. Here the real menu lends them the view.
setSaves(THREE)
startMenu("bar")
seconds(3)
s = KnoxMenuScene.instance
do
    local starts, stops, leaving = 0, 0, false
    knoxBarWalkStart = function() starts, leaving = starts + 1, false end
    local locked, view = false, {-1.75,1.65,-1.23,-1.75,1.3,0.61}
    knoxBarWalkStep = function(obj,fov,x,y,z,tx,ty,tz,still,paused) locked=paused return not leaving end
    knoxBarWalkLeave = function() leaving = true end
    knoxBarWalkStop = function() stops = stops + 1 end
    knoxBarWalkView = function(i) return i == 9 and 60 or view[i+1]/1.22 end
    knoxBarWalkDark = function() return 0 end
    KEYS.KEY_LCONTROL = true
    tap("KEY_W")
    KEYS.KEY_LCONTROL = nil
    KnoxMenuNewsReader = {instance = {}}
    tap("KEY_A")
    KnoxMenuNewsReader = nil
    ok("walk: blocked by a modifier or news", starts == 0)
    -- 18 Dec, author. The real pose is tested separately in WinterTest.
    local raised, presses = false, 0
    knoxWinterWatch = function(command, light, dt, minute)
        if command == 1 then raised, presses = not raised, presses + 1 end
        if command == -1 then raised = false end
        return raised and 0 or -1
    end
    KnoxSettings = {instance = {}}
    tap("KEY_T")
    KnoxSettings = nil
    ok("watch: no input through settings", presses == 0)
    tap("KEY_T", 7)
    seconds(1)
    tap("KEY_TAB")
    tap("KEY_W")
    tap("KEY_H")
    tap("KEY_B")
    ok("watch: owns menu input", presses == 1 and s.watching and s.uiOff and not s.switchK
        and not s.walking and not s.eyes.busy and not KnoxMenuScene.uiHidden)
    tap("KEY_T")
    seconds(1)
    ok("watch: returns menu", presses == 2 and not s.watching and not s.uiOff and not s.uiAway)
    tap("KEY_T")
    BUTTONS[1] = true
    frame(3)
    BUTTONS[1] = nil
    seconds(1)
    ok("watch: RMB dismisses without reopening", not s.watching and not s.uiOff and not s.ctxMenu)
    local garland = s.garlandSaved()
    local roomStarts, roomTime = CALLS.barStart, s.clock
    SCREEN_W, SCREEN_H = 2560, 1440
    fire("OnResolutionChange")
    ok("resize in place: keep same cast, weather and room", KnoxMenuScene.instance == s
        and s.clock == roomTime and CALLS.barStart == roomStarts and s.width == 2560
        and s.scene.width == 2560 and s.fx.height == 1440)
    SCREEN_W, SCREEN_H = nil, nil
    fire("OnResolutionChange")
    local u, h = KnoxTheme.settings, KnoxHot
    local refresh, applied = 0, nil
    KnoxTheme.settings = {}
    knoxWinterSet = function(prefs) applied = prefs["bar.light"] end
    knoxWinterReload = function() refresh = refresh + 1 end
    tap("KEY_F6")
    ok("viewer shortcuts off outside DEV", not applied)
    KnoxHot = {}
    tap("KEY_F5", 6)
    tap("KEY_F6", 6)
    ok("viewer reload and cycle once", refresh == 1 and applied == "1")
    tap("KEY_F7")
    ok("viewer original", applied == "0")
    tap("KEY_F7")
    ok("viewer return to study", applied == "1")
    KnoxSettings = {instance = {}}
    tap("KEY_F6")
    KnoxSettings = nil
    ok("viewer ignores panel input", applied == "1")
    local saved = KnoxTheme.saveSettings
    KnoxTheme.saveSettings = function() end
    KnoxTheme.settings["bar.light"] = "6"
    s:flipGarland(true)
    KnoxTheme.settings["bar.wire"] = "0"
    tap("KEY_G")
    ok("G restores zero brightness in one press", s.garlandSaved() and KnoxTheme.settings["bar.wire"] == "100")
    KnoxTheme.settings["bar.wire"] = "0"
    s:flipGarland(false)
    ok("explicit off keeps brightness", not s.garlandSaved() and KnoxTheme.settings["bar.wire"] == "0")
    s:flipGarland(true)
    ok("explicit on lights a dark wire", s.garlandSaved() and KnoxTheme.settings["bar.wire"] == "100")
    s:flipGarland(garland)
    KnoxTheme.saveSettings = saved
    knoxWinterSet, knoxWinterReload, KnoxTheme.settings, KnoxHot = nil, nil, u, h
    KnoxHot = nil
    tap("KEY_W")
    ok("public bar keeps the menu camera", starts == 0 and not s.walking)
    KnoxHot = {}
    FOCUSED = false
    tap("KEY_D")
    tap("KEY_G")
    FOCUSED = true
    ok("walk: ignores input while unfocused", starts == 0 and s.garlandSaved() == garland)
    KnoxSettings = {instance = {}}
    KEYS.KEY_G, KEYS.KEY_W = true, true
    frame(2)
    KnoxSettings = nil
    frame(2)
    ok("walk: closing settings doesn't re-use a held key", starts == 0 and s.garlandSaved() == garland)
    KEYS.KEY_G, KEYS.KEY_W = nil, nil
    frame(2)
    tap("KEY_G", 6)
    ok("walk: G once per press", s.garlandSaved() ~= garland)
    tap("KEY_G")
    for i, key in ipairs({"KEY_W", "KEY_A", "KEY_S", "KEY_D"}) do
        if i == 3 then tap("KEY_H") seconds(1) end
        tap(key)
        tap("KEY_TAB")
        tap("KEY_H")
        tap("KEY_B")
        ok("walk: " .. key .. " takes the view once", starts == i and s.walking and s.viewFov == 60
            and KnoxMenuScene.uiHidden and not s.switchK and not s.eyes.busy)
        if i == 1 then
            tap("KEY_T")
            tap("KEY_E")
            ok("watch: walk on hold", locked and s.watching and not (s.story and s.story.open))
            tap("KEY_ESCAPE")
            ok("watch: Esc leaves walk intact", not s.watching and s.walking and not locked and not leaving)
            knoxWinterWatch = nil
        end
        if i == 1 and KnoxBarStories.walkEnabled then
            tap("KEY_E")
            ok("walk: a conversation stops the camera", s.story.open and s.story.target==1 and locked)
            tap("KEY_ESCAPE")
            ok("walk: first Escape gives back the walk", s.walking and not s.story.open and not leaving and not locked)
        elseif not KnoxBarStories.walkEnabled then
            if i == 2 then view = {1.95,1.65,-6.8,2.4,1.85,-7.9} end -- garland
            if i == 3 then view = {-1.52,1.65,3.03,-1.52,1.18,4.03} end -- lamp
            if i == 4 then view = {-3.3,1.65,-6.93,-3.3,2.08,-7.93} end -- album
            local lights, wick = s.garlandSaved(), s.wickLow
            tap("KEY_G", 5)
            ok("walk: G works without E or dialogue " .. key, s.garlandSaved() ~= lights)
            tap("KEY_G")
            tap("KEY_E")
            ok("walk: no prompt or pause " .. key, not s.story and s.walking and locked == false)
            ok("walk: scenery unchanged " .. key, lights == s.garlandSaved() and wick == s.wickLow)
        end
        tap("KEY_ESCAPE")
        seconds(1)
        ok("walk: Esc restores the view and H", stops == i and not s.walking and s.viewFov == nil
            and KnoxMenuScene.uiHidden == (i >= 3))
    end
    for _, hidden in ipairs({false, true}) do
        startMenu("bar")
        seconds(3)
        local bar = KnoxMenuScene.instance
        if hidden then tap("KEY_H") end
        tap("KEY_W")
        seconds(0.5)
        ok("fallback: in a walk", bar.walking and KnoxMenuScene.uiHidden)
        bar:backToCamp("test")
        seconds(2)
        ok("fallback: H restored after a walk " .. tostring(hidden), not bar.walking
            and KnoxMenuScene.uiHidden == hidden and MainScreen.instance.visible == not hidden)
    end
    KnoxHot = h
end


-- the overhaul's stage 2 ----------------------------------------------------------------------------
-- the camp gone by a swipe: the bar's things keep their light (the tints are all cleared at once)
local function tintsLost(sc)
    local n = 0
    for _, o in ipairs(sc.objects) do
        if o.tinted and o.world and not o.height and not o.tint and not NEAR[-o.px .. "," .. o.py .. "," .. o.pz] then n = n + 1 end
    end
    return n
end
setSaves(THREE)
startMenu("camp")
seconds(4)
local camp = KnoxMenuScene.instance
KEYS["KEY_TAB"] = true
frame(4)
KEYS["KEY_TAB"] = nil
for _ = 1, 40 do
    frame(1)
    if KnoxMenuScene.instance ~= camp then break end
end
s = KnoxMenuScene.instance
ok("Tab: the bar is up under the swipe", s ~= camp and s.Type == "KnoxMenuBar", s.Type)
s.revealDone = true     -- (its light spread already: nobody lights them again of himself)
seconds(3)
ok("Tab over: the camp gone", camp.retired == true and KnoxMenuScene.swipe == nil)
ok("Tab over: nothing of the bar left in full light", tintsLost(s) == 0, tintsLost(s))

-- H, then the diary: the new game's screen is seen
setSaves(THREE)
startMenu("camp")
seconds(4)
s = KnoxMenuScene.instance
tap("KEY_H")
seconds(1)
ok("H: the menu away", s.uiOff == true and MainScreen.instance.visible == false)
s:newGame()
ok("the diary: a new game's screen open", CALLS.solo >= 1 and MainScreen.instance.soloScreen.visible == true)
ok("the diary: the menu back with it", KnoxMenuScene.uiHidden == false and s.uiOff == false and MainScreen.instance.visible == true)
seconds(1)
ok("the diary: not dimmed", s.menuK == 1, s.menuK)

-- a load that fails: the one asleep back in his rest as it is now
local function comeBackWith(stir, side, empty)
    setSaves(THREE)
    startMenu("bar")
    seconds(4)
    local sc = KnoxMenuScene.instance
    local c = sc.heroAt[1]
    c.sleepSide, c.sleepEmpty, c.stir = side, empty, stir
    sc:leave(c)
    sc:comeBack()
    return c, sc
end
local c = comeBackWith({kind = "swat", at = 0, knocked = true})
ok("a failed load, swatted: the hand empty", c.anim == "knoxbar_stool_e" and c.sleepEmpty == true, c.anim)
ok("a failed load, swatted: the stir over", c.stir == nil)
c = comeBackWith({kind = "swat", at = 0})
ok("a failed load, about to swat: round the bottle still", c.anim == "knoxbar_stool" and not c.sleepEmpty, c.anim)
c = comeBackWith({kind = "shift", at = 0})
ok("a failed load, shifting: on his other side", c.anim == "knoxbar_stool_b" and c.sleepSide == "b", c.anim)
c = comeBackWith(nil, "b", true)
ok("a failed load, at rest: as he was", c.anim == "knoxbar_stool_eb", c.anim)
c = comeBackWith(nil)
ok("a failed load, untouched: as he was", c.anim == "knoxbar_stool", c.anim)

-- H, Tab, and no scene comes: the menu shown again
setSaves(THREE)
startMenu("camp")
seconds(4)
tap("KEY_H")
seconds(1)
ok("H before it: away", MainScreen.instance.visible == false)
local init0 = knoxMenuInit
knoxMenuInit = function() return false end
tap("KEY_TAB")
seconds(2)
knoxMenuInit = init0
ok("no scene came: the menu shown", MainScreen.instance.visible == true, MainScreen.instance.visible)
ok("no scene came: not hidden any more", KnoxMenuScene.uiHidden == false and KnoxMenuScene.uiHidList == nil)
ok("no scene came: the swipe over", KnoxMenuScene.swipe == nil and KnoxMenuScene.instance == nil)

-- the bar swiped out takes the narrator's look with it
s = bar(true)
tap("KEY_B")
seconds(1)
ok("in the look", s.eyes.busy == true)
n = BITE_STOPS
tap("KEY_TAB")
seconds(4)
ok("Tab, the look not over yet: it stops with the bar", BITE_STOPS > n and BITE == false, BITE_STOPS - n)
AUTHOR = false

-- a key held through a rebuild is no press
setSaves(THREE)
startMenu("camp")
seconds(4)
KEYS["KEY_H"] = true
frame(2)
ok("H held: away", KnoxMenuScene.uiHidden == true)
KEYS["KEY_H"] = nil
frame(2)
tap("KEY_H")
ok("H again: back", KnoxMenuScene.uiHidden == false)
KEYS["KEY_H"] = true
KnoxMenuScene.uiHidden = false
KnoxMenuScene.create()
seconds(1)
ok("H held through a rebuild: nothing", KnoxMenuScene.uiHidden == false)
KEYS["KEY_H"] = nil
frame(2)
tap("KEY_H")
ok("H let go and pressed: works", KnoxMenuScene.uiHidden == true)
s = bar(true)
n = BITE_STARTS
KEYS["KEY_B"] = true
KnoxMenuScene.create()
seconds(4)
ok("B held through a rebuild: no look", BITE_STARTS == n, BITE_STARTS - n)
KEYS["KEY_B"] = nil
frame(2)
tap("KEY_B")
ok("B let go and pressed: the look", BITE_STARTS == n + 1, BITE_STARTS - n)
BITE = false
AUTHOR = false

-- the bar's frame failing time after time: the camp; failing now and then: the bar stays
setSaves(THREE)
startMenu("bar")
seconds(3)
s = KnoxMenuScene.instance
HEROBOOM = true
frame(10)
HEROBOOM = false
seconds(2)
ok("a few frames fail: the bar stays", KnoxMenuScene.instance == s and not KnoxMenuScene.barFailed)
KnoxMenuNewsCards = setmetatable({}, {__index = function() error("boom in the news cards") end})
seconds(3)
KnoxMenuNewsCards = nil
seconds(1)
ok("every frame fails: the camp", KnoxMenuScene.instance.Type == "KnoxMenuScene", KnoxMenuScene.instance.Type)
ok("every frame fails: flagged", KnoxMenuScene.barFailed == true)
ok("every frame fails: one scene", scenes() == 1, scenes())
s = KnoxMenuScene.instance
KnoxMenuNewsCards = setmetatable({}, {__index = function() error("boom in the news cards") end})
seconds(3)
KnoxMenuNewsCards = nil
seconds(1)
ok("in the camp: nowhere to go, it stays", KnoxMenuScene.instance == s)

-- the bar's build failing at its very start, the swipe under way: the camp goes on, nothing thrown (QA)
KnoxMenuScene.barFailed = nil
setSaves(THREE)
startMenu("camp")
seconds(4)
local aim0, thrown = KnoxMenuBar.aimCamera, 0
KnoxMenuBar.aimCamera = function() error("boom before its objects") end
KEYS["KEY_TAB"] = true
for _ = 1, 8 do if not pcall(frame, 1) then thrown = thrown + 1 end end
KEYS["KEY_TAB"] = nil
for _ = 1, 200 do if not pcall(frame, 1) then thrown = thrown + 1 end end
KnoxMenuBar.aimCamera = aim0
ok("the build failing at its start: nothing thrown", thrown == 0, thrown)
ok("the build failing at its start: a camp up", KnoxMenuScene.instance and KnoxMenuScene.instance.Type == "KnoxMenuScene", KnoxMenuScene.instance and KnoxMenuScene.instance.Type)
ok("the build failing at its start: flagged", KnoxMenuScene.barFailed == true)
ok("the build failing at its start: one scene", scenes() == 1, scenes())
ok("the build failing at its start: the swipe over", KnoxMenuScene.swipe == nil)
KnoxMenuScene.barFailed = nil

-- nothing is taken out of a bag in the bar; the camp as it was
ok("the bar: no keepsakes", KnoxMenuBar.noKeeps == true)
ok("the camp: keepsakes", KnoxMenuScene.noKeeps == nil)

-- the bar's sounds by the game's sound slider
setSaves(THREE)
startMenu("bar")
seconds(3)
s = KnoxMenuScene.instance
local moan0, moanNear = knoxCampMoan, nil
knoxCampMoan = function(_, near) moanNear = near end
ok("the slider at its top: as they were", s:sfxK() == 1, s:sfxK())
SOUND_SLIDER = 5
ok("the slider half way: half", s:sfxK() == 0.5, s:sfxK())
s.moanAt = s.clock
frame(2)
ok("a moan by the slider", moanNear == 0.5, moanNear)
SOUND_SLIDER = 0
ok("the slider down: none", s:sfxK() == 0, s:sfxK())
SOUND_SLIDER = 10
knoxCampMoan = moan0
ok("the camp's: no slider of its own", KnoxMenuScene.sfxK == nil)

-- the narrator's clothes out of the character creation's list of all clothes
local all = getAllItemsForBodyLocation("base:jacket")
ok("all clothes: none of the narrator's", #all == 2 and all[1] == "Base.Jacket_Black" and all[2] == "Base.Vest", #all)

-- H with the animations off: at once
setSaves(THREE)
startMenu("camp")
seconds(4)
s = KnoxMenuScene.instance
ANIM_ON = false
KEYS["KEY_H"] = true
frame(3)
KEYS["KEY_H"] = nil
frame(1)
ok("no animations, H: gone at once", s.menuK == 0 and s.uiOff == true, s.menuK)
tap("KEY_H")
frame(2)
ok("no animations, H again: back at once", s.menuK == 1 and s.uiOff == false, s.menuK)
ANIM_ON = true

-- when the hero is written (the author, 2026-11-06: not once a minute): into the game and a moment
-- later, the clothes, the save, death; nothing on the game's tick while none is waiting
do
    local written = 0
    local previousClock, originalWriter, lastMinute = getGameTime, KnoxStorage.writer, nil
    getGameTime = function()
        return {getHour = function() return 5 end, getMinutes = function() return 17 end}
    end
    KnoxStorage.writer = function(name, append)
        if name == "knox_watch.txt" then
            return {write = function(_, value) lastMinute = tonumber(value) end, close = function() end}
        end
        return originalWriter(name, append)
    end
    if KnoxMenuBag then KnoxMenuBag.write = function() end end
    knoxMenuSnapshot = function() written = written + 1; return true end
    local hero = {isDead = function() return false end, getX = function() return 0 end, getY = function() return 0 end}
    getSpecificPlayer = function() return hero end
    NOW = NOW + 10000   -- (a wait left by the games started above)
    fire("OnTick")
    written = 0
    local ticks = #Events.OnTick.list
    fire("OnGameStart")
    ok("hero: written into the game", written == 1, written)
    ok("hero: the tick waits for the second", #Events.OnTick.list == ticks + 1, #Events.OnTick.list)
    NOW = NOW + 2900
    fire("OnTick")
    ok("hero: not before its time", written == 1, written)
    fire("OnClothingUpdated", hero)
    NOW = NOW + 200
    fire("OnTick")
    ok("hero: clothes in the wait keep the later time", written == 1, written)
    ok("hero: one wait for the two", #Events.OnTick.list == ticks + 1, #Events.OnTick.list)
    NOW = NOW + 1400
    fire("OnTick")
    ok("hero: written once for the burst", written == 2, written)
    ok("hero: nothing on the tick after", #Events.OnTick.list == ticks, #Events.OnTick.list)
    NOW = NOW + 3600000
    fire("EveryTenMinutes")
    fire("OnTick")
    ok("hero: time alone writes nothing", written == 2, written)
    ok("watch: no save on load or clothing update", lastMinute == nil)
    fire("OnSave")
    ok("watch: exit minute", lastMinute == 317)
    getGameTime, KnoxStorage.writer = previousClock, originalWriter
    ok("hero: written leaving the save", written == 3, written)
    fire("OnPlayerDeath", hero)
    ok("hero: written at death", written == 4, written)
    local oldClient = isClient
    isClient = function() return true end
    fire("OnGameStart")
    fire("OnClothingUpdated", hero)
    fire("OnPlayerDeath", hero)
    fire("OnSave")
    ok("MP: no snapshot or delayed tick", written == 4 and #Events.OnTick.list == ticks)
    isClient = oldClient
    getSpecificPlayer = function() return nil end
end

-- The game's save-file dialog owns input, including a dialog opened from camp.
do
    setSaves(THREE)
    startMenu("camp")
    frame(5)
    local scene = KnoxMenuScene.instance
    MainScreen.instance.checkSavefileModal = {}
    ok("no hotspot under the save question", not scene:menuIdle())
    tap(Keyboard.KEY_H)
    tap(Keyboard.KEY_TAB)
    ok("no H or Tab under the save question", not KnoxMenuScene.uiHidden and not scene.switchK)
    MainScreen.instance.checkSavefileModal = nil
end

-- A left step from zero in Kahlua may not be passed to a Java array as -1.
do
    local count, tune, name = knoxBarWalkTunes, knoxBarWalkTune, knoxBarWalkTuneName
    knoxBarWalkTunes = function() return 7 end
    knoxBarWalkTune = function(i) assert(i >= 0 and i < 7) return i end
    knoxBarWalkTuneName = function() return "walk" end
    local scene = {clock = 5}
    KEYS[Keyboard.KEY_LBRACKET] = true
    local worked = pcall(KnoxMenuBar.walkTuneKeys, scene)
    ok("DEV walk controls wrap backwards", worked and scene.walkTuned == 6)
    KEYS[Keyboard.KEY_LBRACKET] = nil
    knoxBarWalkTunes, knoxBarWalkTune, knoxBarWalkTuneName = count, tune, name
end

-- The real card and its separate drag layer must both leave the menu.
do
    startMenu("camp")
    ISPanel = ISUIElement
    ISUIElement.bringToTop = function() end
    local k = MOD .. "/42/media/lua/client/Knox/"
    assert(loadstring(readfile(k .. "KnoxMenuKeep.lua"), "KnoxMenuKeep.lua"))()
    assert(loadstring(readfile(k .. "KnoxMenuBag.lua"), "KnoxMenuBag.lua"))()
    local tile, oldCategory = {type = "Base.Spoon"}, KnoxTheme.category
    KnoxTheme.category = {misc = {}}
    local bag = {sections = {{items = {tile}}}}
    KnoxBagCard.open({10, 10, 5, 5}, 1920, bag, "Hero", "Sandbox/World")
    local card = KnoxBagCard.instance
    card.hovered = tile
    card:updateLift()
    KnoxMenuKeep.drag = {tile = tile}
    KnoxKeepDragLayer.ensure()
    local drag = KnoxKeepDragLayer.instance
    ANIM_ON = false
    ok("dragging without animations", pcall(drag.render, drag))
    ANIM_ON = true
    local d = {kg=1, onGround=true}
    local oldX, oldY = MX, MY
    drag:follow(d)
    drag.inertia.ms = NOW + 3600000
    MX, MY = oldX+20, oldY+10
    local x, y, a = drag:follow(d)
    ok("clock rollback cannot fling a keepsake", x==oldX and y==oldY and a==1)
    MX, MY = oldX, oldY
    KnoxBagCard.hide()
    ok("hidden card forgets bag", not luaHolds(card, bag) and not luaHolds(card, tile))
    fire("OnGameStart")
    ok("no bag or drag UI in game", not card.inUI and not drag.inUI and not KnoxBagCard.instance and not KnoxKeepDragLayer.instance)
    ok("no keepsake dragged into game", KnoxMenuKeep.drag == nil)
    KnoxTheme.category = oldCategory
end

-- The card is just a snapshot. Ignore bad records without losing the rest.
do
    local originalBag = knoxMenuBag
    local function loadBag(rows)
        knoxMenuBag = function() return "KB1\n" .. rows end
        return KnoxMenuBag.read("Sandbox/World")
    end
    local small = "S\tBag\tBase.Bag\t-\t4\t2\t6\t4x1+2\tback"
    local item = "I\tBase.Spoon\tSpoon\ttex\t2\t0\t0\t1\t1\t1\tmisc"
    local b = loadBag(small .. "\n" .. item)
    ok("older bag without compartments", b and b.back.items[1].name == "Spoon" and b.back.allRows == 2)
    for _, value in ipairs({"0", "-3", "1.5", "1e309", "nan", "1000000000"}) do
        ok("unsafe column count " .. value, not loadBag("S\tBag\tBase.Bag\t-\t" .. value .. "\t2\t6"))
    end
    ok("oversized partial row refused", not loadBag("S\tBag\tBase.Bag\t-\t4\t2\t100000000"))
    ok("infinite overflow refused", not loadBag(small .. "\t1e309"))
    b = loadBag(small .. "\nI\tbad\n" .. item)
    ok("truncated item skipped", b and #b.back.items == 1 and b.back.items[1].name == "Spoon")
    knoxMenuBag = originalBag
end

do
    local K = KnoxMenuKeep
    K.list = {{type="Base.Spoon", x=1, z=1, yaw=0}}
    local ghost = {id="km_keep_ghost"}
    K.drag = {type="Base.Spoon", ghost=ghost}
    local scene = setmetatable({objects={ghost}, scene={javaObject={fromLua1=function() end}}},
        {__index=KnoxMenuScene})
    KnoxMenuScene.instance = scene
    local oldSave, oldReader = K.save, KnoxStorage.reader
    K.save = function() end
    K.reset()
    ok("reset removes held ghost", #scene.objects == 0 and not K.drag)
    local k = {type="Base.Spoon", x=1, z=1, yaw=0}
    scene.objects = {{keep=k}}
    k.obj, k.skinned = scene.objects[1], true
    K.list = {k}
    scene:retire()
    ok("retiring a camp releases keepsake models", not k.obj and not k.skinned)
    local files = {"KK1", "Base.Spoon\t1e309\t1\t0", "Base.Spoon\t0.2\t0.3\t45"}
    local n = 0
    KnoxStorage.reader = function()
        return {close=function() end, readLine=function() n=n+1 return files[n] end}
    end
    K.list = nil
    local valid = K.load()
    ok("invalid keepsake coordinates skipped", #valid == 1 and valid[1].x == 0.2)
    K.save, KnoxStorage.reader = oldSave, oldReader
    KnoxMenuScene.instance = nil
end

assert(loadstring(readfile(MOD .. "/tools/scene/front.lua"), "front.lua"))(ok)
assert(loadstring(readfile(MOD .. "/tools/scene/radio.lua"), "radio.lua"))(ok)
assert(loadstring(readfile(MOD .. "/tools/scene/order.lua"), "order.lua"))(ok)
say("scene: " .. pass .. " pass, " .. fail .. " fail")
