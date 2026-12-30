-- After the scene tests, the game's main menu and the new game screens.
-- Real Knox filters and wrappers. The game widgets only answer state.
local ok = ...
local function loadScreen(name)
    local path = MOD .. "/42/media/lua/client/Knox/" .. name .. ".lua"
    assert(loadstring(readfile(path), name))()
end
local T = KnoxTheme
local function nop() end
local logo, opts = {}, {}
local alpha
T.on = function(k) return k == "newgame" or k == "menu" end
T.javaFonts, T.fontCaps, T.fontTile = true, "caps", "tile"
T.choice = function(k) return opts[k] or "show" end
T.menuHoverAlpha = function(state, near) state.k = near and 0.6 or 0 return state.k end
T.menuItemVisible = function() return true end
T.uiPartAlpha = function(a) alpha = a end
T.color = {bright = {r=1,g=1,b=1}, ink = {r=0,g=0,b=0}, dim = {r=0.5,g=0.5,b=0.5}}
knoxUiPartAlpha = nop
ISPanel = ISUIElement
ISButton = {render = function(b) if b.crash then error("test") end end}
ISScrollBar, ISModalDialog = {}, {}
MainScreen.prerender = function(self) self:drawTextureScaled(logo, 0, 0, 230, 200, 1, 1, 1, 1) end
MainScreen.render = nop
local function element()
    local el = ISUIElement:new(20, 40, 70, 40)
    el.getChildren = function(e) return e.children end
    el.render = nop
    return el
end

loadScreen("KnoxMenuSkin")
local S = KnoxMenuSkin
local main = element()
main.x, main.y, main.width, main.height = 0, 0, 1920, 1080
main.logoTexture = logo
main.bottomPanel = element()
main:addChild(main.bottomPanel)
MainScreen.instance = main
local mod, child = element(), element()
mod.Type = "ISButton"
mod:addChild(child)
main.bottomPanel:addChild(mod)
local crossed = element()
crossed.Type = "ISButton"
main:addChild(crossed)
main.crossedDifficulty = crossed
local mark = element()
main.alifeAliveMark = mark
main:addChild(mark)
opts["menu.mods"], opts["menu.logo"] = "hide", "hide"
MainScreen.render(main)
ok("mods hidden, Crossed still visible", not mod.visible and not mark.visible and crossed.visible)
mod:setVisible(false)
mark:setVisible(true)
ok("unwanted mark still hidden", not mark.visible)
opts["menu.mods"], opts["menu.logo"] = "show", "show"
MainScreen.render(main)
ok("respects latest visibility request", not mod.visible and mark.visible)
opts["menu.mods"] = "hover"
mod:setVisible(true)
MainScreen.render(main)
alpha = nil
child:render()
ok("restores shared alpha", alpha == 1)
opts["menu.mods"] = "show"
MainScreen.render(main)
alpha = nil
child:render()
ok("show resets hover on child", alpha == nil)
main.bottomPanel:removeChild(mod)
MainScreen.render(main)
ok("detached mod released", not luaHolds(S, mod) and not luaHolds(S, child)
   and not luaHolds(MainScreen.render, mod) and not luaHolds(main, mod))
opts["menu.logo"] = "hide"
MainScreen.render(main)
main.alifeAliveMark = nil
main:removeChild(mark)
MainScreen.render(main)
ok("detached mark released", not luaHolds(S, mark) and not luaHolds(main, mark) and mark.visible)
local b = {title = "test", height = 40, width = 200, knoxSkin = true, crash = true}
local okDraw = pcall(ISButton.render, b)
ok("vanilla errors keep the button title", not okDraw and b.title == "test")

-- Cut out the hero's card, then let a drawing callback fail inside a cut.
opts["menu.logo"] = "show"
local card = element()
card.k = 0.25
KnoxMenuScene.instance = {card = card}
local cuts, depth = {}, 0
main.setStencilRect = function(_, x, y, w, h)
    depth = depth + 1
    cuts[#cuts+1] = table.concat({x,y,w,h}, ",")
end
main.clearStencilRect = function() depth = depth - 1 end
local lastAlpha
main.drawTextureScaled = function(_, tex, x, y, w, h, a) lastAlpha = a end
MainScreen.prerender(main)
ok("five unchanged logo clips", depth == 0 and lastAlpha == 0.75
    and table.concat(cuts, ";") == "0,0,230,40;0,80,230,120;0,39,20,42;90,39,140,42;20,40,70,40")
local badDraw = function() error("test") end
main.drawTextureScaled = badDraw
local good = pcall(MainScreen.prerender, main)
ok("clip closes on a failed draw", not good and depth == 0 and main.drawTextureScaled == badDraw)
KnoxMenuScene.instance = nil

NewGameScreen, SandboxOptionsScreen = {prerender = nop}, {prerender = nop}
MapSpawnSelect = {prerender = nop, fillList = function(self) self.listbox.items = {{item={region="A"}},{item={}}} end}
loadScreen("KnoxNewGame")
loadScreen("KnoxSpawnSelect")
loadScreen("KnoxSandbox")
local size = {width = 1900, height = 1080}
local listTime = {knoxGlide=100, knoxGlideMs=NOW+3600000, getHeight=function() return 100 end,
    getScrollHeight=function() return 500 end, getYScroll=function() return -30 end,
    setYScroll=function(self,v) self.offset=v end}
S.glideStep(listTime)
ok("clock rollback cannot fling a list", listTime.offset == -30)
ok("layout once", S.layoutChanged(size) and not S.layoutChanged(size))
for _, what in ipairs({"width","height","knoxKey","knoxFonts"}) do
    size[what] = nil
    ok("layout refreshes " .. what, S.layoutChanged(size) and not S.layoutChanged(size))
end
local selected
local first, second = {title="first"}, {title="second"}
local mode = {knox={}, panels={first,{},second}, selectedItem=first, onItemClick=function(_, p) selected=p end}
NewGameScreen.onMouseWheel(mode, 1)
ok("wheel skips separators", selected == second and mode.selectedJoypad == 3)
local list = {selected=2, removeItemByIndex=function(self, i) table.remove(self.items, i) end}
local selector = {listbox = list}
main.inGame = false
MapSpawnSelect.fillList(selector)
ok("normal menu honours the chosen towns", #list.items == 1 and list.selected == 1 and list.items[1].item.region == "A")
main.inGame = true
list.selected = 2
MapSpawnSelect.fillList(selector)
ok("split-screen respawn preserves the game list", #list.items == 2 and list.selected == 2)

-- A clock adjustment cannot make the mark jump past the list. The next
-- selection starts at the last draw, even when the list just scrolled.
local oldAnim = ANIM_ON
ANIM_ON = true
local fraction, done = S.slideK(NOW+3600000)
ok("slide never rewinds", done and fraction == 1)
local rows = {render=nop, setStencilRect=nop, clearStencilRect=nop}
S.slideMark(rows, 1, 0, 40, 100, 25)
S.slideMark(rows, 1, 0, 23, 100, 25)
S.slideMark(rows, 2, 0, 79, 100, 25)
ok("selection starts where the list stood", rows.knoxMarkDraw[2] == 23)
NOW = NOW + 70
S.slideMark(rows, 2, 0, 79, 100, 25)
ok("same eased halfway point", rows.knoxMarkDraw[2] == 65)
rows:render()
NOW = NOW + 70
S.slideMark(rows, 2, 0, 79, 100, 25)
ok("selection reaches the row", not rows.knoxMarkDraw and not rows.knoxMark.from and rows.knoxMark.rect[2] == 79)
ANIM_ON = oldAnim

local oldHeader, oldWrap, oldFont = S.header, T.wrap, T.makeFont
local widths = {}
S.header = nop
T.wrap = function(text, font, width) widths[#widths+1] = width return {text} end
T.makeFont = function() return "Title" end
local function layout(w)
    return {file={800,50,w+40,600},map={200,100,400,600},textX=810,textW=w,helpBottom=480,
        presetLabelY=500,fieldsTop=640,clears={}}
end
local help = {width=1900,height=1080,knox=layout(320)}
S.layoutChanged(help)
SandboxOptionsScreen.prerender(help)
SandboxOptionsScreen.prerender(help)
ok("unchanged hint wraps once", #widths == 1)
help.advancedCheckBox = {isMouseOver=function() return true end}
help.knoxAdvancedTip = "detail"
SandboxOptionsScreen.prerender(help)
local started = help.knoxHelpT0
NOW, help.knox = NOW+1, layout(220)
SandboxOptionsScreen.prerender(help)
ok("same help reflows on resize", widths[#widths] == 220 and help.knoxHelpT0 == started)
main.inGame = false
local town = {name="West Point, KY",desc="A town by the river"}
local spawn = {width=1900,height=1080,knox=layout(320), listbox={items={{item=town}},selected=1},
    knoxVideoOn=false,setStencilRect=nop,clearStencilRect=nop,getMouseX=getMouseX,getMouseY=getMouseY}
S.layoutChanged(spawn)
local before = #widths
MapSpawnSelect.prerender(spawn)
MapSpawnSelect.prerender(spawn)
ok("town name and description wrap once", #widths == before+2)
town.name = "Renamed"
MapSpawnSelect.prerender(spawn)
ok("updated town name", #widths == before+3 and spawn.knox.titleLines[1] == T.upper(town.name))
S.header, T.wrap, T.makeFont = oldHeader, oldWrap, oldFont

local oldWant, oldFit, oldTitle = ISUIElement.setWantMouseEvents, T.fit, T.fontHeader
ISUIElement.setWantMouseEvents = nop
NewGameScreen.defaultGameModeData = {{title="Story"},{title="Challenge"}}
local fitCount = 0
T.fit = function(text) fitCount = fitCount+1 return text end
T.fontHeader = "Title"
local preview = NewGameScreen.newKnoxPreview(main, 480, 360)
local tile = preview.panels[1]
tile.setStencilRect, tile.clearStencilRect = nop, nop
tile:render()
tile:render()
ok("unchanged mode title fits once", fitCount == 1)
tile.title = "Renamed"
tile:render()
tile:setWidth(340)
tile:render()
T.fontHeader = "Large"
tile:render()
ok("mode title follows name, width and font", fitCount == 4 and tile.knoxModeBand.text == T.upper(tile.title))
ISUIElement.setWantMouseEvents, T.fit, T.fontHeader = oldWant, oldFit, oldTitle
