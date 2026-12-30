-- The DEV editor only sees saved order in memory. Never touch the author's file.
local ok = ...
ISPanel = ISUIElement
local T = KnoxTheme
T.buttonW = function() return 55 end
T.sectionH, T.pad, T.cell = 26, 8, 48
local K = {order={lists={use={"NotHere"}}}, GROUP_TITLE={}, SECTIONS={"top","use","other","danger"}}
local writes = 0
K.saveOrder = function() writes = writes + 1 return true end
KnoxContextMenu = K
KnoxWindowDrag = {stop=function() end}
local fill
Events.OnFillInventoryObjectContextMenu = {Add = function(fn) fill = fn end}
local path = MOD .. "/42/media/lua/client/Knox/KnoxMenuOrder.lua"
assert(loadstring(readfile(path), "KnoxMenuOrder"))()
local count = 0
local menu = {addOption=function() count=count+1 return {} end}
KnoxTestBench = nil
fill(0, menu)
ok("no author tool outside DEV", count == 0)
KnoxTestBench = {devOn=function() return true end}
fill(0, menu)
ok("editor present in DEV", count == 1)
local function sections()
    return {{key="top",rows={{id="A"}}}, {key="use",rows={{id="B"},{id="C"}}},
        {key="other",rows={}}, {key="danger",rows={{id="D"}}}}
end
local item = {}
local edit = KnoxMenuOrder:new({head={name="Item",item=item},game=sections(),now=sections()},0)
edit:createChildren()
ok("editor releases the inventory item", not luaHolds(edit,item))
local row = edit.L[5]
local edge = edit:yOf(row)+row.h
for i=0,3 do
    local sec, index, line = edit:dropAt(edge+i)
    ok("gap after second section " .. i, sec==2 and index==3 and line==edge)
end
local sec,index = edit:dropAt(edge+4)
ok("next heading starts the next section", sec==3 and index==1)
edit:setHeight(edit:getHeight()-24)
edit:scrollBy(1000)
ok("editor scrolled", edit.scroll==16)
edit:moveRow(2,2,3,1)
ok("save keeps other menus", K.order.lists.use[2]=="NotHere" and K.order.lists.other[1]=="C")
ok("no stale scroll when empty row is filled", edit.scroll==0)
edit:resetRow(3,1)
ok("single reset", edit.secs[2].rows[2].id=="C" and #edit.secs[3].rows==0)
for i=1,2 do
    edit:moveGroup(2,4)
    edit:moveRow(3,1,2,1)
    edit:resetAll()
    ok("reset all " .. i, edit.secs[2].key=="use" and edit.secs[2].rows[1].id=="B"
        and edit.secs[2].rows[2].id=="C" and #edit.secs[3].rows==0 and K.order.groups==nil)
end
ok("one write per edit", writes==8)
