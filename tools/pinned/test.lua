-- The pinned post (Boosty and the roadmap, the author 2026-10-25) on the game's Lua with
-- tools/pinned/stubs.lua: the news file puts it first with its roadmap, every card opens
-- an update of the file, the panels draw over the opening's whole run without a clip left
-- on or nested, the drag scrolls, a click opens the update's own post, no card left out
-- while the mouse goes from card to card, the button and the coin open Boosty, a second opening runs twice as fast.
local N, M, P, B = KnoxNews, KnoxRoadmap, KnoxPinned, KnoxNewsBack
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info and (": " .. tostring(info)) or "")) end
end
local function run(name, f)
    local ok, err = pcall(f)
    check(name, ok, err)
end

local W, H = 1920, 1080
local px, top, pw, ph = 40, 120, 1100, 860
local function frame(st, post, scroll)
    local h = P.drawLeft(UI, post, st, px, top, pw, ph, scroll or 0)
    P.drawRight(UI, px + pw + 20, top, 700, ph)
    P.cardShine(UI, 60, 140, 300, 180)
    B.drawStrip(UI, "road", px + 2, top + 2, pw - 4, ph - 4, N.PINNED_COLOR, 0, top + 300, 40, 1)
    if STENCIL.level ~= 0 then STENCIL.left = STENCIL.left + 1 STENCIL.level = 0 UI.knoxClip = nil end
    return h
end
local function frames(st, post, n, ms)
    local h
    for _ = 1, n do
        clock = clock + (ms or 16)
        h = frame(st, post)
    end
    return h
end

local posts, pin
run("the news file", function()
    posts = N.load()
    for _, post in ipairs(posts) do if post.roadmap then pin = post end end
    check("posts", #posts > 5, #posts)
    check("pinned first", N.isPinned(posts[1]) and posts[1].greetings and not posts[1].roadmap)
    check("old roadmap unpinned", pin and not N.isPinned(pin))
    local only = 0
    for _, p in ipairs(posts) do if N.isPinned(p) then only = only + 1 end end
    check("one pinned", only == 1, only)
    local rows = N.road(pin)
    check("14 stages", #rows == 14, #rows)
    local now, nowI = N.roadNow(pin)
    check("now", now ~= nil and nowI == 11, nowI)
    check("id by the last stage", pin.id == "pinned|" .. now.date .. "|" .. now.version, pin.id)
    for i, r in ipairs(rows) do
        if r.future then
            check("future without a date " .. i, r.date == "", r.date)
        else
            check("a date " .. i, string.match(r.date, "^%d%d%.%d%d$") ~= nil, r.date)
        end
        if r.link ~= "" then check("link " .. i .. " opens a post", N.byTitle(r.link) ~= nil, r.link) end
    end
    for _, b in ipairs(pin.body) do
        if string.match(b, "^%s*@boosty") then pin.hasBoosty = true end
    end
    check("Boosty in the post", pin.hasBoosty)
end)

local st
run("the opening, in full", function()
    T = KnoxTheme
    T.settings["news.roadSeen"] = nil
    st = {}
    MOUSE.x, MOUSE.y, MOUSE.down = -1, -1, false
    local h = frames(st, pin, 1)
    check("drawn", DRAWN.label > 0 and DRAWN.rect > 0)
    check("body height", type(h) == "number" and h > 400, h)
    check("first opening: full speed", st.road.K == 1, st.road.K)
    check("seen kept", T.settings["news.roadSeen"] ~= nil and SAVED == 1, SAVED)
    check("view set", UI.view and UI.view[4] > 0)
    check("the lane placed", st.road.rect and st.road.rect[3] > 0)
    -- the head runs for its time, then it is free
    frames(st, pin, 600, 16)
    check("run ended", st.road.free == true)
    check("want at the end", st.road.want == st.road.final, tostring(st.road.want) .. " " .. tostring(st.road.final))
end)

run("hover, a click on a card: its own post", function()
    local r = st.road
    -- the mouse over each card in turn until one is hovered
    local hit
    local lane = r.rect
    for x = lane[1] + 10, lane[1] + lane[3] - 10, 20 do
        for y = lane[2] + 10, lane[2] + lane[4] - 10, 20 do
            MOUSE.x, MOUSE.y = x, y
            frames(st, pin, 1)
            if r.hover then hit = {x, y} break end
        end
        if hit then break end
    end
    check("a card hovered", hit ~= nil)
    if not hit then return end
    -- (the reader's: the card's post kept, opened the next frame)
    local opened
    r.onOpen = function(row) opened = row st.openPost = N.byTitle(row.src.link) end
    check("press taken", M.onMouseDown(r, hit[1], hit[2]))
    MOUSE.down = true
    frames(st, pin, 2)
    MOUSE.down = false
    frames(st, pin, 1)
    check("opened", opened ~= nil)
    check("a card with its post", opened and opened.src.link ~= "")
    check("its real post", st.openPost ~= nil and st.openPost.title == opened.src.link and not N.isPinned(st.openPost))
    st.openPost = nil
end)

run("the mouse from card to card: every card drawn every frame", function()
    local r = st.road
    local lane = r.rect
    -- cards drawn = previews drawn (every past card has one)
    local pv = 0
    local orig = UI.drawTextureScaled
    UI.drawTextureScaled = function(self, tex, ...)
        if tex and tex.path and string.find(tex.path, "news/road/", 1, true) then pv = pv + 1 end
        return orig(self, tex, ...)
    end
    MOUSE.x, MOUSE.y = -1, -1
    frames(st, pin, 40)
    pv = 0
    frames(st, pin, 1)
    local base = pv
    check("previews seen", base > 0, base)
    local low, hovered = base, {}
    for x = lane[1] + 20, lane[1] + lane[3] - 20, 9 do
        for _, y in ipairs({lane[2] + 60, lane[2] + 330}) do
            MOUSE.x, MOUSE.y = x, y
            for _ = 1, 2 do
                pv = 0
                frames(st, pin, 1)
                if pv < low then low = pv end
                if r.hover then hovered[r.hover] = true end
            end
        end
    end
    UI.drawTextureScaled = orig
    local n = 0
    for _ in pairs(hovered) do n = n + 1 end
    check("several cards hovered", n >= 2, n)
    check("no card left out", low >= base, low .. " of " .. base)
    MOUSE.x, MOUSE.y = -1, -1
    frames(st, pin, 40)
end)

run("drag and wheel", function()
    local r = st.road
    local lane = r.rect
    r.want = r.maxS / 2
    local w0 = r.want
    local x, y = lane[1] + lane[3] / 2, lane[2] + 3
    MOUSE.x, MOUSE.y = x, y
    check("press", M.onMouseDown(r, x, y))
    MOUSE.down = true
    MOUSE.x = x - 200
    frames(st, pin, 2)
    check("dragged", r.want > w0, tostring(r.want) .. " vs " .. tostring(w0))
    MOUSE.down = false
    frames(st, pin, 1)
    check("not a click", st.subOpen ~= true)
    local w1 = r.want
    check("wheel", M.onMouseWheel(r, x, y, -1))
    check("wheel moved", r.want < w1)
    check("wheel outside", not M.onMouseWheel(r, -50, -50, 1))
    frames(st, pin, 60)
end)

run("the lane uses fresh, visible coordinates for both ends of a click", function()
    local r, view = M.new(pin), {0, 0, 600, 464}
    local opened
    r.onOpen = function(row) opened = row.i end
    local function draw()
        clock = clock + 16
        M.draw(UI, r, 0, 0, view[3], view)
    end
    MOUSE.x, MOUSE.y, MOUSE.down = 150, 100, false
    clock = clock + 20000
    draw()
    r.sx, r.want = 0, 0
    draw()
    check("first card visible", r.hover == 1)
    M.onMouseDown(r, 310, 320)
    MOUSE.x, MOUSE.y = 310, 320
    draw()
    check("press between frames picks the second card", opened == 2, opened)
    opened = nil
    M.onMouseDown(r, 310, 320)
    MOUSE.y = 500
    draw()
    check("release outside without a move frame", not opened)
    opened = nil
    MOUSE.y = 320
    draw()
    M.onMouseDown(r, 310, 320)
    MOUSE.y, MOUSE.down = 340, true
    draw()
    MOUSE.y, MOUSE.down = 320, false
    draw()
    check("vertical drag inside one card is not a click", not opened)
    opened = nil
    M.onMouseDown(r, 310, 320)
    view[4] = 100
    draw()
    check("release in the clipped part", not opened and not M.onMouseDown(r, 310, 320))
    M.onMouseDown(r, 150, 20)
    MOUSE.down, view[2] = true, 600
    draw()
    check("hidden lane cancelled the drag", not r.down and not M.onMouseWheel(r, 150, 20, 1))
    MOUSE.down, view[2], view[4] = false, 0, 464
    draw()
    r.sx, r.want = r.maxS, r.maxS
    M.onMouseDown(r, 310, 320)
    MOUSE.down, view[3] = true, r.trackW + 100
    draw()
    check("resize clamped the offset and cancelled the drag", r.maxS == 0 and r.want == 0 and r.sx == 0 and not r.down)
    MOUSE.x, MOUSE.y, MOUSE.down = -1, -1, false
    local seen, saves = T.settings["news.roadSeen"], SAVED
    M.new({road = {}})
    check("a missing lane preserves the last valid visit", seen ~= "" and T.settings["news.roadSeen"] == seen and SAVED == saves)
    T.settings["news.roadSeen"], SAVED = seen, saves
end)

run("a narrow lane draws both partial cards and skips distant labels", function()
    local r, view = M.new(pin), {0, 0, 330, 464}
    clock = clock + 20000
    M.draw(UI, r, 0, 0, 330, view)
    r.sx, r.want = 200, 200
    local original, titles = T.label, {}
    T.label = function(ui, s, ...)
        titles[s] = true
        return original(ui, s, ...)
    end
    M.draw(UI, r, 0, 0, 330, view)
    T.label = original
    check("both edge cards", titles[r.rows[1].src.title] and titles[r.rows[3].src.title])
    check("far end skipped", not titles[r.rows[#r.rows].src.title])
end)

run("the button and the coin open Boosty", function()
    MOUSE.x, MOUSE.y = -1, -1
    frames(st, pin, 1)
    check("button placed", st.btn and st.btn[3] > 0)
    local n = #OPENED
    P.openBoosty()
    check("opened", #OPENED == n + 1 and OPENED[#OPENED] == "https://boosty.to/knoxinventory/donate", OPENED[#OPENED])
    check("Discord's button under Boosty's, of its width", st.btn2 and st.btn2[1] == st.btn[1] and st.btn2[3] == st.btn[3] and st.btn2[2] >= st.btn[2] + st.btn[4])
    P.openDiscord()
    check("opened Discord", #OPENED == n + 2 and OPENED[#OPENED] == "https://discord.gg/HKpREqdDqD", OPENED[#OPENED])
end)

run("scrolled: the lane leaves the view cleanly", function()
    for sc = 0, 1200, 37 do
        clock = clock + 16
        frame(st, pin, sc)
    end
end)

run("a second opening: twice as fast", function()
    local st2 = {}
    frames(st2, pin, 1)
    check("K", st2.road.K == 0.5, st2.road.K)
    check("not saved again", SAVED == 1, SAVED)
end)

run("small screen", function()
    KnoxTheme.cell = 32
    local st3 = {}
    for _ = 1, 200 do clock = clock + 33 P.drawLeft(UI, pin, st3, 10, 60, 600, 500, 0) P.drawRight(UI, 620, 60, 300, 500) end
    if STENCIL.level ~= 0 then STENCIL.left = STENCIL.left + 1 STENCIL.level = 0 UI.knoxClip = nil end
    KnoxTheme.cell = 48
end)

run("the night road alone", function()
    for _ = 1, 100 do clock = clock + 16 B.draw(UI, "road", 0, 0, 1000, 800, N.PINNED_COLOR, 0) end
end)

run("the reader: a card's post, back to the roadmap as it was, without a cut", function()
    local R = KnoxMenuNewsReader
    -- (the end of a frame: what R:render does after the post is drawn)
    local function endFrames(n)
        for _ = 1, n do clock = clock + 16 local o = R.instance if o then o:render() end end
    end
    R.open(pin)
    local o = R.instance
    check("pinned open", o ~= nil and o.pin ~= nil and o.back == nil)
    local road = o.pin.road
    road.want, o.scroll = 300, 120
    o.panel, o.artRect = {40, 120, 1100, 860}, {1160, 120, 700, 860}
    local p = N.byTitle(N.road(pin)[3].link)
    check("a real post", p ~= nil and not N.isPinned(p))
    -- (what prerender does with a clicked card)
    o:switch(p, {post = pin, pin = o.pin, scroll = o.scroll})
    local d0 = DRAWN.rect
    endFrames(1)
    check("still the pinned one, sinking", R.instance == o and DRAWN.rect > d0)
    check("no clicks on its way out", o:onMouseDown(500, 500) == true and R.instance == o)
    endFrames(10)
    local o2 = R.instance
    check("its post open", o2 ~= o and o2.post == p and o2.pin == nil and o2.back ~= nil)
    check("the pinned one gone", UIM[o] == nil and UIM[o2] == true)
    check("coming up", o2.fadeInAt ~= nil)
    o2.panel, o2.artRect = o.panel, o.artRect
    endFrames(15)
    check("up", o2.fadeInAt == nil)
    R.leave()
    check("going back, not cut", R.instance == o2 and o2.switchTo ~= nil)
    endFrames(10)
    local o3 = R.instance
    check("back on the pinned post", o3 ~= nil and o3 ~= o2 and o3.post == pin)
    check("its roadmap as left", o3.pin and o3.pin.road == road and road.want == 300, road.want)
    check("scrolled as left", o3.scroll == 120, o3.scroll)
    check("no way back from it", o3.back == nil)
    R.leave()
    check("closed", R.instance == nil)
    -- a post opened from the list closes at once
    R.open(p)
    R.leave()
    check("from the list: closed", R.instance == nil)
end)

run("pictures not read yet: none drawn (no red-white squares)", function()
    READY = false
    local st4 = {}
    local tex0 = DRAWN.tex
    for _ = 1, 60 do
        clock = clock + 16
        P.drawLeft(UI, pin, st4, px, top, pw, ph, 0)
        P.drawRight(UI, px + pw + 20, top, 700, ph)
        P.cardShine(UI, 60, 140, 300, 180)
    end
    if STENCIL.level ~= 0 then STENCIL.left = STENCIL.left + 1 STENCIL.level = 0 UI.knoxClip = nil end
    local what = {}
    for k, n in pairs(UNREAD) do table.insert(what, k .. " x" .. n) end
    check("nothing drawn from a picture", DRAWN.tex == tex0, table.concat(what, ", "))
    READY = true
end)

-- the coin and "thank you" of a winter post (the author, 2026-11-05: in the Ice style); the pinned
-- post's stay gold
run("the right panel's look", function()
    local function drawn(look)
        local seen = {caps = {}, tex = {}, colors = {}, cell = nil}
        local sp, q, r = T.spaced, T.quad, T.rect
        T.spaced = function(ui, s, rr, c, o) table.insert(seen.caps, {s, c}) return sp(ui, s, rr, c, o) end
        T.quad = function(ui, tx, x1, y1, x2, y2, x3, y3, x4, y4, c, a)
            seen.tex[tx.path] = true
            seen.colors[c] = true
            return q(ui, tx, x1, y1, x2, y2, x3, y3, x4, y4, c, a)
        end
        T.rect = function(ui, x, y, w, h, c) seen.cell = seen.cell or c return r(ui, x, y, w, h, c) end
        P.drawRight(UI, 620, 60, 700, 860, look)
        T.spaced, T.quad, T.rect = sp, q, r
        return seen
    end
    local base = "media/ui/knoxmenu/pinned/"
    local gold, ice = drawn(nil), drawn(P.ICE)
    check("gold: its own face", gold.tex[base .. "logo.png"] and not gold.tex[base .. "logo_winter.png"])
    check("gold: the skin's caption, then gold", gold.caps[1][2] == T.color.bright and gold.caps[2][2] == N.PINNED_COLOR)
    check("gold: the skin's ground", gold.cell == T.color.cell)
    check("ice: its own face", ice.tex[base .. "logo_winter.png"] and not ice.tex[base .. "logo.png"])
    check("ice: both captions, the same words", #ice.caps == 2 and ice.caps[1][1] == gold.caps[1][1] and ice.caps[2][1] == gold.caps[2][1])
    check("ice: its caption's colours", ice.caps[1][2] == P.ICE.bright and ice.caps[2][2] == P.ICE.color)
    check("ice: its ground", ice.cell == P.ICE.cell)
    check("ice: its edge, both tones", ice.colors[P.ICE.edgeLight] and ice.colors[P.ICE.edgeDark])
    local warm = 0
    for c in pairs(ice.colors) do
        if c.r > c.b and c ~= P.ICE.color then warm = warm + 1 end
    end
    check("ice: nothing warm", warm == 0, warm)
    for _ = 1, 40 do clock = clock + 250 P.drawRight(UI, 620, 60, 700, 860, P.ICE) end
    check("no clip left", STENCIL.level == 0, STENCIL.level)
end)

run("at the start every picture asked for", function()
    local asked = {}
    local orig = getTexture
    getTexture = function(path) asked[path] = true return orig(path) end
    P.preload()
    getTexture = orig
    check("banner", asked["media/ui/knoxmenu/pinned/banner.png"])
    check("the ice coin's face", asked["media/ui/knoxmenu/pinned/logo_winter.png"])
    check("glints", asked["media/ui/knoxmenu/pinned/glint_00.png"] and asked["media/ui/knoxmenu/pinned/glint_31.png"])
    check("stage digits", asked["media/ui/knoxmenu/pinned/stage_9.png"])
    check("disc", asked["media/ui/knoxdash/disc.png"])
    local pv = 0
    for _, r in ipairs(N.road(pin)) do
        if r.preview ~= "" then
            pv = pv + 1
            check("preview " .. r.preview, asked[M.previewPath(r.preview)])
        end
    end
    check("previews", pv >= 10, pv)
end)

-- (the menu's fps, the author 2026-10-25: a fade strip draws only its rows of the road's
-- pictures, not each whole picture under a stencil - and the same ones the road drew)
run("a fade strip: its rows of the road's pictures", function()
    local full, parts, scaled = {}, {}, 0
    local oS, oP = UI.drawTextureScaled, UI.javaObject.DrawSubTextureRGBA
    UI.drawTextureScaled = function(self, t, x, y, w, h, ...)
        scaled = scaled + 1
        table.insert(full, {math.floor(x), math.floor(y), math.floor(w), math.floor(h)})
        return oS(self, t, x, y, w, h, ...)
    end
    UI.javaObject.DrawSubTextureRGBA = function(self, t, sx, sy, sw, sh, x, y, w, h, ...)
        table.insert(parts, {x, y, w, h})
        return oP(self, t, sx, sy, sw, sh, x, y, w, h, ...)
    end
    clock = clock + 16
    B.draw(UI, "road", px + 2, top + 2, pw - 4, ph - 4, N.PINNED_COLOR, 0)
    for _, sy in ipairs({top + 2, top + 61, top + 400, top + ph - 5}) do
        scaled = 0
        for i = #parts, 1, -1 do parts[i] = nil end
        B.drawStrip(UI, "road", px, top, pw, ph, N.PINNED_COLOR, 0, sy, 3, 0.5)
        local want = 0
        for _, r in ipairs(full) do
            if r[2] < sy + 3 and r[2] + r[4] > sy and r[1] < px + pw - 2 and r[1] + r[3] > px + 2 then want = want + 1 end
        end
        local inside = true
        for _, r in ipairs(parts) do
            if r[2] < sy or r[2] + r[4] > sy + 3 or r[1] < px + 2 or r[1] + r[3] > px + pw - 2 then inside = false end
        end
        check("no whole picture in strip " .. sy, scaled == 0, scaled)
        check("every picture's part in strip " .. sy, #parts == want and want > 0, #parts .. " of " .. want)
        check("parts inside strip " .. sy, inside)
    end
    UI.drawTextureScaled, UI.javaObject.DrawSubTextureRGBA = oS, oP
end)

-- every post from now on (the author, 2026-11-05): the pinned post's head and Boosty, a backdrop
-- of its own, the live inventory and menu on R, the scribbled-out words
run("a post in the pinned style, whole", function()
    local R = KnoxMenuNewsReader
    local winter
    for _, p in ipairs(N.posts or N.load()) do
        if string.find(table.concat(p.body, "|"), "@back blizzard", 1, true) then winter = p break end   -- (the winter post: update 12 is pinned-style too)
    end
    check("there is one", winter ~= nil)
    if not winter then return end
    -- what the reader draws with, here
    for k, v in pairs(UI) do if type(v) == "function" and not ISPanel[k] then ISPanel[k] = v end end
    ISPanel.javaObject = UI.javaObject
    function ISPanel:getWidth() return self.width end
    function ISPanel:getHeight() return self.height end
    T.pad = 8
    local texts = {}
    local function say(ui, s) table.insert(texts, s) DRAWN.label = DRAWN.label + 1 end
    function T.text(ui, s) say(ui, s) end
    function T.textCentre(ui, s) say(ui, s) end
    function T.marquee() end
    function T.keyHint(ui, x, y, key, label) say(ui, key) say(ui, label) return x end
    function T.mix(a, b, k) return {r = a.r + (b.r - a.r) * k, g = a.g + (b.g - a.g) * k, b = a.b + (b.b - a.b) * k} end
    function T.anim(k) return k end
    function isKeyDown() return false end
    Keyboard = {KEY_ESCAPE = 1}
    local live = {hosted = 0, rblock = 0}
    KnoxNewsLive = live
    function live.gridSize() return 389, 101 end
    function live.hostGrid(host, x, y, view) live.hosted = live.hosted + 1 live.at = {x, y} live.view = view end
    function live.drawRBlock(host, centre, y, view, c) live.rblock = live.rblock + 1 live.color = c return 30 end
    function live.onEsc() return live.took == true end

    R.open(winter)
    local o = R.instance
    MOUSE.x, MOUSE.y = -1, -1
    clock = clock + 16
    o:prerender()
    clock = clock + 16
    o:prerender()
    o:render()
    check("its style is read", winter.pinstyle == true and winter.back == "blizzard" and winter.frameColor ~= nil)
    check("the coin on the right, no picture, its banner named", winter.artThanks == true and winter.artFile == nil and winter.bannerFile == "u11_bar_banner.png", winter.artFile)
    local kinds = {}
    for _, b in ipairs(o.blocks) do kinds[b.kind] = (kinds[b.kind] or 0) + 1 end
    check("Boosty, the grid and the menu on R, once each", kinds.boosty == 1 and kinds.inv == 1 and kinds.rmenu == 1)
    check("Boosty comes first", o.blocks[1].kind == "boosty", o.blocks[1].kind)
    check("the live blocks asked for", live.hosted >= 2 and live.rblock >= 2, live.hosted)
    check("in the post's colour", live.color == winter.frameColor)
    check("the plate in the post's colour, its own logo", o.support.color == winter.frameColor and o.support.logo == "logo_clean_128_winter")
    local tags = 0
    for _, s in ipairs(texts) do if string.sub(s, 1, 1) == "@" then tags = tags + 1 end end
    check("no tag shows as text", tags == 0, tags)
    local tilde = 0
    for _, s in ipairs(texts) do if string.find(s, "~", 1, true) then tilde = tilde + 1 end end
    check("no ~ shows as text", tilde == 0, tilde)
    check("it scrolls", o.scrollMax > 0, o.scrollMax)

    -- scrolled: the fades paint the snow back
    o.scroll = 300
    for _ = 1, 40 do
        clock = clock + 16
        o:prerender()
        o:render()
    end
    check("all drawn with no clip left", STENCIL.level == 0, STENCIL.level)
    STENCIL.level = 0

    -- the plate's button
    o.scroll = 0
    MOUSE.x, MOUSE.y = 10, 10
    clock = clock + 16
    o:prerender()
    local btn = o.support.btn
    check("its button placed", btn ~= nil and btn[3] > 0)
    local before = #OPENED
    MOUSE.x, MOUSE.y = btn[1] + 3, btn[2] + 3
    clock = clock + 16
    o:prerender()
    o:onMouseDown(MOUSE.x, MOUSE.y)
    check("a click: Boosty, and the post stays", #OPENED == before + 1 and R.instance == o)
    local btn2 = o.support.btn2
    check("the Discord button placed", btn2 ~= nil and btn2[3] > 0)
    MOUSE.x, MOUSE.y = btn2[1] + 3, btn2[2] + 3
    clock = clock + 16
    o:prerender()
    o:onMouseDown(MOUSE.x, MOUSE.y)
    check("a click: Discord, and the post stays", OPENED[#OPENED] == "https://discord.gg/HKpREqdDqD" and R.instance == o, OPENED[#OPENED])
    MOUSE.x, MOUSE.y = -1, -1

    -- the live post's context menu has the clicks
    live.menuUp = true
    o:onMouseDown(1, 1)
    check("past the menu: the post stays", R.instance == o and o.switchTo == nil)
    live.menuUp, live.took = false, true
    o:onRightMouseUp(1, 1)
    check("the right button with the menu up: the post stays", R.instance == o)
    live.took = false
    o:onRightMouseUp(1, 1)
    check("with no menu it leaves, as always", R.instance == nil)

    -- update 12 "No limit" (2026-11-15): its gear, its own picture, its two live grids
    local u12
    for _, p in ipairs(N.posts or N.load()) do
        if string.find(table.concat(p.body, "|"), "@back gear", 1, true) then u12 = p break end
    end
    check("update 12's post is there", u12 ~= nil)
    if u12 then
        local asked, busyAsked = {}, 0
        function live.hostBlock(host, world, centre, y, view) asked[world] = (asked[world] or 0) + 1 return 120 end
        function live.busy() busyAsked = busyAsked + 1 return true end
        function live.onHostDown() return false end
        STENCIL.level, UI.knoxClip = 0, nil
        R.open(u12)
        local p = R.instance
        MOUSE.x, MOUSE.y = -1, -1
        for _ = 1, 2 do
            clock = clock + 16
            p:prerender()
            p:render()
        end
        check("its gear, its tech colour, its own picture", u12.back == "gear" and u12.frameColor ~= nil and u12.artFile == "u12_art_" .. (lang or "ru") .. ".png", u12.artFile)
        local k = {}
        for _, b in ipairs(p.blocks) do if b.kind == "live" then k[b.world] = (k[b.world] or 0) + 1 end end
        check("the backpack with the floor and the guns, once each", k.free == 1 and k.parts == 1)
        check("both live grids asked for", (asked.free or 0) >= 2 and (asked.parts or 0) >= 2)
        check("its backdrop asks whether they are used", busyAsked >= 1, busyAsked)
        R.leave()
    end
    KnoxNewsLive = nil
    STENCIL.level, UI.knoxClip = 0, nil
    if o.knoxClip then o.knoxClip = nil end
end)

run("the scribble: no words, the pen's strokes", function()
    local quads = 0
    local t0 = UI.javaObject.DrawTexture
    UI.javaObject.DrawTexture = function(self, tex, ...) quads = quads + 1 return t0(self, tex, ...) end
    local out = {}
    local tw = T.text
    T.text = function(ui, s, x) table.insert(out, {s, x}) end
    N.drawMarked(UI, "a line", 10, 0, T.color.text, T.fontText)
    check("no scribble: as it is", #out == 1 and out[1][1] == "a line" and quads == 0)
    out = {}
    N.drawMarked(UI, "fourth - ~~~~~~~~.", 10, 0, T.color.text, T.fontText)
    check("the words before and after", #out == 2 and out[1][1] == "fourth - " and out[2][1] == ".")
    check("after the pen's 58 px", out[2][2] == 10 + T.measure(T.fontText, "fourth - ") + 58, out[2][2])
    check("the pen drew", quads > 30, quads)
    out = {}
    N.drawMarked(UI, "you can ~~~~~~~~~~~~~.", 10, 0, T.color.text, T.fontText)
    check("thirteen: the long one", out[2][2] == 10 + T.measure(T.fontText, "you can ") + 96, out[2][2])
    T.text = tw
    UI.javaObject.DrawTexture = t0
end)

run("Christmas first open", function()
    local entry = posts[1]
    local reader = KnoxMenuNewsReader
    local hooks = Events.OnPreUIDraw.hooks
    local tryOpen = hooks[#hooks]
    local saved, oldOn, oldChoice = MainScreen.instance, T.on, T.choice
    T.on = function() return false end
    T.choice = function() return "hide" end
    local function yes() return true end
    MainScreen.instance = {getIsVisible = yes, bottomPanel = {getIsVisible = yes}}
    N.markUnseen(entry)
    N.markSeen({id = "|" .. entry.date .. "|" .. entry.title})
    reader.close()
    check("draft is distinct", not N.isSeen(entry), entry.id)
    MainScreen.instance.checkSavefileModal = {}
    tryOpen()
    check("waits while asking about a save", not reader.instance and hooks[#hooks] == tryOpen)
    MainScreen.instance.checkSavefileModal = nil
    tryOpen()
    check("one-time hook leaves the frame", hooks[#hooks] ~= tryOpen)
    check("opens with cards and menu disabled", reader.instance and reader.instance.post.id == entry.id, reader.instance and reader.instance.post.id or "closed")
    check("new key saved", N.isSeen(entry) and N.isSeen(N.load()[1]))
    reader.close()
    tryOpen()
    check("once", not reader.instance)
    MainScreen.instance, T.on, T.choice = saved, oldOn, oldChoice
    check("Christmas Eve", N.greetingIndex(20261224) == 1)
    check("Christmas Day", N.greetingIndex(20261225) == 2)
    check("Boxing Day", N.greetingIndex(20261226) == 3)
    check("archive", N.greetingIndex(20270101) == 3)
end)

run("Christmas films", function()
    local reader = KnoxMenuNewsReader
    local entry
    for _, p in ipairs(N.posts or N.load()) do
        if string.find(table.concat(p.body, "|"), "@film holiday", 1, true) then entry = p break end
    end
    assert(entry, "no Christmas post")
    reader.open(entry)
    local o = reader.instance
    MOUSE.x, MOUSE.y = -1, -1
    clock = clock + 16
    local orig, ani = knoxNewsFilm, T.animOn
    local seen = {}
    knoxNewsFilm = function(name, tex) seen[name] = tex end
    o:prerender()
    check("one column", not o.artRect and not entry.album and not o.pin)
    local oldCalendar = Calendar
    for i = 1, 3 do
        Calendar = {getInstance = function()
            return {get = function(self, k) return k == 1 and 2026 or k == 2 and 11 or 23 + i end}
        end}
        clock = clock + 1100
        o:prerender()
        check("local greeting "..i, o.greeting == entry.greetings[i])
    end
    Calendar = oldCalendar
    check("offscreen films idle", not seen.antlers)
    local names = {}
    for _, b in ipairs(o.blocks) do
        if b.film then table.insert(names, b.film) end
    end
    check("reading order", table.concat(names, " ") == "holiday lights watch clock day storm snow plush antlers")
    for pos = 0, o.scrollMax, 100 do
        o.scroll = pos
        o:prerender()
    end
    for _, name in ipairs(names) do check("played "..name, seen[name] ~= nil) end
    T.animOn = function() return false end
    seen = {}
    o:prerender()
    for name in pairs(seen) do check("unexpected playback "..name, false) end
    knoxNewsFilm, T.animOn = orig, ani
    reader.leave()
end)

run("inventory feed", function()
    local pad, caps, text, right = T.pad, T.caps, T.text, T.textRight
    T.pad = 8
    local function nop() end
    T.caps, T.text, T.textRight = nop, nop, nop
    local feed = N:new(0, 0, 1240, 570)
    feed.getWidth = function(self) return self.width end
    feed.getHeight = function(self) return self.height end
    feed.getMouseX, feed.getMouseY, feed.isMouseOver = UI.getMouseX, UI.getMouseY, UI.isMouseOver
    feed.drawRect, feed.drawTextureScaled, feed.drawRectBorder = UI.drawRect, UI.drawTextureScaled, UI.drawRectBorder
    feed.javaObject = UI.javaObject
    feed.setStencilRect, feed.clearStencilRect = UI.setStencilRect, UI.clearStencilRect
    feed:reload()
    local long
    for _, post in ipairs(feed.posts) do
        if not post.roadmap and not post.greetings and (not long or #post.body > #long.body) then long = post end
    end
    feed:select(long)
    feed:prerender()
    local blocks, m = feed.blocks, feed.m
    feed:prerender()
    check("ordinary article reuses wrapped text", blocks == feed.blocks)
    feed.width = feed.width - 100
    feed:prerender()
    check("resize rewraps ordinary article", blocks ~= feed.blocks)
    local pitch = m.cardH + m.cardGap
    feed.listScroll = 10
    feed:prerender()
    local chosen
    feed.select = function(_, post) chosen = post end
    feed:onMouseDown(T.pad + 10, feed.height - 1)
    check("no click under feed clip", not chosen)
    feed:onMouseDown(T.pad + 10, m.headH + 1)
    check("partially shown card clickable", chosen == feed.posts[1])
    chosen = nil
    feed:onMouseDown(T.pad + 10, m.headH + m.cardH - 10 + 2)
    check("gap isn't a card", not chosen)
    feed.listScroll = 10 + pitch
    feed:onMouseDown(T.pad + 10, m.headH + pitch)
    check("a click still uses the rendered row", chosen == feed.posts[2])
    feed:prerender()
    feed:onMouseDown(T.pad + 10, m.headH + pitch)
    check("next frame uses new scroll", chosen == feed.posts[3])
    feed.select = nil
    feed.barDrag = {grab=12}
    feed:select(feed.posts[1])
    check("a new post doesn't inherit old drag", not feed.barDrag)
    T.pad, T.caps, T.text, T.textRight = pad, caps, text, right
end)

run("a backwards wall clock", function()
    local reader = KnoxMenuNewsReader
    local function nop() end
    local o = {view={0,0,100,60},panel={0,0,100,60},fadeTop=0.5,fadeBottom=0,fadeMs=clock+3600000,
        drawRect=nop,setStencilRect=nop,clearStencilRect=nop}
    local anim, render, open = KnoxTheme.anim, ISPanel.render, reader.open
    KnoxTheme.anim = function(t) return t end
    reader.drawFades(o)
    check("clock rollback cannot brighten the fade", o.fadeTop==0.5)
    ISPanel.render, o.drawFades, o.veil = nop, nop, function(self,k) self.alpha=k end
    o.fadeInAt, o.switchAt, o.switchTo = clock+3600000,clock+3600000,{}
    local opened
    reader.open = function() opened=true end
    reader.render(o)
    check("clock rollback cannot strand a post transition", opened and not o.fadeInAt and o.alpha==1)
    KnoxTheme.anim, ISPanel.render, reader.open = anim, render, open
end)

run("news backdrop releases the reader", function()
    local panel = setmetatable({}, {__index = UI})
    panel.javaObject = setmetatable({owner=panel}, {__index=UI.javaObject})
    local function frame()
        B.draw(panel, "road", 2, 2, 1096, 856, N.PINNED_COLOR, 0)
        B.drawStrip(panel, "road", 0, 0, 1100, 860, N.PINNED_COLOR, 0, 301, 3, 0.6)
    end
    frame()
    check("road releases the drawing panel", not luaHolds(B,panel))
    local now, outside = clock, false
    clock = now - 3600000
    panel.drawRect = function(_,x,y,w,h,a)
        if a < -0.01 or math.abs(y)>10000 then outside = true end
    end
    frame()
    clock = now
    check("clock going backwards keeps embers in view", not outside)
    panel.javaObject.DrawTexture = function() error("test") end
    check("failed road releases its panel", not pcall(frame) and not luaHolds(B,panel))
end)

run("all along: clips", function()
    check("left on", STENCIL.left == 0, STENCIL.left)
    check("nested", STENCIL.nested == 0, STENCIL.nested)
end)

print("DONE pass=" .. pass .. " fail=" .. fail)
