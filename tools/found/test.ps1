# Found window on the game's Kahlua, outside the game.
$ErrorActionPreference = 'Stop'
$mod = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$client = Join-Path $mod '42\media\lua\client\Knox'
$run = Join-Path $mod 'java\tools\luacheck\LuaRun.java'
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $PSScriptRoot 'stubs.lua') `
        (Join-Path $mod '42\media\lua\shared\Knox\KnoxSort.lua') `
        (Join-Path $client 'KnoxDrag.lua') (Join-Path $client 'KnoxActions.lua') `
        (Join-Path $client 'KnoxFoundWindow.lua') (Join-Path $PSScriptRoot 'test.lua')
    if ($LASTEXITCODE -ne 0) { throw 'found test failed' }
} finally { Pop-Location }
