-- News: what the author writes before each release, shipped with the mod and
-- shown as a page of the Knox screen (a click on "KNOX INVENTORY - STAGE 1"
-- in the top bar). A feed of posts on the left, the chosen post on the right.
--
-- The posts live in 42\media\knox\news_<lang>.txt (UTF-8); which file a
-- language reads is the translation IGUI_Knox_NewsFile, so languages without
-- their own file get the English one. Format (see the files' own header):
--   # version | date | type | title    a new post (version may be empty;
--                                       type: update, news or plans)
--   ## heading                          a section heading inside a post
--   + text   - added      * text - changed
--   - text   - fixed      ! text - important
--   @ picture.png                       a picture from media\knox\news\
--   anything else                       text; an empty line starts a paragraph
--   ; comment                           ignored
-- Posts already read are kept in knox_news_seen.txt.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxCrosshairDemo"

KnoxNews = ISPanel:derive("KnoxNews")
local N = KnoxNews
local T = KnoxTheme

-- Tint the standard Knox surfaces with light falling off towards the text.
local wine = {r = .55, g = .055, b = .105}
local fir = {r = .065, g = .41, b = .255}
function N.issueHeader(ui, x, y, w, h)
    T.rect(ui, x, y, w, h, T.color.header)
    if KnoxRoadmap then KnoxRoadmap.vfade(ui, x, y, w, h, wine, .41, false) end
end

function N.issueWash(ui, x, y, w, h, alpha)
    if KnoxRoadmap then KnoxRoadmap.vfade(ui, x, y, w, h, fir, .22 * alpha, true) end
end

function N.filmPoster(name)
    return getTexture("media/knox/news/u14_hd_" .. name .. ".png")
        or getTexture("media/knox/news/u14_" .. name .. ".png")
end

local MOD_ID = T.MOD_ID
local openOpts = {primary = true}   -- (a post's button: drawn every frame, its options filled in)   -- (the release or the beta: whose files these are)
local SEEN_FILE = "knox_news_seen.txt"
local DOT = string.char(183)   -- the game reads Lua files as single bytes: the middle dot by its code

-- Data -----------------------------------------------------------------------------

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

local function readModFile(path)
    local r = getModFileReader(MOD_ID, path, false)
    if not r then return nil end
    local lines = {}
    local line = r:readLine()
    while line do
        table.insert(lines, line)
        line = r:readLine()
    end
    r:close()
    return lines
end

--- Posts of the current language: {id, version, date, tag, title, body = {lines}}.
function N.load()
    local lines = readModFile("media/knox/" .. getText("IGUI_Knox_NewsFile"))
        or readModFile("media/knox/news_en.txt") or {}
    local posts, cur = {}, nil
    for _, raw in ipairs(lines) do
        local line = string.gsub(raw, "\r", "")
        if string.sub(line, 1, 1) == ";" then
            -- comment
        elseif string.match(line, "^#[^#]") then
            local fields = {}
            for f in string.gmatch(string.sub(line, 2) .. "|", "([^|]*)|") do table.insert(fields, trim(f)) end
            local n = #fields
            cur = {version = n >= 4 and fields[1] or "", date = n >= 3 and fields[n - 2] or (n == 2 and fields[1] or ""),
                   tag = n >= 3 and fields[n - 1] or "", title = fields[n] or "", body = {}}
            cur.id = cur.version .. "|" .. cur.date .. "|" .. cur.title
            table.insert(posts, cur)
        elseif cur then
            local before, today, after = string.match(line, "^@christmas ([^|]+)|([^|]+)|(.+)$")
            if before then
                cur.greetings = {before, today, after}
                cur.id = "christmas|2026|films"
                line = "@greeting"
            elseif string.match(line, "^@road%s") then
                cur.roadmap = true
            end
            table.insert(cur.body, line)
        end
    end
    -- Roadmap history survives a change of pinned article.
    local pinned
    for i, p in ipairs(posts) do
        if p.roadmap then
            local last = N.roadNow(p)
            p.id = "pinned|" .. (last and (last.date .. "|" .. last.version) or p.date)
        end
        if N.isPinned(p) and not pinned then pinned = i end
    end
    if pinned and pinned > 1 then
        local first = posts[pinned]
        table.remove(posts, pinned)
        table.insert(posts, 1, first)
    end
    N.posts = posts
    return posts
end

-- The Christmas issue stays in the archive after the holiday.
function N.greetingIndex(date)
    return date < 20261225 and 1 or (date == 20261225 and 2 or 3)
end

local function localDay()
    local c = Calendar.getInstance()
    return c:get(1) * 10000 + (c:get(2) + 1) * 100 + c:get(5)
end

function N.greeting(post)
    if not post.greetings then return nil end
    local now = getTimestampMs()
    if post.greetingAt and now >= post.greetingAt and now - post.greetingAt < 1000 then
        return post.currentGreeting
    end
    local ok, day = pcall(localDay)
    if not ok then
        ok, day = pcall(function() return tonumber(os.date("%Y%m%d")) end)
    end
    post.greetingAt = now
    post.currentGreeting = post.greetings[N.greetingIndex(ok and day or 20261225)]
    return post.currentGreeting
end

function N.isPinned(p)
    return p ~= nil and string.lower(p.tag or "") == "pinned"
end

--- The pinned post's colour: coin gold, warmer than the sand (the mockup's --gold).
N.PINNED_COLOR = {r = 0xe0 / 255, g = 0xb6 / 255, b = 0x5e / 255}

--- The pinned post's roadmap, from its lines
---   @road date | version | title | text | picture | the post it opens
--- (date "-": a stage to come; picture: road_<name>_<lang>.png of media/knox/news/road;
--- the post: the title of an update in the same file). Read once per post.
function N.road(p)
    if p.road then return p.road end
    local rows = {}
    for _, line in ipairs(p.body or {}) do
        local s = string.match(line, "^%s*@road%s+(.*)$")
        if s then
            local f = {}
            for v in string.gmatch(s .. "|", "([^|]*)|") do table.insert(f, trim(v)) end
            local row = {date = f[1] or "", version = f[2] or "", title = f[3] or "", text = f[4] or "",
                         preview = f[5] or "", link = f[6] or ""}
            row.future = row.date == "-" or row.date == ""
            if row.future then row.date = "" end
            table.insert(rows, row)
        end
    end
    p.road = rows
    return rows
end

--- The roadmap's "now": its last released line (nil: none).
function N.roadNow(p)
    local rows = N.road(p)
    for i = #rows, 1, -1 do
        if not rows[i].future then return rows[i], i end
    end
    return nil
end

--- The post of this file with this title (a roadmap card opens it).
function N.byTitle(title)
    if not N.posts then N.load() end
    for _, p in ipairs(N.posts) do
        if p.title == title then return p end
    end
    return nil
end

local seen = nil

local function loadSeen()
    seen = {}
    local r = KnoxStorage.reader(SEEN_FILE)
    if not r then return end
    local line = r:readLine()
    while line do
        seen[line] = true
        line = r:readLine()
    end
    r:close()
end

local function saveSeen()
    local w = KnoxStorage.writer(SEEN_FILE)
    if not w then return end
    for id in pairs(seen) do w:write(id .. "\n") end
    w:close()
end

function N.isSeen(post)
    if not seen then loadSeen() end
    return seen[post.id] == true
end

function N.markSeen(post)
    if N.isSeen(post) then return end
    seen[post.id] = true
    saveSeen()
end

--- A post new again (the bench: the pinned post opening by itself, 2026-10-25).
function N.markUnseen(post)
    if not N.isSeen(post) then return end
    seen[post.id] = nil
    saveSeen()
end

-- Colors of a post's tag and of list markers
local MARK = {["+"] = "good", ["*"] = "accent", ["-"] = "dim", ["!"] = "bad"}

-- A post's type is a fixed word (update, news, plans): its plate color, and
-- its caption from the translation IGUI_Knox_NewsTag_<type> (another word
-- is shown as written, in the news color).
local TAG_COLOR = {update = "accent", news = "good", plans = "dim"}

-- a technical update (fixes, speed, compatibility - no new content; the author,
-- 2026-10-22): steel blue, its own pictures (see KnoxMenuNews)
N.TECH_COLOR = {r = 0x86 / 255, g = 0xa8 / 255, b = 0xbf / 255}

local function tagColor(tag)
    if string.lower(tag or "") == "tech" then return N.TECH_COLOR end
    if string.lower(tag or "") == "pinned" then return N.PINNED_COLOR end
    return T.color[TAG_COLOR[string.lower(tag or "")] or "good"]
end

local function tagText(tag)
    return getTextOrNull("IGUI_Knox_NewsTag_" .. string.lower(tag or "")) or tag
end

--- A post's own colour, or the main one: @frame #rrggbb (0.9.8's green), a technical
--- update's steel blue. Its plate, the line under its title, its headings, its
--- "changed" markers, its pictures' frames and its scroll bar take it - the post
--- keeps one palette (the author, 2026-10-22).
function N.colorOf(p)
    if p.frameColor == nil then
        p.frameColor = false
        for _, line in ipairs(p.body or {}) do
            local hx = string.match(line, "^%s*@frame%s+#(%x%x%x%x%x%x)")
            if hx then
                p.frameColor = {r = tonumber(hx:sub(1, 2), 16) / 255, g = tonumber(hx:sub(3, 4), 16) / 255,
                                b = tonumber(hx:sub(5, 6), 16) / 255}
            end
        end
        if not p.frameColor and string.lower(p.tag or "") == "tech" then p.frameColor = N.TECH_COLOR end
        if not p.frameColor and N.isPinned(p) then p.frameColor = N.PINNED_COLOR end
    end
    return p.frameColor or T.color.accent
end

-- Scribbled-out words in a post (the author, 2026-11-05: "as if something had been written there,
-- but it must not be seen"): ~~~~~~~~ (8) or ~~~~~~~~~~~~~ (13) in the text, no words under them.
-- The pen's strokes are the approved mockup's, 58 and 96 px wide at 1080p and 15 high: its
-- zigzag, then the two lines across.
local PENS = {
    [58] = {{
        1.0, 2.1, 4.0, 13.8, 6.8, 2.3, 9.9, 12.0, 12.8, 2.6, 16.1, 11.7, 18.7, 1.2, 22.0, 13.2,
        24.3, 3.5, 27.9, 13.1, 30.9, 1.4, 33.1, 12.8, 35.4, 1.5, 38.0, 11.6, 40.8, 2.1, 44.2, 12.8,
        47.3, 2.2, 50.4, 12.6, 53.0, 3.5, 56.6, 13.6, 57.0, 5.1, 53.2, 3.6, 48.6, 6.6, 44.2, 6.5,
        39.5, 10.6, 39.0, 4.9, 31.0, 7.2, 26.3, 6.6, 27.7, 8.7, 19.0, 5.4, 20.3, 6.0, 8.9, 9.8,
        12.7, 5.2, 9.1, 3.5},
        {0.0, 5.5, 9.7, 5.8, 19.3, 5.9, 29.0, 5.8, 38.7, 5.6, 48.3, 5.1, 58.0, 4.5},
        {0.0, 9.5, 9.7, 9.6, 19.3, 9.6, 29.0, 9.6, 38.7, 9.5, 48.3, 9.4, 58.0, 9.3},
    },
    [96] = {{
        1.0, 3.3, 4.5, 13.7, 6.8, 2.5, 9.6, 12.8, 12.0, 1.5, 14.8, 12.1, 17.7, 1.1, 20.0, 13.3,
        22.8, 2.3, 26.0, 12.4, 28.3, 3.0, 31.3, 13.1, 34.4, 3.4, 37.1, 13.4, 39.8, 2.4, 42.9, 12.3,
        45.3, 2.2, 48.5, 13.0, 51.3, 2.6, 53.7, 11.9, 56.4, 3.0, 58.9, 11.8, 61.2, 1.1, 63.8, 12.9,
        67.1, 1.8, 69.9, 12.2, 72.5, 2.9, 75.5, 12.1, 77.8, 3.0, 81.0, 13.6, 83.5, 2.4, 87.0, 13.0,
        90.5, 1.4, 94.1, 11.6, 95.0, 10.3, 90.9, 11.8, 86.5, 11.5, 82.9, 11.9, 78.2, 6.1, 73.1,
        6.4, 72.5, 3.7, 67.2, 4.8, 60.2, 11.6, 61.0, 3.9, 54.8, 4.5, 50.6, 10.3, 49.4, 6.8, 38.8,
        7.0, 40.8, 11.0, 31.2, 11.1, 28.6, 6.7, 24.4, 10.5, 21.0, 5.1, 22.1, 6.7, 10.7, 8.0, 10.2,
        10.4, 13.9, 8.7, 6.1, 8.0},
        {0.0, 5.5, 16.0, 5.8, 32.0, 6.0, 48.0, 6.0, 64.0, 5.7, 80.0, 5.3, 96.0, 4.7},
        {0.0, 9.5, 16.0, 10.0, 32.0, 10.2, 48.0, 10.1, 64.0, 9.7, 80.0, 9.1, 96.0, 8.2},
    },
}
local PEN_C = {r = 0xd9 / 255, g = 0xd6 / 255, b = 0xc8 / 255}
local marked = {}   -- a line with a scribble: {pre, post, n, w of `pre`}, by the line and its font

local function drawPen(ui, n, x, y, s)
    local bar = KnoxNewsBack and KnoxNewsBack.bar
    if not bar then return end
    local pen = n >= 13 and PENS[96] or PENS[58]
    local th = 1.5 * s
    for j = 1, #pen do
        local p = pen[j]
        for i = 3, #p, 2 do
            bar(ui, x + p[i - 2] * s, y + p[i - 1] * s, x + p[i] * s, y + p[i + 1] * s, th, PEN_C, 1)
        end
    end
end

--- A line of a list, its scribble drawn (a line without one: as T.text).
function N.drawMarked(ui, line, x, y, color, font)
    if not string.find(line, "~", 1, true) then
        T.text(ui, line, x, y, color, font)
        return
    end
    local m = marked[line]
    if not m or m.font ~= font then
        local a, b = string.find(line, "~+")
        m = {pre = string.sub(line, 1, a - 1), post = string.sub(line, b + 1), n = b - a + 1, font = font}
        m.w = T.measure(font, m.pre)
        marked[line] = m
    end
    if m.pre ~= "" then T.text(ui, m.pre, x, y, color, font) end
    local s = T.cell / 48
    local w = (m.n >= 13 and 96 or 58) * s
    drawPen(ui, m.n, x + m.w, y + math.floor((T.fontH(font) - 15 * s) / 2), s)
    if m.post ~= "" then T.text(ui, m.post, x + m.w + w, y, color, font) end
end

-- (what only the main menu's reader has: its head, Boosty, the live inventory and menu on R
-- need the whole screen and no world - the list in the game goes without them)
local MENU_ONLY = {pinstyle = true, boosty = true, inv = true, rmenu = true, menu = true, back = true, lead = true,
                   free = true, parts = true}   -- (update 12's live grids: the main menu only)

-- Christmas, 23 Dec. Both readers use the same column and rhythm. Measure
-- once: even a poster still streaming from disk reserves its final 16:9 box.
function N.formatIssue(blocks, width)
    local font, head, small = T.fontText, T.fontHeader, T.fontTile
    local u = math.max(3, math.floor(T.fontH(font) / 4 + .5))
    local line, title = T.fontH(font) + u, T.fontH(head) + u
    local caption = T.fontH(small) + u
    -- Take the local separator from the REAL row, including its spaces.
    -- No UTF-8 punctuation literal in the game's byte-oriented Lua source.
    local keys, separator = 0, nil
    for _, b in ipairs(blocks) do
        if b.copy then separator = string.match(b.copy, "^REAL(%s+%S+%s+)") or separator end
    end
    for _, b in ipairs(blocks) do
        if b.copy and separator and not b.notice then
            local left, right = string.find(b.copy, separator, 1, true)
            if left then
                local key = string.sub(b.copy, 1, left-1)
                local size = T.measure(font, key)
                if size < width * .32 then
                    b.key, b.desc = key, string.sub(b.copy, right+1)
                    keys = math.max(keys, size)
                end
            end
        end
    end
    local previous, number, first = nil, 0, true
    for i, b in ipairs(blocks) do
        local kind = b.kind
        if kind == "text" or kind == "heading" or kind == "item" or b.film then
            b.issue, b.u, b.lh, b.width = true, u, line, width
            b.gap = previous and 3*u or 0
            b.inset, b.top = 0, 0
            if kind == "heading" then
                b.gap, b.lh = 6*u, title
                b.lines = T.wrap(b.text, head, width)
                b.rule = math.ceil(T.measure(head, b.lines[#b.lines] or "")) + 3*u
            elseif kind == "image" then
                number = number + 1
                b.gap = previous == "image" and 5*u or 4*u
                b.picture = math.floor((width-4)*9/16 + .5) + 4
                b.caption = string.format("%02d", number) .. "   " .. getText("IGUI_KnoxFilm_" .. b.film)
                b.lines = T.wrap(b.caption, small, width)
                b.top, b.lh = b.picture + u, caption
            elseif kind == "item" then
                if b.notice then
                    b.inset, b.top, b.gap = 3*u, 2*u, 4*u
                    b.lines = T.wrap(b.copy, font, width - 6*u)
                else
                    b.inset = b.key and (keys + 4*u) or 4*u
                    b.lines = T.wrap(b.desc or b.copy, font, width - b.inset)
                    if previous == "item" then b.gap = b.key and u or 2*u end
                end
            elseif first or i == #blocks then
                b.salute = true
                b.lh = title
                b.lines = T.wrap(table.concat(b.lines, " "), head, width)
                if not first then b.gap = 5*u end
            elseif previous == "image" then b.gap = 4*u end
            b.height = b.top + #b.lines*b.lh + (b.notice and b.top or 0)
            b.band = {0, 0, width - b.inset, b.lh}
            b.opts = {font = (b.salute or kind == "heading") and head or kind == "image" and small or font, inkRef = "H"}
            b.keyBand = b.key and {0, 0, keys, line} or nil
            previous, first = kind, false
        end
    end
    return blocks
end

-- Only the most visible clip needs a decoder. Keep already uploaded
-- pictures on screen while the wheel or the scroll thumb is moving.
function N.issueScroll(ui, old, target)
    if target ~= old then ui.issueResume = getTimestampMs() + 160 end
    return target
end

function N.playIssue(ui)
    local clip = ui.issueCandidate
    ui.issueCandidate, ui.issueScore = nil, 0
    if not clip or not knoxNewsFilm or not T.animOn() then return end
    if ui.issueResume and getTimestampMs() < ui.issueResume then return end
    ui.issueResume, ui.issuePlaying = nil, clip
    knoxNewsFilm(clip.film, clip.tex)
end

function N.issueEdges(ui, x, w, view, band)
    local base = T.color.window
    if ui.issueBase ~= base then
        ui.issueBase = base
        ui.issueTop = T.mix(base, fir, .18)
        ui.issueBottom = T.mix(base, fir, .012)
    end
    KnoxRoadmap.vfade(ui, x, view[2], w, band, ui.issueTop, ui.fadeTop, true)
    KnoxRoadmap.vfade(ui, x, view[2]+view[4]-band, w, band, ui.issueBottom, ui.fadeBottom, false)
end

function N.drawIssueBlock(ui, b, x, y, top, bottom, accent)
    y = math.floor(y + b.gap + .5)
    local last = y + b.height
    if y >= bottom or last <= top then return last end
    local w, u, h = b.width, b.u, b.lh
    local color = T.color.text
    if b.film then
        local ph = b.picture
        if y + ph > top and b.tex:isReady() then
            local visible = math.min(y+ph, bottom) - math.max(y, top)
            local score = visible + (ui.issuePlaying == b and ph*.06 or 0)
            if visible >= math.min(bottom-top, ph)*.28 and score > (ui.issueScore or 0) then
                ui.issueCandidate, ui.issueScore = b, score
            end
            ui:drawTextureScaled(b.tex, x+2, y+2, w-4, ph-4, 1, 1, 1, 1)
        end
        T.tileFrame(ui, x, y, w, ph, accent, .55)
        color = accent
    elseif b.kind == "heading" then
        color = accent
        if w - b.rule > 4*u then
            T.rect(ui, x+b.rule, last-math.floor(h/2), w-b.rule, 1, accent, .44)
        end
    elseif b.notice then
        T.rect(ui, x, y, w, b.height, accent, .08)
        T.rect(ui, x, y, 3, b.height, accent)
        color = T.color.bright
    elseif b.key then
        b.keyBand[1], b.keyBand[2] = x, y
        T.label(ui, b.key, b.keyBand, accent, b.opts)
    elseif b.kind == "item" then
        T.rect(ui, x, y+math.floor((h-u)/2), u, u, accent)
    elseif b.salute then color = T.color.bright end
    local band = b.band
    band[1], band[2] = x+b.inset, y+b.top
    for _, text in ipairs(b.lines) do
        T.label(ui, text, band, color, b.opts)
        band[2] = band[2] + h
    end
    return last
end

--- A post's body as blocks for one text width: paragraphs, headings, list
--- items (marker color), pictures.
local function layoutBody(post, width, greeting)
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
            table.insert(blocks, {kind = "heading", text = trim(string.sub(s, 3))})
        elseif MARK[mark] and string.sub(s, 2, 2) == " " then
            flush()
            local indent = math.floor(T.fontH(T.fontText) * 0.9)
            local color = (mark == "*" and N.colorOf(post)) or T.color[MARK[mark]]
            table.insert(blocks, {kind = "item", color = color, indent = indent,
                copy = post.greetings and trim(string.sub(s, 2)), notice = mark == "!",
                                  lines = T.wrap(trim(string.sub(s, 2)), T.fontText, width - indent)})
        elseif mark == "@" then
            flush()
            -- (@banner and @art are the main menu's pictures of the post, not the body's;
            -- @dash is the car's dashboard itself, live - KnoxDashboard.newsDemo)
            local film = string.match(s, "^@film%s+([a-z]+)$")
            if film then
                local tex = N.filmPoster(film)
                if tex then table.insert(blocks, {kind = "image", tex = tex, film = film}) end
            elseif string.match(s, "^@dash") then
                local body, hot = string.match(s, "^@dash%s*(%a*)%s*(%a*)")
                dashes = dashes + 1
                table.insert(blocks, {kind = "dash", body = body, hot = hot == "hot", key = (post.title or "") .. "#" .. dashes})
            elseif string.match(s, "^@gen") then
                -- (@gen [worn]: the generator's window itself, live - KnoxGeneratorWindow.newsDemo)
                dashes = dashes + 1
                table.insert(blocks, {kind = "gen", worn = string.match(s, "^@gen%s+worn") ~= nil, key = (post.title or "") .. "#" .. dashes})
            elseif string.match(s, "^@vp") then
                -- (@vp [fridge]: Knox's crosshair panel itself, live - KnoxCrosshairDemo)
                dashes = dashes + 1
                table.insert(blocks, {kind = "vp", place = string.match(s, "^@vp%s*(%a*)"), key = (post.title or "") .. "#" .. dashes})
            elseif string.match(s, "^@open%s+settings") then
                -- (a button that opens Knox's settings window itself)
                table.insert(blocks, {kind = "open", what = "settings", text = getText("IGUI_Knox_NewsOpenSettings"), rect = {0, 0, 0, 0}})
            elseif not string.match(s, "^@banner") and not string.match(s, "^@art") and not string.match(s, "^@frame")
                    and not MENU_ONLY[string.match(s, "^@(%a+)") or ""] then
                local tex = getTexture("media/knox/news/" .. trim(string.sub(s, 2)))
                if tex then table.insert(blocks, {kind = "image", tex = tex}) end
            end
        else
            table.insert(para, s)
        end
    end
    flush()
    if post.greetings then return N.formatIssue(blocks, width) end
    return blocks
end

-- Page ----------------------------------------------------------------------------

function KnoxNews:new(x, y, w, h)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.listScroll = 0
    o.bodyScroll = 0
    return o
end

function KnoxNews:createChildren()
    self:reload()
end

function KnoxNews:reload()
    self.posts = N.load()
    self.selected = self.posts[1] and self.posts[1].roadmap and self.posts[2] or self.posts[1]
    self.blocks, self.bodyScroll, self.bar, self.barDrag = nil, 0, nil, nil
    if self.selected then N.markSeen(self.selected) end
end

--- Sizes from the cell: the feed column on the left, the post on the right.
function KnoxNews:metrics()
    local c, pad = T.cell, T.pad
    local m = self.m or {}
    m.listW = math.floor(c * 8.5)
    m.headH = T.fontH(T.fontHeader) + pad * 2
    m.cardH = T.fontH(T.fontTile) + T.fontH(T.fontText) * 2 + pad * 2
    m.cardGap = math.max(4, math.floor(c / 8))
    m.readX = pad + m.listW + pad * 2
    m.readW = self:getWidth() - m.readX - pad
    m.textW = math.min(m.readW - pad * 4, c * 22)   -- lines no longer than easy reading
    return m
end

function KnoxNews:select(post)
    -- the pinned post: its roadmap and Boosty over the whole screen, as the main menu shows
    -- it (the author, 2026-10-25) - this page's reader has none of that
    if post.roadmap and KnoxMenuNewsReader then
        KnoxMenuNewsReader.open(post)
        return
    end
    if post == self.selected then return end
    self.selected = post
    self.blocks, self.bodyScroll, self.bar, self.barDrag = nil, 0, nil, nil
    N.markSeen(post)
    getSoundManager():playUISound("UISelectListItem")
end

local function tagPlate(ui, x, y, tag, color)
    local f = T.fontTile
    local text = T.upper(tag)
    local w, h = T.measure(f, text) + 10, T.fontH(f) + 4
    T.rect(ui, x, y, w, h, color)
    T.text(ui, text, x + 5, y + 2, T.color.ink, f)
    return w
end

function KnoxNews:prerender()
    local W, H = self:getWidth(), self:getHeight()
    local m = self:metrics()
    self.m = m
    local pad = T.pad
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()

    -- panels, as the screen's columns
    T.rect(self, 0, 0, W, H, T.color.window)
    T.border(self, 0, 0, W, H, T.color.border)
    T.rect(self, m.readX - pad, 0, 1, H, T.color.border)

    -- feed: title, then the posts as cards (scrolls with the wheel)
    T.caps(self, getText("IGUI_Knox_News"), pad, pad, T.color.bright, T.fontHeader)
    T.textRight(self, tostring(#self.posts), pad + m.listW, pad + T.fontH(T.fontHeader) - T.fontH(T.fontText),
        T.color.dim, T.fontText)
    local listTop, listH = m.headH, H - m.headH - pad
    local pitch = m.cardH + m.cardGap
    local total = #self.posts * pitch
    self.listScroll = math.max(0, math.min(self.listScroll, total - listH))
    m.feedScroll, m.feedX, m.feedBottom = self.listScroll, pad, H - pad
    self:setStencilRect(0, listTop, m.readX - pad, listH)
    -- Equal card heights. Keep one neighbour for ink beyond a card's
    -- bounds and use the same pitch for clicks (author, 30 Dec 2026).
    local first = math.max(1, math.floor(self.listScroll / pitch))
    local last = math.min(#self.posts, math.ceil((self.listScroll + listH) / pitch) + 1)
    local y = listTop - self.listScroll + (first - 1) * pitch
    local r = self.cardRect or {}
    self.cardRect = r
    r[1], r[3], r[4] = pad, m.listW, m.cardH
    for i = first, last do
        local p = self.posts[i]
        r[2] = y
        local sel = p == self.selected
        local hot = over and T.inRect(mx, my, r) and my >= listTop
        T.rect(self, r[1], r[2], r[3], r[4], sel and T.color.header or T.color.cell)
        if hot and not sel then self:drawRect(r[1], r[2], r[3], r[4], 0.05, 1, 1, 1) end
        T.border(self, r[1], r[2], r[3], r[4], sel and N.colorOf(p) or T.color.border)
        if sel then T.rect(self, r[1], r[2], 3, r[4], N.colorOf(p)) end
        local cx, cy = r[1] + pad, r[2] + pad
        if p.tag ~= "" then tagPlate(self, cx, cy, tagText(p.tag), tagColor(p.tag)) end
        if not N.isSeen(p) then
            local d = math.max(6, math.floor(T.cell / 7))
            local c = T.color.accent
            local a = 0.55 + 0.45 * math.sin(getTimestampMs() / 1000 * math.pi * 1.6)
            self:drawRect(r[1] + r[3] - pad - d, cy + 2, d, d, a, c.r, c.g, c.b)
        end
        cy = cy + T.fontH(T.fontTile) + 6
        T.text(self, T.fit(p.title, T.fontText, r[3] - pad * 2), cx, cy, sel and T.color.bright or T.color.text, T.fontText)
        cy = cy + T.fontH(T.fontText)
        local meta = p.version ~= "" and (p.version .. "  " .. DOT .. "  " .. p.date) or p.date
        T.text(self, meta, cx, cy, T.color.dim, T.fontText)
        y = y + pitch
    end
    self:clearStencilRect()
    if #self.posts == 0 then
        T.text(self, getText("IGUI_Knox_NewsEmpty"), pad, listTop, T.color.dim, T.fontText)
    end

    -- the post
    local p = self.selected
    if not p then return end
    local pc = N.colorOf(p)
    local rx = m.readX + pad
    if p.greetings then
        m.textW = math.min(m.textW, T.cell * 16)
        rx = m.readX + math.floor((m.readW - m.textW) / 2)
    end
    local greeting = N.greeting(p)
    -- self.greeting resolves to N.greeting when the post has no greeting.
    -- Use a separate cache field so ordinary posts are not wrapped each frame.
    if not self.blocks or self.blocksW ~= m.textW or greeting ~= self.blocksGreeting
            or self.blocksFont ~= T.fontText or self.blocksHeader ~= T.fontHeader then
        self.blocksGreeting, self.blocksFont, self.blocksHeader = greeting, T.fontText, T.fontHeader
        self.blocks = layoutBody(p, m.textW, greeting)
        self.blocksW = m.textW
        self.titleLines = T.wrap(p.title, T.fontHeader, m.textW)
        self.issuePlaying = nil
    end
    local top = pad
    local viewH = H - top - pad
    self:setStencilRect(m.readX, top, W - m.readX, viewH)
    y = top - self.bodyScroll
    if p.greetings then
        local hh = #self.titleLines*T.fontH(T.fontHeader) + T.fontH(T.fontText) + 3*pad
        N.issueWash(self, rx-pad, top, m.textW+2*pad, viewH, 1)
        N.issueHeader(self, rx-pad, y, m.textW+2*pad, hh)
        y = y + pad
    end
    -- tag, version and date over the title
    local px = rx
    if p.tag ~= "" then px = px + tagPlate(self, rx, y + 2, tagText(p.tag), p.frameColor or tagColor(p.tag)) + 10 end
    local meta = p.version ~= "" and (p.version .. "  " .. DOT .. "  " .. p.date) or p.date
    T.text(self, meta, px, y + 2, p.greetings and T.color.bright or T.color.dim, T.fontText)
    y = y + T.fontH(T.fontText) + pad
    for _, l in ipairs(self.titleLines) do
        T.text(self, l, rx, y, T.color.bright, T.fontHeader)
        y = y + T.fontH(T.fontHeader)
    end
    y = y + pad
    T.rect(self, rx, y, m.textW, 2, pc)
    y = y + pad + 2
    local lh = T.fontH(T.fontText) + 4
    local low, high = top - lh, top + viewH + lh
    for _, b in ipairs(self.blocks) do
        if b.issue then
            y = N.drawIssueBlock(self, b, rx, y, top, top+viewH, pc)
        elseif b.kind == "text" then
            local nextY = y + #b.lines * lh
            if nextY > low and y < high then
                for _, l in ipairs(b.lines) do
                    if y > low and y < high then T.text(self, l, rx, y, T.color.text, T.fontText) end
                    y = y + lh
                end
            end
            y = nextY + math.floor(lh * 0.6)
        elseif b.kind == "heading" then
            y = y + math.floor(lh * 0.4)
            T.caps(self, b.text, rx, y, pc)
            y = y + T.fontH(T.fontCaps) + 4
            T.rect(self, rx, y, m.textW, 1, T.color.border)
            y = y + math.floor(lh * 0.5)
        elseif b.kind == "item" then
            local nextY = y + #b.lines * lh
            if nextY > low and y < high then
                if y > low then
                    local d = math.max(6, math.floor(T.fontH(T.fontText) / 3))
                    T.rect(self, rx + 2, y + math.floor((T.fontH(T.fontText) - d) / 2) + 1, d, d, b.color)
                end
                for _, l in ipairs(b.lines) do
                    if y > low and y < high then N.drawMarked(self, l, rx + b.indent, y, T.color.text, T.fontText) end
                    y = y + lh
                end
            end
            y = nextY + 2
        elseif b.kind == "image" then
            local tw, th = b.tex:getWidth(), b.tex:getHeight()
            local w = math.min(m.textW, tw)
            local h = math.floor(th * w / math.max(1, tw))
            T.rect(self, rx - 2, y - 2, w + 4, h + 4, T.color.cell)
            if y + h > top and y < top + viewH and b.tex:isReady() then
                if b.film and knoxNewsFilm and T.animOn() then knoxNewsFilm(b.film, b.tex) end
                self:drawTextureScaled(b.tex, rx, y, w, h, 1, 1, 1, 1)
            end   -- (not before it is read: red-white squares, 2026-10-25)
            T.border(self, rx - 2, y - 2, w + 4, h + 4, T.color.border)
            y = y + h + pad
        elseif b.kind == "dash" and KnoxDashboard and KnoxDashboard.newsDemo then
            local d = KnoxDashboard.newsDemo(self, b.key, b.body, b.hot)
            local _, h = d:demoSize(m.textW)
            self.dashView = self.dashView or {0, 0, 0, 0}
            local v = self.dashView
            v[1], v[2], v[3], v[4] = m.readX, top, W - m.readX, viewH
            d:hostAt(self, rx, y, v)
            y = y + h + pad
        elseif b.kind == "gen" and KnoxGeneratorWindow and KnoxGeneratorWindow.newsDemo then
            local d = KnoxGeneratorWindow.newsDemo(self, b.key, b.worn)
            local _, h = d:demoSize(m.textW)
            self.dashView = self.dashView or {0, 0, 0, 0}
            local v = self.dashView
            v[1], v[2], v[3], v[4] = m.readX, top, W - m.readX, viewH
            d:hostAt(self, rx, y, v)
            y = y + h + pad
        elseif b.kind == "open" then
            local r = b.rect
            local bw, bh = T.buttonW(b.text) + pad * 2, math.floor(T.cell * 0.7)
            r[1], r[2], r[3], r[4] = rx, y, bw, bh
            b.shown = y + bh > top and y < top + viewH
            if b.shown then
                openOpts.hover = T.inRect(self:getMouseX(), self:getMouseY(), r)
                T.button(self, r, b.text, openOpts)
            end
            y = y + bh + pad
        elseif b.kind == "vp" and KnoxCrosshair and KnoxCrosshair.newsDemo then
            local d = KnoxCrosshair.newsDemo(self, b.key, b.place)
            local _, h = d:demoSize(m.textW)
            self.dashView = self.dashView or {0, 0, 0, 0}
            local v = self.dashView
            v[1], v[2], v[3], v[4] = m.readX, top, W - m.readX, viewH
            d:hostAt(self, rx, y, v)
            y = y + h + pad
        end
    end
    self:clearStencilRect()
    if p.greetings then N.playIssue(self) end
    -- how far the post can scroll; a bar when it's longer than the view
    local contentH = y + self.bodyScroll - top
    self.bodyMax = math.max(0, contentH - viewH)
    if self.bodyScroll > self.bodyMax then self.bodyScroll = self.bodyMax end
    if contentH > viewH then
        local barH = math.max(T.cell, math.floor(viewH * viewH / contentH))
        -- taken by the mouse: the knob dragged, a click on the track brings it there
        local drag = self.barDrag
        if drag and not isMouseButtonDown(0) then
            drag = nil
            self.barDrag = nil
        end
        if drag then
            local f = (my - drag.grab - top) / math.max(1, viewH - barH)
            self.bodyScroll = N.issueScroll(self, self.bodyScroll, math.max(0, math.min(self.bodyMax, f * self.bodyMax)))
        end
        local barY = top + math.floor(self.bodyScroll / self.bodyMax * (viewH - barH))
        self.bar = self.bar or {track = {}}
        local track = self.bar.track
        track[1], track[2], track[3], track[4] = W - 18, top, 18, viewH
        self.bar.knobY, self.bar.knobH = barY, barH
        local hot = drag or (over and T.inRect(mx, my, self.bar.track))
        local c = p.frameColor or (hot and T.color.accent or T.color.tileEdge)
        if hot and p.frameColor then c = {r = c.r + (1 - c.r) * 0.35, g = c.g + (1 - c.g) * 0.35, b = c.b + (1 - c.b) * 0.35} end
        self:drawRect(W - (hot and 8 or 6), barY, hot and 5 or 3, barH, 1, c.r, c.g, c.b)
    else
        self.bar, self.barDrag = nil, nil
    end
end

function KnoxNews:onMouseDown(x, y)
    for _, bl in ipairs(self.blocks or {}) do
        if bl.kind == "open" and bl.shown and T.inRect(x, y, bl.rect) then
            if bl.what == "settings" and KnoxSettings and not KnoxSettings.instance then KnoxSettings.open() end
            getSoundManager():playUISound("UIActivateButton")
            return true
        end
    end
    local b = self.bar
    if b and T.inRect(x, y, b.track) then
        local onKnob = y >= b.knobY and y < b.knobY + b.knobH
        self.barDrag = {grab = onKnob and (y - b.knobY) or math.floor(b.knobH / 2)}
        return true
    end
    local m = self.m
    if m and m.feedX and x >= m.feedX and x < m.feedX + m.listW and y >= m.headH and y < m.feedBottom then
        local at, pitch = y - m.headH + m.feedScroll, m.cardH + m.cardGap
        local row = math.floor(at / pitch)
        local post = self.posts[row + 1]
        if post and at - row * pitch < m.cardH then self:select(post) end
    end
    return true
end

function KnoxNews:onMouseWheel(del)
    local m = self.m
    if not m then return true end
    local step = T.cell
    if self:getMouseX() < m.readX - T.pad then
        self.listScroll = math.max(0, self.listScroll + del * (m.cardH + m.cardGap))
    else
        self.bodyScroll = N.issueScroll(self, self.bodyScroll, math.max(0, math.min(self.bodyMax or 0, self.bodyScroll + del * step)))
    end
    return true
end

function KnoxNews:onRightMouseUp(x, y) return true end

return KnoxNews
