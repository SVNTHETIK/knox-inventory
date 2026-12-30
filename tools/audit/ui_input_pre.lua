-- Input, inspection and tooltips over tools/settings/stubs.lua (2026-12-30).
local T = KnoxTheme
T.active = true
T.refresh()
local function noOp() end
Keyboard.KEY_R, Keyboard.KEY_T, Keyboard.KEY_S = 19, 20, 31
HELD = {}
function isKeyDown(code)
    -- KeyboardState.poll() uses a 256-entry array. GameKeyboard.isKeyDown
    -- indexes it directly on B42.23.
    assert(code >= 0 and code < 256)
    return HELD[code] == true
end
function getMouseX() return MOUSE.x or 0 end
function getMouseY() return MOUSE.y or 0 end
function getPlayerContextMenu() end
function instanceof(o, kind) return type(o) == "table" and o.kind == kind end
PLAYER.kind = "IsoPlayer"
function PLAYER:isLocalPlayer() return true end
getCore().getOptionTooltipFont = function() return "Small" end
ISBaseTimedAction = ISPanel
ISInventoryPaneContextMenu = {}
ISContextMenu = {}
ISInventoryItem = {renderItemIcon = noOp}
CharacterCreationMain = {prerender = noOp, render = noOp, setVisible = noOp, onResolutionChange = noOp,
    arrangeClothingUI = noOp, arrangeClothingRightSideElements = noOp, onOptionMouseDown = noOp}
CharacterCreationProfession = {setVisible = noOp}
ISButton, ISScrollBar, ISModalDialog = ISPanel:derive("ISButton"), ISPanel:derive("ISScrollBar"), ISPanel:derive("ISModalDialog")
KnoxFootprint = {get = function() return 1, 1 end}
KnoxGrid.isStackable = function() return false end
KnoxGrid.weightOf = function() return 0.1 end
T.displayCategory = function() return "Item" end
T.itemColor = function() return T.color.cell end
T.itemLevel = function() end
T.itemDescription = function(item) return item.description end
T.cookBar, T.glowRect, T.tileFrame = noOp, noOp, noOp
T.fold = function(win, done) done(win) end
function knoxSceneTintClear(scene) scene.tintCleared = true end

ISToolTip = ISPanel:derive("ISToolTip")
function ISToolTip:doLayout() self.plain = true end
function ISToolTip:render() self.plain = true end
function ISToolTip:reset() self.description, self.name, self.texture, self.footNote = nil, nil, nil, nil end
ISRecipeTooltip = ISToolTip:derive("CraftTooltip")
setmetatable(ISRecipeTooltip, {__index = ISToolTip})
ISRecipeTooltip.addText, ISRecipeTooltip.renderContents = noOp, noOp
ISToolTipInv = ISPanel:derive("ISToolTipInv")
function ISToolTipInv:new(item)
    local o = ISPanel.new(self, 0, 0, 0, 0)
    o.item = item
    local t = ISPanel:new(0, 0, 0, 0)
    function t:setCharacter(c) self.c = c end
    function t:getCharacter() return self.c end
    function t:setMeasureOnly(value) self.measuring = value end
    o.tooltip = t
    return o
end
function ISToolTipInv:setCharacter(c) self.tooltip:setCharacter(c) end
function ISToolTipInv:setItem(i) self.item = i end
function knoxTooltipBegin() return true end
function knoxTooltipLine() return 18 end
function knoxTooltipPadY() return 6 end
function knoxTooltipNotes() return "" end
knoxTooltipHideTitle, knoxTooltipWrapWidth, knoxTooltipEnd, knoxTooltipFade = noOp, noOp, noOp, noOp
function makeInputItem(name)
    local item = {kind = "InventoryItem", name = name}
    function item:getName() return self.name end
    function item:DoTooltip(t) t:setWidth(150) t:setHeight(80) end
    function item:getContainer() return self.container end
    function item:getWorldItem() return self.world end
    return item
end

-- A character page whose layout was already built by the menu.
function makeInputPage(n)
    KnoxMenuSkin.header = noOp
    local function list()
        local l = {items = {}, updates = 0}
        function l:getYScroll() return 0 end
        l.setYScroll = noOp
        function l:clear() self.items = {} self.updates = self.updates + 1 end
        function l:addItem(text, item) self.items[#self.items + 1] = {text = text, item = item} end
        return l
    end
    local available, selected = list(), list()
    local k = {listboxTrait = available, listboxTraitSelected = selected, listboxBadTrait = list(), listboxProf = list(),
        listboxXpBoost = list(), PointToSpend = function() return 4 end, savedBuilds = {selected = 0},
        isTraitEnabled = function() return true end, deleteBuildButton = {setEnable = noOp}}
    local page = ISPanel:new(0, 0, 1920, 1080)
    page.width, page.height = 1920, 1080
    KnoxMenuSkin.layoutChanged(page)
    page.knox = {sum = {0, 0, 500, 900}, panel = {1000, 100, 800, 700}, right = {1000, 0, 800, 900},
        infoProf = {1000, 300, 800, 400}, infoTraits = {1000, 300, 800, 400}, filters = {},
        tabs = {{id = "clothes", rect = {1000, 0, 100, 40}, text = "Clothing"}}}
    page.knoxTab, page.knoxFilter, page.knoxStyleAt = "clothes", "all", 1000000000
    page.knoxTraits, page.knoxProfs = list(), list()
    page.playButton, page.avatarPanel = {setEnable = noOp}, {}
    MainScreen.instance = {charCreationMain = page, charCreationProfession = k}
    local all = {size = function(t) return #t end, get = function(t, i) return t[i + 1] end}
    CharacterTraitDefinition = {getTraits = function() return all end}
    for i = 1, n do
        local def = {label = "Trait" .. (10000 + i), getLabel = function(t) return t.label end,
            isFree = function() return false end, getCost = function() return 2 end,
            isMutuallyExclusive = function() return false end}
        all[i] = def
        local l = i <= n / 4 and selected or available
        l:addItem(def.label, def)
    end
    return page, k, all
end
