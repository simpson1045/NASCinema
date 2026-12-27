# NASCinema frame-drop watcher (Claude, 2026-12-16) - READ-ONLY.
# Every ~10 s: reads the movie mpv's IPC pipe + CPU/GPU of the app, mpv and dwm,
# appends one CSV row. Stops after 7 days, or 10 min after the player closes once
# >= 90 min of playback has been logged. Delete this folder when done.
$ErrorActionPreference = 'SilentlyContinue'; $ProgressPreference = 'SilentlyContinue'
$dir = 'C:\NASCinema\diag'
$log = Join-Path $dir ('framedrops-{0:yyyyMMdd-HHmmss}.csv' -f (Get-Date))
Add-Type @"
using System; using System.Runtime.InteropServices;
public class FG { [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid); }
"@
$props = 'time-pos','pause','paused-for-cache','seeking','frame-drop-count','decoder-frame-drop-count','vo-delayed-frame-count','display-fps','video-sync','fullscreen','window-minimized','focused','audio-out-params/format','video-target-params/gamma','demuxer-cache-duration','path'
$cols = @('time','mpv_pid','fg_proc','app_cpu_d','mpv_cpu_d','dwm_cpu_d','app_gpu3d','mpv_gpu3d','dwm_gpu3d') + $props
($cols -join ',') | Set-Content $log
function Q($name) {
  $p = New-Object System.IO.Pipes.NamedPipeClientStream('.', $name, [System.IO.Pipes.PipeDirection]::InOut)
  try { $p.Connect(2000) } catch { return $null }
  $w = New-Object System.IO.StreamWriter($p); $w.AutoFlush = $true; $r = New-Object System.IO.StreamReader($p)
  $o = [ordered]@{}; $i = 0
  foreach ($k in $props) { $i++
    $w.WriteLine((@{command = @('get_property', $k); request_id = $i} | ConvertTo-Json -Compress))
    while ($true) { $l = $r.ReadLine(); if ($l -eq $null) { break }
      if ($l -match ('"request_id":' + $i + '[,}]')) { $j = $l | ConvertFrom-Json; $o[$k] = if ($j.error -eq 'success') { $j.data } else { '' }; break } } }
  $p.Dispose(); $o
}
function Gpu($procId) {
  if (-not $procId) { return '' }
  $c = Get-Counter "\GPU Engine(pid_$($procId)_*engtype_3D)\Utilization Percentage"
  if ($c) { [math]::Round(($c.CounterSamples | Measure-Object CookedValue -Sum).Sum, 1) } else { '' }
}
$prev = @{}
function D($key, $val) { if ($val -eq $null) { return '' }; $d = if ($prev.ContainsKey($key)) { [math]::Round($val - $prev[$key], 2) } else { '' }; $prev[$key] = $val; $d }
$deadline = (Get-Date).AddDays(7); $played = 0; $idleSince = $null
while ((Get-Date) -lt $deadline) {
  $t0 = Get-Date
  $pr = Get-CimInstance Win32_Process -Filter "Name='mpv.exe'" | Where-Object { $_.CommandLine -like '*nascinema-mpv-*' -and $_.CommandLine -like '*api/stream/*' } | Select-Object -First 1
  if (-not $pr) {
    if (-not $idleSince) { $idleSince = Get-Date }
    if ($played -ge 5400 -and ((Get-Date) - $idleSince).TotalMinutes -ge 10) { break }
    Start-Sleep 10; continue
  }
  $idleSince = $null
  $null = $pr.CommandLine -match 'nascinema-mpv-\d+'; $pipe = $Matches[0]
  $d = Q $pipe
  if (-not $d) { Start-Sleep 10; continue }
  if (-not $d['pause']) { $played += 10 }
  $fp = [uint32]0; [void][FG]::GetWindowThreadProcessId([FG]::GetForegroundWindow(), [ref]$fp)
  $fg = (Get-Process -Id $fp).ProcessName
  $app = Get-Process -Name nascinema | Select-Object -First 1
  $dwm = Get-Process -Name dwm | Select-Object -First 1
  $mpvp = Get-Process -Id $pr.ProcessId
  $row = @((Get-Date -Format 's'), $pr.ProcessId, $fg,
    (D "app$($app.Id)" $app.CPU), (D "mpv$($pr.ProcessId)" $mpvp.CPU), (D 'dwm' $dwm.CPU),
    (Gpu $app.Id), (Gpu $pr.ProcessId), (Gpu $dwm.Id))
  foreach ($k in $props) { $row += $d[$k] }
  ($row | ForEach-Object { '"' + ("$_" -replace '"', "'") + '"' }) -join ',' | Add-Content $log
  $wait = 10 - ((Get-Date) - $t0).TotalSeconds; if ($wait -gt 0) { Start-Sleep -Seconds $wait }
}
"done $(Get-Date -Format s) played=$played" | Add-Content (Join-Path $dir 'watcher-exit.txt')
