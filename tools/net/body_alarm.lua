-- Author's MP audit, 2026-12-30. A Replace packet takes a wristwatch
-- off a corpse. Exercise the real watch, equipment and both client copies.
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
local watch, clock, coat = -24100, -24101, -24102
local roles, refs, sleeves, held = {"S", "A", "B"}, {}, {}, {}
local wrist, jacket = ItemBodyLocation.LEFT_WRIST, ItemBodyLocation.JACKET
local function matches(it, h, m, on)
    return it and it:getHour() == h and it:getMinute() == m and it:isAlarmSet() == on
end
useWorld("S")
for _, id in ipairs({watch, clock}) do
    local item = spawn(corpse, id == watch and "Watch" or "Clock", id)
    item:setHour(10)
    item:setMinute(20)
    item:setAlarmSet(false)
    sendAddItemToContainer(corpse, item)
end
sendAddItemToContainer(corpse, spawn(corpse, "Coat", coat))
check(deliver() == 3, "body devices")
for _, role in ipairs(roles) do
    useWorld(role)
    local body = corpse:getParent()
    local items = body:getWornItems()
    sleeves[role], held[role] = items:getItem(jacket), body:getSecondaryHandItem()
    local r = {}
    refs[role] = r
    for _, id in ipairs({watch, clock, coat}) do r[id] = corpse:getItemWithID(id) end
    items:setItem(wrist, r[watch])
    items:setItem(jacket, r[coat])
    body:setSecondaryHandItem(r[clock])
    r[watch]:getModData().note = role
    check(matches(r[watch], 10, 20, false) and matches(r[clock], 10, 20, false), "initial devices")
    check(items:contains(r[coat]) and items:contains(r[watch]) and body:isEquipped(r[clock]), "initial equipment")
end

local function edit(id, h, m, on)
    useWorld("A")
    local act = KnoxAlarm.capture(owner, refs.A[id])
    check(act and act.Type == "KnoxAlarm", "alarm capture")
    act.request.hour, act.request.minute, act.request.on = h, m, on
    check(act:isValid() and execute(request(act)) and deliver() == 1, "one confirmed update")
end
local function verify(id, h, m, on)
    for _, role in ipairs(roles) do
        useWorld(role)
        local body, r = corpse:getParent(), refs[role]
        local items = body:getWornItems()
        check(corpse:getItemWithID(id) == r[id] and matches(r[id], h, m, on), "same device " .. role)
        check(items:getItem(wrist) == r[watch] and items:getItem(jacket) == r[coat]
            and body:getSecondaryHandItem() == r[clock], "still equipped " .. role)
        check(not r[id]:getModData().knoxBodySnapshot and r[watch]:getModData().note == role, "private data " .. role)
    end
end
edit(watch, 11, 40, true)
verify(watch, 11, 40, true)
edit(watch, 12, 50, true)
verify(watch, 12, 50, true)
edit(clock, 6, 30, true)
verify(clock, 6, 30, true)
edit(clock, 5, 0, false)
verify(clock, 5, 0, false)

-- Moving a jacket tile already uses native SyncItemModData, not Replace.
useWorld("S")
local entry = KnoxNet.refOf(refs.S[coat], player0)
entry.id, entry.k, entry.v = coat, "knox", {k = "body", x = 1, y = 2}
check(KnoxNet.serverItems(player0, {list = {entry}}) == 1 and deliver() == 1, "jacket metadata")
for _, role in ipairs(roles) do
    useWorld(role)
    local it = corpse:getItemWithID(coat)
    check(it == refs[role][coat] and it:getModData().knox.y == 2, "same jacket " .. role)
end
verify(watch, 12, 50, true)

-- An ordinary duplicate Add is not a Knox snapshot.
useWorld("S")
refs.S[watch]:setHour(20)
sendAddItemToContainer(corpse, refs.S[watch])
refs.S[watch]:setHour(12)
check(deliver() == 1, "native duplicate")
verify(watch, 12, 50, true)
edit(watch, 11, 40, false)
verify(watch, 11, 40, false)
useWorld("S")
local saved = savedCopy(corpse)
check(matches(saved:getItemWithID(watch), 11, 40, false) and not saved:getItemWithID(watch):getModData().knoxBodySnapshot,
    "saved time and no wire marker")

-- B did not have this ID yet. Accept the new item without forcing a slot.
useWorld("B")
corpse:getParent():getWornItems():remove(refs.B[watch])
corpse:Remove(refs.B[watch])
edit(watch, 9, 20, false)
useWorld("B")
local fresh = corpse:getItemWithID(watch)
check(fresh ~= refs.B[watch] and matches(fresh, 9, 20, false)
    and not fresh:getModData().knoxBodySnapshot and not corpse:getParent():isEquipped(fresh), "first delivery")
for _, role in ipairs(roles) do
    useWorld(role)
    local body = corpse:getParent()
    body:getWornItems():setItem(jacket, sleeves[role])
    body:setSecondaryHandItem(held[role])
end
useWorld("S")
