# Author, 16 Dec 2026. CPU tests for the actual menu classes in the candidate or installed jar.
param([string]$JarPath)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$jdk = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin'
if (!$JarPath) { $JarPath = Join-Path $root '42\media\java\client\KnoxInventoryJava.jar' }
$cp = "$JarPath;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
$out = Join-Path $root 'java\build\winter-test'
[void][IO.Directory]::CreateDirectory($out)
& python (Join-Path $PSScriptRoot 'bake.py')
if ($LASTEXITCODE) { exit $LASTEXITCODE }
& python (Join-Path $PSScriptRoot 'glyphs.py') $game
if ($LASTEXITCODE) { exit $LASTEXITCODE }
& "$jdk\javac.exe" --release 17 -encoding UTF-8 -cp $cp -d $out (Join-Path $PSScriptRoot 'WinterTest.java')
if ($LASTEXITCODE) { exit $LASTEXITCODE }
# JDK 25 warns on the bundled JOML's Unsafe. With 2>&1 PowerShell 5
# makes that warning a terminating error before it reads the test result.
& "$jdk\java.exe" --sun-misc-unsafe-memory-access=allow -cp "$out;$cp" knox.java.WinterTest $root
exit $LASTEXITCODE
