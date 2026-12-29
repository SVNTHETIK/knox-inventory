-- The settings' live pictures (KnoxSettingsCards; the author 2026-11-17: "добавляй настройки в игру" - the mockup
-- .claude/mockups/settings_v2, its DEMO.*): each is the mockup's canvas drawing, 1:1, in the card's picture - the
-- mockup's pixels (1080p) times the window's scale, the game's own tiles, icons, fonts. The kit (tiles, the loot
-- column, the grids) is the first run's (KnoxFirstRunPics.kit); the bag, the search and the crosshair panel are its
-- pictures too.
--   size     the pockets and a satchel at the size of bags and pockets
--   scatter  a crate opened: its things at random places, or in rows
--   home     a can of beans taken out to be eaten and coming back - to its own cell, or to another
--   loot     the surroundings column of a kitchen: all around, or only the fridge opened
--   skin, custom  a kitchen cupboard opened in the skin chosen / in the custom colour
--   alpha    three rows of the equipment and the satchel over the main menu, at the opacities the sliders make
--   hhide    the hotbar at the screen's foot, sliding away and back
--   anim     the loot screen going from one container to another and back
--   sounds   a cupboard searched and a torch moved in a satchel, rings out of each sound (heard under the mouse)
--   music    two car radios (the dashboard's own), rings round the one shared and the one heard
--   news     the main menu's news corner over the bar, fading away when off
--   camp, bar  the camp's recording; the winter bar at its high quality and without
-- Drawn from the window's prerender: no tables or strings made per frame (all kept).

require "Knox/KnoxTheme"
require "Knox/KnoxFirstRunPics"

KnoxSettingsPics = KnoxSettingsPics or {}
local D = KnoxSettingsPics
D.ready = false
local T = KnoxTheme
local P = KnoxFirstRunPics
local K = P.kit
local CS, GT, LP = K.CS, K.GT, K.LP

local function clamp01(v) return math.max(0, math.min(1, v)) end
local function easeIO(k) k = clamp01(k) if k < 0.5 then return 2 * k * k end return 1 - (-2 * k + 2) ^ 2 / 2 end

--- The scene sw x sh (the picture's pixels) at size k, in the middle of the box x, y, w, h (screen) at the scale z.
local function placeAt(ui, x, y, w, h, z, sw, sh, k)
    local s = z * k
    K.at(ui, math.floor(x + (w - sw * s) / 2 + 0.5), math.floor(y + (h - sh * s) / 2 + 0.5), s)
end
--- The picture's backdrop: the screen's colour over the box.
function D.backdrop(ui, x, y, w, h, z, gridColor)
    K.at(ui, x, y, z)
    K.box(0, 0, w / z, h / z, T.color.screen)
    local width, height = w / z, h / z
    gridColor = gridColor or T.color.accent
    for i = (width / 2) % CS, width, CS do K.box(i, 0, 1, height, gridColor, 0.06) end
    for i = (height / 2) % CS, height, CS do K.box(0, i, width, 1, gridColor, 0.06) end
end
local backdrop = D.backdrop
--- (the mockup's loop: the picture fades out and starts again)
local function cycleOpacity(t, len)
    return math.max(0, math.min(1, t / 0.2, (len - t) / 0.3))
end
local function loopFade(ui, x, y, w, h, z, t, TT)
    local f = cycleOpacity(t, TT)
    if f < 1 then
        K.at(ui, x, y, z)
        K.box(0, 0, w / z, h / z, T.color.screen, 1 - math.max(0, f))
    end
end

-- UIElement calls render after its children. A single veil fades both the
-- inline picture and any real Knox windows hosted by the settings panel.
local function recordCycleFade(ui, x, y, w, h, t, len)
    local a = 1 - cycleOpacity(t, len)
    if a <= 0 then
        if ui.previewFade then ui.previewFade.a = 0 end
        return
    end
    local b = ui.knoxClipBound
    local left, top = b and math.max(x, b[1]) or x, b and math.max(y, b[2]) or y
    local right, bottom = b and math.min(x + w, b[1] + b[3]) or x + w, b and math.min(y + h, b[2] + b[4]) or y + h
    local f = ui.previewFade or {}
    ui.previewFade = f
    f.x, f.y, f.w, f.h, f.a = left, top, right - left, bottom - top, a
end

function D.drawCycleFade(ui)
    local f = ui.previewFade
    if f and f.a > 0 and f.w > 0 and f.h > 0 then
        T.rect(ui, f.x, f.y, f.w, f.h, T.color.screen, f.a)
    end
end
--- A clock for a picture, started again when `sig` changes (a setting it shows).
local function clock(st, sig, now)
    if st.sig ~= sig or not st.t0 then st.sig, st.t0 = sig, now end
    return now - st.t0
end
local function I(icon, cat, w, h, n) return {icon = icon, cat = cat, w = w, h = h, n = n or 0} end

-- The words (made once a language: D.words) -------------------------------------------------------------------------
local W = {}
function D.words()
    W.kg = getText("IGUI_Knox_Kg")
    W.crate = T.upper(getText("IGUI_ContainerTitle_crate"))
    W.pockets = T.upper(getText("IGUI_Knox_Pockets"))
    local ok, nm = pcall(getItemNameFromFullType, "Base.Bag_Satchel")
    W.satchel = T.upper((ok and nm) or "Satchel")
    ok, nm = pcall(getItemNameFromFullType, "Base.Bag_Schoolbag")
    W.school = T.upper((ok and nm) or "School Bag")
    W.eats = T.upper(getText("IGUI_KnoxSC_HomeEats"))
    W.nowVp, W.nowCam = getText("IGUI_KnoxSC_Scope_NowVp"), getText("IGUI_KnoxSC_Scope_NowCam")
    ok, nm = pcall(getItemNameFromFullType, "Base.FirstAidKit")
    W.aid = T.upper((ok and nm) or "First Aid Kit")
    ok, nm = pcall(getItemNameFromFullType, "Base.Bullets9mm")
    W.ammo = (ok and nm) or "9mm Rounds"
    W.split, W.cancel, W.confirm = T.upper(getText("IGUI_Knox_Split")), T.upper(getText("IGUI_Knox_Cancel")), T.upper(getText("IGUI_Knox_OK"))
    W.room = {}
    for _, r in ipairs(D.ROOM) do W.room[r.id] = getText("IGUI_ContainerTitle_" .. r.id) end
    W.fridgeCaps, W.floorCaps = T.upper(W.room.fridge), T.upper(W.room.floor)
    W.moduleBag = T.upper(getText("IGUI_Knox_Slot_back"))
    W.meter, W.used, W.size, W.found = {}, {}, {}, {}
    W.yourCar, W.carNear, W.newsNew = nil, nil, nil
    W.slot = {}
    for _, k in ipairs({"head", "face", "torso", "back", "rig", "belt"}) do W.slot[k] = T.upper(getText("IGUI_Knox_Slot_" .. k)) end
    W.microCaps = T.upper(W.room.microwave)
    W.counterCaps = T.upper(W.room.counter)
    -- (the menu under the see-through pictures: the place the main menu shows - read once a window)
    local ok, pl = pcall(KnoxMenuPlace and KnoxMenuPlace.current or function() return "camp" end)
    W.place = ok and pl == "bar" and "bar" or "camp"
end
local function meterText(kg, cap)
    local key = math.floor(kg * 10 + 0.5) * 1000 + cap
    local s = W.meter[key]
    if not s then
        s = tostring(math.floor(kg * 10 + 0.5) / 10) .. "/" .. cap .. " " .. W.kg
        W.meter[key] = s
    end
    return s
end
local function usedText(n, total)
    local key = n * 1000 + total
    local s = W.used[key]
    if not s then s = n .. "/" .. total W.used[key] = s end
    return s
end
local function sizeText(w, h)
    local key = w * 1000 + h
    local s = W.size[key]
    if not s then s = w .. "x" .. h W.size[key] = s end
    return s
end

-- A section's header in the inventory column (KnoxInventoryPanel, T.sectionH 24 at 1080p): the fold button at the
-- right end, Sort left of it, then the meters - the weight (good / warn / bad) and 12 px left of it the cells in sand,
-- ten cubes each (five where ten would cut the name); the pockets: their size only; the name in capitals at the left
local SHI = 24
local function smeter(right, y, frac, text, c, n, draw, smooth)
    local tw = K.measure(text, 15, 500)
    local cu, gap = math.max(5, math.floor(SHI * 0.22)), 2
    local w = n * cu + (n - 1) * gap
    local x = right - tw - 6 - w
    if not draw then return x end
    K.txt(text, right, y + SHI / 2, 15, 500, T.color.dim, "right")
    local lit = frac > 0 and math.max(1, math.min(n, math.ceil(frac * n - 1e-6))) or 0
    local cy = y + math.floor((SHI - cu) / 2)
    for i = 0, n - 1 do
        local bx = x + i * (cu + gap)
        if smooth then
            K.box(bx, cy, cu, cu, T.color.border)
            local fill = clamp01(frac * n - i)
            if fill > 0 then K.box(bx, cy, cu, cu, c, fill) end
        else
            K.box(bx, cy, cu, cu, i < lit and c or T.color.border)
        end
    end
    return x
end
local function bothMeters(right, y, kg, cap, used, total, n, draw, kgFill, cellFill)
    local f = kgFill or kg / cap
    local c = f > 1 and K.BAD or (f >= 0.8 and K.WARN or K.GOOD)
    local x = smeter(right, y, f, meterText(kg, cap), c, n, draw, kgFill ~= nil)
    return smeter(x - 12, y, cellFill or used / total, usedText(used, total), T.color.accent, n, draw, cellFill ~= nil)
end
local function sectionHead(x, y, w, name, size, kg, cap, used, total, bgA, ui, marquee, kgFill, cellFill, foldHot)
    local c = T.color
    K.box(x, y, w, SHI, c.header, bgA)
    local bs = SHI - 8
    local bx = x + w - bs - 4
    local sx_ = bx - bs - 4
    K.box(bx, y + 4, bs, bs, c.buttonBg)
    K.hbutton(bx, y + 4, bs, "down", foldHot and c.accent or c.text, c.tileEdge)
    K.hbutton(sx_, y + 4, bs, "sort", c.text, c.tileEdge)
    local right = sx_ - 6
    local nameRight = right
    if size then
        nameRight = right - K.measure(size, 15, 500) - 5
        K.txt(size, right, y + SHI / 2, 15, 500, c.dim, "right")
    else
        local n = bothMeters(right, y, kg, cap, used, total, 10, false) - x < K.measure(name, 14, 600, 1.2) + 26 and 5 or 10
        nameRight = bothMeters(right, y, kg, cap, used, total, n, true, kgFill, cellFill) - 5
    end
    local room = nameRight - x - 8
    if marquee and room > 0 then
        local _, _, scale = K.origin()
        local font = K.font("head", 14 * scale)
        local left, top = K.sx(x + 8), K.sy(y)
        local width = K.sx(nameRight) - left
        local _, ty = T.inkOrigin(name, left, top, width, math.max(1, K.sy(y + SHI) - top), font)
        T.marquee(ui, marquee, name, left, ty, width, c.text, font, 1, ui.knoxClipBound)
    elseif K.measure(name, 14, 600, 1.2) <= room then
        K.txt(name, x + 8, y + SHI / 2, 14, 600, c.text, "left", 1, 1.2)
    elseif room > 0 then
        local _, _, scale = K.origin()
        K.txt(T.fit(name, K.font("head", 14 * scale), math.floor(room * scale)), x + 8, y + SHI / 2, 14, 600, c.text)
    end
end

function D.moduleInventoryHead(x, w, floor)
    sectionHead(x, 0, w, floor and W.floorCaps or W.moduleBag, sizeText(floor and 5 or 7, 4))
end

-- The satchel (Bag_Satchel: the family "satchel" 6x3 / 3x2) in the inventory column
local SAT = {gap = math.max(4, math.floor(CS * 0.2 + 0.5)), w0 = 6 * CS, w1 = 3 * CS}
local function satchelH(mainH) return mainH * CS + SAT.gap + 2 * CS end
local function frontX() return math.floor((SAT.w0 - SAT.w1) / 2) end

-- Размер сумок и карманов: the pockets (hands 4 + jeans 4 cells, each times the slider, rounded; 4 wide, the last row
-- only as far as the cells go - KnoxGrid.pockets) and under them the satchel, its main room grown or shrunk by whole
-- rows (KnoxBagShapes.scaled: round(24 x (scale - 1) / 6) rows) ----------------------------------------------------
local POCKET_IN = {{I("Item_Lighter", "misc", 1, 1), 0, 0}, {I("Item_Pills", "med", 1, 1), 1, 0}}
local SIZE_IN = {{I("Item_Bandage", "med", 1, 1, 4), 0, 0}, {I("Item_Beans", "food", 1, 1), 1, 0}, {I("Item_Cheese", "food", 1, 1), 2, 0},
    {I("Item_Matches", "misc", 1, 1), 3, 0}}
local SIZE_FRONT = {{I("Item_PistolAmmo", "ammo", 1, 1, 38), 0, 0}, {I("Item_Battery", "tool", 1, 1, 6), 1, 0}}
local SZ = {}
local function sizeScene(sc)
    local pc = math.max(1, math.floor(4 * sc + 0.5)) * 2
    SZ.pc, SZ.prow = pc, math.ceil(pc / 4)
    SZ.mainH = math.max(1, 3 + math.floor(24 * (sc - 1) / 6 + 0.5))
    SZ.y2 = SHI + GT + SZ.prow * CS + 1 + 12
    SZ.sw = 8 * CS + 1
    SZ.sh = SZ.y2 + SHI + GT + satchelH(SZ.mainH) + 1
    return SZ
end
--- The size of bags and pockets now: the server's in a game with others (KnoxNet), else the slider's.
local function gridScale()
    if KnoxNet and KnoxNet.mp() and KnoxNet.scale then return KnoxNet.scale end
    return T.look("grid.scale")
end
--- The size picture's height at the slider's value (it grows with the satchel).
function D.sizeH() return math.max(352, math.ceil(sizeScene(gridScale() / 100).sh) + 28) end

function D.size(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local s = sizeScene(gridScale() / 100)
    placeAt(ui, x, y, w, h, z, s.sw, s.sh, 1)
    local HW = s.sw
    sectionHead(0, 0, HW, W.pockets, sizeText(4, s.prow))
    local py = SHI + GT
    local full, part = math.floor(s.pc / 4), s.pc % 4
    if part == 0 then
        K.cells(0, py, 4, full * CS, true, 3)
    elseif full == 0 then
        K.cells(0, py, part, CS, true, 3)
    else
        K.cells(0, py, 4, full * CS, false)
        K.cells(0, py + full * CS, part, CS, false)
        -- One stepped rim around the pockets, with no extra border across the joined rows.
        local left, top = K.sx(0), K.sy(py)
        local right, step = K.sx(4 * CS), K.sy(py + full * CS)
        local notch, bottom = K.sx(part * CS), K.sy(py + (full + 1) * CS)
        local edge = T.color.border
        T.rect(ui, left - 2, top - 2, right - left + 5, 3, edge)
        T.rect(ui, left - 2, top + 1, 3, bottom - top - 1, edge)
        T.rect(ui, right, top + 1, 3, step - top - 1, edge)
        T.rect(ui, notch, step, right - notch + 3, 3, edge)
        T.rect(ui, notch, step + 3, 3, bottom - step - 3, edge)
        T.rect(ui, left - 2, bottom, notch - left + 5, 3, edge)
    end
    for _, e in ipairs(POCKET_IN) do K.tile(e[2] * CS, py + e[3] * CS, e[1]) end
    local cellsN = 6 * s.mainH + 6
    sectionHead(0, s.y2, HW, W.satchel, nil, 2.3, 12, 6, cellsN)
    local bx, by = math.floor((HW - SAT.w0) / 2), s.y2 + SHI + GT
    local fx, fy = bx + frontX(), by + s.mainH * CS + SAT.gap
    K.cells(bx, by, 6, s.mainH * CS, true, 3)
    K.cells(fx, fy, 3, 2 * CS, true, 3)
    for _, e in ipairs(SIZE_IN) do K.tile(bx + e[2] * CS, by + e[3] * CS, e[1]) end
    for _, e in ipairs(SIZE_FRONT) do K.tile(fx + e[2] * CS, fy + e[3] * CS, e[1]) end
end

-- Беспорядок: a crate opened (its things just found) - at random places, or in rows; opened anew each loop -----------
local CRATE = {I("Item_Plank", "mat", 5, 1), I("Item_Hammer", "tool", 1, 2), I("Item_Wrench", "tool", 1, 2), I("Item_Nails", "mat", 1, 1, 40),
    I("Item_DuctTape", "mat", 1, 1), I("Item_Screwdriver", "tool", 1, 1), I("Item_Pliers", "tool", 1, 2), I("Item_Battery", "tool", 1, 1, 3)}
function D.scatter(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local cols, vis = 6, 4
    local gw = cols * CS + 1
    placeAt(ui, x, y, w, h, z, gw, LP.headH + vis * CS + 1, 1)
    local on = T.switch("scatter")
    local s = clock(st, on, now)
    local TT = 4.2
    local loop = math.floor(s / TT)
    local t = s - loop * TT
    if st.loop ~= loop or st.on ~= on then
        st.loop, st.on = loop, on
        st.laid = K.lay(CRATE, cols, vis, on, 3 + loop * 29)
    end
    K.lootHeader(0, 0, gw, W.crate, sizeText(cols, vis), nil, nil, nil, 3)
    K.cells(0, LP.headH, cols, vis * CS, true, 3)
    for _, e in ipairs(st.laid) do K.settled(e.x * CS, LP.headH + e.y * CS, e.t, t - K.openAt(e.y)) end
    loopFade(ui, x, y, w, h, z, t, TT)
end

-- Память предметов (the author 16.11: "визуализировать, что консерва уходит, потому что её кушают"): a can of beans
-- taken out to be eaten flies to the plate at the right ("the hero eats", a bar filling as it goes), then comes back
-- half eaten. On: its cell waits for it under a grey silhouette (KnoxGridView drawHeld) and it comes back to it. Off:
-- nothing keeps its cell - it comes back to the main room's bottom right cell ------------------------------------------
local HOME_IN = {{I("Item_WaterBottle", "food", 1, 2), 1, 0}, {I("Item_FirstAid", "med", 2, 2), 2, 0}, {I("Item_Flashlight", "tool", 1, 2), 4, 0},
    {I("Item_Pills", "med", 1, 1), 5, 0}, {I("Item_Lighter", "misc", 1, 1), 0, 2}, {I("Item_Matches", "misc", 1, 1), 1, 2},
    {I("Item_Cheese", "food", 1, 1), 2, 2}, {I("Item_Bandage", "med", 1, 1, 4), 3, 2}}
local HOME_FRONT = {{I("Item_PistolAmmo", "ammo", 1, 1, 38), 0, 0}, {I("Item_Battery", "tool", 1, 1, 6), 1, 0}, {I("Item_DuctTape", "mat", 1, 1), 2, 1}}
local BEANS = I("Item_Beans", "food", 1, 1)
local HM = {out = 1.0, fly = 0.35, eaten = 4.6, back = 4.8, T = 8.6}
local EAT_W, EAT_GAP = 132, 18
local HELD_BG = {r = 42 / 255, g = 45 / 255, b = 44 / 255}
local HELD_LINE = {r = 110 / 255, g = 115 / 255, b = 112 / 255}

--- KnoxGridView:drawHeld - a grey plate, the thing's own picture faded, a grey veil, a 2 px dashed frame (4 on, 3 off).
local function heldSide(at, fixed, len, hor)
    local dash, gap, th = 4, 3, 2
    local n = math.max(1, math.floor((len + gap) / (dash + gap) + 0.5))
    local ink = len - gap * (n - 1)
    local base = math.floor(ink / n)
    local extra = ink - base * n
    local from = math.floor((n - extra) / 2)
    local p = at
    for i = 0, n - 1 do
        local d = base + ((i >= from and i < from + extra) and 1 or 0)
        if hor then K.box(p, fixed, d, th, HELD_LINE, 0.9) else K.box(fixed, p, th, d, HELD_LINE, 0.9) end
        p = p + d + gap
    end
end
local function heldPlace(x, y, pw, ph, t)
    K.box(x, y, pw, ph, HELD_BG, 0.2)
    K.icon(t.icon, x, y, pw, ph, 0.85, 0, 0.5)
    K.box(x, y, pw, ph, HELD_BG, 0.45)
    heldSide(x, y, pw, true)
    heldSide(x, y + ph - 2, pw, true)
    heldSide(y, x, ph, false)
    heldSide(y, x + pw - 2, ph, false)
end
--- The mockup's plate "the hero eats": the can's bar filling up to its middle mark (half of it is eaten).
local function eatPlate(x, y, h, prog, a)
    local c = T.color
    K.box(x, y, EAT_W, h, c.header, a)
    K.frame(x, y, EAT_W, h, c.tileEdge, 1, a)
    K.txt(W.eats, x + EAT_W / 2, y + 16, 14, 600, c.dim, "centre", a, 1.2)
    local bw, by = EAT_W - 28, y + h - 20
    local half = math.floor(bw / 2)
    K.box(x + 14, by, bw, 6, c.cell, a)
    K.box(x + 14, by, math.floor(half * clamp01(prog) + 0.5), 6, c.accent, a)
    K.box(x + 14 + half - 1, by - 3, 2, 12, c.text, a)
end
local function lerp(a, b, k) return math.floor(a + (b - a) * easeIO(k) + 0.5) end

function D.home(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local HW = 8 * CS + 1
    local mainH = 3
    local bx = math.floor((HW - SAT.w0) / 2)
    local gy = SHI + GT
    local sh, sw = gy + satchelH(mainH) + 1, HW + EAT_GAP + EAT_W
    placeAt(ui, x, y, w, h, z, sw, sh, 1)
    local on = T.switch("home")
    local t = clock(st, on, now) % HM.T
    local away = t >= HM.out and t < HM.back + HM.fly
    local inBag = not away
    local used = 13 + 3 + (inBag and 1 or 0)
    local kg = 5.2 + (inBag and (t >= HM.eaten and 0.2 or 0.4) or 0)
    sectionHead(0, 0, HW, W.satchel, nil, kg, 12, used, 24)
    local fx, fy = bx + frontX(), gy + mainH * CS + SAT.gap
    K.cells(bx, gy, 6, mainH * CS, true, 3)
    K.cells(fx, fy, 3, 2 * CS, true, 3)
    for _, e in ipairs(HOME_IN) do K.tile(bx + e[2] * CS, gy + e[3] * CS, e[1]) end
    for _, e in ipairs(HOME_FRONT) do K.tile(fx + e[2] * CS, fy + e[3] * CS, e[1]) end
    if away and on then heldPlace(bx + 1, gy + 1, CS - 1, CS - 1, BEANS) end
    -- the plate at the right, in the middle of the main room's height; the can flying to it and back
    local px, ph = HW + EAT_GAP, 112
    local py = gy + math.floor((3 * CS + 1 - ph) / 2)
    local tx, ty = px + math.floor((EAT_W - CS) / 2) - 1, py + 30
    local plateA = clamp01((t - HM.out) / 0.2) * (1 - clamp01((t - HM.back - HM.fly) / 0.25))
    if plateA > 0 then eatPlate(px, py, ph, (t - HM.out - HM.fly) / (HM.eaten - HM.out - HM.fly), plateA) end
    if t < HM.out then K.tile(bx, gy, BEANS)
    elseif t < HM.back then
        local k = (t - HM.out) / HM.fly
        K.tile(lerp(bx, tx, k), lerp(gy, ty, k), BEANS)
    else
        local k = (t - HM.back) / HM.fly
        local dx, dy = bx + (on and 0 or 5) * CS, gy + (on and 0 or 2) * CS
        K.tile(lerp(tx, dx, k), lerp(ty, dy, k), BEANS)
    end
    loopFade(ui, x, y, w, h, z, t, HM.T)
end

-- Окружение: the column as the game lists a kitchen (all around: the fridge, its freezer, the cupboard, the stove, the
-- microwave, the floor), the fridge chosen; "only the opened one": that fridge, its freezer and the floor. The rows
-- come and go smoothly (the author 16.11), the others sliding to their places --------------------------------------
D.ROOM = {
    {id = "fridge", icon = "media/ui/Container_Fridge.png", seen = true, count = 10, active = true, only = true},
    {id = "freezer", icon = "media/ui/Container_Freezer.png", seen = false, only = true},
    {id = "counter", icon = "media/ui/Container_Counter.png", seen = true, count = 18},
    {id = "stove", icon = "media/ui/Container_Oven.png", seen = false},
    {id = "microwave", icon = "media/ui/Container_Microwave.png", seen = true, count = 0},
    {id = "floor", icon = "media/ui/Container_Floor.png", seen = true, count = 2, only = true},
}
local FRIDGE = {I("Item_Milk", "food", 1, 1), I("Item_Ham", "food", 1, 2), I("Item_Butter", "food", 1, 1), I("Item_Cheese", "food", 1, 1),
    I("Item_Egg", "food", 1, 1), I("Item_Egg", "food", 1, 1), I("Item_Lettuce", "food", 1, 1), I("Item_Steak", "food", 2, 2),
    I("Item_Bacon", "food", 1, 1), I("Item_Ketchup", "food", 1, 2)}
local FRIDGE_AT = {{0, 0}, {5, 0}, {2, 0}, {4, 1}, {0, 2}, {1, 3}, {5, 3}, {2, 2}, {4, 3}, {1, 0}}
local NOTE_H = 26

function D.loot(ui, st, x, y, w, h, z, now, dt)
    backdrop(ui, x, y, w, h, z)
    local cols, vis = 6, 4
    local gw = cols * CS + 1
    local sw, sh = LP.gridX + gw, #D.ROOM * (LP.rowH + LP.gap) - LP.gap
    local val = T.choice("loot.scope")
    placeAt(ui, x, y, w, h - (val == "auto" and NOTE_H * z or 0), z, sw, sh, 1)
    -- auto: Viewpoint's own camera and the ordinary one by turns (the mockup's; in the game - as the camera is)
    local animate = T.animOn()
    local vpCam = val == "opened" or (val == "auto" and animate and math.floor(now / 3.2) % 2 == 0)
    st.vis = st.vis or {}
    st.rolls = st.rolls or {}
    local ry = 0
    for i, e in ipairs(D.ROOM) do
        local want = (not vpCam or e.only) and 1 or 0
        local v0 = st.vis[i] or want
        -- (a row already where it should be stays: it went a frame's step back and forth before, and the rows' sum
        -- under it - the floor, the last - shook by a pixel, the author 17.11)
        local v = want > v0 and math.min(1, v0 + dt / 0.25) or (want < v0 and math.max(0, v0 - dt / 0.25) or v0)
        st.vis[i] = animate and v or want
        local k = easeIO(st.vis[i])
        if k > 0 then
            if k < 1 then T.uiPartAlpha(k) end
            st.rolls[i] = st.rolls[i] or {}
            K.lootRow(0, math.floor(ry + 0.5), W.room[e.id], e.icon, e.active, e.seen, e.seen and e.count or nil, 0, e.seen and 1 or 0, st.rolls[i])
            if k < 1 then T.uiPartAlpha(1) end
        end
        ry = ry + (LP.rowH + LP.gap) * k
    end
    K.lootHeader(LP.gridX, 0, gw, W.fridgeCaps, sizeText(cols, vis), nil, nil, nil, 3)
    K.cells(LP.gridX, LP.headH, cols, vis * CS, true, 3)
    for i, t in ipairs(FRIDGE) do K.tile(LP.gridX + FRIDGE_AT[i][1] * CS, LP.headH + FRIDGE_AT[i][2] * CS, t) end
    if val == "auto" then
        K.at(ui, x, y, z)
        K.txt(vpCam and W.nowVp or W.nowCam, w / z / 2, h / z - 16, 14, 500, T.color.dim, "centre", 0.75)
    end
end

--- The crosshair panel's picture height at the slider's size (the panel grows with it).
function D.vpH(panel)
    local scale = T.look("vp.scale") / 100
    if panel then return math.max(352, math.ceil((K.vpHeight() + 34) * scale)) end
    -- The loot scope example keeps its original 179 px scene (author, 2026-12-29).
    return math.max(352, math.ceil((179 + 6) * scale) + 28)
end

-- The page «Вид» ---------------------------------------------------------------------------------------------------------
-- Скин / Свой цвет: a kitchen cupboard opened, as the loot screen shows it (the first run's picture at its own size) -
-- in the skin chosen; the custom colour's in the custom skin whatever is worn
function D.skin(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    P.skin(ui, st, x, y, w, h, z, now, T.skinChosen(), true)
end
local CUSTOM, SAVED = {}, {}
local function wear(pal, keep)
    for k, c in pairs(T.color) do
        local v = pal[k]
        if v and type(c) == "table" and c.r then
            local s = keep[k]
            if not s then s = {} keep[k] = s end
            s.r, s.g, s.b = c.r, c.g, c.b
            c.r, c.g, c.b = v.r, v.g, v.b
        end
    end
end
local function unwear(keep)
    for k, s in pairs(keep) do
        local c = T.color[k]
        c.r, c.g, c.b = s.r, s.g, s.b
    end
end
function D.custom(ui, st, x, y, w, h, z, now)
    -- (its things settled from the start: the mockup's picture stands still)
    if not st.id then st.id, st.t0 = "custom", now - 9 end
    T.paletteOf("custom", CUSTOM)
    wear(CUSTOM, SAVED)
    -- Keep the backdrop grid visible even when the custom accent is dark (2026-12-10).
    backdrop(ui, x, y, w, h, z, T.color.bright)
    P.skin(ui, st, x, y, w, h, z, now, "custom", true)
    unwear(SAVED)
end

local function part(key) return T.look("look.all") * T.look(key) / 10000 end
--- The cells and dividers follow the sliders inside the settings preview's fixed frame.
local function cellsLook(x, y, cols, rows)
    local c = T.color
    local g = part("look.grid")
    local lw = T.look("look.line")
    local la = 0.34 + 0.66 * g
    local lo = math.floor((lw - 1) / 2)
    K.box(x, y, cols * CS, rows * CS, c.cell, g)
    for i = 1, cols - 1 do K.box(x + i * CS - lo, y, lw, rows * CS, c.line, la) end
    for j = 1, rows - 1 do K.box(x, y + j * CS - lo, cols * CS, lw, c.line, la) end
    K.gridFrame(x, y, cols * CS, rows * CS, 3)
end

-- Прозрачность: what each slider paints, whole (the author 16.11: "расположи всё так, чтобы всё помещалось"): three rows
-- of the equipment - three empty slots at the left, three worn at the right, the hero's box between them - and the
-- satchel under its header, each on its column's plate, in the middle of the picture, the menu round them
-- (KnoxEquipmentPanel at 1080p: the slot 84, 8 apart; KnoxEquipSlot drawSlotBody)
local EQ_S, EQ_G = 84, 8
local AL_PAD, AL_GAP, AL_ROWS = 12, 40, 3
local AL_EQH = AL_ROWS * EQ_S + (AL_ROWS - 1) * EQ_G
local AL_EQW = EQ_S * 2 + 12 * 2 + 252
local AL_BAGW = 8 * CS + 1
local AL_BAGH = SHI + GT + satchelH(3) + 1
local AL_H = math.max(AL_EQH, AL_BAGH)
local EQ_LEFT = {"head", "face", "torso"}
local EQ_RIGHT = {{"back", "Item_Hiking_Green"}, {"rig", "Item_ChestRig"}, {"belt", "Item_FannyPack"}}
local SATCHEL_IN = {}
for _, e in ipairs(HOME_IN) do table.insert(SATCHEL_IN, e) end
table.insert(SATCHEL_IN, {BEANS, 0, 0})

--- A slot: its cell at the slots' opacity; worn - the category's colour, the picture (0.8 of the room under the name);
--- the name small and dim at the top left; a 2 px frame round a worn one, 1 px tileEdge round an empty one.
local function eqSlot(ui, x, y, w, h, label, ic, slotA)
    local c = T.color
    local x0, y0 = K.sx(x), K.sy(y)
    local pw, ph = K.sx(x + w) - x0, K.sy(y + h) - y0
    local _, _, scale = K.origin()
    local thickness = math.max(1, math.floor((ic and 2 or 1) * scale + 0.5))
    K.box(x, y, w, h, c.cell, slotA)
    if ic then
        T.tileFill(ui, x0, y0, pw, ph, nil, T.category.clo, 1)
        K.icon(ic, x, y + 15, w, h - 15, 0.8, 0, 1)
    end
    K.txt(label, x + 5, y + 9, 12, 600, c.dim, "left", ic and 1 or 0.8)
    T.tileFrame(ui, x0, y0, pw, ph, ic and c.tileFrame or c.tileEdge, 1, thickness)
end
local function column(x, y, w, h, bg)
    if bg > 0 then K.box(x, y, w, h, T.color.window, bg) end
end
function D.alpha(ui, st, x, y, w, h, z, now)
    local bg = part("look.bg")
    local slotA, modelA = part("look.slot"), part("look.model")
    local c = T.color
    local pad = AL_PAD
    local Wd = AL_EQW + 2 * pad + AL_GAP + AL_BAGW + 2 * pad
    local x0, y0 = math.floor((w / z - Wd) / 2 + 0.5), math.floor((h / z - AL_H - 2 * pad) / 2 + 0.5)
    K.at(ui, x, y, z)
    -- the equipment's plate and its three rows
    column(x0, y0, AL_EQW + 2 * pad, AL_H + 2 * pad, bg)
    local ex, ey = x0 + pad, y0 + pad + math.floor((AL_H - AL_EQH) / 2)
    local mxx, mw = ex + EQ_S + 12, AL_EQW - 2 * EQ_S - 24
    K.box(mxx, ey, mw, AL_EQH, c.cell, modelA)
    K.frame(mxx, ey, mw, AL_EQH, c.border, 1)
    for i = 1, AL_ROWS do
        local sy_ = ey + (i - 1) * (EQ_S + EQ_G)
        eqSlot(ui, ex, sy_, EQ_S, EQ_S, W.slot[EQ_LEFT[i]], nil, slotA)
        eqSlot(ui, ex + AL_EQW - EQ_S, sy_, EQ_S, EQ_S, W.slot[EQ_RIGHT[i][1]], EQ_RIGHT[i][2], slotA)
    end
    -- the satchel's plate: its header, its compartments
    local px = x0 + AL_EQW + 2 * pad + AL_GAP
    column(px, y0, AL_BAGW + 2 * pad, AL_H + 2 * pad, bg)
    local hx, hy = px + pad, y0 + pad + math.floor((AL_H - AL_BAGH) / 2)
    sectionHead(hx, hy, AL_BAGW, W.satchel, nil, 5.6, 12, 17, 24, bg)
    local bx, by = hx + math.floor((AL_BAGW - SAT.w0) / 2), hy + SHI + GT
    local fx, fy = bx + frontX(), by + 3 * CS + SAT.gap
    cellsLook(bx, by, 6, 3)
    cellsLook(fx, fy, 3, 2)
    for _, e in ipairs(SATCHEL_IN) do K.tile(bx + e[2] * CS, by + e[3] * CS, e[1]) end
    for _, e in ipairs(HOME_FRONT) do K.tile(fx + e[2] * CS, fy + e[3] * CS, e[1]) end
end

-- Хотбар: the bar with the inventory shut (KnoxHotbar at 1080p: the slot 56, 8 apart, the margin 6; the hands at the
-- left - the left one empty (Knox's palm), the right one with a pistol in a sand frame - then four slots with their
-- keys' numbers; the plate the header's colour at 0.85, a 1 px frame; all of it at the setting's opacity). Hidden: up
-- as long as the setting says, then down under the screen's edge (0.32 s); something taken in hand calls it up (0.18 s)
-- - again and again; off, it stays
local HB_S, HB_G, HB_M = 56, 8, 6
local HB_HANDS = HB_S * 2 + HB_G + HB_G * 3
local HB_SLOTS = {{"Item_HuntingRifle", "wpn"}, {"Item_KnifeChopping", "wpn"}, {"Item_Flashlight", "tool"}, {nil}}
local HB_W = HB_HANDS + HB_M * 2 + 2 + #HB_SLOTS * (HB_S + HB_G) - HB_G
local HB_H = HB_S + HB_M * 2 + 2
local BLACK = {r = 0, g = 0, b = 0}
local palms = {}
local function outlined(s, x, cy, c, a)
    K.txt(s, x - 1, cy, 12, 600, BLACK, "left", 0.85 * a)
    K.txt(s, x + 1, cy, 12, 600, BLACK, "left", 0.85 * a)
    K.txt(s, x, cy - 1, 12, 600, BLACK, "left", 0.85 * a)
    K.txt(s, x, cy + 1, 12, 600, BLACK, "left", 0.85 * a)
    K.txt(s, x, cy, 12, 600, c, "left", a)
end
local CT_RIFLE = I("Item_HuntingRifle", "wpn", 1, 1)
local function hotbar(ui, x, y, a, omit, swap, order, selected, settle)
    local c = T.color
    K.box(x, y, HB_W, HB_H, c.header, 0.85 * a)
    K.frame(x, y, HB_W, HB_H, c.border, 1, a)
    local sz, ty = HB_S, y + HB_M + 1
    local x1 = x + HB_M + 1
    local x2 = x1 + sz + HB_G
    -- the left hand empty: a palm in the empty tile's frame grey (KnoxHotbar drawPalm: 0.78 of the tile)
    local both=order and selected==1
    if not both then
        K.box(x1, ty, sz, sz, c.cell, a)
        if palms.left == nil then palms.left = getTexture("media/ui/knox_hand_left.png") or false end
        if palms.left then
            local px0, py0 = K.sx(x1), K.sy(ty)
            local tw = K.sx(x1 + sz) - px0
            local side = math.floor(tw * 0.78)
            ui:drawTextureScaledAspect(palms.left, px0 + math.floor((tw - side) / 2), py0 + math.floor((tw - side) / 2), side, side, a, c.tileEdge.r, c.tileEdge.g, c.tileEdge.b)
        end
        K.frame(x1, ty, sz, sz, c.tileEdge, 1, a)
    end
    local hand, category = "Item_HandGun", "wpn"
    if order then
        local slot=HB_SLOTS[selected]
        hand,category=slot and slot[1],slot and slot[2]
    end
    local hx,hw=both and x1 or x2,both and 2*sz+HB_G or sz
    local x0_, y0_ = K.sx(hx), K.sy(ty)
    K.box(hx, ty, hw, sz, c.cell, a)
    if hand then
        local k=settle or 1
        T.tileFill(ui, x0_, y0_, K.sx(hx + hw) - x0_, K.sy(ty + sz) - y0_, nil, T.category[category], a)
        K.icon(hand, hx, ty, hw, sz, 0.66, math.floor(CS*.22*(1-k)^2+.5), a*(.35+.65*k))
        K.frame(hx, ty, hw, sz, c.accent, 2, a)
    else
        if palms.right==nil then palms.right=getTexture("media/ui/knox_hand_right.png") or false end
        if palms.right then
            local tw=K.sx(hx+hw)-x0_
            local side=math.floor(tw*.78)
            local pad=math.floor((tw-side)/2)
            ui:drawTextureScaledAspect(palms.right,x0_+pad,y0_+pad,side,side,a,c.tileEdge.r,c.tileEdge.g,c.tileEdge.b)
        end
        K.frame(hx,ty,hw,sz,c.tileEdge,1,a)
    end
    local sx_ = x + HB_HANDS + HB_M + 1
    for i, slot in ipairs(HB_SLOTS) do
        local e = order and HB_SLOTS[order[i]] or (swap and (i == 1 or i == 3)) and HB_SLOTS[4 - i] or slot
        local filled = i ~= omit and e[1]
        K.box(sx_, ty, sz, sz, c.cell, a)
        if filled then
            local qx, qy = K.sx(sx_), K.sy(ty)
            T.tileFill(ui, qx, qy, K.sx(sx_ + sz) - qx, K.sy(ty + sz) - qy, nil, T.category[e[2]], a)
            K.icon(e[1], sx_, ty, sz, sz, 0.66, 0, a)
        end
        outlined(K.num(i), sx_ + 4, ty + 8, c.dim, a)
        if filled then K.frame(sx_, ty, sz, sz, order and order[i]==selected and c.accent or c.tileFrame, 2, a)
        else K.frame(sx_, ty, sz, sz, c.tileEdge, 1, a) end
        sx_ = sx_ + sz + HB_G
    end
end
D.moduleHotbar = hotbar
function D.moduleHotbarDrag(ui, index, x, y, target)
    local c, slot = T.color, HB_SLOTS[index]
    if target then K.frame(target - 2, 63, HB_S + 4, HB_S + 4, c.accent, 2) end
    K.box(x, y, HB_S, HB_S, c.cell, .9)
    if slot[1] then
        local px, py = K.sx(x), K.sy(y)
        T.tileFill(ui, px, py, K.sx(x + HB_S) - px, K.sy(y + HB_S) - py, nil, T.category[slot[2]], .9)
        K.icon(slot[1], x, y, HB_S, HB_S, .66, 0, .9)
    end
    K.frame(x, y, HB_S, HB_S, c.accent, 2)
end
function D.hhide(ui, st, x, y, w, h, z, now)
    -- (the wait as it was let go: a slider being dragged does not start the picture anew at every step)
    local drag = KnoxSettingsCards and KnoxSettingsCards.drag
    if not (drag and drag.spec and drag.spec.key == "hotbar.hideTime") or not st.wait then st.wait = T.look("hotbar.hideTime") end
    local wait = st.wait
    local hide = T.switch("hotbar.hide")
    local TT = wait + 0.32 + 1.6
    local t = clock(st, (hide and 1000 or 0) + wait, now) % TT
    local p = 0
    if hide then
        if t > wait and t <= wait + 0.32 then p = (t - wait) / 0.32
        elseif t > wait + 0.32 and t <= TT - 0.18 then p = 1
        elseif t > TT - 0.18 then p = (TT - t) / 0.18 end
    end
    K.at(ui, x, y, z)
    local bx = math.floor((w / z - HB_W) / 2 + 0.5)
    local off = math.floor((HB_H + 2) * p * p * (3 - 2 * p) + 0.5)
    if p < 1 then hotbar(ui, bx, h / z - HB_H - 2 + off, T.look("hotbar.alpha") / 100) end
end

-- Анимации (the author 16.11: "анимации влияют не только на появление вещей... отобрази часть из них"): the loot screen
-- going from one container to another and back, as KnoxLootPanel animates it - the row clicked dips for a moment (130
-- ms, a dark veil 0.22 fading), the chosen row's sand frame slides to it from the one chosen before (140 ms, eased
-- out), the grid goes from the last one's size to this one's as an empty one (150 ms), then the real grid comes and its
-- things settle row after row (KnoxGridView, 160 ms each). Off - all of it at once
local MICRO = {{I("Item_MeatPattyCooked", "food", 1, 1), 0, 0}, {I("Item_Bowl", "misc", 1, 1), 1, 0}, {I("Item_Plate", "misc", 1, 1), 2, 0}}
local ANIM_C = {
    {id = "counter", icon = "media/ui/Container_Counter.png", rows = 4, size = "6x4"},
    {id = "microwave", icon = "media/ui/Container_Microwave.png", rows = 2, size = "6x2", things = MICRO},
}
--- An empty grid w x h (the morph's: the cells, their lines every cell).
local function emptyGrid(x, y, w, h)
    local c = T.color
    K.box(x, y, w, h, c.cell)
    local i = 0
    while i * CS <= w do K.box(x + i * CS, y, 1, h, c.line) i = i + 1 end
    local j = 0
    while j * CS <= h do K.box(x, y + j * CS, w, 1, c.line) j = j + 1 end
    K.gridFrame(x, y, w - 1, h - 1, 3)
end
local function outQ(v) return 1 - (1 - v) * (1 - v) end
local function animSwitch(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local c = T.color
    local gw = 6 * CS + 1
    placeAt(ui, x, y, w, h, z, LP.gridX + gw, LP.headH + 4 * CS + 1, 1)
    -- the clicks: the microwave at 0.8 s, the cupboard again at 2.8 s; a loop of 4.8 s
    local on = T.animOn("anim.switch")
    local s = clock(st, on, now)
    local TT, E1, E2 = 4.8, 0.8, 2.8
    local t = s % TT
    local cur = (t >= E1 and t < E2) and 2 or 1
    local prev = 3 - cur
    local since = 99
    if on then
        if t < E1 then since = t + TT - E2 else since = t - (t < E2 and E1 or E2) end
    end
    local k130, k140, k150 = clamp01(since / 0.13), clamp01(since / 0.14), clamp01(since / 0.15)
    local step = LP.rowH + LP.gap
    st.rolls = st.rolls or {{}, {}}
    local sliding = k140 < 1
    for i, e in ipairs(ANIM_C) do
        local ry = (i - 1) * step
        local n = e.things and #e.things or K.KITCHEN_N
        K.lootRow(0, ry, W.room[e.id], e.icon, i == cur, true, n, 0, 1, st.rolls[i], 3)
        if i == cur and sliding then
            local top = K.sy(ry)
            T.tileFrame(ui, K.sx(0), top, K.sx(LP.listW) - K.sx(0), K.sy(ry + LP.rowH) - top, c.border, 1, 3)
        end
        if i == cur and k130 < 1 then K.box(2, ry + 2, LP.listW - 4, LP.rowH - 4, BLACK, 0.22 * (1 - k130)) end
    end
    if sliding then
        local e = outQ(k140)
        local ry = (prev - 1) * step + (cur - prev) * step * e
        local top = K.sy(ry)
        T.tileFrame(ui, K.sx(0), top, K.sx(LP.listW) - K.sx(0), K.sy(ry + LP.rowH) - top, c.accent, 1, 3)
    end
    local cc, pc = ANIM_C[cur], ANIM_C[prev]
    local gx, gy = LP.gridX, LP.headH
    K.lootHeader(gx, 0, gw, cur == 1 and W.counterCaps or W.microCaps, cc.size, nil, nil, nil, 3)
    if k150 < 1 then
        local e = outQ(k150)
        emptyGrid(gx, gy, 6 * CS + 1, math.floor(pc.rows * CS + (cc.rows - pc.rows) * CS * e + 0.5) + 1)
    else
        K.cells(gx, gy, 6, cc.rows * CS, true, 3)
        if cc.things then
            for _, e in ipairs(cc.things) do K.settled(gx + e[2] * CS, gy + e[3] * CS, e[1], on and (since - 0.15 - K.openAt(e[3])) or 9) end
        else
            for _, e in ipairs(K.CUP) do K.settled(gx + e.x * CS, gy + e.y * CS, e.t, on and (since - 0.15 - K.openAt(e.y)) or 9) end
        end
    end
end

-- The page «Звук» --------------------------------------------------------------------------------------------------------
-- Rings going out of where a sound is (the author 16.11 chose them): wider and brighter the louder; none at 0. Drawn of
-- short quads of the white picture (the window's pixels), 1.5 px of the picture's thick.
local WHITE
local function white()
    if WHITE == nil then WHITE = (Texture and Texture.getWhite and Texture.getWhite()) or false end
    return WHITE or nil
end
--- An arc round cx, cy (screen) of radius r, from angle a0 to a1 (radians), th thick.
local function arc(ui, cx, cy, r, a0, a1, th, c, a)
    local w = white()
    if not w or a <= 0.003 or r <= 0 then return end
    local n = math.max(2, math.ceil(r * (a1 - a0) / 3))
    local ri, ro = r - th / 2, r + th / 2
    local px, py = math.cos(a0), math.sin(a0)
    for i = 1, n do
        local ang = a0 + (a1 - a0) * i / n
        local qx, qy = math.cos(ang), math.sin(ang)
        T.quad(ui, w, cx + px * ro, cy + py * ro, cx + qx * ro, cy + qy * ro, cx + qx * ri, cy + qy * ri, cx + px * ri, cy + py * ri, c, a)
        px, py = qx, qy
    end
end
--- Rings out of x, y (the picture's pixels), `age` seconds after the sound, at loudness vol.
local function rings(ui, x, y, age, vol)
    if vol <= 0 then return end
    local ox, oy, k = K.origin()
    for i = 0, 1 do
        local a_ = age - i * 0.12
        if a_ >= 0 and a_ < 0.7 then
            local f = a_ / 0.7
            local r = 8 + (1 - (1 - f) * (1 - f)) * (12 + 26 * vol)
            arc(ui, ox + x * k, oy + y * k, r * k, 0, 2 * math.pi, 1.5 * k, T.color.accent, (1 - f) * math.min(1, 0.25 + 0.45 * vol))
        end
    end
end
--- A ring round a set: the set's own box grown out, its corners rounded (6 + grown), fading as it goes (screen).
local function ringWide(ui, cx, cy, w, h, age, vol, k)
    if vol <= 0 then return end
    local f = age / 1.8
    local grow = (1 - (1 - f) * (1 - f)) * (18 + 40 * vol) * k
    local a = (1 - f) * math.min(1, 0.2 + 0.35 * vol)
    local x0, y0, x1, y1 = cx - w / 2 - grow, cy - h / 2 - grow, cx + w / 2 + grow, cy + h / 2 + grow
    local r = (6 * k + grow)
    local th = 1.5 * k
    local c = T.color.accent
    local wt = white()
    if not wt then return end
    local hw = th / 2
    T.quad(ui, wt, x0 + r, y0 - hw, x1 - r, y0 - hw, x1 - r, y0 + hw, x0 + r, y0 + hw, c, a)
    T.quad(ui, wt, x0 + r, y1 - hw, x1 - r, y1 - hw, x1 - r, y1 + hw, x0 + r, y1 + hw, c, a)
    T.quad(ui, wt, x0 - hw, y0 + r, x0 + hw, y0 + r, x0 + hw, y1 - r, x0 - hw, y1 - r, c, a)
    T.quad(ui, wt, x1 - hw, y0 + r, x1 + hw, y0 + r, x1 + hw, y1 - r, x1 - hw, y1 - r, c, a)
    arc(ui, x0 + r, y0 + r, r, math.pi, 1.5 * math.pi, th, c, a)
    arc(ui, x1 - r, y0 + r, r, 1.5 * math.pi, 2 * math.pi, th, c, a)
    arc(ui, x1 - r, y1 - r, r, 0, 0.5 * math.pi, th, c, a)
    arc(ui, x0 + r, y1 - r, r, 0.5 * math.pi, math.pi, th, c, a)
end

-- Play the mockup's recordings as files: the game's FMOD events can be silent in the main menu (author, 08.12).
if D.quiet then D.quiet() end
local LOOPS = {{}, {}}
local LEVEL = {tin = 1.928, glass = 1, ceramic = 0.841, metal = 1.135, cardboard = 0.832, plastic = 0.684, rotate = 1.318}
local function sample(material, volume)
    if not knoxSettingsSample or volume <= 0 then return end
    local take = material .. (ZombRand(material == "rotate" and 4 or 3) + 1) .. ".ogg"
    knoxSettingsSample(take, volume * LEVEL[material])
end
local function soundLoop(slot, volume, muffled)
    if not knoxSettingsLoop or volume <= 0 then return end
    local l = LOOPS[slot]
    l.asked = true
    if l.volume == volume and l.muffled == muffled then return end
    knoxSettingsLoop(slot - 1, volume, muffled)
    l.volume, l.muffled = volume, muffled
end
--- Each frame of the window, after its pictures: a loop no picture asked for this frame is stopped.
function D.tick(win)
    if win and win.previewGuests then
        for _, guest in pairs(win.previewGuests) do
            if guest.previewFrame ~= win.frameMs then guest:setVisible(false) end
        end
    end
    for slot, l in ipairs(LOOPS) do
        if not l.asked and l.volume then
            knoxSettingsLoop(slot - 1, 0, false)
            l.volume = nil
        end
        l.asked = false
    end
end
--- (the window closed: all quiet)
function D.quiet()
    for slot, l in ipairs(LOOPS) do
        if l.volume then knoxSettingsLoop(slot - 1, 0, false) end
        l.volume, l.asked = nil, false
    end
end
local lastNudge = 0
--- A sound slider moved: its sound once at the new loudness (at most every 120 ms).
function D.nudge(key)
    local now = getTimestampMs()
    if now - lastNudge < 120 then return end
    lastNudge = now
    if key == "search.sound" then sample("tin", 0.6 * T.look(key) / 100) end
    if key == "ui.sound" then sample("rotate", 0.5 * T.look(key) / 100) end
end

-- Звуки: the cupboard searched (its things found one by one, each heard by its material as KnoxMaterial gives it: the
-- cans tin, the jars and glasses glass, the plates and the bowl ceramic, the cutlery metal, the milk a carton; the
-- hands' rummage under it), then in the satchel a torch lifted, turned and put down (KnoxUISound: pick, the game's
-- rotate, place)
local MAT = {Item_Milk = "cardboard", Item_Pop = "tin", Item_Ketchup = "glass", Item_Mayonnaise = "glass", Item_Plate = "ceramic",
    Item_Bowl = "ceramic", Item_Beans = "tin", Item_Peas = "tin", Item_Fork = "metal", Item_DrinkingGlass = "glass"}
local TORCH = I("Item_Flashlight", "tool", 1, 2)
local TORCH_LAID = I("Item_Flashlight", "tool", 2, 1)
local SAT_REST = {}
for _, e in ipairs(SATCHEL_IN) do if e[1].icon ~= "Item_Flashlight" then table.insert(SAT_REST, e) end end
local function foundText(n)
    W.found = W.found or {}
    local s = W.found[n]
    if not s then s = getText("IGUI_Knox_Searching", n, K.KITCHEN_N) W.found[n] = s end
    return s
end
local SND_PLAN
function D.sounds(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local sv, uv = T.look("search.sound") / 100, T.look("ui.sound") / 100
    local hear = st.hear
    local cols, vis = 6, 4
    local gw = cols * CS + 1
    local lw, lh = LP.gridX + gw, SHI + GT + vis * CS + 1
    local HW = 8 * CS + 1
    local bh = SHI + GT + satchelH(3) + 1
    local gap = 64
    local Wd = lw + gap + HW
    local bx, by = math.floor((w / z - Wd) / 2 + 0.5), math.floor((h / z - math.max(lh, bh)) / 2 + 0.5)
    local lx, ly = bx + HW + gap, by
    local s = clock(st, 0, now)
    local laid = K.CUP
    if not SND_PLAN then SND_PLAN = K.searchPlan(laid, 1, 0.35) end
    local plan = SND_PLAN
    local U0 = plan["end"] + 0.7
    local TT = U0 + 2.6
    local loop = math.floor(s / TT)
    local t = s - loop * TT
    local t0 = st.lastT or t
    local wrapped = st.loopN ~= nil and st.loopN ~= loop
    st.lastT, st.loopN = t, loop
    local function crossed(at) if wrapped then return at > t0 or at <= t end return at > t0 and at <= t end
    K.at(ui, x, y, z)
    -- the cupboard
    local found, cur, cf = 0, -1, 0
    for _, i in ipairs(plan.order) do
        if t >= plan.at[i] + plan.dur[i] then found = found + (laid[i].t.n > 0 and laid[i].t.n or 1)
        elseif t >= plan.at[i] then cur, cf = i, (t - plan.at[i]) / plan.dur[i] end
    end
    local busy = t < plan["end"]
    local N = K.KITCHEN_N
    local mixK = busy and 0 or clamp01((t - plan["end"]) / 0.14)
    st.rolls = st.rolls or {{}, {}, {}}
    local step = LP.rowH + LP.gap
    K.lootRow(lx, ly, W.room.counter, "media/ui/Container_Counter.png", true, not busy, busy and found or N, busy and 1 or 0, mixK, st.rolls[1], 3)
    K.lootRow(lx, ly + step, W.room.fridge, "media/ui/Container_Fridge.png", false, false, nil, 0, 0, st.rolls[2], 3)
    K.lootRow(lx, ly + 2 * step, W.room.floor, "media/ui/Container_Floor.png", false, true, 0, 0, 1, st.rolls[3], 3)
    local gx, gy = lx + LP.gridX, ly + SHI + GT
    K.lootHeader(gx, ly, gw, W.counterCaps, busy and foundText(found) or sizeText(cols, vis), nil, SHI)
    K.cells(gx, gy, cols, vis * CS, true, 3)
    for i, e in ipairs(laid) do
        local ex, ey = gx + e.x * CS, gy + e.y * CS
        if i == cur then K.drawCurrent(ex + 1, ey + 1, e.t.w * CS - 1, e.t.h * CS - 1, cf, now)
        else K.settled(ex, ey, e.t, t - (plan.at[i] + plan.dur[i])) end
    end
    -- its sounds: each thing found (one in 140 ms at most - KnoxSearchSound's GAP_MS), the rummage while it lasts
    for i, e in ipairs(laid) do
        local at = plan.at[i] + plan.dur[i]
        local cx, cy = gx + (e.x + e.t.w / 2) * CS, gy + (e.y + e.t.h / 2) * CS
        rings(ui, cx, cy, t - at, sv)
        if hear and crossed(at) and now - (st.lastFound or 0) > 0.14 then
            st.lastFound = now
            sample(MAT[e.t.icon] or "cardboard", 0.6 * sv)
        end
    end
    if busy and cur >= 0 and sv > 0 then
        local e = laid[cur]
        rings(ui, gx + (e.x + e.t.w / 2) * CS, gy + (e.y + e.t.h / 2) * CS, t % 0.45, sv * 0.4)
    end
    if hear and busy and t > 0.35 then soundLoop(1, 1.8 * sv, false) end
    -- the satchel: its header, the grids, the things; the torch at (4, 0) standing, then lying at (4, 2)
    sectionHead(bx, by, HW, W.satchel, nil, 5.6, 12, 17, 24)
    local sx_, sy_ = bx + math.floor((HW - SAT.w0) / 2), by + SHI + GT
    local fx, fy = sx_ + frontX(), sy_ + 3 * CS + SAT.gap
    K.cells(sx_, sy_, 6, 3 * CS, true, 3)
    K.cells(fx, fy, 3, 2 * CS, true, 3)
    for _, e in ipairs(SAT_REST) do K.tile(sx_ + e[2] * CS, sy_ + e[3] * CS, e[1]) end
    for _, e in ipairs(HOME_FRONT) do K.tile(fx + e[2] * CS, fy + e[3] * CS, e[1]) end
    local P0, TURN, PUT = U0, U0 + 0.75, U0 + 1.45
    local ax, ay, bx2, by2 = sx_ + 4 * CS, sy_, sx_ + 4 * CS, sy_ + 2 * CS
    if t < P0 then K.tile(ax, ay, TORCH)
    elseif t < PUT then
        -- in the hand: lifted where it stood, carried down; turned half way (KnoxGridView's swing, 150 ms)
        local k = clamp01((t - P0 - 0.15) / (PUT - P0 - 0.25))
        local e = k * k * (3 - 2 * k)
        local sw = clamp01((t - TURN) / 0.15)
        local sk = 1 - (1 - sw) * (1 - sw)
        local pw = math.floor((CS - 1) + CS * sk + 0.5)
        local ph = math.floor((2 * CS - 1) - CS * sk + 0.5)
        K.heldTile(math.floor(ax + (bx2 - ax) * e + 0.5), math.floor(ay + 6 + (by2 - ay - 6) * e + 0.5) - 6 * (1 - e), pw, ph, TORCH)
    else K.settled(bx2, by2, TORCH_LAID, t - PUT) end
    rings(ui, ax + CS / 2, ay + CS, t - P0, uv)
    rings(ui, bx2 + CS, by2 + CS / 2, t - TURN, uv)
    rings(ui, bx2 + CS, by2 + CS / 2, t - PUT, uv)
    if hear then
        if crossed(P0) then sample("plastic", 0.55 * uv) end
        if crossed(TURN) then sample("rotate", 0.5 * uv) end
        if crossed(PUT) then sample("plastic", 0.75 * uv) end
    end
    loopFade(ui, x, y, w, h, z, t, TT)
end

-- Музыка в сетевой игре: two head units of Knox's dashboard (KnoxDashboard's own drawing, at 1.5 - as at 1440p), one's
-- own playing a tape and a car's beside it; rings from one's own while it is shared, from the other's while it is heard
-- (as loud as the slider makes it). Play the mockup's music while the card is hovered.
local RS, RW, RH, RGAP = 1.5, 284 * 1.5, 72 * 1.5, 120
function D.music(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local ox = math.floor((w / z - 2 * RW - RGAP) / 2 / RS + 0.5)
    local oy = math.floor((h / z - RH) / 2 / RS + 0.5)
    local ov = T.look("music.others") / 100
    K.at(ui, x, y, z)
    local ax, ay = ox * RS + RW / 2, oy * RS + RH / 2
    local bx = ox * RS + RW + RGAP + RW / 2
    local share, hearOn = T.switch("musicShare"), T.switch("musicHear")
    if st.hear then
        local mx, my = ui:getMouseX(), ui:getMouseY()
        local own = mx >= x and mx < x + w / 2 and my >= y and my < y + h
        local volume = own and 0.9 or (hearOn and 0.9 * ov or 0)
        soundLoop(2, volume, not own)
    end
    for i = 0, 2 do
        local age = (now + i * 0.6) % 1.8
        if share then ringWide(ui, K.sx(ax), K.sy(ay), RW * z, RH * z, age, 1, z) end
        if hearOn then ringWide(ui, K.sx(bx), K.sy(ay), RW * z, RH * z, age, ov, z) end
    end
    if KnoxDashboard and KnoxDashboard.radioPicture then
        if not st.r1 then st.r1, st.r2 = KnoxDashboard.radioPicture(30, 3), KnoxDashboard.radioPicture(10, 7) end
        local ms = now * 1000
        pcall(st.r1.radioOn, st.r1, ui, K.sx(ox * RS), K.sy(oy * RS), RS * z, ms, now * 160)
        pcall(st.r2.radioOn, st.r2, ui, K.sx(ox * RS + RW + RGAP), K.sy(oy * RS), RS * z, ms + 500, now * 160 + 40)
    end
    -- (the names just under the sets, on a plate of the picture's ground: the rings go under it - the critic 16.11)
    W.yourCar = W.yourCar or T.upper(getText("IGUI_KnoxSC_YourCar"))
    W.carNear = W.carNear or T.upper(getText("IGUI_KnoxSC_CarNear"))
    local cy = oy * RS + RH + 11
    for i = 1, 2 do
        local n, cx = i == 1 and W.yourCar or W.carNear, i == 1 and ax or bx
        local tw = K.measure(n, 14, 600, 1.2)
        K.box(math.floor(cx - tw / 2 - 4 + 0.5), math.floor(cy - 8 + 0.5), math.floor(tw + 8 + 0.5), 16, T.color.screen)
        K.txt(n, cx, cy, 14, 600, T.color.dim, "centre", 1, 1.2)
    end
end

-- The page «Главное меню» ------------------------------------------------------------------------------------------------
--- A picture over the box x, y, w, h (screen) as the mockup's coverBg: cut where it is longer, `left` (screen) moved
--- that far to the left and as much wider (no edge shows); tw x th its own size.
local function cover(ui, t, tw, th, x, y, w, h, left, a)
    if not t then return end
    local k = math.max((w + left) / tw, h / th)
    local dw, dh = math.floor(tw * k + 0.5), math.floor(th * k + 0.5)
    ui:drawTextureScaled(t, math.floor(x + (w + left - dw) / 2 - left + 0.5), math.floor(y + (h - dh) / 2 + 0.5), dw, dh, a, 1, 1, 1)
end
function D.moduleMenuVideo(ui, x, y, w, h, animated)
    local tex = animated and P.videoTex("modules_settings") or P.tex("media/ui/firstrun/menu_camp.png")
    cover(ui, tex, 1920, 1080, x, y, w, h, 0, 1)
end

local function toward(v, on, dt, dur)
    if v == nil or not T.animOn() then return on and 1 or 0 end
    if on then return math.min(1, v + dt / dur) end
    return math.max(0, v - dt / dur)
end

-- Новости: the news' corner (KnoxMenuNews: two cards a page, 7.6 cells wide, 40 px off the right, 125 off the bottom)
-- over the bar's scene made smaller to fit and moved left (the author 16.11: the scene clear of the cards); the cards at
-- their real size, the corner's own posts; turned off - the cards fade away
local NW, NH, NGAP = math.floor(48 * 7.6 + 0.5), 12 + 15 + 4 + 6 + 24 + 2 + 15 + 12 + 6, 9
local INK80 = 0.8
--- A line too long for the card slides to its end and back (T.marquee: 30 px a second, 1.5 s at each end), clipped to
--- its width - and the picture's clip put back.
local function marquee(ui, s, x, cy, w, px, weight, c, a, t, pic)
    local tw = K.measure(s, px, weight)
    local over = tw - w
    if over <= 0 then K.txt(s, x, cy, px, weight, c, "left", a) return end
    local run = over / 30
    local per = 2 * (1.5 + run)
    local u = t % per
    local dx = 0
    if u < 1.5 then dx = 0 elseif u < 1.5 + run then dx = (u - 1.5) * 30 elseif u < 3 + run then dx = over
    else dx = over - (u - 3 - run) * 30 end
    local x0, y0 = K.sx(x - 1), K.sy(cy - px)
    T.clip(ui, x0, y0, K.sx(x + w + 1) - x0, K.sy(cy + px) - y0)
    K.txt(s, x - dx, cy, px, weight, c, "left", a)
    T.clip(ui, pic[1], pic[2], pic[3], pic[4])
end
local function newsTag(x, y, s, c, pin, ui)
    local h, ps = 19, 9
    local w = math.floor(5 + (pin and ps + 4 or 0) + K.measure(s, 12, 600) + 5 + 0.5)
    K.box(x, y, w, h, c)
    if pin and KnoxPinned and KnoxPinned.pin then
        local _, _, k = K.origin()
        pcall(KnoxPinned.pin, ui, K.sx(x + 5), K.sy(y + math.floor((h - ps) / 2)), math.floor(ps * k + 0.5), T.color.ink)
    end
    K.txt(s, x + 5 + (pin and ps + 4 or 0), y + h / 2, 12, 600, T.color.ink)
    return w
end
local function newsCard(ui, post, x, y, w, h, t, pic, reference)
    local C_ = KnoxMenuNewsCards
    local c = T.color
    local pad = 12
    K.box(x, y, w, h, c.window)
    -- the banner: filling the card keeping its shape, cut on the left (under the text)
    local tex
    if reference and reference.banner then tex = P.tex(reference.banner) else tex = C_.bannerOf(post) end
    if tex and ui.javaObject then
        local tw, th = tex:getWidth(), tex:getHeight()
        local k = math.max(w / math.max(1, tw), h / math.max(1, th))
        local sw, sh = w / k, h / k
        local x0, y0 = K.sx(x), K.sy(y)
        ui.javaObject:DrawSubTextureRGBA(tex, tw - sw, (th - sh) / 2, sw, sh, x0, y0, K.sx(x + w) - x0, K.sy(y + h) - y0, 1, 1, 1, 0.88)
    end
    local tag, tagC = C_.tagOf(post)
    post.knoxScTag = post.knoxScTag or T.upper(tag or "")
    local fc = reference and reference.frame or post.frameColor or tagC or c.accent
    K.frame(x, y, w, h, fc, 4)
    local cx, cy = x + pad + 4, y + pad
    if post.knoxScTag ~= "" then cx = cx + newsTag(cx, cy, post.knoxScTag, fc, post.pinned, ui) + 6 end
    local isNew
    if reference then isNew = reference.new else isNew = KnoxNews and KnoxNews.isSeen and not KnoxNews.isSeen(post) end
    if isNew then
        W.newsNew = W.newsNew or T.upper(getText("IGUI_Knox_NewsNew"))
        newsTag(cx, cy, W.newsNew, reference and reference.new or c.ok, false, ui)
    end
    cx = x + pad + 4
    cy = cy + 15 + 4 + pad / 2
    local tw = w - pad * 2 - 4
    marquee(ui, post.title or "", cx + 1, cy + 13, tw, 20, 700, c.ink, INK80, t, pic)
    marquee(ui, post.title or "", cx, cy + 12, tw, 20, 700, c.bright, 1, t, pic)
    cy = cy + 24 + 2
    marquee(ui, post.lead or "", cx, cy + 8, tw, 12, 600, fc, 1, t, pic)
end
-- Detached game items let the settings run the same packing rules without touching the player's bag.
local ORDER_TYPES = {"Base.TinnedBeans", "Base.Wrench", "Base.Bandage", "Base.Hammer",
    "Base.Screwdriver", "Base.RippedSheets", "Base.Pop", "Base.Book", "Base.Bullets9mmBox",
    "Base.Pliers", "Base.Saw", "Base.Pills"}
-- One actual item per category, so every row in the category order has a tile in the picture.
D.orderCategoryTypes = {"Base.Pistol", "Base.Bullets9mmBox", "Base.Bandage", "Base.TinnedBeans", "Base.HandTorch",
    "Base.Hat_BaseballCap", "Base.Book", "Base.Nails", "Base.Dice"}
local function insertPreviewItem(L, item, automatic)
    local w, h = KnoxFootprint.get(item)
    local e = {item = item, items = {item}, w = w, h = h}
    local x, y, r
    if automatic then x, y, r = KnoxOrder.placeNew(L, e)
    else x, y, r = L:findFree(e) end
    if x then L:occupy(e, x, y, r) end
end

local function prepareOrder(st, mode, now, categoryOrder)
    if not (instanceItem and KnoxGrid and KnoxGrid.emptyLike and KnoxFootprint and KnoxActions) then return end
    local first, last
    if mode == "auto" then first, last = KnoxOrder.auto(), T.settings["order.cats"]
    else first, last = mode == "cats" and "zones" or KnoxOrder.rule(), T.settings["order.cats"] end
    local types = mode == "cats" and D.orderCategoryTypes or ORDER_TYPES
    if st.layout and st.rule == first and st.cats == last and st.catPreview == categoryOrder and st.types == types then return end
    st.rule, st.cats, st.catPreview = first, last, categoryOrder
    st.bag = st.bag or instanceItem("Base.Bag_Schoolbag")
    if not st.bag then return end
    st.title = st.title or T.upper(st.bag:getName())
    if st.types ~= types then
        st.types = types
        st.items = {}
        st.catTiles = nil
        for _, ft in ipairs(types) do
            local item = instanceItem(ft)
            if item then st.items[#st.items + 1] = item end
        end
    end
    local L = KnoxGrid.emptyLike{container = st.bag:getInventory(), key = "settings.preview", cols = 8, rows = 4}
    for i, item in ipairs(st.items) do
        if mode ~= "auto" or i < #st.items then insertPreviewItem(L, item, false) end
    end
    if mode == "auto" then
        local arriving = st.items[#st.items]
        if arriving then
            local iw, ih = KnoxFootprint.get(arriving)
            st.bag:getModData().knoxT = {main = {cols = L.cols, e = {
                {t = arriving:getFullType(), x = 6, y = 2, r = 0, w = iw, h = ih},
            }}}
            local result = KnoxGrid.emptyLike(L)
            for _, e in ipairs(L.placed) do result:occupy(e, e.x, e.y, e.r) end
            insertPreviewItem(result, arriving, true)
            st.result = result
        end
    else
        st.result = KnoxOrder.previewSort(L, first, categoryOrder)
    end
    st.layout, st.orderAt = L, now
    st.before = {}
    for _, e in ipairs(L.placed) do st.before[e.item] = e end
end

local function orderPicture(ui, st, x, y, w, h, z, now, mode)
    backdrop(ui, x, y, w, h, z)
    local categoryOrder = mode == "cats" and ui.categoryDragOrder and ui:categoryDragOrder(ui:getMouseY()) or nil
    prepareOrder(st, mode, now, categoryOrder)
    if not st.layout then return end
    local L = st.layout
    local cycle, actionAt, sortDuration = 4, 1.3, 0.25
    local animate = mode ~= "cats" and T.animOn(mode == "auto" and "anim.settle" or "anim.sort")
    local t = (now - st.orderAt) % cycle
    local age = t - actionAt
    local moved = st.result and (not animate or age >= 0)
    if moved then L = st.result end
    local k = animate and easeIO(age / sortDuration) or 1
    local catTiles, catStep
    if mode == "cats" then
        st.catTiles = st.catTiles or {}
        catTiles = st.catTiles
        local dt = math.max(0, math.min(0.1, now - (st.catFrame or now)))
        st.catFrame = now
        catStep = T.anim(1 - math.exp(-dt / 0.05), "anim.sort")
    end
    local gw, gh = L.cols * CS, L.rows * CS
    placeAt(ui, x, y, w, h, z, gw + 1, LP.headH + gh + 1, 1)
    K.lootHeader(0, 0, gw + 1, st.title, "8x4", nil, nil, mode == "sort" and animate and moved and age < sortDuration, 3)
    K.cells(0, LP.headH, L.cols, gh, true, 3)
    for _, e in ipairs(L.placed) do
        local tw, th = KnoxGrid.dims(e, e.r)
        local before = moved and st.before[e.item]
        local gx, gy = e.x, e.y
        if catTiles then
            -- A new provisional order changes the destination, not the current drawn position (2026-12-10).
            local p = catTiles[e.item]
            if not p then p = {} catTiles[e.item] = p end
            if p.x and catStep < 1 then
                local dx, dy, dw, dh = gx - p.x, gy - p.y, tw - p.w, th - p.h
                if math.abs(dx) + math.abs(dy) + math.abs(dw) + math.abs(dh) > 0.005 then
                    gx, gy = p.x + dx * catStep, p.y + dy * catStep
                    tw, th = p.w + dw * catStep, p.h + dh * catStep
                end
            end
            p.x, p.y, p.w, p.h = gx, gy, tw, th
        elseif before and k < 1 then
            gx, gy = before.x + (gx - before.x) * k, before.y + (gy - before.y) * k
        end
        local px, py = K.sx(gx * CS + 1), K.sy(LP.headH + gy * CS + 1)
        local pw = K.sx((gx + tw) * CS) - px
        local ph = K.sy(LP.headH + (gy + th) * CS) - py
        local side = math.floor(math.min(pw, ph) * 0.85)
        local alpha = 1
        if mode == "auto" and animate and moved and not before and age * 1000 < T.TILE_SETTLE_MS then
            local dy
            dy, alpha = T.tileSettle(age * 1000 / T.TILE_SETTLE_MS, K.sy(LP.headH + CS) - K.sy(LP.headH))
            py = math.max(K.sy(LP.headH), py - dy)
        end
        T.tileFill(ui, px, py, pw, ph, nil, T.category[T.categoryOf(e.item)], alpha)
        T.itemIcon(ui, e.item, px + math.floor((pw - side) / 2), py + math.floor((ph - side) / 2), side, alpha)
        T.tileFrame(ui, px, py, pw, ph, T.color.tileFrame, alpha)
        if #e.items > 1 then T.tileCount(ui, px, py, pw, ph, K.num(#e.items), nil, T.color.bright, T.color.tileFrame, alpha) end
    end
    if animate and st.result then loopFade(ui, x, y, w, h, z, t, cycle) end
end

function D.sort(ui, st, x, y, w, h, z, now) orderPicture(ui, st, x, y, w, h, z, now, "sort") end
function D.auto(ui, st, x, y, w, h, z, now) orderPicture(ui, st, x, y, w, h, z, now, "auto") end
function D.cats(ui, st, x, y, w, h, z, now) orderPicture(ui, st, x, y, w, h, z, now, "cats") end

-- Settings preview, 2026-11-23: the inventory scenes follow ASCENE in the approved canvas.
local function controlCursor(ui, x, y, alpha)
    local p = ui.controlCursor or {}
    ui.controlCursor, ui.previewCursor = p, p
    p.ox, p.oy, p.z = K.origin()
    p.x, p.y, p.alpha = x, y, alpha or 1
    local b = ui.knoxClipBound
    p.clipped = b ~= nil
    if b then p.left, p.top, p.w, p.h = b[1], b[2], b[3], b[4] end
end

function D.drawCursor(ui, x, y, alpha)
    local skin = T.skin()
    if skin ~= D.cursorSkin then
        D.cursorSkin = skin
        D.cursorPath = skin ~= "sand" and skin ~= "custom" and "media/ui/knox_cursor_" .. skin .. ".png" or "media/ui/knox_cursor.png"
    end
    local texture = P.tex(D.cursorPath) or P.tex("media/ui/knox_cursor.png")
    if texture then ui:drawTexture(texture, x - 1, y - 1, alpha or 1, 1, 1, 1) end
end

function D.drawPreviewCursor(ui)
    local p = ui.previewCursor
    if not p then return end
    if p.clipped then T.clip(ui, p.left, p.top, p.w, p.h) end
    K.at(ui, p.ox, p.oy, p.z)
    D.drawCursor(ui, K.sx(p.x), K.sy(p.y), p.alpha)
    if p.clipped then T.unclip(ui) end
end

local function wayAt(t, points)
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        if t < b[1] then return lerp(a[2], b[2], (t - a[1]) / (b[1] - a[1])), lerp(a[3], b[3], (t - a[1]) / (b[1] - a[1])) end
    end
    return points[#points][2], points[#points][3]
end

local function step(t, at, dur, on)
    if not on then return t >= at and 1 or 0 end
    return easeIO((t - at) / dur)
end

-- Kahlua debug counts every local declared in a function, including expired loop
-- indices. Install the animated scenes in a separate scope once at load (2026-12-15).
local function installScenes()
local A_BEANS, A_POP, A_MILK = I("Item_Beans", "food", 1, 1), I("Item_Pop", "food", 1, 1), I("Item_Milk", "food", 1, 1)
local A_TORCH = I("Item_Flashlight", "tool", 1, 2)
local A_KETCHUP = I("Item_Ketchup", "food", 1, 2)
local A_SETTLE = {
    {A_BEANS, 0, 0}, {A_KETCHUP, 1, 0}, {CRATE[2], 2, 1},
    {A_MILK, 3, 0}, {A_POP, 4, 0}, {CRATE[4], 5, 2}, {CRATE[5], 3, 2},
}
local A_SORT = {{CRATE[2], 4, 1, 0}, {A_BEANS, 1, 2, 3}, {CRATE[3], 0, 0, 1},
    {A_POP, 3, 0, 4}, {A_MILK, 5, 2, 5}, {CRATE[4], 2, 0, 2}}
local ANIM_PICS = {["anim.switch"] = animSwitch}
local ANIM_LEN = {["anim.switch"] = 4.8, ["anim.needles"] = 5.4, ["anim.start"] = 3.6,
    ["anim.radio"] = 3.6, ["anim.blink"] = 3.2, ["anim.rmenu"] = 5.2, ["anim.vp"] = 5.6}
local ANIM_LOOP = {
    ["anim.fold"] = true, ["anim.sway"] = true, ["anim.switch"] = true, ["anim.sort"] = true,
    ["anim.roll"] = true, ["anim.bars"] = true, ["anim.hotbar"] = true,
    ["anim.start"] = true, ["anim.radio"] = true, ["anim.blink"] = true,
    ["anim.tips"] = true, ["anim.rmb"] = true, ["anim.rmenu"] = true, ["anim.news"] = true, ["anim.newgame"] = true,
}

local ROLL_WAY = {{0, -22, 96}, {0.55, 0, 0}, {0.7, 0, 0}, {1.25, 30, 102},
    {1.9, 30, 102}, {2.45, 0, 0}, {2.6, 0, 0}, {3.2, -22, 96}}

ANIM_PICS["anim.roll"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local gx = LP.gridX
    placeAt(ui, x, y, w, h, z, gx + 6 * CS + 1, 3 * CS, 1)
    local t = now - st.at
    local held = t >= 0.7 and t < 2.45
    st.roll = st.roll or {}
    K.lootRow(0, 0, W.room.microwave, ANIM_C[2].icon, true, true, #MICRO - (held and 1 or 0), 0, 1, st.roll, 3)
    K.cells(gx, 0, 6, 2 * CS, true, 3)
    for i, e in ipairs(MICRO) do
        if not held or i ~= #MICRO then K.tile(gx + e[2] * CS, e[3] * CS, e[1]) end
    end
    local move = MICRO[#MICRO]
    local dx, dy = wayAt(t, ROLL_WAY)
    local mx, my = gx + (move[2] + 0.5) * CS + dx, (move[3] + 0.5) * CS + dy
    if held then K.heldTile(mx - CS / 2, my - CS / 2, CS - 1, CS - 1, move[1]) end
    D.drawCursor(ui, K.sx(mx), K.sy(my))
end

local function animItems(ui, st, x, y, w, h, z, now, key)
    local t, on = now - st.at, st.on
    local c = T.color
    backdrop(ui, x, y, w, h, z)
    local gw = 6 * CS + 1
    local gh = 3 * CS
    placeAt(ui, x, y, w, h, z, gw, gh, 1)
    if key == "anim.fold" then
        local gy = SHI + GT
        local dy = -math.floor(CS / 2)
        local hot = t >= 0.42 and t < 0.62 or t >= 2.12 and t < 2.32
        sectionHead(0, dy, gw, W.satchel, "6x3", nil, nil, nil, nil, nil, nil, nil, nil, nil, hot)
        local amount = step(t, 0.5, 0.28, on) * (1 - step(t, 2.2, 0.28, on))
        if amount > 0 then
            local left, top = K.sx(0) - 2, K.sy(dy + gy) - 2
            T.clip(ui, left, top, K.sx(gw - 1) + 3 - left, K.sy(dy + gy + gh * amount) + 3 - top)
            K.cells(0, dy + gy, 6, gh, true, 3)
            K.tile(0, dy + gy, A_TORCH)
            K.tile(CS, dy + gy, A_BEANS)
            K.tile(2 * CS, dy + gy, CRATE[3])
            T.clip(ui, x, y, w, h)
        end
        return
    end
    K.cells(0, 0, 6, gh, true, 3)
    if key == "anim.settle" then
        for i, e in ipairs(A_SETTLE) do
            local since = t - 0.3 - (i - 1) * 0.22
            if since >= 0 then K.settled(e[2] * CS, e[3] * CS, e[1], on and since or 9) end
        end
    elseif key == "anim.sort" then
        local k = step(t, 0.9, 0.45, on) * (1 - step(t, 2.5, 0.45, on))
        for _, e in ipairs(A_SORT) do K.tile((e[2] + (e[4] - e[2]) * k) * CS, e[3] * (1 - k) * CS, e[1]) end
        K.hbutton(gw - 23, -26, 20, "sort", t >= 0.7 and t < 1.35 and c.accent or c.text, c.tileEdge)
    end
end

ANIM_PICS["anim.settle"], ANIM_PICS["anim.fold"] = animItems, animItems
ANIM_PICS["anim.sort"] = animItems

-- A closed path with matching position and velocity at both ends of the loop.

local function turnQuad(ui, tex, cx, cy, x, y, w, h, ca, sa, color, alpha)
    T.quad(ui, tex,
        cx + x * ca - y * sa, cy + x * sa + y * ca,
        cx + (x + w) * ca - y * sa, cy + (x + w) * sa + y * ca,
        cx + (x + w) * ca - (y + h) * sa, cy + (x + w) * sa + (y + h) * ca,
        cx + x * ca - (y + h) * sa, cy + x * sa + (y + h) * ca, color, alpha)
end

ANIM_PICS["anim.sway"] = function(ui, st, x, y, w, h, z, now)
    local t = now - st.at
    backdrop(ui, x, y, w, h, z)
    placeAt(ui, x, y, w, h, z, 6 * CS, 3 * CS, 1)
    K.cells(0, 0, 6, 3 * CS, true, 3)
    local phase = 2 * math.pi * t / 3.2
    local mx = 3 * CS - 113 * math.cos(phase) + 10 * math.sin(2 * phase)
    local my = 1.5 * CS + 32 * math.cos(phase) - 16 * math.sin(2 * phase)
    local angle = st.on and math.rad(11 * math.sin(phase) + 2 * math.cos(2 * phase)) or 0
    local white, glow = K.tex("media/white.png"), K.tex("media/ui/knox_tile_glow.png")
    if not st.on or not white then
        K.heldTile(mx - CS / 2, my - CS, CS - 1, 2 * CS - 1, CRATE[2])
    else
        local cx, cy = K.sx(mx), K.sy(my)
        local ca, sa = math.cos(angle) * z, math.sin(angle) * z
        local c, cat = T.color, T.glowOf(T.category.tool)
        local lx, ly, tw, th = 1 - CS / 2, 1 - CS, CS - 1, 2 * CS - 1
        turnQuad(ui, white, cx, cy, lx, ly, tw, th, ca, sa, c.accent, 1)
        turnQuad(ui, white, cx, cy, lx + 1, ly + 1, tw - 2, th - 2, ca, sa, cat.lo or cat, 1)
        if glow and cat.hi then turnQuad(ui, glow, cx, cy, lx + 1, ly + 1, tw - 2, th - 2, ca, sa, cat.hi, 0.85) end
        local icon = st.hammer
        if icon == nil then icon = getTexture(CRATE[2].icon) or false st.hammer = icon end
        if icon then
            local scale = tw * 0.72 / math.max(icon:getWidth(), icon:getHeight(), 1)
            local iw, ih = icon:getWidth() * scale, icon:getHeight() * scale
            turnQuad(ui, icon, cx, cy, -iw / 2, -ih / 2, iw, ih, ca, sa, c.bright, 0.9)
        end
    end
    D.drawCursor(ui, K.sx(mx), K.sy(my))
end

ANIM_PICS["anim.hotbar"] = function(ui, st, x, y, w, h, z, now)
    local t = now - st.at
    local p = step(t, 0.6, 0.32, st.on) * (1 - step(t, 2.2, 0.18, st.on))
    backdrop(ui, x, y, w, h, z)
    placeAt(ui, x, y, w, h, z, 600, 150, 1)
    T.clip(ui, x, y, w, K.sy(150) - y)
    hotbar(ui, (600 - HB_W) / 2, 120 - HB_H / 2 + (HB_H + 40) * p * p * (3 - 2 * p), 1)
    T.clip(ui, x, y, w, h)
    K.box(0, 150, 600, 1, T.color.border)
end

-- The load shown in the header follows the rifle entering and leaving the backpack.
local BAR_RIFLE = I("Item_RifleHunting", "wpn", 2, 4)
local BAR_WAY = {{0, 167, 10}, {0.25, 167, 10}, {1, 8, 10}, {2.05, 8, 10}, {2.75, 167, 10}, {3.2, 167, 10}}
ANIM_PICS["anim.bars"] = function(ui, st, x, y, w, h, z, now)
    local t = now - st.at
    backdrop(ui, x, y, w, h, z)
    local gw, gy = 8 * CS, SHI + GT
    placeAt(ui, x, y, w, h, z, 10 * CS, gy + 4 * CS, 1)
    local loaded = t >= 1 and t < 2.05
    local k = step(t, 1, 0.22, st.on) - step(t, 2.05, 0.22, st.on)
    sectionHead(0, 0, gw + 1, W.moduleBag, nil, loaded and 7.2 or 4.2, 12, loaded and 12 or 4, 32,
        nil, nil, nil, (4.2 + 3 * k) / 12, (4 + 8 * k) / 32)
    K.cells(0, gy, 8, 4 * CS, true, 3)
    K.tile(0, gy, A_KETCHUP)
    K.tile(CS, gy, A_BEANS)
    K.tile(2 * CS, gy, A_MILK)
    local dx, dy = wayAt(t, BAR_WAY)
    local mx, my = 5 * CS + dx, gy + dy
    if loaded then
        K.tile(5 * CS, gy, BAR_RIFLE)
    else
        local col, row = math.floor(mx / CS), math.floor(dy / CS)
        if col >= 0 and col < 8 and row >= 0 and row < 4 then
            local tint = col >= 3 and col + 2 <= 8 and row == 0 and T.color.ok or T.color.bad
            local left, top = K.sx(col * CS + 1), K.sy(gy + row * CS + 1)
            local pw = K.sx(math.min(8, col + 2) * CS) - left
            local ph = K.sy(gy + 4 * CS) - top
            T.rect(ui, left, top, pw, ph, tint, 0.22)
            T.tileFrame(ui, left, top, pw, ph, tint, 1, 1)
        end
        K.heldTile(mx - 8, my - 10, 2 * CS - 1, 4 * CS - 1, BAR_RIFLE)
    end
    D.drawCursor(ui, K.sx(mx), K.sy(my))
end

local ANIM_IDS, ANIM_POSITION = {}, {}
for _, group in ipairs(T.ANIM_GROUPS) do
    for _, key in ipairs(group.keys) do
        ANIM_IDS[#ANIM_IDS + 1] = key
        ANIM_POSITION[key] = #ANIM_IDS
    end
end

local function nextAnimation(index)
    repeat index = index % #ANIM_IDS + 1 until ANIM_PICS[ANIM_IDS[index]]
    return index
end

function D.anim(ui, st, x, y, w, h, z, now)
    if ui.previewScale then backdrop(ui, x, y, w, h, z) return end
    if st.draw ~= D.anim then
        st.draw, st.index, st.playing, st.scene = D.anim, nil, nil, nil
    end
    if not st.index then st.index = nextAnimation(0) end
    if not ANIM_PICS[st.focus] and st.playing == ANIM_IDS[st.index] and now - st.scene.at >= (st.duration or 3.2) then
        st.index = nextAnimation(st.index)
    end
    local key = ANIM_PICS[st.focus] and st.focus or ANIM_IDS[st.index]
    local on = T.animOn(key)
    local duration = ANIM_LEN[key] or 3.2
    if key == "anim.place" then duration = on and 17.1 or 15 end
    if st.playing ~= key or st.scene.on ~= on or st.scene.art then
        st.playing, st.duration, st.scene = key, duration, {at = now, on = on}
        st.previous = nil
        if key == "anim.place" then P.restartVideo(on and "transition_on" or "transition_off") end
    elseif now - st.scene.at >= duration then
        if ANIM_LOOP[key] then
            st.scene.at = st.scene.at + math.floor((now - st.scene.at) / duration) * duration
        else
            st.scene = {at = now, on = on}
            if key == "anim.place" then P.restartVideo(on and "transition_on" or "transition_off") end
        end
    end
    local footer = math.floor(30 * z + 0.5)
    local bound = ui.knoxClipBound
    local bx, by, bw, bh
    local left, top, right, bottom = x, y, x + w, y + h - footer
    if bound then
        bx, by, bw, bh = bound[1], bound[2], bound[3], bound[4]
        left, top = math.max(left, bx), math.max(top, by)
        right, bottom = math.min(right, bx + bw), math.min(bottom, by + bh)
    end
    T.clipBound(ui, left, top, math.max(0, right - left), math.max(0, bottom - top))
    if right > left and bottom > top then
        ANIM_PICS[key](ui, st.scene, x, y, w, h - footer, z, now, key)
        if T.animOn() and not ANIM_LOOP[key] then
            recordCycleFade(ui, left, top, right - left, bottom - top, now - st.scene.at, duration)
        end
    end
    T.clipBound(ui, bx, by, bw, bh)
    T.clip(ui, x, y, w, h)
    if st.labelKey ~= key then
        st.labelKey = key
        st.label = T.upper(getText("IGUI_KnoxSC_AnimPart_" .. string.sub(key, 6)))
        st.number = ANIM_POSITION[key] .. " / " .. #ANIM_IDS
    end
    if st.onText == nil then
        st.onText = T.upper(getText("IGUI_KnoxSC_On"))
        st.offText = T.upper(getText("IGUI_KnoxSC_Off"))
    end
    local c = T.color
    K.at(ui, x, y + h - footer, z)
    K.box(0, 0, w / z, 30, c.screen)
    K.txt(st.label, 16, 15, 14, 600, c.text)
    K.txt(on and st.onText or st.offText, 28 + K.measure(st.label, 14, 600, 1.2), 15, 14, 700, on and c.accent or c.dim)
    K.txt(st.number, w / z - 16, 15, 14, 500, c.dim, "right")
end

-- Inventory controls, 2026-11-23: CT_LOOT, CT_BAG and CTL_PLAY from settings_v2.
local CT_BAG = {
    {I("Item_HandGun", "wpn", 1, 2), 0, 0}, {I("Item_FirstAid", "med", 2, 2), 1, 0},
    {I("Item_WaterBottle", "food", 1, 2), 3, 0}, {A_TORCH, 4, 0},
    {I("Item_Pills", "med", 1, 1), 5, 0}, {I("Item_Lighter", "misc", 1, 1), 5, 1},
    {I("Item_Cheese", "food", 1, 1), 0, 2}, {CRATE[6], 3, 2},
}
local CT_LOOT = {
    {A_BEANS, 0, 0}, {A_POP, 1, 0}, {I("Item_Bandage", "med", 1, 1, 4), 2, 0}, {CRATE[2], 3, 0},
    {I("Item_PistolAmmo", "ammo", 1, 1, 38), 0, 1}, {I("Item_BerettaClip", "ammo", 1, 1), 1, 1},
    {CRATE[4], 0, 2}, {I("Item_Scope4x", "ammo", 1, 1), 2, 2},
}
local CT_TORCH = I("Item_Flashlight", "tool", 2, 1)
local CT_SORT = {{0, 0}, {2, 0}, {4, 0}, {5, 0}, {1, 0}, {1, 1}, {1, 2}, {2, 2}}
local CT_LX, CT_GY = 6 * CS + 57, 28
local CT_GAP = math.floor(CS * 0.2 + 0.5)
local CT_SW, CT_SH = CT_LX + 4 * CS + 1, CT_GY + 3 * CS + 47
local CT_SPLIT_H = 212
local CT_AID_BOTTOM = CT_GY + CS / 2 + 28 + 3 * CS + CT_GAP + 25
local CT_HINT_Y = {open = CT_AID_BOTTOM + 8, alt = CT_SPLIT_H + 10}
local CT_MOVES = {
    quickMove = {4.6, {1, 2.7}, {{0, 150, 150}, {0.8, CT_LX + 24, 52}, {1.3, CT_LX + 24, 52}, {2.5, 264, 52}}},
    select = {4.6, {0.9, 1.7, 2.5}, {{0, 300, 150}, {0.8, 24, 148}, {1, 24, 148}, {1.6, 168, 148}, {1.8, 168, 148}, {2.4, 264, 52}}},
    rotate = {4.8, {1.7}, {{0, 330, 150}, {0.7, 216, 76}, {0.9, 216, 76}, {1.5, 96, 129}, {1.9, 96, 129}, {2.5, 96, 148}}},
    lock = {4.4, {1, 2.8}, {{0, 300, 160}, {0.8, 96, 76}}},
    sort = {4.8, {1}, {{0, 200, 190}, {0.8, 216, 148}}},
    toggle = {4.4, {0.9, 2.9}},
    hotbarMove = {4.6, {0.8}},
    open = {3.6, {1, 1.18}, {{0, 300, 150}, {0.8, 96, 76}}},
    alt = {7.6, {1}, {{0, 150, 150}, {0.8, CT_LX + 24, 100}, {1.5, CT_LX + 24, 100}, {2.8, 300, 186}}},
    menu = {3.6, {1}, {{0, 300, 150}, {0.8, 96, 76}, {1.3, 96, 76}, {2.1, 334, 82}}},
    inspect = {3.6, {1}, {{0, 300, 150}, {0.8, 24, 76}}},
    quickItems = {4.8, {1.5, 3.4}, {{0, 150, 150}, {0.8, CT_LX + 72, 100}}},
}
local CT_ORDER = {"quickMove", "select", "alt", "open", "menu", "inspect", "rotate", "lock", "sort", "hotbarMove", "quickItems", "toggle"}
local controlsOverlay

local function controlTile(e, ox, k, dest)
    local gx, gy = ox + e[2] * CS, CT_GY + e[3] * CS
    if dest then gx, gy = lerp(gx, ox + dest[1] * CS, k), lerp(gy, CT_GY + dest[2] * CS, k) end
    K.tile(gx, gy, e[1])
end

local function controlTransfer(e, fromX, toX, toY, t, at, done, now, seed)
    local gx, gy = fromX + e[2] * CS, CT_GY + e[3] * CS
    if t >= done then
        K.settled(toX, toY, e[1], t - done)
        return
    end
    local c = T.color
    local jx = math.floor(0.45 * math.sin(now * 19 + seed) + 0.35 * math.sin(now * 11 + seed * 2.1) + 0.5)
    local jy = math.floor(0.4 * math.sin(now * 15 + seed * 1.3) + 0.3 * math.sin(now * 9 + seed * 0.7) + 0.5)
    K.tile(gx, gy, e[1], 0.4, jx, jy)
    K.frame(gx + 1, gy + 1, CS - 1, CS - 1, c.accent, 2)
    local fill = math.floor((CS - 1) * (t - at) / (done - at))
    if fill > 0 then
        K.box(gx + 1, gy + CS - fill, CS - 1, fill, c.accent, 0.16)
        K.box(gx + 1, gy + CS - fill, CS - 1, math.min(2, fill), c.accent, 0.9)
    end
    local breath = 0.5 + 0.5 * math.sin(t * math.pi * 1.6)
    K.box(toX + 1, toY + 1, CS - 1, CS - 1, c.accent, 0.04 + 0.06 * breath)
    K.frame(toX + 1, toY + 1, CS - 1, CS - 1, c.accent, 1, 0.35 + 0.5 * breath)
    K.box(toX + 3, toY + 3, 18, 18, c.accent)
    K.txt("1", toX + 12, toY + 12, 14, 600, c.ink, "centre")
end

local CT_AID = {
    {CT_LOOT[3][1], 0, 0}, {I("Item_AlcoholWipes", "med", 1, 1, 3), 1, 0},
    {I("Item_SutureNeedle", "med", 1, 1), 2, 0}, {I("Item_PillsPainkiller", "med", 1, 1), 3, 0},
    {I("Item_Splint", "med", 1, 1), 0, 1}, {I("Item_Bandage", "med", 1, 1, 2), 2, 1},
}
local CT_HALF = I("Item_PistolAmmo", "ammo", 1, 1, 19)
local function controlWindow(ui, x, y, w, h, k, ox, oy, ow, oh)
    local c = T.color
    if k < 1 then
        local sx, sy = math.floor(ox + (x - ox) * k), math.floor(oy + (y - oy) * k)
        local sw, sh = math.floor(ow + (w - ow) * k), math.floor(oh + (h - oh) * k)
        local a = 0.15 + 0.8 * k
        K.box(sx, sy, sw, sh, c.window, a)
        K.box(sx, sy, sw, math.min(sh, math.floor(28 * k + 0.5)), c.header, a)
        K.frame(sx, sy, sw, sh, c.accent, 1, a)
        return false
    end
    K.box(x + 4, y + 6, w, h, BLACK, 0.45)
    K.box(x, y, w, h, c.window)
    K.box(x, y, w, 28, c.header)
    K.box(x, y + 28, w, 1, c.border)
    K.frame(x, y, w, h, c.accent, 2, 0.5)
    local top = K.sy(y + 4)
    local size = K.sy(y + 24) - top
    T.closeButton(ui, K.sx(x + w - 4) - size, top, size, false)
    return true
end

local function controlAid(ui, st, t)
    if t < 1.18 then return end
    local c = T.color
    local gap, x, y = CT_GAP, 3 * CS, CT_GY + CS / 2
    local w, h = 4 * CS + 3 * gap + 25, 28 + 3 * CS + gap + 25
    local k = T.animOn() and outQ(clamp01((t - 1.18) / 0.17)) or 1
    if not controlWindow(ui, x, y, w, h, k, CS, CT_GY, 2 * CS, 2 * CS) then return end
    local info, infoRight = "4x2  2.2/4.0", x + w - 32
    K.txt(info, infoRight, y + 14, 15, 500, c.dim, "right")
    local left, top = K.sx(x + 8), K.sy(y)
    local titleW = K.sx(infoRight - K.measure(info, 15, 500) - 8) - left
    if titleW > 0 then
        local _, _, scale = K.origin()
        local font = K.font("head", 14 * scale)
        local _, ty = T.inkOrigin(W.aid, left, top, titleW, K.sy(y + 28) - top, font)
        st.aidTitle = st.aidTitle or {}
        if st.aidTitleAt ~= st.at then st.aidTitleAt, st.aidTitle.text = st.at, nil end
        T.marquee(ui, st.aidTitle, W.aid, left, ty, titleW, c.text, font, 1, ui.knoxClipBound)
    end
    local gx, gy = x + 12, y + 40
    for i = 0, 3 do K.cells(gx + i * (CS + gap), gy, 1, CS, true) end
    K.cells(gx + math.floor(3 * gap / 2), gy + CS + gap, 4, 2 * CS, true)
    for _, e in ipairs(CT_AID) do
        local dx = e[3] == 0 and e[2] * (CS + gap) or math.floor(3 * gap / 2) + e[2] * CS
        K.tile(gx + dx, gy + e[3] * (CS + gap), e[1])
    end
end

local function controlButton(x, y, w, h, text, size, primary)
    local c = T.color
    K.box(x, y, w, h, primary and c.accent or c.buttonBg)
    K.frame(x, y, w, h, primary and c.accent or c.tileEdge, 1)
    K.txt(text, x + w / 2, y + h / 2, size, 600, primary and c.ink or c.text, "centre")
end

local function controlSplit(ui, t)
    if t < 1 or t >= 3.13 then return end
    local c, w, h = T.color, 336, CT_SPLIT_H
    local k = outQ(clamp01((t - 1) / 0.17)) * (1 - clamp01((t - 3) / 0.13)) ^ 2
    if not controlWindow(ui, 0, 0, w, h, k, w * 0.35, h * 0.35, w * 0.3, h * 0.3) then return end
    K.txt(W.split, 12, 14, 14, 600, c.bright, nil, 1, 1.2)
    K.txt("38", w - 32, 14, 15, 500, c.dim, "right")
    K.txt(W.ammo, 12, 47, 15, 500, c.text)
    controlButton(12, 67, 36, 36, "-", 20)
    controlButton(w - 48, 67, 36, 36, "+", 20)
    K.txt("19 / 38", w / 2, 85, 20, 600, c.bright, "centre")
    K.box(12, 126, w - 24, 3, c.line)
    K.box(12, 126, (w - 24) / 2, 3, c.accent)
    K.box(w / 2 - 8, 119, 16, 16, c.accent)
    K.txt("1", 12, 145, 14, 600, c.dim)
    K.txt("37", w - 12, 145, 14, 600, c.dim, "right")
    controlButton(176, 173, 78, 27, W.cancel, 14)
    controlButton(266, 173, 58, 27, W.confirm, 14, true)
end

local function drawControlGrids(ui, st, id, t, play, now)
    local c = T.color
    local open = id == "toggle" and clamp01((t - 0.9) / 0.14) * (1 - clamp01((t - 2.9) / 0.14)) or 1
    if open <= 0 then return end
    if open < 1 then T.uiPartAlpha(open) end
    local move = id == "quickMove"
    local used = (move and t >= 1 and 1 or 0) - (move and t >= 2.7 and 1 or 0)
    st.bagTitle = st.bagTitle or {}
    sectionHead(0, 2, 6 * CS + 1, W.school, nil, 4.6 + (move and t >= 1 and 0.4 or 0), 15, 14 + used, 18,
        nil, ui, st.bagTitle)
    K.cells(0, CT_GY, 6, 3 * CS, true, 3)
    K.lootHeader(CT_LX, 2, 4 * CS + 1, W.crate, "4x3", 0, SHI)
    K.cells(CT_LX, CT_GY, 4, 3 * CS, true, 3)
    for i, e in ipairs(CT_LOOT) do
        if id == "alt" and i == 5 and t >= 1 then
            local gy = CT_GY + CS
            K.tile(CT_LX, gy, t >= 3 and CT_HALF or e[1])
            if t < 3 then K.frame(CT_LX + 1, gy + 1, CS - 1, CS - 1, c.accent, 2)
            else
                local gx = CT_LX + 2 * CS
                K.settled(gx, gy, CT_HALF, t - 3)
                local pulse = (0.55 + 0.45 * math.sin(t * math.pi * 3)) * math.min(1, 8 - t)
                K.frame(gx + 1, gy + 1, CS - 1, CS - 1, c.accent, 2, pulse)
            end
        elseif not (move and t >= 1 and i == 1) then controlTile(e, CT_LX) end
        if id == "quickItems" and i == 6 and t >= 0.75 then
            K.box(CT_LX + CS + 1, CT_GY + CS + 1, CS - 1, CS - 1, T.color.bright, 0.06)
        end
    end
    local sorting = id == "sort" and clamp01((t - 1) / 0.42) or 0
    for i, e in ipairs(CT_BAG) do
        if id == "rotate" and i == 4 and t >= 0.9 then
            if t < 2.5 then
                K.tile(4 * CS, CT_GY, e[1], 0.35)
                K.frame(4 * CS + 1, CT_GY + 1, CS - 1, 2 * CS - 1, c.accent, 2)
            else K.tile(CS, CT_GY + 2 * CS, CT_TORCH) end
        elseif not (move and t >= 2.7 and i == 5) then
            controlTile(e, 0, sorting, CT_SORT[i])
        end
        if id == "menu" and i == 2 and t >= 1 then
            K.box(CS + 1, CT_GY + 1, 2 * CS - 1, 2 * CS - 1, c.accent, 0.14)
            K.frame(CS + 1, CT_GY + 1, 2 * CS - 1, 2 * CS - 1, c.accent, 2)
        end
        if id == "inspect" and i == 1 and t >= 1 then
            K.frame(1, CT_GY + 1, CS - 1, 2 * CS - 1, c.accent, 1)
            K.frame(2, CT_GY + 2, CS - 3, 2 * CS - 3, c.tileFrame, 1)
        end
        if id == "select" and t < 3.9 and ((i == 7 and t >= 0.9) or (i == 8 and t >= 1.7) or (i == 5 and t >= 2.5)) then
            K.frame(e[2] * CS + 1, CT_GY + e[3] * CS + 1, CS - 1, CS - 1, c.accent, 2)
        end
    end
    if move then
        if t >= 1 then controlTransfer(CT_LOOT[1], CT_LX, CS, CT_GY + 2 * CS, t, 1, 1.65, now, 6.3) end
        if t >= 2.7 then controlTransfer(CT_BAG[5], 0, CT_LX, CT_GY, t, 2.7, 3.35, now, 0) end
    elseif id == "lock" and t >= 1 and t < 2.8 then
        local x, y = CS + 5, CT_GY + 5
        K.box(x + 2, y, 6, 2, c.accent)
        K.box(x + 2, y + 2, 2, 2, c.accent)
        K.box(x + 6, y + 2, 2, 2, c.accent)
        K.box(x, y + 4, 10, 6, c.accent)
    end
    if id == "open" then controlAid(ui, st, t)
    elseif id == "alt" then controlSplit(ui, t) end
    if play[3] then
        local mx, my = wayAt(t, play[3])
        if id == "rotate" and t >= 0.9 and t < 2.5 then
            local k = outQ(clamp01((t - 1.7) / 0.13))
            local pw, ph = lerp(CS - 1, 2 * CS - 1, k), lerp(2 * CS - 1, CS - 1, k)
            K.heldTile(mx - pw / 2, my - ph / 2, pw, ph, k >= 1 and CT_TORCH or A_TORCH)
        end
        controlCursor(ui, mx, my, open)
    end
    if open < 1 then T.uiPartAlpha(1) end
end

local function controlHotbar(ui, t)
    local hx, hy = (CT_SW - HB_W) / 2, (CT_GY + 3 * CS + 1 - HB_H) / 2
    local sx0, ty = hx + HB_HANDS + HB_M + 1, hy + HB_M + 1
    local stride = HB_S + HB_G
    local x = lerp(sx0 + 2.5 * stride, sx0 + HB_S / 2, clamp01(t / 0.7))
    local y = lerp(hy - 30, ty + HB_S / 2, clamp01(t / 0.7))
    if t >= 1.2 then x = lerp(sx0 + HB_S / 2, sx0 + 2 * stride + HB_S / 2, clamp01(t - 1.2)) end
    local held, done = t >= 1.2 and t < 2.6, t >= 2.6
    hotbar(ui, hx, hy, 1, held and 1 or nil, done)
    if held then K.heldTile(x - HB_S / 2, y - HB_S / 2, HB_S - 1, HB_S - 1, CT_RIFLE) end
    controlCursor(ui, x, y)
end

function D.inspectActive(ui)
    local panel = ui.previewGuests and ui.previewGuests.inspect
    local scene = panel and panel.scene
    if not scene or ui.closing or ui.capture or not panel:getIsVisible() then return false end
    if (scene.dragging and isMouseButtonDown(0)) or (scene.panning and isMouseButtonDown(1)) then return true end
    local mx, my = ui:getMouseX() - panel:getX() - scene:getX(), ui:getMouseY() - panel:getY() - scene:getY()
    return mx >= 0 and my >= 0 and mx < scene:getWidth() and my < scene:getHeight()
end

function D.controls(ui, st, x, y, w, h, z, now, focus)
    if not CT_MOVES[focus] then focus = nil end
    local id = st.id
    if focus then
        id = focus
    elseif not st.auto or not id or now - st.at >= CT_MOVES[id][1] then
        st.index = st.auto and st.index % #CT_ORDER + 1 or 1
        id = CT_ORDER[st.index]
    end
    if id == "inspect" and st.id == id and D.inspectActive(ui) then
        st.at = now - 1.8
    elseif id ~= st.id or st.auto ~= (not focus) then st.id, st.at = id, now end
    st.auto = not focus
    local play = CT_MOVES[id]
    local t = (now - st.at) % play[1]
    backdrop(ui, x, y, w, h, z)
    local sceneH = CT_HINT_Y[id] or CT_SH - 20
    local bodyH = math.max(1, h - math.floor(48 * z + 0.5))
    placeAt(ui, x, y, w, bodyH, z, CT_SW, sceneH, math.min(1, w / (z * CT_SW), bodyH / (z * sceneH)))
    if id == "hotbarMove" then controlHotbar(ui, t) else drawControlGrids(ui, st, id, t, play, now) end
    controlsOverlay(ui, st, id, t, now, x, y, w, bodyH, z)
    local controls = KnoxControls
    local binding = controls.get(id)
    if st.binding ~= binding or st.labelId ~= id or not st.captionUpper then
        local shown = controls.label(binding)
        if id == "hotbarMove" and binding ~= "" then
            if binding == "key:" .. tostring(Keyboard.KEY_LMENU) or binding == "key:" .. tostring(Keyboard.KEY_RMENU) then shown = "Alt" end
            shown = shown .. "+" .. getText("IGUI_Knox_LMB")
        end
        st.binding, st.labelId, st.label, st.caption = binding, id, T.upper(shown), T.upper(controls.name(id))
        st.captionUpper = true
    end
    K.at(ui, x, y, z)
    local kw = math.max(24, K.measure(st.label, 14, 600) + 14)
    local captionW = K.measure(st.caption, 15, 500)
    local cx = (w / z - kw - 6 - captionW) / 2
    local yy, a = h / z - 36, 0
    for _, at in ipairs(play[2]) do if t >= at then a = math.max(a, 1 - (t - at) / 0.22) end end
    if id == "hotbarMove" and t >= 0.8 and t < 2.6 then a = 1 end
    local c = T.color
    local left, top = K.sx(cx), K.sy(yy)
    local font = K.font("head", 14 * z)
    local inkLeft, inkTop, inkRight, inkBottom = T.inkBox(font, st.label)
    local inkW, inkH = inkRight - inkLeft, inkBottom - inkTop
    local width = K.sx(cx + kw) - left
    local height = K.sy(yy + 20) - top
    -- Match the parity of the ink so the two margins can be equal in whole pixels.
    width = width + (width - inkW) % 2
    height = height + (height - inkH) % 2
    T.rect(ui, left, top, width, height, c.header)
    if a > 0 then T.rect(ui, left, top, width, height, c.accent, a) end
    T.tileFrame(ui, left, top, width, height, a > 0 and c.accent or c.tileEdge)
    if not st.hintBand then st.hintBand, st.hintOpts = {}, {} end
    local band, opts = st.hintBand, st.hintOpts
    local _, originY = T.inkOrigin(st.label, left, top, width, height, font)
    band[1] = left + (width - inkW) / 2 - inkLeft
    band[2] = top + (top + (height - inkH) / 2 - inkTop - originY)
    band[3], band[4] = width, height
    opts.align, opts.font = "left", font
    T.label(ui, st.label, band, a > 0.35 and c.ink or c.text, opts)
    band[1], band[2], band[3] = left + width + K.sx(cx + kw + 6) - K.sx(cx + kw), top, 0
    opts.align, opts.font = "left", K.font("body", 15 * z)
    T.label(ui, st.caption, band, c.dim, opts)
    recordCycleFade(ui, x, y, w, h, t, play[1])
end

local function previewExtra(st, key, x, y, w, h, mx, my, dt)
    local mode = T.choice(key)
    local p = st[key]
    if not p then p = {} st[key] = p end
    local over = mx >= x - 30 and mx <= x + w + 30 and my >= y - 30 and my <= y + h + 30
    p.hold = over and 0.5 or math.max(0, (p.hold or 0) - dt)
    local on = mode == "show" or (mode == "hover" and p.hold > 0)
    p.a = toward(p.a, on, dt, on and 0.2 or 0.4)
    return p.a
end

local function menuButton(x, y, w, h, title, alpha)
    if alpha <= 0 then return end
    local c = T.color
    K.box(x, y, w, h, c.buttonBg, alpha * 0.88)
    K.frame(x, y, w, h, c.tileEdge, 1, alpha)
    K.txt(title, x + w / 2, y + h / 2, 15, 600, c.text, "centre", alpha)
end

function D.parts(ui, st, x, y, w, h, z, now, dt)
    ui:drawRect(x, y, w, h, 1, 0, 0, 0)
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    if st.menuScene ~= scene or st.place == nil then
        st.menuScene = scene
        st.place = KnoxMenuPlace and KnoxMenuPlace.current and KnoxMenuPlace.current() or "camp"
    end
    local recording = st.place == "bar" and "bar_camera" or "camp_settings"
    cover(ui, P.videoTex(recording), 1920, 1080, x, y, w, h, 0, 1)
    local Wc, Hc = w / z, h / z
    local c = T.color
    local mx, my = (ui:getMouseX() - x) / z, (ui:getMouseY() - y) / z
    dt = dt or 0
    K.at(ui, x, y, z)
    local logo = P.tex("media/ui/PZ_Logo_New.png")
    if logo then
        local scale = Wc / 1920
        local lx, ly = 50 * scale, 50 * scale
        local lw, lh = logo:getWidth() * scale, logo:getHeight() * scale
        local alpha = previewExtra(st, "menu.logo", lx, ly, lw, lh, mx, my, dt)
        if alpha > 0 then
            local px, py = K.sx(lx), K.sy(ly)
            ui:drawTextureScaled(logo, px, py, K.sx(lx + lw) - px, K.sy(ly + lh) - py, alpha, 1, 1, 1)
        end
    end
    local bugHidden = T.choice("menu.bug") == "hide"
    local bugY, termsY, buttonX = Hc - 48, Hc - 88, Wc - 361
    local termsShift = bugHidden and bugY - termsY or 0
    termsY = termsY + termsShift
    st.bug = st.bug or T.upper(getText("UI_ReportBug"))
    st.terms = st.terms or T.upper(getText("UI_TermsOfService_MainMenu"))
    menuButton(buttonX, bugY, 345, 32, st.bug, previewExtra(st, "menu.bug", buttonX, bugY, 345, 32, mx, my, dt))
    menuButton(buttonX, termsY, 345, 32, st.terms, previewExtra(st, "menu.terms", buttonX, termsY, 345, 32, mx, my, dt))
    local mods = previewExtra(st, "menu.mods", 16, Hc - 80, 200, 64, mx, my, dt)
    menuButton(16, Hc - 80, 200, 28, "Mod 1", mods)
    menuButton(16, Hc - 44, 200, 28, "Mod 2", mods)
    local a = previewExtra(st, "menu.zb", 10, 8, 240, 40, mx, my, dt)
    if a > 0 then
        K.txt("ZombieBuddy", 10, 17, 14, 500, c.ok, nil, a)
        K.txt("Java: Knox Inventory", 10, 36, 14, 500, c.accent, nil, a)
    end
    a = previewExtra(st, "menu.version", Wc / 2 - 170, Hc - 26, 340, 20, mx, my, dt)
    st.version = st.version or (MainScreen and MainScreen.instance and MainScreen.instance.versionBtn and MainScreen.instance.versionBtn.title) or "42"
    if a > 0 then K.txt(st.version, Wc / 2, Hc - 16, 14, 500, c.text, "centre", a) end
    local newsH = 2 * NH + NGAP
    local offset
    if T.choice("menu.terms") == "hide" then
        offset = bugHidden and 109 or 69
    else
        offset = termsY - 12 - (Hc - 125)
    end
    if st.newsOffset == nil or not T.animOn("anim.news") then
        st.newsOffset = offset
    elseif offset ~= st.newsTarget then
        st.newsFrom, st.newsAt = st.newsOffset, now
    end
    st.newsTarget = offset
    if st.newsOffset ~= offset then
        local k = math.min(1, (now - st.newsAt) / 0.26)
        st.newsOffset = lerp(st.newsFrom, offset, k * k * (3 - 2 * k))
    end
    local cx, cy = Wc - NW - 40, Hc - newsH - 125 + st.newsOffset
    a = previewExtra(st, "menu.knews", cx, cy, NW, newsH, mx, my, dt)
    if a <= 0 or not (KnoxMenuNewsCards and KnoxMenuNewsCards.picturePosts) then return end
    local list, per = KnoxMenuNewsCards.picturePosts()
    if not list then return end
    st.pic = st.pic or {}
    st.pic[1], st.pic[2], st.pic[3], st.pic[4] = x, y, w, h
    T.uiPartAlpha(a)
    for i = 1, math.min(per or 2, #list) do newsCard(ui, list[i], cx, cy + (i - 1) * (NH + NGAP), NW, NH, now, st.pic) end
    T.uiPartAlpha(1)
end

-- Лагерь: the camp as the menu shows it (the author's recording of it), nothing over it (the author 16.11: "убери все
-- что ты налепил поверх видоса")
function D.camp(ui, st, x, y, w, h, z, now)
    ui:drawRect(x, y, w, h, 1, 0, 0, 0)
    cover(ui, P.videoTex("camp_settings"), 1920, 1080, x, y, w, h, 0, 1)
end

-- Зимний бар: two frames of Knox's bar drawn by its own code (tools/barframe, no heroes) - with the high quality and
-- without; the switch crosses one into the other (0.4 s)
function D.bar(ui, st, x, y, w, h, z, now, dt)
    ui:drawRect(x, y, w, h, 1, 0, 0, 0)
    st.k = toward(st.k, T.switch("barHigh"), dt or 0, 0.4)
    cover(ui, P.tex("media/ui/firstrun/bar_low.png"), 1200, 400, x, y, w, h, 0, 1)
    if st.k > 0 then cover(ui, P.tex("media/ui/firstrun/bar_high.png"), 1200, 400, x, y, w, h, 0, st.k) end
end

ANIM_PICS["anim.radio"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxDashboard and KnoxDashboard.radioPicture) then return end
    if not st.radio then st.radio = KnoxDashboard.radioPicture(30, 100) end
    local t = now - st.at
    local scale = math.min(z * 1.6, (w - 16 * z) / 284, (h - 16 * z) / 126)
    if scale <= 0 then return end
    local left = x + math.floor((w - 284 * scale) / 2)
    local top = y + math.floor((h - 126 * scale) / 2)
    st.radio.st.at = t >= 1.2 and t < 2.4 and 101 or 100
    local turn = st.on and t * 200 or 0
    st.radio:radioOn(ui, left, top, scale, now * 1000, turn, st.on)
    if KnoxDashboard.radioReelsPicture then
        KnoxDashboard.radioReelsPicture(st.radio, ui, left + 142 * scale, top + 92 * scale, scale, turn)
    end
end

ANIM_PICS["anim.place"] = function(ui, st, x, y, w, h)
    ui:drawRect(x, y, w, h, 1, 0, 0, 0)
    local name = st.on and "transition_on" or "transition_off"
    -- Fill the card the same way as the main-menu preview (the author, 2026-12-11).
    cover(ui, P.videoTex(name), 1920, 1080, x, y, w, h, 0, 1)
end

ANIM_PICS["anim.bar"] = function(ui, st, x, y, w, h, z, now)
    ui:drawRect(x, y, w, h, 1, 0, 0, 0)
    local dx = st.on and math.sin((now - st.at) * math.pi * 2 / 3.2) * 40 or 0
    cover(ui, P.videoTex("bar_camera"), 1920, 1080, x + (dx - 50) * z, y, w + 100 * z, h, 0, 1)
end

do
    -- The two posts and banners used in settings_v2, independent of the live feed order and read state.
    local ANIM_NEWS_PIN = {frame = {r = 224/255, g = 182/255, b = 94/255}}
    local ANIM_NEWS_TECH = {frame = {r = 134/255, g = 168/255, b = 191/255},
        new = {r = 108/255, g = 160/255, b = 80/255}, banner = "media/knox/news/tech_banner.png"}
    local ANIM_NEWS_H = 96

    ANIM_PICS["anim.news"] = function(ui, st, x, y, w, h, z, now)
        backdrop(ui, x, y, w, h, z)
        local news = KnoxMenuNewsCards
        if not (news and news.picturePosts and news.picturePost) then return end
        local posts = news.picturePosts()
        if not posts then return end
        if st.newsPosts ~= posts then
            st.newsPosts, st.pinned, st.tech = posts, nil, nil
            for i, post in ipairs(posts) do
                if post.tag == "pinned" then st.pinned = news.picturePost(posts, i)
                elseif post.tag == "tech" and post.date == "15.11.2026" then st.tech = news.picturePost(posts, i) end
                if st.pinned and st.tech then break end
            end
        end
        if not (st.pinned and st.tech) then return end
        local t = now - st.at
        local k = step(t, 0.48, 0.7, st.on) - step(t, 1.94, 0.7, st.on)
        local hop = ANIM_NEWS_H + NGAP
        local fit = math.min(1.35, (w / z - 16) / NW, (h / z - 16) / ANIM_NEWS_H)
        if fit <= 0 then return end
        placeAt(ui, x, y, w, h, z, NW, ANIM_NEWS_H, fit)
        local px, py = K.sx(0), K.sy(0)
        local right, bottom = K.sx(NW), K.sy(ANIM_NEWS_H)
        local bound = ui.knoxClipBound
        local bx, by, bw, bh
        if bound then
            bx, by, bw, bh = bound[1], bound[2], bound[3], bound[4]
            px, py = math.max(px, bx), math.max(py, by)
            right, bottom = math.min(right, bx + bw), math.min(bottom, by + bh)
        end
        if right <= px or bottom <= py then return end
        T.clipBound(ui, px, py, right - px, bottom - py)
        st.pic = st.pic or {0, 0, 0, 0}
        st.pic[1], st.pic[2], st.pic[3], st.pic[4] = px, py, right - px, bottom - py
        local off = math.floor(k * hop + 0.5)
        if off < ANIM_NEWS_H then
            newsCard(ui, st.pinned, 0, -off, NW, ANIM_NEWS_H, k * 2.4, st.pic, ANIM_NEWS_PIN)
        end
        if off > NGAP then
            newsCard(ui, st.tech, 0, hop - off, NW, ANIM_NEWS_H, k * 2.4, st.pic, ANIM_NEWS_TECH)
        end
        T.clipBound(ui, bx, by, bw, bh)
    end
end

-- Settings scenes, 2026-11-23: actual dashboard and crosshair components over
-- their existing isolated demo worlds. The guests display only; the settings
-- window handles its own input and puts each guest away when its scene leaves.
local function passive() return false end
local function guestOf(win, id, create, a, b, c)
    win.previewGuests = win.previewGuests or {}
    local guest = win.previewGuests[id]
    if not guest then
        guest = create(a, b, c)
        if not guest then return end
        guest.onMouseDown, guest.onMouseUp, guest.onMouseUpOutside = passive, passive, passive
        guest.onRightMouseDown, guest.onRightMouseUp = passive, passive
        guest.onMouseWheel, guest.isMouseOver = passive, passive
        win.previewGuests[id] = guest
        if guest.setWantMouseEvents then guest:setWantMouseEvents(false) end
    end
    return guest
end

local function guestView(st, win, x, y, w, h)
    local view = st.view or {}
    st.view = view
    local b = win.knoxClipBound
    local x0, y0 = b and math.max(x, b[1]) or x, b and math.max(y, b[2]) or y
    local x1, y1 = b and math.min(x + w, b[1] + b[3]) or x + w, b and math.min(y + h, b[2] + b[4]) or y + h
    view[1], view[2], view[3], view[4] = x0, y0, math.max(0, x1 - x0), math.max(0, y1 - y0)
    return view
end

local function springPreview(t, at, amount, on)
    local elapsed = t - at
    if elapsed < 0 then return 0 end
    if not on then return amount end
    return amount * (1 - math.exp(-elapsed * 6) * math.cos(elapsed * 13))
end

local function showDash(win, st, id, kind, hot, x, y, w, h, z, t, cropX, cropY, cropW, cropH, zoom)
    local guest = guestOf(win, id, KnoxDashboard.makeDemo, kind, hot)
    if not guest then return end
    local body = guest.body
    if guest.previewAt ~= st.at then
        guest.previewAt, guest.sparkAt = st.at, nil
        guest:reset()
    end
    guest.previewScale = math.min(z * zoom, (w - 10 * z) / cropW, (h - 10 * z) / cropH)
    if guest.previewScale <= 0 then guest:setVisible(false) return end
    guest.previewScene, guest.previewTime, guest.previewAnimated = id, t, st.on
    local dw, dh = guest:demoSize(math.ceil(body.W * guest.previewScale))
    local pw, ph = math.floor(cropW * dw / body.W + 0.5), math.floor(cropH * dh / body.H + 0.5)
    local left, top = x + math.floor((w - pw) / 2), y + math.floor((h - ph) / 2)
    local px, py = math.floor(cropX * dw / body.W), math.floor(cropY * dh / body.H)
    local view = guestView(st, win, left, top, pw, ph)
    guest:hostAt(win, left - px, top - py, view)
    if id == "anim.needles" then
        local r = guest.previewOutline or {}
        guest.previewOutline = r
        r[1], r[2], r[3], r[4] = px, py, pw, ph
    end
    if view[3] <= 0 or view[4] <= 0 then guest:setVisible(false) end
    guest.previewFrame = win.frameMs
    return guest
end

ANIM_PICS["anim.needles"] = function(ui, st, x, y, w, h, z, now, key)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxDashboard and KnoxDashboard.makeDemo) then return end
    local t = now - st.at
    local guest = showDash(ui, st, key, "sedan", false, x, y, w, h, z, t, 104, 8, 342, 142, 1.55)
    if not guest then return end
    local u, on = t * (3.2 / 4.8), st.on
    guest.previewTach = clamp01(0.12 + springPreview(u, 0.54, 0.72, on) + springPreview(u, 1.16, -0.63, on)
        + springPreview(u, 1.69, 0.41, on) + springPreview(u, 2.46, -0.5, on))
    guest.previewSpeed = clamp01(springPreview(u, 0.54, 0.91, on) + springPreview(u, 1.16, -0.91, on)
        + springPreview(u, 1.69, 0.53, on) + springPreview(u, 2.46, -0.53, on))
    guest.previewFuel = clamp01(0.43 + springPreview(u, 0.54, 0.52, on) + springPreview(u, 1.16, -0.52, on))
end

do
    -- settings_v2 ignition and warning-lamp scenes, drawn at the preview scale from the game's dashboard textures.
    local DASH_PIC = "media/ui/knoxdash/"
    local PREVIEW_DISC = DASH_PIC .. "disc.png"
    local PREVIEW_SOFT = DASH_PIC .. "soft.png"
    local PREVIEW_FUEL_TICKS = DASH_PIC .. "fuel_ticks.png"
    local PREVIEW_FUEL_RED = DASH_PIC .. "fuel_red.png"
    local PREVIEW_LAMP_FUEL = DASH_PIC .. "lamp_fuel.png"
    local KEY_PARTS = {"key_shadow.png", "key_blade.png", "key_head.png", "key_groove.png", "key_edge.png"}
    for i, path in ipairs(KEY_PARTS) do KEY_PARTS[i] = DASH_PIC .. path end
    local KEY_MARKS = {-35, 35, 68}
    local KEY_METAL = {r = 166/255, g = 152/255, b = 104/255}
    local SPARK_GLOW = {r = 1, g = 196/255, b = 90/255}
    local SPARK_CORE = {r = 1, g = 237/255, b = 187/255}
    local FUEL_LABELS = {"E", "½", "F"}
    local FUEL_INK = {r = 185/255, g = 182/255, b = 168/255}
    local FUEL_NEEDLE = {r = 224/255, g = 174/255, b = 96/255}

    local function dashPart(ui, path, cx, cy, size, tint, alpha)
        local tex = P.tex(path)
        if not tex then return end
        local r = size / 2
        local x, y = K.sx(cx - r), K.sy(cy - r)
        ui:drawTextureScaled(tex, x, y, K.sx(cx + r) - x, K.sy(cy + r) - y, alpha, tint.r, tint.g, tint.b)
    end

    local function dashCircle(ui, x, y, r, color)
        dashPart(ui, PREVIEW_DISC, x, y, 2 * r + 2, T.color.tileEdge, 1)
        dashPart(ui, PREVIEW_DISC, x, y, 2 * r - 2, color, 1)
    end

    local function dashLine(ui, x0, y0, x1, y1, width, tint)
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        if len == 0 then return end
        local _, _, k = K.origin()
        local px, py = -dy * width * k / (2 * len), dx * width * k / (2 * len)
        x0, y0, x1, y1 = K.sx(x0), K.sy(y0), K.sx(x1), K.sy(y1)
        T.quad(ui, white(), x0 + px, y0 + py, x1 + px, y1 + py, x1 - px, y1 - py, x0 - px, y0 - py, tint, 1)
    end

    local function ignition(ui, x, y, angle)
        local c = T.color
        dashCircle(ui, x, y, 33, c.header)
        dashCircle(ui, x, y, 23, c.cell)
        for _, deg in ipairs(KEY_MARKS) do
            local a = math.rad(deg)
            local s, cs = math.sin(a), math.cos(a)
            dashLine(ui, x + 26 * s, y - 26 * cs, x + 30 * s, y - 30 * cs, 2,
                math.abs(deg - angle) < 3 and c.accent or c.tileEdge)
        end
    end

    local function ignitionWire(ui, x, y, dir, joined, tint)
        local dx, ey = dir * (22 - 20.5 * joined), 25 - 7 * joined
        local px, py = x + dir * 2, y + 6
        for i = 1, 8 do
            local u = i / 8
            local v = 1 - u
            local nx = x + v^3 * dir * 2 + 3 * v^2 * u * dir * 6 + 3 * v * u^2 * (dx + dir * 8) + u^3 * dx
            local ny = y + v^3 * 6 + 3 * v^2 * u * 18 + 3 * v * u^2 * (ey - 4) + u^3 * ey
            dashLine(ui, px, py, nx, ny, 2.5, tint)
            px, py = nx, ny
        end
        K.box(x + dx - 1, y + ey - 1, 3, 3, T.color.accent)
    end

    ANIM_PICS["anim.start"] = function(ui, st, x, y, w, h, z, now)
        backdrop(ui, x, y, w, h, z)
        placeAt(ui, x, y, w, h, z, 220, 100, math.min(1, w / (220 * z), h / (100 * z)))
        local c, t = T.color, now - st.at
        local angle = -35 + 103 * step(t, 0.43, 0.12, st.on) - 33 * step(t, 1.09, 0.13, st.on)
            - 70 * step(t, 2.66, 0.13, st.on)
        if st.on and t >= 0.55 and t < 1.09 then angle = angle + math.sin(t * 92) * 1.2 end
        ignition(ui, 46, 42, angle)
        ignition(ui, 174, 42, 0)
        local _, _, k = K.origin()
        local a, cx, cy = math.rad(angle), K.sx(46), K.sy(42)
        local ca, sa = math.cos(a), math.sin(a)
        for i, path in ipairs(KEY_PARTS) do
            local texture = P.tex(path)
            if texture then
                local tint = i == 1 and BLACK or i == 3 and c.accent or i == 5 and c.bright or KEY_METAL
                local alpha = i == 1 and 0.5 or i == 5 and 0.65 or 1
                turnQuad(ui, texture, cx, cy, -44 * k, -44 * k, 88 * k, 88 * k, ca, sa, tint, alpha)
            end
        end
        local joined = step(t, 1.55, 0.18, st.on) * (1 - step(t, 2.66, 0.13, st.on))
        ignitionWire(ui, 174, 42, -1, joined, c.bad)
        ignitionWire(ui, 174, 42, 1, joined, c.warn)
        if st.on and t >= 1.73 and t < 2.38 then
            local seed = math.floor((t - 1.73) * 18) + 1
            for i = 1, 6 do
                seed = (seed * 1664525 + 1013904223) % 4294967296
                local px = 158 + seed / 4294967296 * 32
                seed = (seed * 1664525 + 1013904223) % 4294967296
                local py = 52 + seed / 4294967296 * 29
                seed = (seed * 1664525 + 1013904223) % 4294967296
                local alpha = 0.3 + seed / 4294967296 * 0.6
                dashPart(ui, PREVIEW_SOFT, px, py, 10, SPARK_GLOW, alpha)
                K.box(math.floor(px + 0.5), math.floor(py + 0.5), 2, 2, SPARK_CORE, alpha)
            end
        end
    end

    ANIM_PICS["anim.blink"] = function(ui, st, x, y, w, h, z, now)
        backdrop(ui, x, y, w, h, z)
        placeAt(ui, x, y, w, h, z, 144, 144, math.min(1, w / (144 * z), h / (144 * z)))
        local c, t, cx, cy = T.color, now - st.at, 72, 72
        dashCircle(ui, cx, cy, 64, c.cell)
        dashPart(ui, PREVIEW_FUEL_TICKS, cx, cy, 122, FUEL_INK, 0.6)
        dashPart(ui, PREVIEW_FUEL_RED, cx, cy, 122, c.bad, 0.75)
        for i, label in ipairs(FUEL_LABELS) do
            local a = math.rad(150 - 60 * (i - 1))
            K.txt(label, cx + math.cos(a) * 35.2, cy - math.sin(a) * 35.2, 15, 500, FUEL_INK, "centre")
        end
        local pulse = st.on and 0.55 + 0.45 * (0.5 + 0.5 * math.cos(t * math.pi * 2 * 1.25)) or 1
        dashPart(ui, PREVIEW_SOFT, cx, cy + 27, 64, c.bad, pulse * 0.42)
        dashPart(ui, PREVIEW_LAMP_FUEL, cx, cy + 27, 32, c.bad, 0.5 + 0.5 * pulse)
        local a = math.rad(150 - 120 * 0.03)
        local dx, dy = math.cos(a) * 64, -math.sin(a) * 64
        dashLine(ui, cx - dx * 0.16, cy - dy * 0.16, cx + dx * 0.4, cy + dy * 0.4, 2, FUEL_NEEDLE)
        dashCircle(ui, cx, cy, 64 * 0.14, c.header)
    end
end

local function newCrosshairGuest(win)
    return KnoxCrosshair.newsDemo(win, "settings-vp", "cupboard")
end

local VP_STEPS = {{0.13, "back"}, {1.55, 1}, {2.55, 1}, {5.04, "away"}}
ANIM_PICS["anim.vp"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxCrosshair and KnoxCrosshair.newsDemo) then return end
    local guest = guestOf(ui, "anim.vp", newCrosshairGuest, ui)
    if not guest then return end
    local dw, dh = guest:demoSize(math.max(1, w - 20 * z), math.max(1, h - 12 * z), 1.45)
    local t = now - st.at
    local ms = now * 1000
    if guest.previewAt ~= st.at then
        guest.previewAt, guest.previewStep = st.at, 1
        guest:previewLook(ms, true, true)
    end
    local i = guest.previewStep
    while VP_STEPS[i] and t >= VP_STEPS[i][1] do
        local action = VP_STEPS[i][2]
        if action == "away" or action == "back" then
            guest:previewLook(ms, action == "away")
        else
            guest.wheelN = (guest.wheelN or 0) + action
        end
        i = i + 1
    end
    guest.previewStep = i
    guest:hostAt(ui, x + math.floor((w - dw) / 2), y + math.floor((h - dh) / 2), guestView(st, ui, x, y, w, h))
    guest.previewFrame = ui.frameMs
end

local function previewItem(win, fullType)
    if not instanceItem then return nil end
    win.previewItems = win.previewItems or {}
    local cache = win.previewItems
    if cache[fullType] == nil then
        local ok, item = pcall(instanceItem, fullType)
        cache[fullType] = ok and item or false
    end
    return cache[fullType] or nil
end
D.previewItem = previewItem

local function placeGuest(win, panel, view, x, y)
    if not panel then return false end
    local pw, ph = panel:getWidth(), panel:getHeight()
    if pw + 4 > view[3] or ph + 6 > view[4] then return false end
    panel:setX(math.max(view[1], math.min(x, view[1] + view[3] - pw - 4)))
    panel:setY(math.max(view[2], math.min(y, view[2] + view[4] - ph - 6)))
    panel.previewFrame = win.frameMs
    panel:setVisible(true)
    return true
end

local function inspectGuest(win, maxH)
    if not KnoxInspectWindow or not KnoxInspectWindow.newPreview then return end
    local panel = win.previewGuests and win.previewGuests.inspect
    if panel and (panel.previewH ~= maxH or panel.previewCell ~= T.cell) then
        win:removeChild(panel)
        win.previewGuests.inspect = nil
    end
    panel = guestOf(win, "inspect", KnoxInspectWindow.newPreview, win, previewItem(win, "Base.Pistol"), maxH)
    if panel then panel.previewCell = T.cell end
    return panel
end

local function reloadFixture(win, magazinesOnly)
    local key = magazinesOnly and "previewMagazines" or "previewReload"
    if win[key] then return win[key] end
    if not (instanceItem and ItemContainer) then return end
    local gun = instanceItem("Base.Pistol")
    if not gun then return end
    gun:setContainsClip(true)
    gun:setCurrentAmmoCount(9)
    gun:setRoundChambered(true)
    local inventory = ItemContainer.new()
    local magType = gun:getMagazineType()
    for _, rounds in ipairs(magazinesOnly and {15, 9, 3} or {15, 4, 0}) do
        local mag = instanceItem(magType)
        if mag then
            mag:setCurrentAmmoCount(rounds)
            mag:getModData().knoxMag = true
            inventory:AddItem(mag)
        end
    end
    if not magazinesOnly then
        for _ = 1, 12 do inventory:AddItem("Base.Bullets9mm") end
        inventory:AddItem("Base.Bullets9mmBox")
    end
    local player = {getInventory = function() return inventory end, getPrimaryHandItem = function() return gun end}
    win[key] = player
    return player
end
D.reloadFixture = reloadFixture

ANIM_PICS["anim.rmenu"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    local t = now - st.at
    local openAt, closeAt = 0.32, 4.65
    if t < openAt or t >= closeAt + 0.13 or not (KnoxRMenu and KnoxRMenu.preview) then return end
    local player = reloadFixture(ui, true)
    if not player then return end
    if st.reloadCycle ~= st.at then
        st.reloadCycle, st.rmenu = st.at, nil
    end
    st.previewOpen, st.previewClose, st.previewMagazines = openAt, closeAt, true
    st.moduleSelection = t >= 3.72 and 2 or t >= 2.71 and 3 or t >= 1.62 and 2 or 1
    KnoxRMenu.preview(ui, st, player, x, y, w, h, now * 1000, t)
end

local function newPicker(win, item)
    return KnoxSlotPicker.newLoadPreview(win, item, previewItem(win, "Base.Bullets9mm"))
end

local function newQuickTip(win, item)
    return KnoxTooltip.newPreview(win, item, true)
end

local function pointTip(win, tip, view, x, y, now, scene)
    if not tip then return end
    local b = tip.knoxPreview
    b[1], b[2], b[3], b[4], b[5], b[6] = view[1], view[2], view[3], view[4], x, y
    if tip.previewSceneAt ~= scene or tip.previewFrame ~= win.frameMs and not tip:getIsVisible() then
        tip.previewSceneAt, tip.knoxShowMs = scene, now * 1000
    end
    tip.previewFrame = win.frameMs
    tip:setVisible(view[3] > 0 and view[4] > 0)
end

function D.moduleTip(win, state, sample, view, x, y, now)
    if not (KnoxTooltip and KnoxTooltip.newPreview) then return end
    local id = sample[1]
    local tip = win.previewGuests and win.previewGuests[id]
    if not tip or tip.knoxModuleSample ~= sample then
        if not instanceItem then return end
        local item = instanceItem(sample[2])
        if not item then return end
        if sample.condition then item:setCondition(math.min(sample.condition, item:getConditionMax())) end
        if tip then
            tip:setItem(item)
            tip.knoxQuickFor, tip.knoxQuick = item, false
        else
            tip = guestOf(win, id, KnoxTooltip.newPreview, win, item, false)
        end
        if tip then tip.knoxModuleSample = sample end
    end
    pointTip(win, tip, view, x, y, now, state.tipAt)
end

function D.moduleContext(win, id, fullType, profile, view, x, y, mx, my, opacity)
    if not (KnoxContextMenu and KnoxContextMenu.newPreview) then return end
    local panel = win.previewGuests and win.previewGuests[id]
    if panel and not panel.knoxModuleOptions then
        win:removeChild(panel)
        win.previewGuests[id], panel = nil, nil
    end
    if not panel and instanceItem then
        local item = instanceItem(fullType)
        if not item then return end
        if profile == "weapon" then
            item:setContainsClip(true)
            item:setCurrentAmmoCount(9)
        end
        panel = KnoxContextMenu.newPreview(win, item, profile == "jacket", profile)
        guestOf(win, id, function() return panel end)
    end
    if not panel or not KnoxContextMenu.fitPreview(panel, view[4]) then return end
    if not placeGuest(win, panel, view, x, y) then return end
    panel.previewAlpha = opacity
    panel.mouseOver = panel:getIndexAt(mx - panel:getX(), my - panel:getY())
    return panel
end

local function menuGuest(win)
    if not (KnoxContextMenu and KnoxContextMenu.newPreview) then return end
    return guestOf(win, "kitMenu", KnoxContextMenu.newPreview, win, previewItem(win, "Base.FirstAidKit"), false)
end

local TIP_WAY = {{0, 144, 138}, {0.48, 96, 48}, {1.86, 96, 48}, {2.3, 144, 138}, {3.2, 144, 138}}
local CONTEXT_WAY = {{0, 142, 142}, {0.55, 96, 48}, {0.74, 96, 48}, {1.1, 187, 21},
    {1.37, 187, 21}, {1.65, 187, 53}, {2.15, 187, 53}, {2.48, 142, 142}, {3.2, 142, 142}}

local function overlayCursor(ui, mx, my)
    K.at(ui, 0, 0, 1)
    controlCursor(ui, mx, my)
end

local function newHoverTip(win, item)
    return KnoxTooltip.newPreview(win, item, false)
end

local function itemScene(ui, st, x, y, w, h, z, now, key)
    backdrop(ui, x, y, w, h, z)
    local isTip = key == "anim.tips"
    local t = now - st.at
    placeAt(ui, x, y, w, h, z, 500, 198, math.min(1, w / (516 * z)))
    local ty = 27
    K.cells(0, ty, 3, 2 * CS, true, 3)
    if isTip then K.tile(0, ty, A_BEANS) end
    local item = previewItem(ui, "Base.Jacket_Padded")
    if item then
        local left, top = K.sx(CS + 1), K.sy(ty + 1)
        local pw, ph = K.sx(3 * CS) - left, K.sy(ty + 2 * CS) - top
        local side = math.floor(math.min(pw, ph) * 0.85)
        T.tileFill(ui, left, top, pw, ph, nil, T.category.clo, 1)
        T.itemIcon(ui, item, left + math.floor((pw - side) / 2), top + math.floor((ph - side) / 2), side, 1)
        T.tileFrame(ui, left, top, pw, ph, T.color.tileFrame, 1)
    end
    local mx, my = wayAt(t, isTip and TIP_WAY or CONTEXT_WAY)
    local px, py = K.sx(mx), K.sy(my + ty)
    local view = guestView(st, ui, x, y, w, h)
    local anchorX, anchorY = K.sx(160), K.sy(isTip and -22 or -41)
    if isTip then
        local k = step(t, 0.55, 0.15, st.on) * (1 - step(t, 1.96, 0.15, st.on))
        if k > 0 and item and KnoxTooltip and KnoxTooltip.newPreview then
            local tip = guestOf(ui, "animPaddedTip", newHoverTip, ui, item)
            if tip then tip.knoxPreviewAlpha = k end
            pointTip(ui, tip, view, anchorX, anchorY, now, st.at)
        end
    else
        local k = step(t, 0.64, 0.16, st.on) * (1 - step(t, 2.43, 0.13, st.on))
        if k > 0 then
            D.moduleContext(ui, "animPaddedMenu", "Base.Jacket_Padded", "jacket", view, anchorX, anchorY, px, py, k)
        end
    end
    overlayCursor(ui, px, py)
end

ANIM_PICS["anim.tips"], ANIM_PICS["anim.rmb"] = itemScene, itemScene

local function newFoundGuest(ui)
    if not (ItemContainer and instanceItem) then return end
    local a, b = ItemContainer.new(), ItemContainer.new()
    local bandage = instanceItem("Base.Bandage")
    if not bandage then return end
    local term = T.lower(bandage:getDisplayName())
    a:AddItem(bandage)
    b:AddItem("Base.Bandage")
    return KnoxFoundWindow.newPreview(ui, {
        {container = a, name = W.pockets, mine = true}, {container = b, name = W.slot.rig, mine = true},
    }, term)
end

-- Type a bandage query and open its results using the real search panel and isolated containers.
ANIM_PICS["anim.found"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxFoundWindow and KnoxFoundWindow.newPreview and KnoxScreen and KnoxScreen.drawSearchPreview) then return end
    local panel = guestOf(ui, "found", newFoundGuest, ui)
    if not panel then return end
    local t = now - st.at
    local term = panel.previewQuery
    if not st.querySteps then
        st.querySteps = {""}
        for i = 1, #term do
            local byte = string.byte(term, i + 1)
            if not byte or byte < 128 or byte >= 192 then
                st.querySteps[#st.querySteps + 1] = string.sub(term, 1, i)
            end
        end
    end
    local s = ""
    if t >= 0.28 and t < 2.59 then
        local n = math.min(#st.querySteps, 2 + math.floor((t - 0.28) / 0.1))
        s = st.querySteps[n]
    end
    local margin = math.floor(8 * z)
    local searchW = T.cell * 5
    local sideBySide = searchW + T.pad + panel:getWidth() <= w - 2 * margin
    local sceneW = sideBySide and searchW + T.pad + panel:getWidth() or panel:getWidth()
    local startX = x + math.max(margin, math.floor((w - sceneW) / 2))
    local py = y + math.floor(8 * z)
    local r = KnoxScreen.drawSearchPreview(ui, st, startX, py, s, K.num(panel.total), t >= 0.94 and t < 2.59)
    if r then
        st.anchor = st.anchor or {}
        for i = 1, 4 do st.anchor[i] = r[i] end
    end
    local buttonX = st.anchor and st.anchor[1] or startX + searchW + T.pad
    local hand = step(t, 0.68, 0.26, true) - step(t, 2.1, 0.37, true)
    local mx = lerp(startX + 34 * z, buttonX + 73 * z, hand)
    if t >= 2.1 then mx = lerp(buttonX + 73 * z, startX + searchW - 15 * z, step(t, 2.1, 0.37, true)) end
    if t >= 2.59 then mx = lerp(mx, startX + 34 * z, step(t, 2.59, 0.61, true)) end
    local my = py + (44 - 28 * (step(t, 0, 0.24, true) - step(t, 2.59, 0.61, true))) * z
    overlayCursor(ui, math.floor(mx + 0.5), math.floor(my + 0.5))
    if t < 0.94 or t >= 2.72 then return end
    local top = py + math.ceil(T.cell * 0.62) + math.floor(8 * z)
    panel.previewAnchor = t < 2.59 and st.anchor or nil
    panel.previewMaxH = math.max(1, y + h - top - math.floor(8 * z))
    if panel.previewAt ~= st.at then
        panel.previewAt = st.at
        panel.groups, panel.scroll, panel.animMs = {}, 0, nil
        panel:rebuild()
    end
    panel.openedMs = (st.at + 0.94) * 1000
    panel.foldMs = t >= 2.59 and (st.at + 2.59) * 1000 or nil
    panel:animate()
    placeGuest(ui, panel, guestView(st, ui, x, py, w, y + h - py), sideBySide and buttonX or startX, top)
end

ANIM_PICS["anim.settings"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxSettings and KnoxSettings.newPreview) then return end
    local frame = KnoxSettings.FRAME
    local scale = math.min((w - 24 * z) / frame.w, (h - 24 * z) / frame.h)
    if scale <= 0 then return end
    local panel = ui.previewGuests and ui.previewGuests.settings
    if panel and panel.previewScale ~= scale then
        ui:removeChild(panel)
        ui.previewGuests.settings = nil
    end
    panel = guestOf(ui, "settings", KnoxSettings.newPreview, ui, scale)
    if not panel then return end
    if panel.previewAt ~= st.at then
        panel.previewAt = st.at
        panel.target, panel.scroll, panel.fadeTop, panel.fadeBottom = 0, 0, 0, 0
    end
    local t = now - st.at
    panel.target = (148 * (step(t, 0.63, 0.16, st.on) - step(t, 2.29, 0.2, st.on))
        + 112 * (step(t, 0.94, 0.16, st.on) - step(t, 2.08, 0.16, st.on))) * scale
    local left, top = x + math.floor((w - panel:getWidth()) / 2), y + math.floor((h - panel:getHeight()) / 2)
    placeGuest(ui, panel, guestView(st, ui, x, y, w, h), left, top)
    overlayCursor(ui, left + panel:getWidth() - math.floor(31 * z), y + math.floor(h / 2 + 5 * z))
end

ANIM_PICS["anim.health"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (KnoxHealthPanel and KnoxHealthPanel.newStatePreview) then return end
    local panel = ui.previewGuests and ui.previewGuests.health
    if panel and panel.previewCell ~= T.cell then
        ui:removeChild(panel)
        ui.previewGuests.health = nil
    end
    panel = guestOf(ui, "health", KnoxHealthPanel.newStatePreview, ui)
    if not panel then return end
    panel.previewCell = T.cell
    if panel.previewAt ~= st.at then panel.previewAt, panel.anim = st.at, {} end
    panel.previewTime, panel.previewAnimated = now - st.at, st.on
    placeGuest(ui, panel, guestView(st, ui, x, y, w, h), x + math.floor((w - panel:getWidth()) / 2),
        y + math.floor((h - panel:getHeight()) / 2))
end

ANIM_PICS["anim.newgame"] = function(ui, st, x, y, w, h, z, now)
    backdrop(ui, x, y, w, h, z)
    if not (NewGameScreen and NewGameScreen.newKnoxPreview) then return end
    local scale = math.min(z, (w - 12 * z) / 406, (h - 12 * z) / 252)
    local pw, ph = math.floor(406 * scale + 0.5), math.floor(252 * scale + 0.5)
    if pw <= 0 or ph <= 0 then return end
    local panel = ui.previewGuests and ui.previewGuests.newgame
    if panel and (panel:getWidth() ~= pw or panel:getHeight() ~= ph) then
        ui:removeChild(panel)
        ui.previewGuests.newgame = nil
    end
    panel = guestOf(ui, "newgame", NewGameScreen.newKnoxPreview, ui, pw, ph)
    if not panel then return end
    local t = now - st.at
    local index, at = 1, 0
    if t >= 2.66 then index, at = 1, 2.66
    elseif t >= 1.63 then index, at = 3, 1.63
    elseif t >= 0.63 then index, at = 2, 0.63 end
    NewGameScreen.knoxPreviewChoose(panel, index, (st.at + at) * 1000)
    local left, top = x + math.floor((w - pw) / 2), y + math.floor((h - ph) / 2)
    placeGuest(ui, panel, guestView(st, ui, x, y, w, h), left, top)
    local row, first = panel.panels[index], panel.panels[1]
    if row and first then
        local slide = step(t, 0.38, 0.25, true) + step(t, 1.38, 0.25, true) - 2 * step(t, 2.31, 0.35, true)
        local gap = panel.panels[2] and panel.panels[2].y or row.height
        overlayCursor(ui, left + pw - math.floor(32 * scale), top + math.floor(first.height / 2 + slide * gap + 0.5))
    end
end

controlsOverlay = function(ui, st, id, t, now, x, y, w, h, z)
    if id == "menu" and t >= 1.05 then
        local panel = menuGuest(ui)
        local view = guestView(st, ui, x, y, w, h)
        if not panel or not KnoxContextMenu.fitPreview(panel, view[4] - 6) then return end
        panel.previewAlpha = T.animOn() and clamp01((t - 1.05) / 0.11) or 1
        if not placeGuest(ui, panel, view, K.sx(96), K.sy(0)) then return end
        local cursor = ui.previewCursor
        if cursor then
            -- Use the same hotspot as drawPreviewCursor after the menu has been placed.
            local mx = math.floor(cursor.ox + cursor.x * cursor.z + 0.5)
            local my = math.floor(cursor.oy + cursor.y * cursor.z + 0.5)
            panel.mouseOver = panel:getIndexAt(mx - panel:getX(), my - panel:getY())
        else
            panel.mouseOver = -1
        end
    elseif id == "inspect" and t >= 1 then
        local panel = inspectGuest(ui, math.floor(h - 12 * z))
        if not panel then return end
        panel.previewAlpha = T.animOn() and clamp01((t - 1) / 0.14) or 1
        if panel.previewAlpha <= 0 then return end
        local view = guestView(st, ui, x, y, w, h)
        placeGuest(ui, panel, view, x + math.floor((w - panel:getWidth()) / 2), y + h - math.floor(6 * z) - panel:getHeight())
    elseif id == "quickItems" and t >= 0.8 then
        local mag = previewItem(ui, "Base.9mmClip")
        if not mag then return end
        local cx, cy = K.sx(CT_LX + 72), K.sy(100)
        local view = guestView(st, ui, x, y, w, h)
        if t >= 1.5 and t < 3.4 then
            if not (KnoxSlotPicker and KnoxSlotPicker.newLoadPreview) then return end
            local panel = guestOf(ui, "quickPicker", newPicker, ui, mag)
            if panel and placeGuest(ui, panel, view, cx + math.floor(30 * z), cy + math.floor(24 * z)) then
                panel.openMs, panel.closeMs = (now - t + 1.5) * 1000, nil
            end
        elseif KnoxTooltip and KnoxTooltip.newPreview then
            local tip = guestOf(ui, "quickTooltip", newQuickTip, ui, mag)
            pointTip(ui, tip, view, cx + math.floor(24 * z), cy + math.floor(24 * z), now, st.at)
        end
    end
end
end
installScenes()
D.ready = true

-- (DEV reloader: the words are this file's own table, made anew empty when it runs again - read them anew while the
-- settings are open, or the pictures index nothing; the author's game 2026-11-17)
function D.knoxHotReload()
    local win = KnoxSettings and KnoxSettings.instance
    if not win then return end
    D.words()
    local guests = win.previewGuests
    if not guests then return end
    for _, key in ipairs({"animBag", "jacketMenu", "animJacketTip", "animJacketMenu", "animPaddedTip", "animPaddedMenu",
        "anim.needles", "anim.start", "anim.start.wires", "anim.blink", "anim.vp", "found", "settings", "health", "newgame"}) do
        if guests[key] then
            win:removeChild(guests[key])
            guests[key] = nil
        end
    end
    if win.knoxVpDemos then win.knoxVpDemos["settings-vp"] = nil end
end
