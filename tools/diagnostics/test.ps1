# Developer diagnostics on B42 Kahlua, without opening player files or launching the game.
$ErrorActionPreference = 'Stop'
$mod = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$client = Join-Path $mod '42\media\lua\client\Knox'
$shared = Join-Path $mod '42\media\lua\shared\Knox'
$run = Join-Path $mod 'java\tools\luacheck\LuaRun.java'
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run "CLIENT=$client" (Join-Path $mod 'tools\menu\stubs.lua') `
        (Join-Path $PSScriptRoot 'stubs.lua') (Join-Path $shared 'KnoxFootprintData.lua') `
        (Join-Path $shared 'KnoxBagShapes.lua') (Join-Path $shared 'KnoxFootprint.lua') (Join-Path $shared 'KnoxGrid.lua') `
        (Join-Path $client 'KnoxContextMenu.lua') (Join-Path $client 'KnoxMenuMusic.lua') `
        (Join-Path $client 'KnoxSelfTest.lua') (Join-Path $client 'KnoxMeasure.lua') (Join-Path $client 'KnoxDevPanel.lua') `
        (Join-Path $PSScriptRoot 'test.lua')
    if ($LASTEXITCODE -ne 0) { throw 'diagnostics test failed' }
} finally { Pop-Location }
