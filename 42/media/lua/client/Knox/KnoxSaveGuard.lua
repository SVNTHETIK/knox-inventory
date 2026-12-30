-- Knox dropped out of a save: when Steam updates the mod while the game runs, the
-- mod's folder is half there for a moment (the game holds its Java part open),
-- the game counts the mod as missing until it is restarted, loads the save
-- without it and writes the save's mods.txt without it - and its own Mods
-- screen won't switch it back on before a restart (players' reports, 2026-10-16
-- and 17: "Knox disappeared from my save", "the interface is gone in the game").
--
-- In the main menu Knox looks at the latest saves: one that has Knox's own files
-- (the hero's snapshot for the camp: it was played with Knox) but no Knox in its
-- mods.txt has lost it, not had it removed. Knox asks, once, whether to add it
-- back, and writes mods.txt as the game's Mods screen does (the save's mods,
-- ZombieBuddy and Knox switched on, manipulateSavefile "WriteModsDotTxt"). A "no"
-- is kept (knox_saveguard.txt) and not asked again for that save.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "Knox/KnoxTheme"
require "ISUI/ISModalDialog"
require "OptionScreens/MainScreen"

KnoxSaveGuard = KnoxSaveGuard or {}
local G = KnoxSaveGuard
local T = KnoxTheme

local FILE = "knox_saveguard.txt"
local LOOK_AT = 12        -- the newest saves looked at
local MOD_ID, JAVA_ID = T.MOD_ID, "ZombieBuddy"

local function readSkipped()
    local out = {}
    local r = KnoxStorage.reader(FILE)
    if not r then return out end
    local line = r:readLine()
    while line do
        if line ~= "" then out[line] = true end
        line = r:readLine()
    end
    r:close()
    return out
end

local function writeSkipped(set)
    local w = KnoxStorage.writer(FILE)
    if not w then return end
    for rel in pairs(set) do w:write(rel .. "\r\n") end
    w:close()
end

local function has(mods, id)
    return mods:isModActive(id) or mods:isModActive("\\" .. id)
end

--- Is any of Knox's mods (the release or the beta) in a save's mods? A save
--- played with the other one has Knox, not lost it - adding this one too
--- would put both in it.
local function hasKnox(mods)
    for _, id in ipairs(T.MOD_IDS) do
        if has(mods, id) then return true end
    end
    return false
end

--- The latest saves played with Knox that have lost it: {rel, name}.
function G.lost()
    local out = {}
    local ok, dirs = pcall(getFullSaveDirectoryTable)
    if not ok or not dirs or not knoxMenuInfo then return out end
    local skipped = readSkipped()
    for i, rel in ipairs(dirs) do
        if i > LOOK_AT then break end
        local okInfo, info = pcall(getSaveInfo, rel)
        if okInfo and info and info.activeMods and info.gameMode ~= "Multiplayer" and not skipped[rel] and not hasKnox(info.activeMods) then
            local okSnap, snap = pcall(knoxMenuInfo, rel)
            if okSnap and snap then
                table.insert(out, {rel = rel, name = info.saveName or rel})
            end
        end
    end
    return out
end

local function writeMods(cur, mods, rel)
    cur:copyFrom(mods)
    if not has(cur, JAVA_ID) then cur:setModActive(JAVA_ID, true) end
    cur:setModActive(MOD_ID, true)
    manipulateSavefile(rel, "WriteModsDotTxt")
end

--- Read the list again after the question. B42's WriteModsDotTxt discards the
--- write result, so check the file before starting a world (author, 30 Dec 2026).
function G.restore(save)
    local rel = save.rel
    local ok, info = pcall(getSaveInfo, rel)
    if not ok or not info or not info.activeMods or info.gameMode == "Multiplayer" then return false end
    if hasKnox(info.activeMods) then return true end
    local cur, default = ActiveMods.getById("currentGame"), ActiveMods.getById("default")
    local wrote, err = pcall(writeMods, cur, info.activeMods, rel)
    cur:copyFrom(default)   -- also on an error, as the game's Mods screen leaves it
    if wrote then
        ok, info = pcall(getSaveInfo, rel)
        if ok and info and info.activeMods and has(info.activeMods, MOD_ID) and has(info.activeMods, JAVA_ID) then
            print("[Knox] save guard: Knox added back to the mods of " .. tostring(rel))
            return true
        end
    end
    print("[Knox] save guard: could not add Knox to " .. tostring(rel) .. ": " .. tostring(err or "mods.txt"))
    return false
end

local function menuPad()
    return JoypadState and JoypadState.getMainMenuJoypad and JoypadState.getMainMenuJoypad()
end

local function releasePad(modal, intoGame)
    -- ISModalDialog.destroy normally does this before the callback.
    -- A transition or a third-party close can bypass it. Never take focus
    -- back from a new window, or from a second controller (author, 30 Dec 2026).
    local pad = modal.joyfocus or menuPad()
    if not pad or pad.focus ~= modal then return end
    if intoGame then pad.focus = nil else pad.focus = modal.prevFocus end
    updateJoypadFocus(pad)
end

local function dialog(text, answer, onLoad)
    local fontH = getTextManager():getFontHeight(UIFont.Small)
    local w, h = math.max(620, fontH * 32), math.max(220, fontH * 11)
    local main, modal = MainScreen.instance
    modal = ISModalDialog:new((getCore():getScreenWidth() - w) / 2, (getCore():getScreenHeight() - h) / 2,
        w, h, text, answer ~= nil, nil, function(_, button)
            if G.dialog ~= modal then return end
            G.dialog = nil
            if main.checkSavefileModal == modal then main.checkSavefileModal = nil end
            releasePad(modal, false)
            if answer then answer(button.internal == "YES") end
        end)
    modal:initialise()
    if onLoad then
        if modal.yes then modal.yes:setTitle(getText("IGUI_Knox_SaveGuard_Add")) end
        if modal.no then modal.no:setTitle(getText("IGUI_Knox_SaveGuard_Without")) end
    end
    modal:addToUIManager()
    modal:setAlwaysOnTop(true)   -- (the main screen comes to the top on a click)
    G.dialog, main.checkSavefileModal = modal, modal
    local pad = menuPad()
    modal.prevFocus = pad and pad.focus or main
    if pad then
        pad.focus = modal
        updateJoypadFocus(pad)
    end
end

local function ask(list)
    local names = {}
    for _, s in ipairs(list) do table.insert(names, "\"" .. s.name .. "\"") end
    dialog(getText("IGUI_Knox_SaveGuard", table.concat(names, ", ")), function(yes)
        if yes then
            local failed = {}
            for _, s in ipairs(list) do
                if not G.restore(s) then table.insert(failed, s.name) end
            end
            if #failed > 0 then dialog(getText("IGUI_Knox_SaveGuard_Failed", table.concat(failed, ", "))) end
        else
            local skipped = readSkipped()
            for _, s in ipairs(list) do skipped[s.rel] = true end
            writeSkipped(skipped)
        end
    end)
end

-- A save that never had Knox (Knox switched on in the menu, the save made before,
-- or with the mod off): the game loads it with the save's own mods, without Knox -
-- "the mod doesn't work: the menu is Knox's, the inventory is the game's" (the most
-- common complaint, ~19 players by 2026-10-19). On loading such a save Knox asks
-- whether to add it; "Play without Knox" is kept for that save.

local function askOnLoad(info, go)
    local rel = info.saveDir
    local name = tostring(info.saveName or rel)
    dialog(getText("IGUI_Knox_SaveGuard_Load", name), function(yes)
        -- A second selection behind the dialog must not load a different save.
        local ok, now = pcall(getSaveInfo, getWorld():getWorld())
        if not ok or not now or now.saveDir ~= rel or now.gameMode == "Multiplayer" then return end
        if yes then
            if not G.restore({rel = rel}) then
                dialog(getText("IGUI_Knox_SaveGuard_Failed", name))
                return
            end
        else
            local skipped = readSkipped()
            skipped[rel] = true
            writeSkipped(skipped)
        end
        go()
    end, true)
end

--- The save being loaded has no Knox, and the player hasn't said to play it without: ask.
local function needsAsk()
    if not T.active then return nil end
    local ok, info = pcall(getSaveInfo, getWorld():getWorld())
    if not ok or not info or not info.activeMods or not info.saveDir then return nil end
    if info.gameMode == "Multiplayer" or hasKnox(info.activeMods) then return nil end
    if readSkipped()[info.saveDir] then return nil end
    return info
end

if MainScreen and MainScreen.continueLatestSaveAux and not MainScreen.knoxSaveGuardHooked then
    MainScreen.knoxSaveGuardHooked = true
    -- A gamepad connected after the question came up asks MainScreen for focus.
    local focus = MainScreen.getCurrentFocusForController
    if focus then
        function MainScreen:getCurrentFocusForController(...)
            if not self.inGame and G.dialog and self.checkSavefileModal == G.dialog then return G.dialog end
            return focus(self, ...)
        end
    end
    local aux = MainScreen.continueLatestSaveAux
    MainScreen.continueLatestSaveAux = function(fromResetLua, checkWorldVersion)
        -- (only the first call of a load: after a reset of the Lua or the world
        -- version question it comes again with the answer already given)
        if not fromResetLua and checkWorldVersion == nil then
            if G.dialog then return end
            local info = needsAsk()
            if info then
                askOnLoad(info, function() aux(fromResetLua, checkWorldVersion) end)
                return
            end
        end
        return aux(fromResetLua, checkWorldVersion)
    end
end

-- B42's main screen sends OnFETick. OnTick first runs inside the world.
local waitTicks = 0
local function check()
    waitTicks = waitTicks + 1
    if waitTicks < 20 then return end
    local main = MainScreen.instance
    if not T.active or (main and main.inGame) then Events.OnFETick.Remove(check) return end
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    if not main or main.checkSavefileModal or not main:getIsVisible() or not main.bottomPanel or not main.bottomPanel:getIsVisible()
        or (scene and (scene.mode ~= "idle" or scene.uiAway or scene.walking or scene.swipeIn))
        or (UIManager and UIManager.isModalVisible and UIManager.isModalVisible())
        or (KnoxMenuNewsReader and KnoxMenuNewsReader.instance) or (KnoxSettings and KnoxSettings.instance)
        or (KnoxFirstRun and KnoxFirstRun.waits and KnoxFirstRun.waits()) then return end
    Events.OnFETick.Remove(check)
    local ok, list = pcall(G.lost)
    if ok and #list > 0 then ask(list) end
end

Events.OnMainMenuEnter.Add(function()
    waitTicks = 0
    Events.OnFETick.Remove(check)
    if T.active then Events.OnFETick.Add(check) end
end)

Events.OnGameStart.Add(function()
    Events.OnFETick.Remove(check)
    local modal = G.dialog
    if not modal then return end
    G.dialog = nil
    local main = MainScreen.instance
    if main and main.checkSavefileModal == modal then main.checkSavefileModal = nil end
    releasePad(modal, true)
    modal:removeFromUIManager()
end)

return KnoxSaveGuard
