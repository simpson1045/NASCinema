param([int]$Rounds = 8)
$d = 'C:\Temp\nascinema-uitest'; $l = 'C:\Temp\nascinema-xray\live'
Get-Process nascinema, mpv -ErrorAction SilentlyContinue | Where-Object Path -like '*nascinema-uitest*' | Stop-Process -Force
Remove-Item "$l\heartbeat.txt", "$l\trace.txt", "$l\drops.txt" -ErrorAction SilentlyContinue
$env:NC_CASE = 'drops'; $env:NC_ROUNDS = $Rounds; $t0 = Get-Date
$p = Start-Process "$d\app\build\windows\x64\runner\Release\nascinema.exe" -PassThru
$r = 'finished'
while (-not $p.WaitForExit(1000)) {
  $s = ((Get-Date) - $t0).TotalSeconds
  $hb = Get-Item "$l\heartbeat.txt" -ErrorAction SilentlyContinue
  if ($s -gt 20 -and (-not $hb -or ((Get-Date) - $hb.LastWriteTime).TotalSeconds -gt 15)) { $r = 'STUCK'; break }
  if ($s -gt 60 + $Rounds * 60) { $r = 'TOO LONG'; break }
}
Get-Process nascinema, mpv -ErrorAction SilentlyContinue | Where-Object Path -like '*nascinema-uitest*' | Stop-Process -Force
"$r after $([int]((Get-Date) - $t0).TotalSeconds) s"; Get-Content "$l\drops.txt"
