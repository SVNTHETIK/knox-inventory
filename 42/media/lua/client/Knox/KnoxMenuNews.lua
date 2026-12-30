-- The main menu in Knox's look: its items, and the mod's news.
--
-- Items: the game's own labels, drawn Knox's way (capitals in Knox's font, a
-- sand plate under the one the mouse is on). Only their drawing is replaced:
-- clicks, sounds and the gamepad stay the game's.
--
-- News: the posts of KnoxNews (media/knox/news_<lang>.txt) as cards in the
-- bottom right corner; a click opens the post over the whole screen - its
-- card on top, the text on the left (title, a line under it, then sections
-- with pictures, scrolling), a large picture on the right, "Esc - close"
-- at the bottom.
-- A post may bring pictures of its own (files of media/knox/news):
--   @banner file.png     the card's background (912 x 204)
--   @art file.png        the picture on the right of the opened post
-- Without them the stock ones of media/ui/knoxmenu are used.

require "ISUI/ISPanel"
require "OptionScreens/MainScreen"
require "Knox/KnoxTheme"
require "Knox/KnoxNews"
require "Knox/KnoxNewsBack"
require "Knox/KnoxCrosshairDemo"
require "Knox/KnoxPinned"

local T = KnoxTheme
local DOT = string.char(183)
local openOpts = {primary = true}   -- (a post's button: drawn every frame, its options filled in)

-- Menu items ------------------------------------------------------------------

local vanillaLabel = MainScreen.prerenderBottomPanelLabel
local updateBottomPanelButtons = MainScreen.updateBottomPanelButtons

local function settingsOpen()
    return KnoxSettings and KnoxSettings.instance ~= nil
end

local function menuInputBlocked()
    return settingsOpen() or (MainScreen.instance and MainScreen.instance.checkSavefileModal)
        or (KnoxFirstRun and KnoxFirstRun.busy())
end

function MainScreen:updateBottomPanelButtons()
    if not menuInputBlocked() then return updateBottomPanelButtons(self) end
    local previous = self.overBottomPanelButton
    if previous then
        previous.fade:setFadeIn(false)
        self.overBottomPanelButton = nil
    end
end

local menuJoypadDown = MainScreen.onJoypadDown
local menuJoypadUp = MainScreen.onJoypadDirUp
local menuJoypadNext = MainScreen.onJoypadDirDown

function MainScreen:onJoypadDown(button, joypadData)
    if not menuInputBlocked() then return menuJoypadDown(self, button, joypadData) end
end

function MainScreen:onJoypadDirUp(joypadData)
    if not menuInputBlocked() then return menuJoypadUp(self, joypadData) end
end

function MainScreen:onJoypadDirDown(joypadData)
    if not menuInputBlocked() then return menuJoypadNext(self, joypadData) end
end

--- Knox's font for a menu item of this height (the game's when Knox's can't write the language).
local function menuFont(height)
    if not T.javaFonts then return UIFont.Large end
    return T.makeFont("title", math.max(14, math.min(44, height * 0.5)))
end

--- Is Knox's atlas of this font read? (They load in the background; the menu
--- shows nothing in the meantime rather than the game's font and then ours.)
local function loaded(font)
    return type(font) ~= "table" or knoxFontReady(font.style, font.size) == true
end

--- Knox's fonts are on their way: the language is theirs, the atlases not yet read.
local waitUntil = nil
local function fontsPending(...)
    if not T.on("menu") or not T.languageOk then return false end
    local pending = not T.javaFonts
    for _, font in ipairs({...}) do
        if not loaded(font) then pending = true end
    end
    if not pending then return false end
    -- (not for ever: an atlas that failed to load never gets ready, and the menu must stay usable)
    local now = getTimestampMs()
    waitUntil = waitUntil or (now + 15000)
    return now < waitUntil
end

-- Ask for the menu's atlases as early as possible, while the game still loads.
Events.OnGameBoot.Add(function()
    -- (and the news' pictures: read before they are shown)
    pcall(KnoxPinned.preload)
    pcall(function()
        if not T.on("menu") then return end
        T.refresh()
        if not T.languageOk then return end
        local c = T.cell
        local line = getTextManager():getFontHeight(UIFont.Large) + 16
        for _, f in ipairs({{"body", c * 0.31}, {"title", c * 0.42}, {"head", c * 0.36}, {"head", c * 0.29},
                {"head", c * 0.25}, {"title", math.max(14, math.min(44, line * 0.5))}}) do
            knoxFontReady(f[1], math.max(10, math.min(44, math.floor(f[2] + 0.5))))
        end
    end)
end)

-- The items step aside for the scene: they fade away a few seconds after the
-- mouse has left their side of the screen and come back when it returns.
local MENU_STAY, MENU_OUT, MENU_IN = 5000, 1.2, 0.25
local menuShow = {alpha = 1, last = 0, stamp = 0}

-- The items move (the author's wish, 2026-10-16; following the camera's turn
-- was tried first and didn't suit): when the menu comes up, or back after it
-- stepped aside, they come in from the left one after another; under the
-- mouse the sand plate unrolls from the left and the name slides a little right.
local CASCADE_STEP, CASCADE_MS, CASCADE_PX = 55, 300, 28   -- ms between items, ms each takes, px they come from
local HOVER_PX = 10                                        -- how far the name slides under the mouse

local function ease(t)
    t = math.max(0, math.min(1, t))
    return 1 - (1 - t) * (1 - t) * (1 - t)
end

local function menuAlpha(focused)
    local m = menuShow
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    if scene and scene.restAlpha ~= nil then
        if focused then scene.padActive = true end
        -- Scene alpha already covers the rows, including their text.
        if scene.restAlpha == 0 then m.inAt = nil
        elseif not m.inAt then m.inAt = getTimestampMs() end
        return 1
    end
    local now = getTimestampMs()
    if settingsOpen() or (KnoxMenuNewsReader and KnoxMenuNewsReader.instance) then
        -- The menu stays as it was while a modal window is open.
        local elapsed = now - m.stamp
        m.last = m.last + elapsed
        if m.inAt then m.inAt = m.inAt + elapsed end
        m.stamp = now
        return m.alpha
    end
    if now < m.stamp or now - m.stamp > 1000 then m.alpha, m.last, m.inAt = 1, now, now end
    if m.alpha <= 0 then m.inAt = nil end                                    -- (gone: comes in again next time)
    local dt = math.max(0, math.min(100, now - m.stamp)) / 1000
    if now ~= m.stamp then
        m.stamp = now
        local main = MainScreen.instance
        local panel = main and main.bottomPanel
        local inside = true
        if panel and T.cell then
            inside = getMouseX() < getCore():getScreenWidth() * 0.3 and getMouseY() > panel:getAbsoluteY() - T.cell
        end
        if inside then m.last = now end
        if now - m.last < MENU_STAY then
            if m.alpha <= 0 or not m.inAt then m.inAt = now end
            m.alpha = math.min(1, m.alpha + dt / MENU_IN)
        else
            m.alpha = math.max(0, m.alpha - dt / MENU_OUT)
        end
    end
    if focused then m.last = now end   -- chosen with a gamepad: stays
    return m.alpha
end

-- Mod Manager replaces only modsOption.prerender after MainScreen builds its rows.
-- Keep its collection warning, tooltip and fade update, but paint the row once.
local function skipModsDraw() end
local function rememberCollectionPulse(label, x, y, w, h, a, r, g, b)
    if r ~= g or g ~= b then
        label.knoxPulseA, label.knoxPulseR, label.knoxPulseG, label.knoxPulseB = a, r, g, b
    end
end

local function updateModsLabel(label)
    local rect, text = rawget(label, "drawRect"), rawget(label, "drawText")
    local centre, icon = rawget(label, "drawTextCentre"), rawget(label, "drawTextureScaled")
    label.knoxPulseA = nil
    label.drawRect, label.drawText = rememberCollectionPulse, skipModsDraw
    label.drawTextCentre, label.drawTextureScaled = skipModsDraw, skipModsDraw
    local ok, err = pcall(label.knoxModsRenderer, label)
    label.drawRect, label.drawText = rect, text
    label.drawTextCentre, label.drawTextureScaled = centre, icon
    if not ok then
        label.knoxModsRenderer = nil
        print("[Knox] Mod Manager label: " .. tostring(err))
    end
end

local function bindModsLabel(main)
    local label = main and not main.inGame and main.modsOption
    if not label or not label.fade or type(label.prerender) ~= "function" then return end
    local fn = label.prerender
    if fn == MainScreen.prerenderBottomPanelLabel or fn == label.knoxCheckedRenderer then return end
    label.knoxCheckedRenderer = fn
    local path = string.lower(string.gsub(getFilenameOfClosure(fn) or "", "\\", "/"))
    if string.match(path, "modmanager/optionscreens/mainscreen%.lua$") then
        label.knoxModsRenderer = fn
        label.prerender = MainScreen.prerenderBottomPanelLabel
    end
end

-- (assigned to every label of the menu when the main screen is built: this
-- file is loaded before that)
function MainScreen:prerenderBottomPanelLabel()
    local knoxMenu = T.on("menu")
    local modal = settingsOpen()
    local opacity = 1
    if modal then opacity = KnoxSettings.menuBehindAlpha and KnoxSettings.menuBehindAlpha() or 0 end
    if not knoxMenu then
        if opacity <= 0 then return end
        local render = self.knoxModsRenderer or vanillaLabel
        if opacity >= 1 then return render(self) end
        T.uiPartAlpha(opacity)
        render(self)
        T.uiPartAlpha(1)
        return
    end
    -- PZ Optimization writes a small line ("Version ...") under its item after
    -- this returns: taken over, so that it fades with the rest of the menu.
    if self.pzoptVersion then
        self.knoxSubline, self.pzoptVersion = self.pzoptVersion, nil
    end
    if self.knoxModsRenderer then updateModsLabel(self) else self.fade:update() end
    local ma = menuAlpha(not modal and self.joypadFocused) * opacity
    if ma <= 0 then return end
    T.ensure()
    local f = modal and 0 or self.fade:fraction()
    local big = self.font == UIFont.Large
    local text = self.translation or self.name or ""
    local w, h = self:getWidth(), self:getHeight()
    -- (by the game's own font, not the label: a mod's item may be taller than a line)
    local line = getTextManager():getFontHeight(UIFont.Large) + 16
    if fontsPending() then return end
    local font = big and menuFont(line) or T.fontTile
    if fontsPending(font) then return end
    if self.knoxSubline and self.pzoptRowHgt then
        local c = self.pzoptEnabled and 0.75 or 0.45
        self:drawText(self.knoxSubline, 0, self.pzoptRowHgt - 6, c, c, c, ma, UIFont.Small)
    end
    if big then text = T.upper(text) end
    local pad = T.pad
    -- coming in: one after another, top to bottom, from a little to the left
    local dx = 0
    local inAt = menuShow.inAt
    if inAt and (not T.animOn or T.animOn("anim.news")) then
        local order = math.floor(self:getY() / math.max(1, line) + 0.5)
        local k = ease((getTimestampMs() - inAt - order * CASCADE_STEP) / CASCADE_MS)
        dx = -math.floor(CASCADE_PX * (1 - k) + 0.5)
        ma = ma * k
        if ma <= 0 then return end
    end
    if self.knoxPulseA then
        self:drawRect(-pad + dx, 3, w + pad * 2, math.min(h, line) - 6, self.knoxPulseA * ma,
            self.knoxPulseR, self.knoxPulseG, self.knoxPulseB)
    end
    local off = (self.r or 1) < 0.9           -- the game greys an item out by its color
    local base = off and T.color.dim or (big and T.color.bright or T.color.dim)
    local r, g, b = base.r, base.g, base.b
    local fe = ease(f)
    if big and f > 0 then
        local a, ink = T.color.accent, T.color.ink
        local ph = math.min(h, line) - 6
        -- the plate unrolls from the left
        local pw = math.floor((w + pad * 2) * fe + 0.5)
        self:drawRect(-pad + dx, 3, pw, ph, f * ma, a.r, a.g, a.b)
        self:drawRect(-pad + dx, 3, 4, ph, f * ma, ink.r, ink.g, ink.b)
        -- (the winter bar's menu: its edge cracks with the cold under the mouse)
        local main = MainScreen.instance
        T.frost(self, -pad + dx, 3, w + pad * 2, ph, main ~= nil and main.overBottomPanelButton == self, f * ma, true)
        r, g, b = r + (ink.r - r) * f, g + (ink.g - g) * f, b + (ink.b - b) * f
    end
    local y = math.floor((math.min(h, line) - T.fontH(font)) / 2)
    if not big then y = math.floor((h - T.fontH(font)) / 2) end
    local tx = pad / 2 + dx + (big and math.floor(HOVER_PX * fe + 0.5) or 0)
    if f < 0.5 then T.drawText(self, text, tx + 1, y + 1, 0, 0, 0, 0.7 * (1 - f * 2) * ma, font) end   -- over the scene
    T.drawText(self, text, tx, y, r, g, b, ma, font)
    if self.joypadFocused and self.joypadTexture then
        self:drawTextureScaled(self.joypadTexture, -32 - 10, h / 2 - 16, 32, 32, ma, 1, 1, 1)
    end
end

-- News: data ------------------------------------------------------------------

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

local MARK = {["+"] = "good", ["*"] = "accent", ["-"] = "dim", ["!"] = "bad"}
local TAG_COLOR = {update = "accent", news = "good", plans = "dim"}

local function tagColor(tag)
    if string.lower(tag or "") == "tech" then return KnoxNews.TECH_COLOR end
    return T.color[TAG_COLOR[string.lower(tag or "")] or "good"]
end

--- The language of the news file read (news_ru.txt: "ru"), for the pictures of a kind.
local function newsLang()
    return string.match(getText("IGUI_Knox_NewsFile"), "news_(%a+)%.txt") or "en"
end

local function tagText(tag)
    return getTextOrNull("IGUI_Knox_NewsTag_" .. string.lower(tag or "")) or tag or ""
end

-- (only once read: T.readyTex - not the game's red-white squares, the author 2026-10-25)
local function newsTexture(file, stock)
    local tex = file and T.readyTex("media/knox/news/" .. file) or nil
    return tex or T.readyTex("media/ui/knoxmenu/" .. stock)
end

--- What a card and the opened post need besides the body: the first
--- paragraph (the card's second line) and the post's own pictures.
local function prepare(post)
    if post.menuReady then return end
    post.menuReady = true
    for _, line in ipairs(post.body) do
        local s = trim(line)
        local banner = string.match(s, "^@banner%s+(.+)$")
        local art = string.match(s, "^@art%s+(.+)$")
        -- @frame #rrggbb: the card's frame in a colour of its own (0.9.8: green, for the skins)
        local frame = string.match(s, "^@frame%s+#(%x%x%x%x%x%x)")
        -- @lead text: the card's second line when it is not the first paragraph (the pinned post)
        local leadLine = string.match(s, "^@lead%s+(.+)$")
        if string.match(s, "^@film%s+") then
            post.inlineFilms = true
        elseif leadLine then
            post.leadLine = trim(leadLine)
        elseif string.match(s, "^@pinstyle") then
            -- every post from now on (the author, 2026-11-05): the head of the pinned one, Boosty under it
            post.pinstyle = true
        elseif frame then
            post.frameColor = {r = tonumber(frame:sub(1, 2), 16) / 255, g = tonumber(frame:sub(3, 4), 16) / 255,
                               b = tonumber(frame:sub(5, 6), 16) / 255}
        elseif banner then
            post.bannerFile = trim(banner)
        elseif string.match(s, "^@back%s+(%a+)") then
            -- "@back power": a drawn backdrop of the post (KnoxNewsBack), lit by its generators
            post.back = string.match(s, "^@back%s+(%a+)")
        elseif art and trim(art) == "gen" then
            -- "@art gen": the post's generator itself in the frame, drawn by its window -
            -- sharp on any screen (a picture of it was soft, the author 2026-10-22)
            post.artGen = true
        elseif art and trim(art) == "vp" then
            -- "@art vp": the crosshair panel itself in the frame, live (KnoxCrosshairDemo, 2026-10-25)
            post.artVp = true
        elseif art and trim(art) == "thanks" then
            -- "@art thanks": the pinned post's coin and "thank you" in the frame (the author, 2026-11-05)
            post.artThanks = true
        elseif art and string.match(art, "^postcards%s+") then
            local album = {greeting = trim(string.sub(art, 10))}
            local heading = post.title
            for _, item in ipairs(post.body) do
                heading = string.match(item, "^##%s+(.+)$") or heading
                local shot = string.match(item, "^@%s+(.+%.png)$")
                if shot then
                    table.insert(album, {path = "media/knox/news/" .. trim(shot), caption = trim(heading)})
                end
            end
            if #album > 0 then post.album = album end
        elseif art then
            post.artFile = trim(art)
        elseif not post.lead and s ~= "" and not MARK[string.sub(s, 1, 1)] and string.sub(s, 1, 1) ~= "#"
                and string.sub(s, 1, 1) ~= "@" then
            post.lead = s
        end
    end
    post.lead = post.leadLine or post.lead or ""
    -- the pinned post (the roadmap and Boosty, 2026-10-25): gold, the camp on its card
    if KnoxNews.isPinned(post) or post.roadmap then
        post.pinned = KnoxNews.isPinned(post)
        post.frameColor = post.frameColor or KnoxNews.PINNED_COLOR
    end
    -- a technical update: its kind's frame and pictures, unless it brings its own
    -- (tools\make_news_tech.ps1: one banner, a picture per language)
    if string.lower(post.tag or "") == "tech" then
        post.frameColor = post.frameColor or KnoxNews.TECH_COLOR
        post.bannerFile = post.bannerFile or "tech_banner.png"
        post.artFile = post.artFile or ("tech_art_" .. newsLang() .. ".png")
    end
end

local function posts()
    if not KnoxNews.posts then KnoxNews.load() end
    return KnoxNews.posts or {}
end

--- A post's body as blocks for the reader: paragraphs, headings, list items, pictures.
local function layout(post, width, greeting)
    local blocks, para = {}, {}
    local dashes = 0
    local function flush()
        if #para > 0 then
            table.insert(blocks, {kind = "text", lines = T.wrap(table.concat(para, " "), T.fontText, width)})
            para = {}
        end
    end
    for _, line in ipairs(post.body) do
        local s = line == "@greeting" and greeting or trim(line)
        local mark = string.sub(s, 1, 1)
        if s == "" then
            flush()
        elseif string.sub(s, 1, 2) == "##" then
            flush()
            -- (every heading on its plate - not only one that opens a picture: the author,
            -- 2026-10-22, "frame these headings too")
            table.insert(blocks, {kind = "heading", text = trim(string.sub(s, 3)), framed = true})
        elseif MARK[mark] and string.sub(s, 2, 2) == " " then
            flush()
            local indent = math.floor(T.fontH(T.fontText) * 0.9)
            -- ("changed" in the post's own colour: the whole post keeps its palette -
            -- a technical update's steel blue, the author 2026-10-22)
            local color = (mark == "*" and post.frameColor) or T.color[MARK[mark]]
            table.insert(blocks, {kind = "item", color = color, indent = indent,
                copy = post.greetings and trim(string.sub(s, 2)), notice = mark == "!",
                lines = T.wrap(trim(string.sub(s, 2)), T.fontText, width - indent)})
        elseif mark == "@" then
            flush()
            local film = string.match(s, "^@film%s+([a-z]+)$")
            if film then
                local tex = KnoxNews.filmPoster(film)
                if tex then table.insert(blocks, {kind = "image", tex = tex, film = film}) end
            elseif string.match(s, "^@dash") then
                -- the car's dashboard itself, live: "@dash sedan" / "@dash pickup hot"
                -- (KnoxDashboard.newsDemo); a section opened by it, as by a picture
                local body, hot = string.match(s, "^@dash%s*(%a*)%s*(%a*)")
                dashes = dashes + 1
                local last = blocks[#blocks]
                if last and last.kind == "heading" then last.framed = true end
                table.insert(blocks, {kind = "dash", body = body, hot = hot == "hot", key = dashes})
            elseif string.match(s, "^@gen") then
                -- the generator's window itself, live: "@gen" / "@gen worn"
                -- (KnoxGeneratorWindow.newsDemo); a section opened by it, as by a picture
                dashes = dashes + 1
                local last = blocks[#blocks]
                if last and last.kind == "heading" then last.framed = true end
                table.insert(blocks, {kind = "gen", worn = string.match(s, "^@gen%s+worn") ~= nil, key = dashes})
            elseif string.match(s, "^@vp") then
                -- the crosshair panel itself, live: "@vp" (a cupboard) / "@vp fridge"
                -- (KnoxCrosshairDemo); a section opened by it, as by a picture
                dashes = dashes + 1
                local last = blocks[#blocks]
                if last and last.kind == "heading" then last.framed = true end
                table.insert(blocks, {kind = "vp", place = string.match(s, "^@vp%s*(%a*)"), key = dashes})
            elseif string.match(s, "^@open%s+settings") then
                -- a button that opens Knox's settings window itself, over the post (2026-10-25)
                table.insert(blocks, {kind = "open", what = "settings", text = getText("IGUI_Knox_NewsOpenSettings"), rect = {0, 0, 0, 0}})
            elseif string.match(s, "^@boosty") then
                -- the support plate in the post's colour (KnoxPinned.drawSupport)
                table.insert(blocks, {kind = "boosty"})
            elseif string.match(s, "^@inv") then
                -- Knox's inventory itself, live (KnoxNewsLive); a section opened by it, as by a picture
                local last = blocks[#blocks]
                if last and last.kind == "heading" then last.framed = true end
                table.insert(blocks, {kind = "inv"})
            elseif string.match(s, "^@free") or string.match(s, "^@parts") then
                -- update 12's live grids (KnoxNewsLive.hostBlock): "@free" - a backpack with no
                -- limit and the floor, "@parts" - guns with their parts; a section opened by them
                local last = blocks[#blocks]
                if last and last.kind == "heading" then last.framed = true end
                table.insert(blocks, {kind = "live", world = string.match(s, "^@(%a+)")})
            elseif string.match(s, "^@rmenu") then
                -- the menu on R itself: held, it comes up here (KnoxNewsLive)
                table.insert(blocks, {kind = "rmenu"})
            elseif string.match(s, "^@menu%s") then
                -- a line that speaks of what only this reader has: the list in the game has no live blocks
                table.insert(para, trim(string.sub(s, 6)))
            elseif post.album and string.match(s, "^@%s+.+%.png$") then
                -- Printed in the album beside this column.
            elseif not string.match(s, "^@banner") and not string.match(s, "^@art") and not string.match(s, "^@frame")
                    and not string.match(s, "^@pinstyle") and not string.match(s, "^@back") and not string.match(s, "^@lead") then
                local tex = getTexture("media/knox/news/" .. trim(string.sub(s, 2)))
                if tex then
                    -- a section opened by a picture: its heading gets a frame
                    local last = blocks[#blocks]
                    if last and last.kind == "heading" then last.framed = true end
                    table.insert(blocks, {kind = "image", tex = tex})
                end
            end
        else
            table.insert(para, s)
        end
    end
    flush()
    if post.greetings then return KnoxNews.formatIssue(blocks, width) end
    return blocks
end

local function tagPlate(ui, x, y, text, color)
    local f = T.fontTile
    text = T.upper(text)
    local w, h = T.measure(f, text) + 10, T.fontH(f) + 4
    T.rect(ui, x, y, w, h, color)
    T.text(ui, text, x + 5, y + 2, T.color.ink, f)
    return w
end

--- The pinned card's plate: a pin turned 45 degrees, then PINNED (the mockup's .tag with its svg).
local function pinPlate(ui, x, y, text, color)
    local f = T.fontTile
    text = T.upper(text)
    local h = T.fontH(f) + 4
    local ps = math.floor(9 * T.cell / 48 + 0.5)
    local w = 5 + ps + 4 + T.measure(f, text) + 5
    T.rect(ui, x, y, w, h, color)
    KnoxPinned.pin(ui, x + 5, y + math.floor((h - ps) / 2), ps, T.color.ink)
    T.text(ui, text, x + 5 + ps + 4, y + 2, T.color.ink, f)
    return w
end

--- A news card: the banner, the post's kind, its title and first line.
local function drawCard(ui, post, x, y, w, h, hot)
    prepare(post)
    local pad = T.pad
    T.rect(ui, x, y, w, h, T.color.window)
    local tex = post.roadmap and KnoxPinned.banner() or newsTexture(post.bannerFile, "news_banner.png")
    if tex then
        -- fills the card keeping its shape; what does not fit is cut on the left, under the text
        local tw, th = tex:getWidth(), tex:getHeight()
        local k = math.max(w / math.max(1, tw), h / math.max(1, th))
        local dw, dh = tw * k, th * k
        ui:setStencilRect(x, y, w, h)
        ui:drawTextureScaled(tex, x + w - dw, y + (h - dh) / 2, dw, dh, hot and 1 or 0.88, 1, 1, 1)
        if post.album then
            -- Shade the card title without baking language-specific artwork.
            ui:drawRect(x, y, w, h, .34, .018, .05, .047)
        end
        ui:clearStencilRect()
    end
    -- sand all round, lighter under the mouse, as thick as the strip on its left
    -- once was on every side (2 px elsewhere looked uneven - asked 2026-10-14);
    -- on whole pixels, so that no side comes out thinner while the card moves
    local fx, fy, fw, fh = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
    local fc = hot and T.color.bright or (post.frameColor or T.color.accent)
    local t = 4
    T.rect(ui, fx, fy, fw, t, fc)
    T.rect(ui, fx, fy + fh - t, fw, t, fc)
    T.rect(ui, fx, fy + t, t, fh - t * 2, fc)
    T.rect(ui, fx + fw - t, fy + t, t, fh - t * 2, fc)
    -- the pinned card: a soft slanted light passes over it every 7 s, its frame catching it
    if post.pinned then KnoxPinned.cardShine(ui, fx, fy, fw, fh) end
    local cx, cy = x + pad + 4, y + pad
    -- (the kind's plate in the post's own colour when it has one: @frame)
    if post.pinned then
        cx = cx + pinPlate(ui, cx, cy, tagText(post.tag), post.frameColor) + 6
    elseif post.tag ~= "" then cx = cx + tagPlate(ui, cx, cy, tagText(post.tag), post.frameColor or tagColor(post.tag)) + 6 end
    if not KnoxNews.isSeen(post) then tagPlate(ui, cx, cy, getText("IGUI_Knox_NewsNew"), T.color.ok) end
    cx = x + pad + 4
    cy = cy + T.fontH(T.fontTile) + 4 + math.floor(pad / 2)
    local textW = w - pad * 2 - 4
    -- a line too long for the card slides to its end and back, as the radio
    -- card's (T.marquee; the author, 2026-10-22: not cut with "...")
    post.titleSt, post.leadSt = post.titleSt or {}, post.leadSt or {}
    T.marquee(ui, post.titleSt, post.title, cx + 1, cy + 1, textW, T.color.ink, T.fontHeader, 0.8)
    T.marquee(ui, post.titleSt, post.title, cx, cy, textW, T.color.bright, T.fontHeader)
    cy = cy + T.fontH(T.fontHeader) + 2
    T.marquee(ui, post.leadSt, post.lead, cx, cy, textW, post.frameColor or T.color.accent, T.fontTile)
end

--- A card is as high as its three lines and the air around them need.
local function cardSize()
    local pad = T.pad
    local h = pad + T.fontH(T.fontTile) + 4 + math.floor(pad / 2) + T.fontH(T.fontHeader) + 2
        + T.fontH(T.fontTile) + pad + math.floor(pad / 2)
    return math.floor(T.cell * 7.6), h
end

-- News: the opened post -------------------------------------------------------

KnoxMenuNewsReader = ISPanel:derive("KnoxMenuNewsReader")
local R = KnoxMenuNewsReader

function R:new(post)
    local o = ISPanel:new(0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.wantMouseEvents = true
    o.post = post
    o.scroll = 0
    o.scrollMax = 0
    o.escDown = true
    return o
end

--- Open `post`. `back`: the pinned post it was opened from, {post, pin, scroll} - leaving
--- this one goes back there, its roadmap as it was left (the author, 2026-10-25). `fade`:
--- its panels come up out of their colour (the second half of R:switch).
function R.open(post, back, fade)
    R.close()
    T.ensure()
    local o = R:new(post)
    o:initialise()
    o:instantiate()
    o.back = back
    o.fadeInAt = fade and T.animOn("anim.news") and getTimestampMs() or nil
    -- the pinned post: its roadmap's state for this opening (a card opens its update's own
    -- post here, as the news list does - the next frame, not in the middle of this one's
    -- drawing; the author 2026-10-25); back from that post: the same state, scrolled as it was
    if back and back.post == post then
        o.pin, o.scroll, o.back = back.pin, back.scroll, nil
    elseif post.roadmap then
        local st = {}
        st.road = KnoxRoadmap.new(post)
        st.road.onOpen = function(row)
            st.openPost = KnoxNews.byTitle(row.src.link)
        end
        o.pin = st
    end
    o:addToUIManager()
    o:setAlwaysOnTop(true)
    R.instance = o
    KnoxNews.markSeen(post)
    getSoundManager():playUISound("UISelectListItem")
end

function R.close()
    local o = R.instance
    if not o then return end
    R.instance = nil
    o:removeFromUIManager()
end

--- From this post to another without a cut: its panels sink into their colour, then the
--- other's come up out of it - the backdrop and frames stay (closed and opened at once,
--- the menu showed through for a frame - "it cuts the eye", the author 2026-10-25). Done
--- at the end of render (R.switchDue), never in the middle of a frame's drawing.
local SWITCH_OUT, SWITCH_IN = 120, 180
function R:switch(post, back)
    if self.switchTo then return end
    self.switchTo = {post = post, back = back}
    self.switchAt = T.animOn("anim.news") and getTimestampMs() or 0
end

--- Esc, a click past the post, its hint: a post opened from the roadmap goes back to it,
--- any other closes.
function R.leave()
    local o = R.instance
    if o and o.back then
        o:switch(o.back.post, o.back)
    else
        R.close()
    end
end

--- Over the panels (inside their frames), their colour: `k` 0..1.
local function veilOver(ui, r, k)
    if r then T.rect(ui, r[1] + 2, r[2] + 2, r[3] - 4, r[4] - 4, T.color.window, k) end
end
function R:veil(k)
    if k <= 0.003 then return end
    k = math.min(1, k)
    veilOver(self, self.panel, k)
    veilOver(self, self.artRect, k)
end

function R:prerender()
    local W, H = self:getWidth(), self:getHeight()
    local pad, cell = T.pad, T.cell
    local post = self.post
    prepare(post)
    local mx, my = self:getMouseX(), self:getMouseY()

    -- Esc closes (the key is watched here: the menu under this takes no part)
    local esc = isKeyDown(Keyboard.KEY_ESCAPE) == true
    if esc and not self.escDown and not (KnoxNewsLive and KnoxNewsLive.onEsc()) then
        R.leave()
        -- (closed: nothing more to draw; on its way back to the roadmap: drawn on)
        if R.instance ~= self then return end
    end
    self.escDown = esc
    -- a roadmap card clicked: its update's post in place of the pinned one
    if self.pin and self.pin.openPost then
        local p = self.pin.openPost
        self.pin.openPost = nil
        self:switch(p, {post = post, pin = self.pin, scroll = self.scroll})
    end

    self:drawRect(0, 0, W, H, 0.88, 0.02, 0.022, 0.022)
    -- a drawn backdrop ("@back power", KnoxNewsBack): lit while a generator of the post runs
    local backLit, backC = 0, post.frameColor or T.color.accent
    if post.back and KnoxNewsBack then
        local on = false
        for _, d in pairs(self.knoxGenDemos or {}) do
            if d.demo and d.demo.g.on and d:getIsVisible() then on = true end
        end
        -- ("@back aim": lit while a crosshair panel of the post finds or takes things)
        for _, d in pairs(self.knoxVpDemos or {}) do
            if d:getIsVisible() and d:busy() then on = true end
        end
        -- ("@back gear": lit while the post's live grids are used - update 12)
        if not on and KnoxNewsLive and KnoxNewsLive.busy and KnoxNewsLive.busy() then on = true end
        self.backSt = self.backSt or {}
        backLit = KnoxNewsBack.litFor(self.backSt, on, getTimestampMs(), post.back)
        KnoxNewsBack.grid(self, 0, 0, W, H, backC, backLit, 0.45)
    end

    -- the post's card on top
    local cw, ch = cardSize()
    -- The film issue already has its title and date in the fixed masthead.
    if not post.greetings then drawCard(self, post, math.floor((W - cw) / 2), pad * 2, cw, ch, false) end

    local top = post.greetings and pad * 3 or pad * 4 + ch
    local bottom = H - math.floor(cell * 1.5)
    local side = math.floor(W * 0.05)
    local gap = pad * 2
    local artW = math.floor((W - side * 2 - gap) * 0.385)
    local textPanelW = W - side * 2 - gap - artW
    local panelH = bottom - top

    -- the picture on the right, whole in its frame: the frame is tall on a 16:9
    -- screen and nearly square on a wide one, and a picture filling it lost its
    -- top and bottom there (seen 2026-10-14 at 3440x1440). Pictures are drawn
    -- on the frame's own color, so the strips left over don't show.
    local ax, ay = side + textPanelW + gap, top
    if post.inlineFilms then
        textPanelW = math.min(W - 2 * side, cell * 16 + pad * 8)
        side = math.floor((W - textPanelW) / 2)
    else
        T.rect(self, ax, ay, artW, panelH, T.color.cell)
        if post.back and KnoxNewsBack then KnoxNewsBack.grid(self, ax, ay, artW, panelH, backC, backLit, 1) end
        local art = not self.pin and not post.album and not post.artGen and not post.artVp and not post.artThanks and newsTexture(post.artFile, "news_art.png") or nil
        if self.pin then
            -- the pinned post: Knox's coin turning in the light, "thank you" under it
            KnoxPinned.drawRight(self, ax, ay, artW, panelH)
        elseif post.album then
            KnoxNewsBack.drawAlbum(self, post.album, ax, ay, artW, panelH, mx, my)
        elseif post.artThanks then
            -- the same in the winter post's Ice (its own colours whatever skin the menu wears)
            KnoxPinned.drawRight(self, ax, ay, artW, panelH, post.back == "blizzard" and KnoxPinned.ICE or nil)
        elseif post.artGen and KnoxGeneratorWindow and KnoxGeneratorWindow.newsDemo then
            -- the generator itself in the middle of the frame, standing (live: started, it
            -- lights the post's backdrop up - the author, 2026-10-22)
            local d = KnoxGeneratorWindow.newsDemo(self, "art", false, false)
            local dw, dh = d:demoSize(artW - pad * 4)
            self.artView = self.artView or {0, 0, 0, 0}
            local v = self.artView
            v[1], v[2], v[3], v[4] = ax, ay, artW, panelH
            d:hostAt(self, ax + math.floor((artW - dw) / 2), ay + math.floor((panelH - dh) / 2), v)
        elseif post.artVp and KnoxCrosshair and KnoxCrosshair.newsDemo then
            -- the crosshair panel in the middle of the frame (live: the fridge and its freezer)
            local d = KnoxCrosshair.newsDemo(self, "art", "fridge")
            local dw, dh = d:demoSize(artW - pad * 4)
            self.artView = self.artView or {0, 0, 0, 0}
            local v = self.artView
            v[1], v[2], v[3], v[4] = ax, ay, artW, panelH
            d:hostAt(self, ax + math.floor((artW - dw) / 2), ay + math.floor((panelH - dh) / 2), v)
        elseif art then
            local tw, th = art:getWidth(), art:getHeight()
            local k = math.min(artW / math.max(1, tw), panelH / math.max(1, th))
            local dw, dh = tw * k, th * k
            self:setStencilRect(ax, ay, artW, panelH)
            self:drawTextureScaled(art, ax + (artW - dw) / 2, ay + (panelH - dh) / 2, dw, dh, 1, 1, 1, 1)
            self:clearStencilRect()
        end
        T.tileFrame(self, ax, ay, artW, panelH, T.color.tileFrame)

    end

    -- the text on the left
    local px, pw = side, textPanelW
    local pc = post.frameColor or T.color.accent
    local viewTop, viewH, contentH
    if self.pin then
        -- the pinned post: its head, the night road, the support block, the roadmap (KnoxPinned)
        self.artRect = self.artRect or {0, 0, 0, 0}
        self.artRect[1], self.artRect[2], self.artRect[3], self.artRect[4] = ax, ay, artW, panelH
        contentH = KnoxPinned.drawLeft(self, post, self.pin, px, top, pw, panelH, self.scroll)
        viewTop, viewH = self.view[2], self.view[4]
        T.tileFrame(self, px, top, pw, panelH, T.color.tileFrame)
    else
        T.rect(self, px, top, pw, panelH, T.color.window, 0.97)
        if post.greetings then KnoxNews.issueWash(self, px, top, pw, panelH, 1) end
        self.backGrid = nil
        if post.back and KnoxNewsBack then
            self:setStencilRect(px, top, pw, panelH)
            KnoxNewsBack.draw(self, post.back, px, top, pw, panelH, backC, backLit)
            self.backGrid = {backC, backLit, post.back}
            self:clearStencilRect()
        end
        T.tileFrame(self, px, top, pw, panelH, T.color.tileFrame)
        self.panel = {px, top, pw, panelH}
        self.artRect = not post.inlineFilms and {ax, ay, artW, panelH} or nil
        local centre = px + math.floor(pw / 2)
        local textW = math.min(pw - pad * 8, cell * 20)
        local titleFont = T.javaFonts and T.makeFont("title", math.min(44, cell * 0.72)) or UIFont.Large
        local greeting = KnoxNews.greeting(post)
        if self.blocksW ~= textW or greeting ~= self.greeting then
            self.greeting = greeting
            self.blocks = layout(post, textW, greeting)
            self.blocksW = textW
            self.titleLines = T.wrap(T.upper(post.title), titleFont, pw - pad * 6)
        end
        -- the head (title, tag, date) on a band of its own over the whole panel, a line of the
        -- post's colour under it: a thin grey line alone did not part it from the post (the
        -- author, 2026-10-22)
        pc = post.frameColor or T.color.accent
        local meta = self.metaLine
        if not meta then
            meta = tagText(post.tag)
            if post.version ~= "" then meta = meta .. " " .. post.version end
            if post.date ~= "" then meta = meta .. "  " .. DOT .. "  " .. post.date end
            self.metaLine = meta
        end
        local y
        if post.pinstyle then
            -- the pinned post's head in this post's colour (KnoxPinned.drawHead)
            self.headTitle = self.headTitle or T.upper(post.title)
            self.headMeta = self.headMeta or T.upper(meta)
            KnoxPinned.drawHead(self, self.headTitle, self.headMeta, pc, px + 2, top + 2, pw - 4, getTimestampMs() / 1000, post.greetings and KnoxNews.issueHeader or nil)
            y = top + 2 + math.floor(144 * cell / 48)
        else
            local headH = pad * 2 + #self.titleLines * T.fontH(titleFont) + math.floor(pad / 2) + T.fontH(T.fontTab) + pad + math.floor(pad / 2)
            T.rect(self, px + 2, top + 2, pw - 4, headH - 2, T.color.header)
            T.rect(self, px + 2, top + headH, pw - 4, 4, pc)   -- (2 px read thin: the author, 2026-10-22)
            y = top + pad * 2
            for _, l in ipairs(self.titleLines) do
                T.textCentre(self, l, centre, y, T.color.bright, titleFont)
                y = y + T.fontH(titleFont)
            end
            y = y + math.floor(pad / 2)
            -- (a post with a colour of its own - @frame - has it here too: the line under the
            -- head, its headings, its pictures' frames, the scroll bar)
            T.textCentre(self, meta, centre, y, pc, T.fontTab)
            y = top + headH + 4 + pad
        end

        -- the body scrolls under the title
        viewTop, viewH = y, top + panelH - pad - y
        self.view = {px, viewTop, pw, viewH}
        -- (T.clip: the support plate's button clips itself and comes back to this one)
        T.clip(self, px, viewTop, pw, viewH)
        local lh = T.fontH(T.fontText) + 5
        local colX = centre - math.floor(textW / 2)
        y = viewTop - self.scroll + pad
        local first = true
        for _, b in ipairs(self.blocks) do
            if b.issue then
                y = KnoxNews.drawIssueBlock(self, b, colX, y, viewTop, viewTop+viewH, pc)
            elseif b.kind == "text" then
                for _, l in ipairs(b.lines) do
                    if y > viewTop - lh and y < viewTop + viewH then
                        T.textCentre(self, l, centre, y, first and T.color.bright or T.color.text, T.fontText)
                    end
                    y = y + lh
                end
                y = y + math.floor(lh * 0.8)
                -- (in the pinned style the whole intro before the first heading is bright)
                if not post.pinstyle then first = false end
            elseif b.kind == "heading" then
                y = y + math.floor(lh * 0.8)
                if b.framed then y = y + math.floor(pad / 2) end
                if y > viewTop - lh * 3 and y < viewTop + viewH then
                    if b.framed then
                        local fw = T.measure(T.fontHeader, b.text) + pad * 4
                        T.rect(self, centre - math.floor(fw / 2), y - math.floor(pad / 2), fw,
                            T.fontH(T.fontHeader) + pad, pc)
                    end
                    T.textCentre(self, b.text, centre, y, b.framed and T.color.ink or (post.frameColor or T.color.bright), T.fontHeader)
                end
                y = y + T.fontH(T.fontHeader) + math.floor(lh * 0.7)
                if b.framed then y = y + math.floor(pad / 2) end
                first = false
            elseif b.kind == "item" then
                local d = math.max(6, math.floor(T.fontH(T.fontText) / 3))
                if y > viewTop - lh and y < viewTop + viewH then
                    T.rect(self, colX + 2, y + math.floor((T.fontH(T.fontText) - d) / 2) + 1, d, d, b.color)
                end
                for _, l in ipairs(b.lines) do
                    if y > viewTop - lh and y < viewTop + viewH then
                        KnoxNews.drawMarked(self, l, colX + b.indent, y, T.color.text, T.fontText)
                    end
                    y = y + lh
                end
                y = y + 3
            elseif b.kind == "image" then
                local tw, th = b.tex:getWidth(), b.tex:getHeight()
                local w = math.min(textW, tw)
                local h = math.floor(th * w / math.max(1, tw))
                local ix = centre - math.floor(w / 2)
                y = y + math.floor(lh * 0.4)
                if y + h > viewTop and y < viewTop + viewH and b.tex:isReady() then
                    if b.film and knoxNewsFilm and T.animOn() then knoxNewsFilm(b.film, b.tex) end
                    self:drawTextureScaled(b.tex, ix, y, w, h, 1, 1, 1, 1)
                end
                T.tileFrame(self, ix - 2, y - 2, w + 4, h + 4, pc)
                y = y + h + pad + math.floor(lh * 0.4)
            elseif b.kind == "dash" and KnoxDashboard and KnoxDashboard.newsDemo then
                -- the live dashboard: the panel itself on a pretend car, in the view only
                local d = KnoxDashboard.newsDemo(self, b.key, b.body, b.hot)
                local w, h = d:demoSize(textW)
                local ix = centre - math.floor(w / 2)
                y = y + math.floor(lh * 0.4)
                d:hostAt(self, ix, y, self.view)
                y = y + h + pad + math.floor(lh * 0.4)
            elseif b.kind == "gen" and KnoxGeneratorWindow and KnoxGeneratorWindow.newsDemo then
                -- the live generator: its window itself on a pretend generator, in the view only
                local d = KnoxGeneratorWindow.newsDemo(self, b.key, b.worn)
                local w, h = d:demoSize(textW)
                local ix = centre - math.floor(w / 2)
                y = y + math.floor(lh * 0.4)
                d:hostAt(self, ix, y, self.view)
                y = y + h + pad + math.floor(lh * 0.4)
            elseif b.kind == "open" then
                -- a button of the post (it opens a window of the mod itself)
                local r = b.rect
                local bh = math.floor(cell * 0.7)
                r[1], r[2], r[3], r[4] = centre - math.floor((T.buttonW(b.text) + pad * 2) / 2), y + math.floor(lh * 0.4), T.buttonW(b.text) + pad * 2, bh
                b.shown = r[2] + bh > viewTop and r[2] < viewTop + viewH
                if b.shown then
                    openOpts.hover = T.inRect(self:getMouseX(), self:getMouseY(), r)
                    T.button(self, r, b.text, openOpts)
                end
                y = r[2] + bh + pad + math.floor(lh * 0.4)
            elseif b.kind == "boosty" then
                -- Boosty right under the head, as on the pinned post, in this post's colours
                local s = cell / 48
                local st = self.support
                if not st then
                    st = {color = pc, hotColor = T.mix(pc, T.color.bright, 0.35), shine = T.mix(pc, T.color.bright, 0.7),
                          logo = (post.back == "blizzard" or post.back == "christmas" or post.album) and "logo_clean_128_winter" or nil}
                    self.support = st
                end
                st.clip = self.view
                st.inView = self:isMouseOver() and T.inRect(mx, my, self.view)
                local colW = post.greetings and textW or math.min(720 * s, pw - 4 - 40 * s)
                y = y + 6 * s
                y = y + KnoxPinned.drawSupport(self, st, post.greetings and colX or math.floor(px + (pw - colW) / 2), y, colW, s, mx, my, getTimestampMs()) + 20 * s
            elseif b.kind == "inv" and KnoxNewsLive and not KnoxNewsLive.broken then
                -- the live inventory: the real grid on real things, in the view only
                local w, h = KnoxNewsLive.gridSize()
                y = y + math.floor(lh * 0.4)
                KnoxNewsLive.hostGrid(self, centre - math.floor(w / 2), y, self.view)
                y = y + h + pad + math.floor(lh * 0.4)
            elseif b.kind == "live" and KnoxNewsLive and KnoxNewsLive.hostBlock and not KnoxNewsLive.broken then
                -- update 12's live grids: the real grids on real things, in the view only
                y = y + math.floor(lh * 0.4)
                y = y + KnoxNewsLive.hostBlock(self, b.world, centre, y, self.view) + pad + math.floor(lh * 0.4)
            elseif b.kind == "rmenu" and KnoxNewsLive and not KnoxNewsLive.broken then
                -- where the menu on R comes up while its key is held
                y = y + math.floor(lh * 0.4)
                y = y + KnoxNewsLive.drawRBlock(self, centre, y, self.view, pc) + pad + math.floor(lh * 0.4)
            elseif b.kind == "vp" and KnoxCrosshair and KnoxCrosshair.newsDemo then
                -- the live crosshair panel: the panel itself on a pretend cupboard, in the view only
                local d = KnoxCrosshair.newsDemo(self, b.key, b.place)
                local w, h = d:demoSize(textW)
                local ix = centre - math.floor(w / 2)
                y = y + math.floor(lh * 0.4)
                d:hostAt(self, ix, y, self.view)
                y = y + h + pad + math.floor(lh * 0.4)
            end
        end
        T.unclip(self)
        if post.greetings then KnoxNews.playIssue(self) end
        contentH = y + self.scroll - viewTop + pad
    end
    self.scrollMax = math.max(0, contentH - viewH)
    if self.scroll > self.scrollMax then self.scroll = self.scrollMax end
    self.bar = nil
    if contentH > viewH then
        local barH = math.max(cell, math.floor(viewH * viewH / contentH))
        -- the scroll bar is taken by the mouse: its knob dragged, a click on its
        -- track brings the knob there (it didn't move by the mouse: 2026-10-15)
        local drag = self.barDrag
        if drag and not isMouseButtonDown(0) then
            drag = nil
            self.barDrag = nil
        end
        if drag then
            local f = (my - drag.grab - viewTop) / math.max(1, viewH - barH)
            self.scroll = KnoxNews.issueScroll(self, self.scroll, math.max(0, math.min(self.scrollMax, f * self.scrollMax)))
        end
        local barY = viewTop + math.floor(self.scroll / self.scrollMax * (viewH - barH))
        -- (a wider strip than the thin line takes the mouse)
        self.bar = {track = {px + pw - 18, viewTop, 18, viewH}, knobY = barY, knobH = barH, top = viewTop, h = viewH}
        local hot = drag or T.inRect(mx, my, self.bar.track)
        -- (in the post's colour; under the mouse a lighter shade of it, not white)
        local kc = pc
        if hot then kc = {r = pc.r + (1 - pc.r) * 0.35, g = pc.g + (1 - pc.g) * 0.35, b = pc.b + (1 - pc.b) * 0.35} end
        -- (painted in render, over the fades at the view's ends)
        self.barPaint = {px + pw - 7, viewTop, viewH, px + pw - (hot and 9 or 8), barY, hot and 6 or 4, barH, kc}
    else
        self.barPaint = nil
    end

    -- how to leave
    local label = getText(self.back and "IGUI_Knox_NewsBackRoad" or "IGUI_Knox_NewsClose")
    local hintW = T.measure(T.fontTile, "Esc") + 10 + 8 + T.measure(T.fontTile, label)
    local hx, hy = math.floor((W - hintW) / 2), bottom + math.floor((H - bottom - T.fontH(T.fontTile)) / 2)
    self.hint = {hx - pad, hy - pad, hintW + pad * 2, T.fontH(T.fontTile) + pad * 2}
    if T.inRect(mx, my, self.hint) then T.border(self, self.hint[1], self.hint[2], self.hint[3], self.hint[4], pc) end
    T.keyHint(self, hx, hy, "Esc", label)
end

--- Where the post goes on past its view (scrolled), it fades into the panel instead of
--- being cut off - as the inventory's columns do (T.edgeFades). Drawn here, after the
--- children: a live demo in the post (the generator, the dashboard) is one of them and
--- stood cut over a fade drawn with the text (the author, 2026-10-22).
function R:render()
    ISPanel.render(self)
    self:drawFades()
    local b = self.barPaint
    if b then
        T.rect(self, b[1], b[2], 2, b[3], T.color.border)
        T.rect(self, b[4], b[5], b[6], b[7], b[8])
    end
    -- from one post to another (R:switch): this one sinks, then the other is opened coming up
    if not (self.fadeInAt or self.switchTo) then return end
    local now = getTimestampMs()
    if self.fadeInAt then
        local k = (now - self.fadeInAt) / SWITCH_IN
        if k < 0 or k >= 1 then self.fadeInAt = nil else self:veil(1 - k * k * (3 - 2 * k)) end
    end
    local to = self.switchTo
    if to then
        -- getTimestampMs uses the wall clock. A rollback must not leave the reader stuck.
        local k = self.switchAt > 0 and now >= self.switchAt and math.min(1, (now - self.switchAt) / SWITCH_OUT) or 1
        self:veil(k * k * (3 - 2 * k))
        if k >= 1 then R.open(to.post, to.back, true) end
    end
end

--- Where the post goes on past its view (scrolled), it fades into its panel instead of
--- being cut off, as the inventory's columns do. Not a fill laid over it: the panel
--- itself (its colour, and a drawn backdrop - the grid, the light, the bulb) is painted
--- back over the post strip by strip, more of it towards the edge, so only the post
--- fades. (A flat fill showed as a dark band over the backdrop with a visible edge -
--- the author, 2026-10-22.) Drawn after the children: a live demo in the post (the
--- generator, the dashboard) is one of them.
function R:drawFades()
    local v, pnl = self.view, self.panel
    if not v or not pnl then return end
    local now = getTimestampMs()
    local dt = math.max(0, math.min(100, now - (self.fadeMs or now)))
    self.fadeMs = now
    local step = T.anim(math.min(1, dt / 120))
    local below = (self.scrollMax or 0) - (self.scroll or 0) > 1
    local above = (self.scroll or 0) > 1
    self.fadeBottom = (self.fadeBottom or 0) + ((below and 1 or 0) - (self.fadeBottom or 0)) * step
    self.fadeTop = (self.fadeTop or 0) + ((above and 1 or 0) - (self.fadeTop or 0)) * step
    if self.fadeBottom <= 0.01 and self.fadeTop <= 0.01 then return end
    -- (inside the panel's frame: its 2 px stay)
    local x, w = pnl[1] + 2, pnl[3] - 4
    local band = math.min(math.floor(T.cell * 1.3), math.floor(v[4] / 3))
    local bg = self.backGrid
    local c = T.color.window
    -- Avoid replaying the snow, grid and full-panel gradient for every
    -- three-pixel stencil strip. The Christmas article has no live child UI.
    if bg and bg[3] == "christmas" and KnoxRoadmap then
        KnoxNews.issueEdges(self, x, w, v, band)
        return
    end
    local sh = 3   -- (3 px strips: smooth enough, and each paints the backdrop again)
    local function strip(y, am)
        if am <= 0.003 then return end
        self:setStencilRect(x, y, w, sh)
        self:drawRect(x, y, w, sh, 0.97 * am, c.r, c.g, c.b)
        if bg and KnoxNewsBack then
            KnoxNewsBack.drawStrip(self, bg[3], pnl[1], pnl[2], pnl[3], pnl[4], bg[1], bg[2], y, sh, am)
        end
        self:clearStencilRect()
    end
    for i = 0, band - 1, sh do
        -- (eased: nothing where it starts, nearly the panel itself at the edge)
        local f = 1 - (i + sh / 2) / band
        local a = f * f * (3 - 2 * f) * 0.96
        if self.fadeBottom > 0.01 then strip(v[2] + v[4] - i - sh, a * self.fadeBottom) end
        if self.fadeTop > 0.01 then strip(v[2] + i, a * self.fadeTop) end
    end
end

function R:onMouseDown(x, y)
    if self.switchTo then return true end
    -- (past the live post's context menu: it closes - the click isn't one on the post)
    if KnoxNewsLive and KnoxNewsLive.menuUp then return true end
    -- the live backpack's header: Compact, Sort, fold (update 12)
    if KnoxNewsLive and KnoxNewsLive.onHostDown and KnoxNewsLive.onHostDown(x, y) then return true end
    -- the support plate's buttons in a post of the pinned style
    local sup = self.support
    if sup and sup.btn and sup.inView and T.inRect(x, y, sup.btn) then
        KnoxPinned.openBoosty()
        return true
    end
    if sup and sup.btn2 and sup.inView and T.inRect(x, y, sup.btn2) then
        KnoxPinned.openDiscord()
        return true
    end
    local pin = self.pin
    if pin then
        -- the support block's buttons: Boosty and Discord in the browser
        if pin.btn and pin.inView and T.inRect(x, y, pin.btn) then
            KnoxPinned.openBoosty()
            return true
        end
        if pin.btn2 and pin.inView and T.inRect(x, y, pin.btn2) then
            KnoxPinned.openDiscord()
            return true
        end
        -- the roadmap: the arrows, a drag, a card (in the view only)
        if self.view and T.inRect(x, y, self.view) and KnoxRoadmap.onMouseDown(pin.road, x, y) then return true end
    end
    for _, bl in ipairs(self.blocks or {}) do
        if bl.kind == "open" and bl.shown and T.inRect(x, y, bl.rect) then
            if bl.what == "settings" and KnoxSettings and not KnoxSettings.instance then KnoxSettings.open() end
            getSoundManager():playUISound("UIActivateButton")
            return true
        end
    end
    local b = self.bar
    if b and T.inRect(x, y, b.track) then
        -- on the knob: held where it was taken; on the track: the knob's middle comes to the mouse
        local onKnob = y >= b.knobY and y < b.knobY + b.knobH
        self.barDrag = {grab = onKnob and (y - b.knobY) or math.floor(b.knobH / 2)}
        return true
    end
    if (self.hint and T.inRect(x, y, self.hint))
            or not ((self.panel and T.inRect(x, y, self.panel)) or (self.artRect and T.inRect(x, y, self.artRect))) then
        R.leave()
    end
    return true
end

function R:onMouseUp(x, y) return true end
function R:onMouseMove(dx, dy) return true end
function R:onRightMouseDown(x, y) return true end

function R:onRightMouseUp(x, y)
    if self.switchTo then return true end
    -- (the live post's context menu up: it closes, the post stays)
    if KnoxNewsLive and KnoxNewsLive.onEsc() then return true end
    R.leave()
    return true
end

function R:onMouseWheel(del)
    if self.switchTo then return true end
    local pin = self.pin
    if pin then
        -- over the roadmap: across it
        local x, y = self:getMouseX(), self:getMouseY()
        if self.view and T.inRect(x, y, self.view) and KnoxRoadmap.onMouseWheel(pin.road, x, y, del) then return true end
    end
    self.scroll = KnoxNews.issueScroll(self, self.scroll, math.max(0, math.min(self.scrollMax or 0, self.scroll + del * T.cell)))
    return true
end

-- News: the cards in the corner -----------------------------------------------

KnoxMenuNewsCards = KnoxMenuNewsCards or ISPanel:derive("KnoxMenuNewsCards")
local C = KnoxMenuNewsCards
local PER_PAGE = 2

function C.knoxHotReload()
    -- Reload the article copy and posters even when the issue was already open.
    local reader = KnoxMenuNewsReader.instance
    if KnoxNews.posts or reader then
        for _, entry in ipairs(KnoxNews.load()) do
            if reader and reader.post and reader.post.id == entry.id then
                prepare(entry)
                reader.post, reader.blocksW = entry, nil
            end
        end
    end
    if C.instance then C.instance.arrangedAt = nil end
    bindModsLabel(MainScreen.instance)
    -- MainScreen assigns this callback directly to each label when it is built.
    local main = MainScreen.instance
    if not main or not main.bottomPanel then return end
    for _, child in pairs(main.bottomPanel:getChildren()) do
        if child.fade and type(child.prerender) == "function" then
            local path = getFilenameOfClosure(child.prerender)
            if path and string.match(path, "[/\\]KnoxMenuNews%.lua$") then
                child.prerender = MainScreen.prerenderBottomPanelLabel
            end
        end
    end
end

function C:new()
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.wantMouseEvents = true
    o.page = 1
    o.wasDown = true
    return o
end

--- Size and place: the right edge, over the game's own buttons of that corner.
function C:arrange()
    local now = getTimestampMs()
    if self.arrangedAt == now then return end
    self.arrangedAt = now
    T.ensure()
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local cw, ch = cardSize()
    local list = posts()
    self.pages = math.max(1, math.ceil(#list / PER_PAGE))
    if self.page > self.pages then self.page = 1 end
    local shown = math.min(PER_PAGE, #list - (self.page - 1) * PER_PAGE)
    local gap = math.floor(T.pad * 0.75)
    local dots = self.pages > 1 and (T.pad * 2) or 0
    local w = cw + dots
    local h = PER_PAGE * ch + (PER_PAGE - 1) * gap
    self:setWidth(w)
    self:setHeight(h)
    self:setX(sw - w - math.floor(40 * sw / 1920))
    local bottom = sh - math.floor(125 * sh / 1080)
    local main = MainScreen.instance
    if main and T.choice("menu.terms") == "hide" then
        local bugHidden = T.choice("menu.bug") == "hide"
        local slot = main.termsOfService
        if bugHidden then slot = main.reportBug end
        local fallback = bugHidden and 16 or 56
        bottom = slot and (slot:getAbsoluteY() + slot:getHeight()) or (sh - math.floor(fallback * sh / 1080))
    elseif main and main.termsOfService then
        -- Keep the same gap above the agreement in either row (the author, 2026-12-11).
        bottom = main.termsOfService:getAbsoluteY() - T.pad
    end
    local target = bottom - h
    if self.newsY == nil or not T.animOn("anim.news") then
        self.newsY = target
    elseif target ~= self.newsTarget then
        self.newsFrom, self.newsAt = self.newsY, now
    end
    self.newsTarget = target
    if self.newsY ~= target then
        local k = now >= self.newsAt and math.min(1, (now - self.newsAt) / 260) or 1
        self.newsY = self.newsFrom + (target - self.newsFrom) * k * k * (3 - 2 * k)
    end
    self:setY(math.floor(self.newsY + 0.5))
    self.cardW, self.cardH, self.gap, self.shown = cw, ch, gap, shown
end

function C.toolbarAnchor()
    local o = C.instance
    if not o then return end
    o:arrange()
    return o:getAbsoluteX() + o.cardW, o:getAbsoluteY()
end

function C:nearPointer()
    if settingsOpen() then return false end
    self:arrange()
    return T.menuItemHovered(self:getAbsoluteX(), self:getAbsoluteY(), self:getWidth(), self:getHeight())
end

function C:prerender()
    self:arrange()
    self.rects, self.dots = {}, {}
    if fontsPending(T.fontHeader, T.fontTile) then return end
    local list = posts()
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = not settingsOpen() and self:isMouseOver()
    -- A click is also looked for here: the game hands this element no mouse
    -- events once the main screen has been brought over it.
    local down = isMouseButtonDown(0) == true
    local main = MainScreen.instance
    if down and not self.wasDown and over and R.instance == nil and (self.underK or 1) >= 1 and main and main.javaObject
            and knoxMenuMouseFree(self.javaObject, main.javaObject) == true then
        self:onMouseDown(mx, my)
    end
    self.wasDown = down
    -- (going under the settings or back: all of it at that opacity)
    local overallAlpha = (self.underK or 1) * (self.hoverAlpha or 1)
    if overallAlpha < 1 and knoxUiPartAlpha then knoxUiPartAlpha(overallAlpha) end
    self.rects = {}
    -- from the top of the block (a page's only card: the upper place)
    local y = 0
    for i = 1, self.shown do
        local post = list[(self.page - 1) * PER_PAGE + i]
        local r = {0, y, self.cardW, self.cardH}
        table.insert(self.rects, {rect = r, post = post})
        drawCard(self, post, r[1], r[2], r[3], r[4], over and T.inRect(mx, my, r))
        y = y + self.cardH + self.gap
    end
    -- pages as dots on the right
    self.dots = {}
    if self.pages > 1 then
        local d = math.max(6, math.floor(T.cell / 8))
        local step = d * 2
        local dy = math.floor((self.height - self.pages * step) / 2)
        for p = 1, self.pages do
            local r = {self.cardW + T.pad - 2, dy + (p - 1) * step - 2, d + 4, d + 4}
            table.insert(self.dots, {rect = r, page = p})
            local c = (p == self.page) and T.color.accent or T.color.tileFrame
            T.rect(self, r[1] + 2, r[2] + 2, d, d, c)
        end
    end
    if overallAlpha < 1 and knoxUiPartAlpha then knoxUiPartAlpha(1) end
end

function C:onMouseDown(x, y)
    if settingsOpen() then return false end
    for _, c in ipairs(self.rects or {}) do
        if T.inRect(x, y, c.rect) then
            R.open(c.post)
            return true
        end
    end
    for _, d in ipairs(self.dots or {}) do
        if T.inRect(x, y, d.rect) then
            self.page = d.page
            return true
        end
    end
    return false
end

function C:onMouseWheel(del)
    if KnoxMenuScene and KnoxMenuScene.instance then KnoxMenuScene.instance.idleSeconds = 0 end
    if settingsOpen() then return false end
    if (self.pages or 1) <= 1 then return false end
    self.page = self.page + (del > 0 and 1 or -1)
    if self.page < 1 then self.page = self.pages end
    if self.page > self.pages then self.page = 1 end
    return true
end

function C.destroy()
    R.close()
    local o = C.instance
    if not o then return end
    C.instance = nil
    o:removeFromUIManager()
end

function C.create()
    C.destroy()
    if not T.on("menu") or #posts() == 0 then return end
    local main = MainScreen.instance
    if not main or main.inGame then return end
    local o = C:new()
    o:initialise()
    o:instantiate()
    o:arrange()
    o:addToUIManager()
    o:setAlwaysOnTop(true)   -- over the main screen, which comes to the top on a click
    C.instance = o
end

--- Shown with the menu's own items only: not over its sub-screens, not while a hero walks off.
local function showOrHide()
    local main = MainScreen.instance
    bindModsLabel(main)
    local o = C.instance
    if not o then return end
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    local show = T.choice("menu.knews") ~= "hide" and main ~= nil and not main.inGame and main.bottomPanel ~= nil and main:getIsVisible()
        and main.bottomPanel:getIsVisible() and R.instance == nil and (scene == nil or scene.mode == "idle")
    -- The news and toolbar follow the same settings transition (author, 2026-12-08).
    o.underK = settingsOpen() and KnoxSettings.menuBehindAlpha() or 1
    if show and T.choice("menu.knews") == "hover" then
        local tools = main.knoxSettingsTab
        local open = settingsOpen()
        local near = not open and (o:nearPointer() or (tools and tools.nearPointer and tools:nearPointer()))
        o.hoverFade = o.hoverFade or {}
        o.hoverAlpha = T.menuHoverAlpha(o.hoverFade, near, getTimestampMs(), open)
        show = o.hoverAlpha > 0
    else
        o.hoverFade, o.hoverAlpha = nil, nil
    end
    show = show and o.underK > 0
    if show ~= o:getIsVisible() then o:setVisible(show) end
end

-- After an update with a news post, the post opens by itself, full screen, the
-- first time the menu is up (asked 2026-10-14): once the camp is in place and
-- Knox's fonts are loaded, the newest post, if it is not read yet. Opening marks
-- it read, so it does not come up again; the next update's post does.
local autoTried = false
local function openNewOnce()
    if autoTried or settingsOpen() then return end
    -- (the news cards switched off: the new update's post still opens once - the author 16.11: "даже если новости
    -- выключены, то новая всё равно всегда отобразится"; with the cards hidden it waits for the menu's own items)
    if R.instance then return end
    -- (the first run's window first: the post after it - KnoxFirstRun, 2026-11-17)
    if KnoxFirstRun and KnoxFirstRun.waits and KnoxFirstRun.waits() then return end
    if KnoxSettingsTab and KnoxSettingsTab.returnHint then return end
    local main = MainScreen.instance
    if not (main and not main.inGame and not main.checkSavefileModal and main:getIsVisible() and main.bottomPanel
        and main.bottomPanel:getIsVisible() and (not KnoxMenuScene or not KnoxMenuScene.instance
        or KnoxMenuScene.instance.mode == "idle")) then return end
    if fontsPending(T.fontHeader, T.fontTile) then return end
    local list = posts()
    local first = list[1]
    if not first then return end
    -- The Christmas issue has its own read key even for readers of the draft.
    -- Hidden cards and a disabled Knox menu must not suppress this one opening.
    if first.greetings and KnoxNews.isPinned(first) then
        if not KnoxNews.isSeen(first) then R.open(first) end
    elseif C.instance then
        local newest = KnoxNews.isPinned(first) and list[2] or first
        if newest and not KnoxNews.isSeen(newest) then
            R.open(newest)
        elseif KnoxNews.isPinned(first) and not KnoxNews.isSeen(first) then
            R.open(first)
        end
    end
    autoTried = true
    Events.OnPreUIDraw.Remove(openNewOnce)
end

Events.OnPreUIDraw.Add(showOrHide)
Events.OnPreUIDraw.Add(openNewOnce)
T.offInGame(Events.OnPreUIDraw, showOrHide)
T.offInGame(Events.OnPreUIDraw, openNewOnce)
Events.OnGameStart.Add(function()
    if C.instance then C.instance:setVisible(false) end   -- (nothing hides them in a game now)
end)
Events.OnMainMenuEnter.Add(C.create)
Events.OnGameStart.Add(C.destroy)
Events.OnResolutionChange.Add(function()
    if C.instance then C.create() end
end)

-- The settings' picture of the news corner (KnoxSettingsPics, settings_v2 - the author 2026-11-17): the posts of the
-- corner's first page, made ready, and what a card shows of each.
function C.picturePosts()
    local list = posts()
    for i = 1, math.min(PER_PAGE, #list) do prepare(list[i]) end
    return list, PER_PAGE
end
function C.picturePost(list, index)
    local post = list[index]
    prepare(post)
    return post
end
function C.bannerOf(post)
    return post.roadmap and KnoxPinned.banner() or newsTexture(post.bannerFile, "news_banner.png")
end
function C.tagOf(post)
    return tagText(post.tag), post.frameColor or tagColor(post.tag)
end
