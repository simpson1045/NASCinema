# NASCinema beta build (Windows app only). Betas go straight to the server's
# updater - they never become a GitHub Release (that's for real versions,
# .github/workflows/release.yml).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\beta.ps1
#
# Builds the repo's COMMITTED HEAD (not the working tree) and leaves
#   <Work>\out\nascinema-windows.zip, version.json, CHANGELOG.md
# Copy those three into one folder on the server and run
#   deploy.sh --beta <that folder>
# The version and build number come from frontend/pubspec.yaml: raise the build
# number and commit first.
#
# Easy on the PC on purpose (a release build froze the build PC on 2026-09-26:
# slow hard drive + Gradle + many remote sessions watching it): low priority,
# keep $Work and Flutter on an SSD, no Android/Gradle. Start it detached (not
# from an SSH session) and read beta.log now and then instead of polling it.
param(
    [string]$Repo = (Split-Path $PSScriptRoot -Parent),
    [string]$Work = 'C:\Temp\nascinema-beta',
    [string]$FlutterRoot = 'C:\src'     # holds flutter-<version>\
)
$ErrorActionPreference = 'Stop'
(Get-Process -Id $PID).PriorityClass = 'BelowNormal'   # children inherit it
New-Item -ItemType Directory -Force -Path $Work | Out-Null
$log = Join-Path $Work 'beta.log'
function Log($msg) {
    $line = "$(Get-Date -Format 'HH:mm:ss') $msg"
    Add-Content -Path $log -Value $line -Encoding UTF8
    Write-Output $line
}
# Windows PowerShell treats any stderr text from a program as an error under
# 'Stop', so run Flutter with 'Continue' and judge it by its exit code.
function Flutter([string]$what, [string[]]$FlutterArgs) {
    $ErrorActionPreference = 'Continue'
    & $script:flutter @FlutterArgs 2>&1 | ForEach-Object { "$_" } | Add-Content -Path $log -Encoding UTF8
    if ($LASTEXITCODE) { throw "$what failed (exit $LASTEXITCODE)" }
}
Set-Content -Path $log -Value "NASCinema beta $(Get-Date -Format 'yyyy-MM-dd')" -Encoding UTF8

try {
    # The same Flutter the GitHub releases use, so a beta behaves like the release.
    $yml = Get-Content (Join-Path $Repo '.github\workflows\release.yml') -Raw
    if ($yml -notmatch 'FLUTTER_VERSION:\s*"([\d.]+)"') { throw 'no FLUTTER_VERSION in release.yml' }
    $flutterVersion = $Matches[1]
    $flutter = Join-Path $FlutterRoot "flutter-$flutterVersion\bin\flutter.bat"
    if (-not (Test-Path $flutter)) { throw "Flutter $flutterVersion isn't in $FlutterRoot\flutter-$flutterVersion" }

    # The jni plugin links the JDK's jvm.lib: it needs a 64-bit JDK 17.
    $jdk = Get-ChildItem 'C:\Program Files\Eclipse Adoptium' -Directory -Filter 'jdk-17*' |
        Where-Object { Test-Path (Join-Path $_.FullName 'lib\jvm.lib') } | Select-Object -Last 1
    if (-not $jdk) { throw 'no 64-bit JDK 17 found' }
    $env:JAVA_HOME = $jdk.FullName

    # This folder belongs to the script: a clean copy each run.
    $src = Join-Path $Work 'src'
    $out = Join-Path $Work 'out'
    foreach ($d in @($src, $out)) { if (Test-Path $d) { Remove-Item -Recurse -Force $d } }
    New-Item -ItemType Directory -Force -Path $src, $out | Out-Null
    $head = (& git -C $Repo rev-parse --short HEAD).Trim()
    $tar = Join-Path $Work 'src.tar'
    & git -C $Repo archive --format=tar -o $tar HEAD frontend CHANGELOG.md
    if ($LASTEXITCODE) { throw 'git archive failed' }
    & "$env:SystemRoot\System32\tar.exe" -xf $tar -C $src
    if ($LASTEXITCODE) { throw 'tar extract failed' }
    Remove-Item $tar

    $fe = Join-Path $src 'frontend'
    $line = Get-Content (Join-Path $fe 'pubspec.yaml') | Where-Object { $_ -match '^version:' } | Select-Object -First 1
    if ($line -notmatch '^version:\s*(\d+\.\d+\.\d+)\+(\d+)') { throw "can't read the version: $line" }
    $version = $Matches[1]; $build = [int]$Matches[2]
    Log "building $version+$build from $head (Flutter $flutterVersion)"

    Push-Location $fe
    try {
        Flutter 'pub get' @('pub', 'get')
        Log 'packages ready, compiling'
        Flutter 'Windows build' @('build', 'windows', '--release')
        $rel = 'build\windows\x64\runner\Release'
        $got = (Get-Item "$rel\nascinema.exe").VersionInfo.ProductVersion
        if ($got -ne "$version+$build") { throw "built $got, expected $version+$build" }
        Compress-Archive -Path "$rel\*" -DestinationPath (Join-Path $out 'nascinema-windows.zip')
    } finally {
        Pop-Location
    }

    Copy-Item (Join-Path $src 'CHANGELOG.md') $out
    $size = (Get-Item (Join-Path $out 'nascinema-windows.zip')).Length
    $info = [ordered]@{
        released_at  = (Get-Date -Format 'yyyy-MM-dd')
        version      = $version
        build_number = $build
        platforms    = @{ windows = [ordered]@{ version = $version; build = $build; size = $size } }
        windows_size = $size
        channel      = 'beta'
        commit       = $head
    }
    # UTF-8 without a BOM.
    [IO.File]::WriteAllText((Join-Path $out 'version.json'), ($info | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
    Log "BETA-OK $version+$build from $head ($size bytes)"
    exit 0
} catch {
    Log "BETA-FAILED: $($_.Exception.Message)"
    exit 1
}
