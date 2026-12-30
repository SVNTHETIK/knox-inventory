-- The first run window's live pictures (KnoxFirstRun; the author 2026-11-17: "в игру ... максимально схоже с тем, что у
-- нас сделано в макете" - .claude/mockups/first_run, variant A). Each is the mockup's canvas drawing, 1:1, on the
-- window: the mockup's pixels (1080p) times the window's scale, the game's own tiles, icons, fonts and count plates.
--   bag     the school bag packed by itself - Tetris (a thing turned to fit, the shotgun with no room) or No Limit
--           (the grid grows, Compact lights up, the rifle too heavy)
--   search  a kitchen cupboard opened in the loot column: all at once, or searched thing by thing
--   skin    the same cupboard, big, in the colour being chosen
--   vp      Knox's crosshair panel finding the cupboard's things, the wheel going down them; or the crosshair alone
--   video   the menus' recordings (media/videos/knox_menu_*.bik, as the game's own mode videos), cut to fill
--   headFx  the head's drifting grid of tiles
--   fx      the menu cards' light and their burst (sparks off the camp's fire, snow out of the bar's windows)
-- Drawn from the window's render: no tables, strings or fonts made per frame (all kept, by number).

require "Knox/KnoxTheme"
if not KnoxCrosshairLook then require "Knox/KnoxCrosshairLook" end

KnoxFirstRunPics = KnoxFirstRunPics or {}
local P = KnoxFirstRunPics
local T = KnoxTheme

-- The drawing: the picture's own pixels (the mockup's) to the screen - x * K + OX ------------------------------------
local UI, OX, OY, K = nil, 0, 0, 1

-- The last destination can be a whole closed settings window (audit, 2026-12-13).
function P.releaseWindow(win)
    if UI == win then UI = nil end
end

local function at(ui, ox, oy, k) UI, OX, OY, K = ui, ox, oy, k end
local function sx(x) return math.floor(OX + x * K + 0.5) end
local function sy(y) return math.floor(OY + y * K + 0.5) end

--- A filled box, its edges on whole pixels (a line of one picture pixel stays one screen pixel at least).
-- Author, 2026-12-30. Avoid four Lua calls per rectangle in the pictures.
local floor = math.floor
local function box(x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    local x0, y0 = floor(OX + x * K + 0.5), floor(OY + y * K + 0.5)
    local w1 = floor(OX + (x + w) * K + 0.5) - x0
    local h1 = floor(OY + (y + h) * K + 0.5) - y0
    UI:drawRect(x0, y0, w1 < 1 and 1 or w1, h1 < 1 and 1 or h1, a or 1, c.r, c.g, c.b)
end
local function frame(x, y, w, h, c, t, a)
    box(x, y, w, t, c, a)
    box(x, y + h - t, w, t, c, a)
    box(x, y + t, t, h - 2 * t, c, a)
    box(x + w - t, y + t, t, h - 2 * t, c, a)
end

local function frameScreen(x, y, w, h, c, t, a)
    local x0, y0 = sx(x), sy(y)
    T.tileFrame(UI, x0, y0, sx(x + w) - x0, sy(y + h) - y0, c, a, t)
end

local function hex(s)
    return {r = tonumber(s:sub(2, 3), 16) / 255, g = tonumber(s:sub(4, 5), 16) / 255, b = tonumber(s:sub(6, 7), 16) / 255}
end
local SCREEN0 = hex("#0b0c0c")      -- (the bag's picture: the mockup's own backdrop)
local WHITE = {r = 1, g = 1, b = 1}
local OK, BAD = hex("#6ca050"), hex("#be463c")
local GOOD, WARN = hex("#9fb36a"), hex("#c9a24a")

local function clamp01(v) return math.max(0, math.min(1, v)) end
local function ease(p) p = clamp01(p) return 1 - (1 - p) ^ 3 end

-- (scratch colours: mixed into, never made anew)
local MIX1, MIX2, MIX3 = {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}, {r = 0, g = 0, b = 0}
local function mix(out, a, b, k)
    out.r, out.g, out.b = a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k
    return out
end

-- Fonts by style and size (kept: T.makeFont makes a table) ---------------------------------------------------------
local fonts = {head = {}, title = {}, body = {}}
local function font(style, px)
    local n = math.max(6, math.floor(px + 0.5))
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
function P.fontsReset() fonts = {head = {}, title = {}, body = {}} end

-- (the mockup's weights: 700 bold, 600 semibold, 500 medium)
local function styleOf(weight) return weight >= 700 and "title" or (weight >= 600 and "head" or "body") end

local BAND = {0, 0, 0, 0}
local LOPT = {align = "left"}
local SOPT = {align = "left"}
--- Text in the picture's pixels: from x (or ending there, or centred on it), its capitals' middle at cy. Returns its
--- width in the picture's pixels.
local function txt(s, x, cy, px, weight, c, align, a, ls)
    if not s or s == "" then return 0 end
    local f = font(styleOf(weight), px * K)
    local w = T.measure(f, s)
    if ls and ls > 0 then w = w + ls * K * (string.len(s) - 1) end
    local x0 = sx(x)
    if align == "centre" then x0 = math.floor(OX + x * K - w / 2 + 0.5)
    elseif align == "right" then x0 = math.floor(OX + x * K - w + 0.5) end
    local h = math.max(4, math.floor(px * K * 1.4))
    BAND[1], BAND[2], BAND[3], BAND[4] = x0, math.floor(OY + cy * K - h / 2 + 0.5), math.ceil(w), h
    if ls and ls > 0 then
        SOPT.font, SOPT.ls, SOPT.a = f, ls * K, a or 1
        T.spaced(UI, s, BAND, c, SOPT)
    else
        LOPT.font, LOPT.a = f, a or 1
        T.label(UI, s, BAND, c, LOPT)
    end
    return w / K
end
local function measure(s, px, weight, ls)
    local w = T.measure(font(styleOf(weight), px * K), s)
    if ls and ls > 0 then w = w + ls * K * (string.len(s) - 1) end
    return w / K
end

-- Textures -----------------------------------------------------------------------------------------------------------
local TEX = {}
local function tex(path)
    local t = TEX[path]
    if t == nil then
        t = T.readyTex(path)
        if not t then return nil end
        TEX[path] = t
    end
    return t
end
P.tex = tex

-- Author, 2026-12-30. Both windows use the same nine slices.
-- The middle row uses the inner height even for a wide, short box.
--- A blurred box for shadows and glows (media/ui/firstrun/shadow.png: the box at 60..196 of 256, blurred - a CSS
--- blur of 40 px), in nine parts round the box x, y, w, h (screen), `k` screen pixels to one of its own.
function P.shadow(ui, x, y, w, h, k, c, a)
    local t = P.tex("media/ui/firstrun/shadow.png")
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

local ICON = {}
local function iconTex(name)
    if type(name) ~= "string" then return name end
    local t = ICON[name]
    if t == nil then
        t = getTexture(name) or false
        ICON[name] = t
    end
    return t or nil
end

--- A thing's picture in the box px, py, pw, ph: `frac` of its short side, `up` picture pixels higher, alpha a.
local function icon(name, px, py, pw, ph, frac, up, a)
    local t = iconTex(name)
    if not t then return end
    local side = math.floor(math.min(pw, ph) * K * frac)
    if side < 1 then return end
    local x = math.floor(OX + px * K + (pw * K - side) / 2 + 0.5)
    local y = math.floor(OY + py * K + (ph * K - side) / 2 - up * K + 0.5)
    UI:drawTextureScaledAspect(t, x, y, side, side, a, 1, 1, 1)
end

--- A number as text, kept (a count changing every frame made a string each time).
local NUM = {}
local function num(n)
    local s = NUM[n]
    if not s then s = tostring(n) NUM[n] = s end
    return s
end

-- A tile as the game draws it (KnoxTiles): the cell, the category's glow, the picture, the 2 px frame, the count ------
local CS, SH, GT = 48, 26, 2

local function tile(gx, gy, t, a, jx, jy, hovered)
    a = a or 1
    local px, py, pw, ph = gx + 1, gy + 1, t.w * CS - 1, t.h * CS - 1
    local x0, y0 = sx(px), sy(py)
    local w1, h1 = sx(px + pw) - x0, sy(py + ph) - y0
    T.tileFill(UI, x0, y0, w1, h1, nil, T.category[t.cat] or T.category.misc, a)
    local edge = hovered and T.color.tileHover or T.color.tileFrame
    if hovered then UI:drawRect(x0, y0, w1, h1, 0.06 * a, 1, 1, 1) end
    icon(t.icon, px + (jx or 0), py + (jy or 0), pw, ph, 0.85, t.n > 0 and math.max(2, math.floor(CS * 3 / 48 + 0.5)) or 0, a)
    T.tileFrame(UI, x0, y0, w1, h1, edge, a)
    if t.n > 0 then T.tileCount(UI, x0, y0, w1, h1, num(t.n), nil, T.color.bright, edge, a) end
end

--- The thing in the hand (T.dragTile): the tile at 0.85, a 1 px frame in the main colour, the picture 0.72 at 0.9.
local function heldTile(x, y, pw, ph, t, m)
    m = m or 1
    local px, py = x + 1, y + 1
    local x0, y0 = sx(px), sy(py)
    local w1, h1 = sx(px + pw) - x0, sy(py + ph) - y0
    T.tileFill(UI, x0, y0, w1, h1, nil, T.category[t.cat] or T.category.misc, 0.85 * m)
    UI:drawRectBorder(x0, y0, w1, h1, m, T.color.accent.r, T.color.accent.g, T.color.accent.b)
    icon(t.icon, px, py, pw, ph, 0.72, 0, 0.9 * m)
end

-- Snap the perimeter, then add a screen-pixel frame so compartments match at fractional scales.
local function gridFrame(x, y, w, h, framePx)
    local x0, y0 = sx(x), sy(y)
    local pad = framePx - 1
    T.tileFrame(UI, x0 - pad, y0 - pad,
        sx(x + w) - x0 + 1 + 2 * pad, sy(y + h) - y0 + 1 + 2 * pad, T.color.border, 1, framePx)
end

--- A part of grid: the cells, their lines, (Tetris) the compartment's own frame.
local EDGE55 = 0.55
local function cells(x, y, w, h, framed, framePx)
    local c = T.color
    box(x, y, w * CS, h, c.cell)
    -- Snap the common endpoints only once for all lines of a compartment.
    local left, top, line = sx(x), sy(y), c.line
    local height = math.max(1, sy(y + (h + 1)) - top)
    local width = math.max(1, sx(x + (w * CS + 1)) - left)
    for i = 0, w do
        local u = x + i * CS
        local px = sx(u)
        UI:drawRect(px, top, math.max(1, sx(u + 1) - px), height, 1, line.r, line.g, line.b)
    end
    local j = 0
    while j * CS <= h do
        local v = y + j * CS
        local py = sy(v)
        UI:drawRect(left, py, width, math.max(1, sy(v + 1) - py), 1, line.r, line.g, line.b)
        j = j + 1
    end
    if framePx then
        gridFrame(x, y, w * CS, h, framePx)
    elseif framed then
        frame(x - 1, y - 1, w * CS + 3, h + 3, c.tileEdge, 1, EDGE55)
    end
end

--- Draw the inventory's actual header icons in the preview's snapped button rect (2026-12-08).
local HEAD_BUTTON = {}
local function headerButtonPx(bx, by, side, kind, c, edge)
    HEAD_BUTTON[1], HEAD_BUTTON[2], HEAD_BUTTON[3], HEAD_BUTTON[4] = bx, by, side, side
    if kind == "down" then
        T.iconButton(UI, HEAD_BUTTON, kind, edge == T.color.accent)
    else
        T.border(UI, bx, by, side, side, edge)
        if KnoxLootPanel and KnoxLootPanel.drawIcon then
            KnoxLootPanel.drawIcon(UI, HEAD_BUTTON, kind, c)
        end
    end
end

local function hbutton(x, y, s, kind, c, edge)
    local side = math.floor(s * K + 0.5)
    local half = math.floor(side / 2)
    headerButtonPx(sx(x + s / 2) - half, sy(y + s / 2) - half, side, kind, c, edge)
end

-- The school bag (Bag_Schoolbag: 15 capacity, 30 cells; Tetris: the family "school" "1x2 4x5 1x2 / 3x2"; No Limit:
-- one plain grid 8 cells wide) --------------------------------------------------------------------------------------
local HW = 8 * CS + 1
local GAPC = math.max(4, math.floor(CS * 0.2 + 0.5))
local ZR = 2
local CAP, CELLS, FCOLS = 15, 30, 8
local FROWS = math.ceil(CELLS / FCOLS)
local ALICE = (function()
    local rows = {{{1, 2}, {4, 5}, {1, 2}}, {{3, 2}}}
    local names = {{"l", "main", "r"}, {"front"}}
    local parts, rw, W = {}, {}, 0
    for i, r in ipairs(rows) do
        local s = 0
        for _, p in ipairs(r) do s = s + p[1] * CS end
        rw[i] = s + GAPC * (#r - 1)
        W = math.max(W, rw[i])
    end
    local y = 0
    for i, r in ipairs(rows) do
        local x = math.floor((W - rw[i]) / 2)
        local rh = 0
        for _, p in ipairs(r) do rh = math.max(rh, p[2] * CS) end
        for j, p in ipairs(r) do
            parts[names[i][j]] = {x = x, y = y + math.floor((rh - p[2] * CS) / 2), w = p[1], h = p[2]}
            x = x + p[1] * CS + GAPC
        end
        y = y + rh + GAPC
    end
    return {W = W, H = y - GAPC, parts = parts, order = {"l", "main", "r", "front"}}
end)()

-- the things: picture, category, size as lying (KnoxFootprintData, item_defaults.txt), kg, count; where each lies -
-- Tetris {compartment, x, y}, No Limit {x, y}
local function I(icon_, cat, w, h, kg, n, tp, fp) return {icon = icon_, cat = cat, w = w, h = h, kg = kg, n = n, tp = tp, fp = fp} end
local ITEMS = {
    rifle = I("Item_RifleHunting", "wpn", 2, 4, 3.0, 0, {"main", 0, 0}, {0, 0}),
    aid = I("Item_FirstAid", "med", 2, 2, 1.0, 0, {"main", 2, 0}, {2, 0}),
    hammer = I("Item_Hammer", "tool", 1, 2, 1.0, 0, {"main", 2, 2}, {2, 2}),
    ham = I("Item_Ham", "food", 1, 2, 1.0, 0, {"main", 3, 2}, {3, 2}),
    pills = I("Item_Pills", "med", 1, 1, 0.1, 0, {"main", 0, 4}, {5, 0}),
    band = I("Item_Bandage", "med", 1, 1, 0.2, 4, {"main", 1, 4}, {6, 0}),
    beans = I("Item_Beans", "food", 1, 1, 0.4, 0, {"main", 2, 4}, {7, 0}),
    screw = I("Item_Screwdriver", "tool", 1, 1, 0.3, 0, {"main", 3, 4}, {5, 1}),
    water = I("Item_WaterBottle", "food", 1, 2, 1.2, 0, {"l", 0, 0}, {4, 0}),
    torch = I("Item_Flashlight", "tool", 1, 2, 0.6, 0, {"r", 0, 0}, {4, 2}),
    ammo9 = I("Item_PistolAmmo", "ammo", 1, 1, 0.4, 38, {"front", 0, 0}, {6, 1}),
    shells = I("Item_ShotgunAmmo", "ammo", 1, 1, 0.5, 12, {"front", 1, 0}, {7, 1}),
    clip = I("Item_BerettaClip", "ammo", 1, 1, 0.3, 0, {"front", 2, 0}, {5, 2}),
    batt = I("Item_Battery", "tool", 1, 1, 0.3, 6, {"front", 0, 1}, {6, 2}),
    lighter = I("Item_Lighter", "misc", 1, 1, 0.1, 0, {"front", 1, 1}, {7, 2}),
    match = I("Item_Matches", "misc", 1, 1, 0.1, 0, {"front", 2, 1}, {5, 3}),
    shotgun = I("Item_Firearm_PumpShotgun", "wpn", 2, 4, 4.0, 0, {"main", 2, 1}, {0, 4}),
    cheese = I("Item_Cheese", "food", 1, 1, 0.3, 0, nil, {2, 4}),
    ar = I("Item_AssaultRifle", "wpn", 2, 4, 3.6, 0, nil, {3, 4}),
}
local START = {"rifle", "aid", "hammer", "ham", "pills", "band", "beans", "clip", "lighter", "match"}
local PUT = {"water", "torch", "screw", "ammo9", "shells", "batt"}

local STEP, MOVE, HOVER, DROP = 0.62, 0.32, 0.16, 0.12
local WAIT_RED, TURN, WAIT_OK = 0.5, 0.13, 0.22
local TURN_LEN = MOVE + WAIT_RED + TURN + WAIT_OK + DROP

--- Each step puts one thing; Tetris ends on the shotgun with no room, No Limit takes the shotgun (the grid grows) and
--- the cheese, and ends on the rifle that is too heavy.
local function script(mode)
    local s, t = {}, 0.5
    for _, k in ipairs(PUT) do
        local turn = mode == "tetris" and k == "torch"
        table.insert(s, {k = k, t = t, turn = turn})
        t = t + (turn and (TURN_LEN + 0.15) or STEP)
    end
    if mode == "tetris" then
        table.insert(s, {k = "shotgun", t = t, fail = "noRoom"})
        t = t + 2.3
    else
        table.insert(s, {k = "shotgun", t = t})
        t = t + STEP + 0.35
        table.insert(s, {k = "cheese", t = t})
        t = t + STEP + 0.12
        table.insert(s, {k = "ar", t = t, fail = "heavy"})
        t = t + 2.3
    end
    return {steps = s, ["end"] = t + 1.6}
end
local SCRIPTS = {tetris = script("tetris"), free = script("free")}

local function atOf(mode, it)
    if mode == "free" then return it.fp[1] * CS, it.fp[2] * CS end
    local p = ALICE.parts[it.tp[1]]
    return p.x + it.tp[2] * CS, p.y + it.tp[3] * CS
end

-- the words (made once a language: the window calls P.words)
local W = {}
function P.words()
    W.bag = T.upper(getText("IGUI_Knox_VPDemo_Backpack"))
    W.noRoom = getText("IGUI_Knox_NoRoom")
    W.heavy = getText("IGUI_Knox_NewsHeavy")
    W.kg = getText("IGUI_Knox_Kg")
    W.counter = getText("IGUI_ContainerTitle_counter")
    W.fridge = getText("IGUI_ContainerTitle_fridge")
    W.floor = getText("IGUI_ContainerTitle_floor")
    W.counterCaps = T.upper(W.counter)
    W.vpOff = getText("IGUI_KnoxFR_VPOff")
    W.searching = getText("IGUI_Knox_VPScan")
    W.classicScan = getText("IGUI_Knox_VPSearching")
    W.open, W.place = getText("IGUI_Knox_VPOpen"), getText("IGUI_Knox_VPPlace")
    W.classicHead = {}
    W.inspect = getText("IGUI_Knox_VPInspect")
    W.take, W.takeAll = getText("IGUI_Knox_VPTake"), getText("IGUI_Knox_VPTakeAll")
    W.useItem = getText("IGUI_Knox_MenuUse")
    W.drink, W.hands = getText("IGUI_Knox_VPUseDrink"), getText("IGUI_Knox_VPUseHands")
    W.thing1, W.thing2, W.thing5 = getText("IGUI_Knox_VPThing1"), getText("IGUI_Knox_VPThing2"), getText("IGUI_Knox_VPThing5")
    W.plural = getText("IGUI_Knox_VPPlural")
    W.meter = {}
    W.found = {}
    W.vpHead = {}
    W.kgTxt = {}
    W.vpNames = nil
end

--- "4.3/15 кг", kept by its weight.
local function meterText(kg)
    local key = math.floor(kg * 10 + 0.5)
    local s = W.meter[key]
    if not s then
        s = tostring(key / 10) .. "/" .. CAP .. " " .. W.kg
        W.meter[key] = s
    end
    return s
end
local USED = {}
local function usedText(n)
    local s = USED[n]
    if not s then s = n .. "/" .. CELLS USED[n] = s end
    return s
end

-- one meter (KnoxInventoryPanel): the text ending at `right`, 6 px, n cubes; returns its left edge
local function meter(right, y, frac, text, c, n, draw)
    local tw = measure(text, 15, 500)
    local cu, gap = math.max(5, math.floor(SH * 0.22)), 2
    local w = n * cu + (n - 1) * gap
    local x = right - tw - 6 - w
    if not draw then return x end
    txt(text, right, y + SH / 2, 15, 500, T.color.dim, "right")
    local lit = frac > 0 and math.max(1, math.min(n, math.ceil(frac * n - 1e-6))) or 0
    local cy = y + math.floor((SH - cu) / 2)
    for i = 0, n - 1 do box(x + i * (cu + gap), cy, cu, cu, i < lit and c or T.color.border) end
    return x
end
local function meters(mode, right, y, kg, used, n, draw)
    local f = kg / CAP
    local c = f > 1 and BAD or (f >= 0.8 and WARN or GOOD)
    local x = meter(right, y, f, meterText(kg), c, n, draw)
    if mode == "free" then return x end
    return meter(x - 12, y, used / CELLS, usedText(used), T.color.accent, n, draw)
end

--- The reason plate by the thing in hand (drop_reason).
local function reasonPlate(s, cx, cy, c)
    local w, h = math.floor(measure(s, 15, 500) + 0.5) + 16, 24
    local x, y = math.floor(cx - w / 2 + 0.5), math.floor(cy - h / 2 + 0.5)
    box(x, y, w, h, T.color.header)
    frame(x, y, w, h, c, 1)
    txt(s, x + w / 2, cy, 15, 500, c, "centre")
end

--- The free grid's zone below its rows: stripes (KnoxGridView: knoxHatchStripes), a line in the main colour on top.
local function hatch(x, y, w, h)
    local stripes = knoxHatchStripes and knoxHatchStripes(math.max(1, sx(x + w) - sx(x)), math.max(1, sy(y + h) - sy(y)),
        math.max(2, math.floor(11 * K + 0.5)), math.max(1, math.floor(2.6 * K + 0.5)))
    if stripes then
        local a = T.color.accent
        UI:drawTextureScaled(stripes, sx(x), sy(y), sx(x + w) - sx(x), sy(y + h) - sy(y), 0.16, a.r, a.g, a.b)
    end
end

--- A bag's picture's state: kept by the window per card (P.newBag).
function P.newBag(mode)
    return {mode = mode, t0 = nil, rowsS = FROWS, camS = 0, camGoal = 0, last = nil}
end
function P.resetBag(st) st.t0, st.rowsS, st.camS, st.camGoal, st.last = nil, FROWS, 0, 0, nil end

local PLACED = {}
--- The bag packing itself in the box x, y, w, h (screen) at the window's scale z.
function P.bag(ui, st, x, y, w, h, z, now, framePx)
    local mode = st.mode
    local sc = SCRIPTS[mode]
    st.t0 = st.t0 or now
    local t = now - st.t0
    if t > sc["end"] then st.t0, t, st.rowsS, st.camS, st.camGoal = now, 0, FROWS, 0, 0 end
    local dt = st.last and math.min(0.2, math.max(0, now - st.last)) or 0
    st.last = now
    local Wc, Hc = w / z, h / z
    local TOP = 12
    local Kf = math.min(1, (Hc - TOP - 10) / (SH + GT + ALICE.H + 1))
    at(ui, x, y, z)
    box(0, 0, Wc, Hc, SCREEN0)
    -- what is in the bag now, what is held
    local n = 0
    for _, k in ipairs(START) do n = n + 1 PLACED[n] = ITEMS[k] end
    local held, hp, step = nil, 0, nil
    for _, s in ipairs(sc.steps) do
        local p = t - s.t
        if p < 0 then break end
        if not s.fail and p >= (s.turn and TURN_LEN or (MOVE + HOVER + DROP)) then
            n = n + 1
            PLACED[n] = ITEMS[s.k]
        else
            step, hp, held = s, p, ITEMS[s.k]
            break
        end
    end
    for i = n + 1, #PLACED do PLACED[i] = nil end
    local used, kg = 0, 0
    for i = 1, n do used = used + PLACED[i].w * PLACED[i].h kg = kg + PLACED[i].kg end
    -- No Limit: rows under the things, and under the held thing once it is over the bag
    local rows = FROWS
    if mode == "free" then
        for i = 1, n do rows = math.max(rows, PLACED[i].fp[2] + PLACED[i].h) end
        if held and hp >= MOVE and not step.fail then rows = math.max(rows, held.fp[2] + held.h) end
    end
    st.rowsS = st.rowsS + (rows - st.rowsS) * math.min(1, dt / 0.05)
    if math.abs(rows - st.rowsS) < 0.01 then st.rowsS = rows end
    -- the camera (No Limit: follows the grid down; back to the header while Compact lights up)
    local sceneH = (Hc - TOP) / Kf
    local contentH = SH + GT + (mode == "free" and (st.rowsS + ZR) * CS or ALICE.H) + 1
    local visH = sceneH - 12 / Kf
    if held then
        local _, ly = atOf(mode, held)
        local top = SH + GT + ly
        local bot = top + held.h * CS + (step.fail and 40 or 0)
        st.camGoal = math.max(math.min(st.camGoal, top - 40), bot + 20 - visH)
    end
    local camT = (mode == "free" and t > sc["end"] - 1.9) and 0 or math.max(0, math.min(st.camGoal, math.max(0, contentH - visH)))
    st.camS = st.camS + (camT - st.camS) * math.min(1, dt / 0.18)

    local sceneW = Wc / Kf
    local hx, hy = math.floor((sceneW - HW) / 2 + 0.5), -st.camS
    at(ui, x, y + TOP * z, z * Kf)
    local accent = T.color.accent
    -- the backdrop's steel grid, drifting with the camera
    local ox = ((hx % CS) + CS) % CS
    local oy = (((hy + SH + GT) % CS) + CS) % CS
    local gx0 = ox
    while gx0 < sceneW do box(gx0, -TOP / Kf, 1 / K, sceneH + TOP / Kf, accent, 0.06) gx0 = gx0 + CS end
    local gy0 = oy - CS
    while gy0 < sceneH do box(0, gy0, sceneW, 1 / K, accent, 0.06) gy0 = gy0 + CS end

    -- the header, 8 cells wide: the name; the buttons right; the meters left of them
    box(hx, hy, HW, SH, T.color.header)
    local bs = SH - 8
    local bx = hx + HW - bs - 4
    local hot = mode == "free" and t > sc["end"] - 1.6
    hbutton(bx, hy + 4, bs, "down", T.color.text, T.color.tileEdge)
    bx = bx - bs - 4
    hbutton(bx, hy + 4, bs, "sort", T.color.text, T.color.tileEdge)
    if mode == "free" then
        bx = bx - bs - 4
        hbutton(bx, hy + 4, bs, "compact", hot and accent or T.color.text, hot and accent or T.color.tileEdge)
    end
    local right = bx - 6
    local titleFont = font("head", 14 * K)
    local titleX, titleTop = sx(hx + 8), sy(hy)
    local cubes = 10
    if sx(meters(mode, right, hy, kg, used, cubes, false) - 6) - titleX < T.measure(titleFont, W.bag) then cubes = 5 end
    local titleW = sx(meters(mode, right, hy, kg, used, cubes, true) - 6) - titleX
    if titleW > 0 then
        st.bagTitle = st.bagTitle or {}
        local outer = st.bagTitle.clip or {}
        st.bagTitle.clip = outer
        local b = ui.knoxClipBound
        outer[1], outer[2] = b and math.max(x, b[1]) or x, b and math.max(y, b[2]) or y
        outer[3] = (b and math.min(x + w, b[1] + b[3]) or x + w) - outer[1]
        outer[4] = (b and math.min(y + h, b[2] + b[4]) or y + h) - outer[2]
        local titleBottom = sy(hy + SH)
        if titleTop < outer[2] + outer[4] and titleBottom > outer[2] then
            local _, titleY = T.inkOrigin(W.bag, titleX, titleTop, titleW, titleBottom - titleTop, titleFont)
            T.marquee(ui, st.bagTitle, W.bag, titleX, titleY, titleW, T.color.text, titleFont, 1, outer)
        end
    end

    -- the grid
    local gy = hy + SH + GT
    local gx
    if mode == "free" then
        gx = hx + math.max(0, math.floor((HW - (FCOLS * CS + 1)) / 2))
        local rh = math.floor(st.rowsS * CS + 0.5)
        local zy, zh, gw = gy + rh, ZR * CS, FCOLS * CS
        cells(gx, gy, FCOLS, rh, false)
        box(gx, zy, gw, zh + 1, T.color.cell)
        hatch(gx + 1, zy + 1, gw - 1, zh - 1)
        for i = 0, FCOLS do box(gx + i * CS, zy, 1, zh + 1, T.color.line) end
        for j = 1, ZR do box(gx, zy + j * CS, gw + 1, 1, T.color.line) end
        if framePx then gridFrame(gx, gy, gw, rh + zh, framePx) end
        box(gx, zy, gw + 1, 1, accent, 0.6)
        if not held or hp < MOVE then
            local arm, th = math.max(4, math.floor(CS / 5)), math.max(2, math.floor(CS / 20))
            local ht = math.floor(th / 2)
            local cx, cy = gx + math.floor(gw / 2), zy + math.floor(zh / 2)
            box(cx - arm, cy - ht, arm * 2, th, accent, 0.7)
            box(cx - ht, cy - arm, th, arm * 2, accent, 0.7)
        end
    else
        gx = hx + math.max(0, math.floor((HW - (ALICE.W + 1)) / 2))
        for _, k in ipairs(ALICE.order) do
            local p = ALICE.parts[k]
            cells(gx + p.x, gy + p.y, p.w, p.h * CS, true, framePx)
        end
    end
    for i = 1, n do
        local lx, ly = atOf(mode, PLACED[i])
        tile(gx + lx, gy + ly, PLACED[i])
    end

    -- the held thing: flies in from the top right, the cells under it light up, it drops in
    if held then
        local lx, ly = atOf(mode, held)
        local tx, ty = gx + lx, gy + ly
        local fx0, fy0 = sceneW + 20, -held.h * CS - 10 - TOP / Kf
        local hx2, hy2, a, hl = 0, 0, 0.85, nil
        local pw, ph = held.w * CS - 1, held.h * CS - 1
        if step.turn then
            local p = hp - MOVE
            local k = p < WAIT_RED and 0 or (1 - (1 - math.min(1, (p - WAIT_RED) / TURN)) ^ 2)
            local pw0, ph0 = held.h * CS - 1, held.w * CS - 1
            pw, ph = math.floor(pw0 + (pw - pw0) * k + 0.5), math.floor(ph0 + (ph - ph0) * k + 0.5)
            if hp < MOVE then
                local e = ease(hp / MOVE)
                hx2, hy2 = fx0 + (tx + 6 - fx0) * e, fy0 + (ty - 10 - fy0) * e
            elseif p < WAIT_RED + TURN + WAIT_OK then
                hx2, hy2, hl = tx + 6, ty - 10, (k < 1 and BAD or OK)
            else
                local e = ease((p - WAIT_RED - TURN - WAIT_OK) / DROP)
                hx2, hy2, hl = tx + 6 * (1 - e), ty - 10 * (1 - e), OK
            end
            if hl then
                local fw = k < 1 and pw0 or (held.w * CS - 1)
                local fh = k < 1 and ph0 or (held.h * CS - 1)
                box(tx + 1, ty + 1, fw, fh, hl, 0.22)
                frame(tx + 1, ty + 1, fw, fh, hl, 1)
            end
            heldTile(hx2, hy2, pw, ph, held, 1)
        else
            if step.fail then
                if hp < MOVE then
                    local e = ease(hp / MOVE)
                    hx2, hy2 = fx0 + (tx + 6 - fx0) * e, fy0 + (ty - 10 - fy0) * e
                elseif hp < 1.75 then
                    local sh = (hp > MOVE + 0.1 and hp < MOVE + 0.5) and math.sin((hp - MOVE) * 60) * 4 * (1 - (hp - MOVE - 0.1) / 0.4) or 0
                    hx2, hy2, hl = tx + 6 + sh, ty - 10, BAD
                else
                    local e = ease((hp - 1.75) / 0.4)
                    hx2, hy2, a = tx + 6 + (fx0 - tx) * e, ty - 10 + (fy0 - ty) * e, 0.62 * (1 - e)
                end
            elseif hp < MOVE then
                local e = ease(hp / MOVE)
                hx2, hy2 = fx0 + (tx + 6 - fx0) * e, fy0 + (ty - 10 - fy0) * e
            elseif hp < MOVE + HOVER then
                hx2, hy2, hl = tx + 6, ty - 10, OK
            else
                local e = ease((hp - MOVE - HOVER) / DROP)
                hx2, hy2, a, hl = tx + 6 * (1 - e), ty - 10 * (1 - e), 0.62 + 0.38 * e, OK
            end
            if hl then
                local fw, fh = held.w * CS - 1, held.h * CS - 1
                box(tx + 1, ty + 1, fw, fh, hl, 0.22)
                frame(tx + 1, ty + 1, fw, fh, hl, 1)
            end
            if not step.fail and hp >= MOVE + HOVER then
                tile(hx2, hy2, held, 0.85 + 0.15 * ease((hp - MOVE - HOVER) / DROP))
            else
                heldTile(hx2, hy2, pw, ph, held, a / 0.85)
            end
            if step.fail and hp >= MOVE and hp < 1.75 then
                reasonPlate(step.fail == "noRoom" and W.noRoom or W.heavy, tx + held.w * CS / 2 + 6, ty + held.h * CS + 8, BAD)
            end
        end
    end
    -- in and out of the loop; a soft edge on top once the header has gone up
    at(ui, x, y, z)
    local f = math.min(1, t / 0.35, (sc["end"] - t) / 0.35)
    if f < 1 then box(0, 0, Wc, Hc, SCREEN0, 1 - math.max(0, f)) end
    if st.camS * Kf > TOP + SH * Kf then
        local g = tex("media/ui/firstrun/vgrad.png")
        if g then ui:drawTextureScaled(g, x, y, w, math.floor(30 * z + 0.5), 0.9, SCREEN0.r, SCREEN0.g, SCREEN0.b) end
    end
end

-- The loot column and the cupboard (KnoxLootPanel at 1080p) --------------------------------------------------------
local LP = {listW = 221, rowH = 48, gap = 6, gridX = 233, headH = 28}

--- A seeded random (each loop of the search picture scatters anew, the same way for that loop).
local function rnd(seed)
    local s = (seed * 7919 + 17) % 2147483647
    if s <= 0 then s = s + 2147483646 end
    return function()
        s = (s * 48271) % 2147483647
        return s / 2147483647
    end
end

local function fits(occ, cols, rows, x, y, w, h)
    if x < 0 or y < 0 or x + w > cols or y + h > rows then return false end
    for j = 0, h - 1 do
        for i = 0, w - 1 do
            if occ[(y + j) * cols + x + i] then return false end
        end
    end
    return true
end
local function take(occ, cols, x, y, w, h)
    for j = 0, h - 1 do
        for i = 0, w - 1 do occ[(y + j) * cols + x + i] = true end
    end
end
-- (layout:findFree - row by row, turned only when it does not fit; layout:findRandom - any free place)
local function firstFree(occ, cols, rows, w, h)
    for turn = 0, 1 do
        local ww, hh = turn == 0 and w or h, turn == 0 and h or w
        for y = 0, rows - hh do
            for x = 0, cols - ww do
                if fits(occ, cols, rows, x, y, ww, hh) then return x, y, ww, hh end
            end
        end
    end
end
local function randomFree(occ, cols, rows, w, h, r)
    local all = {}
    for turn = 0, (w == h) and 0 or 1 do
        local ww, hh = turn == 0 and w or h, turn == 0 and h or w
        for y = 0, rows - hh do
            for x = 0, cols - ww do
                if fits(occ, cols, rows, x, y, ww, hh) then table.insert(all, {x, y, ww, hh}) end
            end
        end
    end
    if #all == 0 then return firstFree(occ, cols, rows, w, h) end
    local p = all[math.floor(r() * #all) + 1]
    return p[1], p[2], p[3], p[4]
end
--- Things found in the world, placed (KnoxGrid.build): scattered - the biggest first at random free places - or packed.
local function lay(list, cols, rows, scatter, seed)
    local order = {}
    for i = 1, #list do order[i] = i end
    table.sort(order, function(a, b)
        local da, db = list[a].w * list[a].h, list[b].w * list[b].h
        if da ~= db then return da > db end
        return a < b
    end)
    local occ, out, r = {}, {}, rnd(seed)
    for _, i in ipairs(order) do
        local t = list[i]
        local x, y, w, h
        if scatter then x, y, w, h = randomFree(occ, cols, rows, t.w, t.h, r) else x, y, w, h = firstFree(occ, cols, rows, t.w, t.h) end
        x, y, w, h = x or 0, y or 0, w or t.w, h or t.h
        take(occ, cols, x, y, w, h)
        out[i] = {t = {icon = t.icon, cat = t.cat, w = w, h = h, n = t.n}, x = x, y = y}
    end
    return out
end

local function K_(icon_, cat, w, h, n) return {icon = icon_, cat = cat, w = w, h = h, n = n or 0} end
-- (a baking tray 2x2, a water bottle 1x2: the big ones take longer to find - the author 17.11)
local KITCHEN = {K_("Item_BakingTray", "misc", 2, 2), K_("Item_WaterBottle", "food", 1, 2), K_("Item_Milk", "food", 1, 1),
    K_("Item_Pop", "food", 1, 1), K_("Item_Pop", "food", 1, 1), K_("Item_Ketchup", "food", 1, 2), K_("Item_Mayonnaise", "food", 1, 1),
    K_("Item_Plate", "misc", 1, 1, 2), K_("Item_Plate", "misc", 1, 1, 2), K_("Item_Bowl", "misc", 1, 1), K_("Item_Beans", "food", 1, 1),
    K_("Item_Peas", "food", 1, 1), K_("Item_Fork", "misc", 1, 1), K_("Item_DrinkingGlass", "misc", 1, 1)}
local KITCHEN_N = 0
for _, t in ipairs(KITCHEN) do KITCHEN_N = KITCHEN_N + (t.n > 0 and t.n or 1) end
local CUP = lay(KITCHEN, 6, 4, false, 1)

--- How long a thing takes to find (KnoxSearch): 220 ms, 110 more each cell past one, 40..1400, times the slider.
local function findSec(t, pace) return math.max(40, math.min(1400, 220 + 110 * (t.w * t.h - 1)) * pace) / 1000 end
--- A grid opened (KnoxLootPanel.select): its things settle row after row.
local function openAt(y) return 0.15 + math.min(0.16, y * 0.022) end

local function searchPlan(laid, pace, start)
    local order = {}
    for i = 1, #laid do order[i] = i end
    table.sort(order, function(a, b)
        if laid[a].y ~= laid[b].y then return laid[a].y < laid[b].y end
        return laid[a].x < laid[b].x
    end)
    local t, at_, dur = start, {}, {}
    for _, i in ipairs(order) do
        dur[i] = findSec(laid[i].t, pace)
        at_[i] = t
        t = t + dur[i]
    end
    return {order = order, at = at_, dur = dur, ["end"] = t}
end

--- A tile just come to its place (KnoxGridView, SETTLE_MS 160): from 0.22 of a cell above, fading in.
local function settled(gx, gy, t, since)
    if since < 0 then return end
    local k = clamp01(since / 0.16)
    if k >= 1 then tile(gx, gy, t) return end
    local d = (1 - k) * (1 - k)
    tile(gx, gy - math.floor(CS * 0.22 * d + 0.5), t, 0.35 + 0.65 * k)
end

--- The thing being found (KnoxSearch.drawCurrent): the header's colour filling with the main one from the bottom, in
--- a frame breathing 2.4 times a second.
local function drawCurrent(x, y, w, h, frac, now)
    local a = T.color.accent
    box(x, y, w, h, T.color.header)
    local fh = math.floor(h * frac + 0.5)
    if fh > 0 then box(x, y + h - fh, w, fh, a, 0.16) end
    local p = 0.5 + 0.5 * math.sin(now * math.pi * 2 * 2.4)
    frame(x, y, w, h, a, 2, 0.35 + 0.4 * p)
end

--- A row of the surroundings column: the cell, a 2 px frame, the picture on its framed plate, the name, the count's
--- plate - sand with the number (looked into), grey and empty (not yet), dark with a frame (half searched).
local function lootRow(x, y, name, iconPath, active, seen, count, part, mixK, roll, framePx)
    local c = T.color
    local W_, H = LP.listW, LP.rowH
    local drawFrame, thick = frame, 2
    if framePx then drawFrame, thick = frameScreen, framePx end
    box(x, y, W_, H, active and c.header or c.cell)
    drawFrame(x, y, W_, H, active and c.accent or c.border, thick)
    local iconS = math.floor((H - 7) * 0.7)
    local ix, iy = x + 12, y + math.floor((H - iconS) / 2)
    box(ix - 3, iy - 3, iconS + 6, iconS + 6, c.header)
    drawFrame(ix - 3, iy - 3, iconS + 6, iconS + 6, active and c.accent or c.tileEdge, thick)
    local t = tex(iconPath)
    if t then UI:drawTextureScaledAspect(t, sx(ix), sy(iy), sx(ix + iconS) - sx(ix), sy(iy + iconS) - sy(iy), 1, 1, 1, 1) end
    local cnt = count and num(count) or ""
    local boxH = 22
    local boxW = math.max(boxH, math.floor(measure(cnt, 14, 600) + 0.5) + 10)
    local boxX, by = x + W_ - 10 - boxW, y + 13
    txt(name, x + 12 + iconS + 12, y + H / 2, 15, 500, active and c.bright or (seen and c.dim or c.text))
    local base = mix(MIX1, c.tileEdge, c.accent, mixK)
    if part > 0 then base = mix(MIX2, base, c.cell, part) end
    box(boxX, by, boxW, boxH, base)
    local bx0, by0 = sx(boxX), sy(by)
    local bw1, bh1 = sx(boxX + boxW) - bx0, sy(by + boxH) - by0
    local f = font("head", 14 * K)
    if part > 0 then
        drawFrame(boxX, by, boxW, boxH, c.accent, thick, part)
        if cnt ~= "" then T.rollNumber(UI, roll, cnt, bx0, by0, bw1, bh1, c.accent.r, c.accent.g, c.accent.b, part, f) end
    elseif cnt ~= "" then
        T.rollNumber(UI, roll, cnt, bx0, by0, bw1, bh1, c.ink.r, c.ink.g, c.ink.b, mixK, f)
    end
end

--- The chosen container's header: the name in capitals, the size (or the search's count), Take all and Sort.
local function lootHeader(x, y, w, name, info, spacing, height, sortHot, gridFramePx)
    local c = T.color
    local H = height or LP.headH
    local pad = height and 4 or 3
    local s = H - 2 * pad
    box(x, y, w, H, c.header)
    -- Center the final integer-sized square inside the snapped header (2026-12-10).
    -- The fill, frame and native glyph all use this exact square.
    local top, bottom = sy(y), sy(y + H)
    local side = math.floor(s * K + 0.5)
    local topPad = math.floor((bottom - top - side) / 2)
    local rightPad, gap = math.floor(pad * K + 0.5), math.floor(4 * K + 0.5)
    if gridFramePx then
        -- The grid rim covers the last pixels of this header. Space the buttons inside the visible part.
        local visibleH = bottom - top - (gridFramePx - 1)
        topPad = math.max(1, math.floor((visibleH - side) / 2 + 0.5))
        side = visibleH - 2 * topPad
        rightPad, gap = topPad, topPad
    end
    local by = top + topPad
    local sortX = sx(x + w) - rightPad - side
    local takeX = sortX - gap - side
    T.rect(UI, sortX, by, side, side, c.buttonBg)
    T.rect(UI, takeX, by, side, side, c.buttonBg)
    if sortHot then T.rect(UI, sortX, by, side, side, WHITE, 0.05) end
    headerButtonPx(sortX, by, side, "sort", sortHot and c.accent or c.text, sortHot and c.accent or c.tileEdge)
    headerButtonPx(takeX, by, side, "take", c.text, c.tileEdge)
    txt(info, (takeX - OX) / K - 12, y + H / 2, 15, 500, c.dim, "right")
    txt(name, x + 6, y + H / 2, 14, 600, c.text, "left", 1, spacing or 1.2)
end

local function placeAt(x, y, w, h, z, sw, sh, k)
    local s = z * k
    at(UI, math.floor(x + (w - sw * s) / 2 + 0.5), math.floor(y + (h - sh * s) / 2 + 0.5), s)
end

local function foundText(n)
    local s = W.found[n]
    if not s then s = getText("IGUI_Knox_Searching", n, KITCHEN_N) W.found[n] = s end
    return s
end

--- A search picture's state, kept per card.
function P.newSearch(on) return {on = on, t0 = nil, loop = -1} end
function P.resetSearch(st) st.t0, st.loop = nil, -1 end

local SIZE = "6x4"
--- The cupboard opened in the loot column: its things at once, or searched one by one; opened anew each loop.
function P.search(ui, st, x, y, w, h, z, now, framePx)
    UI = ui
    local c = T.color
    at(ui, x, y, z)
    box(0, 0, w / z, h / z, c.screen)
    local cols, vis = 6, 4
    local gw = cols * CS + 1
    placeAt(x, y, w, h, z, LP.gridX + gw, LP.headH + vis * CS + 1, 1)
    local on = st.on
    local pace = T.look("search.time") / 100
    local scatter = T.switch("scatter")
    local sig = pace * 2 + (scatter and 1 or 0)
    if st.sig ~= sig then st.sig, st.t0, st.loop = sig, now, -1 end
    st.t0 = st.t0 or now
    local s = now - st.t0
    local TT = 3.6
    if on then TT = searchPlan(lay(KITCHEN, cols, vis, false, 1), pace, 0.35)["end"] + 2.6 end
    st.TT = TT
    local loop = math.floor(s / TT)
    local t = s - loop * TT
    if st.loop ~= loop then
        st.loop = loop
        st.laid = lay(KITCHEN, cols, vis, scatter, 7 + loop * 13)
        st.plan = searchPlan(st.laid, pace, 0.35)
    end
    local laid, plan = st.laid, st.plan
    local found, cur, cf = 0, -1, 0
    if on then
        for _, i in ipairs(plan.order) do
            if t >= plan.at[i] + plan.dur[i] then found = found + (laid[i].t.n > 0 and laid[i].t.n or 1)
            elseif t >= plan.at[i] then cur, cf = i, (t - plan.at[i]) / plan.dur[i] end
        end
    end
    local busy = on and t < plan["end"]
    local mixK = not on and 1 or (busy and 0 or clamp01((t - plan["end"]) / 0.14))
    st.r1, st.r2, st.r3 = st.r1 or {}, st.r2 or {}, st.r3 or {}
    lootRow(0, 0, W.counter, "media/ui/Container_Counter.png", true, not busy, busy and found or KITCHEN_N, busy and 1 or 0, mixK, st.r1)
    lootRow(0, LP.rowH + LP.gap, W.fridge, "media/ui/Container_Fridge.png", false, false, nil, 0, 0, st.r2)
    lootRow(0, 2 * (LP.rowH + LP.gap), W.floor, "media/ui/Container_Floor.png", false, true, 0, 0, 1, st.r3)
    local gx, gy = LP.gridX, LP.headH
    lootHeader(gx, 0, gw, W.counterCaps, busy and foundText(found) or SIZE, nil, nil, nil, framePx)
    cells(gx, gy, cols, vis * CS, false, framePx)
    for i, e in ipairs(laid) do
        local tx, ty = gx + e.x * CS, gy + e.y * CS
        if not on then settled(tx, ty, e.t, t - openAt(e.y))
        elseif i == cur then drawCurrent(tx + 1, ty + 1, e.t.w * CS - 1, e.t.h * CS - 1, cf, now)
        else settled(tx, ty, e.t, t - (plan.at[i] + plan.dur[i])) end
    end
    -- (the mockup's loop: the picture fades out and starts again)
    local f = math.min(1, t / 0.2, (TT - t) / 0.3)
    if f < 1 then
        at(ui, x, y, z)
        box(0, 0, w / z, h / z, c.screen, 1 - math.max(0, f))
    end
end

--- The colour's picture: the cupboard opened, big, in the skin being chosen (its things settle anew as it changes).
function P.newSkin() return {} end
-- (`small`: the settings' card - the cupboard at its own size, as the mockup's; the author 2026-11-17)
function P.skin(ui, st, x, y, w, h, z, now, skinId, small, framePx)
    UI = ui
    local c = T.color
    if not small then
        at(ui, x, y, z)
        box(0, 0, w / z, h / z, c.screen)
    end
    if st.id ~= skinId then st.id, st.t0 = skinId, now end
    local t = now - (st.t0 or now)
    local cols, vis = 6, 4
    local gw = cols * CS + 1
    local sw, sh = LP.gridX + gw, LP.headH + vis * CS + 1
    local Wc, Hc = w / z, h / z
    placeAt(x, y, w, h, z, sw, sh, small and 1 or math.max(1, math.min(Wc * 0.86 / sw, Hc * 0.82 / sh)))
    st.r1, st.r2, st.r3 = st.r1 or {}, st.r2 or {}, st.r3 or {}
    lootRow(0, 0, W.counter, "media/ui/Container_Counter.png", true, true, KITCHEN_N, 0, 1, st.r1)
    lootRow(0, LP.rowH + LP.gap, W.fridge, "media/ui/Container_Fridge.png", false, false, nil, 0, 0, st.r2)
    lootRow(0, 2 * (LP.rowH + LP.gap), W.floor, "media/ui/Container_Floor.png", false, true, 0, 0, 1, st.r3)
    framePx = framePx or (small and 3 or nil)
    lootHeader(LP.gridX, 0, gw, W.counterCaps, SIZE, nil, nil, nil, framePx)
    cells(LP.gridX, LP.headH, cols, vis * CS, false, framePx)
    for _, e in ipairs(CUP) do settled(LP.gridX + e.x * CS, LP.headH + e.y * CS, e.t, t - openAt(e.y)) end
end

-- Knox's crosshair panel (KnoxCrosshair at 100 %): the cupboard's things found, the wheel going down them ----------
-- Author, 2026-12-29. Use the same drawing as the HUD. Only the cupboard
-- and the search / wheel timeline belong to the preview.
local VP = KnoxCrosshairLook
local VPITEMS = {
    {type = "Base.WaterBottle", ic = "Item_WaterBottle", cat = "food", kg = 1.2, c = 1, w = 1, h = 2, use = "drink"},
    {type = "Base.Pop", ic = "Item_Pop", cat = "food", kg = 0.3, c = 3, w = 1, h = 1, use = "drink"},
    {type = "Base.Hammer", ic = "Item_Hammer", cat = "tool", kg = 1, c = 1, w = 1, h = 2, use = "hands"},
    {type = "Base.Candle", ic = "Item_Candle", cat = "misc", kg = 0.2, c = 1, w = 1, h = 1, use = "hands"},
}
local VP_FIND = {1, 4, 2, 3}   -- the order the search finds them
-- The classic key hint is also used by other modules' little help pictures.
local function px1(n) return math.max(1, math.floor(n + 0.5)) end
local VZ = {GAP = px1(8), M = px1(7), ROW = px1(32), CELL = px1(26), IC = px1(22), MINW = px1(260), MAXW = px1(340),
    KH = px1(20), HINT_GAP = px1(16), HINT_ROW = px1(6), GROW_H = px1(6), GROW_CELL = px1(4), AWAY = px1(48), SRC = px1(18),
    PH = px1(7) * 2 + px1(43), HC = px1(43), P5 = px1(5), P10 = px1(10), fText = math.floor(48 * 0.31 + 0.5),
    fHead = math.floor(48 * 0.42 + 0.5), fTile = math.floor(48 * 0.25 + 0.5), fBig = math.floor(48 * 0.31 + 2 + 0.5)}
local VLOOK = {}

local function vpNames(items, st)
    local cached = items == VPITEMS and W.vpNames or st.names
    if cached then return cached end
    local names = {}
    for i, r in ipairs(items) do
        local ok, n = pcall(getItemNameFromFullType, r.type)
        names[i] = r.name or (ok and n) or r.type
    end
    if items == VPITEMS then W.vpNames = names else st.names = names end
    return names
end
local function thingsWord(n)
    if W.plural == "ru" then
        local a, b = n % 10, n % 100
        if a == 1 and b ~= 11 then return W.thing1 end
        if a >= 2 and a <= 4 and (b < 12 or b > 14) then return W.thing2 end
        return W.thing5
    end
    return n == 1 and W.thing1 or W.thing5
end
local function kgOf(v)
    local key = math.floor(v * 100 + 0.5)
    local s = W.kgTxt[key]
    if not s then s = tostring(key / 100) .. " " .. W.kg W.kgTxt[key] = s end
    return s
end
local function vpHeadText(n)
    if n == 0 then return W.searching end
    if not W.vpHead[n] then W.vpHead[n] = n .. " " .. thingsWord(n) end
    return W.vpHead[n]
end

local function keyW(k)
    if string.len(k) == 1 then return math.floor(math.max(measure("M", VZ.fTile, 600), measure("W", VZ.fTile, 600)) + 10 + 0.5) end
    return math.floor(measure(k, VZ.fTile, 600) + 10 + 0.5)
end
--- A key's hint (T.keyHint): the key on a small framed plate, what it does beside it.
local function keyHint(x, y, k, l, a)
    local c = T.color
    local kw = keyW(k)
    box(x, y, kw, VZ.KH, c.header, a)
    frame(x, y, kw, VZ.KH, c.tileEdge, 1, a)
    txt(k, x + kw / 2, y + VZ.KH / 2, VZ.fTile, 600, c.text, "centre", a)
    txt(l, x + kw + 6, y + VZ.KH / 2, VZ.fText, 500, c.dim, nil, a)
end
P.previewKeyHint = keyHint
--- The crosshair: four short strokes round a dot.
local function crosshair(x, y, s, a)
    local c = T.color.bright
    local g, l = math.max(2, math.floor(s * 0.25)), math.max(3, math.floor(s * 0.5))
    box(x - 1, y - 1, 2, 2, c, a)
    box(x - g - l, y - 1, l, 2, c, a)
    box(x + g, y - 1, l, 2, c, a)
    box(x - 1, y - g - l, 2, l, c, a)
    box(x - 1, y + g, 2, l, c, a)
end
-- Author, 2026-12-29. The shipped update-14-fix3 list and its own timing.
-- Reuse the cupboard, translated names and search order of the grid.
local BLACK = {r = 0, g = 0, b = 0}
local VPC_HOVER, VPC_EDGE = hex("#23272a"), hex("#4a4f4f")
local function easeIO(k) if k < 0.5 then return 2 * k * k end return 1 - (-2 * k + 2) ^ 2 / 2 end
local function hintW(k, l) return keyW(k) + 6 + measure(l, VZ.fText, 500) end
local function classicHeadText(n, kg)
    local key = n * 100000 + math.floor(kg * 100 + 0.5)
    local s = W.classicHead[key]
    if not s then s = " " .. thingsWord(n) .. "  " .. string.char(183) .. "  " .. kgOf(kg) W.classicHead[key] = s end
    return s
end

local function vpKeys()
    local k = KnoxCrosshair and KnoxCrosshair.keysNow and KnoxCrosshair.keysNow()
    return k and k.take or "F", k and k.all or "R", k and k.open or "Tab", k and k.place or "Z", k and k.use or "G"
end
local function vpWidth(rows, kTake, kAll, kOpen, kPlace, kUse)
    local L = VZ.GAP + VZ.M
    local need = 0
    for _, r in ipairs(rows) do
        local nm = math.max(measure(r.name, VZ.fText, 500), measure(r.name, VZ.fBig, 500))
        need = math.max(need, L + VZ.CELL + VZ.P10 + nm + (r.ntext and (VZ.P5 + measure(r.ntext, VZ.fText, 500)) or 0) + 16
            + measure(r.wtext, VZ.fText, 500) + L)
    end
    local col1 = math.max(hintW(kTake, W.take), hintW(kPlace, W.place), hintW(kUse, W.drink), hintW(kUse, W.hands), hintW(kUse, W.useItem))
    local col2 = math.ceil(col1) + VZ.HINT_GAP
    local foot = L + col2 + math.max(hintW(kAll, W.takeAll), hintW(kOpen, W.open)) + L
    return math.max(VZ.MINW, math.ceil(foot), math.min(VZ.MAXW, math.ceil(need))), col2
end
local function vpTail() return VZ.GAP + 1 + VZ.GAP + 3 * VZ.KH + 2 * VZ.HINT_ROW + VZ.GAP end
local function classicHeight(n)
    -- The active search uses a row in place of the next undiscovered item.
    return VZ.GAP + VZ.PH + VZ.GAP + (n or #VPITEMS) * VZ.ROW + VZ.GROW_H + vpTail()
end

--- A name too long for its row: cut, with "...".
local FIT = {}
local function fitName(s, px, max)
    local key = math.floor(max + 0.5) * 100 + px
    local byS = FIT[s]
    if not byS then byS = {} FIT[s] = byS end
    local out = byS[key]
    if out then return out end
    out = s
    if measure(s, px, 500) > max then
        local n = string.len(s)
        while n > 0 and measure(string.sub(s, 1, n) .. "...", px, 500) > max do
            local b
            repeat
                b = string.byte(s, n)
                n = n - 1
            until n == 0 or b < 128 or b >= 192
        end
        out = string.gsub(string.sub(s, 1, n), "%s+$", "") .. "..."
    end
    byS[key] = out
    return out
end

local function classicVp(ui, st, x, y, w, h, z, now, fit)
    local c = T.color
    local L = VZ.GAP + VZ.M
    local TX = L + VZ.CELL + VZ.P10
    local kTake, kAll, kOpen, kPlace, kUse = vpKeys()
    local Wp, col2 = vpWidth(st.rows, kTake, kAll, kOpen, kPlace, kUse)
    local H = classicHeight(#st.rows)
    local cx = VZ.SRC
    local ox = cx + VZ.AWAY
    local sw, sh = ox + Wp + 6, H + 6
    if fit then z = math.min(z, w / (sw + 24), h / (sh + 28)) end
    placeAt(x, y, w, h, z, sw, sh, 1)
    T.clip(ui, x, y, w, h)
    local cy = math.floor(H / 2)
    crosshair(cx, cy, VZ.SRC, 0.85)
    local sEnd = st.finish
    local t = (now - st.t0) % (sEnd + 1.3 * #st.rows + 1)
    local cf
    local busy = t < sEnd
    local n = 0
    for _, row in ipairs(st.rows) do
        if t >= row.found then
            n = n + 1
            st.pick[n] = row
        elseif t >= row.start then
            cf = (t - row.start) / (row.found - row.start)
        end
    end
    for i = #st.pick, n + 1, -1 do st.pick[i] = nil end
    local step = busy and 0 or math.min(n - 1, math.max(0, math.floor((t - sEnd) / 1.3)))
    local chosen = n > 0 and step + 1 or 0
    local sumRH, sumHeld = 0, 0
    for j = 1, n do
        local r = st.pick[j]
        local since = t - r.found
        local sel = j == chosen
        local enter = easeIO(clamp01(since / 0.22))
        local g = 0
        if sel then g = (busy or j == 1) and 1 or clamp01((t - sEnd - 1.3 * (j - 1)) / 0.12) end
        local full = VZ.ROW + VZ.GROW_H * g
        r.sel, r.g, r.full = sel, g, full
        r.RH = math.floor(full * enter + 0.5)
        sumRH = sumRH + r.RH
        sumHeld = sumHeld + math.floor((VZ.ROW + (sel and VZ.GROW_H or 0)) * enter + 0.5)
    end
    local srow = cf and VZ.ROW or 0
    local top = VZ.GAP + VZ.PH + VZ.GAP
    local PHt = top + sumRH + srow + vpTail()
    local heldH = top + sumHeld + srow + vpTail()
    local oy = cy - math.floor(heldH / 2)
    -- the plate: a shadow, the window, a 1 px frame
    box(ox + 4, oy + 6, Wp, PHt, BLACK, 0.45)
    box(ox, oy, Wp, PHt, c.window)
    frame(ox, oy, Wp, PHt, VPC_EDGE, 1)
    -- the header in the header's glow: the cupboard's picture on its framed plate, its name; how many and their weight
    local hx, hy, hw = ox + VZ.GAP, oy + VZ.GAP, Wp - 2 * VZ.GAP
    local gx0, gy0 = sx(hx + 2), sy(hy + 2)
    T.glowRect(ui, gx0, gy0, sx(hx + hw - 2) - gx0, sy(hy + VZ.PH - 2) - gy0, c.header)
    frame(hx, hy, hw, VZ.PH, c.tileFrame, 2)
    local ccx, ccy, cell = hx + VZ.M, hy + VZ.M, VZ.HC
    box(ccx, ccy, cell, cell, c.cell)
    local ct = tex("media/ui/Container_Counter.png")
    local is = math.floor(cell * 0.8 + 0.5)
    if ct then
        ui:drawTextureScaledAspect(ct, sx(ccx + math.floor((cell - is) / 2)), sy(ccy + math.floor((cell - is) / 2)), math.floor(is * K + 0.5), math.floor(is * K + 0.5), 1, 1, 1, 1)
    end
    frame(ccx, ccy, cell, cell, c.tileEdge, 2)
    local tx, mid = ccx + cell + VZ.P10, ccy + cell / 2
    txt(W.counter, tx, math.floor(mid - VZ.P10 + 0.5), VZ.fHead, 700, c.bright)
    local things, kg = 0, 0
    for j = 1, n do
        local r = st.pick[j].sample
        things = things + r.c
        kg = kg + r.kg * r.c
    end
    local hy2 = math.floor(mid + VZ.P10 * 1.27 + 0.5)
    st.roll = st.roll or {}
    local numS = num(things)
    local nw = measure(numS, VZ.fTile, 600)
    do
        local f = font("head", VZ.fTile * K)
        local bh = math.floor((VZ.fTile + 4) * K + 0.5)
        local col = busy and c.accent or c.dim
        T.rollNumber(ui, st.roll, numS, sx(tx), math.floor(OY + hy2 * K - bh / 2 + 0.5), math.ceil(nw * K) + 2, bh, col.r, col.g, col.b, 1, f)
    end
    txt(classicHeadText(things, kg), tx + nw, hy2, VZ.fTile, 600, c.dim)
    -- the list
    local yy = oy + top
    for j = 1, n do
        local r = st.pick[j]
        if r.RH > 0 then
            local it = r.sample
            local ry = yy - math.floor((r.full - r.RH) / 2)
            local ra = clamp01(r.RH / r.full)
            local y0 = sy(yy)
            T.clip(ui, sx(ox), y0, sx(ox + Wp) - sx(ox), sy(yy + r.RH) - y0)
            if r.sel then
                box(ox + 1, ry, Wp - 2, r.full, VPC_HOVER, ra)
                box(ox + 1, ry, 2, r.full, c.accent, ra)
            end
            local cs = math.floor(VZ.CELL + VZ.GROW_CELL * r.g + 0.5)
            local isz = math.floor(VZ.IC + VZ.GROW_CELL * r.g + 0.5)
            local tcx, tcy = ox + L + VZ.CELL / 2, ry + r.full / 2
            local fx, fy = math.floor(tcx - cs / 2 + 0.5), math.floor(tcy - cs / 2 + 0.5)
            local x0, y1 = sx(fx), sy(fy)
            T.glowRect(ui, x0, y1, sx(fx + cs) - x0, sy(fy + cs) - y1, T.category[it.cat], ra)
            icon(it.ic, math.floor(tcx - isz / 2 + 0.5), math.floor(tcy - isz / 2 + 0.5), isz, isz, 1, 0, ra)
            local catc = T.category[it.cat]
            frame(fx, fy, cs, cs, mix(MIX3, catc, WHITE, 0.3), 1, ra)
            local kgs = r.wtext
            local kw = txt(kgs, ox + Wp - L, tcy, VZ.fText, 500, c.dim, "right", ra)
            local fsz = r.g >= 0.5 and VZ.fBig or VZ.fText
            local counter = r.ntext
            local xw = counter and VZ.P5 + measure(counter, VZ.fText, 500) or 0
            local nm = fitName(r.name, fsz, Wp - L - kw - 8 - TX - xw)
            local nmW = txt(nm, ox + TX, tcy, fsz, 500, r.sel and c.bright or c.text, "left", ra)
            if counter then txt(counter, ox + TX + math.floor(nmW + VZ.P5 + 0.5), tcy, VZ.fText, 500, c.dim, "left", ra) end
            T.unclip(ui)
            yy = yy + r.RH
        end
    end
    -- the search's row: the thing being looked for and "Обыскиваю..."
    if srow > 0 then
        drawCurrent(ox + L, yy + math.floor((VZ.ROW - VZ.CELL) / 2), VZ.CELL, VZ.CELL, cf, now)
        txt(W.classicScan, ox + TX, yy + VZ.ROW / 2, VZ.fText, 500, c.dim)
        yy = yy + srow
    end
    -- the keys under the rows: take / take all, use / open, place
    local footY = yy + VZ.GAP
    box(ox + L, footY, Wp - 2 * L, 1, c.border)
    local ky = footY + 1 + VZ.GAP
    local use = chosen >= 1 and st.pick[chosen].use or W.useItem
    local opacity = chosen >= 1 and 1 or 0.55
    keyHint(ox + L, ky, kTake, W.take, opacity)
    keyHint(ox + L + col2, ky, kAll, W.takeAll, opacity)
    keyHint(ox + L, ky + VZ.KH + VZ.HINT_ROW, kUse, use, opacity)
    keyHint(ox + L + col2, ky + VZ.KH + VZ.HINT_ROW, kOpen, W.open)
    if chosen >= 1 then keyHint(ox + L, ky + 2 * (VZ.KH + VZ.HINT_ROW), kPlace, W.place) end
    T.unclip(ui)
end

local function gridHeight(n)
    -- The sight, the gap below it and the full two-row grid, at a 48 px cell.
    return 14 + 26 + 107 + 34 * math.min(2, math.ceil((n or #VPITEMS) / 5))
end

local function vpHeight(n)
    if T.switch("vp.classic") and T.switch("vp.panel") then return classicHeight(n) end
    return gridHeight(n)
end

local X_ = string.char(215)   -- (the game reads Lua as single bytes: ×)

function P.newVp(on, items, order) return {on = on, items = items, order = order} end
function P.resetVp(st) st.t0 = nil end

-- Author 2026-12-29. A card has its own search clock and simulated wheel, but
-- shares the HUD's prompt, grid, icon sizes, key placement and text fitting.
local function planVp(st, items, names, search, pace)
    local rows = {}
    for i, it in ipairs(items) do
        rows[i] = {kind = "item", sample = it, name = names[i], picture = iconTex(it.ic), n = it.c, cat = T.category[it.cat],
            wtext = kgOf(it.kg * it.c), ntext = it.c > 1 and X_ .. num(it.c) or nil,
            use = it.use == "hands" and W.hands or W.drink, found = 0}
    end
    local finish = 0
    if search then
        finish = 0.3
        for _, i in ipairs(st.order or VP_FIND) do
            rows[i].start = finish
            finish = finish + findSec(items[i], pace)
            rows[i].found = finish
        end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    st.rows, st.words, st.finish = rows, names, finish
    -- The classic card still reads the original times from the start.
    -- Inspection waits for the prompt to open (author 2026-12-30).
    st.reveal = 1.1
    st.delay = search and st.reveal + 0.17 - 0.3 or 0
    st.turn = math.max(st.reveal, st.delay + finish)
    st.fold = st.turn + 1.3 * #rows
    st.loot, st.title = true, W.counter
    st.L, st.pick, st.shownKeys, st.shownLabels, st.hintAt = {}, {}, {}, {}, {}
end

--- Keep the sight fixed as the prompt opens, the wheel selects and the grid folds.
function P.vp(ui, st, x, y, w, h, z, now, fit)
    at(ui, x, y, z)
    box(0, 0, w / z, h / z, T.color.screen)
    local items = st.items or VPITEMS
    local on = st.on
    if on then
        local classic = T.switch("vp.classic")
        if st.classic ~= classic then st.t0, st.classic = now, classic end
        local names = vpNames(items, st)
        local search = T.switch("search")
        local pace = T.look("search.time") / 100
        local sig = pace * 2 + (search and 1 or 0)
        if st.sig ~= sig or st.words ~= names or not st.rows or (st.rows[1] and not st.rows[1].sample) then
            st.sig, st.t0 = sig, now
            planVp(st, items, names, search, pace)
        end
        st.t0 = st.t0 or now
        if classic then return classicVp(ui, st, x, y, w, h, z, now, fit) end
    end
    local sw, sh = 335, gridHeight(#items)
    if fit then
        z = math.min(z, w / (sw + 64), h / (sh + 28 + (on and 0 or 26)))
    end
    placeAt(x, y, w, h, z, sw, sh, 1)
    if not on then
        crosshair(sw / 2, 14, 12, 0.85)
        at(ui, x, y, z)
        txt(W.vpOff, w / z / 2, h / z - 16, 14, 500, T.color.dim, "centre", 0.75)
        return
    end
    local t = (now - st.t0) % (st.fold + 0.9)
    local ms = now * 1000
    local elapsed = t - (st.delay or 0)
    st.scanFrac, st.scanAt = nil, nil
    local n, count = 0, 0
    for _, r in ipairs(st.rows) do
        if elapsed >= r.found then
            n, count = n + 1, count + r.n
            st.pick[n] = r
            r.enterMs = ms - (elapsed - r.found) * 1000
        elseif r.start and elapsed >= r.start then
            st.scanAt = n + 1
            st.scanFrac = (elapsed - r.start) / (r.found - r.start)
        end
    end
    for i = #st.pick, n + 1, -1 do st.pick[i] = nil end
    st.expanded = t >= st.reveal and t < st.fold
    st.openGridAt = st.expanded and ms - (t - st.reveal) * 1000 or nil
    st.sel = st.expanded and math.min(n, 1 + math.max(0, math.floor((t - st.turn) / 1.3))) or math.min(n, 1)
    st.tex = tex("media/ui/Container_Counter.png")
    st.count, st.countText, st.scan = count, vpHeadText(count), elapsed < st.finish or nil
    st.scanLeft = st.scan and #st.rows - n or nil
    local keys = KnoxCrosshair and KnoxCrosshair.keysNow and KnoxCrosshair.keysNow()
    local k, words = st.shownKeys, st.shownLabels
    st.L.searchHints = st.expanded and n == 0 and st.scan
    st.hintCount = st.expanded and (n > 0 or st.scan) and 3 or (n == 0 and 1 or 2)
    k[1], words[1] = keys and keys.take or "F", st.expanded and W.take or W.inspect
    if st.hintCount == 3 then
        k[2], words[2] = keys and keys.use or "G", st.L.searchHints and W.useItem or st.pick[st.sel].use
        k[3], words[3] = keys and keys.all or "R", W.takeAll
    else
        k[2], words[2] = keys and keys.all or "R", W.takeAll
        k[3], words[3] = nil, nil
    end
    local v = VLOOK
    VP.sizes(v, K)
    local ox, oy = sx(0), sy(14) + v.gap
    local animated = T.animOn("anim.vp")
    local a = animated and VP.smooth(t / 0.12) or 1
    VP.layout(st, v, ms, animated)
    T.clip(ui, x, y, w, h)
    local outer = st.vpClip or {}
    st.vpClip = outer
    local bound = ui.knoxClipBound
    outer[1], outer[2] = bound and math.max(x, bound[1]) or x, bound and math.max(y, bound[2]) or y
    outer[3] = (bound and math.min(x + w, bound[1] + bound[3]) or x + w) - outer[1]
    outer[4] = (bound and math.min(y + h, bound[2] + bound[4]) or y + h) - outer[2]
    VP.draw(ui, st, v, ox, oy, ms, a, animated, outer)
    crosshair(sw / 2, 14, 12, 0.85)
    T.unclip(ui)
end

-- The menus' recordings ------------------------------------------------------------------------------------------------
local VIDEO, FRAMED = {}, {}
local VIDEO_SIZE = {camp = {1920, 1080}, bar = {1920, 1080}, modules = {1920, 1080},
    camp_settings = {1920, 1080, "knox_menu_camp_settings_1080.bik"},
    bar_camera = {1920, 1080, "knox_menu_bar_camera_1080.bik"},
    modules_settings = {1920, 1080, "knox_menu_modules_settings_1080.bik"},
    transition_on = {1920, 1080, "knox_menu_transition_on_1080.bik"},
    transition_off = {1920, 1080, "knox_menu_transition_off_1080.bik"}}
local function video(place)
    local v = VIDEO[place]
    -- GameLoadingState releases Lua's videos when entering a save (2026-12-11).
    if v and v:isDestroyed() then
        v, VIDEO[place], FRAMED[place] = nil, nil, nil
    end
    if v == nil then
        v = false
        local size = VIDEO_SIZE[place]
        local core = Core.getInstance()
        -- B42.23 removed the toggle, but still exposes getVideo.
        if size and getVideo and (not core.getOptionDoVideoEffects or core:getOptionDoVideoEffects()) then
            local file = size[3] or "knox_menu_" .. place .. "_hq.bik"
            local ok, got = pcall(getVideo, file, size[1], size[2])
            v = ok and got or false
            -- getOrCreate can return its old destroyed object once while removing it from its cache.
            if v and v:isDestroyed() then return nil end
            if v and not v:isValid() and not v:LoadVideoFile() then v = false end
        end
        VIDEO[place] = v
    end
    return v or nil
end
-- A video's frame moves on once a game frame, however many pictures show it.
local frameNo = 0
function P.frame() frameNo = frameNo + 1 end

--- The place's recording (its frame moved on once a game frame), its still picture where videos are off; nil while
--- neither is there. (The settings' pictures show it too, as the menu under a see-through inventory - 2026-11-17.)
function P.restartVideo(place)
    local v = VIDEO[place]
    if v and not v:isDestroyed() then
        v:Close()
        if not v:LoadVideoFile() then VIDEO[place] = false end
    end
    FRAMED[place] = nil
end

function P.videoTex(place)
    local v = video(place)
    if v then
        if FRAMED[place] ~= frameNo then
            FRAMED[place] = frameNo
            if knoxPreviewVideoFrame then knoxPreviewVideoFrame(v) else v:RenderFrame() end
        end
        if v:getID() > 0 then return v end
    end
    local still = (place == "bar" or place == "bar_camera") and "bar" or "camp"
    return tex("media/ui/firstrun/menu_" .. still .. ".png")
end

--- The place's recording cut to fill the box x, y, w, h (cover), its still picture where videos are off.
function P.video(ui, place, x, y, w, h, a)
    local t = P.videoTex(place)
    if not t then
        ui:drawRect(x, y, w, h, a, 0, 0, 0)
        return
    end
    local k = math.max(w / 1920, h / 1080)
    local vw, vh = math.floor(1920 * k + 0.5), math.floor(1080 * k + 0.5)
    T.clip(ui, x, y, w, h)
    ui:drawTextureScaled(t, x + math.floor((w - vw) / 2), y + math.floor((h - vh) / 2), vw, vh, a, 1, 1, 1)
    T.unclip(ui)
end

-- The head's own little motion: a few drifting outlines of tiles (the mockup's headFx), at its 0.55 ---------------------
local BLOCKS = {{2, 1, 2, 2}, {5, 0, 1, 3}, {7, 2, 3, 1}, {10, 1, 2, 2}, {13, 0, 1, 2}, {3, 0, 2, 1}, {11, 0, 2, 1}}
function P.headFx(ui, x, y, w, h, z, now, bg)
    local a0 = 0.55
    local accent = T.color.accent
    at(ui, x, y, z)
    local Wc, Hc = w / z, h / z
    local off = (now * 8) % 32
    T.clip(ui, x, y, w, h)
    -- Author, 2026-12-30. Only x drifts. Reuse the vertical bands but
    -- keep the same rounding of each 1 / K edge, including the inside
    -- bottom at fractional scales (e.g. 2340 px high).
    local lx, t = -off, 1 / K
    while lx < Wc do
        if lx >= 0 then
            local left = sx(lx)
            ui:drawRect(left, y, math.max(1, sx(lx + t) - left), h, 0.10 * a0, accent.r, accent.g, accent.b)
        end
        lx = lx + 32
    end
    local ly = 0
    while ly < Hc do
        local top = sy(ly)
        ui:drawRect(x, top, w, math.max(1, sy(ly + t) - top), 0.10 * a0, accent.r, accent.g, accent.b)
        ly = ly + 32
    end
    local r, g, blue = accent.r, accent.g, accent.b
    for i = 1, #BLOCKS do
        local b = BLOCKS[i]
        if b.z ~= z or b.y ~= y then
            b.z, b.y = z, y
            local by, bh = b[2] * 32 + 1, b[4] * 32 - 1
            b.top, b.bottom, b.inner = sy(by), sy(by + bh - t), sy(by + t)
            b.h = math.max(1, sy(by + bh) - b.top)
            b.th = math.max(1, b.inner - b.top)
            b.bh = math.max(1, sy(by + bh - t + t) - b.bottom)
            b.ih = math.max(1, sy(by + t + (bh - 2 * t)) - b.inner)
        end
        local a = 0.12 + 0.1 * math.sin(now * 1000 / 900 + (i - 1) * 1.7)
        local edge = (a + 0.08) * a0
        local bx, bw = b[1] * 32 - off + 1, b[3] * 32 - 1
        local left, right = sx(bx), sx(bx + bw - t)
        local width = math.max(1, sx(bx + bw) - left)
        ui:drawRect(left, b.top, width, b.h, a * 0.5 * a0, r, g, blue)
        ui:drawRect(left, b.top, width, b.th, edge, r, g, blue)
        ui:drawRect(left, b.bottom, width, b.bh, edge, r, g, blue)
        ui:drawRect(left, b.inner, math.max(1, sx(bx + t) - left), b.ih, edge, r, g, blue)
        ui:drawRect(right, b.inner, math.max(1, sx(bx + bw - t + t) - right), b.ih, edge, r, g, blue)
    end
    -- (its left side fades into the head)
    local g = tex("media/ui/firstrun/hgrad.png")
    if g then ui:drawTextureScaled(g, x, y, math.floor(w * 0.45 + 0.5), h, a0, bg.r, bg.g, bg.b) end
    T.unclip(ui)
end

-- The menu cards' light and their burst (the author 16.11): a glow held while the mouse stays - warm round the camp's
-- fire, cold from the bar's windows; a burst as the mouse comes in, flying out of the picture over the window: sparks
-- off the camp's fire, a gust of snow blown out of the bar's two windows and its door, carried off by the wind ----------
local BAR_HOLES = {{560, 272, 228, 248}, {988, 272, 212, 248}, {1360, 320, 80, 200}}
local PS, PSN = {}, 0
local FIRE_A, FIRE_B = {r = 1, g = 150 / 255, b = 60 / 255}, {r = 1, g = 120 / 255, b = 40 / 255}
local SNOW_A, SNOW_B = {r = 170 / 255, g = 210 / 255, b = 240 / 255}, {r = 140 / 255, g = 190 / 255, b = 230 / 255}
local SPARK = {r = 1, g = 1, b = 1}

local function spawn()
    PSN = PSN + 1
    local p = PS[PSN]
    if not p then p = {} PS[PSN] = p end
    return p
end

--- A menu card's state for its light: k (0..1, held while the mouse stays), was, gust, acc.
function P.newFx(kind) return {kind = kind, k = 0, was = false, gust = 0, acc = 0} end

--- Step the bursts: `f` a card's state, `hot` the mouse on it, the picture's box (screen) and the window's scale.
function P.fxStep(f, hot, bx, by, bw, bh, z, dt)
    f.k = hot and math.min(1, f.k + dt / 0.35) or math.max(0, f.k - dt / 0.5)
    if hot and not f.was then f.gust = 1 end
    f.was = hot
    f.bx, f.by, f.bw, f.bh = bx, by, bw, bh
    if f.gust <= 0 then return end
    local fire = f.kind == "camp"
    local rate = (fire and 220 or 420) * f.gust
    f.gust = math.max(0, f.gust - dt / (fire and 0.45 or 0.7))
    f.acc = f.acc + dt * rate
    while f.acc >= 1 do
        f.acc = f.acc - 1
        local p = spawn()
        if fire then
            local ang = -math.pi / 2 + (ZombRandFloat(0, 1) - 0.5) * 2.2
            local sp = (160 + ZombRandFloat(0, 1) * 300) * z
            p.fire, p.x = true, bx + bw * (0.558 + (ZombRandFloat(0, 1) - 0.5) * 0.06)
            p.y = by + bh * (0.62 + ZombRandFloat(0, 1) * 0.04)
            p.vx, p.vy = math.cos(ang) * sp, math.sin(ang) * sp
            p.r, p.t, p.life, p.ph = (1 + ZombRandFloat(0, 1) * 1.6) * z, 0, 0.9 + ZombRandFloat(0, 1) * 1.1, ZombRandFloat(0, 1) * 6.28
        else
            local vk = math.max(bw / 1920, bh / 1080)
            local vx0, vy0 = bx + (bw - 1920 * vk) / 2, by + (bh - 1080 * vk) / 2
            local r = ZombRandFloat(0, 1)
            local hole = BAR_HOLES[r < 0.45 and 1 or (ZombRandFloat(0, 1) < 0.75 and 2 or 3)]
            local wk = 0.75 + ZombRandFloat(0, 1) * 0.5
            p.fire = false
            p.x = vx0 + (hole[1] + ZombRandFloat(0, 1) * hole[3]) * vk
            p.y = vy0 + (hole[2] + ZombRandFloat(0, 1) * hole[4]) * vk
            p.vx, p.vy = 40 * wk * z, 10 * z
            p.wx, p.wy = 380 * wk * z, (70 * wk + (ZombRandFloat(0, 1) - 0.5) * 60) * z
            p.r, p.t, p.life, p.ph = (0.45 + ZombRandFloat(0, 1) * 0.6) * z, 0, 0.55 + ZombRandFloat(0, 1) * 0.35, ZombRandFloat(0, 1) * 6.28
        end
    end
end

--- The glow inside a menu card's picture (under its burst), while the mouse is on it.
function P.fxGlow(ui, f, a)
    if f.k <= 0 or not f.bx then return end
    local g = tex("media/ui/firstrun/glow.png")
    if not g then return end
    local k = f.k * f.k * (3 - 2 * f.k)
    local bx, by, bw, bh = f.bx, f.by, f.bw, f.bh
    local fire = f.kind == "camp"
    local gx, gy, R = bx + bw * 0.558, by + bh * 0.64, bw * 0.6
    if not fire then
        local vk = math.max(bw / 1920, bh / 1080)
        gx, gy, R = bx + (bw - 1920 * vk) / 2 + 900 * vk, by + (bh - 1080 * vk) / 2 + 420 * vk, bw * 0.75
    end
    local A = (fire and 0.19 or 0.16) * k * a
    -- (two tints as the mockup's stops: its inner half one colour, its outer the other)
    local c1, c2 = fire and FIRE_A or SNOW_A, fire and FIRE_B or SNOW_B
    T.clip(ui, bx, by, bw, bh)
    ui:drawTextureScaled(g, gx - R, gy - R, R * 2, R * 2, A, c2.r, c2.g, c2.b)
    ui:drawTextureScaled(g, gx - R * 0.5, gy - R * 0.5, R, R, A * 0.6, c1.r, c1.g, c1.b)
    T.unclip(ui)
end

--- The bursts' flight and drawing (over the whole window), dt in s; sw, sh the screen.
function P.fxDraw(ui, dt, sw, sh, a)
    if PSN == 0 then return end
    local streak, flake = tex("media/ui/firstrun/streak.png"), tex("media/ui/firstrun/flake.png")
    local n = 0
    for i = 1, PSN do
        local p = PS[i]
        p.t = p.t + dt
        if p.fire then
            p.vy = p.vy + 260 * dt * (p.r > 0 and 1 or 1)
            p.vx = p.vx + math.sin(p.t * 7 + p.ph) * 120 * dt
            p.vx, p.vy = p.vx * (1 - 0.6 * dt), p.vy * (1 - 0.6 * dt)
        else
            local pull = 1 - math.exp(-4 * dt)
            p.vx = p.vx + (p.wx - p.vx) * pull
            p.vy = p.vy + (p.wy - p.vy) * pull
            p.vy = p.vy + math.sin(p.t * 7 + p.ph) * 260 * dt
            p.vx = p.vx + math.cos(p.t * 5 + p.ph * 1.7) * 160 * dt
        end
        p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
        if p.t <= p.life and p.x > -50 and p.x < sw + 50 and p.y > -50 and p.y < sh + 50 then
            n = n + 1
            PS[i], PS[n] = PS[n], p
            local u = p.t / p.life
            local r = p.r * (1 + u * (p.fire and 2.2 or 1.2))
            if p.fire then
                -- a hot streak cooling from yellow to red, flickering, along its flight
                local fl = 0.75 + 0.25 * math.sin(p.t * 35 + p.ph)
                local al = math.min(1, p.t / 0.04) * (1 - u * u) * fl * a
                SPARK.g, SPARK.b = (215 - 165 * u) / 255, (110 - 100 * u) / 255
                if streak then
                    local x2, y2 = p.x - p.vx * 0.022, p.y - p.vy * 0.022
                    local dx, dy = p.x - x2, p.y - y2
                    local len = math.sqrt(dx * dx + dy * dy)
                    if len < 0.01 then dx, dy, len = 1, 0, 1 end
                    local nx, ny = -dy / len * r / 2, dx / len * r / 2
                    local ex, ey = dx / len * r / 2, dy / len * r / 2
                    T.quad(ui, streak, x2 - ex + nx, y2 - ey + ny, p.x + ex + nx, p.y + ey + ny, p.x + ex - nx, p.y + ey - ny,
                        x2 - ex - nx, y2 - ey - ny, SPARK, al)
                end
            elseif flake then
                -- soft grey-blue flakes, blurred along their flight
                local al = math.min(1, p.t / 0.1) * (1 - u) * (0.5 + 0.45 * p.ph / 6.28) * a
                local sz = r * 3.2
                local spd = math.sqrt(p.vx * p.vx + p.vy * p.vy)
                local steps = math.min(5, 1 + math.floor(spd / (160 * (sw / 1920))))
                for j = 0, steps - 1 do
                    local q = j / steps
                    ui:drawTextureScaled(flake, p.x - p.vx * 0.012 * j - sz / 2, p.y - p.vy * 0.012 * j - sz / 2, sz, sz,
                        math.min(1, al * (1 - q) * 1.6 / math.sqrt(steps)), 1, 1, 1)
                end
            end
        end
    end
    PSN = n
end
function P.fxClear() PSN = 0 end

-- The settings' pictures (KnoxSettingsPics, settings_v2 - the author 2026-11-17) draw with the same kit -------------------
-- Keep the same table on DEV reload so every settings scene uses the same drawing origin.
P.kit = P.kit or {}
for name, value in pairs({at = at, sx = sx, sy = sy, box = box, frame = frame, txt = txt, measure = measure, tex = tex, icon = icon, num = num,
    tile = tile, heldTile = heldTile, cells = cells, gridFrame = gridFrame, hbutton = hbutton, lootRow = lootRow, lootHeader = lootHeader, lay = lay,
    settled = settled, drawCurrent = drawCurrent, searchPlan = searchPlan, findSec = findSec, openAt = openAt, take = take,
    fits = fits,
    mix = mix, font = font, rnd = rnd, CS = CS, SH = SH, GT = GT, LP = LP, W = W, GOOD = GOOD, WARN = WARN, BAD = BAD,
    vpHeight = vpHeight, VZ = VZ, CUP = CUP, KITCHEN_N = KITCHEN_N}) do
    P.kit[name] = value
end
--- The kit's origin and scale now (the picture's (0, 0) on the screen, its pixels to one of the picture's).
function P.kit.origin() return OX, OY, K end
