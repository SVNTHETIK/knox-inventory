-- KnoxSettings.lua (the settings window remade with pages in a column and a view
-- that scrolls, 2026-10-25) on the game's Lua with tools/settings/stubs.lua: every
-- setting is on a page once, every page draws, the window fits a 720 px screen,
-- the wheel / the thumb / the track scroll it within its limits, a slider and the
-- categories' drag work on a scrolled page, a click out of the view is not taken,
-- Apply only where it means something, a plate catches a key.
local T, S = KnoxTheme, KnoxSettings
function isDebugEnabled() return false end
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info and (": " .. tostring(info)) or "")) end
end
local function run(name, f)
    local ok, err = pcall(f)
    check(name, ok, err)
end

-- One real video code path with the old toggle and with the B42.23 API.
-- Saving/loading destroys every live video, including the cached handle.
do
    local get, opt, frame = getVideo, Core.getInstance, knoxPreviewVideoFrame
    local P, loads, ticks, stale = KnoxFirstRunPics, 0, 0, nil
    local function object()
        return {isDestroyed = function(self) return self.dead end,
            isValid = function() return true end, getID = function() return 1 end,
            RenderFrame = function() ticks = ticks + 1 end}
    end
    getVideo = function(name, w, h)
        loads = loads + 1
        check("configured video name and size", name == "knox_menu_transition_off_1080.bik" and w == 1920 and h == 1080)
        if stale then local v = stale stale = nil return v end
        return object()
    end
    knoxPreviewVideoFrame = nil
    run("B42 video options / entering a save", function()
        P.videoTex("transition_on")
        check("older toggle off", loads == 0)
        Core.getInstance = function() return {} end
        local v = P.videoTex("transition_off")
        check("no toggle, only one render per frame", P.videoTex("transition_off") == v and ticks == 1 and loads == 1)
        P.frame()
        P.videoTex("transition_off")
        check("next frame", ticks == 2)
        v.dead, stale = true, v
        check("stale handle discarded", P.videoTex("transition_off") ~= v and ticks == 2)
        local nextVideo = P.videoTex("transition_off")
        check("new handle reused", nextVideo ~= v and ticks == 3 and loads == 3)
        nextVideo.dead = true
    end)
    getVideo, Core.getInstance, knoxPreviewVideoFrame = get, opt, frame
end

local W
local function finishClose(win)
    win:close()
    clock = clock + 301
    win.modal:prerender()
    win.modal:render()
end
local function open()
    if S.instance then finishClose(S.instance) end
    S.open()
    W = S.instance
end
local function frames(n)
    for _ = 1, n or 1 do
        clock = clock + 16
        W:prerender()
    end
end
local function mouse(x, y) W.mx, W.my = x, y end
local function page(p)
    for i, q in ipairs(S.PAGES) do
        if q == p then
            local r = W:sideRect(i)
            W:onMouseDown(r[1] + 5, r[2] + 2)
            W:onMouseUp(r[1] + 5, r[2] + 2)
        end
    end
    check("page " .. p, W.page == p, W.page)
end
local function item(p, kind, key)
    for _, e in ipairs(W.L.pages[p].items) do
        if e.kind == kind and (key == nil or e.key == key) then return e end
    end
end
local function settle()
    for _ = 1, 60 do frames() end
end

run("opens", function()
    open()
    check("window", W ~= nil and W.L ~= nil)
    check("seven pages", #S.PAGES == 7)
end)

run("settings consume background input from opening to the end of the closing fade", function()
    local cover = W.modal
    check("behind settings and above the main screen", W.parent == cover and cover.inUIManager and cover.alwaysOnTop)
    check("covers the screen", cover:getWidth() == getCore():getScreenWidth() and cover:getHeight() == getCore():getScreenHeight())
    check("background mouse and keys consumed", cover:onMouseDown(0, 0) and cover:onMouseUp(0, 0)
        and cover:onRightMouseDown(0, 0) and cover:onRightMouseUp(0, 0) and cover:onMouseWheel(1) and cover:isKeyConsumed())
    local wasAnim = T.settings.anim
    T.settings.anim = "1"
    clock = clock + 175
    cover:prerender()
    W:prerender()
    check("window and backdrop share half the opening transition", cover.fade == 0.5 and T.settingsWindowAlpha == 0.5 and W.transitionY > 0)
    cover:render()
    check("scope ends after the window and its children", T.settingsWindowAlpha == nil)
    clock = clock + 175
    cover:prerender()
    W:prerender()
    check("fully open and centered", cover.fade == 1 and W.transitionY == 0)
    cover:onKeyRelease(Keyboard.KEY_ESCAPE)
    check("Escape begins closing the settings", S.instance == W and W.closing and W:getIsVisible())
    clock = clock + 150
    cover:prerender()
    check("closing fade still protects the background", cover.inUIManager and cover.fade == 0.5 and cover:onMouseDown(0, 0))
    cover:render()
    clock = clock + 151
    cover:prerender()
    check("background released", not cover.inUIManager and S.instance == nil and not W:getIsVisible())
    T.settings.anim = wasAnim
    open()
end)

run("closing while a settings slider is held saves it and clears the gesture", function()
    local cards = KnoxSettingsCards
    cards.drag = {kind = "slider"}
    W.pressed, W.catDrag, W.moduleSlotDrag = "close", {}, {}
    local saved = 0
    local saveSettings = T.saveSettings
    T.saveSettings = function() saved = saved + 1 end
    W:close()
    T.saveSettings = saveSettings
    check("slider is saved and released as the close starts", saved == 1 and cards.drag == nil)
    check("other pressed or dragged controls are cleared", not W.pressed and not W.catDrag and not W.moduleSlotDrag)
    S.open()
    check("reversing the close keeps the same window and starts idle", S.instance == W and not W.closing and cards.drag == nil)
end)

run("bench accepts the card layout and checks after the modal closes", function()
    local point
    for _, pt in ipairs(KnoxTestBench.POINTS) do if pt.id == "audit_video" then point = pt end end
    local old = getLuaDebuggerErrorCount
    local errors = 3
    function getLuaDebuggerErrorCount() return errors end
    check("requires start", not point.check())
    point.actions[1][2]()
    W = S.instance
    check("real card page has no legacy rows", W.L.pages.sound.cards and #W.L.pages.sound.items == 0)
    check("accepts live settings", point.check())
    settle()
    page("menu")
    settle()
    page("sound")
    settle()
    page("menu")
    settle()
    check("bench still accepts settings after returning to menu video", point.check())
    local data = W.L.pages.sound
    local saved = data.h
    data.h = 0
    point.actions[1][2]()
    check("empty card page rejected", not point.check())
    data.h = saved
    point.actions[1][2]()
    finishClose(W)
    check("result after closing", not S.instance and point.check())
    for _, pg in ipairs(S.PAGES) do
        open()
        W.page = pg
        frames(2)
        check("settings holds the open window " .. pg, luaHolds(S, W))
        finishClose(W)
        check("drawing helpers release the closed window " .. pg,
            not luaHolds(S, W) and not luaHolds(KnoxFirstRunPics, W) and not luaHolds(KnoxSettingsCards, W))
    end
    errors = errors + 1
    check("new error reported", not point.check())
    getLuaDebuggerErrorCount = old
    open()
end)

run("measure once per render without freezing row changes", function()
    local K, D = KnoxSettingsCards, KnoxSettingsPics
    W.page = "game"
    frames(1)
    local height, calls, add = D.sizeH, 0, 0
    D.sizeH = function() calls = calls + 1 return height() + add end
    frames(1)
    local h1 = W.L.pages.game.h
    check("two cards use size height once each", calls == 2, calls)
    add = 90
    frames(1)
    D.sizeH = height
    check("measure again after slider movement", calls == 4 and W.L.pages.game.h > h1)
    W.page = "look"
    local z = W.L.z
    local h, measured = K.measurePage("look", z, 100, W)
    local boxes, direct = {}, {}
    local n, alpha = K.holes(W,"look",250,100,z,105,h,boxes,100,measured)
    local count, expected = K.holes(W,"look",250,100,z,105,h,direct,100)
    check("same holes", n >= 1 and n == count and alpha == expected)
    for i = 1, n do
        for j = 1, 4 do check("hole position", boxes[i][j] == direct[i][j]) end
    end
    open()
end)

run("container borders and header icons in whole screen pixels", function()
    local K = KnoxFirstRunPics.kit
    local previous = KnoxLootPanel
    local icons, bands = {}, {}
    KnoxLootPanel = {drawIcon = function(_, r, kind)
        icons[#icons + 1] = {x = r[1], y = r[2], width = r[3], height = r[4], kind = kind}
    end}
    local ui = ISPanel:new(0, 0, 1000, 400)
    ui.drawRect = function(_, x, y, w, h, a, r, g, b)
        local c = T.color.border
        if r == c.r and g == c.g and b == c.b then bands[#bands + 1] = {x, y, w, h} end
    end
    local ok, err = pcall(function()
        for _, z in ipairs({1, 4 / 3}) do
            icons, bands = {}, {}
            K.at(ui, 13, 17, z)
            K.cells(13, 29, 3, 96, true, 3)
            check("same three-pixel perimeter at scale " .. z, #bands == 4 and bands[1][4] == 3 and bands[2][4] == 3
                and bands[3][3] == 3 and bands[4][3] == 3)
            K.hbutton(73, 4, 16, "sort", T.color.text, T.color.tileEdge)
            K.lootHeader(1, 0, 250, "CUPBOARD", "5x4", nil, 24)
            local side = math.floor(16 * z + 0.5)
            check("stock sort and take icons use equal square buttons at scale " .. z, #icons == 3
                and icons[1].kind == "sort" and icons[2].kind == "sort" and icons[3].kind == "take"
                and icons[1].width == side and icons[2].width == side and icons[3].width == side
                and icons[1].height == side and icons[2].height == side and icons[3].height == side)
            K.lootHeader(1, 0, 250, "CUPBOARD", "5x4", nil, nil, nil, 3)
            local sort, take = icons[4], icons[5]
            local rimTop = K.sy(28) - 2
            local gap = sort.y - K.sy(0)
            check("equal gaps around loot buttons and above the grid rim at scale " .. z,
                take.y == sort.y and gap > 0 and gap == rimTop - sort.y - sort.height
                and gap == K.sx(251) - sort.x - sort.width and gap == sort.x - take.x - take.width)
        end
    end)
    KnoxLootPanel = previous
    check("geometry fixture completed", ok, err)
end)

run("animation preview fades after child windows and inside the preview bounds", function()
    local D = KnoxSettingsPics
    local ui, state = ISPanel:new(0, 0, 900, 450), {focus = "anim.needles"}
    local alpha, bounds
    ui.drawRect = function(_, x, y, w, h, a) alpha, bounds = a, {x, y, w, h} end
    T.clipBound(ui, 10, 20, 850, 400)
    D.anim(ui, state, 5, 5, 890, 352, 1, 1)
    D.drawCycleFade(ui)
    check("closed cycle starts fully covered", alpha == 1 and bounds[1] == 10 and bounds[2] == 20 and bounds[3] == 850 and bounds[4] == 307)
    D.anim(ui, state, 5, 5, 890, 352, 1, 1.1)
    D.drawCycleFade(ui)
    check("visible halfway through fade in", math.abs(alpha - 0.5) < 0.001)
    D.anim(ui, state, 5, 5, 890, 352, 1, 1.3)
    alpha = nil
    D.drawCycleFade(ui)
    check("no veil over the scene at steady state", alpha == nil)
    D.anim(ui, state, 5, 5, 890, 352, 1, 1 + state.duration - 0.15)
    D.drawCycleFade(ui)
    check("visible halfway through fade out", math.abs(alpha - 0.5) < 0.001)
    T.clipBound(ui)
end)

run("controls draw the complete scrolling title and the cursor after the demo windows", function()
    local D = KnoxSettingsPics
    local ui, st = ISPanel:new(0, 0, 1100, 400), {}
    local title, room, alignment, drew = nil, nil, nil, 0
    local marquee, names, translate = T.marquee, getItemNameFromFullType, getText
    getItemNameFromFullType = function(name)
        return name == "Base.Bag_Schoolbag" and "Very Long School Backpack Name" or name
    end
    getText = function(key, ...) return key == "IGUI_Knox_Kg" and "kg" or translate(key, ...) end
    D.words()
    T.marquee = function(p, state, s, x, y, w, c, f, a, outer)
        title, room, alignment = s, w, outer
        marquee(p, state, s, x, y, w, c, f, a, outer)
    end
    T.clipBound(ui, 10, 10, 1050, 380)
    local ok, err = pcall(D.controls, ui, st, 0, 0, 1100, 400, 1, 1, "menu")
    T.marquee, getItemNameFromFullType, getText = marquee, names, translate
    D.words()
    check("long title reaches the shared marquee with a clip", ok and title == "VERY LONG SCHOOL BACKPACK NAME"
        and room > 0 and room < 289 and alignment == ui.knoxClipBound, err or (tostring(title) .. " / " .. tostring(room)))
    T.clipBound(ui)
    local P = KnoxFirstRunPics
    local tex, cursor = P.tex, {}
    P.tex = function() return cursor end
    ui.drawTexture = function(_, image)
        if image == cursor then drew = drew + 1 end
    end
    D.drawPreviewCursor(ui)
    P.tex = tex
    check("late cursor draws the actual cursor texture once and balances clip", ui.previewCursor ~= nil and drew == 1 and ui.stencils == 0)
end)

run("detached inspect uses an independent 3D viewport and existing camera controls", function()
    local oldType, scripts, bounds = instanceof, getScriptManager, knoxModelBounds
    local footprint, weight, sceneAlpha = KnoxFootprint, KnoxGrid.weightOf, knoxInspectSceneAlpha
    local keyDown, leftDown, rightDown = isKeyDown, MOUSE.down[0], MOUSE.down[1]
    local gun = {getWorldStaticModel = function() return "Base.PistolModel" end, getMaxAmmo = function() return 15 end,
        getDisplayName = function() return "M9 Pistol" end, getDisplayCategory = function() return "Weapon" end,
        getFullType = function() return "Base.Pistol" end,
        getConditionMax = function() return 10 end, isRanged = function() return true end, isCustomColor = function() return false end,
        IsDrainable = function() return false end, getFluidContainer = function() return nil end}
    setmetatable(gun, {__index = function() return function() return 1 end end})
    instanceof = function(item, kind) return item == gun and kind == "HandWeapon" end
    getScriptManager = function() return {getModelScript = function(_, key)
        return {getName = function() return key end, getFullType = function() return key end}
    end} end
    knoxModelBounds = function() return "0,0,0,2,4,6" end
    KnoxFootprint, KnoxGrid.weightOf = {overrides = {}, get = function() return 1, 2 end}, function() return 1.5 end
    local sent
    knoxInspectSceneAlpha = function(_, a) sent = a end
    local ok, err = pcall(function()
        gun.getVisual, gun.getClothingItem, gun.getClothingItemName, gun.getTooltip = false, false, false, false
        local host = ISPanel:new(0, 0, 1100, 400)
        local panel = KnoxInspectWindow.newPreview(host, gun, 348)
        local scene = panel.scene
        local scale, shift = scene.commands.getObjectScale, scene.commands.getObjectTranslation
        check("native model and spacious viewport requested", scene.model == "Base.PistolModel" and scene.commands.createModel[2] == scene.model
            and panel.sceneH >= 90 and panel.infoY > scene:getY() + scene:getHeight() and panel:getHeight() <= 348)
        check("model bounds centered in all axes", shift[1] == -scale[1] and shift[2] == -2 * scale[2] and shift[3] == -3 * scale[3])
        MOUSE.down[0] = true
        scene:onMouseDown(5, 5)
        scene:onMouseMove(12, 8)
        check("drag orbits the camera", scene.ry == 36 and scene.rx == 24)
        isKeyDown = function(key) return key == Keyboard.KEY_LSHIFT end
        scene:onMouseMove(16, 0)
        check("Shift drag rolls the camera", scene.rz == 8 and scene.ry == 36)
        MOUSE.down[0] = false
        scene:onMouseMoveOutside(12, 8)
        check("lost release outside the scene ends rotation", not scene.dragging and scene.rz == 8)
        scene:onMouseUp(5, 5)
        MOUSE.down[1] = true
        scene:onRightMouseDown(5, 5)
        scene:onMouseMove(7, -3)
        scene:onRightMouseUp(5, 5)
        check("right drag pans the camera", scene.panX == 7 and scene.panY == -3)
        scene:onMouseWheel(-1)
        check("wheel zooms", scene.zoom == scene.baseZoom + 1)
        scene:onMouseDown(5, 5)
        check("double click resets camera without activating a live window", scene.rx == 20 and scene.ry == 30 and scene.rz == 0
            and scene.panX == 0 and scene.panY == 0 and scene.zoom == scene.baseZoom and KnoxInspectWindow.active == nil and #KnoxInspectWindow.list == 0)
        panel.previewAlpha, T.settingsWindowAlpha = 0.5, 0.5
        scene:prerender()
        check("3D opacity follows both settings transitions", sent == 0.25)
        local compact = KnoxInspectWindow.newPreview(host, gun, 240)
        compact:prerender()
        check("small previews leave usable height for the 3D model and keep all stats",
            compact.sceneH >= 70 and compact.statColumns == 2 and #compact.rows == #panel.rows and compact:getHeight() <= 240)
    end)
    T.settingsWindowAlpha = nil
    instanceof, getScriptManager, knoxModelBounds = oldType, scripts, bounds
    KnoxFootprint, KnoxGrid.weightOf, knoxInspectSceneAlpha = footprint, weight, sceneAlpha
    isKeyDown, MOUSE.down[0], MOUSE.down[1] = keyDown, leftDown, rightDown
    check("inspect fixture completed", ok, err)
end)

run("quick transfer moves the source icon but keeps its tile in place", function()
    local D, K = KnoxSettingsPics, KnoxFirstRunPics.kit
    local ui, state, moved = ISPanel:new(0, 0, 1100, 400), {}, false
    local tile = K.tile
    K.tile = function(x, y, item, alpha, jx, jy)
        if (jx or 0) ~= 0 or (jy or 0) ~= 0 then moved = true end
        return tile(x, y, item, alpha, jx, jy)
    end
    local ok, err = pcall(function()
        for i = 0, 40 do D.controls(ui, state, 0, 0, 1100, 400, 1, 1 + i / 24, "quickMove") end
    end)
    K.tile = tile
    check("transfer motion rendered", ok and moved, err)
end)

run("control hints and the preview windows have separate vertical space", function()
    local D = KnoxSettingsPics
    local ui = ISPanel:new(0, 0, 1100, 400)
    local rect = T.rect
    local fixedY
    for _, sample in ipairs({{"alt", 1.3, 212}, {"open", 1.5, 259}}) do
        local hintY
        T.rect = function(panel, x, y, w, h, color, a)
            if color == T.color.header and y > sample[3] then hintY = y end
            return rect(panel, x, y, w, h, color, a)
        end
        local ok, err = pcall(function()
            local st = {}
            D.controls(ui, st, 0, 0, 1100, 400, 1, 1, sample[1])
            D.controls(ui, st, 0, 0, 1100, 400, 1, 1 + sample[2], sample[1])
        end)
        T.rect = rect
        check(sample[1] .. " hint below the window and shadow", ok and hintY and hintY > sample[3] + 6, err)
        fixedY = fixedY or hintY
        check(sample[1] .. " hint uses the same bottom row", hintY ~= nil and hintY == fixedY)
    end
end)

run("every setting once", function()
    local seen = {}
    -- (the card pages, settings_v2 2026-11-17: their cards' settings; each kind as the old rows name it)
    local kinds = {}
    for _, s in ipairs(T.LOOK) do kinds[s.key] = "slider" end
    for _, s in ipairs(T.SWITCHES) do kinds[s.key] = "switch" end
    for _, s in ipairs(T.CHOICES) do kinds[s.key] = "choice" end
    kinds.skin = "skin"
    for _, p in ipairs(S.PAGES) do
        if KnoxSettingsCards.has(p) then
            for _, key in ipairs(KnoxSettingsCards.keysOf(p)) do
                -- (Viewpoint's and the health's: on their page whether there or not - dimmed without Viewpoint)
                local k = (kinds[key] or "?") .. ":" .. key
                local s = nil
                for _, x in ipairs(T.SWITCHES) do if x.key == key then s = x end end
                for _, x in ipairs(T.LOOK) do if x.key == key then s = x end end
                if not (s and s.only) then
                    check("once " .. k, not seen[k], p)
                    seen[k] = true
                end
            end
        end
        for _, e in ipairs(W.L.pages[p].items) do
            if e.key and e.kind ~= "sec" then
                local k = e.kind .. ":" .. e.key
                check("once " .. k, not seen[k], p)
                seen[k] = true
            end
        end
    end
    for _, s in ipairs(T.LOOK) do
        -- (vp.scale: only with Viewpoint's panel - none here)
        if s.only == "viewpoint" then check("hidden slider " .. s.key, not seen["slider:" .. s.key])
        else check("slider " .. s.key, seen["slider:" .. s.key]) end
    end
    for _, s in ipairs(T.SWITCHES) do
        -- (vp.panel: only with Viewpoint's panel - none here)
        -- (health.games: only while the Health module is on - hidden for now, 2026-11-10)
        if s.only == "viewpoint" then check("hidden " .. s.key, not seen["switch:" .. s.key])
        elseif s.only == "health" then check("health only " .. s.key, (seen["switch:" .. s.key] == true) == T.on("health"))
        else check("switch " .. s.key, seen["switch:" .. s.key]) end
    end
    for _, s in ipairs(T.CHOICES) do check("choice " .. s.key, seen["choice:" .. s.key]) end
    local order = {}
    for _, row in ipairs(W.L.pages.modules.items) do
        if row.kind == "mod" then order[#order+1] = row.key end
    end
    check("approved module order", table.concat(order,",") ==
        "menu,newgame,inventory,tooltips,menus,rmenu,hotbar,fluids,stove,dashboard,generator")
    for _, name in ipairs(T.MODULES) do
        check("module " .. name, (seen["mod:" .. name] == true) == (name ~= "devices"))
    end
    for _, a in ipairs(KnoxControls.ACTIONS) do check("bind " .. a.id, seen["bind:" .. a.id]) end
    check("camp", KnoxSettingsCards.hasKind("menu", "camp"))
    check("cats", KnoxSettingsCards.hasKind("order", "cats"))
    check("skins", seen["skin:skin"] == true)
end)

run("animation switches preserve their own settings", function()
    local oldMaster, oldRoll = T.settings.anim, T.settings["anim.roll"]
    T.settings.anim = "1"
    T.settings["anim.roll"] = "0"
    check("rolling disabled", not T.animOn("anim.roll") and T.anim(0.25, "anim.roll") == 1)
    check("container switching still animated", T.animOn("anim.switch") and T.anim(0.25, "anim.switch") == 0.25)
    T.settings.anim = "0"
    check("master turns both off", not T.animOn("anim.switch") and not T.animOn("anim.roll"))
    T.settings.anim = "1"
    check("individual choice preserved", not T.animOn("anim.roll") and T.animOn("anim.switch"))
    T.settings.anim, T.settings["anim.roll"] = oldMaster, oldRoll
end)

run("every page draws", function()
    for _, p in ipairs(S.PAGES) do
        page(p)
        DRAWN = 0
        mouse(W.L.x0 + 10, W.L.viewY + 40)
        local ok, err = pcall(frames, 3)
        check("draws " .. p, ok, err)
        check("drew " .. p, DRAWN > 20, DRAWN)
        check("stencil " .. p, W.stencils == 0, W.stencils)
    end
end)

-- (the frame of settings_v2, the author 2026-11-17: the mockup's 1480 x 920 at 1080p)
run("the frame at 1080p", function()
    check("1480 wide", W:getWidth() == 1480, W:getWidth())
    check("920 high", W:getHeight() == 920, W:getHeight())
    check("the view between the head and the foot", W.L.viewY == 105 and W.L.viewH == 736, W.L.viewY .. " " .. W.L.viewH)
end)

run("720p", function()
    SCREEN.h = 720
    T.refresh()
    open()
    local L = W.L
    check("fits 720", W:getHeight() <= 720 - 16 and W:getWidth() <= 1920 - 16, W:getHeight())
    check("view", L.viewH > T.cell * 4, L.viewH)
    -- (the test's texts are shorter than the real ones: a lower screen, so pages scroll)
    SCREEN.h = 560
    open()
    page("look")
    check("look scrolls", W:maxScroll() > 0, W:maxScroll())
    check("bar", W:bar() ~= nil)
end)

run("wheel", function()
    page("look")
    local L = W.L
    mouse(L.x0 + 20, L.viewY + 30)
    W:onMouseWheel(1)
    check("target", W.target > 0, W.target)
    settle()
    check("glided", W.scroll == W.target, W.scroll)
    for _ = 1, 200 do W:onMouseWheel(1) end
    settle()
    check("max", W.scroll == W:maxScroll(), W.scroll .. " / " .. W:maxScroll())
    check("fade top", W.fadeTop > 0.9, W.fadeTop)
    check("no fade bottom", W.fadeBottom < 0.1, W.fadeBottom)
    for _ = 1, 200 do W:onMouseWheel(-1) end
    settle()
    check("top", W.scroll == 0, W.scroll)
    -- over the pages' column: nothing
    mouse(10, L.viewY + 30)
    W:onMouseWheel(1)
    check("column", W.target == 0, W.target)
end)

run("thumb and track", function()
    page("look")
    local bx, top, track, box, by = W:bar()
    mouse(bx, by + 2)
    W:onMouseDown(bx, by + 2)
    check("taken", W.thumbDrag ~= nil)
    MOUSE.down[0] = true
    mouse(bx, by + 2 + math.floor((track - box) / 2))
    frames()
    check("half", math.abs(W.scroll - W:maxScroll() / 2) < W:maxScroll() * 0.05 + 1, W.scroll)
    MOUSE.down[0] = false
    W:onMouseUp(bx, by)
    frames()
    check("let go", W.thumbDrag == nil)
    -- the track under the thumb: a page down
    local was = W.target
    bx, top, track, box, by = W:bar()
    W:onMouseDown(bx, top + track - 1)
    check("page down", W.target > was, W.target)
    W:onMouseUp(bx, top + track - 1)
    settle()
end)

run("slider on a scrolled page", function()
    -- (the look's cards, settings_v2 2026-11-17: the background's slider among the opacities, scrolled to)
    local C = KnoxSettingsCards
    page("look")
    W.target = 0
    settle()
    local L = W.L
    local b
    for _ = 1, 40 do
        frames()
        b = C.boxOf("slider", "look.bg")
        if b and W.scroll > 0 and b.y > L.viewY + 10 and b.y < L.viewY + L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        b = nil
    end
    check("scrolled", W.scroll > 0, W.scroll)
    check("in view", b ~= nil)
    if not b then return end
    local y = b.y + 4
    mouse(b.x + b.w - 2, y)
    W:onMouseDown(b.x + b.w - 2, y)
    check("sliding", C.drag ~= nil)
    MOUSE.down[0] = true
    frames()
    check("max", T.look("look.bg") == 100, T.settings["look.bg"])
    mouse(b.x - 50, y)
    frames()
    check("min", T.look("look.bg") == 0, T.settings["look.bg"])
    MOUSE.down[0] = false
    frames()
    W:onMouseUp(b.x, y)
    check("let go", C.drag == nil)
    T.settings["look.bg"] = "100"
end)

run("cards: the sound", function()
    local C = KnoxSettingsCards
    local was = SCREEN.h
    SCREEN.h = 1080
    T.refresh()
    open()
    page("sound")
    W.target = 0
    settle()
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    frames(2)
    check("a card page", W.L.pages.sound.cards == true)
    check("search's slider", C.boxOf("slider", "search.sound") ~= nil)
    check("the hands' slider", C.boxOf("slider", "ui.sound") ~= nil)
    -- the music: two switches, the volume only while others are heard
    local hear
    for _ = 1, 40 do
        frames()
        hear = C.boxOf("switch", "musicHear")
        if hear and hear.y > W.L.viewY + 10 and hear.y < W.L.viewY + W.L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        hear = nil
    end
    check("hear's switch in view", hear ~= nil)
    check("share's switch", C.boxOf("switch", "musicShare") ~= nil)
    if hear then
        T.settings["musicHear"] = "0"
        frames()
        check("volume dead with hear off", C.boxOf("slider", "music.others") == nil)
        W:onMouseDown(hear.x + 3, hear.y + 3)
        W:onMouseUp(hear.x + 3, hear.y + 3)
        check("hear on", T.switch("musicHear"))
        frames()
        local v = C.boxOf("slider", "music.others")
        check("volume live with hear on", v ~= nil)
        if v and hear then check("the volume as wide as the card", v.w > hear.w * 10, v.w) end
    end
    T.settings["musicHear"] = nil
    SCREEN.h = was
    T.refresh()
    open()
end)

run("menu hover pauses without accruing time behind settings", function()
    local old = T.settings.anim
    T.settings.anim = "1"
    local state = {k = 0.5, ms = 100, untilMs = 600}
    check("paused opacity stays put", T.menuHoverAlpha(state, true, 1100, true) == 0.5)
    check("paused hover retains remaining hold", state.untilMs == 1600)
    check("normal fade resumes", T.menuHoverAlpha(state, true, 1200) == 1)
    T.settings.anim = "0"
    check("hover steps without animation", T.menuHoverAlpha(state, false, 1300) == 0)
    T.settings.anim = old
end)

run("cards: the menu", function()
    local C = KnoxSettingsCards
    local was = SCREEN.h
    SCREEN.h = 1080
    T.refresh()
    -- (a camp with one keepsake: the button puts it back in one press)
    local reset = 0
    local keepWas = KnoxMenuKeep
    KnoxMenuKeep = {list = {{type = "Base.Axe"}}}
    function KnoxMenuKeep.load() return KnoxMenuKeep.list end
    function KnoxMenuKeep.reset() reset = reset + 1 KnoxMenuKeep.list = {} end
    open()
    page("menu")
    W.target = 0
    settle()
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    frames(2)
    check("a card page", W.L.pages.menu.cards == true)
    check("news consolidated in menu elements", C.boxOf("tri", "menu.knews") ~= nil and C.boxOf("switch", "news") == nil)
    check("menu defaults: visible", T.choice("menu.mods") == "show" and T.choice("menu.zb") == "show" and T.choice("menu.knews") == "show")
    check("menu defaults: hidden", T.choice("menu.version") == "hide" and T.choice("menu.bug") == "hide" and T.choice("menu.terms") == "hide")
    local oldNews, oldMode = T.settings.news, T.settings["menu.knews"]
    T.settings.news = "0"
    check("legacy news off preserved", T.choice("menu.knews") == "hide")
    T.settings["menu.knews"] = "hover"
    check("explicit news mode overrides legacy setting", T.choice("menu.knews") == "hover")
    T.settings.news, T.settings["menu.knews"] = oldNews, oldMode
    local b
    for _ = 1, 40 do
        frames()
        b = C.boxOf("camp", "camp")
        if b and b.y > W.L.viewY + 10 and b.y < W.L.viewY + W.L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        b = nil
    end
    check("the camp's button in view", b ~= nil)
    check("the bar's switch", C.boxOf("switch", "barHigh") ~= nil)
    if b then
        W:onMouseDown(b.x + 5, b.y + 5)
        W:onMouseUp(b.x + 5, b.y + 5)
        check("camp put back", reset == 1, reset)
        frames()
        check("nothing to take: no button", C.boxOf("camp", "camp") == nil)
    end
    KnoxMenuKeep = keepWas
    SCREEN.h = was
    T.refresh()
    open()
end)

run("the winter bar gear flyout", function()
    local prev, attach, menu = T.settings, T.active, S.instance
    local driver, state, version, retry = knoxWinterSet, knoxWinterState, knoxJavaVersion, knoxWinterRetry
    local x0, y0 = getMouseX, getMouseY
    local mx, my, pushes, attempts = 0, 0, 0, 0
    local values = {[0] = 2, [1] = 1, [2] = 1, [12] = 0, [27] = 0}
    T.settings, T.active, S.instance = {old = "kept", ["bar.watch"] = "2"}, true, nil
    getMouseX, getMouseY = function() return mx end, function() return my end
    knoxJavaVersion = function() return "224" end
    knoxWinterState = function(i) return values[i] end
    knoxWinterSet = function(opts) if opts == T.settings then pushes = pushes + 1 end end
    knoxWinterRetry = function(i) attempts = attempts + 1 end
    local tab = KnoxSettingsTab:new()
    tab:place()
    tab:updateVisibility(true)
    local gx, gy = tab:getX(), tab:getY()
    mx, my = gx+4, gy+4
    local function step()
        clock = clock + 250
        tab:place()
        tab:updateVisibility(true)
    end
    step()
    step()
    local p = tab.winter
    check("no old card", not KnoxSettingsCards.hasKind("menu","winter"))
    check("palette expands above gear", p and p.open and tab:getY() < gy)
    check("gear fixed", tab:getX()+tab.tools[1].rect[1] == gx and tab:getY()+tab.tools[1].rect[2] == gy)
    local kitApi, downloads, kitState = knoxWinterKit, 0, "missing"
    knoxWinterKit = function(start, prompt)
        if start then downloads = downloads + 1 end
        return kitState
    end
    step()
    local kb = p.kit.rect
    local target = tab:toolAt(kb[1]+4,kb[2]+4)
    check("kit separate from presets", target == p.kit and downloads == 0)
    if target then KnoxWinterPanel.press(tab, target) end
    kitState = "45"
    step()
    KnoxWinterPanel.press(tab, p.kit)
    check("one install while downloading", downloads == 1 and p.kit.locked)
    kitState = "ready"
    step()
    check("kit action leaves after install", not tab:toolAt(kb[1]+4,kb[2]+4))
    knoxWinterKit = kitApi
    check("unsupported features shown disabled", p[1][3].reason ~= nil and p[2][2].reason ~= nil)
    local function press(row, i)
        local r = p[row][i].rect
        mx, my = tab:getX()+r[1]+4, tab:getY()+r[2]+4
        step()
        tab.mx, tab.my = r[1]+4, r[2]+4
        tab:prerender()
        tab:onMouseDown(tab.mx,tab.my)
        tab:onMouseUp(tab.mx,tab.my)
    end
    press(1, 4)
    press(2, 2)
    check("unsupported never enabled", pushes == 0)
    values[12] = 1
    press(1, 7)
    press(2, 2)
    check("DLSS only", T.settings["bar.aa"] == "6" and not T.settings["bar.fg"])
    values[12] = 2
    press(1, 6)
    press(2, 2)
    check("Knox FG only", T.settings["bar.aa"] == "6" and T.settings["bar.fg"] == "2")
    values[12] = 3
    for i = 1,7 do
        press(1,i)
        check("AA " .. i, T.settings["bar.aa"] == tostring(i-1))
    end
    press(3,1)
    press(1,1)
    check("legacy retains preferences", T.settings["bar.enabled"] == "0" and T.settings["bar.aa"] == "6")
    press(3,2)
    values[27] = 1
    press(1,7)
    check("retry a failed mode", attempts == 1)
    values[27] = 0
    T.settings.barHigh = "0"
    press(1,1)
    check("low quality blocks AA", T.settings["bar.aa"] == "6" and p.status == p.low)
    check("other preferences unchanged", T.settings.old == "kept" and T.settings["bar.watch"] == "2")
    mx, my = 0, 0
    step()
    step()
    check("palette folds away", not p.open and tab:getX()==gx and tab:getY()==gy)
    local cards = KnoxMenuNewsCards
    KnoxMenuNewsCards = {toolbarAnchor = function() return 1000, 280 end}
    tab:place()
    mx, my = tab:getX()+4, tab:getY()+4
    local below = tab:getY()
    step()
    step()
    check("drop down if clear", p.down and p.open and tab:getY()==below and p[1][1].rect[2]>tab.toolSize)
    press(3,1)
    check("downward palette clicks", T.settings["bar.enabled"]=="0")
    KnoxMenuNewsCards = cards
    T.settings, T.active, S.instance = prev, attach, menu
    knoxWinterSet, knoxWinterState, knoxJavaVersion, knoxWinterRetry = driver, state, version, retry
    getMouseX, getMouseY = x0, y0
end)

run("cards: the look", function()
    local C = KnoxSettingsCards
    local was = SCREEN.h
    SCREEN.h = 1080
    T.refresh()
    open()
    page("look")
    W.target = 0
    settle()
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    frames(2)
    check("a card page", W.L.pages.look.cards == true)
    -- the skin's switch: a place clicked puts that skin on - its colours flowing over, then worn
    T.settings["skin"] = "sand"
    T.applySkin()
    local tri = C.boxOf("tri", "skin")
    check("the skin's switch", tri ~= nil)
    if tri then
        check("eight places", tri.w >= 24 * 7 + 26 - 2 and tri.w <= 24 * 7 + 26 + 2, tri.w)
        W:onMouseDown(tri.x + 24 * 2 + 10, tri.y + 10)
        W:onMouseUp(tri.x + 24 * 2 + 10, tri.y + 10)
        check("blood picked", T.settings["skin"] == "blood", T.settings["skin"])
        for _ = 1, 40 do frames() end
        check("blood worn", T.skin() == "blood", T.skin())
    end
    -- its own colour: a slider moved puts the custom skin on
    local hue = C.boxOf("slider", "skin.hue")
    check("the hue's slider", hue ~= nil)
    if hue then
        mouse(hue.x + 30, hue.y + 4)
        W:onMouseDown(hue.x + 30, hue.y + 4)
        MOUSE.down[0] = true
        frames()
        MOUSE.down[0] = false
        frames()
        W:onMouseUp(hue.x + 30, hue.y + 4)
        check("custom on", T.settings["skin"] == "custom", T.settings["skin"])
        for _ = 1, 20 do frames() end
    end
    T.settings["skin"] = "sand"
    T.settings["skin.hue"] = nil
    T.applySkin()
    -- the hotbar: its switch on the row, the wait's slider only with it on
    local sw
    for _ = 1, 40 do
        frames()
        sw = C.boxOf("switch", "hotbar.hide")
        if sw and sw.y > W.L.viewY + 10 and sw.y < W.L.viewY + W.L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        sw = nil
    end
    check("the hotbar's switch in view", sw ~= nil)
    if sw then
        T.settings["hotbar.hide"] = "0"
        frames()
        check("its wait dead with it off", C.boxOf("slider", "hotbar.hideTime") == nil)
        check("its opacity live", C.boxOf("slider", "hotbar.alpha") ~= nil)
        W:onMouseDown(sw.x + 3, sw.y + 3)
        W:onMouseUp(sw.x + 3, sw.y + 3)
        check("hide on", T.switch("hotbar.hide"))
        frames()
        check("its wait live with it on", C.boxOf("slider", "hotbar.hideTime") ~= nil)
        T.settings["hotbar.hide"] = "0"
    end
    SCREEN.h = was
    T.refresh()
    open()
end)

run("a click out of the view", function()
    page("modules")
    local L = W.L
    local e = item("modules","mod","menu")
    local y = L.viewY - 5
    W.scroll = e.y + e.switchY + 9
    W.target = W.scroll
    frames()
    local x = L.x0 + 28*L.z
    check("switch under header", W:pageTop()+e.y+e.switchY+4 == y)
    local was = W.want[e.key]
    W:onMouseDown(x,y)
    W:onMouseUp(x,y)
    check("not taken", W.want[e.key] == was)
    KnoxWindowDrag.stop(W)
end)

run("page change: back to the top", function()
    page("look")
    W.target = W:maxScroll()
    settle()
    page("order")
    check("top", W.scroll == 0 and W.target == 0, W.scroll)
    check("remembered", S.lastPage == "order")
end)

-- the card pages (settings_v2, the author 2026-11-17): a switch, a slider dragged, the three-place switch, the modes
run("cards: loot and bags", function()
    local C = KnoxSettingsCards
    -- (at 1080p again: the tests before left a low screen)
    local was = SCREEN.h
    SCREEN.h = 1080
    T.refresh()
    open()
    page("game")
    W.target = 0
    settle()
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    frames(2)
    check("a card page", W.L.pages.game.cards == true)
    check("it scrolls", W:maxScroll() > 0, W:maxScroll())
    -- the modes: Tetris's switch picks Tetris, No Limit's No Limit
    T.settings["grid.free"] = "0"
    local b = C.boxOf("mode", "grid.free", "1")
    check("no limit's switch", b ~= nil)
    if b then
        W:onMouseDown(b.x + 2, b.y + 2)
        W:onMouseUp(b.x + 2, b.y + 2)
        check("no limit on", T.switch("grid.free"))
        frames()
        b = C.boxOf("mode", "grid.free", "1")
        W:onMouseDown(b.x + 2, b.y + 2)
        W:onMouseUp(b.x + 2, b.y + 2)
        check("its switch again: tetris", not T.switch("grid.free"))
    end
    -- scrolled down to the search's card: its switch, its slider
    local s
    for _ = 1, 40 do
        frames()
        s = C.boxOf("switch", "search")
        if s and s.y > W.L.viewY + 10 and s.y < W.L.viewY + W.L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        s = nil
    end
    check("search's switch in view", s ~= nil)
    if s then
        T.settings["search"] = "0"
        W:onMouseDown(s.x + 3, s.y + 3)
        W:onMouseUp(s.x + 3, s.y + 3)
        check("search on", T.switch("search"))
        frames()
        local sl = C.boxOf("slider", "search.time")
        check("its slider live with it on", sl ~= nil)
        if sl then
            mouse(sl.x + sl.w - 2, sl.y + 4)
            W:onMouseDown(sl.x + sl.w - 2, sl.y + 4)
            MOUSE.down[0] = true
            frames()
            check("slider max", T.look("search.time") == 400, T.look("search.time"))
            mouse(sl.x - 40, sl.y + 4)
            frames()
            check("slider min", T.look("search.time") == 25, T.look("search.time"))
            MOUSE.down[0] = false
            frames()
            W:onMouseUp(sl.x, sl.y + 4)
            check("let go", KnoxSettingsCards.drag == nil)
            T.settings["search.time"] = "100"
        end
        T.settings["search"] = "0"
        frames()
        check("its slider dead with it off", C.boxOf("slider", "search.time") == nil)
    end
    -- the surroundings: a third of the switch clicked picks that place
    local tri
    for _ = 1, 40 do
        frames()
        tri = C.boxOf("tri", "loot.scope")
        if tri and tri.y > W.L.viewY + 10 and tri.y < W.L.viewY + W.L.viewH - 40 then break end
        W:onMouseWheel(1)
        settle()
        tri = nil
    end
    check("the surroundings' switch in view", tri ~= nil)
    if tri then
        W:onMouseDown(tri.x + 2, tri.y + 4)
        W:onMouseUp(tri.x + 2, tri.y + 4)
        check("first place", T.choice("loot.scope") == "auto", T.choice("loot.scope"))
        W:onMouseDown(tri.x + tri.w - 2, tri.y + 4)
        W:onMouseUp(tri.x + tri.w - 2, tri.y + 4)
        check("last place", T.choice("loot.scope") == "all", T.choice("loot.scope"))
        frames()
        local tl = C.boxOf("tril", "loot.scope")
        W:onMouseDown(tl.x + 2, tl.y + 6)
        W:onMouseUp(tl.x + 2, tl.y + 6)
        check("its name turns it over", T.choice("loot.scope") == "auto", T.choice("loot.scope"))
        T.settings["loot.scope"] = "all"
    end
    -- Author, 2026-12-29. The style survives a trip to Viewpoint's own panel.
    local compat, save = KnoxCompat, T.saveSettings
    local panel, classic, scale = T.settings["vp.panel"], T.settings["vp.classic"], T.settings["vp.scale"]
    local world = T.settings["vp.world"]
    run("Viewpoint panel and classic list are independent", function()
        local saved = 0
        T.saveSettings = function() saved = saved + 1 end
        T.settings["vp.scale"], T.settings["vp.world"] = nil, nil
        check("old profiles start in 3D", T.switch("vp.world") == true)
        check("Viewpoint starts at 150%", T.look("vp.scale") == 150)
        T.settings["vp.panel"], T.settings["vp.classic"], T.settings["vp.scale"] = "1", nil, "80"
        check("old profiles start with the inspection grid", not T.switch("vp.classic"))
        W.scroll, W.target = W:maxScroll(), W:maxScroll()
        frames(2)
        check("style unavailable without Viewpoint", not C.boxOf("switch", "vp.classic"))
        check("no placement control without Viewpoint", not C.boxOf("switch", "vp.world"))
        KnoxCompat = {vpHas = function(part) return part == "panel" end}
        frames()
        local function press(key)
            local r = C.boxOf("switch", key)
            check(key .. " is in view", r and r.y >= W.L.viewY and r.y + r.h <= W.L.viewY + W.L.viewH)
            if not r then return end
            W:onMouseDown(r.x + 3, r.y + 3)
            W:onMouseUp(r.x + 3, r.y + 3)
            frames()
        end
        press("vp.world")
        check("crosshair placement saved independently", saved == 1 and T.settings["vp.world"] == "0"
            and not T.switch("vp.classic") and T.switch("vp.panel") and T.look("vp.scale") == 80)
        press("vp.classic")
        check("classic list ignores placement", not C.boxOf("switch", "vp.world"))
        check("classic choice saved without changing the panel or scale", saved == 2 and T.switch("vp.classic")
            and T.switch("vp.panel") and T.look("vp.scale") == 80 and C.boxOf("slider", "vp.scale"))
        press("vp.panel")
        check("Viewpoint keeps the saved style but disables both controls", not T.switch("vp.panel")
            and T.switch("vp.classic") and not C.boxOf("switch", "vp.classic") and not C.boxOf("slider", "vp.scale"))
        press("vp.panel")
        check("classic choice restored", T.switch("vp.classic") and C.boxOf("slider", "vp.scale"))
        press("vp.classic")
        check("grid restored without disabling Knox", saved == 5 and T.switch("vp.panel") and not T.switch("vp.classic"))
        check("grid remembers crosshair placement", not T.switch("vp.world"))
        press("vp.world")
        check("3D placement restored", saved == 6 and T.settings["vp.world"] == "1")
        press("vp.panel")
        check("no placement control when Knox panel is off", not C.boxOf("switch", "vp.world"))
        press("vp.panel")
        check("3D survives panel toggle", T.switch("vp.world") and C.boxOf("switch", "vp.world"))
    end)
    KnoxCompat, T.saveSettings = compat, save
    T.settings["vp.panel"], T.settings["vp.classic"], T.settings["vp.scale"] = panel, classic, scale
    T.settings["vp.world"] = world
    check("stencil", W.stencils == 0, W.stencils)
    SCREEN.h = was
    T.refresh()
    open()
end)

run("changing tabs invalidates card controls before the next draw", function()
    local cards = KnoxSettingsCards
    page("look")
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    frames()
    local tri = cards.boxOf("tri", "skin")
    check("skin control drawn", tri ~= nil)
    if not tri then return end
    local x, y = tri.x + 2, tri.y + 2
    for _, name in ipairs({"modules", "look"}) do
        for i, p in ipairs(S.PAGES) do
            if p == name then
                local r = W:sideRect(i)
                W:onMouseDown(r[1] + 2, r[2] + 2)
                break
            end
        end
    end
    check("tab round trip clears old controls", W.page == "look" and not cards.mouseDown(W, x, y))
end)

-- (the mockup's: Apply in the foot on the modules' page while a module waits; Close 40 px from the right)
run("apply only where it means something", function()
    page("look")
    check("none on look", not W:hasApply())
    local cr = W:closeButtonRect()
    check("close at the right", cr[1] + cr[3] == math.floor((1480 - 1 - 40) * W.L.z + 0.5), cr[1] + cr[3])
    page("modules")
    check("none on modules unchanged", not W:hasApply())
    local name = T.MODULES[1]
    W.want[name] = not W.want[name]
    check("changed: on modules", W:hasApply())
    local ar = W.L.applyR
    check("apply left of close", ar[1] + ar[3] < cr[1], ar[1] + ar[3])
    page("look")
    check("changed: not on look", not W:hasApply())
    page("modules")
    W.want[name] = not W.want[name]
    check("back: gone", not W:hasApply())
end)

run("module row with the scroll", function()
    page("modules")
    W.target = W:maxScroll()
    settle()
    local items = W.L.pages.modules.items
    local last
    for _, e in ipairs(items) do if e.kind == "mod" then last = e end end
    local y = W:pageTop() + last.y + last.switchY + 4
    local was = W.want[last.key]
    if y > W.L.viewY and y < W.L.viewY + W.L.viewH then
        W:onMouseDown(W.L.x0 + 28*W.L.z, y)
        W:onMouseUp(W.L.x0 + 28*W.L.z, y)
        check("toggled", W.want[last.key] == not was)
        W.want[last.key] = was
    else
        check("last module in view", false, y)
    end
end)

run("the main menu card advances the video on each visible frame",function()
    page("modules")
    local P=KnoxFirstRunPics
    local oldFrame,oldTex=P.frame,P.videoTex
    local stamp,shown=0,{}
    P.frame=function() stamp=stamp+1 oldFrame() end
    P.videoTex=function(name)
        if name=="modules_settings" then shown[#shown+1]=stamp end
        return nil
    end
    local want,animations=W.want.menu,T.settings.anim
    W.want.menu,T.settings.anim=true,"1"
    W.scroll,W.target=0,0
    frames(3)
    check("video receives three distinct game frames",#shown==3 and shown[1]<shown[2] and shown[2]<shown[3])
    W.scroll,W.target=W:maxScroll(),W:maxScroll()
    frames(2)
    check("hidden video does not advance",#shown==3)
    P.frame,P.videoTex=oldFrame,oldTex
    W.want.menu,T.settings.anim=want,animations
end)

run("live animation previews in the Russian settings window", function()
    local core=getCore()
    local lang, anim = core.getOptionLanguageName, T.settings.anim
    core.getOptionLanguageName=function() return "RU" end
    KnoxSettingsPics.words()
    local st={}
    local now=10
    for _,group in ipairs(T.ANIM_GROUPS) do
        for _,id in ipairs(group.keys) do
            st.focus=id
            for _, mode in ipairs({"1", "0"}) do
                T.settings.anim = mode
                local before = DRAWN
                KnoxSettingsPics.anim(W,st,0,0,800,230,.65,now)
                check("live " .. id .. " mode " .. mode, st.playing == id and st.labelKey == id
                    and st.scene.on == T.animOn(id) and DRAWN > before)
                now=now+.2
            end
        end
    end
    core.getOptionLanguageName, T.settings.anim = lang, anim
    KnoxSettingsPics.words()
end)

run("module samples use their own state", function()
    page("modules")
    local M = KnoxSettingsModules
    for _, group in ipairs(M.groups) do
        for _, name in ipairs(group.list) do
            local e = item("modules","mod",name)
            local saved = W.want[name]
            W.want[name] = true
            W.scroll = math.min(W:maxScroll(),e.y)
            W.target = W.scroll
            mouse(W.L.x0+100,W.L.viewY+100)
            frames()
            check("draw " .. name,e.sample.time ~= nil)
            if name == "rmenu" then
                local st=e.sample
                mouse(st.x+120*st.scale,st.y+80*st.scale)
                frames()
                st.selected=1
                check("wheel wraps to last reload row", M.input(W,"wheel",-1) and st.selected==8)
                check("arrow wraps to first reload row", M.input(W,"arrow",1) and st.selected==1)
            end
            check("interaction preserves switch " .. name,W.want[name])
            W.want[name]=saved
        end
    end
end)

run("module clicks use the event position even before the next redraw", function()
    local st = {x = 100, y = 50, scale = 2, time = 0, target = 1, count = 2,
        left = 0, top = 0, right = 100, bottom = 50,
        controls = {{id = 1, x = 0, y = 0, w = 40, h = 50}, {id = 2, x = 60, y = 0, w = 40, h = 50}}}
    local ui = {page = "modules", want = {newgame = true}, inView = function() return true end,
        moduleUnder = {key = "newgame", sample = st}}
    local M = KnoxSettingsModules
    check("click selects the second control despite the stale hover", M.input(ui,"click",nil,240,70) and st.mode == 1)
    check("click in the gap does not select the old control", not M.input(ui,"click",nil,200,70) and st.mode == 1)
    ui.closing = true
    check("closing blocks preview input", not M.input(ui,"click",nil,110,70) and st.mode == 1)
end)

run("fluid preview forwards input to the game window only in its visible bounds", function()
    local fluid = {getX = function() return 100 end, getY = function() return 50 end,
        getWidth = function() return 200 end, getHeight = function() return 150 end,
        mouseOverWindow = function(_, x, y) return x >= 0 and y >= 20 end,
        onMouseDown = function(self, x, y)
            self.clickX, self.clickY, self.dragging = x, y, true
            return true
        end}
    local ui = {page = "modules", want = {fluids = true}, inView = function() return true end,
        moduleUnder = {key = "fluids"}, previewGuests = {fluids = fluid}}
    local M = KnoxSettingsModules
    check("clipped part does not receive clicks", not M.input(ui,"click",nil,130,60) and not fluid.dragging)
    check("visible part receives local coordinates", M.input(ui,"click",nil,130,90)
        and fluid.clickX == 30 and fluid.clickY == 40)
    ui.closing = true
    M.input(ui,"release")
    check("release also clears the fluid slider while closing", not fluid.dragging)
end)

run("oven preview uses the same temperature scale as the game", function()
    local degree = string.char(176)
    local stove, microwave = T.OVEN_TEMPERATURES.stove, T.OVEN_TEMPERATURES.microwave
    check("stove upper stop in Celsius", T.ovenTemperatureText(stove[#stove], true) == "150" .. degree .. "C")
    check("microwave upper stop in Fahrenheit",
        T.ovenTemperatureText(microwave[#microwave], false) == "130" .. degree .. "F")
end)

run("expanded animations keep their controls within the card", function()
    local C = KnoxSettingsCards
    page("look")
    mouse(W.L.x0 + 10, W.L.viewY + 40)
    local fold
    for scroll = 0, W:maxScroll(), 48 do
        W.scroll, W.target = scroll, scroll
        frames()
        local b = C.boxOf("animFold", "anim")
        if b and b.y >= W.L.viewY and b.y + b.h < W.L.viewY + W.L.viewH then
            fold = b
            break
        end
    end
    check("fold visible", fold ~= nil)
    if not fold then return end
    local knob = C.boxOf("switch", "anim")
    if knob then
        local old, painted, draw = T.settings.anim, false, W.drawRect
        local bx, by, bw, bh = knob.x, knob.y, knob.w, knob.h
        W.drawRect = function(self, x, y, w, h, a, r, g, b)
            if x == bx and y == by and w == bw and h == bh and a == 0.15 then painted = true end
            return draw(self, x, y, w, h, a, r, g, b)
        end
        mouse(bx + 3, by + 3)
        for _, value in ipairs({"0", "1"}) do
            T.settings.anim, painted = value, false
            frames()
            check("hover fill for anim=" .. value, painted)
        end
        W.drawRect, T.settings.anim = draw, old
        mouse(W.L.x0 + 10, W.L.viewY + 40)
    else
        check("animation switch found for hover test", false)
    end
    local x, y = fold.x + 4, fold.y + 4
    local collapsedHeight = W:maxScroll()
    local previousMaster = T.settings.anim
    T.settings.anim = "1"
    local start = clock
    W:onMouseDown(x, y)
    W:onMouseUp(x, y)
    W:prerender()
    check("starts at collapsed height", W:maxScroll() == collapsedHeight)
    clock = start + 125
    W:prerender()
    fold = C.boxOf("animFold", "anim")
    check("fold stays in place during opening", fold and fold.y + 4 == y)
    local mid = W:maxScroll()
    clock = start + 250
    W:prerender()
    local full = W:maxScroll()
    check("halfway at 125 ms", mid > collapsedHeight and full > mid and math.abs(mid * 2 - full - collapsedHeight) <= 1)
    check("fully open at 250 ms", full > collapsedHeight)
    W:onMouseDown(x, y)
    clock = clock + 125
    W:prerender()
    check("halfway at 125 ms on close", math.abs(W:maxScroll() - mid) <= 1)
    W:onMouseDown(x, y)
    W:prerender()
    check("reversing preserves current height", math.abs(W:maxScroll() - mid) <= 1)
    clock = clock + 250
    W:prerender()
    check("reopened after reversing", W:maxScroll() == full)

    local group = T.ANIM_GROUPS[1]
    local key = group.keys[1]
    local previous = T.settings[key]
    local on = T.switch(key)
    for scroll = W.scroll, W:maxScroll(), 24 do
        W.scroll, W.target = scroll, scroll
        frames()
        local b = C.boxOf("switch", key)
        if b and b.y >= W.L.viewY and b.y + b.h < W.L.viewY + W.L.viewH then
            W:onMouseDown(b.x + 3, b.y + 3)
            W:onMouseUp(b.x + 3, b.y + 3)
            break
        end
    end
    check("a revealed animation switch can be clicked", T.switch(key) ~= on)
    T.settings[key], T.settings.anim = previous, previousMaster
end)

run("categories dragged on a scrolled page", function()
    page("order")
    W.target = W:maxScroll()
    settle()
    check("category list is in the right column", W.L.cats.x0 > (W.L.x0 + W.L.x1) / 2)
    local before = KnoxOrder.catOrder()
    local oy = W:pageTop()
    local row = W:catRect(1, oy)
    check("category plate fills the column without arrow space", row[1] == W.L.cats.x0 and row[3] == W.L.cats.x1 - W.L.cats.x0)
    local x, y = row[1] + 20, row[2] + 3
    if y < W.L.viewY then
        -- (the first row scrolled away at this size: take the last in view)
        check("first row in view", false, y)
        return
    end
    mouse(x, y)
    W:onMouseDown(x, y)
    check("taken", W.catDrag ~= nil)
    MOUSE.down[0] = true
    local row3 = W:catRect(3, oy)
    local ty = row3[2] + 3
    mouse(x, ty)
    local anim, animSettings = T.settings.anim, T.settings["anim.settings"]
    T.settings.anim, T.settings["anim.settings"] = "1", "1"
    frames()
    check("held plate follows the cursor", math.abs(W.catSlots[before[1]] - 3) < 0.01)
    check("adjacent plate starts sliding", W.catSlots[before[2]] > 1 and W.catSlots[before[2]] < 2)
    MOUSE.down[0] = false
    W:onMouseUp(x, ty)
    local after = KnoxOrder.catOrder()
    check("moved", after[3] == before[1] and after[1] == before[2], table.concat(after, ","))
    frames(25)
    check("adjacent plate settles in its new slot", W.catSlots[before[2]] == 1)
    T.settings.anim, T.settings["anim.settings"] = anim, animSettings
end)

run("animation previews pick the hovered scene and restart on toggle", function()
    local ui = ISPanel:new(0, 0, 1000, 352)
    local pics, st = KnoxSettingsPics, {}
    local count = 0
    for _, group in ipairs(T.ANIM_GROUPS) do
        for _, key in ipairs(group.keys) do
            st.focus = key
            pics.anim(ui, st, 0, 0, 1000, 352, 1, 0)
            pics.anim(ui, st, 0, 0, 1000, 352, 1, 1.5)
            check(key .. " starts at its own time", st.playing == key and st.scene.at == 0)
            count = count + 1
        end
    end
    check("all 23 animation rows", count == 23)
    st.focus = "anim.settle"
    pics.anim(ui, st, 0, 0, 1000, 352, 1, 2)
    local old = T.settings[st.focus]
    T.settings[st.focus] = st.scene.on and "0" or "1"
    pics.anim(ui, st, 0, 0, 1000, 352, 1, 2.5)
    check("toggle resets the scene", st.scene.at == 2.5 and st.scene.on == T.animOn(st.focus))
    T.settings[st.focus] = old
    T.unclip(ui)
end)

run("controls preview pins above its bindings", function()
    page("controls")
    local L = W.L
    local cd = L.pages.controls.controlCards[1]
    local e = cd.binds[1]
    check("inventory preview has room", cd.picH > 0 and cd.st ~= nil)
    W.scroll = math.max(0, cd.y + L.viewH - 40)
    W.target = W.scroll
    local r = W:plateRect(e, W:pageTop())
    mouse(r[1] + 4, r[2] + 4)
    frames(1)
    check("preview still draws when scrolled", cd.st.id ~= nil)
    check("the binding lies under the pinned preview", r[2] >= L.viewY and r[2] + 4 < L.viewY + cd.picH)
    W:onMouseDown(r[1] + 4, r[2] + 4)
    W:onMouseUp(r[1] + 4, r[2] + 4)
    check("covered binding cannot capture", W.capture == nil)
end)

run("control previews draw and change when a gesture is hovered", function()
    local pics = KnoxSettingsPics
    local state = {}
    local ui = ISPanel:new(0, 0, 1000, 400)
    for _, id in ipairs({"toggle", "quickMove", "select", "alt", "open", "rotate", "lock", "sort", "hotbarMove", "menu", "inspect", "quickItems"}) do
        pics.controls(ui, state, 0, 0, 1000, 400, 1, 0, id)
        pics.controls(ui, state, 0, 0, 1000, 400, 1, 1.9, id)
        check(id .. " selected", state.id == id)
    end
end)

run("Viewpoint at 160 percent fits both card sizes with long names and extra rows", function()
    local keepSearch, keepScale = T.settings.search, T.settings["vp.scale"]
    local keepClassic = T.settings["vp.classic"]
    local oldSearch = KnoxSearch
    KnoxSearch = {drawCurrent = function(_, _, _, w, h, frac)
        assert(w > 0 and h > 0 and frac >= 0 and frac <= 1)
    end}
    T.settings["vp.scale"], T.settings["vp.classic"] = "160", "0"
    local items, order = {}, {}
    for i = 1, 12 do
        items[i] = {type = "Base.Pop", name = "Item " .. i .. string.rep(" with an unusually long translated name", 3) .. " end",
            c = i + 2, kg = 0.3, cat = "food", w = 1, h = 1, use = "drink"}
        order[i] = i
    end
    local maxH = KnoxSettingsPics.vpH(true)
    for _, size in ipairs({{565, 352}, {564, maxH}}) do
        local w, h = size[1], size[2]
        local ui = ISPanel:new(0, 0, w, h)
        local plate, allInside, fullName
        ui.drawRect = function(_, x, y, rw, rh, a, r, g, b)
            local c = T.color.cell
            -- The grid has separate tile faces. Ignore the narrow bevels and keycaps.
            if a > 0.5 and r == c.r and g == c.g and b == c.b and rw == rh and rw >= 16 then
                plate = {x, y, rw, rh}
                allInside = allInside ~= false and x > 0 and y > 0 and x + rw < w and y + rh < h
            end
        end
        ui.drawText = function(_, s)
            if string.find(s, "Item ", 1, true) == 1 and string.sub(s, -4) == " end" then fullName = true end
        end
        local state = KnoxFirstRunPics.newVp(true, items, order)
        T.settings.search = "0"
        T.clipBound(ui, 0, 0, w, h)
        local outerClips = ui.stencils
        for i = 0, 19 do KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, i / 2, true) end
        T.settings.search = "1"
        for i = 20, 40 do KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, i / 4 + 10, true) end
        check("inspection tiles stay in " .. w .. "x" .. h, plate and allInside and state.L.cols == 5)
        check("long names scroll without truncation", fullName and state.L.detailSlide ~= nil)
        -- Reuse the live card, including its search clock, through both style changes.
        check("grid clips balanced before changing style", ui.stencils == outerClips)
        T.settings["vp.classic"] = "1"
        for i = 0, 40 do KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, 21 + i / 4, true) end
        check("classic search clips balanced", ui.stencils == outerClips)
        T.settings.search = "0"
        KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, 32, true)
        -- Every row has its own weight. The stub's doubled translation keys can leave only "..." for a name.
        local drawn = {}
        ui.drawText = function(_, s) drawn[s] = true end
        KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, 33, true)
        local count = 0
        for _, row in ipairs(state.rows) do if drawn[row.wtext] then count = count + 1 end end
        check("classic shows all rows before scrolling", count == #items and ui.stencils == outerClips, count)
        T.settings["vp.classic"], plate = "0", nil
        KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, 34, true)
        check("returning to inspection starts with a prompt", not state.expanded and not plate)
        KnoxFirstRunPics.vp(ui, state, 0, 0, w, h, 1.6, 36, true)
        check("same preview expands back into tiles", state.expanded and plate and state.L.cols == 5)
        T.clipBound(ui)
        check("stencil balanced", ui.stencils == 0)
    end
    T.settings.search, T.settings["vp.scale"], T.settings["vp.classic"] = keepSearch, keepScale, keepClassic
    KnoxSearch = oldSearch
end)

run("a plate catches a key", function()
    page("controls")
    local e
    for _, it in ipairs(W.L.pages.controls.items) do
        if it.kind == "bind" and KnoxControls.action(it.key).kind == "key" then e = it break end
    end
    check("a key action", e ~= nil)
    W.target = 0
    settle()
    local r = W:plateRect(e, W:pageTop())
    local x, y = r[1] + 4, r[2] + 4
    W:onMouseDown(x, y)
    W:onMouseUp(x, y)
    check("catching", W.capture ~= nil and W.capture.id == e.key)
    frames()
    W:keyReleased(30)
    check("bound", KnoxControls.get(e.key) == "key:30", KnoxControls.get(e.key))
    check("done", W.capture == nil)
    clock = clock + 200
    check("esc closes", W:keyReleased(Keyboard.KEY_ESCAPE) and W.closing)
end)

run("main menu: the modules first", function()
    S.lastPage = nil
    local was = PLAYER
    PLAYER = nil
    open()
    check("modules", W.page == "modules", W.page)
    PLAYER = was
    W:close()
end)

-- the winter bar's look (the author, 2026-11-01): the ice skin second, worn in the bar unless a skin
-- was chosen; the frost on a frame under the mouse
do
    local T = KnoxTheme
    check("skins: the ice second", T.SKINS[2].id == "ice", T.SKINS[2].id)
    local chosen = T.settings["skin"]
    T.settings["skin"] = nil
    local sand = T.color.accent.r
    T.barLook(true)
    check("bar: the ice", T.skin() == "ice" and T.color.accent.r ~= sand and math.abs(T.color.accent.b - 0xe0 / 255) < 0.001)
    check("bar: the ice's own ink", math.abs(T.color.ink.b - 0x1b / 255) < 0.001)
    local n, out = 0, 0
    local ui = {drawRect = function(_, x, y, w, h, a)
        n = n + 1
        if x < -4 or y < -4 or x + w > 124 or y + h > 44 or not (a > 0) then out = out + 1 end
    end}
    local function frame(hot)
        n = 0
        T.frost(ui, 0, 0, 120, 40, hot, 1)
        return n
    end
    check("frost: nothing without the mouse", frame(false) == 0)
    local t0 = getTimestampMs()
    clock = t0
    local a0 = frame(true)
    clock = t0 + 100
    local a1 = frame(true)
    clock = t0 + 400
    local a2 = frame(true)
    check("frost: it grows", a0 < a1 and a1 < a2, a0 .. " " .. a1 .. " " .. a2)
    check("frost: chips and cracks", a2 > 25, a2)
    check("frost: on and round its frame", out == 0, out)
    clock = t0 + 500
    check("frost: the mouse gone, still there", frame(false) == a2)
    clock = t0 + 1000
    check("frost: faded", frame(false) == 0)
    check("frost: gone for good", frame(false) == 0)
    -- (the menu's item: a wide plate, with more cracks, dark ones)
    local darkR = {}
    local plate = {drawRect = function(_, x, y, w, h, a, r)
        n = n + 1
        darkR[r] = true
    end}
    n = 0
    clock = t0 + 2000
    T.frost(plate, -20, 3, 520, 50, true, 1, true)
    clock = t0 + 2400
    n = 0
    T.frost(plate, -20, 3, 520, 50, true, 1, true)
    check("frost: more on a wide plate", n > a2 * 2, n)
    check("frost: dark on a plate", darkR[T.color.ink.r] == true and darkR[T.color.bright.r] == nil)
    -- (left while it faded, undrawn: grows anew when the mouse is back)
    clock = t0 + 2500
    T.frost(plate, -20, 3, 520, 50, false, 1, true)
    clock = t0 + 3500
    n = 0
    T.frost(plate, -20, 3, 520, 50, true, 1, true)
    check("frost: back after a while, from the start", n < a2, n)
    -- (an item sliding in, its place changing every frame: it grows on - overhaul, 2026-11-04)
    local sliding = {drawRect = function() n = n + 1 end}
    clock = t0 + 5000
    n = 0
    T.frost(sliding, -30, 0, 120, 40, true, 1)
    local first = n
    for i = 1, 8 do
        clock = t0 + 5000 + i * 50
        n = 0
        T.frost(sliding, -30 + i * 3, 0, 120, 40, true, 1)
    end
    check("frost: an item sliding in grows on", n > first, first .. " " .. n)
    -- (a small button)
    for i = 1, 8 do T.frost(ui, 4 + i, 4, 24, 24, true, 0.5) end
    T.barLook(false)
    check("bar gone: the sand", T.skin() == "sand" and T.color.accent.r == sand)
    n = 0
    T.frost(ui, 0, 0, 120, 40, true, 1)
    check("frost: off out of the bar", n == 0)
    T.settings["skin"] = "blood"
    T.barLook(true)
    check("bar: a chosen skin stays", T.skin() == "blood")
    T.campLook()
    check("camp: a chosen skin stays", T.skin() == "blood")
    T.barLook(false)
    -- (the two main skins follow the place in the menu, whichever is saved; the game wears the saved one)
    for _, saved in ipairs({"sand", "ice"}) do
        T.settings["skin"] = saved
        T.barLook(true)
        check("place: the bar's ice on " .. saved, T.skin() == "ice" and T.skinChosen() == saved)
        T.barLook(false)
        T.campLook()
        check("place: the camp's sand on " .. saved, T.skin() == "sand" and T.skinChosen() == saved)
        T.barLook(false)
        check("place: its own in the game, " .. saved, T.skin() == saved)
    end
    T.settings["skin"] = chosen
    T.applySkin()
end

-- frame handlers with nothing to do in a game: off as one starts, by the modules on
-- (a profiler report, 2026-11-06)
do
    local T = KnoxTheme
    local active, modules = T.active, T.modules
    local gone = {}
    local event = {Remove = function(f) gone[f] = true end}
    local function start()
        for _, f in ipairs(Events.OnGameStart.list) do f() end
    end
    local menuOnly, kept, anyGame, other = function() end, function() end, function() end, function() end
    T.active = true
    T.modules = {newgame = true}
    T.offInGame(event, menuOnly)
    T.offInGame(event, kept, "newgame")
    T.offInGame(event, anyGame, "game")
    T.offInGame(event, other, "dashboard", "hotbar")
    start()
    check("in a game: a menu's handler off", gone[menuOnly] == true)
    check("in a game: kept by its module", gone[kept] == nil)
    check("in a game: no game module, off", gone[anyGame] == true)
    check("in a game: none of its modules, off", gone[other] == true)
    T.modules = {hotbar = true}
    local anyGame2, other2 = function() end, function() end
    T.offInGame(event, anyGame2, "game")
    T.offInGame(event, other2, "dashboard", "hotbar")
    start()
    check("in a game: a game module on, kept", gone[anyGame2] == nil)
    check("in a game: the second module named keeps it", gone[other2] == nil)
    T.active, T.modules = active, modules
end

run("setup wizard starts once over either main menu", function()
    local F, B = KnoxFirstRun, KnoxFirstRunBye
    -- The DEV bench also subscribes after the wizard. Dispatch the frame in order.
    local function watch()
        for _, fn in ipairs(Events.OnPreUIDraw.list) do fn() end
    end
    local function key(code)
        for _, fn in ipairs(Events.OnKeyPressed.list) do fn(code) end
    end
    local active, module, finished = T.active, T.modules.menu, T.settings.firstrun
    local main, scene = MainScreen.instance, KnoxMenuScene
    if S.instance then finishClose(S.instance) end
    local place, current, toggle = "camp", KnoxMenuPlace.current, KnoxMenuPlace.toggle
    KnoxMenuPlace.current = function() return place end
    KnoxMenuPlace.toggle = function() place = place == "camp" and "bar" or "camp" return place end
    local stock = ISPanel:new(0, 0, 0, 0)
    stock.bottomPanel = ISPanel:new(0, 0, 0, 0)
    MainScreen.instance = stock
    T.active, T.modules.menu, T.settings.firstrun = true, false, nil
    KnoxMenuScene = {}
    watch()
    check("stock menu: wizard waits for the title screen", F.instance == nil)
    clock = clock + 1600
    watch()
    check("stock menu: wizard opens without a Knox scene", F.instance ~= nil and not F.hiding)
    F.instance:apply("menu", "bar")
    check("stock menu: saves the scene choice while keeping Knox menu off", place == "bar" and not T.on("menu"))
    F.instance:finish()
    F.close(true)
    check("stock menu: completion is saved and logo plays", T.settings.firstrun == "1" and B.instance ~= nil)
    B.stop()
    watch()
    check("stock menu: completed wizard does not reopen", not F.busy())
    key(Keyboard.KEY_M)
    check("stock menu: M reopens the wizard", F.instance ~= nil)
    F.close(false)

    T.modules.menu, T.settings.firstrun = true, nil
    KnoxMenuScene.instance = {mode = "idle", startMs = clock - 1600}
    watch()
    check("Knox menu: waits for scene controls to hide", F.hiding and KnoxMenuScene.uiHidden and not F.instance)
    KnoxMenuScene.instance.uiOff = true
    watch()
    check("Knox menu: wizard opens as soon as the controls are hidden", F.instance ~= nil and not F.hiding)
    F.close(false)
    T.active, T.modules.menu, T.settings.firstrun = active, module, finished
    MainScreen.instance, KnoxMenuScene = main, scene
    KnoxMenuPlace.current, KnoxMenuPlace.toggle = current, toggle
end)

run("the card layout does not measure discarded rows", function()
    local name, text, names, obsolete = KnoxControls.name, getText, 0, 0
    KnoxControls.name = function(key) names = names + 1 return name(key) end
    getText = function(key, ...)
        if key == "IGUI_Knox_Camp_Reset_Sure" then obsolete = obsolete + 1 end
        return text(key, ...)
    end
    local ok, err = pcall(open)
    KnoxControls.name, getText = name, text
    check("one title per binding", ok and names == #KnoxControls.ACTIONS + #KnoxControls.VP_ACTIONS and obsolete == 0, err or names)
end)

run("server sizes cannot overwrite a personal scale across a press, drag or release", function()
    local C, net, scale, save, down = KnoxSettingsCards, KnoxNet, T.settings["grid.scale"], T.saveSettings, MOUSE.down[0]
    local saved = 0
    T.saveSettings = function() saved = saved + 1 end
    T.settings["grid.scale"] = "120"
    KnoxNet = {mp = function() return true end}
    run("size control", function()
        page("game")
        mouse(W.L.x0 + 10, W.L.viewY + 40)
        local b
        local function findSlider()
            for y = 0, W:maxScroll() + 120, 120 do
                W.scroll, W.target = y, y
                frames()
                b = C.boxOf("slider", "grid.scale")
                if b and W:inView(b.x + 2, b.y + 2) then return b.x + 2, b.y + 2 end
            end
        end
        local x, y = findSlider()
        mouse(x, y)
        MOUSE.down[0] = true
        KnoxNet.scale = 180
        W:onMouseDown(x, y)
        check("server profile after draw invalidates a stale press", not C.drag and T.settings["grid.scale"] == "120")
        W:onMouseUp(x, y)
        KnoxNet.scale = nil
        W:onMouseDown(x, y)
        check("editable before the config arrives", C.drag and T.settings["grid.scale"] == "50")
        KnoxNet.scale = 180
        frames()
        check("late config clears drag before next release", not C.drag and not C.boxOf("slider", "grid.scale")
            and saved == 0 and T.settings["grid.scale"] == "120")
        W:onMouseUp(x, y)
        KnoxNet.scale, T.settings["grid.scale"] = nil, nil
        x, y = findSlider()
        W:onMouseDown(x, y)
        check("press on a default setting", C.drag ~= nil)
        KnoxNet.scale = 110
        W:onMouseUp(x, y)
        check("config on release preserves an absent preference", not C.drag and saved == 0 and T.settings["grid.scale"] == nil)
        KnoxNet.mp = function() return false end
        x, y = findSlider()
        W:onMouseDown(x, y)
        MOUSE.down[0] = false
        W:onMouseUp(x, y)
        check("single player saves the new scale once", not C.drag and saved == 1 and T.settings["grid.scale"] == "50")
    end)
    C.mouseUp()
    KnoxNet, T.settings["grid.scale"], T.saveSettings, MOUSE.down[0] = net, scale, save, down
end)

run("resize and tab changes cancel stale presses", function()
    local height = SCREEN.h
    W.pressed, W.catDrag, W.thumbDrag, W.moduleMachineDrag = "reset", {i=1}, {}, {drag=true}
    SCREEN.h = height + 1
    frames()
    check("resize drops presses against old geometry", not W.pressed and not W.catDrag and not W.thumbDrag and not W.moduleMachineDrag)
    W:onMouseUp(1, 1)
    SCREEN.h = height
    frames()
    page("modules")
    W.moduleUnder, W.moduleSlotDrag = {key="rmenu"}, {sample={}}
    page("look")
    check("leaving modules releases sample input immediately", not W.moduleUnder and not W.moduleSlotDrag)
end)

run("module preferences stay separate from the current SP or MP session", function()
    local core, reloads, writes, data = getCore(), 0, 0, ""
    local player, client, started, pageWas = PLAYER, isClient, T.gameStarted, S.lastPage
    local settings, modules, delay, writer = T.settings, T.modules, core.DelayResetLua, KnoxStorage.writer
    T.settings = {["module.devices"]="0", ["grid.scale"]="140", ["addon.test"]="keep"}
    T.modules = {}
    for _, key in ipairs(T.MODULES) do T.modules[key] = T.moduleSaved(key) end
    KnoxStorage.writer = function()
        return {write = function(_, line) data = data .. line end, close = function() writes = writes + 1 end}
    end
    core.DelayResetLua = function() reloads = reloads + 1 end
    run("module profile", function()
        PLAYER, S.lastPage, T.gameStarted = nil, nil, nil
        isClient = function() return true end
        open()
        check("client between characters still uses in-game defaults", W.page == "look")
        W.want.inventory = false
        finishClose(W)
        check("close without Apply keeps the profile", writes == 0 and T.moduleSaved("inventory"))
        open()
        W.want.inventory = false
        W:apply()
        check("MP player missing: save only", writes == 1 and reloads == 0 and T.modules.inventory and not T.moduleSaved("inventory"))
        check("hidden devices and unrelated fields survive", string.find(data, "module.devices=0", 1, true)
            and string.find(data, "addon.test=keep", 1, true) and string.find(data, "grid.scale=140", 1, true))
        isClient, T.gameStarted = function() return false end, true
        open()
        check("same session reads pending switches", not W.want.inventory and not W.want.devices)
        W.want.menu = false
        W:apply()
        check("SP game with no current player waits too", writes == 2 and reloads == 0 and T.modules.menu)
        T.gameStarted = nil
        open()
        W:apply()
        check("main menu applies pending switches", writes == 3 and reloads == 1)
        finishClose(W)
    end)
    PLAYER, isClient, T.gameStarted, S.lastPage = player, client, started, pageWas
    T.settings, T.modules, core.DelayResetLua, KnoxStorage.writer = settings, modules, delay, writer
end)

run("thread uses current visible tiles and quietly ignores collapsed grids", function()
    local actions, screen, windows = KnoxActions, KnoxScreen, KnoxContainerWindow
    local rect = KnoxThread.sourceRect
    local item, other = {}, {}
    local function view(left)
        local e = {item=item, items={item}, x=1, y=2}
        local L = {placed={e}, tally={}, cellAt=function(self) return self.placed[1] end}
        return {layout=L, container={}, left=left, shown={[item]={x=1,y=2}},
            getAbsoluteX=function(self) return self.left end, getAbsoluteY=function() return 7 end,
            getIsVisible=function() return true end, isReallyVisible=function(self) return not self.hidden end,
            tileRect=function(_, a) return 1+a.x*20, 1+a.y*20, 19, 39 end,
            rebuild=function() error("a collapsed inventory may not be rebuilt by a thread") end}
    end
    local pocket, bag, loot, nested = view(10), view(50), view(90), view(130)
    local s = {inventory={sections={{view=pocket},{view=bag}}}, loot={view=loot}, player=function() return PLAYER end}
    KnoxScreen, KnoxContainerWindow = {instance=s}, {list={{view=nested}}}
    KnoxActions = {activeContainer=function() return bag.container end,
        allViews=function() return {bag,pocket,loot,nested} end}
    run("tile sources", function()
        local x,y,w,h = rect(item)
        check("active section first", x==70 and y==47 and w==20 and h==40)
        check("skip own window", rect(item,bag)==30)
        bag.left=60
        check("fresh screen position on scroll", rect(item)==80)
        bag.hidden, pocket.hidden = true,true
        check("parent tab hidden", rect(item)==110)
        loot.layout.placed[1].reserved = true
        check("do not point to a reserved tile", rect(item)==150)
        local stack = {item=other, items={other,item}, x=3, y=0}
        nested.layout.placed[1], nested.shown[item], nested.layout.tally["stack"] = stack,nil,{n=2}
        check("item joined a stack", rect(item)==190)
        stack.items[2] = {}
        check("same-sized stack with another item", rect(item)==nil)
        s.quickSlots = {view(180)}
        local slot = s.quickSlots[1]
        slot.item,slot.getWidth,slot.getHeight = function() return item end,function() return 45 end,function() return 45 end
        check("attached item", rect(item)==180)
        KnoxActions.newsViews = {}
        check("news cannot attach a thread to real gear", rect(item)==nil)
        KnoxActions.newsViews,slot.hidden = nil,true
        check("hidden quick slot", rect(item)==nil)
        local hand, both = view(190), view(230)
        hand.kind,hand.items,hand.liveItem = "hand",function() return {item} end,function() return nil end
        both.kind,both.items = "both",hand.items
        hand.getWidth, hand.getHeight, both.getWidth, both.getHeight = slot.getWidth,slot.getHeight,slot.getWidth,slot.getHeight
        s.equipment={slots={hand,both}}
        check("held in both hands", rect(item)==230)
    end)
    KnoxActions, KnoxScreen, KnoxContainerWindow = actions, screen, windows
end)

run("wizard releases hidden controls, drawings and clicks on close and DEV reload", function()
    local F, B, P = KnoxFirstRun, KnoxFirstRunBye, KnoxFirstRunPics
    local active, module, finished = T.active, T.modules.menu, T.settings.firstrun
    local sw, sh, scene, main = SCREEN.w, SCREEN.h, KnoxMenuScene, MainScreen.instance
    local blocked = KnoxStorage.blocked["knox_settings.txt"]
    local tex, hint = P.tex, KnoxSettingsTab.showReturnHint
    if S.instance then finishClose(S.instance) end
    T.active, T.modules.menu, T.settings.firstrun = true, true, nil
    MainScreen.instance = ISPanel:new(0,0,0,0)
    KnoxMenuScene = {instance={mode="idle", startMs=clock-1600}}
    local texture, requested = {}, {}
    P.tex = function(path)
        if path == "media/ui/firstrun/shadow.png" then return texture end
        requested[path] = true
    end
    run("setup lifecycle", function()
        local function watch() for _, fn in ipairs(Events.OnPreUIDraw.list) do fn() end end
        KnoxStorage.blocked["knox_settings.txt"] = true
        check("unavailable profile does not block the rest of the menu", not F.waits())
        KnoxStorage.blocked["knox_settings.txt"] = nil
        F.open()
        check("menu hides for the wizard", F.hiding and KnoxMenuScene.uiHidden)
        F.close(false)
        check("cancel before opening releases the menu", not F.busy() and not KnoxMenuScene.uiHidden)
        F.open()
        KnoxMenuScene = nil
        watch()
        check("scene removed while waiting", not F.busy())
        T.modules.menu = false
        F.open()
        local function near(x,y) return math.abs(x-y)<0.00001 end
        for _, size in ipairs({{1920,1080},{1280,1024},{3440,1440}}) do
            SCREEN.w, SCREEN.h = size[1],size[2]
            local u, slices = F.instance, {}
            u.javaObject.DrawSubTextureRGBA = function(_, image, sx, sy, _, _, x, y, w, h, r, g, b, a)
                if image==texture then slices[sy*1000+sx]={x=x, y=y, w=w, h=h, alpha=a} end
            end
            clock=clock+400
            u:update()
            u:render()
            local mid, right, bottom = slices[100100], slices[100156], slices[156100]
            check("nine slices meet vertically and horizontally at " .. size[1],
                mid.alpha==0.7 and near(mid.y+mid.h,bottom.y) and near(mid.x+mid.w,right.x)
                and near(right.h,mid.h) and near(bottom.w,mid.w) and near(slices[0].w,225*u.L.z))
            u:frost(1,10,10,20,20,true,false,1)
            local x,y=SCREEN.w/2-60,SCREEN.h/2
            check("visible menu choice", u:hitAt(x,y)=="card")
            F.knoxHotReload()
            check("new wizard ignores old hit boxes", F.instance ~= u and not F.instance:hitAt(x,y))
            check("replaced wizard released", not luaHolds(T,u) and not luaHolds(KnoxFirstRunUI,u) and not luaHolds(P,u))
        end
        local u = F.instance
        u.javaObject.DrawSubTextureRGBA=function() end
        u:render()
        local x,y=SCREEN.w/2-60,SCREEN.h/2
        u:onMouseDown(x,y)
        u:goStep("search")
        clock=clock+330
        u:update()
        check("swapping step cancels an earlier press", not u.down and not u:hitAt(x,y))
        u:frost(1,10,10,20,20,true,false,1)
        F.close(false)
        check("closed wizard released", not luaHolds(F,u) and not luaHolds(T,u)
            and not luaHolds(KnoxFirstRunUI,u) and not luaHolds(P,u))
        local hints=0
        KnoxSettingsTab.showReturnHint=function() hints=hints+1 end
        for _, place in ipairs({"camp","bar"}) do
            requested={}
            B.start(place)
            clock=clock+1900
            B.instance:render()
            check("logo variant " .. place, requested["media/ui/firstrun/logo_k" .. (place=="bar" and "_w" or "") .. ".png"])
            clock=clock+5299
            B.instance:render()
            check("logo still present before 7.2s", B.instance~=nil)
            clock=clock+2
            B.instance:render()
            check("logo finishes after 7.2s", not F.busy())
        end
        check("one hint on each finish", hints==2)
    end)
    F.close(false)
    B.stop()
    P.tex, KnoxSettingsTab.showReturnHint = tex, hint
    KnoxStorage.blocked["knox_settings.txt"] = blocked
    SCREEN.w, SCREEN.h, KnoxMenuScene, MainScreen.instance = sw, sh, scene, main
    T.active, T.modules.menu, T.settings.firstrun = active, module, finished
end)

run("DEV filming panel: scenes, marks, player ownership and live settings tabs", function()
    local R, oldKnox, oldScreen = KnoxStudio, Knox, KnoxScreen
    local oldReader, read, write = getModFileReader, KnoxStorage.reader, KnoxStorage.writer
    local getPlayerAt, oldSearch, oldLoot, client = getSpecificPlayer, KnoxSearch, KnoxLootPanel, isClient
    local function reader(text)
        local lines, i = {}, 0
        for line in string.gmatch(text .. "\n", "([^\n]*)\n") do table.insert(lines, line) end
        return {readLine = function() i = i + 1 return lines[i] end, close = function() end}
    end
    local marks = "1.1|1\r\n1.2|10\n1.3|1bad"
    function getModFileReader(_, path) return reader(readfile(root .. "/42/" .. path)) end
    function KnoxStorage.reader() return reader(marks) end
    function KnoxStorage.writer()
        marks = ""
        return {write = function(_, s) marks = marks .. s end, close = function() end}
    end
    local function player(god)
        return {god = god, isGodMod = function(p) return p.god end,
                setGodMod = function(p, on) p.god = on end}
    end
    local p0, p1 = player(true), player(false)
    function getSpecificPlayer(n) if n == 1 then return p1 end return p0 end
    Knox, KnoxScreen = {open = function() end}, nil
    R.start(1)
    local p = R.instance
    check("actual filming file", #R.scenes >= 20)
    check("first unfinished valid scene", p.sel == 2 and not R.done["1.2"] and not R.done["1.3"])
    for _, scene in ipairs(R.scenes) do
        for _, name in ipairs(scene.actions) do check("action " .. name, type(R.ACTIONS[name]) == "function") end
    end
    p:go(1)
    p:prerender()
    local buttons, tools, nav = p.btns, p.tools, p.nav
    p:prerender()
    check("still frame uses existing layout", buttons == p.btns and tools == p.tools and nav == p.nav)
    local old = p.btns[1]
    local pressed
    p.run = function(_, id) pressed = id end
    p:go(2)
    p:onMouseDown(old[1]+1, old[2]+1)
    check("no previous action between frames", not pressed)
    p.run = nil
    p:prerender()
    local done = p.nav[2]
    p:onMouseDown(done[1]+1, done[2]+1)
    check("only valid scenes saved and next selected", marks == "1.1|1\r\n1.2|1\r\n" and p.sel == 3)
    p:prerender()
    local nextPage = p.nav[3]
    p.btns = {{nextPage[1], nextPage[2], nextPage[3], nextPage[4], "setup", id = "God"}}
    p:onMouseDown(nextPage[1]+1, nextPage[2]+1)
    check("visible navigation wins over a long setup button", p.sel == 4 and not R.god and not p1.god)
    R.knoxHotReload()
    check("reloaded scene keeps the same window and selection", p == R.instance and p.sel == 4)
    p:prerender()
    local oldTools = p.tools
    T.refresh()
    p:prerender()
    check("theme change refreshes geometry", p.tools ~= oldTools and p.stencils == 0)
    p:run("God")
    p:prerender()
    check("toolbar reflects temporary state", string.find(p.tools[4][5], ": +", 1, true))
    check("temporary god mode applied to the second player", p1.god and R.god)
    R.stop()
    check("only the correct player restored", not p1.god and p0.god)
    R.start(0)
    p = R.instance
    p:run("God")
    p:run("God")
    check("pre-existing god mode survives the toggle", p0.god)
    R.start(0)
    check("restart removes previous window", not p.inUIManager and R.instance ~= p)
    p0.god = false
    R.instance:run("God")
    local other = player(true)
    p0 = other
    R.stop()
    check("replacement player untouched", p0.god and not R.god)
    if S.instance then finishClose(S.instance) end
    R.ACTIONS.SetModules()
    local w = S.instance
    check("modules opened", w.page == "modules")
    w.target, w.scroll = 72, 72
    R.ACTIONS.SetOrder()
    check("existing window switches page", w == S.instance and not w.closing and w.page == "order" and w.target == 0)
    w:close()
    R.ACTIONS.SetControls()
    check("closing window switches page", w == S.instance and not w.closing and w.page == "controls")
    finishClose(w)
    local item = {hasModData = function() return true end, getModData = function(it) return it.md end, md = {knoxK = true}}
    local list = {size = function() return 1 end, get = function() return item end}
    local box = {getType = function() return "crate" end, getItems = function() return list end}
    local invalidated = 0
    KnoxSearch = {known = {[item] = true}, contentsChanged = function() invalidated = invalidated + 1 end}
    KnoxScreen = {instance = {loot = {containers = {{container = box}}}, close = function() end}}
    KnoxLootPanel = {unmarkSeen = function() end}
    isClient = function() return true end
    R.ACTIONS.Research(p0, 0)
    check("MP character marks remain separate from world items", item.md.knoxK == true)
    isClient = function() return false end
    invalidated = 0
    R.ACTIONS.Research(p0, 0)
    check("SP search and cached count reset", not item.md.knoxK and not KnoxSearch.known[item] and invalidated == 1)
    getSpecificPlayer, KnoxSearch, KnoxLootPanel, isClient = getPlayerAt, oldSearch, oldLoot, client
    getModFileReader, KnoxStorage.reader, KnoxStorage.writer = oldReader, read, write
    Knox, KnoxScreen = oldKnox, oldScreen
end)

print(string.format("settings: %d pass, %d FAIL", pass, fail))
if fail > 0 then error("settings tests failed") end
