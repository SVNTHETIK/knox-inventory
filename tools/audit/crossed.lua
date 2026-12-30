-- Author, 2026-12-27. Exercise the real observer, including an in-place
-- wash with no inventory rebuild. No Workshop mods needed.
local X = KnoxCrossed
local passed = 0
local function check(ok, what)
    if not ok then error(what) end
    passed = passed + 1
end
local function last(ev) return ev.list[#ev.list] end
local tick = last(Events.OnTick)
local function advance()
    for i = 1, 15 do tick() end
end
local out, lines = print, {}
print = function(s) table.insert(lines, s) end
local function logged(text)
    for _, line in ipairs(lines) do if string.find(line, text, 1, true) then return true end end
    return false
end

local mods = {}
function getActivatedMods() return {contains=function(_, id) return mods[id] == true end} end
function getNumActivePlayers() return 1 end
function getGameTime() return {getWorldAgeHours=function() return 62 end} end
function instanceof(it, name) return it.kind == name end
KnoxTheme.on = function() return true end
KnoxGrid = {pending={}}
SandboxVars = {Crossed={}}
local worn, md, inv = {}, {}, {}
PLAYER.kind = "IsoPlayer"
function PLAYER:getInventory() return inv end
function PLAYER:getWornItems() return worn end
function PLAYER:getModData() return md end
function PLAYER:isLocalPlayer() return true end
function PLAYER:getPrimaryHandItem() return nil end
function PLAYER:getSecondaryHandItem() return nil end
function worn:size() return #self end
function worn:get(i) return self[i+1] end
function worn:contains(it) return self[1] == it end
local it = {kind="Clothing", md={}, blood=20, c={getType=function() return "corpse" end}}
function it:getItem() return self end
function it:getLocation() return "Jacket" end
function it:getID() return 234 end
function it:getFullType() return "Base.Jacket_Padded" end
function it:getContainer() return self.c end
function it:hasModData() return true end
function it:getModData() return self.md end
function it:getBloodClothingType() return {isEmpty=function() return false end} end
function it:getBloodLevel() return self.blood end
function it:getBloodlevel() return self.blood end
function inv:getItemWithID(id) if it.c == self and id == 234 then return it end end

X.knoxHotReload()
check(not X.active, "absent")
mods["\\Crossed"] = true
X.knoxHotReload()
check(X.active and not X.mp, "single")
check(not X.risk(it), "ordinary blood")
it.md.CrossedContaminated = true
check(not X.risk(it), "MP-only flag")
it.md.CrossedCorpseBlood, it.blood = true, 0.01
check(X.risk(it), "SP trace")
it.kind = "InventoryContainer"
check(X.risk(it), "SP bag")
local d, v = {}, {tileRun={ok=true}}
local layout = {placed={{item=it,draw=d}}}
X.tile(d,it)
X.refresh(v,layout)
check(d.crossed and v.tileRun.ok, "unchanged")
it.blood = 0
advance()
X.refresh(v,layout)
check(not d.crossed and not v.tileRun.ok, "wash invalidates list")
check(it.md.CrossedCorpseBlood and not it.md.CrossedWashedClothing, "no edits")
it.blood = 20
it.getBloodClothingType = function() return nil end
check(not X.risk(it), "no blood parts")

function isClient() return true end
X.knoxHotReload()
check(not X.mode, "no MPFix")
mods.CrossedMPFix = true
X.knoxHotReload()
check(X.mp and not X.risk(it), "MP bag")
it.blood = 20
X.refresh(v,layout)
check(not d.crossed and not d.crossWatch, "SP bag is no longer a watched item after MP reload")
it.kind, it.md.CrossedCorpseBlood, it.blood = "Clothing", nil, 5
X.tile(d,it)
check(not X.risk(it), "MP boundary")
it.blood = 5.01
check(X.risk(it), "MP trace over threshold")
it.md.CrossedCorpseBlood, it.md.CrossedContaminated = true, nil
check(X.risk(it), "MP alternative tag")
SandboxVars.Crossed.InfectionClothingEnabled = false
advance()
check(not X.risk(it), "disabled in sandbox")
SandboxVars.Crossed.InfectionClothingEnabled = true
advance()
v.tileRun.ok = true
X.refresh(v,layout)
check(d.crossed and not v.tileRun.ok, "became unsafe")
X.request(PLAYER,{it},{kind="grid",container=inv})
it.c = inv
advance()
check(logged("request=grid") and logged("container-changed") and logged("container=inventory worn=false"), "transfer")
check(not logged("infection source="), "transfer is not infection")
last(Events.OnClothingUpdated)(PLAYER)
worn[1] = it
advance()
check(logged("worn slot=Jacket Base.Jacket_Padded id=234"), "wear after event")
local notice = {source="clothing",startHour=62,durationMinutes=40}
local recv = last(Events.OnServerCommand)
recv("unknown","crossedInfected",notice)
check(not logged("infection source="), "unrelated mod")
recv("CrossedMPFix","crossedInfected",notice)
check(logged("infection source=clothing") and logged("worn-candidates=1"), "MP confirmation")
local before = #lines
recv("CrossedMPFix","crossedInfected",notice)
check(#lines==before, "no duplicate after sync")
worn[1] = nil
last(Events.OnClothingUpdated)(PLAYER)
md.CrossedInfection = {source="skin",facePart="mouth",startHour=75,active=true}
advance()
check(logged("infection source=skin face=mouth") and logged("worn-candidates=0"), "different route")

-- Author, 2026-12-30. A large grid may keep its layout but throw away
-- every appearance during a periodic check. Only the new drawing counts.
local e = {item=it, x=1, y=0, draw={}}
local L = {placed={{},e,{},{},{},{},{},{}}, cells={[2]=e}, cols=4}
local view = {tileRun={ok=true}}
X.tile(e.draw,it,e,L)
X.refresh(view,L)
check(e.draw.crossed and L.crossCount == 1, "sparse grid watches a marked tile")
local old = e.draw
e.draw, it.blood = nil, 0
advance()
X.refresh(view,L)
check(old.crossed and view.tileRun.ok, "dropped appearance is not retained or rewritten")
e.draw = {}
X.tile(e.draw,it,e,L)
check(not e.draw.crossed and L.crossCount == 1, "fresh appearance, same watch")
it.blood = 25
advance()
X.refresh(view,L)
check(e.draw.crossed and not view.tileRun.ok, "fresh appearance receives the mark")
L.cells[2], L.cells[3], e.x, it.blood, view.tileRun.ok = nil, e, 2, 0, true
advance()
X.refresh(view,L)
check(not e.draw.crossed and not view.tileRun.ok, "repacked grid falls back to live entries")
local ghost = {item=it, ghost=true, x=0, y=0, draw={}}
local moving = {placed={ghost}, cells={ghost}, cols=1, transient=true}
X.tile(ghost.draw,it,ghost,moving)
check(not ghost.crossCell and not ghost.crossNext, "temporary tiles are not indexed")

-- A clothing update can be followed by player removal before its second look.
last(Events.OnClothingUpdated)(PLAYER)
local previous = PLAYER
PLAYER = nil
worn[1], it.blood = it, 25
before = #lines
advance()
check(#lines == before, "do not observe a removed character")
PLAYER, worn[1] = previous, nil
recv("CrossedMPFix","crossedInfected",true)
md.CrossedInfection = true
advance()
check(#lines == before, "malformed notices cannot create infection reports")
KnoxTheme.on = function() return false end
X.knoxHotReload()
advance()
check(not X.active and not X.mode and not X.risk(it), "no observer after disabling inventory and tooltips")
print = out
print("crossed: " .. passed .. " pass, 0 fail")
