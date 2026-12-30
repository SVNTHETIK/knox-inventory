-- KnoxSaveGuard outside the game (tools/saveguard/test.ps1): which saves have lost
-- Knox, what is written back, a "no" kept.

local pass, fail = 0, 0
local function check(name, ok, detail)
    if ok then pass = pass + 1 else fail = fail + 1; print("FAIL " .. name .. (detail and (" : " .. tostring(detail)) or "")) end
end

-- a mod list as the game's ActiveMods
local function modList(ids)
    local m = {ids = {}}
    for _, id in ipairs(ids) do table.insert(m.ids, id) end
    function m:isModActive(id) for _, x in ipairs(self.ids) do if x == id then return true end end return false end
    function m:setModActive(id, on)
        if on and not self:isModActive(id) then table.insert(self.ids, id) end
    end
    function m:copyFrom(o) self.ids = {}; for _, x in ipairs(o.ids) do table.insert(self.ids, x) end end
    return m
end

local saves = {
    {rel = "Sandbox/Lost", mods = modList({"ZombieBuddy"}), snap = true},          -- lost Knox
    {rel = "Sandbox/Fine", mods = modList({"ZombieBuddy", "KnoxInventory"}), snap = true},
    {rel = "Sandbox/NeverKnox", mods = modList({"SomeMod"}), snap = false},      -- never played with Knox
    {rel = "Sandbox/LostAll", mods = modList({}), snap = true},                  -- lost both
    {rel = "Sandbox/Beta", mods = modList({"ZombieBuddy", "KnoxInventoryBeta"}), snap = true},   -- played with the other Knox
    {rel = "Multiplayer/Server", mods = modList({"SomeMod"}), snap = true, mp = true},
}
function getFullSaveDirectoryTable() local t = {} for _, s in ipairs(saves) do table.insert(t, s.rel) end return t end
function getSaveInfo(rel)
    for _, s in ipairs(saves) do
        if s.rel == rel then return {activeMods = s.mods, saveName = rel, saveDir = rel, gameMode = s.mp and "Multiplayer" or "Sandbox"} end
    end
end
local reads = 0
function knoxMenuInfo(rel)
    reads = reads + 1
    for _, s in ipairs(saves) do if s.rel == rel then return s.snap and {name = "x"} or nil end end
end

local written = {}
local current, default = modList({}), modList({"ZombieBuddy", "KnoxInventory", "MenuMod"})
ActiveMods = {getById = function(id) return id == "currentGame" and current or default end}
function manipulateSavefile(rel, action)
    local ids = {}
    for _, x in ipairs(current.ids) do table.insert(ids, x) end
    written[rel] = {action = action, ids = ids}
    for _, s in ipairs(saves) do if s.rel == rel then s.mods = modList(ids) end end
end

local files = {}
function getFileReader(name)
    local text = files[name]
    if not text then return nil end
    local lines, i = {}, 0
    for l in string.gmatch(text, "[^\r\n]+") do table.insert(lines, l) end
    return {readLine = function() i = i + 1; return lines[i] end, close = function() end}
end
function getFileWriter(name)
    local buf = {}
    return {write = function(_, s) table.insert(buf, s) end, close = function() files[name] = table.concat(buf) end}
end

local G = KnoxSaveGuard
local lost = G.lost()
local names = {}
for _, s in ipairs(lost) do names[s.rel] = true end
check("lost: the save played with Knox that has lost it", names["Sandbox/Lost"])
check("lost: one that lost both mods", names["Sandbox/LostAll"])
check("lost: not one that has Knox", not names["Sandbox/Fine"])
check("lost: not one never played with Knox", not names["Sandbox/NeverKnox"])
check("lost: not one played with the other Knox (release / beta)", not names["Sandbox/Beta"])
check("lost: no multiplayer saves", not names["Multiplayer/Server"])
check("lost: no snapshots read when Knox already present", reads == 3, reads)

for _, s in ipairs(lost) do G.restore(s) end
local w = written["Sandbox/LostAll"]
check("restore: written as the game does", w and w.action == "WriteModsDotTxt")
check("restore: ZombieBuddy before Knox", w and w.ids[1] == "ZombieBuddy" and w.ids[2] == "KnoxInventory", w and table.concat(w.ids, ","))
local w2 = written["Sandbox/Lost"]
check("restore: the save's own mods kept", w2 and w2.ids[1] == "ZombieBuddy" and w2.ids[2] == "KnoxInventory" and #w2.ids == 2, w2 and table.concat(w2.ids, ","))
check("restore: the current game's list back to the menu's", current:isModActive("MenuMod"))

-- a "no" is kept
files["knox_saveguard.txt"] = "Sandbox/Lost\r\n"
saves[1].mods = modList({"ZombieBuddy"})
local again = G.lost()
local still = false
for _, s in ipairs(again) do if s.rel == "Sandbox/Lost" then still = true end end
check("skip: a save said no to is not asked again", not still)

-- Only the front end ticks here in B42. Never put this dialog inside a world.
files["knox_saveguard.txt"] = nil
Events.OnMainMenuEnter.fire()
Events.OnMainMenuEnter.fire()
check("only one front-end wait", #Events.OnFETick == 1 and #Events.OnTick == 0)
for i = 1, 19 do Events.OnFETick.fire() end
check("no early dialog", DIALOG == nil)
KnoxMenuNewsReader = {instance = {}}
Events.OnFETick.fire()
check("waits behind news", DIALOG == nil)
KnoxMenuNewsReader.instance = nil
KnoxMenuScene = {instance = {mode = "launched"}}
Events.OnFETick.fire()
check("no dialog over a loading save", DIALOG == nil)
KnoxMenuScene.instance.mode = "idle"
UIManager = {isModalVisible = function() return true end}
Events.OnFETick.fire()
check("waits behind other modals", DIALOG == nil)
UIManager = nil
Events.OnFETick.fire()
check("asks in menu and stops ticking", DIALOG and DIALOG.text == "IGUI_Knox_SaveGuard" and #Events.OnFETick == 0)
if DIALOG then
    saves[1].mods = modList({"NewlyEnabled"})
    DIALOG.reply("YES")
    check("modal uses the current mod list", saves[1].mods:isModActive("NewlyEnabled") and saves[1].mods:isModActive("KnoxInventory"))
end
Events.OnMainMenuEnter.fire()
Events.OnGameStart.fire()
check("no pending checks in game", #Events.OnFETick == 0 and #Events.OnTick == 0)

-- The game's write call returns nothing, even when the file could not be written.
WORLD = "Sandbox/NeverKnox"
local write = manipulateSavefile
for _, failure in ipairs({"silent", "exception"}) do
    manipulateSavefile = function() if failure == "exception" then error("read only") end end
    MainScreen.continueLatestSaveAux()
    check("first load offers Knox " .. failure, DIALOG and DIALOG.text == "IGUI_Knox_SaveGuard_Load")
    if DIALOG then DIALOG.reply("YES") end
    check("menu restored " .. failure, current:isModActive("MenuMod") and not current:isModActive("SomeMod"))
    check("never launch without consent " .. failure, LOADED == 0)
    check("error shown " .. failure, DIALOG and DIALOG.text == "IGUI_Knox_SaveGuard_Failed" and not DIALOG.yesno)
    if DIALOG then DIALOG.reply("OK") end
end
manipulateSavefile = write
MainScreen.continueLatestSaveAux()
if DIALOG then DIALOG.reply("YES") end
check("success launches just once", LOADED == 1 and saves[3].mods:isModActive("KnoxInventory") and saves[3].mods:isModActive("SomeMod"))
check("dialog finished", DIALOG == nil and not MainScreen.instance.checkSavefileModal)
local loaded = LOADED
WORLD = "Multiplayer/Server"
MainScreen.continueLatestSaveAux()
check("MP is left to the game", LOADED == loaded + 1 and not DIALOG and not written[WORLD])
G.restore({rel = WORLD, mods = saves[6].mods})
check("MP cannot be rewritten via a stale dialog", not written[WORLD])
WORLD = "Sandbox/Lost"
saves[1].mods = modList({"FirstMod"})
MainScreen.continueLatestSaveAux()
WORLD = "Sandbox/Fine"
if DIALOG then DIALOG.reply("YES") end
check("world changed behind dialog", LOADED == loaded + 1 and not saves[1].mods:isModActive("KnoxInventory"))
WORLD = "Sandbox/Lost"
MainScreen.continueLatestSaveAux()
if DIALOG then DIALOG.reply("NO") end
check("play without Knox still loads", LOADED == loaded + 2 and not saves[1].mods:isModActive("KnoxInventory"))
MainScreen.continueLatestSaveAux()
check("a refusal is remembered", LOADED == loaded + 3 and not DIALOG)

-- A controller already in the menu, a late connection and a switch to
-- another focus. No gameplay player number belongs to this modal.
local main, old = MainScreen.instance, {}
local pad, other = {focus = old}, {focus = {}}
local second = other.focus
local menuPad = pad
JoypadState = {getMainMenuJoypad = function() return menuPad end}
function updateJoypadFocus(p)
    if p.focus then p.focus.joyfocus = p end
end
local function offer()
    files["knox_saveguard.txt"] = nil
    WORLD = "Sandbox/Lost"
    MainScreen.continueLatestSaveAux()
end
offer()
check("only menu controller focuses question", DIALOG and DIALOG.player == nil
    and pad.focus == DIALOG and DIALOG.prevFocus == old and other.focus == second)
if DIALOG then DIALOG.reply("NO") end
check("controller focus restored", pad.focus == old and other.focus == second)
menuPad = nil
offer()
check("late connection sees modal", DIALOG and MainScreen.getCurrentFocusForController(main) == DIALOG)
menuPad = pad
pad.focus = MainScreen.getCurrentFocusForController(main)
updateJoypadFocus(pad)
if DIALOG then DIALOG.reply("NO") end
check("late connection returns to menu", pad.focus == main and MainScreen.getCurrentFocusForController(main) == main)
offer()
pad.focus = old
if DIALOG then DIALOG.reply("NO") end
check("does not steal changed focus", pad.focus == old)
offer()
Events.OnGameStart.fire()
check("game start releases the menu controller", not DIALOG and pad.focus == nil and other.focus == second)

print(string.format("DONE pass=%d fail=%d", pass, fail))
