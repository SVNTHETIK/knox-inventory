# Audit 30 Dec 2026. CPU tests by default, -GL adds a hidden native context.
# Run in an isolated JVM. No game, profile, Workshop or testbench required.
param([string]$JarPath, [switch]$GL)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$jdk = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin'
if (!$JarPath) { $JarPath = Join-Path $root '42\media\java\client\KnoxInventoryJava.jar' }
$cp = "$JarPath;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
$out = Join-Path $env:TEMP 'knox-runtime'
[void][System.IO.Directory]::CreateDirectory($out)
& "$jdk\javac.exe" --release 17 -encoding UTF-8 -cp $cp -d $out (Join-Path $PSScriptRoot 'RuntimeTest.java')
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$option = @()
if ($GL) { $option += '--gl' }
& "$jdk\java.exe" --sun-misc-unsafe-memory-access=allow --enable-native-access=ALL-UNNAMED '-Djava.awt.headless=true' `
    "-Djava.io.tmpdir=$out" "-Duser.home=$out" -cp "$out;$cp" knox.java.RuntimeTest $root @option
exit $LASTEXITCODE
