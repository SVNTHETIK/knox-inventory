# Screen rendering and input on the game's Kahlua. Load the module twice for DEV.
param([string]$Classes = '', [string]$TracePrefix = '')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$knox = Join-Path $root '42\media\lua\client\Knox'
$cp = Join-Path $game 'projectzomboid.jar'
$run = Join-Path $root 'java\tools\luacheck\LuaRun.java'
if ($Classes) {
    $cp = (Resolve-Path $Classes).Path + ';' + $cp
    $run = 'LuaRun'
}
$files = @(
    (Join-Path $root 'tools\settings\stubs.lua')
    (Join-Path $knox 'KnoxTheme.lua')
    (Join-Path $root 'tools\lists\slot_pre.lua')
)
foreach ($module in 'Controls','HotbarOrder','Thread','Equipment','InventoryPanel','Snake','SlotPicker','Screen') {
    $files += Join-Path $knox ("Knox" + $module + ".lua")
}
if ($TracePrefix) { $files += 'tracePath=' + [IO.Path]::GetFullPath($TracePrefix) }
$files += @(
    (Join-Path $PSScriptRoot 'pre.lua')
    (Join-Path $knox 'KnoxMain.lua')
    (Join-Path $game 'media\lua\shared\ISBaseObject.lua')
    (Join-Path $game 'media\lua\shared\TimedActions\ISBaseTimedAction.lua')
    (Join-Path $game 'media\lua\shared\TimedActions\ISAttachItemHotbar.lua')
    (Join-Path $game 'media\lua\client\TimedActions\ISDetachItemHotbar.lua')
    (Join-Path $PSScriptRoot 'trace.lua')
    (Join-Path $PSScriptRoot 'test.lua')
    (Join-Path $knox 'KnoxScreen.lua')
    (Join-Path $PSScriptRoot 'reload.lua')
)
Push-Location $game
try {
    & $java -cp $cp $run @files
    if ($LASTEXITCODE) { throw 'Inventory screen test failed' }
} finally {
    Pop-Location
}
