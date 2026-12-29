param([int]$Runs = 10)
$d = 'C:\Temp\nascinema-uitest'; $l = 'C:\Temp\nascinema-xray\live'; $log = "$d\repeat.log"
"start $(Get-Date) session $((Get-Process -Id $PID).SessionId)" | Set-Content $log
Remove-Item "$l\steps.txt" -ErrorAction SilentlyContinue
for ($i = 1; $i -le $Runs; $i++) {
  Remove-Item "$l\heartbeat.txt" -ErrorAction SilentlyContinue
  $env:NC_CASE = @('1074', '9167')[$i % 2]
  $t0 = Get-Date
  $p = Start-Process "$d\app\build\windows\x64\runner\Release\nascinema.exe" -PassThru
  $r = 'ok'
  while (-not $p.WaitForExit(1000)) {
    $s = ((Get-Date) - $t0).TotalSeconds
    $hb = Get-Item "$l\heartbeat.txt" -ErrorAction SilentlyContinue
    $age = if ($hb) { ((Get-Date) - $hb.LastWriteTime).TotalSeconds } else { $s }
    if ($age -gt 15 -or $s -gt 90) {
      $p.Refresh()
      $r = "STUCK after $([int]$s)s, heartbeat $([int]$age)s old, responding=$($p.Responding), last: $(Get-Content "$l\heartbeat.txt" -ErrorAction SilentlyContinue)"
      $p.Threads | ForEach-Object { "   thread $($_.Id) $($_.ThreadState) $($_.WaitReason) cpu $($_.TotalProcessorTime.TotalSeconds)" } | Add-Content $log
      rundll32.exe C:\Windows\System32\comsvcs.dll, MiniDump $p.Id "$d\stuck$i.dmp" full
      Start-Sleep 8
      break
    }
  }
  "run $i $env:NC_CASE $r ($([int]((Get-Date) - $t0).TotalSeconds) s)" | Add-Content $log
  Get-Process nascinema, mpv -ErrorAction SilentlyContinue | Where-Object Path -like '*nascinema-uitest*' | Stop-Process -Force
  Start-Sleep 2
}
"end $(Get-Date)" | Add-Content $log
Get-Content $log
