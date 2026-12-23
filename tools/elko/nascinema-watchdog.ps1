# NASCinema watchdog (ELKO) - 2026-12-23, Matt: "NASCinema should not be causing ANY crashes".
# The Flutter engine can't survive the GPU going away (driver restart/reset, some
# display changes): it either fail-fast aborts (ucrtbase.dll 0xc0000409) or keeps
# running with a FROZEN window (grey/white). Flutter has no fix (flutter#124194,
# #198615). Until it does, this makes either case a short blip:
#   1. CRASH: NASCinema vanished AND Windows logged a crash for it (Application
#      Error 1000) -> relaunch, bring to front, resume what was playing.
#   2. FROZEN: the GPU restarted (its LastArrivalDate changed) while NASCinema was
#      running and the app is still alive 8 s later -> restart it, same resume.
#   Vanished with NO crash logged = a normal quit / intentional close -> left closed.
#   At most 3 relaunches per 10 minutes (no loops).
# Resume = POST /api/remote/players/ELKO/resume_last (the server remembers the
# last file + position + paused state). Runs hidden in matth's desktop session
# (scheduled task "NASCinema Watchdog", at logon). Log: C:\NASCinema\watchdog\watchdog.log
$ErrorActionPreference = 'Continue'
$dir = 'C:\NASCinema\watchdog'
$log = Join-Path $dir 'watchdog.log'
$api = 'http://192.168.0.248:8400'
$front = 'C:\Users\matth\.adms-desktop\front_app.ps1'

function Log($m) { Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) }

# One copy only. (Local\, not Global\: a non-elevated session can't create
# global objects - that made the first version exit 1 before logging anything.)
try {
    $mutex = New-Object System.Threading.Mutex($false, 'Local\NASCinemaWatchdog')
    if (-not $mutex.WaitOne(0)) { exit 0 }
} catch { Log "could not create the single-instance lock: $_"; exit 1 }

$token = (Get-Content (Join-Path $dir 'remote_token.txt') -Raw -ErrorAction SilentlyContinue)
if ($token) { $token = $token.Trim() }
$gpuId = (Get-PnpDevice -Class Display -PresentOnly -ErrorAction SilentlyContinue |
          Where-Object { $_.FriendlyName -match 'NVIDIA' } | Select-Object -First 1).InstanceId
function GpuStart {
    if (-not $gpuId) { return $null }
    try { return (Get-PnpDeviceProperty -InstanceId $gpuId -KeyName 'DEVPKEY_Device_LastArrivalDate' -ErrorAction Stop).Data }
    catch { return $null }
}
$restarts = New-Object System.Collections.Generic.List[datetime]

function Relaunch($why) {
    $now = Get-Date
    $restarts.RemoveAll([Predicate[datetime]]{ param($t) ($now - $t).TotalMinutes -gt 10 }) | Out-Null
    if ($restarts.Count -ge 3) { Log "$why - NOT relaunching: already 3 relaunches in 10 min"; return }
    $restarts.Add($now)
    Log "$why - relaunching NASCinema"
    Start-ScheduledTask -TaskName 'NASCinemaLaunch'
    $up = $false
    for ($i = 0; $i -lt 30 -and -not $up; $i++) { Start-Sleep -Seconds 2; $up = [bool](Get-Process nascinema -ErrorAction SilentlyContinue) }
    if (-not $up) { Log "   relaunch FAILED: the app didn't start within 60 s"; return }
    Start-Sleep -Seconds 8
    try { Log ("   front: " + (& $front | Out-String).Trim()) } catch { Log "   front failed: $_" }
    if ($token) {
        try {
            $r = Invoke-RestMethod -Method Post -Uri "$api/api/remote/players/ELKO/resume_last" -Headers @{ 'X-Remote-Token' = $token } -TimeoutSec 150
            Log ("   resume: " + ($r | ConvertTo-Json -Compress -Depth 4))
        } catch { Log "   resume failed: $($_.Exception.Message)" }
    } else { Log "   no remote token file - not resuming playback" }
}

$lastSeen = Get-Date
$gpuSeen = GpuStart
Log "watchdog started (pid $PID, GPU last started $gpuSeen)"

while ($true) {
    Start-Sleep -Seconds 5
    $app = Get-Process nascinema -ErrorAction SilentlyContinue | Select-Object -First 1
    $gpu = GpuStart

    if ($app) {
        if ($gpu -and $gpuSeen -and $gpu -ne $gpuSeen) {
            $gpuSeen = $gpu
            if ($app.StartTime -lt $gpu) {
                # The GPU came back under a running app. Give a crash a moment to happen
                # (the crash path below handles that); still alive = frozen window.
                Start-Sleep -Seconds 8
                if (Get-Process nascinema -ErrorAction SilentlyContinue) {
                    Get-Process nascinema -ErrorAction SilentlyContinue | Stop-Process -Force
                    Start-Sleep -Seconds 2
                    Relaunch "GPU restarted under NASCinema (frozen window)"
                    $lastSeen = Get-Date
                    continue
                }
            }
        }
        if ($gpu) { $gpuSeen = $gpu }
        $lastSeen = Get-Date
        continue
    }
    if ($gpu) { $gpuSeen = $gpu }

    # Gone. Give Windows Error Reporting a moment to write the crash event.
    $crash = $null
    for ($i = 0; $i -lt 6 -and -not $crash; $i++) {
        Start-Sleep -Seconds 3
        if (Get-Process nascinema -ErrorAction SilentlyContinue) { break }  # someone reopened it
        $crash = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000; StartTime = $lastSeen.AddSeconds(-10) } -ErrorAction SilentlyContinue |
                 Where-Object { $_.Message -match 'nascinema\.exe' } | Select-Object -First 1
    }
    if ((Get-Process nascinema -ErrorAction SilentlyContinue) -or -not $crash) { $lastSeen = Get-Date; continue }
    $what = (($crash.Message -split "`n") | Where-Object { $_ -match 'Faulting module name|Exception code' }) -join ' / '
    Relaunch ("CRASH (" + $what.Trim() + ")")
    $lastSeen = Get-Date
}
