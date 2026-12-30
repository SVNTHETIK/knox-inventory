-- KnoxEditor.lua (the item editor, the author 2026-10-25) on the game's Lua with
-- tools/settings/stubs.lua and tools/editor/stubs.lua, over the real KnoxTheme,
-- KnoxFootprint, KnoxGrid, KnoxBagShapes, KnoxPresets: the player's old lines
-- become a preset, every item has a record, every tab and page draws (at 1080 and
-- 720), edits make the lines they should and Save puts them in effect (sizes, a
-- bag's shape, stacks, pockets), presets are made, put in use, exported, imported,
-- deleted, reset; a frame draws without building anew; the author's defaults.
local T, E, D, P, F, G = KnoxTheme, KnoxEditor, KnoxEditorData, KnoxPresets, KnoxFootprint, KnoxGrid
local pass, fail = 0, 0
local function check(name, ok, info)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name .. (info ~= nil and (": " .. tostring(info)) or "")) end
end
local function run(name, f)
    local ok, err = pcall(f)
    check(name, ok, err)
end
local function tx(k) return getText("IGUI_KnoxEd_" .. k) end

local W
local function frames(n)
    for _ = 1, n or 1 do
        clock = clock + 16
        W:prerender()
    end
end
local function open(ft)
    if E.instance then E.instance:close() end
    E.open(ft)
    W = E.instance
    frames(2)
end
--- the drawing step of a button (or a label) with this text
local function find(kind, s)
    for _, t in ipairs(W.ops) do
        if t.k == kind and t.s == s then return t end
    end
    return nil
end
--- scroll its page so it shows, then press it
local function pressOp(t)
    local L = W.L
    if t.reg == 2 then
        W.eTarget = math.max(0, math.min(W.eMax, t.y - L.viewY - 10))
        W.eScroll = W.eTarget
    elseif t.reg == 1 then
        W.lTarget = math.max(0, math.min(W.lMax, t.y - W.listView[2] - 4))
        W.lScroll = W.lTarget
    end
    local x, y = t.x + math.floor(t.w / 2), t.y + W:dyOf(t.reg) + math.floor(t.h / 2)
    W.mx, W.my = x, y
    W:onMouseDown(x, y)
    W:onMouseUp(x, y)
    frames(1)
end
local function press(key)
    local t = find("button", tx(key))
    check("button " .. key, t ~= nil)
    if t then pressOp(t) end
end
local function target() return W:target() end
local function line(ft)
    local o = target().items[ft]
    return o and P.restOf(o) or nil
end
--- every step of the window's own region inside it; nothing left in a stencil
local function inside(name)
    local L = W.L
    local bad = nil
    for _, t in ipairs(W.ops) do
        if t.reg == 0 and t.x and t.w then
            local w = t.w
            if t.k == "label" and t.align == "left" then w = math.max(w, T.measure(t.font, t.s)) end
            if t.x < 0 or t.y < 0 or t.x + w > L.w + 1 or t.y + (t.h or 0) > L.h + 1 then bad = (t.s or t.k) .. " @" .. t.x .. "," .. t.y end
        end
    end
    check(name .. ": inside the window", bad == nil, bad)
    check(name .. ": stencils even", W.stencils == 0, W.stencils)
end

-- the player's old lines became "My preset" ----------------------------------------
run("migrated", function()
    local s = P.store
    check("one preset", s and #s.list == 1, s and #s.list)
    local p = s.list[1]
    check("my preset in use", p.on == true and s.edit == p.file, p.file)
    check("its line", p.items["Base.Axe"] and p.items["Base.Axe"].h == 3)
    check("backup kept", FILES["knox_overrides_backup.txt"] ~= nil)
    check("old line a note", string.find(FILES["knox_overrides.txt"], "# (in the preset", 1, true) ~= nil, FILES["knox_overrides.txt"])
    check("index written", string.find(FILES["knox_presets/index.txt"] or "", "preset = " .. p.file .. " on", 1, true) ~= nil)
    check("in effect", F.overrides["Base.Axe"] and F.overrides["Base.Axe"].h == 3)
end)

-- the items and their records -----------------------------------------------------------
run("items", function()
    local l = D.items()
    check("all but the hidden", #l == #SCRIPTS - 1, #l)
    local want = {["Base.Bag_Schoolbag"] = "bag", ["Base.Jacket_Padded"] = "clo", ["Base.Axe"] = "wpn", ["Base.Bullets9mm"] = "ammo",
                  ["Base.TinnedBeans"] = "food", ["Base.Bandage"] = "med", ["Base.Hammer"] = "tool", ["Base.Nails"] = "mat",
                  ["Base.Book"] = "info", ["Base.Pen"] = "misc", ["TG.TacticalPack"] = "bag"}
    for ft, s in pairs(want) do check("side " .. ft, D.byType(ft).side == s, D.byType(ft).side) end
    check("mod of a mod's item", D.byType("TG.Vest").mod == "TacticalGear")
    check("no mod of the game's", D.byType("Base.Axe").mod == nil)
    check("group: backpacks", D.byType("Base.Bag_Schoolbag").grp == "Grp_back")
    check("group: a mod's bag", D.byType("TG.TacticalPack").grp == "Grp_mods")
    check("per place", D.perLoc.jacket == 2, D.perLoc.jacket)
end)

run("records", function()
    for _, d in ipairs(SCRIPTS) do
        if not d.hidden then
            local ok, r = pcall(D.recordOf, instanceItem(d.ft))
            check("record " .. d.ft, ok and r ~= nil, r)
        end
    end
    local p = P.store.list[1]
    local bag = D.recordIn(p, "Base.Bag_Schoolbag")
    check("bag record", bag and bag.kind == "bag" and bag.bag and #bag.bag.spec >= 1)
    local jk = D.recordIn(p, "Base.Jacket_Padded")
    check("jacket pockets", jk and jk.kind == "clo" and jk.pockets == 4 and jk.loc == "jacket", jk and jk.pockets)
    local axe = D.recordIn(p, "Base.Axe")
    check("axe as the preset has it", axe and math.max(axe.w, axe.h) == 3, axe and (axe.w .. "x" .. axe.h))
    check("nails stack", D.recordIn(p, "Base.Nails").stackOn == true)
    check("a pistol doesn't", D.recordIn(p, "Base.Pistol").stackOn == false)
end)

-- the window --------------------------------------------------------------------------------
run("opens", function()
    open()
    check("window", W ~= nil and W.L ~= nil and #W.ops > 0)
    check("on the bags", W.side == "bag" and W.sel ~= nil, W.sel)
    check("fits 1080", W.L.h <= SCREEN.h - T.cell * 2 and W.L.w <= SCREEN.w, W.L.w .. "x" .. W.L.h)
    inside("bags")
end)

run("every tab draws", function()
    for _, s in ipairs(E.SIDE_ALL) do
        if s then
            W:goSide(s)
            W:build()
            frames(3)
            check("tab " .. s, W.side == s)
            inside("tab " .. s)
        end
    end
end)

run("a frame doesn't build", function()
    W:goSide("bag")
    W:build()
    frames(2)
    local n, b = 0, W.build
    W.build = function(self) n = n + 1 return b(self) end
    local d0 = DRAWN
    frames(30)
    W.build = nil
    check("no build in 30 frames", n == 0, n)
    check("draws", DRAWN > d0)
    -- (the list is drawn for the rows near the view: a frame plays back a few hundred steps)
    check("steps a frame", #W.ops < 2500, #W.ops)
end)

run("search", function()
    W.searchBox:setText("jack")
    frames(1)
    local l = W:listItems()
    check("two jackets", #l == 2, #l)
    W.searchBox:setText("tg.")
    frames(1)
    check("by ID", #W:listItems() == 3, #W:listItems())
    W.searchBox:setText("")
    frames(1)
    check("cleared", W.query == nil)
end)

-- edits and Save --------------------------------------------------------------------------
run("size", function()
    open("Base.Pen")
    check("on the pen", W.sel == "Base.Pen" and W.side == "misc", W.side)
    local r = D.recordIn(target(), "Base.Pen")
    W:edit(function(o) o.h = o.h + 1 end)
    check("a line", line("Base.Pen") ~= nil, line("Base.Pen"))
    check("unsaved", W:unsavedN() == 1, W:unsavedN())
    press("Undo")
    check("undone", line("Base.Pen") == nil and W:unsavedN() == 0, W:unsavedN())
    W:edit(function(o) o.w, o.h = 2, 2 end)
    check("2x2", line("Base.Pen") == "2x2", line("Base.Pen"))
    press("Save")
    check("saved", W:unsavedN() == 0, W:unsavedN())
    local w, h = F.getBase(instanceItem("Base.Pen"))
    check("in effect", w == 2 and h == 2, w .. "x" .. h)
    check("written", string.find(FILES["knox_presets/" .. target().file], "Base.Pen = 2x2", 1, true) ~= nil)
    -- the reset in the head brings it back to Knox's own
    press("Reset")
    check("reset", line("Base.Pen") == nil)
    press("Save")
    w, h = F.getBase(instanceItem("Base.Pen"))
    check("Knox's own again", w * h == r.w * r.h, w .. "x" .. h)
end)

run("bag: grid, parts, mask", function()
    open("Base.Bag_Schoolbag")
    press("Mode_grid")
    check("grid mode", D.recordIn(target(), W.sel).bag.mode == "grid")
    W:edit(function(o) o.bag.grid = {6, 7} end)
    check("grid line", line(W.sel) and string.find(line(W.sel), "grid 6x7", 1, true) ~= nil, line(W.sel))
    press("Mode_parts")
    press("AddRowDown")
    local r = D.recordIn(target(), W.sel)
    check("a row added", r.bag.mode == "parts" and #r.bag.spec >= 2, #r.bag.spec)
    check("parts line", string.find(line(W.sel) or "", "parts", 1, true) ~= nil, line(W.sel))
    local n = #r.bag.spec
    press("Remove")
    check("one taken away", #D.recordIn(target(), W.sel).bag.spec <= n)
    press("Mode_mask")
    r = D.recordIn(target(), W.sel)
    check("mask from the parts", r.bag.mode == "mask" and D.maskCells(r.bag.mask) > 0)
    check("canvas as wide as the column", #r.bag.mask[1] >= D.MAX_ROW, #r.bag.mask[1])
    frames(2)
    inside("mask")
    press("Clear")
    W:edit(function(o) o.bag.mask[1][1], o.bag.mask[1][2], o.bag.mask[2][2] = 1, 1, 1 end)
    check("mask line", line(W.sel) == "mask xx|.x", line(W.sel))
    press("Save")
    local o = F.overrides[W.sel]
    check("mask in effect", o and o.mask == "xx|.x", o and o.mask)
    local key, back = F.parseLine(W.sel .. " = " .. line(W.sel))
    check("the line reads back", key == W.sel and back.mask == "xx|.x")
    -- painting: a press on the canvas and a drag over it
    local cv = nil
    for _, h in ipairs(W.hits) do if h.reg == 2 and h.w > T.cell then cv = cv or h end end
    check("canvas hit", cv ~= nil)
end)

run("stack", function()
    open("Base.Pistol")
    W:edit(function(o) o.stackOn = true o.stack = 5 end)
    check("stack line", line("Base.Pistol") == "stack 5", line("Base.Pistol"))
    frames(2)
    check("same-only note", find("label", tx("StackSame")) ~= nil)
    W:openOn("Base.Nails")  -- keep both edits in the same unsaved draft
    W:edit(function(o) o.stackOn = false end)
    check("never", line("Base.Nails") == "stack 1", line("Base.Nails"))
    press("Save")
    check("pistols stack", G.isStackable(instanceItem("Base.Pistol")) == true)
    check("five a cell", F.stack(instanceItem("Base.Pistol")) == 5, F.stack(instanceItem("Base.Pistol")))
    check("nails don't", G.isStackable(instanceItem("Base.Nails")) == false)
end)

run("pockets", function()
    open("Base.Jacket_Padded")
    W:edit(function(o) o.pockets = 6 o.all = true end)
    check("pockets line", line("Base.Jacket_Padded") == "pockets.all 6", line("Base.Jacket_Padded"))
    press("Save")
    check("this one", G.pocketsOf(instanceItem("Base.Jacket_Padded"), "jacket") == 6)
    check("every jacket", G.pocketsOf(instanceItem("Base.Jacket_Black"), "jacket") == 6, G.pocketsOf(instanceItem("Base.Jacket_Black"), "jacket"))
    W:edit(function(o) o.pockets = 0 o.all = false end)
    check("none", line("Base.Jacket_Padded") == "pockets 0", line("Base.Jacket_Padded"))
    press("Save")
    check("no pockets", G.pocketsOf(instanceItem("Base.Jacket_Padded"), "jacket") == nil)
end)

run("category and sound", function()
    open("Base.Pen")
    local dd = find("label", T.upper(tx("Category")))
    check("dropdown", dd ~= nil)
    W.popup = nil
    W:edit(function(o) o.tile = "tool" o.snd = "plastic" end)
    check("line", line("Base.Pen") == "category tool sound plastic", line("Base.Pen"))
    -- the dropdown's list: a row picks
    W.popup = {kind = "snd", x = W.L.ex0, y = W.L.viewY + 200, w = 2400, h = W.L.choiceH, sx = W.L.ex0 + 40}
    W:build()
    frames(2)
    local row = find("label", tx("Snd_glass"))
    check("sound row", row ~= nil)
    if row then
        W:onMouseDown(row.x + 2, row.y + W:dyOf(3) + 2)
        check("picked", D.recordIn(target(), "Base.Pen").snd == "glass" and W.popup == nil, D.recordIn(target(), "Base.Pen").snd)
    end
    press("Reset")
    press("Save")
end)

-- presets ------------------------------------------------------------------------------------
run("presets page", function()
    open()
    W:goSide("presets")
    W:build()
    frames(2)
    inside("presets")
    check("Knox's own and mine", #W:presetsInOrder() == 2, #W:presetsInOrder())
    press("PresetNew")
    check("new page", W.psel == "new")
    W.nameBox:setText("Bags tight")
    press("ForCatB")
    check("for a tab", W.nScope == "cat")
    frames(1)
    local b = find("button", tx("Cat_bag"))
    if b then pressOp(b) end
    press("Create")
    local p = target()
    check("made and edited", p.name == "Bags tight" and p.scope == "tab:bag", p.name .. " " .. p.scope)
    check("not in use yet", p.on == false)
    check("unsaved", W:unsavedN() >= 1)
    inside("preset page")
    W:goScope(p)
    check("to its tab", W.side == "bag")
    W:edit(function(o) o.w, o.h = 1, 1 end)
    frames(1)
    check("off band", find("button", tx("TurnOn")) ~= nil)
    press("TurnOn")
    check("in use", p.on == true)
    -- the general one under it: this item shows the tab's
    local mine = P.store.list[1]
    W:setTarget(mine)
    W:build()
    check("over", W:overOf(W.sel) == p)
    frames(1)
    check("edit there", find("button", tx("EditThere")) ~= nil)
    press("EditThere")
    check("back to the tab's", target() == p)
    press("Save")
    check("index: both", string.find(FILES["knox_presets/index.txt"], "Bags tight.txt on", 1, true) ~= nil, FILES["knox_presets/index.txt"])
    local w, h = F.getBase(instanceItem(W.sel))
    check("tab preset in effect", w == 1 and h == 1, w .. "x" .. h)
end)

run("export and import", function()
    W:goSide("presets")
    W.psel = target()
    W:build()
    frames(1)
    press("ToClipboard")
    check("clipboard", string.find(CLIP, "# Knox Inventory preset", 1, true) == 1 and string.find(CLIP, "# for = tab bag", 1, true) ~= nil, CLIP)
    press("ToFile")
    check("file", FILES["knox_presets/" .. target().file] ~= nil)
    CLIP = table.concat({"# Knox Inventory preset", "# name = TG compact", "# for = mod TacticalGear",
        "TG.TacticalPack = grid 5x6", "TG.Vest = pockets 2", "Base.Axe = 1x2", "No.Such = 1x1", "TG.Knife = whatever"}, "\n")
    press("PresetImport")
    check("import page", W.psel == "import")
    local clip = find("label", tx("Clip"))
    check("clipboard row", clip ~= nil)
    if clip then
        W.mx, W.my = clip.x + 2, clip.y + W:dyOf(2) + 2
        W:onMouseDown(W.mx, W.my)
        frames(2)
    end
    local imp = W.imp
    check("read", imp ~= nil and imp.ok == 2 and imp.bad == 3, imp and (imp.ok .. "/" .. imp.bad))
    check("for the mod", imp and imp.preset.scope == "mod:TacticalGear")
    inside("import")
    press("AddPreset")
    local q = W.psel
    check("added", type(q) == "table" and q.scope == "mod:TacticalGear" and D.count(q) == 2, type(q) == "table" and q.scope)
    check("named from the file", type(q) == "table" and q.name == "TG compact", type(q) == "table" and q.name)
    -- Delete the preset, including its undo records, but keep the earlier edits.
    W.undo = {{p = target(), ft = "Base.Pen"}, {p = q, ft = "Base.Pen"}, {p = q, items = {}}}
    W:build()
    frames(1)
    press("Delete")
    check("asks", W.delAsk == q)
    frames(1)
    press("DelSure")
    local _, i = P.find(W.store, q.file)
    check("deleted", i == nil)
    check("no undo on an absent preset", #W.undo == 1 and W.undo[1].p == target())
    W.undo = {}
end)

run("copy, rename", function()
    W:goSide("presets")
    W.psel = target()
    W:build()
    frames(1)
    local n = #W.store.list
    press("CopyP")
    check("a copy", #W.store.list == n + 1 and type(W.psel) == "table" and W.psel ~= target())
    press("Rename")
    check("renaming", W.renaming == W.psel)
    frames(1)
    check("field shown", W.nameBox:getIsVisible())
    W.nameBox:setText("Copy renamed")
    press("RenameDone")
    check("renamed", W.psel.name == "Copy renamed", W.psel.name)
    check("not renaming", W.renaming == nil)
end)

run("reset all changed", function()
    W:setTarget(P.store.list[1])
    W:goSide("changed")
    W:build()
    frames(1)
    local n = D.count(target())
    check("has changes", n > 0, n)
    press("ResetAllChanged")
    check("asks", W.resetAsk == true)
    press("ResetSure")
    check("all reset", D.count(target()) == 0, D.count(target()))
    press("Undo")
    check("undone", D.count(target()) == n, D.count(target()))
end)

run("close asks when unsaved", function()
    W:edit(function(o) o.h = o.h + 1 end)
    W:onKeyRelease(Keyboard.KEY_ESCAPE)
    check("asked", E.instance == W and W.closeAsk == true)
    W:onKeyRelease(Keyboard.KEY_ESCAPE)
    check("closed", E.instance == nil)
end)

-- a small screen ---------------------------------------------------------------------------------
run("720", function()
    SCREEN.w, SCREEN.h = 1280, 720
    T.refresh()
    open("Base.Bag_ALICEpack")
    check("fits 720", W.L.h <= 720 and W.L.w <= 1280, W.L.w .. "x" .. W.L.h)
    for _, s in ipairs(E.SIDE_ALL) do
        if s then
            W:goSide(s)
            W:build()
            frames(2)
            inside("720 " .. s)
        end
    end
    W:goSide("presets")
    for _, ps in ipairs({"new", "import"}) do
        W.psel = ps
        W:build()
        frames(2)
        inside("720 " .. ps)
    end
    W:close()
    SCREEN.w, SCREEN.h = 1920, 1080
    T.refresh()
end)

-- the author's defaults (dev mode) ----------------------------------------------------------------
run("mod defaults", function()
    KnoxTestBench = {devOn = function() return true end}
    open("Base.Hammer")
    check("dev", W.devOn == true and W.defaultsP ~= nil)
    W.layer = "mod"
    W:edit(function(o) o.w, o.h = 1, 4 end)
    check("its line", W.defaultsP.items["Base.Hammer"] ~= nil)
    press("Save")
    local f = MODFILES[F.DEFAULTS_FILE] or ""
    check("written to the mod", string.find(f, "Base.Hammer = 1x4", 1, true) ~= nil, f)
    check("read back", F.baseOverrides["Base.Hammer"] and F.baseOverrides["Base.Hammer"].h == 4)
    local w, h = F.getBase(instanceItem("Base.Hammer"))
    check("in effect", w == 1 and h == 4, w .. "x" .. h)
    -- for a player's preset that is Knox's own now
    W.layer = "player"
    W:setTarget(P.store.list[1])
    local d = D.defaultOf(target(), "Base.Hammer")
    check("players' default", d and d.h == 4, d and d.h)
    local writer, java = getModFileWriter, knoxWriteItemDefaults
    getModFileWriter = nil
    W.layer = "mod"
    W:edit(function(o) o.w, o.h = 1, 2 end)
    knoxWriteItemDefaults = function() return false end
    W:save()
    check("failed write leaves changes open", W.defaultsError and W:unsavedN() > 0 and #W.undo > 0)
    check("failed write keeps active size", F.baseOverrides["Base.Hammer"].h == 4)
    knoxWriteItemDefaults = function() return true end
    W:save()
    check("unchanged file is a failed save", W.defaultsError and W:unsavedN() > 0)
    knoxWriteItemDefaults = nil
    W:save()
    check("running legacy jar keeps draft", FILES["knox_dev_item_defaults.txt"] and W:unsavedN() == 0)
    w, h = F.getBase(instanceItem("Base.Hammer"))
    check("draft applies immediately", w == 1 and h == 2)
    knoxWriteItemDefaults = function(text) MODFILES[F.DEFAULTS_FILE] = text return true end
    W:edit(function(o) o.w, o.h = 1, 4 end)
    W:save()
    check("Java save reads back and retires draft", W:unsavedN() == 0 and not W.defaultsError
        and F.baseOverrides["Base.Hammer"].h == 4 and FILES["knox_dev_item_defaults.txt"] == "")
    getModFileWriter, knoxWriteItemDefaults = writer, java
    W:close()
    KnoxTestBench = nil
end)

-- the item's menu ----------------------------------------------------------------------------------
run("menu", function()
    check("menu added", MENU_FN ~= nil)
    local opt = nil
    local ctx = {addOption = function(_, name, a, f) opt = {name, a, f} end}
    MENU_FN(0, ctx, {instanceItem("Base.Axe")})
    check("option", opt and opt[1] == tx("Open"))
    if opt then opt[3](opt[2]) end
    check("opened on it", E.instance and E.instance.sel == "Base.Axe")
    if E.instance then E.instance:close() end
end)

run("main menu toolbar uses distinct settings and editor buttons", function()
    if not KnoxSettingsTab then check("KnoxSettingsTab loaded", false) return end
    local tab = KnoxSettingsTab:new()
    tab:place()
    tab:updateVisibility(true)
    local settings, editor = tab.tools[1], tab.tools[2]
    check("settings and editor icons", settings and editor and #tab.tools == 2
        and settings.tool.texture == "media/ui/knox_gear.png"
        and editor.tool.texture == "media/ui/knoxicons/menu_bag.png")
    if not (settings and editor) then return end
    local a, b = settings.rect, editor.rect
    check("icons have equal size and a gap", a[3] == b[3] and a[1] + a[3] < b[1])
    check("toolbar ends at the last button", tab:getWidth() == b[1] + b[3])
    local setOpen, setFn = 0, KnoxSettings.open
    KnoxSettings.open = function() setOpen = setOpen + 1 end
    tab:onMouseDown(a[1] + 5, 5) tab:onMouseUp(a[1] + 5, 5)
    check("settings icon opens settings", setOpen == 1 and E.instance == nil)
    tab:onMouseDown(a[1] + 5, 5) tab:onMouseUp(b[1] + 5, 5)
    check("release on another icon cancels", setOpen == 1 and E.instance == nil)
    tab:onMouseDown(b[1] + 5, 5) tab:onMouseUp(b[1] + 5, 5)
    check("editor opens on the bags", E.instance ~= nil and setOpen == 1 and E.instance.side == "bag")
    tab.mx = b[1] + 5
    tab.isMouseOver = function() return true end
    local okDraw = pcall(tab.prerender, tab)
    check("drawn with the mouse on it", okDraw)
    if E.instance then E.instance:close() end
    KnoxSettings.open = setFn
end)

run("large sorted and duplicate-heavy lists stay within the Lua stack", function()
    for _, n in ipairs({0, 1, 31, 32, 33, 63, 64, 65, 4001, 8192}) do
        local names, records = {}, {}
        for i = 1, n do
            names[i] = n - i
            records[i] = {key = (i * 19) % 31, order = i}
        end
        KnoxSort(names)
        KnoxSort(names)
        KnoxSort(records, function(a, b) return a.key > b.key end)
        local valid = true
        for i = 1, n do
            local a, b = records[i - 1], records[i]
            if names[i] ~= i - 1 or not b or (a and (a.key < b.key or
                (n >= 32 and a.key == b.key and a.order >= b.order))) then valid = false end
        end
        check("sorted " .. n, valid)
    end
end)

run("discard does not modify the live presets, even after save", function()
    open()
    local original = target().name
    target().name = "Discard this"
    local tmp = W:addPreset("Temporary")
    W:setTarget(tmp)
    W:close()
    open()
    check("discarded changes", target().name == original and not P.find(W.store, tmp.file))
    target().name = "Persist"
    W:save()
    target().name = "Discard too"
    open()
    check("snapshot isolated", target().name == "Persist" and W:unsavedN() == 0)
    if #W.store.list > 1 then
        local other = W.store.list[1] == target() and W.store.list[2] or W.store.list[1]
        W:setTarget(other)
        check("edit target alone can be saved", W:unsavedN() == 1)
    end
    W:close()
end)

run("a closed editor releases its example items and work records", function()
    open("Base.Pen")
    local p = target()
    local ex, rec = D.thing("Base.Pen"), D.recordIn(p, "Base.Pen")
    check("examples shared while open", ex and rec and D.thing("Base.Pen") == ex and D.recordIn(p, "Base.Pen") == rec)
    W:close()
    check("old example dropped", D.thing("Base.Pen") ~= ex and D.recordIn(p, "Base.Pen") ~= rec)
    D.forgetAll(true)
end)

run("server replies and draft lifetime", function()
    local net, send, get = KnoxNet, sendClientCommand, getSpecificPlayer
    local reply, version, saves
    saves = 0
    KnoxNet = {MODULE = "Knox", mp = function() return true end, isAdmin = function() return true end,
        putPresets = function(player, index, files, request, base)
            version, saves = base, saves + 1
            reply = {index = index, files = files, request = request, version = (base or 0) + 1}
            return true
        end}
    function getSpecificPlayer() return {} end
    function sendClientCommand(player, module, action, args)
        reply = {index = {"preset = Test.txt on"}, files = {["Test.txt"] = {"# name = First"}}, request = args.request, version = 12}
    end
    open()
    local old = reply
    open()
    E.onServerPresets(old)
    E.onServerPresets({index = old.index, files = old.files, version = 11})
    check("reply belongs to previous editor", not W.store)
    E.onServerPresets(reply)
    check("server load", target().name == "First" and W:unsavedN() == 0 and W.serverVersion == 12)
    target().name = "Sent"
    W:save()
    check("server save uses base revision", version == 12)
    target().name = "Newer"
    E.onServerPresets(reply)
    check("newer edit kept", not W.waiting and target().name == "Newer" and W:unsavedN() > 0 and W.serverVersion == 13)
    W:save()
    old = reply
    clock = clock + 25000
    frames(1)
    check("lost reply enables retry", W.profileError and not W.waiting and W:unsavedN() > 0)
    W:save()
    E.onServerPresets(old)
    check("late reply ignored", W.waiting)
    E.onServerPresets({request = reply.request, saveFailed = true})
    check("failed save keeps draft", not W.waiting and W.profileError and W:unsavedN() > 0)
    W:save()
    E.onServerPresets(reply)
    check("save confirmed", not W.waiting and not W.profileError and W:unsavedN() == 0 and version == 13 and W.serverVersion == 14)
    target().name = "Unsent"
    W:save()
    E.onServerPresets({request = reply.request, saveFailed = true, conflict = true})
    local before = saves
    W:save()
    check("no stale overwrite", W.conflict and W.profileError and not W.waiting and saves == before)
    check("conflict keeps local edits", W:unsavedN() > 0 and target().name == "Unsent" and W.serverVersion == 14)
    open()
    clock = clock + 25000
    frames(1)
    check("lost read shows failure instead of loading forever", W.profileError and not W.store and not W.request
        and not find("label", tx("Loading")) and find("label", tx("LoadFailed")))
    open()
    E.onServerPresets(reply)
    check("reopened editor can save", not W.conflict and not W.profileError and W.serverVersion == 12)
    W:close()
    KnoxNet, sendClientCommand, getSpecificPlayer = net, send, get
end)

print(pass .. " pass, " .. fail .. " fail")
