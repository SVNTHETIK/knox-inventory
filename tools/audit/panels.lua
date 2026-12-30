-- Exercise the real header code with dummy draw calls. The list records
-- below represent only replay/invalidations, not a graphics benchmark.
local T, I, P = KnoxTheme, KnoxInventoryPanel, KnoxLootPanel
local pass, fail = 0, 0
local function check(label, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL panels: " .. label) end
end

-- Kahlua's native methods handle every pair that the old per-character
-- loop visited. Build strings with char() to avoid a source-code encoding
-- dependency when a launcher uses loadstring.
for i = 1024, 1071 do
    local upper = string.char(i)
    local lower = string.char(i + (i < 1040 and 80 or 32))
    check("Cyrillic " .. i, T.upper(lower) == upper and T.lower(upper) == lower)
end
local chinese = string.char(20013, 25991, 32972, 21253)
check("Chinese and mixed case", T.upper(chinese .. "123a") == chinese .. "123A" and T.lower(chinese) == chinese)
check("empty and absent", T.upper("") == "" and not T.lower(nil))

local now, unit = 1200, "kg"
function getTimestampMs() return now end
function getText(key, a, b)
    if key == "IGUI_Knox_Kg" then return unit end
    return key .. (a and " " .. a or "") .. (b and "/" .. b or "")
end
T.active = true
T.refresh()
T.settings.anim = "0"
local nLists, nHits, recording = 0, 0, false
function knoxListBegin(ui, id) assert(not recording and ui and id) recording = true nLists = nLists + 1 end
function knoxListEnd() assert(recording) recording = false return true end
function knoxListDraw(ui, id) assert(not recording) nHits = nHits + 1 return 2 end
local c = {weight = 0, cap = 9, n = 6}
function c:getCapacityWeight() return self.weight end
function c:getEffectiveCapacity(player) return self.cap end
function c:getCapacity() return self.cap end
function c:getItems() return self end
function c:size() return self.n end
local p, actions = {}, {}
local search, known, layout, ghosts = false, 0, false, false
KnoxSearch = {busy = function() return search end, found = function() return known end}
KnoxGridView = {FRAME_OUTSET = 2}
KnoxActions = {activeContainer = function() return nil end}
KnoxOrder = {stamp = 1, layoutOf = function() return layout and {} or nil end,
    ghostsOn = function() return ghosts end, ghostK = function() return ghosts and 1 or 0 end,
    drawEye = function() end}
KnoxGrid = {sizeText = function(L) return L.cols .. " x " .. (L.baseRows or L.rows) end,
    cellsOf = function(L) return L.used end, usedCells = function() error("unexpected cell count") end}
local L = {container = c, overflow = {}, placed = {}, cols = 8, rows = 4, used = 3, minRows = 4, bottom = 2}
local view = ISPanel:new(0, 0, T.cell * 8 + 1, T.cell * 4 + 1)
view.container, view.layout, view.prerenderMs = c, L, now
local inv = I:new(0, 0, I.columnWidth(), 456, 0)
function inv:player() return p end
local st = {}
local function measure(draw)
    return I.capacityMeters(draw, st, L, p, 480, 0, 5, T.sectionH, L.used, view)
end
local x = measure(nil)
check("labels measured and drawn identically", x == measure(inv) and st.weightLabel == "0/9 KG" and st.cellLabel == "3/32")
c.weight, c.cap, unit, L.limit, L.used = 4.26, 12, "lb", 17, 8
check("capacity and units are live", measure(nil) == measure(inv) and st.weightLabel == "4.3/12 LB" and st.cellLabel == "8/17")
L.shape = {cells = 15}
measure(inv)
check("shape takes precedence", st.cellLabel == "8/15")
L.shape, L.limit, L.free = nil, nil, true
check("unlimited has no cell meter", measure(nil) > x)
L.free = false
local s = {view = view, title = "Bag", meterSt = {}, x = 0, y = 16, viewH = view:getHeight()}
inv.sections[1], inv.lastCheckMs, inv.sectionHeaderH = s, now, T.sectionH + 4
local function frame()
    inv:prerender()
    inv:clearStencilRect()
    assert(not recording and inv.stencils == 0)
end
frame()
frame()
check("button strip records just once", nLists == 1 and nHits == 1)
local first = inv:collapseRect(s)
local oldX, oldY = first[1], first[2]
s.y = s.y + 13
frame()
check("rect reused, moved and repainted", first == s.collapseR and first[1] == oldX
    and first[2] == oldY + 13 and nLists == 2)
function inv:isMouseOver() return true end
inv.mx, inv.my = first[1] + 1, first[2] + 1
frame()
frame()
check("hover on same button", nLists == 3 and nHits == 2)
inv.mx = s.sortR[1] + 1
frame()
check("changed button at same height", nLists == 4)
L.free = true
frame()
check("compact appears left of sort", nLists == 5 and s.compactR[1] + s.compactR[3] + 4 == s.sortR[1])
layout, KnoxOrder.stamp = true, 2
frame()
check("layout eye without ghosts", nLists == 6 and s.eyeR[1] + s.eyeR[3] + 4 == s.compactR[1])
ghosts = true
frame()
check("same eye toggles", nLists == 7)
T.listEpoch = T.listEpoch + 1
frame()
check("theme invalidation", nLists == 8)
T.listsOff = true
frame()
check("lists disabled", nLists == 8 and nHits == 2)
T.listsOff = false
frame()
check("lists restored", nLists == 9)
s.pockets, inv.pocketsCountText = true, "22"
L.placed = {{w = 2, h = 2}, {w = 1, h = 1}, {ghost = true}, {reserved = true}, {overflow = true}}
frame()
check("real pockets only", s.pocketText == "5/22")
inv.pocketsCountText = "25"
frame()
check("pocket total live", s.pocketText == "5/25")
local held
for list in pairs(T.liveLists) do if list.ui == inv then held = list break end end
T.releaseLists()
local any
for _ in pairs(T.liveLists) do any = true break end
check("no list retains the panel after closing", held and held.ui == nil and not held.ok and not any)

local loot = ISPanel:new(0, 0, 600, 456)
setmetatable(loot, P)
P.__index = P
loot.m, loot.view, loot.selected = {gridX = 36, headerH = 28}, view, c
function loot:objectActions() return actions end
local function header()
    loot.header = loot:headerLayout()
    return loot.header
end
layout, ghosts, L.free = false, false, false
local h = header()
local buttons = h.buttons
check("normal controls", #buttons == 2 and buttons[1].id == "sort" and buttons[2].id == "take")
check("empty actions do not rebuild", h == header() and h.buttons == buttons)
search, known = true, 2
check("search count", header().info == "IGUI_Knox_Searching 2/6" and h.buttons == buttons)
c.n, known, L.overflow = 9, 3, {{}}
header()
check("overflow and live count", h.bad and h.info == "IGUI_Knox_Overflow 1  IGUI_Knox_Searching 3/9" and h.buttons == buttons)
search, L.overflow, L.free = false, {}, true
buttons = header().buttons
check("compact left of sort", #buttons == 3 and not h.bad and h.info == "8 x 4" and buttons[2].id == "compact"
    and buttons[2].rect[1] + buttons[2].rect[3] + 4 == buttons[1].rect[1])
layout, ghosts = true, true
buttons = header().buttons
check("eye in loot", #buttons == 4 and buttons[3].id == "ghosts" and buttons[3].title == "IGUI_Knox_Order_HideGhosts")
ghosts = false
check("eye toggled", header().buttons[3].title == "IGUI_Knox_Order_ShowGhosts")
actions = {{title = "power on", type = "switch"}}
buttons = header().buttons
check("object control", #buttons == 5 and buttons[5].action == actions[1] and buttons[5].title == "power on")
actions = {{title = "power off", type = "switch"}}
check("same count new action", header().buttons ~= buttons and h.buttons[5].action == actions[1] and h.buttons[5].title == "power off")
actions, L.free, layout = {}, false, false
buttons = header().buttons
check("controls cleared", #buttons == 2 and h.actions == nil and h.textRight == buttons[2].rect[1] - T.pad)
local right = h.right
view:setWidth(500)
check("resize repositions", header().right > right and buttons ~= h.buttons)
buttons = h.buttons
T.listEpoch = T.listEpoch + 1
check("language or scale change", buttons ~= header().buttons)
L.cols, L.baseRows = 10, 8
check("changed size without new layout", header().info == "10 x 8")
loot.selected, loot.view = nil, nil
check("missing container", #header().buttons == 0 and not h.bad and h.info == "")
loot.selected, loot.view = c, view
check("show again", #header().buttons == 2 and h.info == "10 x 8")

print("panels: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("Panel regressions") end
