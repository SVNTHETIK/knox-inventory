-- Exercise the author's DEV buttons without a game, file writes or world objects.
-- Use the shipped size tables and actual grids for both generated bags.
local B, G, T = KnoxTestBench, KnoxGrid, KnoxTheme
local pass, fail, n = 0, 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else print("FAIL " .. name) fail = fail + 1 end
end
local selected = {}
local groups = {}
for i, p in ipairs(B.POINTS) do
    check("unique id " .. p.id, not selected[p.id])
    selected[p.id] = p
    if p.group then groups[p.group] = true end
    check("check callable " .. p.id, not p.check or type(p.check) == "function")
    for _, action in ipairs(p.actions or {}) do
        check("action callable " .. action[1], type(action[2]) == "function")
    end
end
local rows = setmetatable({},{__index = B})
rows:buildRows()
for i, p in ipairs(B.POINTS) do
    check("row mapping " .. p.id, rows.rows[rows.rowOf[i]].point == i)
end

function getScriptManager() return {FindItem = function(_, ft) return KnoxFootprintData[ft] end} end
function instanceof(it, t) return it and (it.kind == t or t == "InventoryItem" and it.ft ~= nil) end
function triggerEvent() end
local function box(owner)
    local c = {list = {}, owner = owner}
    function c:getItems() return self.list end
    function c.list:size() return #self end
    function c.list:get(i) return self[i + 1] end
    function c:getContainingItem() return self.owner end
    function c:getParent() end
    function c:getType() return "bag" end
    function c:getCapacity() return self.owner and self.owner.ft == "Base.Bag_FannyPackFront" and 1 or 18 end
    function c:getEffectiveCapacity() return self:getCapacity() end
    function c:isItemAllowed() return true end
    function c:hasRoomFor(p,it)
        local weight = it:getUnequippedWeight()
        for _, k in ipairs(self.list) do weight = weight + k:getUnequippedWeight() end
        return weight <= self:getCapacity()
    end
    function c:Remove(it)
        for i,k in ipairs(self.list) do
            if k == it then table.remove(self.list,i) it.from = nil return end
        end
    end
    function c:AddItem(ft)
        local it = ft
        if type(ft) == "string" then
            n = n + 1
            it = {id = n, ft = ft, md = {}}
            function it:getID() return self.id end
            function it:getModData() return self.md end
            function it:hasModData() return true end
            function it:getContainer() return self.from end
            function it:getInventory() return self.inv end
            function it:getFullType() return self.ft end
            function it:getMaxAmmo() return 0 end
            function it:getConditionMax() return 0 end
            function it:getTex() end
            function it:getFluidContainer() return self.fluid end
            if ft == "Base.WaterBottle" or ft == "Base.Pot" then
                it.fluid = {amount = 0.1}
                function it.fluid:getAmount() return self.amount end
                function it.fluid:getCapacity() return 1 end
                function it.fluid:Empty() self.amount = 0 end
                function it.fluid:addFluid(kind, amount) self.amount = self.amount + amount end
            elseif ft == "Base.AlarmClock2" then
                function it:setAlarmSet(v) self.enabled = v end
                function it:isAlarmSet() return self.enabled end
                function it:getHour() return self.hh or 0 end
                function it:getMinute() return self.mm or 0 end
            end
            function it:getAttachedSlot() return -1 end
            function it:getUnequippedWeight()
                if self.ft == "Base.Amethyst" then return 0.001 end
                if self.ft == "Base.Paperclip" then return 0.01 end
                return 0.1
            end
            function it:isEquipped() return false end
            function it:isHidden() return false end
            if string.find(ft,"Base.Bag_") then it.inv, it.kind = box(it), "InventoryContainer" end
        end
        it.from = self
        table.insert(self.list, it)
        return it
    end
    return c
end
local p, inv = PLAYER, box()
function p:getInventory() return inv end
function p:isEquipped() return false end
function p:getPrimaryHandItem() end
function p:getSecondaryHandItem() end
function p:getWornItems() return {size = function() return 0 end} end
local function act(id, index)
    return selected["audit_" .. id].actions[index or 1][2](p,0)
end
local function result(id)
    return selected["audit_" .. id].check(p)
end
local function find(role)
    for _, it in ipairs(inv.list) do if it.md.knoxAudit == role then return it end end
end
T.settings["grid.free"] = "0"
local original = inv:AddItem("Base.Book")
act("bag")
act("bag")
check("kit once", #inv.list == 3 and find("source") and find("pouch"))
check("last space prepared", not result("bag"))
local a, b = find("source").inv, find("pouch").inv
local startGame = Events.OnGameStart.list[#Events.OnGameStart.list]
startGame()
check("starting with the kit is not a saved transfer", not result("reload"))
local first = a.list[1]
check("two singles and a stack of five", #G.build(a,p,true).placed == 3 and #a.list == 7)
local initial = G.build(b,p,true)
local available = KnoxDrag.joinTarget(initial, {item = first, items = {first}})
check("one available stack and no empty cell", b:hasRoomFor(p, first) and available and #available.items == 99
    and not initial:findFree({w = 1, h = 1}))
G.writePending({items = {first}}, initial.key, available.x, available.y, available.r)
a:Remove(first)
b:AddItem(first)
first.md.knoxS = b.list[1].md.knoxS
G.build(b,p,true)
check("a dry layout keeps the wanted cell", first.md.knoxP and first.md.knoxP.k == initial.key)
G.build(b,p)
check("commit arrival behind the original stack", not first.md.knoxP and first.md.knox.k == initial.key
    and first.md.knox.x == available.x and first.md.knox.y == available.y)
check("join must be recorded before loading", not result("reload"))
local spare = a.list[1]
a:Remove(spare)
check("lost second gem rejected", not result("bag"))
a:AddItem(spare)
check("one arrived, same session", result("bag") and not result("reload"))
startGame()
check("one arrived, after loading", result("reload"))
check("rechecking the same kit keeps its recorded transfer", result("bag") and result("reload"))
local sourceId = find("source").id
find("source").id = sourceId + 9999
check("other source bag does not count", not result("reload"))
find("source").id = sourceId
local other = spare.md.knox
local xBefore = other.x
other.x = xBefore + 1
check("moved source cell after loading", not result("reload"))
other.x = xBefore
local oldWanted = first.md.knox
first.md.knox = nil
check("missing saved position after loading", not result("reload"))
first.md.knox = oldWanted
check("read-only check of the restored kit", result("reload"))
local foreign = b:AddItem("Base.Book")
local savedQueue = ISTimedActionQueue
ISTimedActionQueue = {queues = {[p] = {queue = {{Type = "ISPlaceItemAction"}}}}}
check("ordinary queue blocks cleanup", B.cleanup(p) == false)
local originalPerf, marks = KnoxPerf, 0
KnoxPerf = {on = true, mark = function() marks = marks + 1 end}
B.autoPerf(p, true)
KnoxPerf = originalPerf
check("performance run stays off when cleanup is refused", marks == 0)
check("queued game action keeps its items", #inv.list == 3 and #b.list > 100)
ISTimedActionQueue = {isPlayerDoingAction = function(character) return character == p end}
B.cleanup(p)
check("started game action keeps its items", #inv.list == 3 and #b.list > 100)
ISTimedActionQueue = savedQueue
check("mixed contents report partial cleanup", B.cleanup(p) == false)
check("personal items survive", #inv.list == 2 and inv.list[1] == original and #b.list == 1 and b.list[1] == foreign)
b:Remove(foreign)
check("remaining test bag removed", B.cleanup(p) == true)
check("only test items removed", #inv.list == 1 and inv.list[1] == original)
act("home")
check("regular test bag", B.bag(p) and B.bag(p).inv:getItems():size() > 0)
local savedCategory = T.categoryOf
T.categoryOf = function() return "misc" end
local function bagView(c)
    return {layout = G.build(c,p), container = c, markDirty = function() end}
end
local small = B.bag(p).inv
check("layout not saved", not result("template"))
local v = bagView(small)
local torch, bandages
for _, tile in ipairs(v.layout.placed) do
    if tile.item:getFullType() == "Base.HandTorch" then torch = tile end
    if tile.item:getFullType() == "Base.Bandage" then bandages = tile end
end
check("test supplies have a stack", torch and bandages and #bandages.items == 3)
check("cannot verify unrecorded places", not result("home"))
act("home", 2)
check("untouched torch cannot pass", not result("home"))
local light = torch.item
local hp = light.md.knox
small:Remove(light)
inv:AddItem(light)
function p:getPrimaryHandItem() return light end
light.md.knoxH = hp
act("home", 2)
check("still in hand", not result("home"))
function p:getPrimaryHandItem() end
inv:Remove(light)
small:AddItem(light)
check("no lingering reservation on return", not result("home"))
light.md.knoxH = nil
check("torch in place", result("home"))
local oldId = light.id
light.id = oldId + 9999
check("a replacement is not the original", not result("home"))
light.id = oldId
startGame()
check("previous measurements dropped", not result("home"))
KnoxActions.toggleLock(bandages)
KnoxOrder.sort(bagView(small), "dense")
local locked = G.build(small,p,true):cellAt(bandages.x,bandages.y)
check("locked stack stays put on sort", locked and #locked.items == 3 and KnoxActions.isLocked(locked))
KnoxActions.toggleLock(locked)
check("untouched layout cannot pass", not result("template"))
act("template")
check("moving the flashlight breaks the layout", KnoxOrder.layoutOf(small) and not result("template"))
act("template")
check("second click preserves the original layout", not result("template"))
KnoxOrder.sort(bagView(small), "dense")
check("sorting restores the saved flashlight", result("template"))
local firstSaved = small.list[1].md.knox
small.list[1].md.knox = {k = firstSaved.k, x = 0, y = 81, r = 0}
small:Remove(small.list[1])
check("missing from layout", not result("template"))
B.cleanup(p)
act("template")
local prepared = find("regular").inv
check("fresh bag ready to sort", KnoxOrder.layoutOf(prepared) and not result("template"))
KnoxOrder.sort(bagView(prepared), "dense")
check("fresh bag restored", result("template"))
B.cleanup(p)
FluidType = {Water = "water"}
local own = inv:AddItem("Base.WaterBottle")
ISFluidContainer = {new = function(_, fc) return fc end}
local from, to
KnoxFluidWindow = {open = function(player, fc, source)
    from = player == p and source and fc
    return {right = {}, setSide = function(w, side, item) to = side == w.right and item end}
end}
act("water")
local bottle, pot = find("bottle"), find("pan")
check("correct sides", from == bottle.fluid and to == pot)
check("only two new vessels filled", #inv.list == 4 and own.fluid.amount == 0.1 and bottle.fluid.amount == 0.8
    and pot.fluid.amount == 0 and not result("water"))
bottle.fluid.amount, pot.fluid.amount = 0.6, 0.2
check("quarter is not half", not result("water"))
bottle.fluid.amount, pot.fluid.amount = 0.4, 0.4
check("water conserved", result("water"))
act("water")
check("reopening preserves water", result("water"))
B.cleanup(p)
check("own bottle still here", #inv.list == 2 and own.fluid.amount == 0.1)
inv:Remove(own)
act("stress")
check("no large bag in limited mode", not find("large"))
T.settings["grid.free"] = "1"
act("bag")
check("no full pouch in free mode", not find("pouch"))
act("stress")
act("stress")
check("600 items once", #inv.list == 2 and #find("large").inv.list == 600 and not result("stress"))
act("stress", 2)
check("compact and validate all 600", result("stress"))
local large = find("large").inv
check("not yet sorted", not result("merge"))
KnoxOrder.sort(bagView(large), "dense")
check("600 singles sorted, six stacks", result("merge") and #G.build(large,p,true).placed == 6)
T.categoryOf = savedCategory
large.list[1].md.knoxAudit, large.list[1].md.knoxBench = nil, nil
large.list[1].md.knox.y = 501
act("stress", 2)
check("refuse mixed contents", not result("stress") and large.list[1].md.knox.y == 501)
B.cleanup(p)
check("keep mixed bag", #large.list == 1 and #inv.list == 2)
check("no result before timing", not B.checkHitch())
local oldScreen, oldKnox, oldOn = KnoxScreen, Knox, T.on
local ticks, opens, closes = Events.OnTick, 0, 0
local oldAdd, oldRemove, current = ticks.Add, ticks.Remove
ticks.Add = function(fn) current = fn end
ticks.Remove = function(fn) if current == fn then current = nil end end
KnoxScreen, Knox = {}, {}
function T.on(name) return name == "inventory" end
function Knox.open()
    opens = opens + 1
    KnoxScreen.instance = {close = function() closes = closes + 1 KnoxScreen.instance = nil end}
end
B.openClose(10)
for i = 1, 20 do clock = clock + 500 current() end
check("cycle stops with ten closes", opens == 10 and closes == 10 and not current)
B.hitch()
for i = 1, 201 do clock = clock + 100 current() end
check("timed check stops", not current and B.checkHitch())
B.hitch()
check("no old interval while measuring", not B.checkHitch())
current()
clock = clock + 21000
current()
check("delay reported", not current and not B.checkHitch())
B.hitch()
startGame()
check("interval ends at the next save", not current and not B.checkHitch())
B.openClose(10)
startGame()
check("open loop cancelled when the world changes", not current)
ticks.Add, ticks.Remove = oldAdd, oldRemove
KnoxScreen, Knox, T.on = oldScreen, oldKnox, oldOn
local lines = {}
function getFileWriter(file)
    check("only report written in memory", file == "knox_testbench.txt")
    return {write = function(self,l) table.insert(lines,l) end, close = function() end}
end
B.state.audit_bag = {verdict = "ok", note = "keep|one\nline"}
B.save()
check("one line per point", #lines == #B.POINTS + 2 and string.find(table.concat(lines), "keep one line"))
lines = {}
B.state.audit_kit = {note = "old note"}
B.save()
check("retired notes survive", string.find(table.concat(lines), "old note"))
-- Render the real panel on UI stubs. The game fonts and mouse remain
-- for the author; verify the short messages, button rows and scrolling.
function getFileReader() return nil end
function getFileWriter() return {write = function() end, close = function() end} end
ISTextEntryBox = ISPanel:derive("ISTextEntryBox")
function ISTextEntryBox:new(text, x, y, w, h)
    local o = ISPanel.new(self,x,y,w,h)
    o.text = text
    return o
end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(t) self.text = t end
function ISTextEntryBox:unfocus() self.focusReleased = true end
local missing = {}
T.active = true
for _, lang in ipairs({"EN", "RU"}) do
    local data = readfile(root .. "/42/media/lua/shared/Translate/" .. lang .. "/IG_UI.json")
    local words = {}
    for key,value in string.gmatch(data, '"(IGUI_KnoxTB_[%w_]+)"%s*:%s*"(.-)"') do
        words[key] = value
    end
    getText = function(k, ...)
        local s = words[k]
        if not s and string.find(k, "^IGUI_KnoxTB_") then missing[k] = true end
        return s or k
    end
    for _, size in ipairs({{1280,720}, {1920,1080}, {3440,1440}}) do
        SCREEN.w, SCREEN.h = size[1], size[2]
        T.refresh()
        local panel = B:new(0)
        panel.javaObject = panel
        panel:instantiate()
        for i,pt in ipairs(B.POINTS) do
            panel.sel = i
            panel:showNote()
            panel:prerender()
            local title = T.upper(getText("IGUI_KnoxTB_" .. pt.id .. "_Title"))
            check(lang .. " title " .. pt.id, T.measure(T.fontCaps, title) <= panel.paneW)
            local ok = panel:rowShown(panel.rowOf[i]) and panel:getHeight() <= SCREEN.h
            local top = panel.verdicts[1][2]
            for _, r in ipairs(panel.btns) do
                if r[2] + r[4] + T.pad + 2 * (T.fontH(T.fontText) + 2) > top or r[1] + r[3] > panel:getWidth() then ok = false end
            end
            check(lang .. " " .. SCREEN.h .. " buttons " .. pt.id, ok)
        end
    end
end
for k in pairs(missing) do check("missing " .. k, false) end

-- Insert is also the way back to settings while the inventory is off.
local press = Events.OnKeyPressed.list[#Events.OnKeyPressed.list]
local opened = 0
KnoxScreen = {}
Knox = {forPlayer = function() return false end, open = function()
    opened = opened + 1
    KnoxScreen.instance = {playerNum = 0}
end}
local enabled = false
function isDebugEnabled() return enabled end
function getFileReader(path)
    if path == "knox_dev.txt" then return {close = function() end} end
end
press(Keyboard.KEY_INSERT)
check("insert without inventory", B.instance and B.instance.inUIManager and opened == 0)
local panel = B.instance
panel.javaObject = {}
local benchUI, settingsUI, dialogUI = panel.javaObject, {}, {}
local uiOrder, reads, writes = {benchUI, settingsUI, dialogUI}, 0, 0
local uiList = {
    size = function() return #uiOrder end,
    get = function(_, i) return uiOrder[i + 1] end,
    set = function(_, i, value) uiOrder[i + 1] = value writes = writes + 1 end,
}
UIManager.getUI = function() reads = reads + 1 return uiList end
local function drawFrame()
    for _, fn in ipairs(Events.OnPreUIDraw.list) do fn() end
end
drawFrame()
check("bench over later windows", uiOrder[1] == settingsUI and uiOrder[2] == dialogUI and uiOrder[3] == benchUI)
local firstWrites = writes
drawFrame()
check("already on top, no reordering", writes == firstWrites)
uiOrder[4] = {}
drawFrame()
check("bench over a window opened on the next frame", uiOrder[4] == benchUI)
uiOrder = {settingsUI, dialogUI}
drawFrame()
check("bench not yet in UI, preserve list", #uiOrder == 2 and uiOrder[1] == settingsUI)

press(Keyboard.KEY_INSERT)
check("insert closes", not B.instance)
check("closing releases the bench text entry", panel.note.focusReleased)
local openReads = reads
drawFrame()
check("closed bench does not touch the UI list", reads == openReads)
Knox.forPlayer = function() return true end
press(Keyboard.KEY_INSERT)
check("inventory opened once", B.instance and opened == 1)
press(Keyboard.KEY_INSERT)
press(Keyboard.KEY_INSERT)
check("insert reuses open screen", B.instance and opened == 1)
press(Keyboard.KEY_INSERT)
print("bench: " .. #B.POINTS .. " points, " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("bench regressions") end
