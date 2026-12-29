-- The settings window in the new look (the author 2026-11-17: "добавляй настройки в игру" - the mockup
-- .claude/mockups/settings_v2/settings.html, variant A): its pages as cards in two columns, a live picture over each,
-- its name, a line in the main colour, what it does and its switch, slider or three-place switch at the foot. Here:
-- the drawing kit in the mockup's pixels (1080p) times the window's scale - the frame (KnoxSettings) draws with it
-- too - and the card pages. Approved by the author 17.11: the pages "Добыча и сумки", "Вид", "Звук", "Главное
-- меню"; the modules, the order and the controls keep their old rows inside the new frame until theirs are approved.

require "Knox/KnoxTheme"
require "Knox/KnoxFirstRunPics"

KnoxSettingsCards = KnoxSettingsCards or {}
local S = KnoxSettingsCards
local T = KnoxTheme
S.ACTION_BUTTON_H, S.ACTION_BUTTON_PAD = 34, 16

-- The kit: x * Z + OX ------------------------------------------------------------------------------------------------
local UI, OX, OY, Z = nil, 0, 0, 1
--- Draw on `ui` from now on, the mockup's (0, 0) at its ox, oy, z screen pixels to one of the mockup's.
function S.at(ui, ox, oy, z) UI, OX, OY, Z = ui, ox, oy, z end
function S.origin() return OX, OY, Z end
local function sx(x) return math.floor(OX + x * Z + 0.5) end
local function sy(y) return math.floor(OY + y * Z + 0.5) end
S.sx, S.sy = sx, sy

--- A filled box, its edges on whole pixels.
local function rect(x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    local x0, y0 = sx(x), sy(y)
    UI:drawRect(x0, y0, math.max(1, sx(x + w) - x0), math.max(1, sy(y + h) - y0), a or 1, c.r, c.g, c.b)
end
S.rect = rect
--- A frame of t screen pixels (1 px lines stay 1 px whatever the scale) round the box.
local function edge(x, y, w, h, c, a, t)
    t = t or 1
    local x0, y0 = sx(x), sy(y)
    local w1, h1 = sx(x + w) - x0, sy(y + h) - y0
    a = a or 1
    UI:drawRect(x0, y0, w1, t, a, c.r, c.g, c.b)
    UI:drawRect(x0, y0 + h1 - t, w1, t, a, c.r, c.g, c.b)
    UI:drawRect(x0, y0 + t, t, h1 - 2 * t, a, c.r, c.g, c.b)
    UI:drawRect(x0 + w1 - t, y0 + t, t, h1 - 2 * t, a, c.r, c.g, c.b)
end
S.edge = edge

-- (fonts by style and screen size: kept, T.makeFont makes a table)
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
S.font = font
--- (the game's fonts read anew: Knox's atlases came after the game's were taken)
function S.fontsReset() fonts = {head = {}, title = {}, body = {}} end
--- The mockup's letter-spacing (em) as Knox's px: its semibold has 0.05 em of its own.
local function lsPx(px, weight, em)
    if not em or em <= 0 or not T.javaFonts then return 0 end
    return math.max(0, em - (weight == 600 and 0.05 or 0)) * px * Z
end
--- A text's width in the mockup's pixels.
local function width(s, px, weight, em)
    if not s or s == "" then return 0 end
    return (T.measure(font(weight, px), s) + lsPx(px, weight, em) * (string.len(s) - 1)) / Z
end
S.width = width

local BAND = {0, 0, 0, 0}
local LOPT, SOPT = {align = "left"}, {align = "left"}
--- Text in the band y..y+h of the mockup's pixels, its capitals in the band's middle: from x ("left"), ending at x
--- ("right") or centred on x ("centre"). Returns its width in the mockup's pixels.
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
S.say = say

--- A blurred box for shadows and glows (media/ui/firstrun/shadow.png: the box at 60..196 of 256, blurred - a CSS
--- blur of 40 px), in nine parts round the box x, y, w, h (screen), `k` screen pixels to one of its own.
function S.shadow(ui, x, y, w, h, k, c, a)
    local t = KnoxFirstRunPics.tex("media/ui/firstrun/shadow.png")
    if not t or a <= 0.003 then return end
    local jo = ui.javaObject
    local o, cw = 60 * k, 100 * k
    local mw, mh = w + 2 * o - 2 * cw, h + 2 * o - 2 * cw
    if mw < 0 or mh < 0 then return end
    local x0, y0 = x - o, y - o
    local xs1, xs2, xs3 = x0, x0 + cw, x0 + cw + mw
    local ys1, ys2, ys3 = y0, y0 + cw, y0 + cw + mh
    jo:DrawSubTextureRGBA(t, 0, 0, 100, 100, xs1, ys1, cw, cw, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 100, 0, 56, 100, xs2, ys1, mw, cw, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 156, 0, 100, 100, xs3, ys1, cw, cw, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 0, 100, 100, 56, xs1, ys2, cw, mh, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 100, 100, 56, 56, xs2, ys2, mw, mh, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 156, 100, 100, 56, xs3, ys2, cw, mh, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 0, 156, 100, 100, xs1, ys3, cw, cw, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 100, 156, 56, 100, xs2, ys3, mw, cw, c.r, c.g, c.b, a)
    jo:DrawSubTextureRGBA(t, 156, 156, 100, 100, xs3, ys3, cw, cw, c.r, c.g, c.b, a)
end

-- (scratch colours: mixed into, never made anew)
function S.mix(out, a, b, k)
    out.r, out.g, out.b = a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k
    return out
end
function S.clamp01(v) return math.max(0, math.min(1, v)) end
--- The mockup's CSS "ease-in-out" (near enough).
function S.ease(k)
    return T.easeInOut(k)
end
--- A value moving to 1 (on) or 0 in `dur` seconds.
function S.toward(v, on, dt, dur)
    if on then return math.min(1, v + dt / dur) end
    return math.max(0, v - dt / dur)
end

-- The card pages ------------------------------------------------------------------------------------------------------
-- (the mockup's GAME_SET etc.: each card's setting, its words - IGUI_KnoxSC_<txt>_Name / _Lead / _Desc (_Sub: its
-- slider's name) - and its picture; "mode": the grid's two modes, a card each; vp: Viewpoint's, dimmed without it)
-- Optional pictures must not block settings if their file fails to load (2026-12-15).
pcall(require, "Knox/KnoxSettingsPics")
-- Keep the same table if DEV restores the pictures after the cards have loaded.
KnoxSettingsPics = KnoxSettingsPics or {}
local D = KnoxSettingsPics
local P = KnoxFirstRunPics

local menuSliders = {}
for _, item in ipairs(T.MENU_ITEMS) do
    table.insert(menuSliders, {key = item.key, txt = item.txt, choice = item})
end

local PAGES = {
    game = {
        {kind = "mode", key = "grid.free", opts = {{v = "0", txt = "ModeT", bag = "tetris"}, {v = "1", txt = "ModeF", bag = "free"}}},
        {kind = "slider", key = "grid.scale", txt = "GridScale", pic = "size"},
        {kind = "switch", key = "search", txt = "Search", pic = "search", sub = "search.time"},
        {kind = "switch", key = "scatter", txt = "Scatter", pic = "scatter"},
        {kind = "switch", key = "home", txt = "Home", pic = "home"},
        {kind = "choice", key = "loot.scope", txt = "Scope", pic = "loot"},
        {kind = "switch", key = "vp.panel", txt = "Vp", pic = "vp", sub = "vp.scale", subSwitch = "vp.classic", vp = true},
        -- (the health's mini-games: only with the health module, no picture, its old words)
        {kind = "switch", key = "health.games", only = "health"},
        {kind = "switch", key = "tryOn"},
    },
    -- (the page «Вид»: the skin's switch with a mark in each skin's colour, its own colour's three sliders under a line
    -- running through the hues, the opacities two to a row across both columns, the hotbar's switch and its two sliders
    -- on one row - the author 16.11: "объедини настройки хотбара в одну карту", the animations)
    look = {
        {kind = "skin", key = "skin", txt = "Skin", pic = "skin"},
        {kind = "multi", key = "skin.color", virtual = true, txt = "Custom", pic = "custom", rainbow = true, nameW = 138,
            sliders = {{key = "skin.hue", txt = "Hue"}, {key = "skin.sat", txt = "Sat"}, {key = "skin.val", txt = "Val"}}},
        {kind = "multi", key = "card.alpha", virtual = true, txt = "Alpha", pic = "alpha", hollow = true, span = true, nameW = 150,
            sliders = {{key = "look.all", txt = "All"}, {key = "look.grid", txt = "Grid"}, {key = "look.bg", txt = "Bg"},
                {key = "look.line", txt = "Line"}, {key = "look.slot", txt = "Slot"}, {key = "look.model", txt = "Model"}}},
        {kind = "animations", key = "anim", txt = "Anim", pic = "anim", span = true},
        {kind = "hotbar", key = "card.hotbar", virtual = true, txt = "Hotbar", pic = "hhide", hollow = true, sw = "hotbar.hide",
            sliders = {{key = "hotbar.alpha", txt = "HbAlpha"}, {key = "hotbar.hideTime", txt = "HbTime", unit = "UnitSec", dep = "hotbar.hide"}}},

    },
    -- (the page «Звук»: two wide cards - the author 16.11; the game's own sounds heard over the pictures)
    order = {
        {kind = "choice", key = "order.rule", txt = "OrderRule", pic = "sort"},
        {kind = "choice", key = "order.auto", txt = "OrderAuto", pic = "auto"},
        {kind = "cats", key = "card.cats", virtual = true, txt = "OrderCats", pic = "cats", span = true},
    },
    sound = {
        {kind = "multi", key = "card.sound", virtual = true, txt = "Sounds", pic = "sounds", span = true, nameW = 150,
            sliders = {{key = "search.sound", txt = "SndSearch"}, {key = "ui.sound", txt = "SndUi"}}},
        -- (the volume across the card's whole width under the switches - the author 16.11)
        {kind = "multi", key = "card.music", virtual = true, txt = "Music", pic = "music", span = true, nameW = 150,
            sliders = {{key = "musicShare", txt = "Share", switch = true}, {key = "musicHear", txt = "Hear", switch = true},
                {key = "music.others", txt = "Volume", dep = "musicHear", full = true}}},
    },
    -- (the page «Главное меню»: the news' cards as the menu draws them, the camp put back, the winter bar's quality;
    -- the camp's button and the bar's switch 34 high, on one line - the critic 16.11)
    menu = {
        {kind = "multi", key = "card.menuparts", virtual = true, txt = "MenuParts", pic = "parts", span = true,
            nameW = 150, sliders = menuSliders},
        {kind = "camp", key = "camp", virtual = true, txt = "Camp", pic = "camp", ctH = S.ACTION_BUTTON_H},
        {kind = "switch", key = "barHigh", txt = "Bar", pic = "bar", ctH = 34, tall = true},
    },
}
--- Has the page a card of this kind? (the test: the camp's)
function S.hasKind(page, kind)
    for _, sp in ipairs(PAGES[page] or {}) do if sp.kind == kind then return true end end
    return false
end
--- Is the page drawn as cards?
function S.has(page) return PAGES[page] ~= nil end
--- The settings a card page holds (the test: every setting on a page once).
function S.keysOf(page)
    local out = {}
    for _, sp in ipairs(PAGES[page] or {}) do
        if not sp.virtual then table.insert(out, sp.key) end
        if sp.kind == "animations" then
            for _, group in ipairs(T.ANIM_GROUPS) do
                for _, key in ipairs(group.keys) do table.insert(out, key) end
            end
        end
        if sp.sw then table.insert(out, sp.sw) end
        if sp.sub then table.insert(out, sp.sub) end
        if sp.subSwitch then table.insert(out, sp.subSwitch) end
        for _, x in ipairs(sp.sliders or {}) do table.insert(out, x.key) end
    end
    return out
end

local function specOf(list, key)
    for _, s in ipairs(list) do if s.key == key then return s end end
    return nil
end
local function hasVp()
    return KnoxCompat ~= nil and KnoxCompat.vpHas("panel") == true
end

-- the sizes (the mockup's CSS): two columns 565 wide 22 apart; a card's body padded 16 / 22 / 18, its parts 6 apart;
-- the name 24 bold, the line 18 semibold (1.15), the words 15 (1.32); the controls' row 26 high, 10 under the words
local COL_W, COL_GAP, SPAN_W = 565, 22, 565 * 2 + 22
local PAD_T, PAD_X, PAD_B, PART_GAP = 16, 22, 18, 6
local ANIM_ROWS_TOP, ANIM_ROW_STEP = 36, 32
local CAT_W, CAT_GAP, CAT_TOP = 470, 40, 4
local NAME_H, LEAD_LH, DESC_LH, CT_GAP, ROW_H = 24, 18 * 1.15, 15 * 1.32, 10, 26
local PAGE_T, PAGE_B = 24, 30

--- A picture's height (the mockup's PIC; the panel and the bags grow with their sliders, the picture beside each keeps
--- the row's height).
local function picH(pic)
    if pic == "sort" or pic == "auto" then return 300 end
    if pic == "cats" then return 326 end
    if pic == "parts" then return 440 end
    if pic == "anim" then return 420 end
    if pic == "bag" or pic == "skin" or pic == "custom" or pic == "music" or pic == "camp" or pic == "bar" then return 300 end
    if pic == "size" or pic == "search" then return D.sizeH() end
    if pic == "vp" then return D.vpH(true) end
    if pic == "loot" then return D.vpH() end
    if pic then return 352 end
    return 0
end

local WORDS
-- (the skin's switch as a choice of its own: T.SKINS' ids; a mark of each one's main colour)
local SKIN_CH = {key = "skin", values = {}}
local MARK = {}
local function sc(k) return getText("IGUI_KnoxSC_" .. k) end
local function words()
    if WORDS then return WORDS end
    WORDS = {on = T.upper(sc("On")), off = T.upper(sc("Off")), vp = "VIEWPOINT", new = T.upper(getText("IGUI_Knox_New")),
        server = T.upper(getText("IGUI_Knox_SetByServer")), choice = {}, value = {}, valueWas = {}}
    for _, ch in ipairs(T.CHOICES) do
        local nm = string.gsub(ch.key, "%.", "_")
        local t = {}
        for i, v in ipairs(ch.values) do
            t[i] = T.upper(string.sub(ch.key, 1, 5) == "menu." and sc("MenuMode_" .. v) or getText("IGUI_Knox_Choice_" .. nm .. "_" .. v))
        end
        WORDS.choice[ch.key] = t
    end
    -- (the skins: their names, a mark in each one's own colour on the switch)
    local names = {}
    for i, sk in ipairs(T.SKINS) do
        names[i] = T.upper(getText("IGUI_Knox_Skin_" .. sk.id))
        local pal = T.paletteOf(sk.id, {})
        MARK[i] = pal.accent
        SKIN_CH.values[i] = sk.id
    end
    WORDS.choice.skin = names
    WORDS.camp = T.upper(getText("IGUI_Knox_Camp_Reset"))
    if D.ready then D.words() end
    P.words()
    return WORDS
end

-- The layout: the cards of a page, their rows, made once a scale (the words wrapped) ------------------------------------
local LAY = {}
--- (the window opened anew, the screen or the language changed)
function S.reset()
    S.settle()
    LAY = {}
    WORDS = nil
end

local function card(sp, name, lead, desc, z, span, ctH)
    local f15, f18 = font(500, 15), font(600, 18)
    local inner = (span and SPAN_W or COL_W) - 2 - 2 * PAD_X
    if sp.kind == "cats" then inner = inner - CAT_W - CAT_GAP end
    local cd = {sp = sp, name = T.upper(name), span = span, pic = D.ready and sp.pic or nil}
    cd.lead = lead and T.wrap(lead, f18, inner * z) or nil
    cd.desc = T.wrap(desc, f15, inner * z)
    cd.ctH = ctH or ROW_H
    local textH = NAME_H + PART_GAP + (cd.lead and (#cd.lead * LEAD_LH + PART_GAP) or 0) + #cd.desc * DESC_LH
    if sp.kind == "cats" then
        local listH = (#KnoxOrder.CATS * (math.floor(T.cell * 0.55) + 2) - 2) / z
        cd.body = PAD_T + math.max(textH, CAT_TOP + listH) + PAD_B
    else
        cd.body = PAD_T + textH + PART_GAP + CT_GAP + cd.ctH + PAD_B
    end
    return cd
end

local function build(page, z)
    local L = {cards = {}, rows = {}}
    for _, sp in ipairs(PAGES[page]) do
        if sp.only == "health" and not T.on("health") then
            -- (not listed: the health module is off)
        elseif sp.kind == "mode" then
            for _, o in ipairs(sp.opts) do
                local cd = card({kind = "mode", key = sp.key, v = o.v, pic = "bag"}, sc(o.txt .. "_Name"), sc(o.txt .. "_Lead"), sc(o.txt .. "_Desc"), z)
                cd.st = P.newBag(o.bag)
                table.insert(L.cards, cd)
            end
        elseif sp.txt then
            -- (several sliders: one under another, or two to a row across both columns; their rows 26 high, 6 apart)
            -- (their places: two to a row on a wide card, one across both - "full"; the rows they take)
            local n = sp.subSwitch and 2 or 1
            if sp.kind == "multi" then
                local cols, row, col = sp.span and 2 or 1, 0, 0
                for _, x in ipairs(sp.sliders) do
                    if x.full and col > 0 then row, col = row + 1, 0 end
                    x.row, x.col = row, col
                    col = x.full and cols or col + 1
                    if col >= cols then row, col = row + 1, 0 end
                end
                n = row + (col > 0 and 1 or 0)
            end
            local cd = card(sp, sc(sp.txt .. "_Name"), sc(sp.txt .. "_Lead"), sc(sp.txt .. "_Desc"), z, sp.span, sp.ctH or (n * ROW_H + (n - 1) * 6))
            if sp.kind == "cats" then
                cd.catItem = {kind = "cats", y = 0}
            end
            if sp.kind == "animations" then
                cd.animRows, cd.animExtra, cd.animAll = {{}, {}}, 0, sc("All")
                for _, group in ipairs(T.ANIM_GROUPS) do
                    local rows = cd.animRows[group.col + 1]
                    if group.title == "Car" then cd.animPinOffset = ANIM_ROWS_TOP + #rows * ANIM_ROW_STEP end
                    table.insert(rows, {name = T.upper(sc("AnimGroup_" .. group.title))})
                    for _, key in ipairs(group.keys) do
                        table.insert(rows, {key = key, name = sc("AnimPart_" .. string.sub(key, 6))})
                    end
                    cd.animExtra = math.max(cd.animExtra, #rows * ANIM_ROW_STEP + 10)
                end
            end
            if sp.sub then cd.subName = sc(sp.txt .. "_Sub") end
            if sp.subSwitch then cd.subSwitchName = getText("IGUI_Knox_Switch_" .. sp.subSwitch) end
            if sp.sliders then
                cd.sls = {}
                for i, x in ipairs(sp.sliders) do
                    local sl = {spec = specOf(T.LOOK, x.key), name = sc(x.txt), nameW = sp.nameW, dep = x.dep, cmp = sp.kind == "hotbar",
                        choice = x.choice, switch = x.switch and x.key or nil, row = x.row, col = x.col, full = x.full}
                    if x.unit then sl.unit = sc(x.unit) end
                    -- (a squeezed one's value: as wide as its widest - the track keeps still while it changes)
                    if sl.cmp and sl.spec then
                        local u = sl.unit or sl.spec.unit
                        sl.vw = math.max(30, width(tostring(sl.spec.min) .. u, 18, 600), width(tostring(sl.spec.max) .. u, 18, 600))
                    end
                    cd.sls[i] = sl
                end
            end
            if sp.rainbow and cd.lead then
                -- (the line running through the hues: drawn a letter at a time, each letter's place measured once.
                -- A letter's place is the text up to it and with it, less the letter alone: the font's width counts
                -- the last letter's picture, not its step to the next, and a space at the end not at all - the text
                -- before the letter left gaps and lost the spaces, the author's screenshot 2026-11-17)
                cd.rain, cd.rainW = {}, 0
                for li, line in ipairs(cd.lead) do
                    local chars, xs = {}, {}
                    for i = 1, string.len(line) do
                        chars[i] = string.sub(line, i, i)
                        xs[i] = math.max(0, width(string.sub(line, 1, i), 18, 600) - width(chars[i], 18, 600))
                    end
                    cd.rain[li] = {chars = chars, xs = xs}
                    cd.rainW = math.max(cd.rainW, width(line, 18, 600))
                end
            end
            if sp.pic == "search" then cd.st = P.newSearch(true)
            elseif sp.pic == "vp" then cd.st = P.newVp(true)
            elseif sp.pic == "skin" or sp.pic == "custom" then cd.st = P.newSkin()
            else cd.st = {} end
            table.insert(L.cards, cd)
        else
            local cd = card(sp, getText("IGUI_Knox_Switch_" .. sp.key), nil, getText("IGUI_Knox_Switch_" .. sp.key .. "_Info"), z, sp.span)
            table.insert(L.cards, cd)
        end
    end
    -- the grid: two to a row, a wide one alone on its row
    local row
    for _, cd in ipairs(L.cards) do
        if cd.span or not row or #row.cards == 2 or row.span then
            row = {cards = {}, span = cd.span}
            table.insert(L.rows, row)
        end
        cd.col = #row.cards
        if cd.sp.hollow then L.hasHoles = true end
        table.insert(row.cards, cd)
        cd.spec = cd.sp.kind == "slider" and specOf(T.LOOK, cd.sp.key) or nil
        if cd.spec then cd.sl = {spec = cd.spec} end
        if cd.sp.sub then
            cd.subSpec = specOf(T.LOOK, cd.sp.sub)
            cd.subSl = {spec = cd.subSpec, name = cd.subName}
        end
        if cd.sp.kind == "choice" then cd.choice = specOf(T.CHOICES, cd.sp.key) end
        if cd.sp.kind == "skin" then cd.choice = SKIN_CH end
    end
    return L
end

local function pageLayout(page, z, win)
    local layouts = LAY
    -- The miniature uses a different scale and must keep its own card state (2026-12-11).
    if win and win.previewScale then
        win.previewCardLayouts = win.previewCardLayouts or {}
        layouts = win.previewCardLayouts
    end
    local L = layouts[page]
    if not L or L.z ~= z then
        words()
        S.at(nil, 0, 0, z)
        L = build(page, z)
        L.z = z
        layouts[page] = L
    end
    return L
end

-- Settings mockup, 2026-11-23: animate both height and opacity from the current
-- fraction for 250 ms. The master switch makes the fold immediate.
local function animFraction(cd, now)
    local goal = cd.animOpen and 1 or 0
    if cd.animAt and T.animOn() then
        local t = (now - cd.animAt) * 1000 / T.FOLD_CHEVRON_MS
        if t < 1 then return cd.animFrom + (goal - cd.animFrom) * S.ease(t) end
    end
    cd.animAt = nil
    return goal
end

--- The rows' heights now (the pictures may grow), the page's height (the mockup's pixels).
local function measureRows(L, now)
    local y = PAGE_T
    for i, row in ipairs(L.rows) do
        local h = 0
        for _, cd in ipairs(row.cards) do
            cd.picH = picH(cd.pic)
            cd.animK = cd.animExtra and animFraction(cd, now) or 0
            cd.animShown = cd.animExtra and cd.animExtra * cd.animK or 0
            h = math.max(h, 2 + (cd.pic and (cd.picH + 1) or 0) + cd.body + cd.animShown)
        end
        row.y, row.h = y, h
        y = y + h + (i < #L.rows and COL_GAP or 0)
    end
    L.h = y + PAGE_B
    return L.h
end

--- Measure once for this render. Holes, scrolling and painting use the
--- same positions; the next render still measures all moving rows (audit, 2026-12-13).
function S.measurePage(page, z, now, win)
    local L = pageLayout(page, z, win)
    return math.floor(measureRows(L, now or getTimestampMs() / 1000) * z + 0.5), L
end

function S.height(page, z, now, win)
    local h = S.measurePage(page, z, now, win)
    return h
end

-- Mouse: the boxes drawn this frame (screen, filled in, never made anew) -------------------------------------------------
local HIT, HITN, HIT_WIN, HIT_PAGE = {}, 0, nil, nil
function S.clearHits()
    HITN, HIT_WIN, HIT_PAGE = 0, nil, nil
end

-- The two drawing kits outlive the window and its embedded previews.
function S.releaseWindow(win)
    if UI == win then UI = nil end
    if HIT_WIN == win then S.clearHits() end
    P.releaseWindow(win)
end
local function hit(id, x, y, w, h, cd, arg)
    local top, bottom = sy(y), sy(y + h)
    if cd.hitTop then
        top, bottom = math.max(top, cd.hitTop), math.min(bottom, cd.hitBottom)
        if bottom <= top then return end
    end
    HITN = HITN + 1
    local b = HIT[HITN]
    if not b then b = {} HIT[HITN] = b end
    b.id, b.x, b.y, b.w, b.h, b.cd, b.arg = id, sx(x), top, sx(x + w) - sx(x), bottom - top, cd, arg
end
local function hitAt(mx, my)
    for i = HITN, 1, -1 do
        local b = HIT[i]
        if mx >= b.x and mx < b.x + b.w and my >= b.y and my < b.y + b.h then return b end
    end
    return nil
end

-- (each control's motion: the switches' knobs, the sliders' glide, the three-place switches' knobs and names)
local KNOB, GLIDE, TRI, TRIL = {}, {}, {}, {}

-- The skin's colours flow over (the author 16.11: "цвет скинов менялся плавно и с некоторым запозданием" - a quick
-- sweep through the skins flashed): a new skin waits 0.15 s - a newer one in that time waits again from where the
-- colours are - then flows over in 0.35 s; the custom colour's sliders flow in 0.12 s at once. Knox's colours are mixed
-- in place; once there, the skin is put on as ever (T.applySkin: the Java part's tooltips, the cursor).
local FADE = {from = {}, to = {}, t0 = 0, dur = 1, on = false}
local function fadeTo(delay, dur)
    if not T.animOn() then
        FADE.on = false
        T.applySkin()
        return
    end
    for k, c in pairs(T.color) do
        if type(c) == "table" and c.r then
            local f = FADE.from[k]
            if not f then f = {} FADE.from[k] = f end
            f.r, f.g, f.b = c.r, c.g, c.b
        end
    end
    T.paletteOf(T.skin(), FADE.to)
    FADE.t0, FADE.dur, FADE.on = getTimestampMs() / 1000 + delay, dur, true
end
function S.updateSkin(t)
    if not FADE.on then return end
    local k = (t - FADE.t0) / FADE.dur
    if k >= 1 or not T.animOn() then
        FADE.on = false
        T.applySkin()
        return
    end
    if k <= 0 then return end
    local e = S.ease(k)
    for key, c in pairs(T.color) do
        local f, to = FADE.from[key], FADE.to[key]
        if f and to and type(c) == "table" then
            c.r, c.g, c.b = f.r + (to.r - f.r) * e, f.g + (to.g - f.g) * e, f.b + (to.b - f.b) * e
        end
    end
    T.listEpoch = (T.listEpoch or 0) + 1   -- (the ready lists drawn with the colours of a moment ago: anew)
end
--- (the window closed mid-way: the skin put on at once)
function S.settle()
    if D.ready then D.quiet() end
    if FADE.on then
        FADE.on = false
        T.applySkin()
    end
end

--- What changing a setting does at once besides (the grids laid out anew, the loot list, the skin).
local function after(key)
    if (key == "grid.free" or key == "grid.scale") and KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:markAllDirty() end
    if key == "loot.scope" and KnoxLootPanel then KnoxLootPanel.dirty = true end
    if D.ready and (key == "search.sound" or key == "ui.sound") then D.nudge(key) end
    if key == "skin" then
        -- (picked in the menu: seen at once, the place's own skin back with the next scene - as the old row did)
        T.menuSkin = nil
        fadeTo(0.15, 0.35)
    elseif string.sub(key, 1, 5) == "skin." then
        T.settings["skin"] = "custom"
        T.menuSkin = nil
        fadeTo(0, 0.12)
    end
end
--- The chosen value of a choice (the skin's: the skin chosen).
local function chosen(ch)
    if ch.key == "skin" then return T.skinChosen() end
    return T.choice(ch.key)
end
local function serverValue(spec)
    if spec.key == "grid.scale" and KnoxNet and KnoxNet.mp() and KnoxNet.scale then return KnoxNet.scale end
    return nil
end

S.drag = nil
local function sliderAt(dr, mx)
    local spec = dr.spec
    local f = math.max(0, math.min(1, (mx - dr.x0) / math.max(1, dr.x1 - dr.x0)))
    return spec.min + math.floor(f * (spec.max - spec.min) / spec.step + 0.5) * spec.step
end
local function triAt(dr, mx)
    local n = dr.n
    local at_ = math.max(4, math.min(4 + 24 * (n - 1), (mx - dr.x0) / dr.z - 1 - 8))
    return math.floor((at_ - 4) / 24 + 0.5) + 1
end

--- A press on the page (screen, the window's own): true when a card took it.
function S.mouseDown(win, x, y)
    if win ~= HIT_WIN or win.page ~= HIT_PAGE then return false end
    local b = hitAt(x, y)
    if not b then return false end
    local cd = b.cd
    if b.id == "animFold" then
        local t = getTimestampMs() / 1000
        cd.animFrom = animFraction(cd, t)
        cd.animOpen = not cd.animOpen
        cd.animAt = T.animOn() and t or nil
        return true
    elseif b.id == "switch" then
        local key = b.arg
        T.settings[key] = T.switch(key) and "0" or "1"
        T.saveSettings()
        after(key)
        getSoundManager():playUISound("UIActivateButton")
    elseif b.id == "mode" then
        local sp = cd.sp
        T.settings[sp.key] = (T.switch(sp.key) == (sp.v == "1")) and (sp.v == "1" and "0" or "1") or sp.v
        T.saveSettings()
        after(sp.key)
        getSoundManager():playUISound("UIActivateButton")
    elseif b.id == "slider" then
        local spec = b.arg
        S.drag = {kind = "slider", spec = spec, x0 = b.x + math.floor(10 * cd.z + 0.5), x1 = b.x + b.w - math.floor(10 * cd.z + 0.5)}
        local v = sliderAt(S.drag, x)
        if tostring(v) ~= T.settings[spec.key] then
            T.settings[spec.key] = tostring(v)
            after(spec.key)
        end
    elseif b.id == "tri" then
        local ch = b.arg or cd.choice
        local n = #ch.values
        local i = math.max(1, math.min(n, math.floor((x - b.x) / math.max(1, b.w) * n) + 1))
        S.drag = {kind = "tri", ch = ch, x0 = b.x, n = n, z = cd.z}
        if chosen(ch) ~= ch.values[i] then
            T.settings[ch.key] = ch.values[i]
            T.saveSettings()
            after(ch.key)
            getSoundManager():playUISound("UIActivateButton")
        end
    elseif b.id == "camp" then
        -- (one press, as the mockup's: the keepsakes taken away, the camp as it was)
        if KnoxMenuKeep and #KnoxMenuKeep.load() > 0 then
            KnoxMenuKeep.reset()
            getSoundManager():playUISound("UIActivateButton")
        end
    elseif b.id == "tril" then
        local ch = b.arg or cd.choice
        local cur = 1
        local was = chosen(ch)
        for i, v in ipairs(ch.values) do if v == was then cur = i end end
        T.settings[ch.key] = ch.values[cur % #ch.values + 1]
        T.saveSettings()
        after(ch.key)
        getSoundManager():playUISound("UIActivateButton")
    else
        return true
    end
    return true
end

--- The mouse let go anywhere.
function S.mouseUp()
    local dr = S.drag
    S.drag = nil
    if dr and dr.kind == "slider" then T.saveSettings() end
end

--- Each frame: a slider or a three-place switch being dragged follows the mouse.
local function follow(mx)
    local dr = S.drag
    if not dr then return end
    if not isMouseButtonDown(0) then
        S.mouseUp()
        return
    end
    if dr.kind == "slider" then
        local v = tostring(sliderAt(dr, mx))
        if T.settings[dr.spec.key] ~= v then
            T.settings[dr.spec.key] = v
            after(dr.spec.key)
        end
    elseif dr.kind == "tri" then
        -- (magnetic - the author 16.11: the knob jumps to the place nearest the mouse, never stops between two)
        local v = dr.ch.values[triAt(dr, mx)]
        if chosen(dr.ch) ~= v then
            T.settings[dr.ch.key] = v
            T.saveSettings()
            after(dr.ch.key)
        end
    end
end

-- The controls ----------------------------------------------------------------------------------------------------------
local M1, M2, M3 = {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}
local CUSTOM_PAL = {}
local M_WHITE = {r = 1, g = 1, b = 1}
local CAMP_LABEL, CAMP_LABEL_OPTS = {}, {align = "centre"}
local SWITCH_FRAME, SWITCH_INSET, SWITCH_KNOB = 3, 7, 12
S.CONTROL_FRAME = SWITCH_FRAME

-- A square slider thumb and its hover outline, both aligned to screen pixels (2026-12-08).
function S.sliderKnob(ui, x, y, w, h, lit)
    local c = T.color
    if lit then
        local inset = S.CONTROL_FRAME
        T.tileFrame(ui, x - inset, y - inset, w + 2 * inset, h + 2 * inset, c.bright, 1, S.CONTROL_FRAME)
    end
    T.rect(ui, x, y, w, h, c.accent)
end

--- A switch (50 x 26, its knob sliding in 0.16 s) and its ВКЛ / ВЫКЛ, at x, y; `on` lit.
local function switchAt(cd, key, on, x, y, dt, mx, my, hot, live, alpha)
    local c = T.color
    alpha = alpha or 1
    local k = S.toward(KNOB[key] or (on and 1 or 0), on, dt, 0.16)
    KNOB[key] = k
    local e = S.ease(k)
    local over = hot and my >= sy(y) and my < sy(y + 26) and mx >= sx(x) and mx < sx(x + 50)
    local stateColor = S.mix(M1, c.bad, c.accent, e)
    local litColor = over and S.mix(M3, stateColor, c.bright, 0.35) or stateColor
    rect(x, y, 50, 26, c.cell, alpha)
    if over then rect(x, y, 50, 26, stateColor, 0.15 * alpha) end
    edge(x, y, 50, 26, litColor, alpha, SWITCH_FRAME)
    rect(x + 10, y + 10, 6, 6, c.tileEdge, alpha)
    rect(x + 34, y + 10, 6, 6, c.tileEdge, alpha)
    rect(x + SWITCH_INSET + 24 * e, y + SWITCH_INSET, SWITCH_KNOB, SWITCH_KNOB, litColor, alpha)
    say(on and WORDS.on or WORDS.off, x + 62, y, 26, 15, 700, S.mix(M2, c.badText, c.accent, e), alpha, 0.12)
    if live then hit("switch", x, y, 50, 26, cd, key) end
end

function S.moduleSwitch(key,on,x,y,dt,mx,my,hot)
    words()
    switchAt(nil,key,on,x,y,dt,mx,my,hot,false)
end

--- A slider (the mockup's .sl): `sl` its spec, its name (or none) and how it stands - the track from x (after the name)
--- to x1 less the value's room, the value at x1; dragged, it glides. Its name `nameW` wide (the sliders under one card)
--- or as long as it is; `cmp`: squeezed onto a switch's row (the hotbar's: less room round its parts).
local function drawSlider(cd, sl, x, x1, y, dt, mx, my, hot, live)
    local c = T.color
    local spec = sl.spec
    local fixed = serverValue(spec)
    local v = fixed or T.look(spec.key)
    local gapN, tl, vgap, vw = 16, 0, 16, 52
    if sl.cmp then gapN, tl, vgap, vw = 8, 14, 24, sl.vw end
    -- (a name too long for its row - a long translation - cut: the track keeps 120 px at least)
    if sl.name then
        local room = sl.nameW or (x1 - x - gapN - tl - vgap - vw - 120)
        local nw = say(T.fit(sl.name, font(500, 16), math.floor(room * Z)), x, y, 26, 16, 500, c.text)
        x = x + (sl.nameW or nw) + gapN
    end
    x = x + tl
    local tx, tw = x, x1 - vgap - vw - x
    local g = GLIDE[spec.key] or v
    g = v + (g - v) * math.exp(-dt / 0.045)
    if math.abs(g - v) < (spec.max - spec.min) * 0.001 then g = v end
    GLIDE[spec.key] = g
    local f = (g - spec.min) / (spec.max - spec.min)
    rect(tx, y + 12, tw, 3, c.line)
    rect(tx, y + 12, tw * f, 3, fixed and c.tileEdge or c.accent)
    if fixed then
        local pw = width(WORDS.server, 12, 600, 0.12) + 16
        rect(tx + (tw - pw) / 2, y + 3, pw, 20, c.window)
        edge(tx + (tw - pw) / 2, y + 3, pw, 20, c.tileEdge)
        say(WORDS.server, tx + tw / 2, y + 3, 20, 12, 600, c.dim, 1, 0.12, "centre")
    else
        local kx = tx + tw * f - 10
        local dr = S.drag
        local over = hot and not dr and mx >= sx(tx - 10) and mx < sx(tx + tw + 10) and my >= sy(y) and my < sy(y + 26)
        local px, py = sx(kx), sy(y + 3)
        local size = math.max(1, math.floor(20 * Z + 0.5))
        S.sliderKnob(UI, px, py, size, size, over or (dr and dr.spec == spec))
        if live then hit("slider", tx - 10, y, tw + 20, 26, cd, spec) end
    end
    -- (its value's text made again only when it changes)
    if WORDS.valueWas[spec.key] ~= v then
        WORDS.valueWas[spec.key] = v
        WORDS.value[spec.key] = tostring(v) .. (sl.unit or spec.unit)
    end
    local text=WORDS.value[spec.key]
    sl.roll=sl.roll or {}
    local face=font(600,18)
    local nw=T.measure(face,text)
    local ink=fixed and c.dim or c.bright
    T.rollNumber(UI,sl.roll,text,sx(x1)-nw,sy(y),nw,sy(y+26)-sy(y),ink.r,ink.g,ink.b,1,face)
end

--- A three-place switch (the mockup's .tri: 24 a place, its knob sliding in 0.16 s) and the chosen one's name beside it
--- (fading in as it changes).
local function drawTri(cd, ch, x, y, t, dt, mx, my, hot, live)
    local c = T.color
    local n = #ch.values
    local cur = 1
    local now = chosen(ch)
    for i, v in ipairs(ch.values) do if v == now then cur = i end end
    local w = 24 * (n - 1) + 26
    local p = TRI[ch.key] or (cur - 1)
    local want = cur - 1
    p = p + (want - p) * math.min(1, dt / 0.06)
    if math.abs(want - p) < 0.01 then p = want end
    TRI[ch.key] = p
    local over = hot and my >= sy(y) and my < sy(y + 26) and mx >= sx(x) and mx < sx(x + w)
    -- Visibility modes and the explicit Off choice carry their own colours (the author, 2026-12-11).
    local off = now == "hide" or now == "off"
    local stateColor = off and c.bad or now == "hover" and c.warn or c.accent
    local litColor = over and S.mix(M3, stateColor, c.bright, 0.35) or stateColor
    rect(x, y, w, 26, c.cell)
    if over then rect(x, y, w, 26, stateColor, 0.15) end
    edge(x, y, w, 26, litColor, 1, SWITCH_FRAME)
    -- Settings, 2026-11-23: every position has a mark. The skin switch keeps its palette.
    for i = 1, n do
        local mark = c.tileEdge
        if ch == SKIN_CH then
            mark = ch.values[i] == "custom" and T.paletteOf("custom", CUSTOM_PAL).accent or MARK[i]
        end
        local inset = ch == SKIN_CH and 9 or 10
        rect(x + inset + 24 * (i - 1), y + inset, 6, 6, mark)
    end
    rect(x + SWITCH_INSET + 24 * p, y + SWITCH_INSET, SWITCH_KNOB, SWITCH_KNOB, litColor)
    local tl = TRIL[ch.key]
    if not tl or tl.v ~= cur then
        tl = tl or {}
        tl.v, tl.t0 = cur, (tl.v and t or t - 1)
        TRIL[ch.key] = tl
    end
    local label = WORDS.choice[ch.key][cur]
    local lw = say(label, x + w + 12, y, 26, 15, 700, off and c.badText or stateColor, S.clamp01((t - tl.t0) / 0.25), 0.12)
    if live then
        hit("tri", x, y, w, 26, cd, ch)
        hit("tril", x + w + 12, y - 4, lw, 34, cd, ch)
    end
end

--- A small plate after a card's name: VIEWPOINT (a frame) or NEW (filled).
local function tag(s, x, y, filled)
    local c = T.color
    local w = width(s, 12, 600, 0.12) + 14 + 0.12 * 12
    if filled then rect(x, y, w, 19, c.accent)
    else edge(x, y, w, 19, c.tileEdge) end
    say(s, x + w / 2, y + 1, 18, 12, 600, filled and c.ink or c.dim, 1, 0.12, "centre")
    return w
end

-- The custom colour's line runs through the hues (the author 16.11: "чтобы надпись прояви свою индивидуальность
-- переливалась разными оттенками и цветами"; soft colours, as the skins' own): the mockup's gradient twice the line's
-- width, sliding along it once in 8 s
local function hsl(h, s_, l)
    local c = (1 - math.abs(2 * l - 1)) * s_
    local hp = (h % 360) / 60
    local x = c * (1 - math.abs(hp % 2 - 1))
    local r, g, b = 0, 0, 0
    if hp < 1 then r, g = c, x elseif hp < 2 then r, g = x, c elseif hp < 3 then g, b = c, x
    elseif hp < 4 then g, b = x, c elseif hp < 5 then r, b = x, c else r, b = c, x end
    local m = l - c / 2
    return {r = r + m, g = g + m, b = b + m}
end
local RAIN = {hsl(45, 0.62, 0.68), hsl(0, 0.62, 0.68), hsl(300, 0.50, 0.72), hsl(210, 0.62, 0.70), hsl(150, 0.52, 0.64),
    hsl(90, 0.55, 0.64), hsl(45, 0.62, 0.68)}
local RC = {r = 0, g = 0, b = 0}
local function rainbow(line, lw, x, y, t)
    local n = #RAIN - 1
    for i, ch in ipairs(line.chars) do
        local u = line.xs[i] / (2 * math.max(1, lw)) - t / 8
        u = u - math.floor(u)   -- (Kahlua's % keeps the sign of a negative number)
        local f = u * n
        local j = math.max(0, math.min(n - 1, math.floor(f)))
        S.mix(RC, RAIN[j + 1], RAIN[j + 2], f - j)
        say(ch, x + line.xs[i], y, LEAD_LH, 18, 600, RC)
    end
end

-- A card -----------------------------------------------------------------------------------------------------------------
S.CARD_FRAME = 3

local function drawPic(win, cd, x, y, w, h, z, t, dt)
    local x0, y0 = sx(x), sy(y)
    local w1, h1 = sx(x + w) - x0, sy(y + h) - y0
    if cd.pic == "vp" then
        -- The row renderer moves the stencil as it goes. Give it the card's
        -- visible area as its bound until the panel and all its rows are drawn.
        local b = win.knoxClipBound
        local bx, by, bw, bh
        if b then
            bx, by, bw, bh = b[1], b[2], b[3], b[4]
            local nx, ny = math.max(x0, bx), math.max(y0, by)
            T.clipBound(win, nx, ny, math.min(x0 + w1, bx + bw) - nx, math.min(y0 + h1, by + bh) - ny)
        else
            T.clipBound(win, x0, y0, w1, h1)
        end
        cd.st.on = T.switch("vp.panel")
        P.vp(win, cd.st, x0, y0, w1, h1, z * T.look("vp.scale") / 100, t, true)
        T.clipBound(win, bx, by, bw, bh)
        return
    end
    T.clip(win, x0, y0, w1, h1)
    local p = cd.pic
    if p == "bag" then P.bag(win, cd.st, x0, y0, w1, h1, z, t, 3)
    elseif p == "search" then
        cd.st.on = T.switch("search")
        P.search(win, cd.st, x0, y0, w1, h1, z, t, 3)
    elseif D[p] then D[p](win, cd.st, x0, y0, w1, h1, z, t, dt)
    end
    T.unclip(win)
    -- (the pictures drew with their own origin: back to the page's)
end

local FOLD_RECT, FOLD_OPTS = {}, {thickness = S.CONTROL_FRAME}
local function drawCard(win, cd, x, y, w, h, z, t, dt, mx, my, hot, ox, oy, vy0, vy1)
    local c = T.color
    local sp = cd.sp
    local vpOff = sp.vp and not hasVp()
    local live = hot and not vpOff
    local card_ = S.mix(M3, c.window, c.header, 0.5)
    local cy = y + h - 1 - PAD_B - cd.ctH - cd.animShown
    local panelY, picY = y, y
    cd.hitTop, cd.hitBottom = nil, nil
    local sticky = sp.kind == "animations" and cd.animPinOffset and cd.animOpen and cd.animShown > 0 and sy(y) < vy0
    if sticky then
        panelY = (vy0 - oy) / z
        -- Stop above the Car heading, level with the first main-menu switch (2026-12-11).
        local pinBottom = cy + math.min(cd.animPinOffset, 26 + cd.animShown) - PART_GAP
        picY = math.min(panelY, math.max(y, pinBottom - cd.picH - 2))
    end
    -- (a hollow picture: nothing under it - the window has a hole there too, the real menu or game shows through)
    if sp.hollow and cd.pic then rect(x, y + 1 + cd.picH, w, h - 1 - cd.picH, card_) else rect(x, panelY, w, y + h - panelY, card_) end
    if sp.kind == "animations" then
        local moved = cd.animMX ~= mx or cd.animMY ~= my
        cd.animMX, cd.animMY = mx, my
        if not cd.animOpen then
            cd.st.focus,cd.releaseAt = nil,nil
        elseif moved then
            local selected
            local top = math.max(vy0, sy(picY + 2 + cd.picH))
            if hot and my >= top and my < sy(y + h - 1) then
                local bx = x + 1 + PAD_X
                local cw = (w - 2 - 2 * PAD_X - 44) / 2
                for col, rows in ipairs(cd.animRows) do
                    local left = bx + (col - 1) * (cw + 44)
                    if mx >= sx(left) and mx < sx(left + cw) then
                        for i, row in ipairs(rows) do
                            local ry = cy + ANIM_ROWS_TOP + (i - 1) * ANIM_ROW_STEP
                            if my >= sy(ry) and my < sy(ry + 26) and my < sy(cy + 26 + cd.animShown) then
                                selected = row.key
                                break
                            end
                        end
                    end
                end
            end
            if selected then cd.st.focus,cd.releaseAt=selected,nil
            elseif cd.st.focus and not cd.releaseAt then cd.releaseAt=t+.18 end
        end
    end
    if cd.releaseAt and t>=cd.releaseAt then cd.st.focus,cd.releaseAt=nil,nil end
    local by = y + 1
    if cd.pic then
        -- (its sounds heard while the mouse is over the card - the mockup's)
        cd.st.hear = hot and mx >= sx(x) and mx < sx(x + w) and my >= sy(y) and my < sy(y + h)
        if sy(picY + 2 + cd.picH) > vy0 then
            if not sp.hollow then rect(x + 1, picY + 1, w - 2, cd.picH, c.screen) end
            drawPic(win, cd, x + 1, picY + 1, w - 2, cd.picH, z, t, dt)
            S.at(win, ox, oy, z)
            T.rect(win, sx(x), sy(picY + 1 + cd.picH), sx(x + w) - sx(x), S.CARD_FRAME, c.border)
        end
        by = y + 2 + cd.picH
    end
    if sticky then
        -- The picture sticks to the view. The body scrolls in the space below it.
        local top = math.max(vy0, sy(picY + 2 + cd.picH))
        local bottom = math.min(vy1, sy(y + h - 1))
        edge(x, panelY, w, math.min(y + h - panelY, (vy1 - vy0) / z), c.border, 1, S.CARD_FRAME)
        if bottom <= top then return end
        T.clip(win, sx(x + 1), top, sx(x + w - 1) - sx(x + 1), bottom - top)
        cd.hitTop, cd.hitBottom = top, bottom
        hot = hot and my >= top and my < bottom
    else
        edge(x, y, w, h, c.border, 1, S.CARD_FRAME)
    end
    local bx = x + 1 + PAD_X
    local yy = by + PAD_T
    local nw = say(cd.name, bx, yy, NAME_H, 24, 700, c.bright, 1, 0.05)
    local tx = bx + nw + 8
    if sp.vp then tx = tx + tag(WORDS.vp, tx, yy + 2, false) + 8 end
    local spec = cd.spec or (sp.kind == "switch" and specOf(T.SWITCHES, sp.key)) or cd.choice
    if spec and spec.new then tag(WORDS.new, tx, yy + 2, true) end
    yy = yy + NAME_H + PART_GAP
    if cd.rain then
        for i, line in ipairs(cd.rain) do rainbow(line, cd.rainW, bx, yy + (i - 1) * LEAD_LH, t) end
        yy = yy + #cd.lead * LEAD_LH + PART_GAP
    elseif cd.lead then
        for i, line in ipairs(cd.lead) do say(line, bx, yy + (i - 1) * LEAD_LH, LEAD_LH, 18, 600, c.accent) end
        yy = yy + #cd.lead * LEAD_LH + PART_GAP
    end
    for i, line in ipairs(cd.desc) do say(line, bx, yy + (i - 1) * DESC_LH, DESC_LH, 15, 500, c.dim) end
    -- the controls at the card's foot
    local x1 = x + w - 1 - PAD_X
    local kind = sp.kind
    if kind == "animations" then
        local on = T.switch("anim")
        say(cd.animAll, bx, cy, 26, 16, 500, c.text)
        switchAt(cd, "anim", on, bx + 182, cy, dt, mx, my, hot, live)
        local ax = x1 - 26
        local fx, fy = sx(ax), sy(cy)
        FOLD_RECT[1], FOLD_RECT[2] = fx, fy
        FOLD_RECT[3], FOLD_RECT[4] = sx(x1) - fx, sy(cy + 26) - fy
        local over = hot and mx >= fx and mx < sx(x1) and my >= fy and my < sy(cy + 26)
        rect(ax, cy, 26, 26, c.buttonBg)
        if over then rect(ax, cy, 26, 26, M_WHITE, 0.05) end
        FOLD_OPTS.turn = cd.animK
        T.iconButton(win, FOLD_RECT, cd.animK >= 0.5 and "up" or "down", over, FOLD_OPTS)
        if live then hit("animFold", ax, cy, 26, 26, cd) end
        local listTop = math.max(cd.hitTop or vy0, sy(cy + 26))
        local listBottom = math.min(cd.hitBottom or vy1, sy(cy + 26 + cd.animShown))
        if listBottom > listTop then
            local oldTop, oldBottom = cd.hitTop, cd.hitBottom
            cd.hitTop, cd.hitBottom = listTop, listBottom
            T.clip(win, sx(x + 1), listTop, sx(x + w - 1) - sx(x + 1), listBottom - listTop)
            local listHot = hot and my >= listTop and my < listBottom
            local cw = (x1 - bx - 44) / 2
            for col, rows in ipairs(cd.animRows) do
                local sx0 = bx + (col - 1) * (cw + 44)
                for i, row in ipairs(rows) do
                    local ry = cy + ANIM_ROWS_TOP + (i - 1) * ANIM_ROW_STEP
                    if sy(ry + 26) > listTop and sy(ry) < listBottom then
                        if row.key then
                            say(T.fit(row.name, font(500, 16), math.floor(178 * Z)), sx0, ry, 26, 16, 500, on and c.text or c.dim, cd.animK)
                            switchAt(cd, row.key, T.switch(row.key), sx0 + 182, ry, dt, mx, my, listHot and on,
                                live and on and cd.animOpen, cd.animK * (on and 1 or 0.4))
                        else
                            say(row.name, sx0, ry, 26, 15, 700, c.accent, cd.animK, 0.1)
                        end
                    end
                end
            end
            cd.hitTop, cd.hitBottom = oldTop, oldBottom
            T.unclip(win)
        end
    elseif kind == "switch" then
        local on = T.switch(sp.key)
        -- (a tall row - the bar's, beside the camp's button: the switch in its middle)
        switchAt(cd, sp.key, on, bx, cy + (sp.tall and 4 or 0), dt, mx, my, hot, live)
        if cd.subSl then
            -- (its slider works only with the switch on: dimmed and out of reach while off)
            if not on then T.uiPartAlpha(0.4) end
            drawSlider(cd, cd.subSl, bx + 130, x1, cy, dt, mx, my, hot, live and on)
            if not on then T.uiPartAlpha(1) end
        end
        -- Author, 2026-12-29. Turning the panel off keeps its style for next time.
        if sp.subSwitch then
            local ry = cy + ROW_H + PART_GAP
            switchAt(cd, sp.subSwitch, T.switch(sp.subSwitch), bx, ry, dt, mx, my, live and on, live and on, on and 1 or 0.4)
            say(cd.subSwitchName, bx + 130, ry, ROW_H, 16, 500, on and c.text or c.dim)
        end
    elseif kind == "mode" then
        local on = T.switch(sp.key) == (sp.v == "1")
        local dim = on and 0 or 1
        cd.modeDim = T.animOn("anim.settings") and S.toward(cd.modeDim or dim, not on, dt, 0.16) or dim
        -- Shade the preview and card body; keep the switch clear and usable (2026-12-10).
        if cd.modeDim > 0 then rect(x, y, w, h, c.screen, 0.4 * cd.modeDim) end
        switchAt(cd, sp.key .. ":" .. sp.v, on, bx, cy, dt, mx, my, hot, false)
        if live then hit("mode", bx, cy, 50, 26, cd) end
    elseif kind == "slider" then
        drawSlider(cd, cd.sl, bx, x1, cy, dt, mx, my, hot, live)
    elseif kind == "choice" or kind == "skin" then
        drawTri(cd, cd.choice, bx, cy, t, dt, mx, my, hot, live)
    elseif kind == "multi" then
        -- one under another, or two to a row (44 apart) across a wide card
        local cols = sp.span and 2 or 1
        local cw = (x1 - bx - (cols - 1) * 44) / cols
        for _, sl in ipairs(cd.sls) do
            local sx0 = bx + sl.col * (cw + 44)
            local ry = cy + sl.row * (ROW_H + 6)
            local off = sl.dep and not T.switch(sl.dep)
            if off then T.uiPartAlpha(0.4) end
            if sl.choice then
                say(T.fit(sl.name, font(500, 16), math.floor(sl.nameW * Z)), sx0, ry, 26, 16, 500, T.color.text)
                drawTri(cd, sl.choice, sx0 + sl.nameW + 16, ry, t, dt, mx, my, hot and not off, live and not off)
            elseif sl.switch then
                -- (a switch among the sliders: its name as wide as theirs, the switch where their tracks start)
                say(T.fit(sl.name, font(500, 16), math.floor(sl.nameW * Z)), sx0, ry, 26, 16, 500, T.color.text)
                switchAt(cd, sl.switch, T.switch(sl.switch), sx0 + sl.nameW + 16, ry, dt, mx, my, hot, live and not off)
            else
                drawSlider(cd, sl, sx0, sl.full and x1 or sx0 + cw, ry, dt, mx, my, hot, live and not off)
            end
            if off then T.uiPartAlpha(1) end
        end
    elseif kind == "cats" then
        cd.catItem.y = sy(by + PAD_T + CAT_TOP) - win:pageTop()
        cd.catItem.x0, cd.catItem.x1 = sx(x1 - CAT_W), sx(x1)
        win.L.cats = cd.catItem
        win:drawItem(cd.catItem, win:pageTop(), mx, my, hot, t * 1000)
    elseif kind == "camp" then
        -- the camp's button (the mockup's .cbtn: the buttons' ground, a tile-edge frame, caps 14 semibold; the main
        -- colour's frame under the mouse; nothing to take - dimmed): one press puts the camp back
        local none = not (KnoxMenuKeep and #KnoxMenuKeep.load() > 0)
        local s = WORDS.camp
        local f = font(600, 14)
        local left, _, right = T.inkBox(f, s)
        local bw = math.ceil((right - left) / Z) + 2 * S.ACTION_BUTTON_PAD
        local bh = S.ACTION_BUTTON_H
        local over = hot and not none and mx >= sx(bx) and mx < sx(bx + bw) and my >= sy(cy) and my < sy(cy + bh)
        local a = none and 0.3 or 1
        rect(bx, cy, bw, bh, c.buttonBg, a)
        if over then rect(bx, cy, bw, bh, M_WHITE, 0.05) end
        edge(bx, cy, bw, bh, over and c.accent or c.tileEdge, a, SWITCH_FRAME)
        local px, py = sx(bx), sy(cy)
        CAMP_LABEL[1], CAMP_LABEL[2], CAMP_LABEL[3], CAMP_LABEL[4] = px, py, sx(bx + bw) - px, sy(cy + bh) - py
        CAMP_LABEL_OPTS.font, CAMP_LABEL_OPTS.a = f, a
        T.label(UI, s, CAMP_LABEL, c.text, CAMP_LABEL_OPTS)
        if live and not none then hit("camp", bx, cy, bw, bh, cd) end
    elseif kind == "hotbar" then
        -- the switch where a switch always is, its two sliders squeezed right of it (the author 16.11): the first one
        -- 1.45 times the second's room, the second only with the switch on
        local on = T.switch(sp.sw)
        switchAt(cd, sp.sw, on, bx, cy, dt, mx, my, hot, live)
        local s0 = bx + 50 + 12 + 44 + 12 + 14
        local free = x1 - s0 - 12 - 14
        local w1 = free * 1.45 / 2.45
        drawSlider(cd, cd.sls[1], s0, s0 + w1, cy, dt, mx, my, hot, live)
        local dep = cd.sls[2].dep
        local off = dep and not T.switch(dep)
        if off then T.uiPartAlpha(0.4) end
        drawSlider(cd, cd.sls[2], s0 + w1 + 26, x1, cy, dt, mx, my, hot, live and not off)
        if off then T.uiPartAlpha(1) end
    end
    -- (Viewpoint's card without Viewpoint: in its place, dimmed and out of reach - the author 16.11)
    if vpOff then rect(x, y, w, h, c.window, 0.65) end
    if sticky then T.unclip(win) end
end

--- The page's cards: (ox, oy) the page's top left on the window (the mockup's padding inside), z the scale; vy0, vy1 the
--- view's top and bottom (screen); t, dt the clock (s); hot: the mouse may touch them.
function S.draw(win, page, ox, oy, z, vy0, vy1, mx, my, t, dt, hot, measured)
    local L = measured or pageLayout(page, z, win)
    if not measured then measureRows(L, t) end
    if win.previewScale then
        hot = false
    else
        HITN, HIT_WIN, HIT_PAGE = 0, not win.closing and win or nil, page
        follow(mx)
    end
    local x0 = 34
    for _, row in ipairs(L.rows) do
        local top, bottom = oy + row.y * z, oy + (row.y + row.h) * z
        if bottom > vy0 and top < vy1 then
            for _, cd in ipairs(row.cards) do
                cd.z = z
                S.at(win, ox, oy, z)
                local x = x0 + (cd.col == 1 and (COL_W + COL_GAP) or 0)
                drawCard(win, cd, x, row.y, cd.span and SPAN_W or COL_W, row.h, z, t, dt, mx, my, hot and not S.drag, ox, oy, vy0, vy1)
            end
        end
    end
end

--- The hollow pictures' boxes on the window (its own pixels, within the view vy0..vy1): `out` filled with {x, y, w, h}
--- from its first, the count returned. (The author 17.11: the opacity's pictures are holes in the window - what is
--- behind it, the main menu or the game, shows through them; the menu's recording was only the mockup's stand-in.)
function S.holes(win, page, ox, oy, z, vy0, vy1, out, now, measured)
    local n, coverage = 0, 0
    if not PAGES[page] then return 0, 0 end
    local L = measured or pageLayout(page, z, win)
    if not measured then measureRows(L, now or getTimestampMs() / 1000) end
    S.at(win, ox, oy, z)
    if not L.hasHoles then return 0, 0 end
    for _, row in ipairs(L.rows) do
        for _, cd in ipairs(row.cards) do
            if cd.sp.hollow and cd.picH then
                local x = 34 + (cd.col == 1 and (COL_W + COL_GAP) or 0)
                local w = cd.span and SPAN_W or COL_W
                local x0, y0 = sx(x + 1), sy(row.y + 1)
                local x1, y1 = sx(x + w - 1), sy(row.y + 1 + cd.picH)
                local height = math.min(y1 - y0, vy1 - vy0)
                y0, y1 = math.max(y0, vy0), math.min(y1, vy1)
                if y1 > y0 and x1 > x0 then
                    coverage = math.min(1, coverage + (y1 - y0) / height)
                    n = n + 1
                    local b = out[n]
                    if not b then b = {} out[n] = b end
                    b[1], b[2], b[3], b[4] = x0, y0, x1 - x0, y1 - y0
                end
            end
        end
    end
    return n, coverage
end

--- Each frame of the window, whatever its page: a picture's sound no longer drawn (another page, scrolled away) stops.
function S.frameDone(win) if D.ready then D.tick(win) end end

--- The fonts the cards write in at the scale z, asked of Knox's atlases early (read in the background).
function S.warm(z)
    if not knoxFontReady or not T.javaFonts then return end
    for _, f in ipairs({{"head", 15}, {"title", 44}, {"title", 18}, {"body", 17}, {"title", 20}, {"title", 24}, {"head", 18},
            {"body", 15}, {"title", 15}, {"body", 16}, {"head", 12}, {"head", 14}, {"body", 14}, {"title", 40}}) do
        knoxFontReady(f[1], math.max(10, math.min(44, math.floor(f[2] * z + 0.5))))
    end
end

--- (the offline test: the box drawn last frame for a control - "switch" by its setting, "slider" by its spec's key,
--- "tri" / "mode" by the card's setting and value)
function S.boxOf(id, key, v)
    for i = 1, HITN do
        local b = HIT[i]
        if b.id == id then
            local k = (id == "switch" and b.arg) or ((id == "slider" or id == "tri" or id == "tril") and b.arg and b.arg.key) or (b.cd and b.cd.sp.key)
            if k == key and (v == nil or (b.cd and b.cd.sp.v == v)) then return b end
        end
    end
    return nil
end
