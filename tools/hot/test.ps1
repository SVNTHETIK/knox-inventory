# "Every file loaded twice" (the author's plan 2026-11-10, DEV reloader): all of Knox's Lua
# files in the game's own Lua over stubs.lua, then each run again twice by the DEV reloader's
# engine (java\src\knox\java\KnoxHotEngine.java - the very code the game runs). HotLuaTest.java
# says what is checked. Run once more with the inventory and profiler on (dev.lua),
# then the Java part (javatest\test.ps1): classes swapped as in the game.
#   tools\hot\test.ps1 [-brief]   (-brief: only what failed and the totals - for checkall)
param([switch]$brief)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$mod = (Resolve-Path (Join-Path $here '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$jdk = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin'
$tmp = Join-Path $env:TEMP 'knox_hot_luatest'
New-Item -ItemType Directory -Force $tmp | Out-Null
$ErrorActionPreference = 'Continue'   # (javac's notes on stderr are not errors)
& "$jdk\javac.exe" --release 17 -encoding UTF-8 -nowarn -cp "$game\projectzomboid.jar" -d $tmp `
    (Join-Path $mod 'java\src\knox\java\KnoxHotEngine.java') (Join-Path $mod 'java\src\knox\java\KnoxLuaSource.java') `
    (Join-Path $here 'HotLuaTest.java') (Join-Path $here 'HotScenario.java') (Join-Path $here 'Lifecycle.java') 2>&1 | Where-Object { "$_" -notmatch '^Note:' }
if ($LASTEXITCODE -ne 0) { "hot: FAIL (javac)"; exit 1 }
Push-Location $game
try {
    $files = @((Join-Path $here 'stubs.lua'), (Join-Path $mod '42\media\lua'))
    $out = @(& "$jdk\java.exe" -cp "$tmp;$game\projectzomboid.jar" HotLuaTest @files 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0) { $out += "hot: FAIL (Lua)" }
    $out += @(& "$jdk\java.exe" -cp "$tmp;$game\projectzomboid.jar" HotLuaTest @files (Join-Path $here 'dev.lua') 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0) { $out += "hot-dev: FAIL (Lua)" }
    $out += @(& "$jdk\java.exe" -cp "$tmp;$game\projectzomboid.jar" Lifecycle @files 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0) { $out += "lifecycle: FAIL (events)" }
} finally { Pop-Location }
$out += @(& (Join-Path $here 'javatest\test.ps1') | ForEach-Object { "$_" })
$failed = $LASTEXITCODE -ne 0 -or ($out -match '\bFAIL\b|Exception').Count -ne 0
if ($brief) { $out | Where-Object { $_ -match '^(FAIL|scenario:|hot:|hot-dev:|lifecycle:|javatest:)|Exception' } } else { $out }
if ($failed) { exit 1 }
