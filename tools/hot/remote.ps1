# The remote (DEV reloader, 2026-11-10): Lua run in the game that is going, its answer back.
# The game must have Zomboid\Lua\knox_dev.txt (the author's computer); it reads the request
# within about half a second - in the main menu and in a game, paused too.
#   tools\hot\remote.ps1 "return KnoxHot.state()"
#   tools\hot\remote.ps1 -file some.lua
# What the code printed comes back line by line, then "return ..." for each value it returned
# (tables two levels deep). Exit code 1: the game said error, 2: no answer in time.
param([string]$code = '', [string]$file = '', [int]$timeout = 15)
$ErrorActionPreference = 'Stop'
if ($file -ne '') { $code = [IO.File]::ReadAllText((Resolve-Path $file), [Text.Encoding]::UTF8) }
if ($code -eq '') { Write-Output 'remote: no code (give it as the first argument or -file)'; exit 2 }
$lua = Join-Path $env:USERPROFILE 'Zomboid\Lua'
$in = Join-Path $lua 'knox_remote_in.lua'
# B42.23 replies in the active mod's storage. Match only this request.
$outputFiles = @(
    (Join-Path $env:USERPROFILE 'Zomboid\mod_storage\knoxinventory\knox_remote_out.txt'),
    (Join-Path $env:USERPROFILE 'Zomboid\mod_storage\knoxinventorybeta\knox_remote_out.txt'),
    (Join-Path $lua 'knox_remote_out.txt')
)
$id = [DateTime]::UtcNow.Ticks.ToString()
$utf8 = New-Object Text.UTF8Encoding($false)
# The game reads a request ID just once. Publish the entire body with it.
$pending = "$in.$id.pending"
try {
    [IO.File]::WriteAllText($pending, "-- knox remote $id`n$code`n", $utf8)
    if ([IO.File]::Exists($in)) {
        [IO.File]::Replace($pending, $in, [System.Management.Automation.Language.NullString]::Value)
    } else {
        [IO.File]::Move($pending, $in)
    }
} finally {
    if ([IO.File]::Exists($pending)) { [IO.File]::Delete($pending) }
}
$until = (Get-Date).AddSeconds($timeout)
while ((Get-Date) -lt $until) {
    Start-Sleep -Milliseconds 150
    foreach ($out in $outputFiles) {
        if (-not (Test-Path $out)) { continue }
        # Windows must allow ModStorage to replace the previous reply while
        # this poll is reading it (real two-client test, 2026-12-30).
        try {
            $stream = [IO.File]::Open($out, [IO.FileMode]::Open, [IO.FileAccess]::Read,
                ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            try {
                $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
                try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
            } finally { $stream.Dispose() }
        } catch { continue }
        $lines = $text -split "`r?`n"
        if ($lines.Count -lt 2 -or $lines[0] -ne "id $id" -or $lines[1] -eq '') { continue }
        $lines[1..($lines.Count - 1)] | Where-Object { $_ -ne '' } | Write-Output
        if ($lines[1] -eq 'ok') { exit 0 } else { exit 1 }
    }
}
Write-Output "remote: no answer in $timeout s (the game not running, no knox_dev.txt, dev.hot=0, or it is loading)"
exit 2
