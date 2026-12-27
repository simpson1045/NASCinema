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
#   After a GPU restart the relaunch WAITS until the displays + audio endpoints stop
#   changing (2026-12-24: relaunching mid movie-mode redo left mpv's spdif output on a
#   half-rebuilt HDMI audio endpoint = no sound until the app was reopened).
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
# What "the room's wiring" looks like right now: audio endpoints (the Denon's HDMI
# endpoint comes and goes with display changes), the NVIDIA mode (60 Hz safe mirror ->
# 23.976 Hz movie), and the GPU's last start. WMI/PnP are re-queried every call.
function Signature {
    $ep = (Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
           Sort-Object FriendlyName | ForEach-Object { "$($_.Status):$($_.FriendlyName)" }) -join '|'
    $vc = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
           Where-Object { $_.Name -match 'NVIDIA' } | ForEach-Object {
               "$($_.CurrentHorizontalResolution)x$($_.CurrentVerticalResolution)@$($_.CurrentRefreshRate)" }) -join '|'
    return "$ep / $vc / $(GpuStart)"
}

# After a GPU restart, wait until it's at least 30 s old AND nothing has changed for
# 20 s (movie mode's redo after a driver restart takes about a minute). Max 3 min.
# 2026-12-26: also never while BOTH the LG TV and DENON-AVR audio endpoints exist =
# the 60 Hz safe mirror ADMS shows between a driver restart and redoing the mode
# (it relaunched there after 27 s, before movie mode was back). Movie = Denon only,
# game = TV only.
function WaitSettled {
    $gpu = GpuStart
    if (-not $gpu -or ((Get-Date) - $gpu).TotalMinutes -gt 5) { return }
    $start = Get-Date; $last = Signature; $changed = Get-Date; $changes = 0
    while ($true) {
        Start-Sleep -Seconds 2
        $sig = Signature
        if ($sig -ne $last) { $last = $sig; $changed = Get-Date; $changes++ }
        $now = Get-Date; $g = GpuStart; if (-not $g) { $g = $gpu }
        $mirror = ($last -match 'DENON-AVR') -and ($last -match 'LG TV')
        if ((($now - $g).TotalSeconds -ge 30) -and (($now - $changed).TotalSeconds -ge 20) -and -not $mirror) { break }
        if (($now - $start).TotalSeconds -ge 180) { Log ("   not settled after 3 min (" + $(if ($mirror) { "still in the safe mirror" } else { "still changing" }) + ") - relaunching anyway"); break }
    }
    Log ("   waited {0:N0} s for the displays/audio to settle ({1} change(s) seen): {2}" -f ((Get-Date) - $start).TotalSeconds, $changes, $last)
}

$restarts = New-Object System.Collections.Generic.List[datetime]

function Relaunch($why) {
    $now = Get-Date
    $restarts.RemoveAll([Predicate[datetime]]{ param($t) ($now - $t).TotalMinutes -gt 10 }) | Out-Null
    if ($restarts.Count -ge 3) { Log "$why - NOT relaunching: already 3 relaunches in 10 min"; return }
    $restarts.Add($now)
    Log "$why - relaunching NASCinema"
    WaitSettled
    if (Get-Process nascinema -ErrorAction SilentlyContinue) { Log "   someone already reopened it - not starting a second copy (still resuming)" }
    else { Start-ScheduledTask -TaskName 'NASCinemaLaunch' }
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
    # Crashed while being QUIT (the app writes this file when Quit is chosen): leave it
    # closed. 2026-12-26: it reopened an app that had just been closed.
    $quit = Get-Item (Join-Path $env:TEMP 'nascinema-quitting') -ErrorAction SilentlyContinue
    if ($quit -and [Math]::Abs(($crash.TimeCreated - $quit.LastWriteTime).TotalSeconds) -le 60) {
        Log "CRASH while quitting - leaving it closed"
        $lastSeen = Get-Date
        continue
    }
    $what = (($crash.Message -split "`n") | Where-Object { $_ -match 'Faulting module name|Exception code' }) -join ' / '
    Relaunch ("CRASH (" + $what.Trim() + ")")
    $lastSeen = Get-Date
}
