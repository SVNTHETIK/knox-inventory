-- The first run (the author 2026-11-17: "Переноси в игру", "всем один раз", "максимально схоже с тем, что у нас
-- сделано в макете ... только вид А"): the first time the main menu comes up with Knox, its items go away (as H puts
-- them away) and a window walks the player through what Knox asks of them, step by step - the main menu (the bar in a
-- blizzard or the camp by the fire), the grid (Tetris or No Limit), the search, the colour, Viewpoint's panel by the
-- crosshair where Viewpoint is, and a summary with the main keys. Each choice is made at once (the menu swipes to the
-- place chosen, the window repaints in the colour chosen) and kept in the settings. "ИГРАТЬ" ends it with Knox's logo
-- put together over the menu (KnoxFirstRunBye), the menu's items come back.
-- The mockup: .claude/mockups/first_run/first_run_src.html, variant A - its sizes are the window's here, in its pixels
-- (1080p) times the window's scale. Shown once automatically; M opens it again from the main menu.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "ISUI/ISUIElement"
require "Knox/KnoxTheme"
require "Knox/KnoxFirstRunPics"
require "Knox/KnoxMenuPlace"

KnoxFirstRun = KnoxFirstRun or {}
local F = KnoxFirstRun
local T = KnoxTheme
local P = KnoxFirstRunPics

KnoxFirstRunUI = ISUIElement:derive("KnoxFirstRunUI")
local U = KnoxFirstRunUI

-- Colours ----------------------------------------------------------------------------------------------------------
local function hex(s)
    return {r = tonumber(s:sub(2, 3), 16) / 255, g = tonumber(s:sub(4, 5), 16) / 255, b = tonumber(s:sub(6, 7), 16) / 255}
end
local BLACK = {r = 0, g = 0, b = 0}
-- (the menus' cards wear their place's colours whatever the skin: the bar the ice's, the camp the sand's - the
-- author 16.11)
local function pal(t)
    local o = {}
    for k, v in pairs(t) do o[k] = hex(v) end
    return o
end
local SAND = pal({accent = "#d4c38a", header = "#1a1d1d", border = "#2a2e2e", text = "#d9d6c8", bright = "#ece8d8",
    dim = "#8f9289", ink = "#141414", card = "#161818", screen = "#0b0c0c", window = "#121414", tileEdge = "#3c4141"})
local ICE = pal({accent = "#8ec5e0", header = "#171c21", border = "#262e36", text = "#d0d8de", bright = "#e6edf2",
    dim = "#87929b", ink = "#0c151b", card = "#14181c", screen = "#090c0f", window = "#101317", tileEdge = "#37414a"})
-- (the skin worn: T.color's own colours, the card's between the window's and the header's)
local LIVE = {card = {r = 0, g = 0, b = 0}}
local function live()
    local c = T.color
    LIVE.accent, LIVE.header, LIVE.border, LIVE.text, LIVE.bright = c.accent, c.header, c.border, c.text, c.bright
    LIVE.dim, LIVE.ink, LIVE.screen, LIVE.window, LIVE.tileEdge = c.dim, c.ink, c.screen, c.window, c.tileEdge
    T.mixInto(LIVE.card, c.window, c.header, 0.5)
    return LIVE
end
local M1, M2, M3, M4 = {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}
local function mix(out, a, b, k)
    out.r, out.g, out.b = a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k
    return out
end

local function clamp01(v) return math.max(0, math.min(1, v)) end
--- The mockup's CSS "ease" for its fades (near enough) and its hover's ease.
local function ease(k)
    k = clamp01(k)
    if k < 0.5 then return 2 * k * k end
    return 1 - (-2 * k + 2) ^ 2 / 2
end

-- The steps ----------------------------------------------------------------------------------------------------------
-- (each card: its texts' letters (IGUI_KnoxFR_<key>Name...), what it picks, its picture; the first is the default)
local STEPS = {
    menu = {go = "Choose", cards = {{key = "B", pick = "bar", pic = "video", pal = ICE, frost = true},
                                     {key = "C", pick = "camp", pic = "video", pal = SAND}}},
    mode = {go = "Go", cards = {{key = "T", pick = "tetris", pic = "bag"}, {key = "F", pick = "free", pic = "bag"}}},
    search = {go = "Go", cards = {{key = "SB", pick = "0", pic = "search"}, {key = "SA", pick = "1", pic = "search"}}},
    skin = {go = "Choose", solo = true},
    vp = {go = "Go", cards = {{key = "VA", pick = "1", pic = "vp"}, {key = "VB", pick = "0", pic = "vp"}}},
    done = {sum = true},
}
local ORDER = {"menu", "mode", "search", "skin", "vp", "done"}
local SKIN_IDS, SWATCH = {}, {}
for _, sk in ipairs(T.SKINS) do
    if sk.id ~= "custom" then
        table.insert(SKIN_IDS, sk.id)
        SWATCH[sk.id] = sk.accent and hex(sk.accent) or SAND.accent
    end
end

local function hasVp()
    local ok, v = pcall(function() return KnoxCompat and KnoxCompat.vpHas("panel") end)
    return ok and v == true
end

-- What each choice is now (the setting as it is: "Решу потом" keeps it), and what choosing does at once
local function valueOf(self, st)
    if st == "menu" then return self.place end
    if st == "mode" then return T.switch("grid.free") and "free" or "tetris" end
    if st == "search" then return T.switch("search") and "1" or "0" end
    if st == "vp" then return T.switch("vp.panel") and "1" or "0" end
    if st == "skin" then return T.skin() end
end

-- Words (once a language) --------------------------------------------------------------------------------------------
local W
local function tx(k) return getText("IGUI_KnoxFR_" .. k) end
--- "a <b>b</b>" as its plain and its bold part.
local function split(s)
    local a, b, c = string.match(s, "^(.-)<b>(.-)</b>(.*)$")
    if not a then return s, "" end
    return a, b .. c
end
local function words()
    if W then return W end
    W = {}
    W.kicker = "KNOX INVENTORY"
    W.choose, W.go, W.later, W.back, W.play, W.change = tx("Choose"), tx("Go"), tx("Later"), tx("Back"), tx("Play"), tx("Change")
    W.tagDef, W.tagAlt = tx("TagDefault"), tx("TagAlt")
    W.title, W.sub = {}, {}
    for _, st in ipairs(ORDER) do W.title[st], W.sub[st] = tx("Title_" .. st), tx("Sub_" .. st) end
    W.card = {}
    for _, st in ipairs(ORDER) do
        for _, c in ipairs(STEPS[st].cards or {}) do
            local k = c.key
            W.card[k] = {name = tx(k .. "Name"), lead = tx(k .. "Lead"), desc = tx(k .. "Desc"),
                list = {tx(k .. "List1"), tx(k .. "List2"), tx(k .. "List3"), tx(k .. "List4"), tx(k .. "List5")}}
        end
    end
    W.kLead, W.kDesc = tx("KLead"), tx("KDesc")
    W.skin = {}
    for _, id in ipairs(SKIN_IDS) do W.skin[id] = T.upper(getText("IGUI_Knox_Skin_" .. id)) end
    -- the foot: where it is changed later - the settings' own names (KnoxSettings)
    local arrow = tx("Arrow")
    local function path(...)
        local s = tx("KnoxSettings")
        for _, k in ipairs({...}) do s = s .. arrow .. k end
        return s
    end
    local q = function(k) return getText("IGUI_KnoxFR_Quote", getText(k)) end
    W.foot = {}
    W.foot.menu = {split(tx("FootMenu"))}
    -- (the settings' cards' own names - settings_v2 in the game, 2026-11-17: a page, then its card)
    W.foot.mode = {tx("ChangeLater") .. " ", path(getText("IGUI_Knox_Page_game"), q("IGUI_KnoxSC_ModeT_Name") .. " / " .. q("IGUI_KnoxSC_ModeF_Name"))}
    W.foot.search = {tx("ChangeLater") .. " ", path(getText("IGUI_Knox_Page_game"), q("IGUI_KnoxSC_Search_Name"))}
    W.foot.skin = {tx("ChangeLater") .. " ", path(getText("IGUI_Knox_Page_look"), q("IGUI_KnoxSC_Skin_Name"))}
    W.foot.vp = {tx("ChangeLater") .. " ", path(getText("IGUI_Knox_Page_game"), q("IGUI_KnoxSC_Vp_Name"))}
    W.foot.done = {tx("AllSettings") .. " ", getText("IGUI_KnoxFR_SettingsWhere", getText("IGUI_Knox_Modules_Button"))}
    W.sumCap, W.keyCap = tx("SumCap"), tx("KeyCap")
    W.sum = {}
    for _, st in ipairs(ORDER) do if st ~= "done" then W.sum[st] = tx("Sum_" .. st) end end
    W.val = {["menu:bar"] = W.card.B.name, ["menu:camp"] = W.card.C.name, ["mode:tetris"] = W.card.T.name,
        ["mode:free"] = W.card.F.name, ["search:1"] = W.card.SA.name, ["search:0"] = W.card.SB.name,
        ["vp:1"] = W.card.VA.name, ["vp:0"] = W.card.VB.name}
    W.keys = {}
    for i = 1, 8 do W.keys[i] = {tx("Key" .. i), tx("Key" .. i .. "_Do")} end
    W.prog = {}
    P.words()
    return W
end
local function stepText(i, n)
    local key = i * 100 + n
    local s = W.prog[key]
    if not s then s = getText("IGUI_KnoxFR_Step", i, n) W.prog[key] = s end
    return s
end
local VALKEY = {}
local function valKey(st, v)
    local byS = VALKEY[st]
    if not byS then byS = {} VALKEY[st] = byS end
    local s = byS[v]
    if not s then s = st .. ":" .. v byS[v] = s end
    return s
end

-- Drawing in the mockup's pixels: x * Z + OX --------------------------------------------------------------------------
local UI, OX, OY, Z = nil, 0, 0, 1
local function sx(x) return math.floor(OX + x * Z + 0.5) end
local function sy(y) return math.floor(OY + y * Z + 0.5) end
local function rect(x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    local x0, y0 = sx(x), sy(y)
    UI:drawRect(x0, y0, math.max(1, sx(x + w) - x0), math.max(1, sy(y + h) - y0), a or 1, c.r, c.g, c.b)
end
-- Settings frame thickness is measured in screen pixels (the author, 2026-12-11).
local FRAME_PX = 3
local function edge(x, y, w, h, c, a, t)
    local x0, y0 = sx(x), sy(y)
    T.tileFrame(UI, x0, y0, sx(x + w) - x0, sy(y + h) - y0, c, a, t or FRAME_PX)
end

local function divider(x, y, w, c, a)
    local x0 = sx(x)
    UI:drawRect(x0, sy(y), sx(x + w) - x0, FRAME_PX, a or 1, c.r, c.g, c.b)
end

local fonts = {head = {}, title = {}, body = {}}
local function font(weight, px)
    local style = weight >= 700 and "title" or (weight >= 600 and "head" or "body")
    local n = math.max(6, math.floor(px * Z + 0.5))
    local f = fonts[style][n]
    if f then return f end
    if T.javaFonts then
        f = n > 44 and T.makeBigFont(style, n) or T.makeFont(style, n)
    else
        f = T.gameFontUpTo(n + 2)
    end
    fonts[style][n] = f
    return f
end
--- The mockup's letter-spacing (em) as Knox's px: its semibold has 0.05 em of its own.
local function lsPx(px, weight, em)
    if not em or em <= 0 or not T.javaFonts then return 0 end
    return math.max(0, em - (weight == 600 and 0.05 or 0)) * px * Z
end
local function width(s, px, weight, em)
    if not s or s == "" then return 0 end
    local f = font(weight, px)
    return (T.measure(f, s) + lsPx(px, weight, em) * (string.len(s) - 1)) / Z
end

local BAND = {0, 0, 0, 0}
local LOPT, SOPT = {align = "left"}, {align = "left"}
--- Text in the band x, y, w?, h of the mockup's pixels, its capitals in the band's middle: from x ("left"), ending
--- at x ("right") or centred on x ("centre"). Returns its width in the mockup's pixels.
local function say(s, x, y, h, px, weight, c, a, em, align)
    if not s or s == "" then return 0 end
    local f = font(weight, px)
    local ls = lsPx(px, weight, em)
    local w = T.measure(f, s) + ls * (string.len(s) - 1)
    local x0 = OX + x * Z
    if align == "centre" then x0 = x0 - w / 2 elseif align == "right" then x0 = x0 - w end
    x0 = math.floor(x0 + 0.5)
    local y0 = sy(y)
    BAND[1], BAND[2], BAND[3], BAND[4] = x0, y0, math.ceil(w), sy(y + h) - y0
    if ls > 0 then
        SOPT.font, SOPT.ls, SOPT.a = f, ls, a or 1
        T.spaced(UI, s, BAND, c, SOPT)
    else
        LOPT.font, LOPT.a = f, a or 1
        T.label(UI, s, BAND, c, LOPT)
    end
    return w / Z
end

-- A blurred box for shadows and glows (media/ui/firstrun/shadow.png: the box at 60..196 of 256, blurred with sigma
-- 20 - a CSS blur of 40 px), in nine parts round the box x, y, w, h (screen), `k` screen pixels to one of its own
local function shadow(ui, x, y, w, h, k, c, a)
    local t = P.tex("media/ui/firstrun/shadow.png")
    if not t or a <= 0.003 then return end
    local jo = ui.javaObject
    local o, cw = 60 * k, 100 * k   -- (the corner's part: 60 outside the box, 40 inside)
    local mw, mh = w + 2 * o - 2 * cw, h + 2 * o - 2 * cw
    if mw < 0 or mh < 0 then return end
    local x0, y0 = x - o, y - o
    local xs = {x0, x0 + cw, x0 + cw + mw}
    local ys = {y0, y0 + cw, y0 + cw + mh}
    local ws = {cw, mw, cw}
    local us = {0, 100, 156}
    local uw = {100, 56, 100}
    for i = 1, 3 do
        for j = 1, 3 do
            jo:DrawSubTextureRGBA(t, us[i], us[j], uw[i], uw[j], xs[i], ys[j], ws[i], ws[j], c.r, c.g, c.b, a)
        end
    end
end

-- Layout ------------------------------------------------------------------------------------------------------------
-- (the mockup's: a window 1300 px wide with a 1 px frame; the head 22/40/20 padded; the cards' row 22/40 padded, the
-- cards 596 wide 28 apart; the foot 46 high with 21 below. Every step's cards as tall as the tallest step's)
local DW = 1302
local CARD_W, CARD_X1, CARD_X2, SOLO_W = 596, 41, 665, 1220
local DESC_LH, SUB_LH = 23.76, 25
local BOX_H = 455

--- The window's layout at the scale z: the texts wrapped, the heights. Made again when the screen changes.
local function layout(self, z)
    Z = z
    local L = {z = z}
    L.sub, L.head = {}, {}
    for _, st in ipairs(self.flow) do
        local lines = T.wrap(W.sub[st], font(500, 19), 1120 * z)
        L.sub[st] = lines
        L.head[st] = 120 + #lines * SUB_LH
    end
    L.cards, L.body = {}, {}
    local inner = 0
    for _, st in ipairs(self.flow) do
        local S = STEPS[st]
        local h = 0
        if S.cards then
            for _, c in ipairs(S.cards) do
                local wc = W.card[c.key]
                local d = T.wrap(wc.desc, font(500, 18), 542 * z)
                local body = 18 + 22 + 8 + 40 + 8 + 21.1 + 8 + math.max(2, #d) * DESC_LH + 8 + 2 + 5 * 21 + 4 * 6 + 8 + 46 + 22
                L.cards[c.key] = {desc = d, body = body}
                h = math.max(h, 3 + 400 + body)
            end
        elseif S.solo then
            local d = T.wrap(W.kDesc, font(500, 18), 1166 * z)
            -- the skins' plates, a row as wide as the card's inside
            local plates, px, py = {}, 0, 0
            for _, id in ipairs(SKIN_IDS) do
                local pw = 2 + 16 + 16 + 10 + width(W.skin[id], 17, 600, 0.08) + 0.08 * 17 * 2 + 16
                pw = math.ceil(pw)
                if px > 0 and px + pw > 1166 then px, py = 0, py + 44 + 10 end
                plates[id] = {x = px, y = py, w = pw}
                px = px + pw + 10
            end
            local ph = py + 44
            local body = 18 + 40 + 8 + 21.1 + 8 + #d * DESC_LH + 8 + 6 + ph + 10 + 8 + 46 + 22
            L.solo = {desc = d, body = body, plates = plates}
            h = 3 + 400 + body
        else
            h = 200 + 28 + BOX_H
        end
        inner = math.max(inner, h)
    end
    L.inner = math.ceil(inner)
    L.set = L.inner + 44
    return L
end
local function dlgH(L, st) return 1 + L.head[st] + 2 + L.set + 46 + 21 + 1 end

-- The window ----------------------------------------------------------------------------------------------------------
local function now() return getTimestampMs() / 1000 end

function U:new()
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local o = ISUIElement.new(self, 0, 0, sw, sh)
    o.anchorRight, o.anchorBottom = true, true
    return o
end

function U:initialise()
    ISUIElement.initialise(self)
    words()
    self.flow = {}
    for _, st in ipairs(ORDER) do
        if st ~= "vp" or hasVp() then table.insert(self.flow, st) end
    end
    local ok, pl = pcall(KnoxMenuPlace.current)
    self.place = ok and pl or "camp"
    self.skinWas, self.menuSkinWas = T.settings["skin"], T.menuSkin
    self.step = "menu"
    self.openT = now()
    self.lit = {{a = 0, b = 0, hot = false}, {a = 0, b = 0, hot = false}}
    self.btn = {later = 0, back = 0, solo = 0}
    self.pics = {
        bag = {P.newBag("tetris"), P.newBag("free")},
        search = {P.newSearch(false), P.newSearch(true)},
        vp = {P.newVp(true), P.newVp(false)},
        skin = P.newSkin(),
        fx = {P.newFx("bar"), P.newFx("camp")},
    }
    -- (T.frost keeps its cracks by the element and the size: one stand-in element for each button)
    local win = self
    local function proxy() return {drawRect = function(_, x, y, w, h, a, r, g, b) win:drawRect(x, y, w, h, a, r, g, b) end} end
    self.frostUi = {proxy(), proxy(), proxy()}
    self.hit = nil
    self.hitSkin = nil
end

function U:stepIndex(st)
    for i, s in ipairs(self.flow) do if s == st then return i end end
    return 1
end
function U:nextOf(st)
    if self.edit then return "done" end
    return self.flow[self:stepIndex(st) + 1] or "done"
end

--- One step to another (the mockup's goStep): the cards go down and away, the head's and the foot's words cross
--- over, at 0.32 s the next step's cards come up in their place.
function U:goStep(to)
    self.busy = true
    self.trans = {from = self.step, to = to, t0 = now(), swapped = false}
end

--- The place's own colours (the ice in the bar, the sand at the camp), as its scene puts them on.
local function placeLook(place)
    if place == "bar" then T.barLook(true)
    else
        T.barLook(false)
        if T.campLook then T.campLook() end
    end
end

-- what a choice does at once
function U:apply(st, v)
    if st == "menu" then
        self.place = v
        if T.on("menu") then
            self.wantPlace = v
            self.placeTry = 0
        elseif KnoxMenuPlace.current() ~= v then
            -- Keep the choice for when the player enables Knox's menu (author, 2026-12-11).
            KnoxMenuPlace.toggle()
        end
        -- (the window's own colours are the place's until a skin is chosen)
        if T.on("menu") and not self.skinChosen then placeLook(v) end
    elseif st == "mode" then
        T.settings["grid.free"] = v == "free" and "1" or "0"
    elseif st == "search" then
        T.settings["search"] = v
    elseif st == "vp" then
        T.settings["vp.panel"] = v
    end
    T.saveSettings()
end

--- A card picked: it stays lit, the other goes dark, then the next step (the mockup's pick).
function U:pick(st, v, idx)
    if self.busy then return end
    self.busy = true
    self:apply(st, v)
    self.picked = {idx = idx, t0 = now()}
    self.after = {t = now() + 0.38, to = self:nextOf(st)}
end

-- The skin (the mockup: the window repaints at once - here its colours flow over in 0.35 s, as in the settings) -----
local FROM, TO = {}, {}
for k in pairs(T.color) do FROM[k], TO[k] = {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0} end
local function snap(into)
    for k, c in pairs(T.color) do
        local o = into[k]
        if o then o.r, o.g, o.b = c.r, c.g, c.b end
    end
end
function U:wearSkin(id)
    snap(FROM)
    T.settings["skin"] = id
    -- (the sand or the ice chosen in the other place's menu: what is chosen shows, not the place's own)
    T.menuSkin = nil
    T.applySkin()
    snap(TO)
    self.skinFade = now()
    self:skinStep(0)
end
function U:skinStep(k)
    for key, c in pairs(T.color) do
        local a, b = FROM[key], TO[key]
        if a and b then c.r, c.g, c.b = a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k end
    end
end

-- Mouse -------------------------------------------------------------------------------------------------------------
local HIT = {}   -- (the frame's boxes the mouse can click: kept, filled in as drawn)
local HITN = 0
local function hitBox(id, x, y, w, h, arg)
    HITN = HITN + 1
    local b = HIT[HITN]
    if not b then b = {} HIT[HITN] = b end
    b.id, b.x, b.y, b.w, b.h, b.arg = id, sx(x), sy(y), sx(x + w) - sx(x), sy(y + h) - sy(y), arg
end
function U:hitAt(mx, my)
    for i = HITN, 1, -1 do
        local b = HIT[i]
        if mx >= b.x and mx < b.x + b.w and my >= b.y and my < b.y + b.h then return b.id, b.arg end
    end
end

function U:onMouseDown(x, y)
    self.down, self.downArg = self:hitAt(x, y)
    return true
end
function U:onMouseUp(x, y)
    local id, arg = self:hitAt(x, y)
    local was, wasArg = self.down, self.downArg
    self.down = nil
    if not id or id ~= was or arg ~= wasArg or self.closing then return true end
    self:click(id, arg)
    return true
end
function U:onMouseUpOutside() self.down = nil return true end
function U:onRightMouseDown() return true end
function U:onRightMouseUp() return true end
function U:onMouseWheel() return true end

function U:click(id, arg)
    local st = self.step
    if id == "card" then
        local c = STEPS[st].cards[arg]
        self:pick(st, c.pick, arg)
    elseif id == "skin" then
        if self.busy then return end
        self.skinChosen = true
        self:wearSkin(arg)
        T.saveSettings()
    elseif id == "solo" then
        if self.busy then return end
        self.busy = true
        self.skinChosen = true
        T.saveSettings()
        self.after = {t = now() + 0.2, to = self:nextOf("skin")}
    elseif id == "later" then
        if st == "done" then self:finish() return end
        if self.busy then return end
        if st == "skin" then
            -- (nothing chosen: the colour it had)
            self.busy = true
            self.skinChosen = nil
            T.settings["skin"] = self.skinWas
            snap(FROM)
            if T.on("menu") then placeLook(self.place) else T.applySkin() end
            snap(TO)
            self.skinFade = now()
            self:skinStep(0)
            T.saveSettings()
            self.after = {t = now() + 0.2, to = self:nextOf("skin")}
            return
        end
        local v = valueOf(self, st)
        for i, c in ipairs(STEPS[st].cards) do
            if c.pick == v then self:pick(st, v, i) return end
        end
    elseif id == "back" then
        if self.busy then return end
        if self.edit then self:goStep("done") return end
        local i = self:stepIndex(st)
        if i > 1 then self:goStep(self.flow[i - 1]) end
    elseif id == "change" then
        if self.busy then return end
        self.edit = true
        self:goStep(arg)
    end
end

--- "ИГРАТЬ": the window goes, Knox's logo is put together over the menu.
function U:finish()
    if self.closing then return end
    self.closing = now()
    T.settings["firstrun"] = "1"
    T.saveSettings()
    if KnoxFirstRunBye then KnoxFirstRunBye.start(self.place) end
end

-- Each frame --------------------------------------------------------------------------------------------------------
function U:update()
    local t = now()
    -- (the place chosen: over to it as soon as the menu can go - not while it is still swiping)
    if self.wantPlace and t >= (self.placeTry or 0) then
        self.placeTry = t + 0.5
        local ok, done = pcall(function()
            local pl = KnoxMenuPlace.current()
            if pl == self.wantPlace then return true end
            return KnoxMenuScene.goTo and KnoxMenuScene.goTo(self.wantPlace) and false
        end)
        if not ok or done then self.wantPlace = nil end
    end
    if self.after and t >= self.after.t then
        local to = self.after.to
        self.after = nil
        self:goStep(to)
    end
    local tr = self.trans
    if tr then
        local d = t - tr.t0
        if not tr.swapped and d >= 0.32 then
            tr.swapped = true
            self.step = tr.to
            self.picked = nil
            self.lit[1].a, self.lit[1].b, self.lit[2].a, self.lit[2].b = 0, 0, 0, 0
            if tr.to == "done" then self.edit = nil end
            local p = self.pics
            P.resetBag(p.bag[1]) P.resetBag(p.bag[2])
            P.resetSearch(p.search[1]) P.resetSearch(p.search[2])
            P.resetVp(p.vp[1]) P.resetVp(p.vp[2])
            self.busy = false
        end
        if d >= 0.62 then self.trans = nil end
    end
    if self.skinFade then
        local k = clamp01((t - self.skinFade) / 0.35)
        self:skinStep(k * k * (3 - 2 * k))
        if k >= 1 then
            self.skinFade = nil
            T.applySkin()
        end
    end
    if self.closing and t - self.closing >= 0.35 then F.close(true) end
end

-- the parts ---------------------------------------------------------------------------------------------------------

--- A card's body (the mockup's .body): the tag, the name, the lead, the description, the list, the button.
function U:cardBody(c, i, x, y, h, cp, kb, a, go)
    local wc = W.card[c.key]
    local Lc = self.L.cards[c.key]
    local by = y + h - 1 - Lc.body
    local bx = x + 27
    -- the tag: the default filled
    local tag = i == 1 and W.tagDef or W.tagAlt
    local tw = width(tag, 13, 600, 0.12) + 16 + 2 + 0.24 * 13
    if i == 1 then rect(bx, by + 18, tw, 22, cp.accent, a)
    else
        rect(bx, by + 18, tw, 22, cp.header, a)
        edge(bx, by + 18, tw, 22, cp.accent, a)
    end
    say(tag, bx + tw / 2, by + 18, 22, 13, 600, i == 1 and cp.ink or cp.accent, a, 0.12, "centre")
    say(wc.name, bx, by + 48, 40, 40, 700, cp.bright, a, 0.05)
    say(wc.lead, bx, by + 94, 23.1, 21, 600, cp.accent, a)
    local dy = by + 125.1
    for j, line in ipairs(Lc.desc) do say(line, bx, dy + (j - 1) * DESC_LH, DESC_LH, 18, 500, cp.text, a) end
    local ly = dy + math.max(2, #Lc.desc) * DESC_LH + 10
    for j = 1, 5 do
        local iy = ly + (j - 1) * 27
        rect(bx, iy + 7, 8, 8, cp.accent, 0.8 * a)
        say(wc.list[j], bx + 18, iy, 21, 17, 500, cp.dim, a)
    end
    -- the button: lit with the card (sand under the mouse, the dark text)
    local gy = y + h - 1 - 22 - 46
    rect(bx, gy, 542, 46, mix(M1, cp.header, cp.accent, kb), a)
    edge(bx, gy, 542, 46, cp.accent, a)
    say(go, bx + 271, gy, 46, 20, 700, mix(M2, cp.accent, cp.ink, kb), a, 0.14, "centre")
    return bx, gy, 542, 46
end

--- A card's picture.
function U:cardPic(st, c, i, x, y, w, h, z, t)
    local p = self.pics
    local x0, y0 = sx(x), sy(y)
    local w1, h1 = sx(x + w) - x0, sy(y + h) - y0
    if c.pic == "video" then
        P.video(self, c.pick, x0, y0, w1, h1, 1)
        local f = p.fx[i]
        P.fxGlow(self, f, 1)
    elseif c.pic == "bag" then
        T.clip(self, x0, y0, w1, h1)
        P.bag(self, p.bag[i], x0, y0, w1, h1, z, t, FRAME_PX)
        T.unclip(self)
    elseif c.pic == "search" then
        T.clip(self, x0, y0, w1, h1)
        P.search(self, p.search[i], x0, y0, w1, h1, z, t, FRAME_PX)
        T.unclip(self)
    elseif c.pic == "vp" then
        P.vp(self, p.vp[i], x0, y0, w1, h1, z, t)
        T.unclip(self)
    end
end

--- The two cards of a step side by side, `top` their top, `H` their height.
function U:drawCards(st, top, H, a, t, dt)
    local S = STEPS[st]
    local mx, my = getMouseX(), getMouseY()
    local pk = self.picked
    local active = st == self.step and not self.trans
    for i, c in ipairs(S.cards) do
        local x = i == 1 and CARD_X1 or CARD_X2
        local o = self.lit[i]
        -- (under the mouse, as the window stands: not while it moves)
        o.hot = active and not self.closing and mx >= sx(x) and mx < sx(x + CARD_W) and my >= sy(top) and my < sy(top + H)
        local on = (o.hot or (pk and pk.idx == i)) and 1 or 0
        o.a = on == 1 and math.min(1, o.a + dt / 0.18) or math.max(0, o.a - dt / 0.18)
        o.b = on == 1 and math.min(1, o.b + dt / 0.15) or math.max(0, o.b - dt / 0.15)
    end
    for i, c in ipairs(S.cards) do
        local x = i == 1 and CARD_X1 or CARD_X2
        local o = self.lit[i]
        local ka, kb = ease(o.a), ease(o.b)
        local y = top - 3 * ka
        local cp = c.pal or live()
        -- the hover's shadow and glow, the 1 px ring round the frame
        if ka > 0 then
            shadow(self, sx(x), sy(y + 16), sx(x + CARD_W) - sx(x), sy(y + 16 + H) - sy(y + 16), Z, BLACK, 0.55 * ka * a)
            shadow(self, sx(x), sy(y), sx(x + CARD_W) - sx(x), sy(y + H) - sy(y), Z, cp.accent, 0.12 * ka * a)
            edge(x - 1, y - 1, CARD_W + 2, H + 2, cp.accent, ka * a, 1)
        end
        rect(x, y, CARD_W, H, cp.card, a)
        local Lc = self.L.cards[c.key]
        local picH = H - 3 - Lc.body
        rect(x + 1, y + 1, CARD_W - 2, picH, cp.screen, a)
        self:cardPic(st, c, i, x + 1, y + 1, CARD_W - 2, picH, Z, t)
        if c.pic == "video" then
            P.fxStep(self.pics.fx[i], o.hot, sx(x + 1), sy(y + 1), sx(x + CARD_W - 1) - sx(x + 1), sy(y + 1 + picH) - sy(y + 1), Z, dt)
        end
        divider(x + 1, y + 1 + picH, CARD_W - 2, cp.border, a)
        edge(x, y, CARD_W, H, mix(M3, cp.border, cp.accent, ka), a)
        local gx, gy, gw, gh = self:cardBody(c, i, x, y, H, cp, kb, a, S.go == "Choose" and W.choose or W.go)
        -- the frost on the bar's button always; on every step's once the bar is the place (the author 17.11) - not on
        -- the camp's at the menu's own step, even with the bar there already (the author 17.11, in game)
        local frost = o.hot and (c.frost or (st ~= "menu" and self.place == "bar"))
        self:frost(i, gx, gy, gw, gh, frost, kb > 0.5, a)
        -- the other card darkened as one is picked
        if pk and pk.idx ~= i then
            rect(x - 1, y - 1, CARD_W + 2, H + 2, BLACK, 0.38 * ease((t - pk.t0) / 0.25) * a)
        end
        if active then hitBox("card", x, y, CARD_W, H, i) end
    end
end

function U:frost(n, x, y, w, h, hot, onPlate, a)
    if not T.frost then return end
    local was = T.frostOn
    T.frostOn = true
    -- (on the button only: its chips start a pixel outside the edge - the author 17.11, in game: "заходит за пределы")
    local x0, y0 = sx(x), sy(y)
    local w1, h1 = sx(x + w) - x0, sy(y + h) - y0
    T.clip(self, x0, y0, w1, h1)
    T.frost(self.frostUi[n], x0, y0, w1, h1, hot, a, onPlate)
    T.unclip(self)
    T.frostOn = was
end

--- The colour's step: the cupboard big in the colour, the skins' plates, the button.
function U:drawSolo(top, H, a, t, dt)
    local cp = live()
    local Ls = self.L.solo
    local x = CARD_X1
    local picH = H - 3 - Ls.body
    rect(x, top, SOLO_W, H, cp.card, a)
    edge(x, top, SOLO_W, H, cp.border, a)
    local px0, py0 = sx(x + 1), sy(top + 1)
    T.clip(self, px0, py0, sx(x + SOLO_W - 1) - px0, sy(top + 1 + picH) - py0)
    P.skin(self, self.pics.skin, px0, py0, sx(x + SOLO_W - 1) - px0, sy(top + 1 + picH) - py0, Z, t, T.skin(), false, FRAME_PX)
    T.unclip(self)
    divider(x + 1, top + 1 + picH, SOLO_W - 2, cp.border, a)
    local by = top + H - 1 - Ls.body
    local bx = x + 27
    local skin = T.skin()
    say(W.skin[skin] or "", bx, by + 18, 40, 40, 700, cp.bright, a, 0.05)
    say(W.kLead, bx, by + 64, 23.1, 21, 600, cp.accent, a)
    local dy = by + 95.1
    for j, line in ipairs(Ls.desc) do say(line, bx, dy + (j - 1) * DESC_LH, DESC_LH, 18, 500, cp.text, a) end
    local py = dy + #Ls.desc * DESC_LH + 14
    local mx, my = getMouseX(), getMouseY()
    local active = self.step == "skin" and not self.trans and not self.closing
    for _, id in ipairs(SKIN_IDS) do
        local pl = Ls.plates[id]
        local ppx, ppy = bx + pl.x, py + pl.y
        local on = id == skin
        local hot = active and mx >= sx(ppx) and mx < sx(ppx + pl.w) and my >= sy(ppy) and my < sy(ppy + 44)
        rect(ppx, ppy, pl.w, 44, cp.header, a)
        if on then edge(ppx, ppy, pl.w, 44, cp.accent, a)
        else edge(ppx, ppy, pl.w, 44, hot and cp.dim or cp.border, a) end
        rect(ppx + 1 + 17.4, ppy + 14, 16, 16, SWATCH[id], a)
        say(W.skin[id], ppx + 1 + 17.4 + 26, ppy, 44, 17, 600, (on or hot) and cp.bright or cp.text, a, 0.08)
        if active then hitBox("skin", ppx, ppy, pl.w, 44, id) end
    end
    -- the button (lit under the mouse itself: this card has no hover of its own)
    local gy = top + H - 1 - 22 - 46
    local hot = active and mx >= sx(bx) and mx < sx(bx + 1166) and my >= sy(gy) and my < sy(gy + 46)
    self.btn.solo = hot and math.min(1, self.btn.solo + dt / 0.15) or math.max(0, self.btn.solo - dt / 0.15)
    local kb = ease(self.btn.solo)
    rect(bx, gy, 1166, 46, mix(M1, cp.header, cp.accent, kb), a)
    edge(bx, gy, 1166, 46, cp.accent, a)
    say(W.choose, bx + 583, gy, 46, 20, 700, mix(M2, cp.accent, cp.ink, kb), a, 0.14, "centre")
    self:frost(3, bx, gy, 1166, 46, hot and self.place == "bar", kb > 0.5, a)
    if active then hitBox("solo", bx, gy, 1166, 46) end
end

--- The summary: the menu chosen, alive; what is chosen, each with "Изменить"; the main keys.
function U:drawDone(top, H, a, t)
    local cp = live()
    local x = CARD_X1
    local vh = H - 28 - BOX_H
    rect(x, top, SOLO_W, vh, BLACK, a)
    local vx, vy = sx(x + 1), sy(top + 1)
    P.video(self, self.place, vx, vy, sx(x + SOLO_W - 1) - vx, sy(top + vh - 1) - vy, a)
    edge(x, top, SOLO_W, vh, cp.border, a)
    local by = top + vh + 28
    local mx, my = getMouseX(), getMouseY()
    local active = self.step == "done" and not self.trans and not self.closing
    for b = 1, 2 do
        local bx = b == 1 and CARD_X1 or CARD_X2
        rect(bx, by, CARD_W, BOX_H, cp.card, a)
        edge(bx, by, CARD_W, BOX_H, cp.border, a)
        say(b == 1 and W.sumCap or W.keyCap, bx + 27, by + 23, 18, 15, 600, cp.accent, a, 0.24)
        local ry = by + 23 + 18 + 14
        local cx, cr = bx + 27, bx + CARD_W - 27
        local n = 0
        if b == 1 then
            for _, st in ipairs(self.flow) do
                if st ~= "done" then
                    if n > 0 then rect(cx, ry, cr - cx, 1, T.color.line, a) end
                    local rowY = n > 0 and ry + 1 or ry
                    say(W.sum[st], cx, rowY, 46, 18, 500, cp.dim, a)
                    -- "Изменить" at the right end, the value before it
                    local cw = width(W.change, 13, 600, 0.12) + 18 + 2 + 0.12 * 13
                    local ux = cr - cw
                    local uy = rowY + 11
                    local hot = active and mx >= sx(ux) and mx < sx(cr) and my >= sy(uy) and my < sy(uy + 24)
                    rect(ux, uy, cw, 24, cp.header, a)
                    edge(ux, uy, cw, 24, hot and cp.accent or cp.border, a)
                    say(W.change, ux + cw / 2, uy, 24, 13, 600, cp.accent, a, 0.12, "centre")
                    if active then hitBox("change", ux, uy, cw, 24, st) end
                    local vr = ux - 18
                    if st == "skin" then
                        local id = T.skin()
                        local vw = say(W.skin[id] or "", vr, rowY, 46, 19, 700, cp.bright, a, 0.06, "right")
                        rect(vr - vw - 10 - 14, rowY + 16, 14, 14, cp.accent, a)
                    else
                        say(W.val[valKey(st, valueOf(self, st))], vr, rowY, 46, 19, 700, cp.bright, a, 0.06, "right")
                    end
                    ry = rowY + 46
                    n = n + 1
                end
            end
        else
            for i = 1, 8 do
                if i > 1 then rect(cx, ry, cr - cx, 1, T.color.line, a) end
                local rowY = i > 1 and ry + 1 or ry
                local k = W.keys[i]
                local kw = math.max(112, width(k[1], 15, 600, 0.04) + 22)
                rect(cx, rowY + 9, kw, 28, cp.header, a)
                edge(cx, rowY + 9, kw, 28, T.color.tileEdge, a, 2)
                say(k[1], cx + kw / 2, rowY + 9, 28, 15, 600, cp.text, a, 0.04, "centre")
                say(k[2], cx + kw + 14, rowY, 46, 18, 500, cp.text, a)
                ry = rowY + 46
            end
        end
    end
end

--- One of the foot's buttons (the mockup's .later): its right edge at `right`. Returns its left edge.
function U:footButton(id, s, right, y, dt, back, a)
    local cp = live()
    local w = width(s, 20, 700, 0.14) + 2 + 26 * 2 + 0.14 * 20
    local x = right - w
    local mx, my = getMouseX(), getMouseY()
    local hot = not self.closing and not self.trans and mx >= sx(x) and mx < sx(right) and my >= sy(y) and my < sy(y + 46)
    self.btn[id] = hot and math.min(1, self.btn[id] + dt / 0.15) or math.max(0, self.btn[id] - dt / 0.15)
    local k = ease(self.btn[id])
    if back then
        rect(x, y, w, 46, cp.header, a)
        edge(x, y, w, 46, mix(M1, cp.border, cp.dim, k), a)
        say(s, x + w / 2, y, 46, 20, 700, mix(M2, cp.dim, cp.bright, k), a, 0.14, "centre")
    else
        rect(x, y, w, 46, mix(M1, cp.header, cp.accent, k), a)
        edge(x, y, w, 46, cp.accent, a)
        say(s, x + w / 2, y, 46, 20, 700, mix(M2, cp.accent, cp.ink, k), a, 0.14, "centre")
    end
    hitBox(id, x, y, w, 46)
    return x
end

-- The window's drawing ----------------------------------------------------------------------------------------------
function U:render()
    local t = now()
    local dt = self.lastT and math.min(0.1, math.max(0, t - self.lastT)) or 0
    self.lastT = t
    UI = self
    HITN = 0
    if knoxMenuUiSkip then knoxMenuUiSkip(true) end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if self.width ~= sw or self.height ~= sh then self:setWidth(sw) self:setHeight(sh) end
    -- the scale: the window whole on the screen, 1300 wide in 1340, the tallest step in the height
    if not self.L or self.L.sw ~= sw or self.L.sh ~= sh then
        local z = math.min(sw / 1340, sh / 1110)
        self.L = layout(self, z)
        local hmax = 0
        for _, st in ipairs(self.flow) do hmax = math.max(hmax, dlgH(self.L, st)) end
        if hmax * z > sh - 16 then self.L = layout(self, z * (sh - 16) / (hmax * z)) end
        self.L.sw, self.L.sh = sw, sh
        self.topY = nil
    end
    local L = self.L
    Z = L.z
    P.frame()
    -- the window in and out
    local winA = ease((t - self.openT) / 0.35)
    local goneY = 0
    if self.closing then
        local k = ease((t - self.closing) / 0.35)
        winA = winA * (1 - k)
        goneY = 20 * k
    end
    -- the veil over the menu: dark, darker to the corners
    self:drawRect(0, 0, sw, sh, 0.5 * winA, 0, 0, 0)
    local vig = P.tex("media/ui/firstrun/vignette.png")
    if vig then self:drawTextureScaled(vig, 0, 0, sw, sh, winA, 0, 0, 0) end
    -- the step shown and its fade
    local tr = self.trans
    local shown, setA, setDy, txtA = self.step, 1, 0, 1
    if tr then
        local d = t - tr.t0
        if not tr.swapped then
            local k = ease(d / 0.3)
            setA, setDy, txtA = 1 - k, 12 * k, 1 - clamp01(d / 0.25)
        else
            local k = ease((d - 0.32) / 0.3)
            setA, setDy, txtA = k, 12 * (1 - k), clamp01((d - 0.32) / 0.25)
        end
    end
    -- the window's place: in the middle, easing to the next step's (its head may be a line taller)
    local H = dlgH(L, shown)
    local want = math.floor((sh - H * Z) / 2 + 0.5)
    if not self.topY then self.topY, self.topFrom, self.topTo, self.topT = want, want, want, t end
    if want ~= self.topTo then self.topFrom, self.topTo, self.topT = self.topY, want, t end
    self.topY = self.topFrom + (self.topTo - self.topFrom) * ease((t - self.topT) / 0.3)
    OX = math.floor((sw - DW * Z) / 2 + 0.5)
    OY = math.floor(self.topY + goneY * Z + 0.5)
    if knoxUiPartAlpha then knoxUiPartAlpha(winA) end
    local cp = live()
    -- the window's shadow (0 30 px, a blur of 90), its body and frame
    shadow(self, OX, OY + 30 * Z, sx(DW) - OX, sy(H) - OY, 2.25 * Z, BLACK, 0.7)
    rect(0, 0, DW, H, cp.window)
    edge(0, 0, DW, H, cp.border)
    -- the head: the main colour's gradient, its moving grid, the words, the steps' cubes
    local hh = L.head[shown]
    rect(1, 1, DW - 2, hh, cp.header)
    local hg = P.tex("media/ui/firstrun/hgrad.png")
    if hg then
        local x0, y0 = sx(1), sy(1)
        local x55 = sx(1 + (DW - 2) * 0.55)
        local x1, y1 = sx(DW - 1), sy(1 + hh)
        local top = mix(M1, cp.header, cp.accent, 0.22)
        self:drawTextureScaled(hg, x0, y0, x55 - x0, y1 - y0, 1, top.r, top.g, top.b)
        local endC = mix(M2, cp.header, cp.window, 0.6)
        -- (the right part darkening: the same fade turned round)
        T.quad(self, hg, x1, y0, x55, y0, x55, y1, x1, y1, endC, winA)
    end
    P.headFx(self, sx(DW - 1 - 520), sy(1), sx(DW - 1) - sx(DW - 1 - 520), sy(1 + hh) - sy(1), Z, t, cp.header)
    divider(1, 1 + hh, DW - 2, cp.accent)
    say(W.kicker, 41, 23, 18, 15, 600, cp.accent, 1, 0.24)
    local si, sn = self:stepIndex(shown), #self.flow
    -- the steps: "ШАГ i ИЗ n", the cubes at the right
    local cubesW = sn * 9 + (sn - 1) * 4
    local cx = 1261 - cubesW
    for i = 1, sn do rect(cx + (i - 1) * 13, 23 + 4.5, 9, 9, i <= si and cp.accent or cp.border) end
    say(stepText(si, sn), cx - 12, 23, 18, 15, 600, cp.dim, 1, 0.24, "right")
    if knoxUiPartAlpha then knoxUiPartAlpha(winA * txtA) end
    say(W.title[shown], 39, 47, 48, 48, 700, cp.bright, 1, 0.04)
    for i, line in ipairs(L.sub[shown]) do say(line, 41, 101 + (i - 1) * SUB_LH, SUB_LH, 19, 500, cp.dim) end
    -- the step's cards
    local top = 1 + hh + 2 + 22
    local inner = L.inner
    if knoxUiPartAlpha then knoxUiPartAlpha(winA * setA) end
    local oy0 = OY
    OY = OY + math.floor(setDy * Z + 0.5)
    local S = STEPS[shown]
    if S.cards then self:drawCards(shown, top, inner, 1, t, dt)
    elseif S.solo then self:drawSolo(top, inner, 1, t, dt)
    else self:drawDone(top, inner, 1, t) end
    OY = oy0
    -- the foot: where it is changed later, "Назад" and "Решу потом" / "Играть"
    local fy = 1 + hh + 2 + L.set
    if knoxUiPartAlpha then knoxUiPartAlpha(winA * txtA) end
    local ft = W.foot[shown]
    say(ft[1], 41, fy, 46, 17, 500, cp.dim)
    -- (the bold part after the plain one's space: measured to the last letter's ink, the space was lost - the author
    -- 17.11, in game: "TAB стоит слишком близко")
    local fw = width(ft[1] .. "H", 17, 500) - width("H", 17, 500)
    say(ft[2], 41 + fw, fy, 46, 17, 600, cp.text)
    if knoxUiPartAlpha then knoxUiPartAlpha(winA) end
    local lx = self:footButton("later", shown == "done" and W.play or W.later, 1261, fy, dt, false, 1)
    if si > 1 then self:footButton("back", W.back, lx - 14, fy, dt, true, 1) end
    if knoxUiPartAlpha then knoxUiPartAlpha(1) end
    -- the bursts out of the menus' pictures, over everything
    P.fxDraw(self, dt, sw, sh, winA)
    if knoxMenuUiSkip then knoxMenuUiSkip(false) end
end

-- Opening and closing -----------------------------------------------------------------------------------------------

--- Is the window (or its logo) up? The menu's keys and the news wait for it.
function F.busy()
    return F.instance ~= nil or F.hiding == true or (KnoxFirstRunBye ~= nil and KnoxFirstRunBye.instance ~= nil)
end
--- Still to come (not shown yet in this install) or up now. (A menu scene that never comes holds nothing up for
--- long: 20 s.)
local sinceNoScene
function F.waits()
    if F.busy() then return true end
    if KnoxStorage.blocked["knox_settings.txt"] or T.settings["firstrun"] == "1" or not T.on("menu") or not KnoxMenuScene then return false end
    if KnoxMenuScene.instance then
        sinceNoScene = nil
        return true
    end
    sinceNoScene = sinceNoScene or getTimestampMs()
    return getTimestampMs() - sinceNoScene < 20000
end
--- Is `el` (a UI element's Java object) one of the window's?
function F.mine(el)
    local o = F.instance
    if o and o.javaObject == el then return true end
    local b = KnoxFirstRunBye and KnoxFirstRunBye.instance
    return b ~= nil and b.javaObject == el
end
function F.close(finished)
    local o = F.instance
    F.instance = nil
    if o then
        o:removeFromUIManager()
        P.releaseWindow(o)
        if T.on("menu") and KnoxMenuScene and (not finished or not KnoxFirstRunBye or not KnoxFirstRunBye.instance) then
            -- (closed some other way: the menu's items back now; the skin the place's)
            KnoxMenuScene.uiHidden = false
        end
        if o.skinChosen or o.skinFade then
            o.skinFade = nil
            T.applySkin()
        end
        -- (the place's own colours again in the menu, for those on the sand or the ice)
        if T.on("menu") and T.menuSkin == nil and o.menuSkinWas ~= nil then placeLook(o.place) end
    end
    P.fxClear()
end

local function show()
    local o = U:new()
    o:initialise()
    o:instantiate()
    o:addToUIManager()
    o:setAlwaysOnTop(true)
    F.instance = o
end

--- Hide the scene's controls before opening. Over the game's menu the wizard supplies its own veil.
function F.open()
    if not T.active or F.busy() then return end
    if not T.on("menu") then
        P.fontsReset()
        show()
        return
    end
    if not KnoxMenuScene or not KnoxMenuScene.instance then return end
    F.hiding = true
    KnoxMenuScene.uiHidden = true
end

-- the sizes the window's words need at this screen, asked of Knox's atlases early
local NEED = {{600, 15}, {700, 48}, {500, 19}, {600, 13}, {700, 40}, {600, 21}, {500, 18}, {500, 17}, {700, 20},
    {600, 17}, {700, 19}}
local function fontsReady()
    if not T.javaFonts then return T.languageOk ~= true or not T.active end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local z = math.min(sw / 1340, sh / 1110)
    local ready = true
    for _, n in ipairs(NEED) do
        local style = n[1] >= 700 and "title" or (n[1] >= 600 and "head" or "body")
        local px = math.max(10, math.floor(n[2] * z + 0.5))
        if px <= 44 and knoxFontReady(style, px) ~= true then ready = false end
    end
    return ready
end

local function readyMenu()
    if not T.active or F.busy() then return end
    local main = MainScreen.instance
    if not main or main.inGame or not main.bottomPanel or not main:getIsVisible() or not main.bottomPanel:getIsVisible() then return end
    if (KnoxMenuNewsReader and KnoxMenuNewsReader.instance) or (KnoxSettings and KnoxSettings.instance) then return end
    if (KnoxEditor and KnoxEditor.instance) or UIManager.isModalVisible() then return end
    if not T.on("menu") then return main end
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    if not scene or KnoxMenuScene.uiHidden or scene.mode ~= "idle" or scene.switchK or scene.swipeIn
        or scene.walking or scene.ctxMenu or scene.uiAway then return end
    return main, scene
end

local waitFonts, plainReadyAt
--- Each frame in the main menu: the first time, once the menu has settled, the window comes.
local function watch()
    if F.hiding then
        local scene = KnoxMenuScene and KnoxMenuScene.instance
        if not scene then
            F.hiding = nil
            KnoxMenuScene.uiHidden = false
            return
        end
        -- (the menu's items gone: the window up)
        if scene.uiOff then
            F.hiding = nil
            P.fontsReset()
            show()
        end
        return
    end
    if KnoxStorage.blocked["knox_settings.txt"] or T.settings["firstrun"] == "1" then return end
    local main, scene = readyMenu()
    if not main then plainReadyAt = nil return end
    if not scene then plainReadyAt = plainReadyAt or getTimestampMs() end
    local start = scene and scene.startMs or plainReadyAt
    -- (the menu seen a moment first)
    if not start or getTimestampMs() - start < 1500 then return end
    if not fontsReady() then
        waitFonts = waitFonts or (getTimestampMs() + 15000)
        if getTimestampMs() < waitFonts then return end
    end
    F.open()
end
Events.OnPreUIDraw.Add(watch)
T.offInGame(Events.OnPreUIDraw, watch)
Events.OnGameStart.Add(function()
    F.hiding = nil
    if F.instance then F.close(false) end
end)

-- DEV (where Zomboid/Lua/knox_dev.txt is - the author's computer): F8 in the main menu shows the window again, seen
-- or not (the author 17.11: "чтобы я мог их тестировать ... вручную вызвать")
local devFile
Events.OnKeyPressed.Add(function(key)
    if key == Keyboard.KEY_M then
        if not readyMenu() then return end
        if isKeyDown(Keyboard.KEY_LMENU) or isKeyDown(Keyboard.KEY_RMENU) or isKeyDown(Keyboard.KEY_LSHIFT)
            or isKeyDown(Keyboard.KEY_RSHIFT) or isKeyDown(Keyboard.KEY_LCONTROL) or isKeyDown(Keyboard.KEY_RCONTROL) then return end
        F.open()
        return
    end
    if key ~= Keyboard.KEY_F8 then return end
    if devFile == nil then
        local r = KnoxStorage.reader("knox_dev.txt")
        devFile = r ~= nil
        if r then r:close() end
    end
    if not devFile and not isDebugEnabled() then return end
    local main = MainScreen.instance
    if not main or main.inGame or F.busy() then return end
    F.open()
end)

--- (DEV: the file saved again in a running game - the window built anew.)
function F.knoxHotReload()
    if F.instance then
        F.instance:removeFromUIManager()
        P.releaseWindow(F.instance)
        F.instance = nil
        show()
    end
end
