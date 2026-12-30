-- Author's audit 2026-12-30. RadioPresets.java supplies three worlds, real
-- B42 DeviceData and a binary command round-trip. No network or playback.
local N, W, switch = KnoxNet, KnoxRadioWindow, useWorld
local function useWorld(side)
    switch(side)
    KnoxRadioPresets = side=="A" and clientA or side=="B" and clientB or dedicated
    N.lastStream = side=="B" and 56 or 55
end
local sounds=0
getSoundManager=function() return {playUISound=function(_,id) assert(id=="UIActivateButton") sounds=sounds+1 end} end
local now = 1798600811368
getTimestampMs=function() return now end
getZomboidRadio=function() return nil end
N.ready, N.lastStream = true, 55
N.receivers = {[player0]={id=55}, [player1]={id=56}}
local sent, replies, public = {}, {}, {}
getOnlinePlayers=function() return {size=function() return 2 end,
    get=function(_,i) return i==0 and player0 or player1 end} end
function sendClientCommand(p,m,k,q)
    assert(isClient() and p==getSpecificPlayer(0) and m=="Knox" and k=="radioPresets")
    sent[#sent+1] = wireCommand(q)
end
function sendServerCommand(p,m,k,q)
    assert(q and p)
    assert(isServer() and m=="Knox" and k=="radioPresets")
    if q.actor==p:getOnlineID() then
        replies[#replies+1]={p=p, q=wireCommand(q)}
    else
        assert(not q.actor and not q.stream and not q.n)
        public[#replies]=wireCommand(q)
    end
end
local function receive(i, actor)
    useWorld("S")
    N.onClientCommand("Knox","radioPresets",actor or player0,sent[i])
end
local function reply(i, client)
    useWorld(client or "A")
    N.lastStream = client=="B" and 56 or 55
    N.onServerCommand("Knox","radioPresets",client=="B" and public[i] or replies[i].q)
end
local function panel(d, kind)
    local w=setmetatable({player=owner,device=d,data=d:getDeviceData(),kind=kind},{__index=W})
    W.instance=w
    return w
end
local function stations(d, ...)
    local list=d:getDeviceData():getDevicePresets():getPresets()
    local t={...}
    assert(list:size()==#t,"size "..list:size().." wanted "..#t)
    for i,f in ipairs(t) do assert(list:get(i-1):getFrequency()==f) end
end
passed=0
local function ok(value, label) assert(value,label) passed=passed+1 end
useWorld("A")
local w=panel(unitA,"IsoObject")
w:removePreset(1)
ok(#sent==1,"edit sent")
stations(unitA,90000,95000)
ok(#w:presets()==1 and w:presets()[1].freq==95000,"pending preview")
receive(1)
stations(unitS,95000)
ok(#replies==1 and public[1],"server broadcast")
reply(1)
stations(unitA,95000)
ok(not w.stationPlan,"ack")

reply(1,"B")
stations(unitB,95000)
ok(unitB~=unitA and unitB~=unitS,"independent worlds")

useWorld("A")
owner:setVehicle(car)
w=panel(dashA,"VehiclePart")
w:removePreset(1)
w:removePreset(1)
ok(#sent==3 and #w:presets()==0,"two deletes")
useWorld("S")
player0:setVehicle(car)
receive(3)
ok(#replies==1,"second request waits")
receive(2)
stations(dashS)
ok(#replies==3,"both applied")
reply(3)
reply(2)
stations(dashA)
ok(not w.stationPlan and #w:presets()==0,"reverse replies, empty list")
reply(2,"B")
reply(3,"B")
stations(dashB)
ok(true,"empty for observer")
useWorld("A")
w:savePreset()
ok(#sent==4 and #w:presets()==1 and sounds==1,"add")
receive(4)
reply(4)
reply(4,"B")
stations(dashS,92000)
stations(dashA,92000)
stations(dashB,92000)
ok(true,"same frequency everywhere")
useWorld("A")
local r=panel(walkieA,"InventoryItem")
r:removePreset(2)
ok(#sent==5 and #r:presets()==1,"walkie")
receive(5)
stations(walkieS,90000)
ok(replies[5].p==player0 and not public[5],"private")
reply(5)
stations(walkieA,90000)
ok(true,"walkie ack")

-- A declined click must discard the preview without touching saved data.
local function resetQueues()
    sent, replies, public = {},{},{}
    now=now+6000
end
local function choose(d,kind)
    useWorld("A")
    local w=panel(d,kind)
    w:removePreset(1)
    assert(#sent==1 and w.stationPlan)
    useWorld("S")
    return w
end
local function refused(w,label)
    receive(1)
    ok(#replies==1 and not public[1],label.." refused")
    reply(1)
    ok(not w.stationPlan and #w:presets()==1,label.." rollback")
end
resetQueues()
w=choose(dashA,"VehiclePart")
player0:setVehicle(nil)
refused(w,"left seat")
stations(dashS,92000)
resetQueues()
w=choose(dashA,"VehiclePart")
player0:setVehicle(car)
sent[1].y=sent[1].y+1
refused(w,"changed lock")
resetQueues()
w=choose(dashA,"VehiclePart")
sent[1].index=sent[1].index+1
refused(w,"changed receiver")
resetQueues()
w=choose(dashA,"VehiclePart")
sent[1].name="old station"
refused(w,"same frequency with another name")
resetQueues()
w=choose(dashA,"VehiclePart")
sent[1].freq=94000
refused(w,"changed station")
resetQueues()
w=choose(walkieA,"InventoryItem")
sent[1].stream=56
receive(1,player1)
ok(#replies==1 and not replies[1].q.list,"another player cannot modify my walkie")
stations(walkieS,90000)
resetQueues()
w=choose(walkieA,"InventoryItem")
local radio=walkieS:getDeviceData()
radio:setIsTelevision(true)
refused(w,"television")
radio:setIsTelevision(false)
resetQueues()
w=choose(walkieA,"InventoryItem")
sent[1].stream=54
receive(1)
ok(#replies==0,"old login")
useWorld("A")
now=now+6001
ok(#w:presets()==1 and not w.stationPlan,"missing response expires")
resetQueues()
w=choose(walkieA,"InventoryItem")
sent[1].remove=-1
receive(1)
sent[1].remove=2
receive(1)
sent[1].remove=1.5
receive(1)
sent[1].remove=1
sent[1].kind={}
receive(1)
ok(#replies==0,"invalid request")
stations(walkieS,90000)

-- The world radio must still be physically accessible to this player.
useWorld("A")
owner:setVehicle(nil)
for _,what in ipairs({"car","wall","house","z","far","sprite","gone"}) do
    resetQueues()
    w=choose(unitA,"IsoObject")
    player0:setVehicle(nil)
    local saved=SafeHouse
    if what=="car" then player0:setVehicle(car)
    elseif what=="wall" then floorBarrier("collideW",true)
    elseif what=="house" then SafeHouse={isSafehouseAllowInteract=function() return false end}
    elseif what=="z" then sent[1].z=1
    elseif what=="far" then sent[1].x=5
    elseif what=="sprite" then sent[1].kind="other"
    else sent[1].index=900 end
    refused(w,what)
    useWorld("S")
    floorBarrier("collideW",false)
    SafeHouse=saved
    stations(unitS,95000)
end

-- Valid server side lists outlive an edit to another set and a disabled
-- receiver UI. Stock windows can already have the old combo box open.
resetQueues()
useWorld("A")
w=panel(unitA,"IsoObject")
w:savePreset()
ok(#sent==1 and #w:presets()==2,"save after refusal")
receive(1)
reply(1)
stations(unitS,95000,92000)
stations(unitA,95000,92000)
local refreshed=0
local tab={deviceData=unitB:getDeviceData(),readPresets=function() refreshed=refreshed+1 end}
ISRadioWindow={instancesIso={[0]={device=unitB,isVisible=function() return true end,
    modules={{element={subpanel=tab}}}}}}
local on=KnoxTheme.on
KnoxTheme.on=function() return false end
reply(1,"B")
stations(unitB,95000,92000)
ok(refreshed==1,"stock receiver")
local observer=panel(unitB,"IsoObject")
observer:removePreset(1)
ok(#sent==1 and not observer.stationPlan,"stock UI cannot send")
KnoxTheme.on=on
observer.shownStations=observer:presets()
resetQueues()
useWorld("A")
w=panel(unitA,"IsoObject")
w:removePreset(1)
receive(1)
reply(1)
reply(1,"B")
stations(unitB,92000)
observer:removePreset(1)
ok(#sent==1 and not observer.stationPlan,"a stale button must not delete its replacement")
-- Restore the first station for the persistence check. Deliver in reverse,
-- then try to apply the already committed second command a second time.
resetQueues()
useWorld("A")
w=panel(unitA,"IsoObject")
w.pendingFreq=95000
w:savePreset()
w:removePreset(1)
ok(#sent==2 and #w:presets()==1,"mixed presses")
receive(2)
receive(1)
receive(2)
ok(#replies==2,"no duplicate")
reply(2)
reply(1)
reply(2,"B")
reply(1,"B")
stations(unitS,95000)
stations(unitA,95000)
stations(unitB,95000)
ok(true,"single station after reverse delivery")
for _,device in ipairs({unitA,unitB,unitS,walkieA,walkieS,dashA,dashS,dashB}) do
    local data=device:getDeviceData()
    ok(not data:getIsTurnedOn() and data:getChannel()==92000
        and math.abs(data:getDeviceVolume()-.4)<.00001,"no sound or channel change")
end
-- Added stations can only use legal frequencies, without duplicates.
for _,what in ipairs({"out of range", "duplicate", "changed limit", "invalid sender", "not nearby"}) do
    resetQueues()
    useWorld("A")
    w=panel(unitA,"IsoObject")
    w.pendingFreq=94000
    w:savePreset()
    useWorld("S")
    local dp=unitS:getDeviceData():getDevicePresets()
    local max=dp:getMaxPresets()
    if what=="out of range" then sent[1].freq=2000000
    elseif what=="duplicate" then sent[1].freq=95000
    elseif what=="changed limit" then dp:setMaxPresets(1)
    elseif what=="invalid sender" then sent[1].stream=56
    else player1:setX(300) end
    receive(1)
    if what=="not nearby" then
        ok(#replies==1 and not public[1],"distant listener")
        stations(unitS,95000,94000)
        player1:setX(0)
        reply(1)
        w:removePreset(2)
        receive(2)
        reply(2)
    elseif what=="invalid sender" then
        ok(#replies==0,"wrong actor stream")
    else
        ok(#replies==1 and not public[1],what)
        reply(1)
        ok(#w:presets()==1 and not w.stationPlan,what.." restores")
    end
    dp:setMaxPresets(max)
    stations(unitS,95000)
end
-- Remove the portable set before the queued request is processed.
resetQueues()
w=choose(walkieA,"InventoryItem")
local inv=player0:getInventory()
inv:getItems():remove(walkieS)
refused(w,"lost radio")
inv:getItems():add(walkieS)
stations(walkieS,90000)
-- A forged vehicle id must not reach VehicleIDMap.
resetQueues()
useWorld("A")
owner:setVehicle(car)
w=choose(dashA,"VehiclePart")
sent[1].x=2147483647
receive(1)
ok(#replies==0,"invalid vehicle ID")
stations(dashS,92000)
-- SP keeps editing its own DeviceData directly. No transport.
resetQueues()
useWorld("S")
local mp,server=isClient,isServer
isClient,isServer=function() return false end,function() return false end
w=panel(walkieB,"InventoryItem")
w:removePreset(1)
stations(walkieB,95000)
w:savePreset()
stations(walkieB,95000,92000)
ok(#sent==0 and #replies==0 and not w.stationPlan,"offline")
isClient,isServer=mp,server
