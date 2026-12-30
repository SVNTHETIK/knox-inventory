-- Small stand-ins for the vanilla windows and action queue. Each feature
-- mix starts with a fresh Lua environment and an in-memory settings file.
local function noop() end
local function yes() return true end
local function stock() return "stock" end
local function knox() return "knox" end
Events = setmetatable({}, {__index = function(t, name)
    local list = {}
    local event = {list = list}
    function event.Add(f) table.insert(list, f) end
    function event.Remove(f)
        for i = #list, 1, -1 do if list[i] == f then table.remove(list, i) end end
    end
    function event.run(a)
        local copy = {}
        for i,f in ipairs(list) do copy[i] = f end
        for _,f in ipairs(copy) do f(a) end
    end
    rawset(t, name, event)
    return event
end})
local path = root .. "/42/media/lua/client/Knox/KnoxTheme.lua"
local needed = tonumber(string.match(readfile(path), "T.JAVA_NEEDED = (%d+)"))
knoxJavaVersion = function() return tostring(variant == "old" and needed-1 or needed) end
if variant == "absent" then knoxJavaVersion = nil end
function getFileReader(path)
    if path ~= "knox_settings.txt" then return nil end
    local lines = {"module.ingame=0"}
    if variant == "partial" then lines[2], lines[3] = "module.devices=1", "module.fluids=1"
    elseif variant ~= "off" then lines = {} end
    return {readLine = function() return table.remove(lines,1) end, close = noop}
end
function knoxApplyCursor() return true end
function knoxGameMode() return "Survival" end
function getGameSpeed() return 1 end
function getCell() end
function getScriptManager() return {getModelScript = yes} end
function instanceof(o, kind) return o.kind == kind end
KeybindId = {TOGGLE_INVENTORY = "inv"}
getCore().isKey = function(_,id,key) return id == "inv" and key == 41 end
ISInventoryPage = ISPanel:derive("ISInventoryPage")
local inv = ISInventoryPage:new(0,0,20,20)
local loot = ISInventoryPage:new(0,0,20,20)
inv.onCharacter, loot.onCharacter = true,false
function getPlayerInventory() return inv end
function getPlayerLoot() return loot end
stockKeys, modKeys, messages, listClears = 0, 0, 0, 0
function knoxListClear() listClears = listClears + 1 end
function ISInventoryPage.onKeyPressed(key) if key == 41 then stockKeys = stockKeys + 1 end end
Events.OnKeyPressed.Add(ISInventoryPage.onKeyPressed)
ISModalDialog = ISPanel:derive("ISModalDialog")
ISModalDialog.CalcSize = function(w,h) return w,h end
function ISModalDialog:addToUIManager() messages = messages + 1 end
KnoxGrid.onFrame = noop
Events.OnPreUIDraw.Add(KnoxGrid.onFrame)
KnoxLootPanel = {}
KnoxScreen = {}
function KnoxScreen.toggle()
    modKeys = modKeys + 1
    KnoxScreen.instance = {player = function() return PLAYER end,
        close = function() KnoxScreen.instance = nil end,
        markAllDirty = function(self) self.dirty = true end}
end
function KnoxScreen.openWith(n,c) KnoxScreen.toggle() KnoxScreen.instance.target = c end
KnoxTVWindow = {open = function() return "tv" end, hookHalo = noop}
KnoxRadioWindow = {open = function() return "radio" end, handles = function(d) return d.kind == "Radio" end}
ISRadioWindow = {activate = stock, isActive = stock, closeIfActive = stock}
ISFluidTransferUI, ISFluidInfoUI = {OpenPanel = stock}, {OpenPanel = stock}
ISFluidUtil = {validateContainer = function(o) return o.valid end}
KnoxFluidWindow, KnoxFluidInfo = {open = knox}, {open = knox}
ISMoveableContextMenu = {createMenu = stock, openMovableCursor = function(item) table.insert(opened, item) end}
ISInventoryTransferUtil = {newInventoryTransferAction = function(p,it) return {item = it} end}
ISUnequipAction = {new = function(self,p,it) return {item = it} end}
local pocket = {}
opened = {}
function PLAYER:getInventory() return pocket end
function PLAYER:getPrimaryHandItem() return self.hand end
function PLAYER:getSecondaryHandItem() end
function PLAYER:isDead() return self.dead end
function PLAYER:isLocalPlayer() return true end
local q = {}
ISTimedActionQueue = {queues = {[PLAYER] = {queue = q}}}
function ISTimedActionQueue.add(a) table.insert(q,a) end
function ISTimedActionQueue.isPlayerDoingAction() return #q > 0 end
