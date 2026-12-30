-- Menu and car use the same radio controls. No sound emitted.
local ok = ...
local function loadRadio()
    local path = MOD .. "/42/media/lua/client/Knox/KnoxMenuMusic.lua"
    assert(loadstring(readfile(path), "KnoxMenuMusic"))()
end
ISPanel = ISUIElement
ISUIElement.bringToTop = function() end
Events.OnPreMapLoad = {Add = function() end}
local T = KnoxTheme
T.fontTileH, T.fontTile, T.fontText = 18, "Tile", "Text"
T.measure = function(font, s) return #s * 7 end
T.saveSettings = function() end
T.settings["menu.music.shuffle"] = "0"
T.settings["menu.music"], T.settings["car.music"] = "knox", "mine"
local songs = "A/1.ogg\nB/2.ogg\nC/3.ogg\nD/4.ogg\nE/5.ogg\nF/6.ogg\nG/7.ogg\n"
knoxMenuLibrary = function(what)
    if what == "path" then return "X:/Test/" end
    if what == "list" then return "MyFolder/One.ogg\n" end
end
knoxMusicFolder = function() return "Local" end
knoxMusicList = function() return songs end
loadRadio()
local MM, RC = KnoxMenuMusic, KnoxRadioCard
local card = RC:new()
MM.buildList()
local L = card:layout()
ok("initial menu layout", L.add and L.listRows == 6 and #L.chips == 10)
ok("same geometry without a rescan", card:layout() == L)
MM.ctx = "car"
local car = card:layout()
ok("car without desktop library", not car.add and #car.chips == 9)
MM.list = {}
local empty = card:layout()
ok("no stations removes list", not empty.list and empty.h < car.h)
T.cell = 60
ok("cell invalidates width", card:layout().w == math.floor(6.6 * T.cell))
songs = "single.ogg\n"
NOW = NOW + 2100
ok("slow refresh keeps working", #card:layout().chips == 2)
T.settings["car.music"] = "game"
local id, folder, root = MM.theme()
ok("game in car", id == "game" and not folder and root == "game")
T.settings["menu.music"] = "extra:Old"
MM.ctx = "menu"
id, folder, root = MM.theme()
ok("own folder in menu", id == "mine" and folder == "Old" and root == "extra")
-- After the last track of a once-only list, an explicit choice starts a new list.
local seen, oldCore = nil, getCore
getCore = function() return {getOptionMusicVolume = function() return 7 end,
    getOptionSoundVolume = function() return 7 end} end
knoxMusicPlay = function(name) seen = name return true end
knoxMusicPlaying = function() return false end
T.settings["menu.music.repeat"] = "off"
T.settings["menu.music"], MM.ctx = "knox", "menu"
MM.active = true
MM.buildList()
MM.play(#MM.list)
MM.update()
ok("end of a once-only list", MM.ended and not MM.playing)
seen = nil
NOW = NOW + 10000
MM.update()
ok("no automatic restart", not seen and MM.ended)
songs = "Next/1.ogg\nNext/2.ogg\n"
MM.choose("knox:Next")
NOW = NOW + 499
MM.update()
ok("source change keeps the delay", not seen)
NOW = NOW + 1
MM.update()
ok("explicit new list after end", not MM.ended and seen == "Next/1.ogg")
MM.stopTrack()
MM.ctx, MM.ended, MM.resumeAt = "car", false, 2
MM.carAllowed = function() return true end
MM.choose("mine:Next")
NOW = NOW + 500
MM.update()
ok("stale car position cannot select another track", seen == "Next/1.ogg" and MM.at == 1)
MM.stopTrack()
MM.resumeAt, MM.nextAt = 2, 0
MM.update()
ok("same car list resumes correctly", seen == "Next/2.ogg")
MM.stopTrack()
MM.ctx = "menu"
getCore = oldCore
RC.track({4,4,50,50}, false, 1920)
ok("no hidden radio till shown", not RC.instance)
RC.track({4,4,50,50}, true, 1920)
local old = RC.instance
MM.ctx, MM.active, MM.at, MM.paused = "car", true, 1, true
MM.playing, MM.list = {name="a", kind="file"}, {{name="a", title="a"}}
loadRadio()
ok("reload keeps active source", MM.ctx == "car" and MM.paused and MM.at == 1 and MM.playing and MM.list[1].name == "a")
ok("reload keeps the one card", KnoxRadioCard.instance == old)
KnoxRadioCard.destroy()
ok("exit takes old UI down", not old.inUI)
