-- The mod's settings window. On the left a column of its pages, on the right
-- the page chosen, in a view of its own that scrolls; one height for every page,
-- no more than 15 cells of content and never over the screen (the author,
-- 2026-10-25: "too bulky, doesn't fit some screens, there is no scroll" - remade
-- after the approved mockup .claude/mockups/settings/settings_v1.html).
--   Modules   the parts of the mod a player can switch off, each leaving the
--             game's own screens in its place (see KnoxTheme.MODULES). A switch
--             works from the next load of the Lua: in the main menu the game
--             reloads it at once, in a game it waits for the exit to the menu.
--   Controls  which mouse gesture or key does what in the inventory (see
--             KnoxControls). A plate is clicked, then the gesture is made; it
--             works at once.
-- The rest - the look, loot and bags, the order, the sound, the main menu - are
-- T.LOOK's sliders, T.SWITCHES and T.CHOICES; they work at once.
-- Opened by the tab at the top of the main menu (always there, so a switched
-- off part can be switched back on) and by the button in the Knox screen's top bar.

require "ISUI/ISPanel"
require "ISUI/ISButton"
require "OptionScreens/MainScreen"
require "Knox/KnoxTheme"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxControls"
require "Knox/KnoxOrder"
require "Knox/KnoxSettingsCards"
require "Knox/KnoxSettingsModules"

KnoxSettings = KnoxSettings or ISPanel:derive("KnoxSettings")

local T = KnoxTheme
local S = KnoxSettingsCards
local P = KnoxFirstRunPics
KnoxSettingsPics = KnoxSettingsPics or {}
local D = KnoxSettingsPics
local Modules = KnoxSettingsModules
local C = KnoxControls
local EMPTY = {}
local inRect = T.inRect

--- A slider the server sets in a game with others (the size of bags and pockets:
--- the same for every player, KnoxNet): its value, or nil when it is the player's.
local function serverValue(spec)
    if spec.key == "grid.scale" and KnoxNet and KnoxNet.mp() and KnoxNet.scale then return KnoxNet.scale end
    return nil
end

local DOUBLE_MS = 400              -- two clicks this close are a double click
local SCROLL_MS, FADE_MS = 70, 120 -- the page glides to where the wheel sent it; its edges' fades come and go

KnoxSettings.PAGES = {"modules", "look", "game", "order", "sound", "controls", "menu"}

-- What a page holds, top down: {kind, key, mark}. The sliders, switches and
-- choices are T.LOOK's, T.SWITCHES' and T.CHOICES'; one not listed here goes to
-- the end of the page it names (see pageItems). The modules and the controls
-- are made from T.MODULE_GROUPS and KnoxControls.ACTIONS.
local PAGE_ITEMS = {
    look = {{"sec", "Skin", "beta"}, {"skins"}, {"slider", "skin.hue"}, {"slider", "skin.sat"}, {"slider", "skin.val"},
            {"sec", "Sec_look_screen"}, {"slider", "look.all"}, {"slider", "look.bg"}, {"slider", "look.grid"},
            {"slider", "look.line"}, {"slider", "look.slot"}, {"slider", "look.model"}, {"switch", "anim"},
            {"sec", "Sec_look_hotbar"}, {"slider", "hotbar.alpha"}, {"switch", "hotbar.hide"}, {"slider", "hotbar.hideTime"}},
    game = {{"sec", "Sec_game_search"}, {"switch", "search"}, {"slider", "search.time"}, {"switch", "scatter"},
            {"choice", "loot.scope"}, {"switch", "vp.panel"}, {"slider", "vp.scale"}, {"sec", "Sec_game_bags"}, {"switch", "home"}, {"slider", "grid.scale"}, {"switch", "grid.free"}},
    order = {},
    sound = {{"sec", "Sec_sound_ui"}, {"slider", "search.sound"}, {"slider", "ui.sound"},
             {"sec", "Sec_sound_music"}, {"switch", "musicShare"}, {"switch", "musicHear"}, {"slider", "music.others"}},
    menu = {{"sec", "Camp_Title"}, {"camp"},
            {"sec", "Sec_menu_bar"}, {"switch", "barHigh"}},
}

local function specOf(list, key)
    for _, s in ipairs(list) do
        if s.key == key then return s end
    end
    return nil
end

--- A switch shown here (only = "viewpoint": only where Viewpoint has the part it needs - 2026-10-25;
--- only = "health": only with the health module on - its mini-games, 2026-11-10).
local function listed(s)
    if s.only == "health" then return T.on("health") end
    return s.only ~= "viewpoint" or (KnoxCompat ~= nil and KnoxCompat.vpHas("panel") == true)
end

--- The items of a page, in order.
local function pageItems(page)
    local out = {}
    if page == "modules" then
        for _, g in ipairs(Modules.groups) do
            table.insert(out, {"sec", "Modules_Group_" .. g.id})
            for _, name in ipairs(g.list) do table.insert(out, {"mod", name}) end
        end
        -- (its note is the foot's line now - the frame of settings_v2, the author 2026-11-17)
        return out
    end
    if page == "controls" then
        table.insert(out, {"sec", "Controls_Title", "reset"})
        for _, a in ipairs(C.ACTIONS) do table.insert(out, {"bind", a.id}) end
        table.insert(out, {"help"})
        table.insert(out, {"sec", "Controls_VP", "vpreset"})
        for _, a in ipairs(C.VP_ACTIONS) do table.insert(out, {"bind", a.id}) end
        table.insert(out, {"help", "vp"})
        return out
    end
    local seen = {}
    for _, items in pairs(PAGE_ITEMS) do
        for _, it in ipairs(items) do
            if it[2] then seen[it[1] .. ":" .. it[2]] = true end
        end
    end
    for _, it in ipairs(PAGE_ITEMS[page]) do table.insert(out, it) end
    -- (one added to the theme later and not placed above: at the end of its page)
    local function rest(kind, list)
        for _, s in ipairs(list) do
            local p = s.page or "look"
            if p == "skin" then p = "look" end
            if p == page and not seen[kind .. ":" .. s.key] then table.insert(out, {kind, s.key}) end
        end
    end
    rest("slider", T.LOOK)
    rest("switch", T.SWITCHES)
    rest("choice", T.CHOICES)
    return out
end

function KnoxSettings:new()
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.moveWithMouse = false   -- moved by its header, see KnoxWindowDrag
    o.want = {}
    for _, name in ipairs(T.MODULES) do o.want[name] = T.moduleSaved(name) end
    -- the page it was left on; the first time: the modules in the menu, the look in a game
    o.page = KnoxSettings.lastPage or (getPlayer() and "look" or "modules")
    o.scroll, o.target, o.fadeTop, o.fadeBottom = 0, 0, 0, 0
    return o
end

--- Has the player changed a module's switch in this window (from what is saved)?
function KnoxSettings:changed()
    for _, name in ipairs(T.MODULES) do
        if self.want[name] ~= T.moduleSaved(name) then return true end
    end
    return false
end

--- Does what is saved differ from what runs (waiting for the Lua to reload)?
local function pending()
    for _, name in ipairs(T.MODULES) do
        if T.moduleSaved(name) ~= (T.modules[name] == true) then return true end
    end
    return false
end

-- The frame (settings_v2, the author 2026-11-17), in the mockup's pixels at 1080p: a window 1480 x 920 with a 1 px
-- frame; the head 104 (its 2 px line in the main colour at the foot); the pages' column 250 and its line, the tabs 52
-- from 14 down; the foot 78 with its line on top; the page padded 24 / 30 / 30 / 34. All times the window's scale.
local WIN_W, WIN_H, HEAD_H, SIDE_W, FOOT_H, TAB_H, TAB_TOP = 1480, 920, 104, 250, 78, 52, 14
local FRAME_PX = 3
-- (the hollow pictures' holes in the window this frame, {x, y, w, h} - see aroundHoles)
local HOLES = {}
local FOOT_Y = WIN_H - 1 - FOOT_H              -- (the foot's line)
local BTN_H, BTN_Y = 46, FOOT_Y + 1 + (FOOT_H - 1 - 46) / 2
KnoxSettings.FRAME = {w = WIN_W, h = WIN_H, head = HEAD_H, side = SIDE_W, foot = FOOT_H, footY = FOOT_Y}

--- The window's scale: 1 at 1080p, whole on any screen.
local function frameZ()
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    return math.min(sw / 1920, sh / 1080, (sw - 16) / WIN_W, (sh - 16) / WIN_H)
end

-- The card geometry shares the old gesture capture entries, so changing a plate
-- still goes through the same assign/reset paths as before.
local function controlsLayout(L, items, pad, ft, fc)
    local z = L.z
    local function px(v) return math.floor(v * z + 0.5) end
    L.controlResetFont = S.font(600, 14)
    local reset = T.upper(getText("IGUI_Knox_Controls_Reset"))
    local left, _, right = T.inkBox(L.controlResetFont, reset)
    L.controlResetW = px(math.ceil((right - left) / z) + 2 * S.ACTION_BUTTON_PAD)
    L.controlResetH = px(S.ACTION_BUTTON_H)
    local vpAvailable = KnoxCompat and KnoxCompat.vpHas("panel") == true and C.vpKeys()
    local cards, card = {}, nil
    for _, e in ipairs(items) do
        if e.kind == "sec" then
            card = {heading = e, vp = e.vp, binds = {}, x = L.x0,
                w = e.vp and px(565) or (L.x1 - L.x0), disabled = e.vp and not vpAvailable}
            e.disabled = card.disabled
            cards[#cards + 1] = card
        elseif e.kind == "bind" then
            e.disabled = card.disabled
            table.insert(card.binds, e)
        elseif e.kind == "help" then
            card.help = e
        end
    end
    local y = px(24)
    for _, cd in ipairs(cards) do
        local inset, gap = px(22), px(44)
        local bx, width = cd.x + inset, cd.w - 2 * inset
        cd.y = y
        cd.picH = px(cd.vp and 352 or 400)
        cd.st = cd.vp and P.newVp(true) or {}
        local header = cd.heading
        header.y, header.x1 = y + cd.picH + px(16), cd.x + cd.w - inset
        cd.title = T.upper(getText(cd.vp and "IGUI_Knox_Controls_VP" or "IGUI_Knox_Controls_Title"))
        cd.lead = getText(cd.vp and "IGUI_KnoxSC_VpKeysLead" or "IGUI_KnoxSC_InvKeysLead")
        cd.leadY = header.y + math.max(fc + 8, px(28)) + px(6)
        local help = cd.help
        help.y, help.x0 = cd.leadY + px(26), bx
        local info = cd.vp and getText("IGUI_Knox_Controls_VPHelp")
            or (getText("IGUI_Knox_Controls_Help") .. " " .. getText("IGUI_Knox_Controls_HelpMore"))
        help.lines = T.wrap(info, T.fontText, width)
        local top = help.y + #help.lines * (ft + 2) + px(10)
        local two = #cd.binds > 3
        local rows = two and math.ceil(#cd.binds / 2) or #cd.binds
        local colW = two and math.floor((width - gap) / 2) or width
        local rowHeights = {}
        for i, e in ipairs(cd.binds) do
            local row = (i - 1) % rows + 1
            e.x0 = bx + (i > rows and colW + gap or 0)
            e.x1, e.plateW = e.x0 + colW, math.min(px(220), math.floor(colW * 0.45))
            e.lines = T.wrap(C.name(e.key), T.fontText, colW - e.plateW - pad)
            e.h = math.max(L.bindH, #e.lines * (ft + 2) + 4)
            rowHeights[row] = math.max(rowHeights[row] or 0, e.h)
        end
        local ry = {}
        for row = 1, rows do ry[row] = top; top = top + rowHeights[row] + px(6) end
        for i, e in ipairs(cd.binds) do
            local row = (i - 1) % rows + 1
            e.y, e.h = ry[row], rowHeights[row]
        end
        header.resetY, header.resetX = top + px(8), bx
        cd.h = header.resetY - cd.y + L.controlResetH + px(18)
        y = cd.y + cd.h + px(22)
    end
    return cards, y
end

function KnoxSettings:layout()
    T.ensure()
    local L = {}
    local z = self.previewScale or frameZ()
    L.z = z
    S.at(self, 0, 0, z)
    local pad, c = T.pad, T.cell
    local body, caps = T.fontText, T.fontCaps
    if self.previewScale then
        pad, c = math.max(2, math.floor(12 * z + 0.5)), math.max(4, math.floor(48 * z + 0.5))
        body, caps = S.font(500, 15), S.font(700, 14)
    end
    local ft, fc = T.fontH(body), T.fontH(caps)
    L.bodyFont, L.capsFont, L.pad = body, caps, pad
    local function px(v) return math.floor(v * z + 0.5) end
    L.w, L.h = px(WIN_W), px(WIN_H)
    L.headerH = px(1 + HEAD_H)          -- (the head: the window is moved by it)
    L.pageNames = {}
    for _, p in ipairs(KnoxSettings.PAGES) do L.pageNames[p] = T.upper(getText("IGUI_Knox_Page_" .. p)) end
    L.sideW = px(1 + SIDE_W)            -- the column's line
    L.pageR = px(WIN_W - 1)             -- the page's right end
    L.x0 = px(1 + SIDE_W + 1 + 34)      -- the page's left
    L.x1 = px(WIN_W - 1 - 30)           -- and right
    local wide = L.x1 - L.x0
    L.box = math.floor(c * 0.5)
    L.textX = L.x0 + L.box + pad
    L.textW = L.x1 - L.textX
    L.sliderH = math.floor(c * 0.5)
    L.sliderX = L.x0 + math.floor(c * 5.2)
    L.sliderW = L.x1 - L.sliderX - math.floor(c * 1.3)
    L.choiceH = math.floor(c * 0.6)
    L.skinBtnH = math.floor(c * 0.6)
    L.catRowH = math.floor(c * 0.55)
    L.bindH = math.floor(c * 0.72)
    L.plateW = math.floor(c * 4.6)
    L.footH = math.floor(c * 0.7)
    -- (a text line keeps a little under its letters: a hard edge - a slider, a row of
    -- buttons - gets as much after it, so every gap between two items looks the same)
    local _, _, _, hb = T.inkBox(T.fontText, "H")
    L.tail = math.max(0, ft + 2 - hb)
    local rp = math.floor(pad * 0.6)
    L.pages = {}
    for _, p in ipairs(KnoxSettings.PAGES) do
        local y = pad * 2   -- (in the page's own coordinates; drawn moved by the scroll)
        local items = {}
        for idx, it in ipairs(pageItems(p)) do
            local kind, key = it[1], it[2]
            local e = {kind = kind, key = key, y = y}
            local keep = true
            if kind == "sec" then
                -- (a line over a section, but not over the modules' groups: their rows have lines of their own)
                if idx > 1 then
                    y = y + pad * 2
                    e.y, e.line = y, p ~= "modules"
                end
                e.text = T.upper(getText("IGUI_Knox_" .. key))
                e.beta, e.reset, e.vp = it[3] == "beta", it[3] == "reset" or it[3] == "vpreset", it[3] == "vpreset"
                y = y + fc + pad
            elseif kind == "mod" then
                e.name = T.upper(getText("IGUI_Knox_Module_" .. key))
                e.lines = T.wrap(getText("IGUI_Knox_Module_" .. key .. "_Info"), S.font(500,15), wide-px(46))
                e.picH = key=="menu" and math.floor((wide-2)*9/16+.5) or px(Modules.height(key))
                e.switchY = e.picH+px(16+24+6+#e.lines*20+16)
                e.h = e.switchY+px(26+18)+2
                e.sample = {}
                e.off = T.upper(getText("IGUI_KnoxSC_ModuleOff"))
                y = y+e.h+px(22)
            elseif kind == "note" then
                y = y + math.floor(pad / 2)
                e.y = y
                e.lines = T.wrap(getText(getPlayer() and "IGUI_Knox_Modules_NoteGame" or "IGUI_Knox_Modules_NoteMenu"), body, wide)
                y = y + #e.lines * (ft + 2)
            elseif kind == "slider" then
                e.spec = specOf(T.LOOK, key)
                keep = e.spec ~= nil and listed(e.spec)
                if keep then
                    e.name, e.new = getText("IGUI_Knox_" .. (string.gsub(key, "%.", "_"))), e.spec.new
                    y = y + L.sliderH + pad + L.tail
                end
            elseif kind == "switch" then
                e.spec = specOf(T.SWITCHES, key)
                keep = e.spec ~= nil and listed(e.spec)
                if keep then
                    e.name, e.new = getText("IGUI_Knox_Switch_" .. key), e.spec.new
                    e.lines = T.wrap(getText("IGUI_Knox_Switch_" .. key .. "_Info"), T.fontText, L.textW)
                    e.h = math.max(L.box, ft) + 2 + #e.lines * (ft + 2)
                    y = y + e.h + pad
                end
            elseif kind == "choice" then
                e.spec = specOf(T.CHOICES, key)
                keep = e.spec ~= nil
                if keep then
                    local nm = (string.gsub(key, "%.", "_"))
                    e.name, e.new = getText("IGUI_Knox_Choice_" .. nm), e.spec.new
                    e.lines = T.wrap(getText("IGUI_Knox_Choice_" .. nm .. "_Info"), T.fontText, wide)
                    e.labels = {}
                    for i, v in ipairs(e.spec.values) do e.labels[i] = getText("IGUI_Knox_Choice_" .. nm .. "_" .. v) end
                    e.by = y + ft + 2 + #e.lines * (ft + 2) + 4
                    y = e.by + L.choiceH + pad + L.tail
                end
            elseif kind == "skins" then
                e.lines = T.wrap(getText("IGUI_Knox_Skin_Info"), T.fontText, wide)
                e.labels = {}
                for i, sk in ipairs(T.SKINS) do e.labels[i] = getText("IGUI_Knox_Skin_" .. sk.id) end
                e.sy = y + #e.lines * (ft + 2) + 6
                y = e.sy + math.ceil(#T.SKINS / 4) * (L.skinBtnH + 6) - 6 + pad + L.tail
            elseif kind == "cathelp" then
                e.lines = T.wrap(getText("IGUI_Knox_Order_Cats_Info"), T.fontText, wide)
                y = y + #e.lines * (ft + 2) + 4
            elseif kind == "cats" then
                L.cats = e
                y = y + #KnoxOrder.CATS * (L.catRowH + 2) + pad
            elseif kind == "bind" then
                -- (a long name goes on two lines rather than under its plate)
                e.lines = T.wrap(C.name(key), T.fontText, wide - L.plateW - pad)
                e.h = math.max(L.bindH, #e.lines * (ft + 2) + 4)
                y = y + e.h + 4
            elseif kind == "help" then
                y = y + math.floor(pad / 2)
                e.y = y
                e.lines = T.wrap(key == "vp" and getText("IGUI_Knox_Controls_VPHelp")
                    or (getText("IGUI_Knox_Controls_Help") .. " " .. getText("IGUI_Knox_Controls_HelpMore")), T.fontText, wide)
                y = y + #e.lines * (ft + 2)
            elseif kind == "camp" then
                e.lines = T.wrap(getText("IGUI_Knox_Camp_Reset_Info"), T.fontText, wide)
                e.by = y + #e.lines * (ft + 2) + 6
                y = e.by + L.footH
            end
            if keep then table.insert(items, e) end
        end
        y = y + pad * 2
        local controlCards
        if p == "controls" then controlCards, y = controlsLayout(L, items, pad, ft, fc) end
        L.pages[p] = {items = items, h = y, controlCards = controlCards}
        -- (a page in the new look: its cards, KnoxSettingsCards - its height as they are now, each frame)
        -- (and at once: the wheel or the bar before its first frame)
        if S.has(p) then L.pages[p] = {items = {}, h = S.height(p, L.z, nil, self), cards = true} end
    end
    -- the page scrolls between the head and the foot
    L.viewY = px(1 + HEAD_H)
    L.footLine = px(FOOT_Y)
    L.viewH = L.footLine - L.viewY
    L.footZone = L.h - L.footLine
    -- the strings and buttons of the frame (made once)
    L.kicker, L.title = "KNOX INVENTORY", T.upper(getText("IGUI_Knox_SettingsTitle"))
    L.newMark, L.betaMark = T.upper(getText("IGUI_Knox_New")), T.upper(getText("IGUI_Knox_Beta"))
    L.pendingMark, L.serverMark = T.upper(getText("IGUI_Knox_Modules_Pending")), T.upper(getText("IGUI_Knox_SetByServer"))
    L.applyText, L.closeText = T.upper(getText("IGUI_Knox_Apply")), T.upper(getText("IGUI_Knox_Close"))
    L.resetText = getText("IGUI_Knox_Controls_Reset")
    L.campText, L.campSure = getText("IGUI_Knox_Camp_Reset"), getText("IGUI_Knox_Camp_Reset_Sure")
    -- the foot's buttons (the mockup's .btn: 46 high, 30 each side, bold 20 spaced .14 em): Close at the right, Apply
    -- left of it while a module waits; in the mockup's pixels and on the screen
    local function btnW(s) return math.ceil(S.width(s, 20, 700, 0.14) + 2 + 60 + 0.14 * 20) end
    L.closeM = {WIN_W - 1 - 40 - btnW(L.closeText), BTN_Y, btnW(L.closeText), BTN_H}
    L.applyM = {L.closeM[1] - 14 - btnW(L.applyText), BTN_Y, btnW(L.applyText), BTN_H}
    local function onScreen(m) return {px(m[1]), px(m[2]), px(m[1] + m[3]) - px(m[1]), px(m[2] + m[4]) - px(m[2])} end
    L.closeR, L.applyR = onScreen(L.closeM), onScreen(L.applyM)
    -- the foot's line (the mockup: 17 px, dim, 900 at most): all that changes at once; the modules' note on theirs
    local fw = math.min(900, L.applyM[1] - 20 - 41) * z
    local f17 = S.font(500, 17)
    L.footAll = T.wrap(getText("IGUI_Knox_FootAll"), f17, fw)
    L.footModules = T.wrap(getText(getPlayer() and "IGUI_Knox_Modules_NoteGame" or "IGUI_Knox_Modules_NoteMenu"), f17, fw)
    L.resetW = T.buttonW(L.resetText, T.fontTile) + pad * 2
    L.campW = math.max(T.buttonW(L.campText, T.fontTile), T.buttonW(L.campSure, T.fontTile)) + pad * 2
    return L
end

function KnoxSettings:createChildren()
    self.L = self:layout()
    self.L.sw, self.L.sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if not self.L.pages[self.page] then self.page = "modules" end   -- (a page that is no more)
    self:setWidth(self.L.w)
    self:setHeight(self.L.h)
end

-- Rects, filled in, not made anew (the window is drawn every frame) --------------------

local R1, R2, R3 = {0, 0, 0, 0}, {0, 0, 0, 0}, {0, 0, 0, 0}
local function set(r, x, y, w, h)
    r[1], r[2], r[3], r[4] = x, y, w, h
    return r
end

--- Is Apply in the foot: on the modules' page while a module is changed (or waits for a reload) - the mockup's.
function KnoxSettings:hasApply()
    return self.page == "modules" and (self:changed() or pending())
end

function KnoxSettings:closeButtonRect()
    return self.L.closeR
end

--- The page's column on the left: the i-th page's tab.
function KnoxSettings:sideRect(i, r)
    local z = self.L.z
    local y0 = math.floor((1 + HEAD_H + TAB_TOP + (i - 1) * TAB_H) * z + 0.5)
    return set(r or R1, math.floor(z + 0.5), y0, self.L.sideW - math.floor(z + 0.5), math.floor((1 + HEAD_H + TAB_TOP + i * TAB_H) * z + 0.5) - y0)
end

--- The page's top on the screen (in the window), moved by the scroll.
function KnoxSettings:pageTop()
    return self.L.viewY - math.floor(self.scroll + 0.5)
end

function KnoxSettings:maxScroll()
    return math.max(0, self.L.pages[self.page].h - self.L.viewH)
end

--- Is (x, y) in the page's view (not in the column, the header or the foot)?
function KnoxSettings:inView(x, y)
    local L = self.L
    return x > L.sideW and x < L.pageR and y >= L.viewY and y < L.viewY + L.viewH
end

--- The inset scroll bar: its middle's x, the track's top and length, the thumb's length and top (nil: all fits).
function KnoxSettings:bar()
    local L = self.L
    local ch = L.pages[self.page].h
    if ch <= L.viewH then return nil end
    local pad = math.min(math.floor(6 * L.z + 0.5), math.floor((L.viewH - 1) / 2))
    local top, track = L.viewY + pad, L.viewH - 2 * pad
    local box = math.min(track, math.max(8, math.floor(track * L.viewH / ch + 0.5)))
    local pos = self.scroll / math.max(1, self:maxScroll())
    return L.pageR - math.floor(9 * L.z + 0.5), top, track, box, top + math.floor((track - box) * pos + 0.5)
end

--- A slider's value under the mouse on its track, in the slider's own steps.
function KnoxSettings:sliderValue(e, mx)
    local L, spec = self.L, e.spec
    local f = math.max(0, math.min(1, (mx - L.sliderX) / math.max(1, L.sliderW)))
    local steps = (spec.max - spec.min) / spec.step
    return spec.min + math.floor(f * steps + 0.5) * spec.step
end

function KnoxSettings:sliderRect(e, oy)
    local L = self.L
    return set(R1, L.sliderX - L.sliderH, oy + e.y, L.sliderW + L.sliderH * 2, L.sliderH)
end

--- A choice's i-th button: side by side across the page, the last one to its edge.
function KnoxSettings:choiceRect(e, i, oy)
    local L = self.L
    local n, gap = #e.spec.values, 4
    local bw = math.floor((L.x1 - L.x0 - gap * (n - 1)) / n)
    local x = L.x0 + (i - 1) * (bw + gap)
    return set(R1, x, oy + e.by, i == n and (L.x1 - x) or bw, L.choiceH)
end

--- The skins' i-th button, four a row (the last of a row to the page's edge).
function KnoxSettings:skinRect(e, i, oy)
    local L = self.L
    local gap, n = 6, 4
    local bw = math.floor((L.x1 - L.x0 - gap * (n - 1)) / n)
    local col, row = (i - 1) % n, math.floor((i - 1) / n)
    local x = L.x0 + col * (bw + gap)
    return set(R1, x, oy + e.sy + row * (L.skinBtnH + gap), col == n - 1 and (L.x1 - x) or bw, L.skinBtnH)
end

--- A category plate at its current position, in rows from the start of the list.
function KnoxSettings:catRect(i, oy)
    local L = self.L
    local y = oy + L.cats.y + math.floor((i - 1) * (L.catRowH + 2) + 0.5)
    local x0, x1 = L.cats.x0 or L.x0, L.cats.x1 or L.x1
    return set(R1, x0, y, x1 - x0, L.catRowH)
end

--- The held plate follows the cursor from where it was grabbed.
function KnoxSettings:categoryDragSlot(my, drag)
    local L = self.L
    local y = my - (drag.grabY or 0) - self:pageTop() - L.cats.y
    return math.max(1, math.min(drag.count or #KnoxOrder.CATS, 1 + y / (L.catRowH + 2)))
end

-- Share the proposed order between the list and the real sorter while a row is held (2026-12-10).
function KnoxSettings:categoryDragOrder(my)
    local drag = self.catDrag
    if not drag or not isMouseButtonDown(0) then return nil end
    local to = math.floor(self:categoryDragSlot(my, drag) + 0.5)
    if not drag.preview or drag.to ~= to then
        local order = KnoxOrder.catOrder()
        local category = table.remove(order, drag.i)
        table.insert(order, to, category)
        drag.to, drag.preview = to, order
    end
    return drag.preview
end

function KnoxSettings:plateRect(e, oy)
    local L = self.L
    local w = e.plateW or L.plateW
    return set(R1, (e.x1 or L.x1) - w, oy + e.y + math.floor((e.h - L.bindH) / 2), w, L.bindH)
end

function KnoxSettings:campRect(e, oy)
    local L = self.L
    return set(R1, L.x0, oy + e.by, L.campW, L.footH)
end

function KnoxSettings:resetRect(e, oy)
    local L = self.L
    if e.resetY then return set(R1, e.resetX, oy + e.resetY, L.controlResetW, L.controlResetH) end
    local fc = T.fontH(T.fontCaps)
    return set(R1, (e.x1 or L.x1) - L.resetW, oy + e.y - 4, L.resetW, fc + 8)
end

--- The head's X (the mockup's: 40 x 40, 28 from the top and the right).
function KnoxSettings:closeRect()
    local z = self.L.z
    local x, y = math.floor((WIN_W - 1 - 28 - 40) * z + 0.5), math.floor((1 + 28) * z + 0.5)
    return x, y, math.floor((WIN_W - 1 - 28) * z + 0.5) - x
end

--- The colours a skin's button shows: its window and its main colour (kept: drawn each frame).
local swatches = {}
local function skinSwatch(sk)
    if sk.id == "custom" then return T.color.window, T.customAccent() end
    local sw = swatches[sk.id]
    if not sw then
        local function hx(s, base)
            if not s then return base end
            return {r = tonumber(s:sub(2, 3), 16) / 255, g = tonumber(s:sub(4, 5), 16) / 255, b = tonumber(s:sub(6, 7), 16) / 255}
        end
        sw = {hx(sk.window, {r = 0.07, g = 0.078, b = 0.078}), hx(sk.accent, {r = 0.831, g = 0.765, b = 0.541})}
        swatches[sk.id] = sw
    end
    return sw[1], sw[2]
end

-- Drawing helpers (the kit's, with their options filled in, not made anew) -------------

local band, labelOpts = {0, 0, 0, 0}, {}
local function label(ui, s, x, y, w, h, c, font, align)
    band[1], band[2], band[3], band[4] = x, y, w, h
    labelOpts.font, labelOpts.align = font, align
    return T.label(ui, s, band, c, labelOpts)
end

local markRect, markOpts = {0, 0, 0, 0}, {}
--- The small NEW / BETA plate after a name; y its top.
local function plateMark(ui, s, x, y, col)
    local mw = T.measure(T.fontTile, s) + 10
    markOpts.fill, markOpts.color, markOpts.font = col, T.color.ink, T.fontTile
    T.plate(ui, set(markRect, x, y, mw, T.fontTileH + 4), s, markOpts)
end

local buttonOpts = {}
local function button(ui, r, s, hover, primary, disabled, font)
    buttonOpts.hover, buttonOpts.primary, buttonOpts.disabled, buttonOpts.font = hover, primary, disabled, font
    buttonOpts.framePx = S.CONTROL_FRAME
    T.button(ui, r, s, buttonOpts)
end

local serverOpts = {}
--- Lines of text one under another from y.
local function lines(ui, list, x, y, c, font)
    font = font or T.fontText
    local ft = T.fontH(font)
    for _, line in ipairs(list) do
        T.text(ui, line, x, y, c, font)
        y = y + ft + 2
    end
end

--- A category's row text, "3.  Food" (made once for each place and category).
local catLabels = {}
local function catLabel(i, cat)
    local row = catLabels[i]
    if not row then row = {} catLabels[i] = row end
    local s = row[cat]
    if not s then s = i .. ".  " .. getText("IGUI_Knox_Cat_" .. cat) row[cat] = s end
    return s
end

local function drawCategory(ui, row, i, cat, held, lit)
    local c = T.color
    local x, y, w, h = row[1], row[2], row[3], row[4]
    T.tileFill(ui, x, y, w, h, nil, T.category[cat])
    if lit then ui:drawRect(x, y, w, h, 0.06, 1, 1, 1) end
    T.tileFrame(ui, x, y, w, h, held and c.accent or (lit and c.tileHover or c.tileFrame))
    local text, font = catLabel(i, cat), T.fontText
    local _, top, _, bottom = T.inkBox(font, text)
    local _, capTop, _, capBottom = T.inkBox(font, "H")
    -- Align the whole label's ink to the row centre, keeping its left inset.
    local textY = math.floor((h - bottom + top) / 2 + 0.5) - top
    local capY = math.floor((h - capBottom + capTop) / 2 + 0.5) - capTop
    local pad = ui.L.pad
    label(ui, text, x + pad, y + textY - capY, w - 2 * pad, h, held and c.accent or c.bright, font)
end

-- Controls: catching a gesture ---------------------------------------------------

function KnoxSettings:assign(gesture)
    local cap = self.capture
    if not cap then return end
    if C.vp(cap.id) then C.vpSet(cap.id, gesture) else C.set(cap.id, gesture) end
    T.saveSettings()
    self.capture = nil
    getSoundManager():playUISound("UIActivateButton")
end

--- A key was released while the window is up: true = it was the window's.
--- (Called by the window's own key event and by the Knox screen's, which gets
--- the keys first when the window is opened over it.)
function KnoxSettings:keyReleased(key)
    if self.closing then return true end
    local now = getTimestampMs()
    if self.keyStamp and self.keyKey == key and now - self.keyStamp < 80 then return true end   -- the same key, told twice
    local cap = self.capture
    if not cap then
        local action,dir
        if key==Keyboard.KEY_UP or key==Keyboard.KEY_DOWN then
            action,dir="arrow",key==Keyboard.KEY_UP and -1 or 1
        elseif key==Keyboard.KEY_LEFT or key==Keyboard.KEY_RIGHT then
            action,dir="adjust",key==Keyboard.KEY_LEFT and -1 or 1
        elseif key==Keyboard.KEY_RETURN or key==Keyboard.KEY_SPACE then action="activate" end
        if Modules.hotbarKey(self,key) or action and Modules.input(self,action,dir) then
            self.keyStamp,self.keyKey=now,key
            return true
        end
        if key ~= Keyboard.KEY_ESCAPE then return false end
        self.keyStamp, self.keyKey = now, key
        self:close()
        return true
    end
    self.keyStamp, self.keyKey = now, key
    if key == Keyboard.KEY_ESCAPE then
        self.capture = nil
    elseif key == Keyboard.KEY_DELETE or key == Keyboard.KEY_BACK then
        self:assign("")
    elseif cap.kind == "key" and not C.isModifierKey(key) then
        self:assign(C.mods() .. "key:" .. tostring(key))
    elseif cap.kind == "hold" then
        -- a key held down: Alt, Ctrl or Shift alone is one too
        self:assign("key:" .. tostring(key))
    end
    return true
end

function KnoxSettings:isKeyConsumed(key)
    if self.capture or key==Keyboard.KEY_ESCAPE then return true end
    local e=self.moduleUnder
    if not e then return false end
    if Modules.hotbarPositionForKey(self,key) then return true end
    local arrows=key==Keyboard.KEY_UP or key==Keyboard.KEY_DOWN
    if e.key=="rmenu" then return arrows end
    return (e.sample.count or 0)>0 and (arrows or key==Keyboard.KEY_LEFT or key==Keyboard.KEY_RIGHT
        or key==Keyboard.KEY_RETURN or key==Keyboard.KEY_SPACE)
end

function KnoxSettings:onKeyRelease(key)
    self:keyReleased(key)
end

-- Drawing -------------------------------------------------------------------------------

--- One item of the page; oy the page's top on the window, hot: the mouse may light things.
-- Settings toggles, 2026-11-23: the square form keeps the same off-state marker.
local function squareSwitch(ui, x, y, side, on, hot)
    local c = T.color
    T.rect(ui, x, y, side, side, c.cell)
    if hot then T.rect(ui, x, y, side, side, c.accent, 0.15) end
    local edge = hot and c.bright or (on and c.accent or c.tileEdge)
    T.tileFrame(ui, x, y, side, side, edge)
    T.border(ui, x + 2, y + 2, side - 4, side - 4, edge)
    local mark = math.max(2, math.floor(side * 6 / 26 + 0.5))
    local mid = math.floor((side - mark) / 2)
    T.rect(ui, x + mid, y + mid, mark, mark, hot and c.bright or c.tileEdge)
    local pad = math.min(math.floor((side - 2) / 2), math.max(5, math.floor(side * 7 / 26 + 0.5)))
    if on then T.rect(ui, x + pad, y + pad, side - 2 * pad, side - 2 * pad, hot and c.bright or c.accent) end
end

function KnoxSettings:drawItem(e, oy, mx, my, hot, now)
    local L = self.L
    local pad = L.pad
    local ft, fc = T.fontH(L.bodyFont), T.fontH(L.capsFont)
    local y = oy + e.y
    local kind = e.kind
    local cap = self.capture
    if kind == "sec" then
        if e.line then T.rect(self, L.x0, y - pad, L.x1 - L.x0, 1, T.color.line) end
        local w = label(self, e.text, L.x0, y, 0, fc, T.color.accent, L.capsFont)
        -- the skin (beta): a BETA plate after its name
        if e.beta then plateMark(self, L.betaMark, L.x0 + math.floor(w + 0.5) + pad, y + math.floor((fc - T.fontTileH - 4) / 2), T.color.warn) end
        if e.reset then
            local r = self:resetRect(e, oy)
            local same = (e.vp and C.vpIsDefault()) or (not e.vp and C.isDefault())
            button(self, r, L.resetText, hot and inRect(mx, my, r), false, same, T.fontTile)
        end
    elseif kind == "mod" then
        local on, z, c = self.want[e.key], L.z, T.color
        local w=L.x1-L.x0
        T.rect(self,L.x0,y,w,e.h,c.window)
        local py=y+1
        if py+e.picH>L.viewY and py<L.viewY+L.viewH then
            T.clip(self,L.x0+1,py,w-2,e.picH)
            Modules.draw(self,e,L.x0+1,py,w-2,e.picH,z,now/1000,hot)
            T.unclip(self)
        end
        T.tileFrame(self,L.x0,y,w,e.h,c.border,1,S.CARD_FRAME)
        T.rect(self,L.x0,py+e.picH,w,S.CARD_FRAME,c.border)
        S.at(self,L.x0,y,z)
        local body=(e.picH+1)/z
        S.say(e.name,23,body+16,24,24,700,c.bright,1,.05)
        for i,line in ipairs(e.lines) do S.say(line,23,body+46+(i-1)*20,20,15,500,c.dim) end
        local cy=e.switchY/z
        S.moduleSwitch(e.key,on,23,cy,e.sample.dt or 0,mx,my,hot)
        if on~=(T.modules[e.key]==true) then S.say(L.pendingMark,165,cy,26,15,600,c.accent) end
    elseif kind == "note" or kind == "help" or kind == "cathelp" then
        lines(self, e.lines, L.x0, y, T.color.dim, L.bodyFont)
    elseif kind == "slider" then
        local spec, sh = e.spec, L.sliderH
        local nw = label(self, e.name, L.x0, y, 0, sh, T.color.text, T.fontText)
        -- (a new one: the same sand plate as a switch's, after its name)
        if e.new then plateMark(self, L.newMark, L.x0 + math.floor(nw + 0.5) + pad, y + math.floor((sh - T.fontTileH - 4) / 2), T.color.accent) end
        local fixed = serverValue(spec)
        local v = fixed or T.look(spec.key)
        local mid = y + math.floor(sh / 2)
        T.rect(self, L.sliderX, mid - 1, L.sliderW, 3, T.color.line)
        local fill = math.floor(L.sliderW * (v - spec.min) / (spec.max - spec.min))
        T.rect(self, L.sliderX, mid - 1, fill, 3, fixed and T.color.tileEdge or T.color.accent)
        if fixed then
            -- (the server's: no knob, a plate saying so in the middle of the track)
            local pw = T.plateW(L.serverMark, T.fontTile)
            serverOpts.fill, serverOpts.edge, serverOpts.color, serverOpts.font = T.color.window, T.color.tileEdge, T.color.dim, T.fontTile
            T.plate(self, set(R1, L.sliderX + math.floor((L.sliderW - pw) / 2), y, pw, sh), L.serverMark, serverOpts)
        else
            local kx = L.sliderX + fill - math.floor(sh / 2)
            local lit = self.sliding == e or (hot and not self.sliding and inRect(mx, my, self:sliderRect(e, oy)))
            S.sliderKnob(self, kx, y, sh, sh, lit)
        end
        -- (its value's text made again only when the value changes)
        if e.vWas ~= v then e.vWas, e.vText = v, tostring(v) .. spec.unit end
        label(self, e.vText, L.x0, y, L.x1 - L.x0, sh, fixed and T.color.dim or T.color.bright, T.fontText, "right")
    elseif kind == "switch" then
        local on = T.switch(e.key)
        local lit = hot and not self.sliding and inRect(mx, my, set(R1, L.x0, y, L.x1 - L.x0, e.h))
        squareSwitch(self, L.x0, y, L.box, on, lit)
        -- its name on the square's axis; a new one: a small sand plate with "NEW" after it
        local w = label(self, e.name, L.textX, y, 0, L.box, on and T.color.bright or T.color.text, T.fontText)
        if e.new then plateMark(self, L.newMark, L.textX + math.floor(w + 0.5) + pad, y + math.floor((L.box - T.fontTileH - 4) / 2), T.color.accent) end
        lines(self, e.lines, L.textX, y + math.max(L.box, ft) + 2, T.color.dim)
    elseif kind == "choice" then
        -- name, what it does, a row of buttons with the chosen one lit
        T.text(self, e.name, L.x0, y, T.color.bright, T.fontText)
        if e.new then plateMark(self, L.newMark, L.x0 + T.measure(T.fontText, e.name) + pad, y + math.floor((ft - T.fontTileH - 4) / 2), T.color.accent) end
        lines(self, e.lines, L.x0, y + ft + 2, T.color.dim)
        local cur = T.choice(e.spec.key)
        for i, v in ipairs(e.spec.values) do
            local r = self:choiceRect(e, i, oy)
            button(self, r, e.labels[i], hot and not self.sliding and inRect(mx, my, r), cur == v, false, T.fontTile)
        end
    elseif kind == "skins" then
        lines(self, e.lines, L.x0, y, T.color.dim)
        local cur = T.skinChosen()
        for i, sk in ipairs(T.SKINS) do
            local r = self:skinRect(e, i, oy)
            local on = sk.id == cur
            local lit = hot and not self.sliding and inRect(mx, my, r)
            T.rect(self, r[1], r[2], r[3], r[4], T.color.buttonBg)
            if on then T.tileFrame(self, r[1], r[2], r[3], r[4], T.color.accent)
            elseif lit then T.tileFrame(self, r[1], r[2], r[3], r[4], T.color.tileHover)
            else T.border(self, r[1], r[2], r[3], r[4], T.color.tileEdge) end
            -- the swatch: the skin's window with its main colour on it
            local win, acc = skinSwatch(sk)
            local s = r[4] - 12
            T.rect(self, r[1] + 6, r[2] + 6, s, s, win)
            T.rect(self, r[1] + 6 + math.floor(s / 4), r[2] + 6 + math.floor(s / 4), math.ceil(s / 2), math.ceil(s / 2), acc)
            T.border(self, r[1] + 6, r[2] + 6, s, s, T.color.tileEdge)
            label(self, T.fit(e.labels[i], T.fontText, r[3] - s - 24), r[1] + s + 16, r[2], 0, r[4],
                on and T.color.bright or T.color.text, T.fontText)
        end
    elseif kind == "cats" then
        -- The held row tracks the pointer, and the rest slide into the proposed order (2026-12-10).
        local preview = self:categoryDragOrder(my)
        local order = preview or KnoxOrder.catOrder()
        local drag = preview and self.catDrag
        self.catSlots = self.catSlots or {}
        local slots = self.catSlots
        local dt = math.max(0, math.min(100, now - (self.catFrame or now)))
        self.catFrame = now
        local progress = T.anim(1 - math.exp(-dt / 50), "anim.settings")
        for i, cat in ipairs(order) do
            if not drag or i ~= drag.to then
                local slot = slots[cat] or i
                slot = slot + (i - slot) * progress
                if math.abs(i - slot) < 0.01 then slot = i end
                slots[cat] = slot
                local row = self:catRect(slot, oy)
                drawCategory(self, row, i, cat, false, hot and not drag and inRect(mx, my, row))
            end
        end
        if drag then
            local cat = order[drag.to]
            local slot = self:categoryDragSlot(my, drag)
            slots[cat] = slot
            drawCategory(self, self:catRect(slot, oy), drag.to, cat, true, false)
        end
    elseif kind == "bind" then
        local r = self:plateRect(e, oy)
        -- the name about the plate's middle (on two lines: the two about it)
        if #e.lines == 1 then
            label(self, e.lines[1], e.x0 or L.x0, r[2], 0, r[4], T.color.text, T.fontText)
        else
            lines(self, e.lines, e.x0 or L.x0, r[2] + math.floor((r[4] - (#e.lines * (ft + 2) - 2)) / 2), T.color.text)
        end
        local catching = cap and cap.id == e.key
        local hover = not cap and hot and inRect(mx, my, r)
        T.rect(self, r[1], r[2], r[3], r[4], catching and T.color.accent or T.color.cell, catching and 0.18 or 1)
        T.tileFrame(self, r[1], r[2], r[3], r[4], (catching or hover) and T.color.accent or T.color.tileEdge,
            1, S.CONTROL_FRAME)
        -- (Viewpoint's keys: as Viewpoint writes and shows them)
        local vp = C.vp(e.key)
        local gesture = vp and C.vpGet(e.key) or C.get(e.key)
        if e.gWas ~= gesture then
            local shown = vp and C.vpLabel(gesture) or C.label(gesture)
            if e.key == "hotbarMove" and gesture ~= "" then
                if gesture == "key:" .. tostring(Keyboard.KEY_LMENU) then shown = "Alt" end
                if gesture == "key:" .. tostring(Keyboard.KEY_RMENU) then shown = "Alt" end
                shown = shown .. "+" .. getText("IGUI_Knox_LMB")
            end
            e.gWas, e.gText = gesture, T.upper(shown)
        end
        local text, color = e.gText, gesture == "" and T.color.dim or T.color.bright
        if catching then
            local key = cap.kind ~= "mouse" and "IGUI_Knox_Controls_PressKey" or "IGUI_Knox_Controls_Click"
            if cap.mouse then key = "IGUI_Knox_Controls_PressKeyOrMouse" end
            if cap.plain and now - cap.plain < 2500 then key = "IGUI_Knox_Controls_NotPlain" end
            text, color = T.upper(getText(key)), T.color.accent
        end
        label(self, text, r[1], r[2], r[3], r[4], color, T.fontCaps, "centre")
    elseif kind == "camp" then
        -- the camp: put back as it was (the keepsakes taken away: KnoxMenuKeep)
        lines(self, e.lines, L.x0, y, T.color.text)
        local r = self:campRect(e, oy)
        local sure = self.campSureAt and now - self.campSureAt < 4000
        local none = not KnoxMenuKeep or #KnoxMenuKeep.load() == 0
        button(self, r, sure and L.campSure or L.campText, hot and inRect(mx, my, r), sure, none, T.fontTile)
    end
end

local CONTROL_CARD_COLOR = {}
function KnoxSettings:drawControlCards(pg, oy, mx, my, hot, now)
    local L, c = self.L, T.color
    local inset = math.floor(22 * L.z + 0.5)
    local head = S.font(700, 24)
    local lead = S.font(600, 18)
    local fc = T.fontH(T.fontCaps)
    for _, cd in ipairs(pg.controlCards) do
        local y = oy + cd.y
        if y + cd.h >= L.viewY and y < L.viewY + L.viewH then
            local active = hot and not cd.disabled
            local bottom = L.viewY + L.viewH
            local sticky = not cd.vp and y < L.viewY
            local py = sticky and math.min(L.viewY, y + math.max(0, cd.h - L.viewH)) or y
            local top = math.min(y + cd.h, math.max(L.viewY, py + cd.picH + 1))
            local panelY = math.max(y, L.viewY)
            T.rect(self, cd.x, panelY, cd.w, y + cd.h - panelY, S.mix(CONTROL_CARD_COLOR, c.window, c.header, 0.5))
            if py + cd.picH >= L.viewY then
                local x, w = cd.x + 1, cd.w - 2
                local picTop, picBottom = math.max(L.viewY, py + 1), math.min(bottom, py + cd.picH)
                if picBottom > picTop then
                    local bound = self.knoxClipBound
                    local bx, by, bw, bh = bound[1], bound[2], bound[3], bound[4]
                    T.clipBound(self, x, picTop, w, picBottom - picTop)
                    if cd.vp then
                        P.vp(self, cd.st, x, py + 1, w, cd.picH - 1, L.z * T.look("vp.scale") / 100, now / 1000, true)
                    else
                        local id = self.capture and self.capture.id
                        local inspecting = not id and D.inspectActive(self)
                        if inspecting or cd.focus == "inspect" then cd.inspectUntil = now + 500 end
                        if cd.mx ~= mx or cd.my ~= my then
                            cd.mx, cd.my, cd.focus = mx, my, nil
                            if hot and my >= top then
                                for _, e in ipairs(cd.binds) do
                                    if mx >= e.x0 and mx < e.x1 and my >= oy + e.y and my < oy + e.y + e.h then
                                        cd.focus = e.key
                                        break
                                    end
                                end
                            end
                        end
                        local held = cd.inspectUntil and now < cd.inspectUntil and "inspect" or nil
                        D.controls(self, cd.st, x, py + 1, w, cd.picH - 1, L.z, now / 1000, id or cd.focus or held)
                    end
                    T.clipBound(self, bx, by, bw, bh)
                    T.rect(self, cd.x, py + cd.picH, cd.w, S.CARD_FRAME, c.border)
                end
            end
            local frameH = math.min(bottom, y + cd.h) - panelY
            if frameH >= 2 * S.CARD_FRAME then
                T.tileFrame(self, cd.x, panelY, cd.w, frameH, c.border, 1, S.CARD_FRAME)
            elseif frameH > 0 then
                T.rect(self, cd.x, panelY, cd.w, frameH, c.border)
            end
            if sticky then T.clip(self, cd.x + 1, top, cd.w - 2, math.max(0, math.min(bottom, y + cd.h - 1) - top)) end
            active = active and my >= top
            local titleY = oy + cd.heading.y
            label(self, cd.title, cd.x + inset, titleY, 0, math.max(fc + 8, T.fontH(head)), c.bright, head)
            label(self, cd.lead, cd.x + inset, oy + cd.leadY, 0, T.fontH(lead), c.accent, lead)
            lines(self, cd.help.lines, cd.help.x0, oy + cd.help.y, c.dim)
            for _, e in ipairs(cd.binds) do
                if oy + e.y + e.h >= L.viewY and oy + e.y < L.viewY + L.viewH then self:drawItem(e, oy, mx, my, active, now) end
            end
            local r = self:resetRect(cd.heading, oy)
            if r[2] + r[4] >= L.viewY and r[2] < L.viewY + L.viewH then
                local same = cd.vp and C.vpIsDefault() or (not cd.vp and C.isDefault())
                button(self, r, L.resetText, active and inRect(mx, my, r), false, same, L.controlResetFont)
            end
            if sticky then T.unclip(self) end
            if cd.disabled then T.rect(self, cd.x, y, cd.w, cd.h, c.window, 0.65) end
        end
    end
end

function KnoxSettings:prerender()
    if self.previewFade then self.previewFade.a = 0 end
    self.previewCursor = nil
    self.moduleUnder = nil
    -- (the screen changed: the window laid out again at its new scale, in the middle)
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if not self.previewScale and (self.L.sw ~= sw or self.L.sh ~= sh) then
        S.clearHits()
        S.mouseUp()
        self.L = self:layout()
        self.L.sw, self.L.sh = sw, sh
        self:setWidth(self.L.w)
        self:setHeight(self.L.h)
        self:setX(math.floor((sw - self.L.w) / 2))
        self:setY(math.floor((sh - self.L.h) / 2))
        self.transitionY = nil
    end
    if self.modal then
        local offset = math.floor(12 * self.L.z * (1 - S.ease(self.modal.fade)) + 0.5)
        local previous = self.transitionY or 0
        if offset ~= previous then self:setY(self:getY() + offset - previous) end
        self.transitionY = offset
    end
    local L, pad = self.L, self.L.pad
    local mx, my = self:getMouseX(), self:getMouseY()
    local now = getTimestampMs()
    local dt = math.min(100, now - (self.frameMs or now))
    self.frameMs = now
    if not self.previewScale then S.updateSkin(now / 1000) end

    -- a single click being caught: once no second click can follow, it is the gesture
    -- (a plain click is not one: it picks a tile up)
    local cap = self.capture
    -- (the middle button has no event of its own: its press is looked for)
    local mmb = isMouseButtonDown(2)
    if cap and (cap.kind == "mouse" or cap.mouse) and mmb and not self.mmbWas then
        self:assign(C.mods() .. "mmb")
        cap = self.capture
    end
    self.mmbWas = mmb
    if cap and cap.first and now - cap.first.t >= DOUBLE_MS then
        if cap.first.mods ~= "" then
            self:assign(cap.first.mods .. "lmb")
        else
            cap.first = nil
            cap.plain = now
        end
        cap = self.capture
    end

    -- a slider being moved: seen at once on the screen behind
    if self.sliding then
        if isMouseButtonDown(0) then
            local key = self.sliding.spec.key
            local was = T.settings[key]
            T.settings[key] = tostring(self:sliderValue(self.sliding, mx))
            -- the grids behind follow the size of bags and pockets at once
            if key == "grid.scale" and was ~= T.settings[key] and KnoxScreen and KnoxScreen.instance then
                KnoxScreen.instance:markAllDirty()
            end
            -- (the custom skin's colour: moving it picks that skin, and it shows at once)
            if string.sub(key, 1, 5) == "skin." then
                T.settings["skin"] = "custom"
                T.applySkin()
            end
        else
            self.sliding = nil
            T.saveSettings()
        end
    end

    -- (a card page: as tall as its cards are now - its pictures grow with their sliders)
    P.frame()
    local pg = L.pages[self.page]
    if pg.cards then pg.h = S.height(self.page, L.z, now / 1000, self) end
    -- the scroll: the thumb dragged, or gliding to where the wheel sent it
    local maxS = self:maxScroll()
    if self.thumbDrag then
        local bx, _, track, box = self:bar()
        if isMouseButtonDown(0) and bx then
            local room = math.max(1, track - box)
            self.target = math.max(0, math.min(maxS, self.thumbDrag.s + (my - self.thumbDrag.y) / room * maxS))
            self.scroll = self.target
        else
            self.thumbDrag = nil
        end
    end
    self.target = math.max(0, math.min(maxS, self.target))
    self.scroll = self.scroll + (self.target - self.scroll) * T.anim(math.min(1, dt / SCROLL_MS), "anim.settings")
    if math.abs(self.target - self.scroll) < 0.5 then self.scroll = self.target end

    -- (the hollow pictures' holes, where the page now stands: the window is not drawn there)
    local holeN, coverage = 0, 0
    if pg.cards then
        holeN, coverage = S.holes(self, self.page, math.floor((1 + SIDE_W + 1) * L.z + 0.5), self:pageTop(), L.z,
            L.viewY, L.viewY + L.viewH, HOLES, now / 1000)
    end
    self.holeN = holeN
    if self.modal then
        local target = 1 - S.ease(coverage) * self.modal.windowOpacity
        local opacity = self.inventoryBackdropOpacity or 1
        opacity = opacity + (target - opacity) * T.anim(math.min(1, dt / 65), "anim.settings")
        if math.abs(target - opacity) < 0.01 then opacity = target end
        self:syncInventoryBackdrop(opacity)
    end
    self:drawFrame(mx, my, now / 1000, dt / 1000, cap)

    -- the page: in its view, moved by the scroll
    local oy = self:pageTop()
    local hot = not cap and not self.closing and self:inView(mx, my)
    T.clipBound(self, L.sideW + 1, L.viewY, L.pageR - L.sideW - 1, L.viewH)
    if pg.cards then
        S.draw(self, self.page, math.floor((1 + SIDE_W + 1) * L.z + 0.5), oy, L.z, L.viewY, L.viewY + L.viewH, mx, my, now / 1000, dt / 1000, hot)
    end
    if pg.controlCards then self:drawControlCards(pg, oy, mx, my, hot, now) end
    local items = pg.controlCards and EMPTY or pg.items
    for i, e in ipairs(items) do
        -- (only what is in the view: from its top to the next one's)
        local nextY = items[i + 1] and items[i + 1].y or L.pages[self.page].h
        if oy + nextY >= L.viewY - pad and oy + e.y < L.viewY + L.viewH + pad then
            self:drawItem(e, oy, mx, my, hot, now)
        end
    end
    -- the fades at the edges while there is more above / below (as T.edgeFades)
    local ys = math.floor(self.scroll + 0.5)
    local step = T.anim(math.min(1, dt / FADE_MS), "anim.settings")
    self.fadeBottom = self.fadeBottom + (((L.pages[self.page].h - ys - L.viewH) > 1 and 1 or 0) - self.fadeBottom) * step
    self.fadeTop = self.fadeTop + ((ys > 1 and 1 or 0) - self.fadeTop) * step
    self:drawScrollFades()
    T.clipBound(self)

    -- The thumb stays inset at both ends of the track.
    local bx, _, _, bbox, by = self:bar()
    if bx then
        local lit = self.thumbDrag ~= nil or (not cap and inRect(mx, my, set(R1, bx - 5, by, 10, bbox)))
        local tw = math.max(2, math.floor(4 * L.z + 0.5))
        T.rect(self, bx - math.floor(tw / 2), by, tw, bbox, lit and T.color.bright or T.color.accent)
    end

    self:drawFoot(mx, my, dt / 1000, cap)
    T.tileFrame(self, 0, 0, L.w, L.h, T.color.border, 1, FRAME_PX)
    if not self.previewScale then S.frameDone(self) end
end

-- The frame (the mockup's .win, .head, .side, .foot) ---------------------------------------------------------------------
local BLACK = {r = 0, g = 0, b = 0}
local M1, M2 = {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}

-- The window round its holes (the author 17.11: the opacity's pictures are holes - the real menu or game behind the
-- window shows through, not the menu's recording). The window's own pixels outside the holes, in bands: the holes'
-- tops and bottoms cut it across, each band the gaps between the holes in it. (Filled in, never made anew.)
local CUT_Y, CUT_N, IN_B = {}, 0, {}
local function addCut(y)
    for i = 1, CUT_N do if CUT_Y[i] == y then return end end
    CUT_N = CUT_N + 1
    local i = CUT_N
    while i > 1 and CUT_Y[i - 1] > y do CUT_Y[i] = CUT_Y[i - 1] i = i - 1 end
    CUT_Y[i] = y
end
--- fn(ui, x, y, w, h) for each piece of the box x0, y0 .. x1, y1 outside the first n of HOLES.
local function aroundHoles(ui, n, x0, y0, x1, y1, fn, arg)
    CUT_N = 0
    addCut(y0) addCut(y1)
    for i = 1, n do
        local b = HOLES[i]
        if b[2] > y0 and b[2] < y1 then addCut(b[2]) end
        if b[2] + b[4] > y0 and b[2] + b[4] < y1 then addCut(b[2] + b[4]) end
    end
    for k = 1, CUT_N - 1 do
        local ya, yb = CUT_Y[k], CUT_Y[k + 1]
        -- the holes across this band, left to right
        local m = 0
        for i = 1, n do
            local b = HOLES[i]
            if b[2] <= ya and b[2] + b[4] >= yb and b[1] < x1 and b[1] + b[3] > x0 then
                m = m + 1
                local j = m
                while j > 1 and IN_B[j - 1][1] > b[1] do IN_B[j] = IN_B[j - 1] j = j - 1 end
                IN_B[j] = b
            end
        end
        local x = x0
        for j = 1, m do
            local b = IN_B[j]
            if b[1] > x then fn(ui, x, ya, b[1] - x, yb - ya, arg) end
            x = math.max(x, b[1] + b[3])
        end
        if x1 > x then fn(ui, x, ya, x1 - x, yb - ya, arg) end
    end
end
local function fadePiece(ui, x, y, w, h, bottom)
    local L = ui.L
    local depth = math.floor(T.cell * 1.3)
    local edge = bottom and L.viewY + L.viewH or L.viewY
    local opacity = bottom and ui.fadeBottom or ui.fadeTop
    local c = T.color.window
    local near = bottom and edge - y - h or y - edge
    for i = near - near % 2, near + h - 1, 2 do
        local row = bottom and edge - i - 2 or edge + i
        local top = math.max(y, row)
        local f = 1 - i / depth
        ui:drawRect(x, top, w, math.min(y + h, row + 2) - top, f * f * 0.95 * opacity, c.r, c.g, c.b)
    end
end

function KnoxSettings:drawScrollFades()
    local L = self.L
    local depth = math.ceil(math.floor(T.cell * 1.3) / 2) * 2
    local x = L.sideW + FRAME_PX
    if self.fadeBottom > 0.01 then
        local bottom = L.viewY + L.viewH
        aroundHoles(self, self.holeN, x, bottom - depth, L.pageR, bottom, fadePiece, true)
    end
    if self.fadeTop > 0.01 then
        aroundHoles(self, self.holeN, x, L.viewY, L.pageR, L.viewY + depth, fadePiece, false)
    end
end

local function modalPiece(ui, x, y, w, h)
    local modal = ui.modal
    modal:drawRect(ui:getX() + x, ui:getY() + y, w, h, modal.dimAlpha, 0, 0, 0)
end

local FRAME_L
local function windowPiece(ui, x, y, w, h)
    T.clip(ui, x, y, w, h)
    S.shadow(ui, 0, math.floor(30 * FRAME_L.z + 0.5), FRAME_L.w, FRAME_L.h, 2.25 * FRAME_L.z, BLACK, 0.7)
    S.at(ui, 0, 0, FRAME_L.z)
    S.rect(0, 0, WIN_W, WIN_H, T.color.window)
    T.unclip(ui)
end

--- The window, its head and its pages' column; t the clock, dt the frame's time (s).
function KnoxSettings:drawFrame(mx, my, t, dt, cap)
    local L = self.L
    local c = T.color
    local modal = self.modal
    if modal then
        -- Draw the dimmer after the window has placed this frame's transparent previews.
        local x, y = -self:getX(), -self:getY()
        aroundHoles(self, self.holeN, x, y, x + modal:getWidth(), y + modal:getHeight(), modalPiece)
        if modal.scopedAlpha then
            T.settingsWindowAlpha = modal.windowOpacity
            T.uiPartAlpha(1)
        end
    end
    S.at(self, 0, 0, L.z)
    local rect, say = S.rect, S.say
    -- the shadow (0 30 px, a blur of 90 at 0.7) and the window
    if (self.holeN or 0) > 0 then
        FRAME_L = L
        local o = math.ceil(60 * 2.25 * L.z) + math.floor(30 * L.z + 0.5) + 2
        aroundHoles(self, self.holeN, -o, -o, L.w + o, L.h + o, windowPiece)
        S.at(self, 0, 0, L.z)
    else
        S.shadow(self, 0, math.floor(30 * L.z + 0.5), L.w, L.h, 2.25 * L.z, BLACK, 0.7)
        rect(0, 0, WIN_W, WIN_H, c.window)
    end
    -- the head: the main colour's gradient (100 deg: a fifth of the main colour at the left, the head's own colour at
    -- 55 %, darker at the right), the drifting grid of tiles at its right, the 2 px line in the main colour under it
    local hh = HEAD_H - 2
    rect(1, 1, WIN_W - 2, hh, c.header)
    local hg = P.tex("media/ui/firstrun/hgrad.png")
    if hg then
        local x0, y0, x55 = S.sx(1), S.sy(1), S.sx(1 + (WIN_W - 2) * 0.55)
        local x1, y1 = S.sx(WIN_W - 1), S.sy(1 + hh)
        local top = S.mix(M1, c.header, c.accent, 0.22)
        self:drawTextureScaled(hg, x0, y0, x55 - x0, y1 - y0, 1, top.r, top.g, top.b)
        T.quad(self, hg, x1, y0, x55, y0, x55, y1, x1, y1, S.mix(M2, c.header, BLACK, 0.2), 1)
    end
    P.headFx(self, S.sx(WIN_W - 1 - 560), S.sy(1), S.sx(WIN_W - 1) - S.sx(WIN_W - 1 - 560), S.sy(1 + hh) - S.sy(1), L.z, t, c.header)
    rect(1, 1 + hh, WIN_W - 2, 2, c.accent)
    say(L.kicker, 41, 21, 18, 15, 600, c.accent, 1, 0.24)
    say(L.title, 39, 45, 44, 44, 700, c.bright, 1, 0.04)
    -- the X: a 40 px square, its cross 20 x 2 turned both ways; the main colour under the mouse
    local cx, cy, cw = self:closeRect()
    local hot = not cap and inRect(mx, my, set(R1, cx, cy, cw, cw))
    T.rect(self, cx, cy, cw, cw, c.header)
    T.tileFrame(self, cx, cy, cw, cw, hot and c.accent or c.tileEdge, 1, S.CONTROL_FRAME)
    local xc = hot and c.accent or c.text
    local arm = math.floor(7 * L.z + 0.5)
    local th = math.max(2, math.floor(2 * L.z + 0.5))
    local mxc, myc = cx + math.floor(cw / 2), cy + math.floor(cw / 2)
    for i = -arm, arm - 1 do
        self:drawRect(mxc + i - math.floor(th / 2), myc + i - math.floor(th / 2), th, th, 1, xc.r, xc.g, xc.b)
        self:drawRect(mxc + i - math.floor(th / 2), myc - i - 1 - math.floor(th / 2), th, th, 1, xc.r, xc.g, xc.b)
    end
    -- the pages' column: its line; one plate with a 3 px bar in the main colour, sliding to the tab chosen (0.22 s), the
    -- names' colours flowing (0.2 s)
    local dividerY = S.sy(1 + HEAD_H)
    T.rect(self, S.sx(1 + SIDE_W), dividerY, FRAME_PX, S.sy(FOOT_Y) - dividerY, c.border)
    local want = 1
    for i, p in ipairs(KnoxSettings.PAGES) do if p == self.page then want = i end end
    local tb = self.tabSlide
    if not tb then tb = {from = want, to = want, t0 = t} self.tabSlide = tb end
    if tb.to ~= want then tb.from, tb.to, tb.t0 = tb.at or tb.to, want, t end
    local k = S.clamp01((t - tb.t0) / 0.22)
    tb.at = tb.from + (tb.to - tb.from) * (1 - (1 - k) ^ 3)
    local py = 1 + HEAD_H + TAB_TOP + (tb.at - 1) * TAB_H
    rect(1, py, SIDE_W, TAB_H, c.header)
    rect(1, py, 3, TAB_H, c.accent)
    self.tabLit = self.tabLit or {}
    for i, p in ipairs(KnoxSettings.PAGES) do
        local r = self:sideRect(i)
        local on = p == self.page
        local lit = not cap and not on and inRect(mx, my, r)
        local o = self.tabLit[i] or 0
        o = S.toward(o, on or lit, dt, 0.2)
        self.tabLit[i] = o
        -- (dim at rest, the text's colour under the mouse, bright when chosen)
        local col = on and S.mix(M1, c.text, c.bright, o) or S.mix(M1, c.dim, c.text, o)
        say(L.pageNames[p], 41, 1 + HEAD_H + TAB_TOP + (i - 1) * TAB_H + 1, TAB_H - 1, 18, 700, col, 1, 0.1)
    end
end

--- One of the foot's buttons (the mockup's .btn): `id` its hover's, m its box in the mockup's pixels; `apply`: the
--- filled one.
function KnoxSettings:footButton(id, s, m, r, mx, my, dt, cap, apply)
    local c = T.color
    local hot = not cap and inRect(mx, my, r)
    self.btnLit = self.btnLit or {}
    local v = S.toward(self.btnLit[id] or 0, hot, dt, 0.15)
    self.btnLit[id] = v
    local k = apply and 1 or S.ease(v)
    S.rect(m[1], m[2], m[3], m[4], S.mix(M1, c.header, c.accent, k))
    S.edge(m[1], m[2], m[3], m[4], c.accent, 1, S.CONTROL_FRAME)
    S.say(s, m[1] + m[3] / 2, m[2] + 1, m[4] - 1, 20, 700, S.mix(M2, c.accent, c.ink, k), 1, 0.14, "centre")
end

--- The foot: its line, what it says, Close (and Apply while a module waits).
function KnoxSettings:drawFoot(mx, my, dt, cap)
    local L = self.L
    local c = T.color
    S.at(self, 0, 0, L.z)
    T.rect(self, 0, S.sy(FOOT_Y), L.w, FRAME_PX, c.border)
    local lines = self.page == "modules" and L.footModules or L.footAll
    local lh = 17 * 1.25
    local y = FOOT_Y + 1 + (FOOT_H - 1 - #lines * lh) / 2
    for i, line in ipairs(lines) do S.say(line, 41, y + (i - 1) * lh, lh, 17, 500, c.dim) end
    self:footButton("close", L.closeText, L.closeM, L.closeR, mx, my, dt, cap, false)
    if self:hasApply() then self:footButton("apply", L.applyText, L.applyM, L.applyR, mx, my, dt, cap, true) end
end

-- Mouse ---------------------------------------------------------------------------------

--- The wheel over the page: three lines of text a notch, gliding there (as Knox's lists).
function KnoxSettings:onMouseWheel(del)
    if self.closing then return true end
    local mx, my = self:getMouseX(), self:getMouseY()
    if not self.previewScale and not self:inView(mx, my) then return true end
    if Modules.input(self,"wheel",del>0 and 1 or -1,mx,my) then return true end
    local ft = T.fontH(self.L.bodyFont)
    self.target = math.max(0, math.min(self:maxScroll(), self.target + del * (ft + 2) * 3))
    return true
end

--- A click on the page's item e (oy: the page's top): true when it took it.
function KnoxSettings:clickItem(e, x, y, oy)
    if e.disabled then return false end
    local L = self.L
    local kind = e.kind
    local ey = oy + e.y
    if kind == "sec" and e.reset and inRect(x, y, self:resetRect(e, oy)) then
        self.pressed = e.vp and "vpreset" or "reset"
        return true
    elseif kind == "mod" and inRect(x, y, set(R1, L.x0 + 23*L.z, ey+e.switchY, 50*L.z, 26*L.z)) then
        self.want[e.key] = not self.want[e.key]
        return true
    elseif kind == "switch" and inRect(x, y, set(R1, L.x0, ey, L.x1 - L.x0, e.h)) then
        T.settings[e.key] = T.switch(e.key) and "0" or "1"
        T.saveSettings()
        -- (no limit on or off: the grids behind are laid out anew at once)
        if e.key == "grid.free" and KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:markAllDirty() end
        getSoundManager():playUISound("UIActivateButton")
        return true
    elseif kind == "slider" and inRect(x, y, self:sliderRect(e, oy)) and not serverValue(e.spec) then
        self.sliding = e
        T.settings[e.spec.key] = tostring(self:sliderValue(e, x))
        if string.sub(e.spec.key, 1, 5) == "skin." then
            T.settings["skin"] = "custom"
            T.applySkin()
        end
        return true
    elseif kind == "choice" then
        for i, v in ipairs(e.spec.values) do
            if inRect(x, y, self:choiceRect(e, i, oy)) then
                T.settings[e.spec.key] = v
                T.saveSettings()
                if KnoxLootPanel then KnoxLootPanel.dirty = true end   -- (the Surroundings list follows at once)
                getSoundManager():playUISound("UIActivateButton")
                return true
            end
        end
    elseif kind == "skins" then
        for i, sk in ipairs(T.SKINS) do
            if inRect(x, y, self:skinRect(e, i, oy)) then
                T.settings["skin"] = sk.id
                T.saveSettings()
                -- (picked in the menu: seen at once, the place's own skin back with the next scene)
                T.menuSkin = nil
                T.applySkin()
                getSoundManager():playUISound("UIActivateButton")
                return true
            end
        end
    elseif kind == "cats" then
        local order = KnoxOrder.catOrder()
        for i = #order, 1, -1 do
            local row = self:catRect(self.catSlots and self.catSlots[order[i]] or i, oy)
            if inRect(x, y, row) then
                self.catDrag = {i = i, to = i, count = #order, grabY = y - row[2]}
                return true
            end
        end
    elseif kind == "bind" and inRect(x, y, self:plateRect(e, oy)) then
        self.pressed = "bind:" .. e.key
        return true
    elseif kind == "camp" and inRect(x, y, self:campRect(e, oy)) then
        self.pressed = "camp"
        return true
    end
    return false
end

-- Fade the real inventory while a transparent picture is in view (the author, 2026-12-11).
function KnoxSettings:syncInventoryBackdrop(opacity)
    local screen = KnoxScreen and KnoxScreen.instance
    if not screen then return end
    if self.hiddenInventory == screen and opacity > 0 then
        screen:setVisible(true)
        self.hiddenInventory = nil
    end
    if self.hiddenInventoryDrag and opacity == 1 then
        if self.hiddenInventoryDrag == screen.dragLayer then screen.dragLayer:setVisible(true) end
        self.hiddenInventoryDrag = nil
    end
    if self.inventoryBackdropOpacity == opacity then return end
    self.inventoryBackdropOpacity = opacity
    screen.settingsBackdropAlpha = opacity < 1 and opacity or nil
    if opacity < 1 and screen.dragLayer and screen.dragLayer:getIsVisible() then
        self.hiddenInventoryDrag = screen.dragLayer
        screen.dragLayer:setVisible(false)
    end
    local model = screen.equipment and screen.equipment.model
    if knoxAvatarAlpha and model and model.javaObject then knoxAvatarAlpha(model.javaObject, opacity) end
    if KnoxInspectWindow then
        for _, w in ipairs(KnoxInspectWindow.list) do
            if w.host == screen and w.scene then knoxInspectSceneAlpha(w.scene.javaObject, opacity) end
        end
    end
    if opacity == 0 and screen:getIsVisible() then
        self.hiddenInventory = screen
        screen:setVisible(false)
    end
end

function KnoxSettings:onMouseDown(x, y)
    if self.closing then return true end
    local cap = self.capture
    if cap then
        -- a gesture is being caught: every click in the window is a part of it
        if cap.kind == "mouse" then
            local now = getTimestampMs()
            if cap.first and now - cap.first.t < DOUBLE_MS then
                self:assign(cap.first.mods .. "lmb2")
            else
                cap.first = {t = now, mods = C.mods()}
            end
        end
        return true
    end
    local L = self.L
    local cx, cy, cw = self:closeRect()
    if inRect(x, y, set(R1, cx, cy, cw, cw)) then self.pressed = "close" return true end
    if inRect(x, y, self:closeButtonRect()) then self.pressed = "close" return true end
    if self:hasApply() and inRect(x, y, L.applyR) then self.pressed = "apply" return true end
    for i, p in ipairs(KnoxSettings.PAGES) do
        if inRect(x, y, self:sideRect(i)) then
            if self.page ~= p then
                S.clearHits()
                S.mouseUp()
                self.page = p
                self.scroll, self.target, self.fadeTop, self.fadeBottom = 0, 0, 0, 0
            end
            KnoxSettings.lastPage = p
            return true
        end
    end
    -- the scroll bar: the thumb taken, or a page up / down by a click on its track
    local bx, btop, btrack, bbox, by = self:bar()
    if bx and inRect(x, y, set(R1, bx - 6, btop, 12, btrack)) then
        if y >= by and y < by + bbox then
            self.thumbDrag = {y = y, s = self.scroll}
        else
            self.target = math.max(0, math.min(self:maxScroll(), self.target + (y < by and -L.viewH or L.viewH) * 0.9))
        end
        return true
    end
    if self:inView(x, y) then
        if Modules.input(self,"click",nil,x,y) then return true end
        if L.pages[self.page].cards then
            if self.page == "order" and L.cats and self:clickItem(L.cats, x, y, self:pageTop()) then return true end
            S.mouseDown(self, x, y)
            return true
        end
        local oy = self:pageTop()
        local cards = L.pages[self.page].controlCards
        if cards then
            local card = cards[1]
            local cy = oy + card.y
            local py = math.min(L.viewY, cy + math.max(0, card.h - L.viewH))
            if cy < L.viewY and x >= card.x and x < card.x + card.w
                and y < math.min(cy + card.h, py + card.picH + 1) then return true end
        end
        for _, e in ipairs(L.pages[self.page].items) do
            if self:clickItem(e, x, y, oy) then return true end
        end
        return true
    end
    KnoxWindowDrag.begin(self, x, y, L.headerH)
    return true
end

function KnoxSettings:onRightMouseUp(x, y)
    if self.closing then return true end
    if not self.capture and Modules.input(self,"right",nil,x,y) then return true end
    local cap = self.capture
    if cap and (cap.kind == "mouse" or cap.mouse) then self:assign(C.mods() .. "rmb") end
    return true
end

-- (buttons work on release: the camp under the main menu looks at the mouse
-- itself and would take a press that outlives this window for a click of its own)
KnoxWindowDrag.install(KnoxSettings)

function KnoxSettings:onMouseUp(x, y)
    if self.closing then return true end
    KnoxWindowDrag.stop(self)
    S.mouseUp()
    self.thumbDrag = nil
    if Modules.input(self,"release",nil,x,y) then return true end
    local drag = self.catDrag
    if drag then
        -- a category let go: put where it was shown
        self.catDrag = nil
        local order = KnoxOrder.catOrder()
        local to = math.floor(self:categoryDragSlot(y, drag) + 0.5)
        if to ~= drag.i then
            local cat = table.remove(order, drag.i)
            table.insert(order, to, cat)
            KnoxOrder.setCatOrder(order)
            getSoundManager():playUISound("UIActivateButton")
        end
        return true
    end
    local pressed = self.pressed
    self.pressed = nil
    if not pressed then return true end
    if pressed == "close" then
        self:close()
    elseif pressed == "apply" and (self:changed() or pending()) then
        self:apply()
    elseif pressed == "reset" then
        C.reset()
        T.saveSettings()
    elseif pressed == "vpreset" then
        C.vpReset()
    elseif pressed == "camp" and KnoxMenuKeep and #KnoxMenuKeep.load() > 0 then
        if self.campSureAt and getTimestampMs() - self.campSureAt < 4000 then
            self.campSureAt = nil
            KnoxMenuKeep.reset()
        else
            self.campSureAt = getTimestampMs()
        end
        getSoundManager():playUISound("UIActivateButton")
    elseif string.sub(pressed, 1, 5) == "bind:" then
        -- the plate is armed on release, so this click is not taken for the gesture
        local id = string.sub(pressed, 6)
        local a = C.action(id) or C.vp(id)
        self.capture = {id = id, kind = a.kind, mouse = a.mouse}
    end
    return true
end

function KnoxSettings:onMouseUpOutside(x, y)
    KnoxWindowDrag.stop(self)
    S.mouseUp()
    Modules.input(self,"release")
    self.pressed = nil
    self.catDrag = nil
    self.thumbDrag = nil
    return true
end

function KnoxSettings:apply()
    for _, name in ipairs(T.MODULES) do
        if self.want[name] ~= T.moduleSaved(name) then T.setModule(name, self.want[name]) end
    end
    T.saveSettings()
    self:close()
    -- in the main menu the game can reload its Lua right away (as it does for
    -- its own options); in a game the switch waits for the exit to the menu
    if not getPlayer() and pending() then
        getCore():DelayResetLua("default", "knoxModules")
    end
end

function KnoxSettings:render()
    D.drawPreviewCursor(self)
    D.drawCycleFade(self)
end

function KnoxSettings:close()
    if self.closing then return end
    self.closing = true
    S.clearHits()
    S.mouseUp()
    if self.sliding then T.saveSettings() end
    self.capture = nil
    self.pressed, self.catDrag, self.moduleSlotDrag = nil, nil, nil
    Modules.input(self,"release")
    self.sliding, self.thumbDrag = nil, nil
    KnoxWindowDrag.stop(self)
    S.settle()   -- (a skin's colours still flowing: on at once)
end

-- The screen-wide parent draws behind the window and consumes any input the
-- window does not handle. Keep it until the background has faded back in.
local SettingsBackdrop = ISPanel:derive("KnoxSettingsBackdrop")
local settingsBackdrop
local function consume() return true end
SettingsBackdrop.onMouseDown, SettingsBackdrop.onMouseUp = consume, consume
SettingsBackdrop.onRightMouseDown, SettingsBackdrop.onRightMouseUp = consume, consume
SettingsBackdrop.onMouseWheel, SettingsBackdrop.onMouseMove = consume, consume
SettingsBackdrop.isKeyConsumed = consume

function SettingsBackdrop:onKeyRelease(key)
    local win = KnoxSettings.instance
    if win and win.modal == self and not win.closing then win:keyReleased(key) end
end

function SettingsBackdrop:prerender()
    local core = getCore()
    self:setWidth(core:getScreenWidth())
    self:setHeight(core:getScreenHeight())
    local now = getTimestampMs()
    local dt = math.max(0, now - self.ms) / 1000
    self.ms = now
    local win = KnoxSettings.instance
    local open = win and win.modal == self and not win.closing
    if T.animOn() then self.fade = S.toward(self.fade, open, dt, open and 0.35 or 0.3)
    else self.fade = open and 1 or 0 end
    if not open and self.fade <= 0 then
        if win and win.modal == self then
            win:setVisible(false)
            self:removeChild(win)
            local fluid = win.previewGuests and win.previewGuests.fluids
            if fluid then fluid:releasePreview() end
            if knoxSettingsArtClose then knoxSettingsArtClose() end
            win:syncInventoryBackdrop(1)
            KnoxSettings.instance = nil
        end
        self:setVisible(false)
        self:removeFromUIManager()
        if settingsBackdrop == self then settingsBackdrop = nil end
        return
    end
    local strength = getPlayer() and 0.5 or 0.9
    local opacity = S.ease(self.fade)
    self.dimAlpha, self.windowOpacity = strength * opacity, opacity
    self.scopedAlpha = opacity < 1
end

function SettingsBackdrop:render()
    if self.scopedAlpha then
        self.scopedAlpha, T.settingsWindowAlpha = false, nil
        T.uiPartAlpha(1)
    end
end

function KnoxSettings.menuBehindAlpha()
    local win = KnoxSettings.instance
    if not win then return 1 end
    if not T.animOn() then return win.closing and 1 or 0 end
    return 1 - S.ease(win.modal and win.modal.fade or 1)
end

-- Settings, 2026-11-23: a detached window on the Modules page for the
-- scrolling demonstration. Never takes over KnoxSettings.instance or input.
function KnoxSettings.newPreview(host, scale)
    local win = KnoxSettings:new()
    win.previewScale, win.page = scale, "look"
    win.getMouseX, win.getMouseY = function() return -1 end, function() return -1 end
    win:initialise()
    win:instantiate()
    host:addChild(win)
    return win
end

function KnoxSettings.open()
    if KnoxSettings.instance then
        if KnoxSettings.instance.closing then KnoxSettings.instance.closing = false
        else KnoxSettings.instance:close() end
        return
    end
    T.ensure()
    -- (the cards' words and layout made anew: the language or the screen may have changed; their fonts asked early)
    S.reset()
    S.fontsReset()
    S.warm(frameZ())
    local d = KnoxSettings:new()
    d:initialise()
    d:instantiate()
    d:setX(math.floor((getCore():getScreenWidth() - d:getWidth()) / 2))
    d:setY(math.floor((getCore():getScreenHeight() - d:getHeight()) / 2))
    if not settingsBackdrop then
        local cover = SettingsBackdrop:new(0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
        cover.fade, cover.windowOpacity, cover.ms = 0, 0, getTimestampMs()
        cover:initialise()
        cover:setWantMouseEvents(true)
        cover:setWantKeyEvents(true)
        cover:addToUIManager()
        cover:setAlwaysOnTop(true)
        settingsBackdrop = cover
    end
    d.modal = settingsBackdrop
    settingsBackdrop:addChild(d)
    KnoxSettings.instance = d
end
-- The main-menu tools, above the news (the author, 2026-12-08).
-- Settings remain reachable whichever modules are on.
KnoxSettingsTab = KnoxSettingsTab or ISPanel:derive("KnoxSettingsTab")

function KnoxSettingsTab:new()
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    return o
end

local function devShown()
    return KnoxTestBench ~= nil and KnoxTestBench.devOn() == true
end
local menuTools = {
    {texture = "media/ui/knox_gear.png",
        active = function() return KnoxSettings.instance ~= nil end,
        open = function() KnoxSettings.open() end},
    {texture = "media/ui/knoxicons/menu_bag.png",
        active = function() return KnoxEditor and KnoxEditor.instance ~= nil end,
        open = function() if KnoxEditor then KnoxEditor.open() end end},
    {texture = "media/ui/knoxicons/menu_terminal.png",
        active = function() return KnoxTestBench and KnoxTestBench.instance ~= nil end,
        open = function() if devShown() then KnoxTestBench.toggle(0) end end},
}
local menuToolOpts = {thick = true}

function KnoxSettingsTab:place()
    T.ensure()
    local editor, dev = KnoxEditor ~= nil, devShown()
    local size, gap = math.max(24, math.floor(T.cell * 0.625)), math.max(4, math.floor(T.pad * 0.5))
    if self.toolDefs ~= menuTools or self.toolSize ~= size or self.toolGap ~= gap
        or self.hasEditor ~= editor or self.hasDev ~= dev then
        self.toolDefs = menuTools
        self.toolSize, self.toolGap, self.hasEditor, self.hasDev = size, gap, editor, dev
        self.tools = {}
        local x = 0
        for i, tool in ipairs(menuTools) do
            if i == 1 or (i == 2 and editor) or (i == 3 and dev) then
                self.tools[#self.tools + 1] = {tool = tool, rect = {x, 0, size, size}}
                x = x + size + gap
            end
        end
        self.pressed = nil
        self:setWidth(x - gap)
        self:setHeight(size)
    end
    local core = getCore()
    local right, top
    if KnoxMenuNewsCards and KnoxMenuNewsCards.toolbarAnchor then right, top = KnoxMenuNewsCards.toolbarAnchor() end
    right = right or core:getScreenWidth() - math.floor(40 * core:getScreenWidth() / 1920)
    top = top or core:getScreenHeight() - math.floor(125 * core:getScreenHeight() / 1080)
    local x, y = right - self:getWidth(), math.max(T.pad, top - size - gap)
    if self:getX() ~= x then self:setX(x) end
    if self:getY() ~= y then self:setY(y) end
end

function KnoxSettingsTab:toolAt(x, y)
    for i, entry in ipairs(self.tools or EMPTY) do
        if (i == 1 or (self.revealAlpha or 0) > 0) and inRect(x, y, entry.rect) then return entry end
    end
end

function KnoxSettingsTab:nearPointer()
    if KnoxSettings.instance then return false end
    return T.menuItemHovered(self:getAbsoluteX(), self:getAbsoluteY(), self:getWidth(), self:getHeight())
end

function KnoxSettingsTab:updateVisibility(available)
    local mode = T.choice("menu.knews")
    local settingsOpen = KnoxSettings.instance ~= nil
    self.toolbarAlpha = self.toolbarAlpha or self.revealAlpha or 0
    if not available or mode == "show" then
        self.hoverFade = nil
        self.toolbarAlpha = available and 1 or 0
    elseif not settingsOpen then
        local news = KnoxMenuNewsCards and KnoxMenuNewsCards.instance
        local near = self:nearPointer() or (mode == "hover" and news and news.nearPointer and news:nearPointer())
        self.hoverFade = self.hoverFade or {}
        self.toolbarAlpha = T.menuHoverAlpha(self.hoverFade, near, getTimestampMs())
    elseif self.hoverFade then
        T.menuHoverAlpha(self.hoverFade, false, getTimestampMs(), true)
    end
    self.revealAlpha = self.toolbarAlpha * KnoxSettings.menuBehindAlpha()
    local visible = self.revealAlpha > 0 or (available and not settingsOpen and KnoxSettingsTab.returnHint ~= nil)
    if settingsOpen or not visible then self.pressed = nil end
    if not visible then self.gearSpinAt = nil end
    if self:getIsVisible() ~= visible then self:setVisible(visible) end
end

function KnoxSettingsTab:prerender()
    local hovered = not KnoxSettings.instance and self:isMouseOver() and self:toolAt(self:getMouseX(), self:getMouseY())
    local size = self.toolSize
    local side = math.floor(size * 0.58)
    local inset = math.floor((size - side) / 2)
    local alpha = self.revealAlpha or 1
    for i, entry in ipairs(self.tools) do
        local opacity = i == 1 and KnoxSettingsTab.returnHint and 1 or alpha
        if opacity > 0 then
            if opacity < 1 then T.uiPartAlpha(opacity) end
            self:drawTool(entry, hovered == entry, inset, side)
            if opacity < 1 then T.uiPartAlpha(1) end
        end
    end
end

function KnoxSettingsTab:drawTool(entry, hot, inset, side)
    local tool, r = entry.tool, entry.rect
    local active = tool.active()
    menuToolOpts.fill = T.color.buttonBg
    menuToolOpts.edge = (hot or active) and T.color.accent or T.color.tileEdge
    T.plate(self, r, nil, menuToolOpts)
    T.border(self, r[1] + 2, r[2] + 2, r[3] - 4, r[4] - 4, menuToolOpts.edge)
    if hot then self:drawRect(r[1], r[2], r[3], r[4], 0.05, 1, 1, 1) end
    local c = (hot or active) and T.color.accent or T.color.text
    tool.icon = tool.icon or T.readyTex(tool.texture)
    if not tool.icon then return end
    local x, y = r[1] + inset, r[2] + inset
    if tool == menuTools[1] and T.animOn() then
        -- Freeze in place when the mouse leaves, and resume from the same angle.
        if hot or KnoxSettingsTab.returnHint then
            local now = getTimestampMs()
            local dt = math.max(0, math.min(50, now - (self.gearSpinAt or now)))
            self.gearSpin = ((self.gearSpin or 0) + dt) % 3000
            self.gearSpinAt = now
        else
            self.gearSpinAt = nil
        end
        if self.gearSpin and self.gearSpin > 0 then
            local half = side / 2
            local angle = self.gearSpin * (2 * math.pi / 3000)
            local ca, sa = math.cos(angle) * half, math.sin(angle) * half
            local cx, cy = x + half, y + half
            T.quad(self, tool.icon,
                cx - ca + sa, cy - sa - ca, cx + ca + sa, cy + sa - ca,
                cx + ca - sa, cy + sa + ca, cx - ca - sa, cy - sa + ca, c, 1)
            return
        end
    elseif tool == menuTools[1] then
        self.gearSpin, self.gearSpinAt = nil, nil
    end
    self:drawTextureScaledAspect(tool.icon, x, y, side, side, 1, c.r, c.g, c.b)
end

-- After the wizard's logo (author, 2026-12-11): leave the actual gear clickable through the dimmer.
local returnHintDuration = 8000
local returnHintBlack = {r = 0, g = 0, b = 0}
local returnHintRect = {0, 0, 0, 0}
local returnHintOpts = {}
local returnHintTextRect = {0, 0, 0, 0}
local returnHintTextOpts = {}

local function closeReturnHint()
    local hint = KnoxSettingsTab.returnHint
    if not hint then return end
    KnoxSettingsTab.returnHint = nil
    hint:removeFromUIManager()
end

local function drawReturnHint(hint)
    local elapsed = getTimestampMs() - hint.start
    local main = MainScreen.instance
    local tab = main and main.knoxSettingsTab
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    if elapsed >= returnHintDuration or not tab or main.inGame or not main:getIsVisible()
        or (main.bottomPanel and not main.bottomPanel:getIsVisible()) or KnoxSettings.instance
        or (KnoxFirstRun and KnoxFirstRun.busy()) or (KnoxMenuScene and KnoxMenuScene.uiHidden)
        or (scene and (scene.mode ~= "idle" or scene.uiAway))
        or (KnoxMenuNewsReader and KnoxMenuNewsReader.instance) then
        closeReturnHint()
        return
    end
    if not tab:getIsVisible() or not tab.tools or not tab.tools[1] then return end
    local gear = tab.tools[1].rect
    local x, y = tab:getAbsoluteX() + gear[1], tab:getAbsoluteY() + gear[2]
    local w, h = gear[3], gear[4]
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local a = math.min(1, elapsed / 220, (returnHintDuration - elapsed) / 400)
    local dim = 0.28 * a
    if knoxMenuUiSkip then knoxMenuUiSkip(true) end
    T.rect(hint, 0, 0, sw, y, returnHintBlack, dim)
    T.rect(hint, 0, y + h, sw, sh - y - h, returnHintBlack, dim)
    T.rect(hint, 0, y, x, h, returnHintBlack, dim)
    T.rect(hint, x + w, y, sw - x - w, h, returnHintBlack, dim)
    local c = T.color
    T.tileFrame(hint, x, y, w, h, c.accent, a, 3)

    local pad = math.max(10, T.pad)
    local headH, bodyH = T.fontH(T.fontCaps), T.fontH(T.fontText)
    local textGap, pointerH = 3, math.max(8, math.floor(pad * 0.7))
    local textW = math.max(T.measure(T.fontCaps, hint.title), T.measure(T.fontText, hint.caption))
    local width, height = math.ceil(textW) + pad * 2, pad * 2 + headH + textGap + bodyH
    local mid = x + math.floor(w / 2)
    local left = math.max(pad, math.min(sw - width - pad, mid - math.floor(width / 2)))
    local top = math.max(0, y - height - pointerH)
    returnHintRect[1], returnHintRect[2] = left, top
    returnHintRect[3], returnHintRect[4] = width, height
    returnHintOpts.fill, returnHintOpts.a = c.window, a
    T.rect(hint, left + 4, top + 5, width, height, returnHintBlack, 0.45 * a)
    T.plate(hint, returnHintRect, nil, returnHintOpts)
    T.tileFrame(hint, left, top, width, height, c.tileEdge, a, 3)
    T.rect(hint, left, top, 3, height, c.accent, a)
    local pointer = y - top - height
    if pointer > 0 then T.rect(hint, mid - 1, y - pointer, 2, pointer, c.accent, a) end

    returnHintTextRect[1], returnHintTextRect[2] = left + pad, top + pad
    returnHintTextRect[3], returnHintTextRect[4] = textW, headH
    returnHintTextOpts.font, returnHintTextOpts.a = T.fontCaps, a
    T.label(hint, hint.title, returnHintTextRect, c.accent, returnHintTextOpts)
    returnHintTextRect[2], returnHintTextRect[4] = top + pad + headH + textGap, bodyH
    returnHintTextOpts.font = T.fontText
    T.label(hint, hint.caption, returnHintTextRect, c.text, returnHintTextOpts)
    if knoxMenuUiSkip then knoxMenuUiSkip(false) end
end

function KnoxSettingsTab.showReturnHint()
    closeReturnHint()
    local hint = ISPanel:new(0, 0, 1, 1)
    hint.background = false
    hint.render = drawReturnHint
    hint.title = T.upper(getText("IGUI_KnoxFR_KnoxSettings"))
    hint.caption = getText("IGUI_KnoxFR_ReturnHint")
    hint.start = getTimestampMs()
    hint:initialise()
    hint:instantiate()
    hint:setWantMouseEvents(false)
    hint:addToUIManager()
    hint:setAlwaysOnTop(true)
    KnoxSettingsTab.returnHint = hint
end

Events.OnGameStart.Add(closeReturnHint)

function KnoxSettingsTab:onMouseDown(x, y)
    if KnoxSettings.instance then return false end
    self.pressed = self:toolAt(x, y)
    return self.pressed ~= nil
end

-- (on release, as the window's own buttons: see KnoxSettings.onMouseUp)
function KnoxSettingsTab:onMouseUp(x, y)
    local entry = self.pressed
    self.pressed = nil
    if entry and not KnoxSettings.instance and entry == self:toolAt(x, y) then
        closeReturnHint()
        entry.tool.open()
    end
    return entry ~= nil
end

function KnoxSettingsTab:onMouseUpOutside(x, y)
    self.pressed = nil
end

local function look()
    if not T.active then return end
    local main = MainScreen.instance
    if not main or main.inGame or not main.javaObject then return end
    local tab = main.knoxSettingsTab
    if not tab then
        tab = KnoxSettingsTab:new()
        tab:initialise()
        tab:instantiate()
        main:addChild(tab)
        main.knoxSettingsTab = tab
    end
    -- with the menu's items: gone while one of the menu's screens is open
    local panel = main.bottomPanel
    tab:place()
    tab:updateVisibility(main:getIsVisible() and (panel == nil or panel:getIsVisible()))
end

Events.OnPreUIDraw.Add(look)
T.offInGame(Events.OnPreUIDraw, look)
