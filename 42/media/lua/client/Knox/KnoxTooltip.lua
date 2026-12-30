-- One item tooltip for the whole screen. Elements ask for it while they draw
-- (KnoxTooltip.want); the drag layer, drawn last, shows or hides it once a frame.

require "ISUI/ISToolTipInv"
require "Knox/KnoxTheme"

KnoxTooltip = KnoxTooltip or {}
local K = KnoxTooltip
if K.reset then K.reset() end    -- drop the old UI element on a DEV reload

K.wanted = nil
K.tip = nil
K.playerNum = 0
local measurer
local headers, headersFor, headersSample, headersMs, headerFont, headerSub

local function releaseHeaders()
    headers, headersFor, headersSample = nil, nil, nil
end

--- `quiet`: the item is under the mouse (the slots show where it would go), but
--- its tooltip is not shown - it has a panel of its own beside it (a magazine,
--- a gun, a flashlight: the tooltip lay over the panel's cells, 2026-10-30).
function K.want(item, playerNum, quiet, stack)
    K.wanted = item
    K.quiet = quiet == true
    K.stack = stack == true   -- a stack of unlike things: the key's hint says it opens the stack's list
    K.playerNum = playerNum or 0
    if KnoxSlotPicker and KnoxSlotPicker.wake then KnoxSlotPicker.wake() end
end

--- Out of the way: no size, at the mouse. A tooltip shown again kept its old
--- place and size for its first frame, and that stale plate was "under the
--- mouse" - over the next tile, which then let the tooltip go: it never came
--- back there (the hammer after the bat), or blinked on and off.
local function shrink(tip)
    tip:setWidth(0)
    tip:setHeight(0)
    tip:setX(getMouseX() + 24)
    tip:setY(getMouseY() + 24)
end

function K.hide()
    local tip = K.tip
    if tip and tip.knoxShown then
        tip.knoxShown = false
        tip:setVisible(false)
        tip:removeFromUIManager()
        shrink(tip)
        if headersFor == tip.item then releaseHeaders() end
        tip.item, tip.knoxQuickFor, tip.knoxStatsItem, tip.knoxStatsRows = nil, nil, nil, nil
        tip.knoxStack, tip.knoxHeadH, tip.knoxDesc, tip.knoxCuRow = nil, nil, nil, nil
        tip:setCharacter(nil)
    end
end

-- The tooltip turning into the item's menu (the author's wish, 2026-10-18): the
-- menu opens as wide as the tooltip, its header right over the tooltip's; in
-- one smooth motion the plate takes the menu's height, the menu's plate comes
-- up over the tooltip's lines and its options after it (KnoxContextMenu).
-- (The first try folded the tooltip up to its header, then unfolded the menu:
-- a back-and-forth of a few frames each, ragged - the author.)
K.MORPH_MS = 180

--- 0..1 eased (fast at first, slowing down to rest).
function K.ease(t)
    t = math.max(0, math.min(1, t))
    return 1 - (1 - t) * (1 - t) * (1 - t)
end

--- Start turning the shown tooltip of `item` into a menu; its place, or nil when
--- it isn't showing that item.
function K.startFold(item)
    local tip = K.tip
    if not (tip and tip.knoxShown and tip.item == item and tip.knoxHeadH) then return nil end
    if KnoxTheme.animOn and not KnoxTheme.animOn() then return nil end
    K.fold ={ms = getTimestampMs(), x = tip:getX(), y = tip:getY(), w = tip:getWidth(), h = tip:getHeight(),
              headH = tip.knoxHeadH, item = item}
    return K.fold
end

--- The fold going on, or nil.
local function folding()
    local f = K.fold
    if f and getTimestampMs() - f.ms < K.MORPH_MS then return f end
    K.fold = nil
    return nil
end

--- Called once a frame by the drag layer.
function K.apply()
    local item = K.wanted
    K.wanted = nil
    K.lastHover = item   -- read next frame by the equipment slots (where it would be worn)
    if K.quiet then item = nil end
    K.quiet = false
    if folding() then return end   -- (it stays up while it folds, under the menu)
    local menu = getPlayerContextMenu(K.playerNum)
    if KnoxDrag and KnoxDrag.isActive() then item = nil end
    if KnoxSplitDialog and KnoxSplitDialog.instance then item = nil end
    if menu and menu:isAnyVisible() then item = nil end
    if not item then
        K.hide()
        return
    end
    local tip = K.tip
    if not tip then
        tip = ISToolTipInv:new(item)
        tip:initialise()
        K.tip = tip
    end
    local player = getSpecificPlayer(K.playerNum)
    if tip.tooltip:getCharacter() ~= player then tip:setCharacter(player) end
    tip.knoxStack = K.stack
    -- (a new element counts as visible before it is on screen: whether it was
    -- put there is kept here - the first item hovered after opening the
    -- screen showed no tooltip)
    if tip.item ~= item or not tip.knoxShown then
        tip:setItem(item)
        if not tip.knoxShown then
            shrink(tip)
            tip:addToUIManager()
        end
        -- it fades in (renderTip): coming up, and on to the next thing too - in
        -- the grids the mouse goes from tile to tile with no gap, it only faded
        -- in on the hotbar (the author, 2026-10-30)
        tip.knoxShowMs = getTimestampMs()
        tip:setVisible(true)
        tip.knoxShown = true
    end
    tip.followMouse = true
    tip:bringToTop()
end

function K.reset()
    K.hide()
    K.tip = nil
    K.wanted = nil
    K.lastHover, K.fold = nil, nil
    K.quiet, K.stack, K.playerNum = false, false, 0
    measurer = nil
    releaseHeaders()
end

-- Look of every item tooltip ---------------------------------------------------
-- The game builds the contents in Java (item:DoTooltip); with Knox Inventory:
-- Java its text, colors and bars switch to Knox's while knoxTooltipBegin is on
-- (see KnoxTooltipStyle.java). Knox adds its own parts around it:
--   header: the item's icon, its name, "category · size · weight", in a frame
--           of the item's category color (tiles show no names, this does);
--   body:   the game's lines (its own name line left out);
--   footer: key hints.

local T = KnoxTheme
local EDGE = {r = 0x4a / 255, g = 0x4f / 255, b = 0x4f / 255}
local FRAME = 3

local function fontSize()
    T.ensure()
    local opt = getCore():getOptionTooltipFont()
    local s = (opt == "Large" and 1.15) or (opt == "Medium" and 1.05) or 1
    return T.cell * 0.31 * s
end

local function itemName(tip)
    -- the game titles the tooltip with the name as this player knows it
    local chr = tip.tooltip:getCharacter()
    if chr and instanceof(chr, "IsoPlayer") then return tip.item:getName(chr) end
    return tip.item:getName()
end

local function lighten(c, k)
    return {r = c.r + (1 - c.r) * k, g = c.g + (1 - c.g) * k, b = c.b + (1 - c.b) * k}
end

--- The game also shows tooltips of things that are no items with this class
--- (a fluid container's bar, an energy bar): those keep the game's contents.
local function isItem(x)
    return x ~= nil and instanceof(x, "InventoryItem")
end

--- Knox's header and footer need the Java part (v4: the game's name line can be left out).
local function withHeader(item)
    return T.javaFonts and isItem(item)
end

--- One pass of the game's tooltip code (measure or draw), in Knox's style when
--- available; `noTitle`: leave the game's name line out.
--- The item's description (its prose, not its stats), or nil.
local function originalDescription(item)
    local key = item.getTooltip and item:getTooltip()
    local text = key and key ~= "" and getTextOrNull(key)
    if not text or text == "" then return nil end
    return text
end

--- No character in the world (the main menu: a news post's live grids, update 12): the game's
--- lines of a weapon and of food ask IsoPlayer.getInstance() for them and throw - the author's
--- error window 2026-11-15. Those are made here instead (worldRows), from the same numbers.
local function worldless(item, sample)
    return (sample and sample.remaining) or
        ((sample or not getPlayer()) and (instanceof(item, "HandWeapon") or instanceof(item, "Food")))
end

local function gameTooltip(tip, styled, noTitle, wrapWidth, fade)
    if styled and noTitle then
        knoxTooltipHideTitle(true)
        -- A bag not looked into: show only the contents already known to
        -- this character (author, 2026-10-18; the Java part, v47).
        local inv = instanceof(tip.item, "InventoryContainer") and tip.item:getInventory()
        if inv and knoxTooltipKnownOnly and KnoxSearch and KnoxSearch.needs(inv) then knoxTooltipKnownOnly(true) end
        -- the description gets its own block under the stats (drawn here)
        local desc = originalDescription(tip.item)
        if desc then knoxTooltipDropLine(desc) end
    end
    if styled and wrapWidth then knoxTooltipWrapWidth(wrapWidth) end
    if styled and fade and fade < 1 and knoxTooltipFade then knoxTooltipFade(fade) end
    tip.item:DoTooltip(tip.tooltip)
end

local function doTooltip(tip, noTitle, wrapWidth, fade, size)
    if not tip.item then return false end
    -- Author, 2026-12-26: B42 Clothing.DoTooltip calls equals on a missing
    -- body location (Spongie tweed jacket). Even pcall logs it every frame.
    tip.knoxMissingLocation = instanceof(tip.item, "Clothing") and tip.item:getBodyLocation() == nil
    if tip.knoxMissingLocation or worldless(tip.item, tip.knoxModuleSample) then
        -- the header only from the game: its lines come from worldRows
        local styled = T.javaFonts and isItem(tip.item) and knoxTooltipBegin("body", "title", size, itemName(tip))
        if styled then
            if noTitle then knoxTooltipHideTitle(true) end
            tip.knoxLine = knoxTooltipLine()
            tip.knoxPadY = knoxTooltipPadY()
            knoxTooltipEnd()
        end
        tip.tooltip:setWidth(50)
        tip.tooltip:setHeight(0)
        return styled
    end
    local styled = false
    if T.javaFonts and isItem(tip.item) then
        styled = knoxTooltipBegin("body", "title", size, itemName(tip))
    end
    -- Always leave the Java style after a modded item's getter fails too.
    local ok, err = pcall(gameTooltip, tip, styled, noTitle, wrapWidth, fade)
    if styled then
        tip.knoxLine = knoxTooltipLine()
        tip.knoxPadY = knoxTooltipPadY()
        knoxTooltipEnd()
    end
    -- (drawn every frame: the same error once, not sixty times a second)
    if not ok and tostring(err) ~= K.lastError then
        K.lastError = tostring(err)
        print("[Knox] tooltip: " .. K.lastError)
    end
    return styled
end

-- the game reads Lua files as single bytes: characters beyond ASCII go through string.char
local TIMES, DOT = string.char(215), string.char(183)   -- × and ·

local function round2(v) return math.floor(v * 100 + 0.5) / 100 end

local INNER, ICON_GAP = 8, 10
local function headerInset()
    return INNER * 2 + T.fontH(T.fontHeader) + T.fontH(T.fontText) + ICON_GAP
end

--- Header: icon, name, "category · size · weight"; the name wrapped at
--- `nameW` px (nil: one line).
local function headerFor(item, name, nameW, sample)
    local h = {name = name, nameF = T.fontHeader, subF = T.fontText}
    local cat = T.displayCategory(item) or ""
    local catName = getTextOrNull("IGUI_ItemCat_" .. cat) or cat
    local fw, fh = KnoxFootprint.get(item)
    if sample then fw, fh = sample.w, sample.h end
    local parts = {}
    if catName ~= "" then table.insert(parts, catName) end
    table.insert(parts, fw .. TIMES .. fh)
    -- small things share a tile: how many of this one
    local stack = KnoxGrid.isStackable(item) and KnoxGrid.stackLimit(item) or 1
    if stack > 1 then table.insert(parts, getText("IGUI_Knox_StackOf", stack)) end
    table.insert(parts, round2(KnoxGrid.weightOf(item)) .. " " .. getText("IGUI_Knox_Kg"))
    -- the item's ID, to write in knox_overrides.txt (show_ids = yes there)
    if KnoxFootprint.showIds then table.insert(parts, item:getFullType()) end
    h.sub = table.concat(parts, "  " .. DOT .. "  ")
    h.nameH, h.subH = T.fontH(h.nameF), T.fontH(h.subF)
    h.icon = h.nameH + h.subH
    h.inner = INNER
    -- a long name (books, tapes) goes on several lines, at words
    local maxW = nameW or 100000
    h.lines = {}
    local line = ""
    for word in string.gmatch(h.name, "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and T.measure(h.nameF, try) > maxW then
            table.insert(h.lines, line)
            line = word
        else
            line = try
        end
    end
    if line ~= "" then table.insert(h.lines, line) end
    local nameW = 0
    for _, l in ipairs(h.lines) do nameW = math.max(nameW, T.measure(h.nameF, l)) end
    h.w = h.inner * 2 + h.icon + ICON_GAP + math.max(nameW, T.measure(h.subF, h.sub))
    h.h = math.max(h.icon, #h.lines * h.nameH + h.subH) + h.inner * 2
    -- food: frozen, cooking, done, burning; hot or cold - the plate takes that color, as its
    -- tile does (the author 2026-11-14: the frost was missing here)
    h.color = T.itemColor(item)
    -- empty or broken: the cell's grey, as its tile is (the author 2026-11-14)
    local lv = T.itemLevel(item)
    if lv and lv <= 0 and lv ~= T.LEVEL_UNKNOWN then h.color = T.color.cell end
    h.edge = lighten(h.color, 0.3)
    h.item = item
    return h
end

-- (the tooltip's header is asked two to four times a frame - at the plate's width
-- and to measure it - and holds some thirty calls into the game: kept a moment for
-- the same thing, name and width; its weight or stack text follows within that)
local HEADER_MS = 300

local function headerOf(tip, nameW)
    local item, name = tip.item, itemName(tip)
    local now = getTimestampMs()
    local sample = tip.knoxModuleSample
    -- Names are player-editable. A name such as "font" must never index
    -- the font object itself (audit, 2026-12-30).
    if headersFor ~= item or headersSample ~= sample or now - headersMs > HEADER_MS or headerFont ~= T.fontHeader or headerSub ~= T.fontText then
        headers, headerFont, headerSub = {}, T.fontHeader, T.fontText
        headersFor, headersMs, headersSample = item, now, sample
    end
    local byName = headers[name]
    if not byName then
        byName = {}
        headers[name] = byName
    end
    local key = nameW or false
    local hd = byName[key]
    if not hd then
        hd = headerFor(item, name, nameW, sample)
        byName[key] = hd
    end
    return hd
end

-- Keep Crossed out of the cached category header: a wash can leave the name
-- and all the dimensions unchanged (author, 2026-12-27).
local function crossReserve(item)
    if KnoxCrossed and KnoxCrossed.risk(item) then return math.floor(T.fontH(T.fontText) * 1.65) + 18 end
    return 0
end

--- The header drawn at bx, by, bw wide (its height: hd.h).
local function drawHeader(ui, hd, bx, by, bw, alpha, reserve)
    reserve = reserve or 0
    local color = reserve > 0 and KnoxCrossed.color or hd.color
    alpha = alpha or 1
    local bh = hd.h
    local edge = reserve == 0 and hd.edge or lighten(color, 0.3)
    T.glowRect(ui, bx, by, bw, bh, color, alpha, FRAME)   -- (the category's glow, as its tile - 2026-11-14)
    if hd.item then T.cookBar(ui, bx, by, bw, bh, hd.item, 0.8 * alpha) end
    T.tileFrame(ui, bx, by, bw, bh, edge, alpha, FRAME)
    local ix, iy = bx + hd.inner, by + hd.inner
    ISInventoryItem.renderItemIcon(ui, hd.item, ix, iy, alpha, hd.icon, hd.icon)
    local tx = ix + hd.icon + ICON_GAP
    local ty = iy
    for _, l in ipairs(hd.lines) do
        T.text(ui, l, tx, ty, T.color.bright, hd.nameF, alpha)
        ty = ty + hd.nameH
    end
    T.text(ui, T.fit(hd.sub, hd.subF, bx + bw - hd.inner - tx - reserve), tx, ty, T.color.dim, hd.subF, alpha)
    if reserve > 0 then
        local n = reserve - 18
        KnoxCrossed.draw(ui, bx + bw - hd.inner - math.floor((hd.icon + n) / 2),
            by + math.floor((bh - n) / 2), n, alpha)
    end
end

-- The same header on other plates: Knox's item menu shows it on top, so the
-- tooltip seems to turn into the menu (the author's wish, 2026-10-18).

--- The header of `item` for a frame `bw` px wide: the name wrapped to fill it,
--- 3 lines at most (the last one cut).
function K.header(item, name, bw)
    local fixed = headerInset()
    local hd = headerFor(item, name, math.max(40, bw - fixed))
    if #hd.lines > 3 then
        local rest = table.concat(hd.lines, " ", 3)
        hd.lines = {hd.lines[1], hd.lines[2], T.fit(rest, hd.nameF, math.max(40, bw - fixed))}
        hd.h = math.max(hd.icon, 3 * hd.nameH + hd.subH) + hd.inner * 2
    end
    return hd
end

function K.drawHeader(ui, hd, bx, by, bw, alpha)
    drawHeader(ui, hd, bx, by, bw, alpha)
end

--- The plate's width with nothing wide in it, and the space around its parts.
function K.baseWidth()
    local size = fontSize()
    local m = math.max(8, math.floor(size * 0.9 + 0.5))
    return math.floor(size * 15) + m * 2
end

local function hint(key, label)
    local upper = T.upper(key)
    local labelW = 6 + T.measure(T.fontText, label)
    return {key = key, label = label, w = T.keyW(key) + labelW,
            previewKey = upper, previewW = T.keyW(upper) + labelW}
end

local hintCache, hintStamp, hintFont, hintTile
local function hints()
    -- (the two gestures a tile answers to, as they are bound now: see KnoxControls)
    local stamp = KnoxControls and KnoxControls.stamp or 0
    if not hintCache or hintStamp ~= stamp or hintFont ~= T.fontText or hintTile ~= T.fontTile then
        hintCache, hintStamp, hintFont, hintTile = {}, stamp, T.fontText, T.fontTile
        if KnoxControls then
            for _, id in ipairs({"menu", "open"}) do
                local g = KnoxControls.get(id)
                if g ~= "" then
                    table.insert(hintCache, hint(KnoxControls.label(g), getText("IGUI_Knox_TipHint_" .. id)))
                end
            end
        end
    end
    return hintCache
end

local HINT_GAP = 16
local TIP_FADE_MS = 150   -- (coming up: renderTip)
local HINT_ROW_GAP = 6

-- The quick items' key (the author, 2026-10-30): on the tooltip of a thing that
-- has the panel - a magazine, a gun, a flashlight, a radio on batteries. After
-- the two hints when there is room, else in a row of its own under them (the
-- tooltip is no wider for it: Knox's item menu takes its width).
-- (the same key opens a stack's list of what is in it - the author 2026-11-13: "для всех
-- выпадающих списков стопок сделаем его появление на SHIFT"; its own words then)
local quickCache, stackCache, quickStamp, quickFont, quickTile
local function quickHint(stack)
    local stamp = KnoxControls and KnoxControls.stamp or 0
    if quickStamp ~= stamp or quickFont ~= T.fontText or quickTile ~= T.fontTile then
        quickStamp, quickCache, stackCache, quickFont, quickTile = stamp, false, false, T.fontText, T.fontTile
        local g = KnoxControls and KnoxControls.get("quickItems") or ""
        if g ~= "" then
            local key = KnoxControls.label(g)
            quickCache = hint(key, getText("IGUI_Knox_TipHint_quickItems"))
            stackCache = hint(key, getText("IGUI_Knox_TipHint_stackKinds"))
        end
    end
    if stack then return stackCache or nil end
    return quickCache or nil
end

--- Does the tooltip's item have the quick items' panel? (kept for its item)
local function hasQuick(tip)
    local item = tip.item
    if tip.knoxQuickFor ~= item then
        tip.knoxQuickFor = item
        tip.knoxQuick = KnoxLoad ~= nil and isItem(item)
            and (KnoxLoad.panelOf(item) ~= nil or (KnoxGridView ~= nil and KnoxGridView.batteryOf(item) ~= nil))
    end
    return tip.knoxQuick
end

local GAP = 8   -- the same space between the parts: header, lines, line over the hints, hints, bottom
K.GAP = GAP

-- The space taken by the frame and icon is fixed. No second, unwrapped
-- header is needed just to subtract its name again (audit, 2026-12-30).
local function headerAt(tip, plateW, reserve, size)
    local h = headerOf(tip, plateW - GAP * 2 - headerInset() - reserve)
    if #h.lines > 3 then h = headerOf(tip, math.floor(size * 17)) end
    return h
end

-- Keep one complete block with its tooltip. A new hint (e.g. the liquid
-- changed), note, font or width invalidates it immediately. Audit, 2026-12-30.
local function descriptionOf(tip, sample, width, fh)
    local notes = knoxTooltipNotes() or ""
    local text, hint = T.itemDescription(tip.item)
    local two = sample and instanceof(tip.item, "HandWeapon") and tip.item:isTwoHandWeapon()
        and getText("Tooltip_item_TwoHandWeapon")
    if not text and not two and notes == "" then
        tip.knoxDesc = nil
        return nil
    end
    local d = tip.knoxDesc
    if d and d.notes == notes and d.text == text and d.hint == hint and d.two == two
            and d.font == T.fontText and d.fh == fh and d.width == width and d.color == T.color.text then
        return d
    end
    d = {notes = notes, text = text, hint = hint, two = two, font = T.fontText, fh = fh,
         width = width, color = T.color.text}
    local bullet = math.max(10, math.floor(fh * 0.6))
    local function addLines(s, color)
        for i, line in ipairs(T.wrap(s, T.fontText, width - bullet)) do
            d[#d + 1] = {text = line, color = color, indent = bullet, marker = i == 1}
        end
    end
    if two then addLines(two, T.color.text) end
    for note in string.gmatch(notes, "[^\n]+") do
        local r, g, b, line = string.match(note, "^([^;]+);([^;]+);([^;]+);(.*)$")
        if line then
            r, g, b = tonumber(r), tonumber(g), tonumber(b)
            -- the game's plain label color reads as our text color
            local color = T.color.text
            if r and g and b and (math.abs(r - 0.725) >= 0.03 or math.abs(b - 0.659) >= 0.03) then
                color = {r = r, g = g, b = b}
            end
            if #d > 0 then d[#d + 1] = {gap = true} end
            addLines(line, color)
        end
    end
    if text then
        if #d > 0 then d[#d + 1] = {sep = true} end
        addLines(text, T.color.text)
        if hint then
            d[#d + 1] = {gap = true}
            addLines(hint, T.color.text)
        end
    end
    if #d == 0 then return nil end
    local lineH, h = fh + 3, -3   -- no line spacing under the last line
    for _, l in ipairs(d) do
        if l.gap then h = h + math.floor(lineH / 2)
        elseif l.sep then h = h + GAP - 3 + 1 + GAP
        else h = h + lineH end
    end
    d.h, tip.knoxDesc = h, d
    return d
end

local function footerSize(preview)
    local w = 0
    for i, h in ipairs(hints()) do w = w + (preview and h.previewW or h.w) + (i > 1 and HINT_GAP or 0) end
    return w, GAP + 1 + GAP + T.fontTileH + 4 + GAP
end

--- How wide the item's tooltip is, measured the way it measures itself, without
--- showing it: Knox's item menu takes this width, so its header is the tooltip's
--- however the menu was opened (with the tooltip up or not - they differed, the
--- author 2026-10-18). nil without Knox's header.
function K.widthFor(item, playerNum)
    if not withHeader(item) then return nil end
    if not measurer then
        measurer = ISToolTipInv:new(item)
        measurer:initialise()
    end
    local self = measurer
    self:setItem(item)
    self:setCharacter(getSpecificPlayer(playerNum or 0))
    -- (the same steps as the tooltip's render: see ISToolTipInv:render below)
    local size = fontSize()
    local m = math.max(8, math.floor(size * 0.9 + 0.5))
    local footW = footerSize()
    local baseW = math.max(footW + m * 2, math.floor(size * 15) + m * 2)
    local reserve = crossReserve(item)
    local hd = headerAt(self, baseW, reserve, size)
    baseW = math.max(baseW, hd.w + GAP * 2 + reserve)
    self.tooltip:setX(0)
    self.tooltip:setY(0)
    self.tooltip:setWidth(50)
    self.tooltip:setMeasureOnly(true)
    local styled = doTooltip(self, true, baseW - m * 2, nil, size)
    self.tooltip:setMeasureOnly(false)
    self.item = nil
    self:setCharacter(nil)
    if not styled then return nil end
    return math.max(self.tooltip:getWidth(), baseW)
end

-- Meter rows other mods add under the game's lines ---------------------------
-- Some mods draw a row of their own under the tooltip after it is drawn: on
-- Knox's plate it hung below the frame in the game's look. Knox draws such
-- rows itself, inside the plate, as its own meters, and turns the mod's off.

local LABEL = {r = 0xb9 / 255, g = 0xb6 / 255, b = 0xa8 / 255}   -- the Java part's label color
local METER_FRAME = {r = 0x3c / 255, g = 0x41 / 255, b = 0x41 / 255}
local METER_TRACK = {r = 0x26 / 255, g = 0x2a / 255, b = 0x2a / 255}
local METER_BAD = {r = 0xd9 / 255, g = 0x8a / 255, b = 0x7c / 255}

--- Casualties Undead: a bandage or a rag is a roll, its tooltip shows what is left.
local function cuRows(item, rows, owner)
    local CU = CasualtiesUndead
    local D = CU and CU.Dressing
    if not (D and D.isDressing and D.remaining) then return end
    local ok, dressing = pcall(D.isDressing, item)
    if not ok or not dressing then return end
    local ok2, left = pcall(D.remaining, item)
    if not ok2 or type(left) ~= "number" then return end
    table.insert(rows, {label = getText("Tooltip_CU_DressingLeft"), frac = left})
    -- CU calls draw right after ISToolTipInv.render. Skip only a row
    -- already drawn here, preserving other tooltips (audit, 2026-12-30).
    local tip = CU.DressingTooltip
    if tip and tip.draw then
        if tip.draw ~= tip.knoxDraw then
            local draw = tip.draw
            tip.knoxDraw = function(ui, ...)
                if ui.knoxCuRow then ui.knoxCuRow = nil return end
                return draw(ui, ...)
            end
            tip.draw = tip.knoxDraw
        end
        owner.knoxCuRow = true
    end
end

--- The game's lines of a weapon and of food with no character in the world (see worldless):
--- the same rows and numbers as HandWeapon / Food DoTooltip (42.22) - bars for the condition,
--- the damage ((min + max) / 5) and the range (max / 40); the rounds, hunger, thirst... as values.
local function worldRows(item, rows, sample)
    if not worldless(item, sample) then return end
    if instanceof(item, "HandWeapon") then
        if sample and item:hasSharpness() and item:getMaxSharpness() > 0 then
            table.insert(rows, {label = getText("Tooltip_weapon_Sharpness"), frac = item:getSharpness() / item:getMaxSharpness()})
        end
        local head = sample and item:hasHeadCondition() and item:getHeadConditionMax() > 0
        local max = item:getConditionMax()
        if max and max > 0 then
            local key = head and "Tooltip_weapon_HandleCondition" or "Tooltip_weapon_Condition"
            table.insert(rows, {label = getText(key), frac = item:getCondition() / max})
        end
        if head then
            table.insert(rows, {label = getText("Tooltip_weapon_HeadCondition"), frac = item:getHeadCondition() / item:getHeadConditionMax()})
        end
        if item:getMaxDamage() > 0 then
            table.insert(rows, {label = getText("Tooltip_weapon_Damage"), frac = (item:getMaxDamage() + item:getMinDamage()) / 5})
        end
        if item:isRanged() then
            table.insert(rows, {label = getText("Tooltip_weapon_Range"), frac = item:getMaxRange() / 40})
            local ammo = item:getAmmoType()
            local name = ammo and getItemNameFromFullType(ammo:getItemKey())
            if name then
                table.insert(rows, {label = name .. ":", value = item:getCurrentAmmoCount() .. " / " .. item:getMaxAmmo()})
            end
        end
    elseif instanceof(item, "Food") then
        -- B42 stores boredom and unhappiness in points already. Convert
        -- the magnitude before applying the sign, or -15 becomes -16.
        local function add(key, v, scale, truncate)
            local points = math.abs(v) * scale
            local n = math.floor(truncate and round2(points) or points + 0.5)
            if n ~= 0 then table.insert(rows, {label = getText(key), value = (v > 0 and "+" or "-") .. n}) end
        end
        if not (ItemTag and ItemTag.HIDE_HUNGER_CHANGE and item:hasTag(ItemTag.HIDE_HUNGER_CHANGE)) then
            add("Tooltip_food_Hunger", item:getHungerChange(), 100, true)
        end
        add("Tooltip_food_Thirst", item:getThirstChange(), 100)
        add("Tooltip_food_Endurance", item:getEnduranceChange(), 100, true)
        add("Tooltip_food_Stress", item:getStressChange(), 100)
        add("Tooltip_food_Boredom", item:getBoredomChange(), 1)
        add("Tooltip_food_Unhappiness", item:getUnhappyChange(), 1)
        if sample and item:isPackaged() then
            table.insert(rows, {label = getText("Tooltip_food_Nutrition"), heading = true})
            local function nutrition(key, value)
                local text = string.format("%.2f", value):gsub("0$", "")
                table.insert(rows, {label = getText(key), value = text})
            end
            nutrition("Tooltip_food_Calories", item:getCalories())
            nutrition("Tooltip_food_Carbs", item:getCarbohydrates())
            nutrition("Tooltip_food_Prots", item:getProteins())
            nutrition("Tooltip_food_Fat", item:getLipids())
        end
    elseif sample and sample.remaining then
        table.insert(rows, {label = getText("IGUI_invpanel_Remaining"), frac = sample.remaining})
    end
end

-- Use the same stats as Inspect without asking the game to compare slots.
local function clothingRows(tip)
    local item, now = tip.item, getTimestampMs()
    if tip.knoxStatsItem == item and now - tip.knoxStatsMs < 250 then return tip.knoxStatsRows end
    local rows = {}
    local function stat(key, fraction)
        if fraction and fraction > 0 then
            table.insert(rows, {label = getText("IGUI_Knox_Stat_" .. key), frac = fraction})
        end
    end
    local max = item:getConditionMax()
    if max > 0 then
        table.insert(rows, {label = getText("IGUI_Knox_Stat_Condition"), frac = item:getCondition() / max})
    end
    stat("Insulation", item:getInsulation())
    stat("Wind", item:getWindresistance())
    stat("Water", item:getWaterResistance())
    stat("Bite", item:getBiteDefense() / 100)
    stat("Scratch", item:getScratchDefense() / 100)
    if item.getBulletDefense then stat("Bullet", item:getBulletDefense() / 100) end
    tip.knoxStatsItem, tip.knoxStatsMs, tip.knoxStatsRows = item, now, rows
    return rows
end

local function extraRows(item, sample, owner)
    if not CasualtiesUndead and not worldless(item, sample) then return nil end
    local rows = {}
    if isItem(item) then
        worldRows(item, rows, sample)
        cuRows(item, rows, owner)
    end
    return rows
end

local function meterColor(f)
    if f >= 0.5 then return T.color.good end
    if f >= 0.25 then return T.color.warn end
    return METER_BAD
end

--- A label and a Knox meter on one line of the plate (like the Java part's bars).
local function drawMeterRow(ui, row, x, y, w, a, meterStart)
    local fh = T.fontH(T.fontText)
    local label = row.label or ""
    T.text(ui, label, x, y, row.heading and T.color.bright or LABEL, T.fontText, a)
    if row.heading then return end
    -- (a value instead of a meter: right-aligned, as the game's values)
    if row.value then
        T.text(ui, row.value, x + w - T.measure(T.fontText, row.value), y, T.color.bright, T.fontText, a)
        return
    end
    local bx = x + (meterStart or T.measure(T.fontText, label) + 12)
    local bw = x + w - bx
    if bw < 20 then return end
    local f = math.max(0, math.min(1, row.frac or 0))
    local bh = math.max(6, math.floor(fh / 3))
    local by = y + math.floor((fh - bh) / 2)
    T.rect(ui, bx, by, bw, bh, METER_FRAME, a)
    T.rect(ui, bx + 1, by + 1, bw - 2, bh - 2, METER_TRACK, a)
    local done = math.floor((bw - 2) * f)
    if done > 0 then T.rect(ui, bx + 1, by + 1, done, bh - 2, meterColor(f), a) end
end

-- without the Java part the game's tooltips stay as they are (see KnoxTheme.active)
if not T.on("tooltips") then return KnoxTooltip end

-- Author 2026-12-30. Starlit temporarily replaces DoTooltip while rendering.
-- Its embedded layout starts at line + 5 (no top pad), and adds half a
-- vanilla digit below. Measure that digit outside Knox's font override.
local starlitFile, starlitLayout, starlitFont, starlitPad
local function bodyPadding(tip)
    local pad = tip.knoxPadY
    local draw = tip.item.DoTooltip
    if not draw or not instanceof(draw, "LuaClosure") then return pad, pad end
    local file = getFilenameOfClosure(draw)
    if file ~= starlitFile then
        starlitFile = file
        local path = string.lower(string.gsub(file or "", "\\", "/"))
        starlitLayout = string.find(path, "starlit/client/ui/inventoryui.lua", 1, true) ~= nil
    end
    if not starlitLayout then return pad, pad end
    local opt = getCore():getOptionTooltipFont()
    local font = opt == "Large" and UIFont.Large or opt == "Medium" and UIFont.Medium or UIFont.Small
    if font ~= starlitFont then
        starlitFont = font
        starlitPad = getTextManager():MeasureStringX(font, "0")
    end
    return 0, math.floor(starlitPad / 2), starlitPad
end

local function renderTip(self, fold)
    self.knoxCuRow = nil
    -- like the game's: no item tooltip while a context menu is up (but while it folds into the menu)
    local preview = self.knoxPreview
    if not preview and not fold and ISContextMenu.instance and ISContextMenu.instance.visibleCheck then return end
    if not self.item then return end
    -- it fades in when it comes up and on each next thing (the author, 2026-10-30:
    -- it popped up at once); not while it folds into a menu
    local k = 1
    if not fold and self.knoxShowMs and not (T.animOn and not T.animOn("anim.tips")) then
        k = K.ease((getTimestampMs() - self.knoxShowMs) / TIP_FADE_MS)
    end
    if preview and self.knoxPreviewAlpha then k = self.knoxPreviewAlpha end

    local mx, my = getMouseX() + 24, getMouseY() + 24
    if not self.followMouse then
        mx, my = self:getX(), self:getY()
        if self.anchorBottomLeft then mx, my = self.anchorBottomLeft.x, self.anchorBottomLeft.y end
    end
    local maxX, maxY = getCore():getScreenWidth(), getCore():getScreenHeight()

    -- width: the key hints or a minimum; the name fills the header at that
    -- width (more lines rather than a wider tooltip, up to 3); the game's lines
    -- and the description are wrapped to fill it too
    local header = withHeader(self.item)
    local size = fontSize()
    local m = math.max(8, math.floor(size * 0.9 + 0.5))   -- the game part's side padding
    local footW, footH = footerSize(preview)
    local baseW = math.max(footW + m * 2, math.floor(size * 15) + m * 2)
    -- the header at a plate width: the name wrapped to fill its frame (more
    -- lines rather than a wider tooltip, but no more than 3)
    local reserve = header and crossReserve(self.item) or 0
    local hd
    if header then
        hd = headerAt(self, baseW, reserve, size)
        baseW = math.max(baseW, hd.w + GAP * 2 + reserve)
    end
    local wrapW = hd and (baseW - m * 2) or nil
    self.tooltip:setX(0)
    self.tooltip:setY(0)
    self.tooltip:setWidth(50)
    self.tooltip:setMeasureOnly(true)
    local styled = doTooltip(self, header, wrapW, nil, size)
    self.tooltip:setMeasureOnly(false)
    header = header and styled
    local tw, th = self.tooltip:getWidth(), self.tooltip:getHeight()

    -- plate size: header + the game's lines without their name line and its
    -- bottom padding + footer, the same GAP between all parts
    local W, H, cut, bodyH, desc, descH = tw, th, 0, 0, nil, 0
    local fh = T.fontH(T.fontText)
    local descLineH = fh + 3
    local rows, rowsH, bodyX = nil, 0, 0
    local quick, quickRow = nil, false
    if header then
        local topPad, bottomPad, sidePad = bodyPadding(self)
        cut = topPad + self.knoxLine + 5
        -- the game's last line ends with its line spacing below the text; cut
        -- it too, so the space under the last line is GAP like everywhere else
        local leading = self.knoxLine - knoxFontHeight("body", size)
        bodyH = math.max(0, th - cut - bottomPad - math.max(0, leading))
        if bodyH < self.knoxLine / 2 then bodyH = 0 end         -- nothing left but the name
        W = math.max(tw, baseW)
        if sidePad then bodyX = math.min(W - tw, math.max(0, m - sidePad)) end
        -- a stats line wider than planned widened the plate: refill the header at that width
        if W > baseW then hd = headerAt(self, W, reserve, size) end
        -- the quick items' key: after the hints, or under them
        if self.knoxStack then quick = quickHint(true)
        else quick = hasQuick(self) and quickHint(false) or nil end
        if quick and footW + HINT_GAP + (preview and quick.previewW or quick.w) > W - m * 2 then
            quickRow = true
            footH = footH + T.fontTileH + 4 + HINT_ROW_GAP
        end
        -- meter rows of other mods, right under the game's lines
        local sample = self.knoxModuleSample
        rows = self.knoxMissingLocation and clothingRows(self) or extraRows(self.item, sample, self)
        if rows and #rows > 0 then
            local leading = descLineH - fh
            rowsH = #rows * descLineH - leading
            if bodyH > 0 then rowsH = rowsH + leading end
        else
            rows = nil
        end
        -- prose block: the game's notes ("less effective one-handed"...), each
        -- with a sand marker; then, under a thin line of its own, the description
        -- (a marker on its first line too)
        desc = descriptionOf(self, sample, W - m * 2, fh)
        if desc then
            descH = desc.h
            if bodyH + rowsH > 0 then descH = descH + GAP + 1 + GAP end
        end
        H = GAP + hd.h + GAP + bodyH + rowsH + descH + footH
    end

    -- where: next to the cursor / the menu option, on screen, never under the cursor
    local x, y = mx, my
    if preview then
        local b = preview
        if b[3] < W + 6 or b[4] < H + 8 then return end
        x = math.max(b[1], math.min(b[5], b[1] + b[3] - W - 6))
        y = math.max(b[2], math.min(b[6], b[2] + b[4] - H - 8))
    else
        if not self.followMouse and self.anchorBottomLeft then y = my - H end
        if self.contextMenu and self.contextMenu.joyfocus then
            local playerNum = self.contextMenu.player
            x, y = getPlayerScreenLeft(playerNum) + 60, getPlayerScreenTop(playerNum) + 60
        elseif self.contextMenu and self.contextMenu.currentOptionRect then
            local r = self.contextMenu.currentOptionRect
            x, y = r.x + r.width + 8, r.y
            if x + W > maxX then x = r.x - W - 8 end
        end
        x = math.max(0, math.min(x, maxX - W - 1))
        y = math.max(0, math.min(y, maxY - H - 1))
        -- a top-level element under the cursor takes the mouse from the tile below
        -- (the game's isMouseOver): the tile dropped the tooltip, the next frame
        -- wanted it again - it flickered and never showed
        local cx, cy = getMouseX(), getMouseY()
        if cx >= x - 4 and cx < x + W + 4 and cy >= y - 4 and cy < y + H + 4 then
            if cx - W - 16 >= 0 then
                x = cx - W - 16
            elseif cy - H - 16 >= 0 then
                y = cy - H - 16
            else
                y = math.min(maxY - H - 1, cy + 24)
            end
        end
        if fold then x, y = fold.x, fold.y end   -- (folding: where it was, the menu lies over it)
    end
    self:setX(x)
    self:setY(y)
    self:setWidth(W)
    self:setHeight(H)
    if preview then x, y = self:getAbsoluteX(), self:getAbsoluteY() end

    -- plate: shadow, window color, frame
    self:drawRect(4, 6, W, H, 0.45 * k, 0, 0, 0)
    T.rect(self, 0, 0, W, H, T.color.window, 0.97 * k)
    T.tileFrame(self, 0, 0, W, H, EDGE, k, FRAME)

    if not header then
        self.knoxHeadH = nil
        self.tooltip:setX(x)
        self.tooltip:setY(y)
        doTooltip(self, false, nil, nil, size)
        return
    end
    self.knoxHeadH = GAP + hd.h + GAP   -- (what is left of it when it folds into a menu)

    -- header in the item's category color
    -- (the frame GAP from the plate's edges; its contents line up with the lines below)
    drawHeader(self, hd, GAP, GAP, W - GAP * 2, k, reserve)

    -- the game's lines under it
    self.tooltip:setX(x + bodyX)
    self.tooltip:setY(y + GAP + hd.h + GAP - cut)
    if bodyH > 0 then doTooltip(self, true, wrapW, k, size) end

    -- other mods' meter rows under them
    if rows then
        local ry = GAP + hd.h + GAP + bodyH
        if bodyH > 0 then ry = ry + descLineH - fh end
        local meterStart
        if self.knoxModuleSample or self.knoxMissingLocation then
            for _, row in ipairs(rows) do
                if row.frac then meterStart = math.max(meterStart or 0, T.measure(T.fontText, row.label) + 12) end
            end
        end
        for _, row in ipairs(rows) do
            drawMeterRow(self, row, m, ry, W - m * 2, k, meterStart)
            ry = ry + descLineH
        end
    end

    -- the description: its own block, under a thin line when stats come before it
    if desc then
        local dy = GAP + hd.h + GAP + bodyH + rowsH
        if bodyH + rowsH > 0 then
            T.rect(self, GAP, dy + GAP, W - GAP * 2, 1, T.color.border, k)
            dy = dy + GAP + 1 + GAP
        end
        local leading = descLineH - fh
        for _, l in ipairs(desc) do
            if l.gap then
                dy = dy + math.floor(descLineH / 2)   -- between notes
            elseif l.sep then
                -- notes above, the description below
                dy = dy + GAP - leading
                T.rect(self, GAP, dy, W - GAP * 2, 1, T.color.border, k)
                dy = dy + 1 + GAP
            else
                if l.marker then
                    local s = math.max(4, math.floor(fh / 4))
                    T.rect(self, m, dy + math.floor((fh - s) / 2), s, s, T.color.accent, k)
                end
                T.text(self, l.text, m + (l.indent or 0), dy, l.color, T.fontText, k)
                dy = dy + descLineH
            end
        end
    end

    -- footer: key hints under a thin line
    local fy = H - footH
    T.rect(self, GAP, fy + GAP, W - GAP * 2, 1, T.color.border, k)
    local hx = m
    local kh = T.fontTileH + 4
    for _, h in ipairs(hints()) do
        T.keyHint(self, hx, fy + GAP + 1 + GAP, preview and h.previewKey or h.key, h.label, kh, k)
        hx = hx + (preview and h.previewW or h.w) + HINT_GAP
    end
    if quick then
        local key = preview and quick.previewKey or quick.key
        if quickRow then
            T.keyHint(self, m, fy + GAP + 1 + GAP + kh + HINT_ROW_GAP, key, quick.label, kh, k)
        else
            T.keyHint(self, hx, fy + GAP + 1 + GAP, key, quick.label, kh, k)
        end
    end
end

-- Settings preview, 2026-11-23: reuse the item's full tooltip in the
-- card without taking over the normal mouse tooltip or checking the live load offer.
function K.newPreview(host, item, quick)
    if not item then return end
    local tip = ISToolTipInv:new(item)
    tip.followMouse = false
    tip.knoxPreview = {}
    tip.knoxQuickFor, tip.knoxQuick = item, quick
    tip:initialise()
    tip:instantiate()
    host:addChild(tip)
    return tip
end

function ISToolTipInv:render()
    local fold = not self.knoxPreview and (self == K.tip) and folding() or nil
    if not fold then return renderTip(self, nil) end
    -- turning into the menu: under the menu's plate, cut to the plate's height
    -- as it goes to the menu's (fold.toH, set by the menu)
    local k = K.ease((getTimestampMs() - fold.ms) / K.MORPH_MS)
    local visH = math.floor(fold.h + ((fold.toH or fold.h) - fold.h) * k + 0.5)
    if visH >= fold.h then return renderTip(self, fold) end
    self:setStencilRect(0, 0, fold.w + 8, visH)
    renderTip(self, fold)
    self:drawRect(0, visH - 1, self:getWidth(), 1, 1, EDGE.r, EDGE.g, EDGE.b)
    self:clearStencilRect()
end

return KnoxTooltip
