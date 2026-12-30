-- Author's audit, 2026-12-30. Two counters of different models on the
-- same tile of Muldraugh. A grid key alone isn't a personal search key.
local L, pass, fail = KnoxLootPanel, 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name) end
end
local marks, mp = {}, true
KnoxNet = {mp = function() return mp end, isSeen = function(k) return marks[k] == true end,
    setSeen = function(k, v) marks[k] = v end}
function KnoxGrid.containerKey(c)
    if c.bag then return "i" .. c.bag.id end
    return "w10769,10267,0," .. c:getType()
end
local scans = 0
local objects = {}
local square = {getObjects = function()
    scans = scans + 1
    return {get = function(self, i) return objects[i + 1] end, size = function() return #objects end}
end}
local function fixture(kind, n)
    local c, o = newContainer(kind), {data = {}}
    function c:getParent() return o end
    function c:getContainingItem() return self.bag end
    function c:getVehiclePart() return self.part end
    function o:getSquare() return square end
    function o:getModData() return self.data end
    function o:getContainerCount() return 1 end
    function o:getContainerByIndex(i) return c end
    function o:getObjectIndex() return n end
    function o:getContainerIndex(cont) assert(cont == c) return 0 end
    objects[#objects + 1] = o
    return c, o
end
local a, b = fixture("counter", 2), fixture("counter", 3)
local single = fixture("crate", 4)
marks[KnoxGrid.containerKey(single)] = true
check("unique legacy mark", L.isSeen(single))
marks[KnoxGrid.containerKey(a)] = true
check("ambiguous legacy mark cannot reveal the other counter", not L.isSeen(a) and not L.isSeen(b))
L.markSeen(a)
check("MP: separate marks", L.isSeen(a) and not L.isSeen(b))
local before = scans
for i = 1, 200 do L.isSeen(a) L.isSeen(b) end
check("no per-item square scans", before == scans)
L.forgetAddresses()
check("MP: same keys on reopen", not L.isSeen(b) and L.isSeen(a) and scans == before + 2)
L.markSeen(b)
L.unmarkSeen(a)
check("MP: unmark only the selected object", L.isSeen(b) and not L.isSeen(a))
local corpse, body = fixture("inventorymale", 1)
body.classes = {IsoDeadBody = true}
function body:getObjectIDAsLong() return self.id end
body.id = 71
L.markSeen(corpse)
body.id = 72
L.forgetAddresses()
check("MP: second corpse", not L.isSeen(corpse))
body.id = 71
L.forgetAddresses()
check("MP: first corpse", L.isSeen(corpse))
local left, car = fixture("seat", 0)
local right = fixture("seat", 1)
function right:getParent() return car end
left.part = {getId = function() return "SeatLeft" end, getItemContainer = function() return left end}
right.part = {getId = function() return "SeatRight" end, getItemContainer = function() return right end}
function car:getPartCount() return 2 end
function car:getPartByIndex(i) return i == 0 and left.part or right.part end
L.markSeen(left)
check("MP: seats with the same container type", L.isSeen(left) and not L.isSeen(right))
local bag = fixture("bag", 0)
bag.bag = {id = 32}
L.markSeen(bag)
check("MP: unchanged bag key", marks.i32 == true)
mp = false
check("SP: no network marks", not L.isSeen(a) and not L.isSeen(b))
L.markSeen(a)
check("SP: two holders", L.isSeen(a) and not L.isSeen(b))
L.unmarkSeen(a)
check("SP: unmark", not L.isSeen(a))
print("search holders: " .. pass .. " pass, " .. fail .. " fail")
