$ErrorActionPreference = 'Continue'; $ProgressPreference = 'SilentlyContinue'
$d = 'C:\Temp\nascinema-uitest'
(Get-Process -Id $PID).PriorityClass = 'BelowNormal'
$p = "$d\app\lib\services\mpv\embed_window.dart"
$t = [IO.File]::ReadAllText($p)
[IO.File]::WriteAllText($p, $t.Replace('void focusApp() => _setForegroundWindow(_root);', "void focusApp() {} // test copy`n  // ignore: unused_element`n  void focusForReal() => _setForegroundWindow(_root);"))
# Same Java pick as tools/beta.ps1
$b = Get-Content D:\Programming\NASCinema\tools\beta.ps1 -Raw
$jdk = Get-ChildItem 'C:\Program Files\Java','C:\Program Files\Eclipse Adoptium','C:\Program Files\Microsoft','C:\Program Files\Android\Android Studio' -Directory -ErrorAction SilentlyContinue |
  Where-Object { Test-Path (Join-Path $_.FullName 'lib\jvm.lib') } | Select-Object -Last 1
if ($jdk) { $env:JAVA_HOME = $jdk.FullName }
Set-Location $d\app
cmd /c "C:\src\flutter-3.47.9\bin\flutter.bat build windows --release -t lib/main_uitest.dart > $d\live_build.log 2>&1"
"exit $LASTEXITCODE" | Add-Content $d\live_build.log
