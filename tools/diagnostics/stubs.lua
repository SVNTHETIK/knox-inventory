-- Author's audit, 30 Dec. The developer tools run against in-memory
-- scripts, files and a disposable inventory. Keep the real grid and radio code.
local noop = function() end
local tick = {}
Events = setmetatable({OnTick = tick}, {__index = function() return {Add = noop, Remove = noop} end})
function tick.Add(fn) assert(not tick.fn, "duplicate tick") tick.fn = fn end
function tick.Remove(fn) if tick.fn == fn then tick.fn = nil end end
local core = getCore()
function core:getVersion() return "B42" end
function getGameTime() return {getWorldAgeHours = function() return 20 end} end
function ZombRand() return 0 end
function getText(key)
    if key == "IGUI_Knox_Pockets" then return "Pockets" end
    if key == "IGUI_Knox_Hints" then return "a|b;d|e;f|g;h|i;j|k" end
    return "~" .. key
end
function getTextOrNull(key) return getText(key) end
function isClient() return mp == true end
function isServer() return false end
local T = KnoxTheme
T.settings, T.MODULES, T.MODULE_GROUPS, T.JAVA_NEEDED = {}, {}, {}, 1
T.offInGame = noop
function T.switch(k) return T.settings[k] == "1" end
function T.look() return 100 end
function T.on(k) return not disabled and (k == "dashboard" or k == "menus") end
function T.fit(s, f, width) return T.measure(f, s) <= width and s or "..." end
function T.buttonW(s) return #s * 8 end
function T.gameFont() return "Medium" end
T.fontTab, T.fontCaps = T.fontText, T.fontHeader
function knoxJavaVersion() return 1 end
function knoxTextWidth(style, size, s) return T.measure(nil, s) end
function knoxFontHeight() return 16 end
function knoxAvatarHands() return "test" end
knoxAvatarMirror = noop
function knoxTooltipBegin() tooltip = true return true end
function knoxTooltipEnd() tooltip = false end
ObjectTooltip = {new = function()
    return {setCharacter = noop, setWidth = noop, setMeasureOnly = noop,
        getLineSpacing = function() return 15 end, getWidth = function() return 62 end,
        getHeight = function() return 60 end}
end}
function knoxMusicStop() stops = stops + 1 end
ISPanel = {derive = function() return {} end}
KnoxWindowDrag = {install = noop}
ISVehicleDashboard = {knoxHooked = true}
ISContextMenu.initialise = noop
function ISContextMenu:setFontFromOption() self:setFont() end
ISInventoryPaneContextMenu.OnPrimaryWeapon = function() end
ISInventoryPaneContextMenu.onLiteratureItems = function() end
local files = {}
KnoxStorage = {folder = function() return "memory" end, available = function() return false end}
function KnoxStorage.writer(name, append)
    if ioError == "open" then return nil end
    writes = writes + 1
    if not append then files[name] = "" end
    return {
        write = function(_, s)
            if ioError == "write" then error("disk") end
            files[name] = (files[name] or "") .. s
        end,
        close = function()
            closes = closes + 1
            if ioError == "throw" then error("closed") end
            if ioError == "save" then return false end
        end,
    }
end
function report(name) return files[name] or "" end
local scripts = {}
function scripts:size() return #self end
function scripts:get(i) return self[i + 1] end
local manager = {}
function manager:getAllItems() return scripts end
function manager:getModelScript(name)
    return {getFullType = function() return name end}
end
function manager:FindItem(ft) return ft == "Base.Hammer" or ft == "Base.Axe" end
function getScriptManager() return manager end
function loadScripts(n)
    for i = #scripts, 1, -1 do scripts[i] = nil end
    for i = 1, n do
        scripts[i] = {getFullName = function() return "Base.Test" .. i end,
            getObsolete = function() return i == 2 end,
            isHidden = function() return false end}
    end
end
local Item = {classes = {InventoryItem = true}, getFluidContainer = noop, getStaticModel = noop,
    getAttachmentType = noop, getDisplayCategory = function() return "cat|x\n!" end}
Item.__index = Item
function Item:getFullType() return self.ft end
function Item:getName() return "Test" end
function Item:getDisplayName() return "Test" end
function Item:IsDrainable() return false end
function Item:getWeight() return 1 end
function Item:getActualWeight() return 1 end
function Item:getWorldStaticModel() return self.ft end
function Item:DoTooltip() if throwTip then error("broken tooltip") end end
function instanceItem(ft)
    if throwItem then error("broken script") end
    if ft == "Base.Test3" then return nil end
    return setmetatable({ft = ft}, Item)
end
function knoxMeasureModel(name)
    if throwModel then error("broken model") end
    requests = requests + 1
    if name == "Base.Test1" then return "loading" end
    return "1,2,3,4"
end
local empty = {size = function() return 0 end}
local inv = {getItems = function() return empty end, getType = function() return "inventory" end,
    getContainingItem = noop, getParent = noop}
player = {getPlayerNum = function() return 0 end, isDead = function() return dead end,
    getPrimaryHandItem = noop, getSecondaryHandItem = noop,
    getWornItems = function() return empty end, getInventory = function() return inv end}
function getSpecificPlayer() return player end
Knox = {forPlayer = function() return inventoryOn end}
KnoxControls = {get = function() return "I" end}
KnoxInspectScene = {modelFor = function() return "KnoxInspect.Test" end}
KnoxEquip = {SLOTS = {}, collect = function() return {} end}
KnoxScreen = {TABS = {}}
