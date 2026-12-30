-- What KnoxSaveGuard.lua touches while it loads (tools/saveguard/test.ps1).
require = function() end
KnoxTheme = {active = true, MOD_ID = "KnoxInventory", MOD_IDS = {"KnoxInventory", "KnoxInventoryBeta"}}
local function event()
    local t = {}
    t.Add = function(fn) table.insert(t, fn) end
    t.Remove = function(fn)
        for i = #t, 1, -1 do if t[i] == fn then table.remove(t, i) end end
    end
    t.fire = function() for i = #t, 1, -1 do t[i]() end end
    return t
end
Events = {OnMainMenuEnter = event(), OnGameStart = event(), OnFETick = event(), OnTick = event()}
local function yes() return true end
local function noop() end
MainScreen = {instance = {getIsVisible = yes, bottomPanel = {getIsVisible = yes}},
    getCurrentFocusForController = function(self) return self end,
    continueLatestSaveAux = function() LOADED = LOADED + 1 end}
LOADED = 0
function getWorld() return {getWorld = function() return WORLD end} end
function getCore() return {getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end} end
function getText(k) return k end
function getTextManager() return {getFontHeight = function() return 16 end} end
UIFont = {Small = 1}
ISModalDialog = {}
function ISModalDialog:new(x, y, w, h, text, yesno, target, callback, player)
    return {text = text, yesno = yesno, initialise = noop, setAlwaysOnTop = noop,
        player = player,
        addToUIManager = function(self) DIALOG = self end, removeFromUIManager = function() DIALOG = nil end,
        reply = function(which)
            DIALOG = nil
            if callback then callback(target, {internal = which}) end
        end}
end
