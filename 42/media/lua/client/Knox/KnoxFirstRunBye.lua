-- The first run's end (the author 2026-11-17: "крутая анимация логотипа", the mockup's byeDraw,
-- .claude/mockups/first_run): Knox's logo put together over the menu - K, N, O slam down one after another with a
-- jolt, the X is painted in two strokes of a brush (knoxBrushPass, the Java part), INVENTORY rises letter by letter
-- from the middle out, a glint runs across it all, then it fades, 7.2 s. The X and INVENTORY in the main colour of the
-- skin chosen; the winter logo's big letters in the bar. The menu's items come back as it fades.
-- The full-screen layer takes mouse input until the logo is gone (the author, 2026-12-11).
-- The logo's parts: media/ui/firstrun/logo_* (tools/make_first_run_art.py), in the logo picture's own pixels (2240 x
-- 760).

require "ISUI/ISUIElement"
require "Knox/KnoxTheme"
require "Knox/KnoxFirstRunPics"

KnoxFirstRunBye = KnoxFirstRunBye or {}
local B = KnoxFirstRunBye
local T = KnoxTheme
local P = KnoxFirstRunPics

KnoxFirstRunByeUI = ISUIElement:derive("KnoxFirstRunByeUI")
local U = KnoxFirstRunByeUI

local END = 7.2
-- the logo picture's parts: the big letters, the X (its texture with room round it for the brush), INVENTORY's letters
local K, N, O = {574, 817}, {833, 1053}, {1087, 1340}
local TOP = {112, 512}
local XPAD = {1260, 60, 550, 550}
local LOW = {530, 625}
local INV0 = 560
local INV = {{574, 591}, {681, 732}, {817, 872}, {956, 997}, {1085, 1136}, {1220, 1271}, {1349, 1408}, {1496, 1549}, {1624, 1680}}
local SIL = {560, 100, 1170, 530}
-- Author, 2026-12-30. Keep the two sets of names and landing times
-- with the letters, rather than assembling them on every logo frame.
local BIG = {
    {K, "media/ui/firstrun/logo_k.png", "media/ui/firstrun/logo_k_w.png", 0.8},
    {N, "media/ui/firstrun/logo_n.png", "media/ui/firstrun/logo_n_w.png", 1.08},
    {O, "media/ui/firstrun/logo_o.png", "media/ui/firstrun/logo_o_w.png", 1.36},
}

local WHITE = {r = 1, g = 1, b = 1}
local function easeOut(k) return 1 - (1 - k) ^ 3 end
local function easeBack(k) local c = 1.9 return 1 + (c + 1) * (k - 1) ^ 3 + c * (k - 1) ^ 2 end
local function clamp01(v) return math.max(0, math.min(1, v)) end

function U:new()
    local core = getCore()
    return ISUIElement.new(self, 0, 0, core:getScreenWidth(), core:getScreenHeight())
end

function U:onMouseDown() return true end
function U:onMouseUp() return true end
function U:onMouseMove() return true end
function U:onMouseWheel() return true end
function U:onRightMouseDown() return true end
function U:onRightMouseUp() return true end

--- A part of the logo: the texture `tex` showing the logo's x0..x1, y0..y1 (its sub-rectangle sx0, sy0 of its own
--- pixels), its middle moved by dx, dy (screen) and scaled by sc, tinted c at alpha a.
function U:part(tex, sx0, sy0, x0, x1, y0, y1, dx, dy, sc, c, a)
    if not tex or a <= 0.003 then return end
    local S, w, h = self.S, x1 - x0, y1 - y0
    local cx, cy = self.ox + (x0 + w / 2) * S + dx, self.oy + (y0 + h / 2) * S + dy
    local dw, dh = w * S * sc, h * S * sc
    self.javaObject:DrawSubTextureRGBA(tex, sx0, sy0, w, h, cx - dw / 2, cy - dh / 2, dw, dh, c.r, c.g, c.b, a)
end

function U:render()
    local t = getTimestampMs() / 1000 - self.t0
    if t >= END then
        B.stop()
        if KnoxSettingsTab and KnoxSettingsTab.showReturnHint then KnoxSettingsTab.showReturnHint() end
        return
    end
    -- the menu's items back as the logo fades
    if t >= END - 1 and not self.back then
        self.back = true
        if KnoxMenuScene then KnoxMenuScene.uiHidden = false end
    end
    if knoxMenuUiSkip then knoxMenuUiSkip(true) end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if self.width ~= sw then self:setWidth(sw) end
    if self.height ~= sh then self:setHeight(sh) end
    local s = math.min(sw / 1920, sh / 1080)
    local out = t > END - 1 and (1 - (t - (END - 1))) or 1
    local acc = T.color.accent
    -- a dark veil under the logo, so it stands out from the menu
    local veil = P.tex("media/ui/firstrun/veil.png")
    if veil then
        local R = 820 * s
        local cx, cy = sw / 2, sh / 2 - 20 * s
        self:drawTextureScaled(veil, cx - R, cy - R, R * 2, R * 2, out * math.min(1, t / 0.4) * 0.55, 0, 0, 0)
    end
    -- the jolt of a letter landed
    local shake = 0
    for i = 1, #BIG do
        local d = t - BIG[i][4]
        if d > 0 and d < 0.22 then shake = math.max(shake, (1 - d / 0.22) * 7) end
    end
    local S = 0.92 * s
    self.S = S
    self.ox = sw / 2 - (574 + 1712) / 2 * S + (shake > 0 and (ZombRandFloat(0, 1) - 0.5) * shake * s or 0)
    self.oy = sh / 2 - 370 * S + (shake > 0 and (ZombRandFloat(0, 1) - 0.5) * shake * s or 0)
    -- K, N, O: from above, big, landing with a little overshoot
    for i, b in ipairs(BIG) do
        local k0 = clamp01((t - 0.4 - (i - 1) * 0.28) / 0.4)
        if k0 > 0 then
            local tex = P.tex(b[self.variant])
            self:part(tex, 0, 0, b[1][1], b[1][2], TOP[1], TOP[2], 0, -90 * s * (1 - easeOut(k0)), 1 + 0.35 * (1 - easeBack(k0)),
                WHITE, math.min(1, k0 * 2) * out)
        end
    end
    -- the X: two strokes of the brush, down-right then down-left, the paint's front ragged (knoxBrushPass)
    local xt = P.tex("media/ui/firstrun/logo_x.png")
    if xt and knoxBrushPass then
        local ax, ay = self:getAbsoluteX() + self.ox, self:getAbsoluteY() + self.oy
        for n = 1, 2 do
            local k = (t - (n == 1 and 1.7 or 2.4)) / 0.55
            if k > 0 then
                k = math.min(1, k)
                local kk = k < 0.5 and 2 * k * k or 1 - 2 * (1 - k) * (1 - k)
                local x1, y1, x2, y2 = 1372, 132, 1700, 495
                if n == 2 then x1, y1, x2, y2 = 1700, 135, 1372, 495 end
                local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
                local head = (len + 30) * kk
                if k < 1 then
                    knoxBrushPass(xt, ax, ay, S, x1, y1, x2, y2, head, 0, 46, n, t, XPAD[1], XPAD[2], XPAD[3], XPAD[4],
                        acc.r, acc.g, acc.b, 0.35 * out)
                end
                knoxBrushPass(xt, ax, ay, S, x1, y1, x2, y2, head, -8, 16, n, t, XPAD[1], XPAD[2], XPAD[3], XPAD[4],
                    acc.r, acc.g, acc.b, out)
            end
        end
    end
    -- (the whole X over the strokes once both are down: its splashes past the brush's band)
    if t > 3.0 and xt then
        self:part(xt, 0, 0, XPAD[1], XPAD[1] + XPAD[3], XPAD[2], XPAD[2] + XPAD[4], 0, 0, 1, acc, math.min(1, (t - 3.0) / 0.35) * out)
    end
    -- INVENTORY: letter by letter from the middle out, rising
    local inv = P.tex("media/ui/firstrun/logo_inv.png")
    if inv then
        for i, l in ipairs(INV) do
            local k0 = clamp01((t - 3.3 - math.abs(i - 5) * 0.09) / 0.45)
            if k0 > 0 then
                local e = easeOut(k0)
                self:part(inv, l[1] - 2 - INV0, 0, l[1] - 2, l[2] + 2, LOW[1], LOW[2], 0, 18 * s * (1 - e), 1, acc, e * out)
            end
        end
    end
    -- a glint across the logo: the light only where the logo is (its silhouette, in thin slices brighter to the
    -- glint's middle)
    local gk = (t - 4.4) / 1.0
    local sil = P.tex("media/ui/firstrun/logo_sil.png")
    if gk > 0 and gk < 1 and sil then
        local gx = self.ox + (450 + gk * 1450) * S
        local half = 120 * s
        local ga = 0.45 * out * math.sin(gk * math.pi)
        local step = math.max(2, math.floor(4 * s + 0.5))
        local x = math.floor(gx - half)
        while x < gx + half do
            local lx0 = (x - self.ox) / S
            local lx1 = (x + step - self.ox) / S
            if lx1 > SIL[1] and lx0 < SIL[1] + SIL[3] then
                lx0, lx1 = math.max(SIL[1], lx0), math.min(SIL[1] + SIL[3], lx1)
                local wgt = 1 - math.abs((x + step / 2) - gx) / half
                if wgt > 0 then
                    self.javaObject:DrawSubTextureRGBA(sil, lx0 - SIL[1], 0, lx1 - lx0, SIL[4], self.ox + lx0 * S, self.oy + SIL[2] * S,
                        (lx1 - lx0) * S, SIL[4] * S, 1, 1, 1, ga * wgt)
                end
            end
            x = x + step
        end
    end
    if knoxMenuUiSkip then knoxMenuUiSkip(false) end
end

--- The logo over the menu, now; `place` the menu's ("bar": the winter logo).
function B.start(place)
    B.stop()
    local o = U:new()
    o:initialise()
    o:instantiate()
    o:setWantMouseEvents(true)
    o.t0 = getTimestampMs() / 1000
    o.variant = place == "bar" and 3 or 2
    o:addToUIManager()
    o:setAlwaysOnTop(true)
    B.instance = o
end

function B.stop()
    local o = B.instance
    B.instance = nil
    if o then
        o:removeFromUIManager()
        P.releaseWindow(o)
        if not o.back and KnoxMenuScene then KnoxMenuScene.uiHidden = false end
    end
end

-- (the pictures read before they are wanted: drawn unread they would show the game's error picture)
Events.OnGameBoot.Add(function()
    for i = 2, 3 do
        for j = 1, #BIG do T.readyTex(BIG[j][i]) end
    end
    for _, n in ipairs({"x", "inv", "sil"}) do T.readyTex("media/ui/firstrun/logo_" .. n .. ".png") end
    for _, n in ipairs({"glow", "veil", "vignette", "shadow", "flake", "streak", "hgrad", "vgrad", "menu_camp", "menu_bar"}) do
        T.readyTex("media/ui/firstrun/" .. n .. ".png")
    end
end)
Events.OnGameStart.Add(B.stop)
