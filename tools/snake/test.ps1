# Real Snake, with the game's UI, player, clock and local scores stubbed out.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$run = Join-Path $root 'java\tools\luacheck\LuaRun.java'
$snake = Join-Path $root '42\media\lua\client\Knox\KnoxSnake.lua'
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $PSScriptRoot 'stubs.lua') $snake (Join-Path $PSScriptRoot 'test.lua')
} finally { Pop-Location }
