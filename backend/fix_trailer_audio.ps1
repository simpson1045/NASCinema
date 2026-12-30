$td = "D:\Programming\NASCinema\backend\.nascinema\trailers"
foreach ($f in Get-ChildItem "$td\*.mkv") {
  $info = & ffprobe -v error -select_streams a:0 -show_entries "stream=codec_name,channels" -of csv=p=0 $f.FullName 2>$null
  if (-not $info) { continue }
  $p = $info.Trim() -split ","
  $codec = $p[0]; $ch = 0; if ($p.Count -gt 1) { $ch = [int]$p[1] }
  $needs = ($codec -eq "opus") -or (($codec -eq "aac") -and ($ch -gt 2))
  if ($needs) {
    $tmp = "$($f.FullName).fix.mkv"
    & ffmpeg -y -i $f.FullName -map 0:v:0 -map 0:a:0 -c:v copy -c:a ac3 -b:a 640k $tmp 2>$null
    if ((Test-Path $tmp) -and ((Get-Item $tmp).Length -gt 0)) {
      try { Move-Item -Force $tmp $f.FullName } catch { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    } else { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
  }
}
