# Real Knox handlers, including B42.23's drinking action. No game process.
param([string]$Classes = '')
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
    (Join-Path $PSScriptRoot 'ui_input_pre.lua')
    (Join-Path $game 'media\lua\shared\TimedActions\ISDrinkFluidAction.lua')
)
foreach ($module in 'MenuSkin','Controls','WindowDrag','InspectWindow','HandModels','Character','OptionTooltip','Tooltip') {
    $files += Join-Path $knox ("Knox" + $module + ".lua")
}
$files += Join-Path $PSScriptRoot 'ui_input.lua'
Push-Location $game
try {
    & $java -cp $cp $run @files
    if ($LASTEXITCODE) { throw 'Input or tooltip test failed' }
} finally {
    Pop-Location
}
