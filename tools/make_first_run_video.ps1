# Converts the settings mockup's actual menu recordings to Bink 1 (the game's mode video format).
# The module card uses the mockup's 8 s scenes and 0.8 s fades.
# Pass -TransitionCaptureDir for the transition clips, -CameraCaptureDir for the camera preview,
# or -MenuCaptureDir for the remaining settings cards.
# Needs ffmpeg in PATH and RAD Video Tools in tools/radtools/app.

param([string]$Media = '', [string]$TransitionCaptureDir = '', [string]$CameraCaptureDir = '', [string]$MenuCaptureDir = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if ($Media -eq '') { $Media = Join-Path $root '42/media' }
$src = Join-Path $root '.claude/mockups/settings_v2'
$out = Join-Path $Media 'videos'
$ui = Join-Path $Media 'ui/firstrun'
$takes = @{
    transition_on = @{File = 'Project Zomboid 2026.12.02 - 16.48.08.03.mp4'; Start = '7'; Frames = 1024}
    transition_off = @{File = 'Project Zomboid 2026.12.02 - 16.48.49.04.mp4'; Start = '6'; Frames = 899}
    bar_camera = @{File = 'Project Zomboid 2026.11.16 - 22.42.03.04.mp4'; Start = '7'; Frames = 610}
    camp_settings = @{File = 'Project Zomboid 2026.11.16 - 22.42.31.05.mp4'; Start = '16'; Frames = 797}
}
$names = 'camp', 'bar', 'modules'
if ($TransitionCaptureDir -or $CameraCaptureDir -or $MenuCaptureDir) {
    $names = @()
    if ($TransitionCaptureDir) { $names += 'transition_on', 'transition_off' }
    if ($CameraCaptureDir) { $names += 'bar_camera' }
    if ($MenuCaptureDir) { $names += 'camp_settings', 'modules_settings' }
}
$hdScale = 'fps=60000/1001,scale=1920:1080:flags=lanczos:in_color_matrix=bt709'
$rad = Join-Path $root 'tools/radtools/app/radvideo64.exe'
$tmp = Join-Path ([IO.Path]::GetFullPath($env:TEMP)) ('knox_menu_video_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $out, $ui, $tmp | Out-Null

try {
    $avi = Join-Path $tmp 'menu.avi'
    $bik = Join-Path $tmp 'menu.bik'
    foreach ($n in $names) {
        $mp4 = Join-Path $src "menu_$n.mp4"
        if ($n -eq 'modules') {
            $camp = Join-Path $src 'menu_camp.mp4'
            $bar = Join-Path $src 'menu_bar.mp4'
            $fade = '[0:v][1:v]xfade=transition=fade:duration=0.8:offset=7.2[bar];[bar][0:v]xfade=transition=fade:duration=0.8:offset=14.4'
            & ffmpeg -y -loglevel error -filter_complex_threads 2 -i $camp -i $bar -filter_complex $fade -ss 0.8 -t 14.4 -an -c:v rawvideo -pix_fmt bgr24 $avi
        } elseif ($n -eq 'modules_settings') {
            $camp = Join-Path $MenuCaptureDir $takes.camp_settings.File
            $bar = Join-Path $MenuCaptureDir $takes.bar_camera.File
            $fade = "[0:v]${hdScale},setsar=1,format=yuv444p,split=2[camp][tail];" +
                "[1:v]${hdScale},setsar=1,format=yuv444p[bar];" +
                "[camp][bar]xfade=transition=fade:duration=0.8:offset=7.2[mix];" +
                "[mix][tail]xfade=transition=fade:duration=0.8:offset=14.4[loop]"
            & ffmpeg -y -loglevel error -filter_complex_threads 2 `
                -threads 3 -ss $takes.camp_settings.Start -i $camp -threads 3 -ss $takes.bar_camera.Start -i $bar `
                -filter_complex $fade -map '[loop]' -ss 0.8 -t 14.4 -an -c:v rawvideo -pix_fmt bgr24 $avi
        } elseif ($takes.ContainsKey($n)) {
            $take = $takes[$n]
            $captureDir = switch ($n) {
                'bar_camera' { $CameraCaptureDir }
                'camp_settings' { $MenuCaptureDir }
                default { $TransitionCaptureDir }
            }
            $capture = Join-Path $captureDir $take.File
            & ffmpeg -y -loglevel error -threads 3 -ss $take.Start -i $capture -filter_threads 2 `
                -vf $hdScale -frames:v $take.Frames `
                -an -c:v rawvideo -pix_fmt bgr24 $avi
        } else {
            & ffmpeg -y -loglevel error -i $mp4 -an -c:v rawvideo -pix_fmt bgr24 $avi
        }
        if ($LASTEXITCODE -ne 0) { throw "ffmpeg $n" }

        $p = Start-Process -FilePath $rad -ArgumentList @('binkc', ('"{0}"' -f $avi), ('"{0}"' -f $bik), '/V1', '/o', '/#') -Wait -PassThru -WindowStyle Hidden
        if ($p.ExitCode -ne 0) { throw "radvideo $n" }
        $file = [IO.File]::OpenRead($bik)
        try {
            $header = New-Object byte[] 4
            if ($file.Read($header, 0, 4) -ne 4 -or [Text.Encoding]::ASCII.GetString($header) -ne 'BIKi') {
                throw "$n is not Bink 1"
            }
        } finally { $file.Dispose() }
        $file = if ($takes.ContainsKey($n) -or $n -eq 'modules_settings') { "knox_menu_${n}_1080.bik" } else { "knox_menu_${n}_hq.bik" }
        Move-Item -LiteralPath $bik -Destination (Join-Path $out $file) -Force
        if ($n -eq 'camp' -or $n -eq 'bar') {
            & ffmpeg -y -loglevel error -ss 1 -i $mp4 -frames:v 1 (Join-Path $ui "menu_$n.png")
            if ($LASTEXITCODE -ne 0) { throw "ffmpeg poster $n" }
        }
    }
} finally {
    Remove-Item -Force -LiteralPath $avi, $bik -ErrorAction SilentlyContinue
    Remove-Item -Force -LiteralPath $tmp
}
