# Count mpv frame drops while suspects are paused, one stage at a time.
param([string[]]$Stages = @('baseline'), [int]$Sec = 85)
$ProgressPreference = 'SilentlyContinue'
Add-Type @"
using System; using System.Runtime.InteropServices;
public class SR { [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h); }
"@
$pr = Get-CimInstance Win32_Process -Filter "Name='mpv.exe'" | Where-Object { $_.CommandLine -like '*nascinema-mpv-*' } | Select-Object -First 1
if (-not $pr) { 'no movie player running'; exit 0 }
$null = $pr.CommandLine -match 'nascinema-mpv-\d+'; $pipe = $Matches[0]
$p = New-Object System.IO.Pipes.NamedPipeClientStream('.', $pipe, [System.IO.Pipes.PipeDirection]::InOut, [System.IO.Pipes.PipeOptions]::Asynchronous); $p.Connect(3000)
$w = New-Object System.IO.StreamWriter($p); $w.AutoFlush = $true; $r = New-Object System.IO.StreamReader($p)
$w.WriteLine('{"command":["observe_property",901,"frame-drop-count"]}'); $w.WriteLine('{"command":["observe_property",902,"pause"]}')
$script:task = $r.ReadLineAsync()
function Watch($label, $sec) {
  $end = (Get-Date).AddSeconds($sec); $n = 0; $at = @(); $paused = $false
  while ((Get-Date) -lt $end) { if ($script:task.Wait(200)) { $l = $script:task.Result; $script:task = $r.ReadLineAsync(); $t = (Get-Date).TimeOfDay.TotalSeconds
    if ($l -match '"id":901') { $c = [int][regex]::Match($l, '"data":(\d+)').Groups[1].Value; if ($script:last -ne $null -and $c -gt $script:last) { $n += $c - $script:last; $at += [math]::Round($t % 4, 2) }; $script:last = $c }
    elseif ($l -match '"id":902' -and $l -match 'true') { $paused = $true } } }
  "{0,-34} {1}s: {2} skips  (mod 4: {3}){4}" -f $label, $sec, $n, ($at -join ', '), $(if ($paused) { '  [movie was paused during this]' })
}
$script:last = $null; Watch 'settling' 2 | Out-Null
foreach ($s in $Stages) {
  $procs = @()
  if ($s -eq 'mine') { $procs = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match 'nascinema-watchdog|framedrop_watch' } | ForEach-Object { Get-Process -Id $_.ProcessId }) }
  elseif ($s -like 'pid:*') { $procs = @($s.Substring(4).Split(',') | ForEach-Object { Get-Process -Id ([int]$_) -ErrorAction SilentlyContinue }) }
  elseif ($s -like 'userapps*') {
    $keep = '^(nascinema|mpv|ffplay|ffmpeg|dwm|explorer|csrss|winlogon|wininit|fontdrvhost|sihost|svchost|ctfmon|conhost|powershell|pwsh|cmd|taskhostw|taskeng|RuntimeBroker|ShellExperienceHost|StartMenuExperienceHost|SearchHost|TextInputHost|ShellHost|audiodg|WRSA.*|WRSkyClient.*|WRCore.*|SecurityHealth.*|LogonUI|dllhost|smartscreen|sshd.*|Taskmgr|NVDisplay.*|ApplicationFrameHost|LockApp|Widget.*|WmiPrvSE)$'
    $sid = (Get-Process -Id $pr.ProcessId).SessionId
    $procs = @(Get-Process | Where-Object { $_.SessionId -eq $sid -and $_.Name -notmatch $keep } | Sort-Object Name, Id)
    if ($s -match ':(\d+)-(\d+)$') { $procs = @($procs | Select-Object -Skip ([int]$Matches[1]) -First ([int]$Matches[2])) }
    "  group: " + (($procs | Group-Object Name | ForEach-Object { "$($_.Name)x$($_.Count)" }) -join ' ')
  }
  elseif ($s -ne 'baseline') { $procs = @(Get-Process -Name $s.Split('+') -ErrorAction SilentlyContinue) }
  $ok = @(); foreach ($q in $procs) { try { $rc = [SR]::NtSuspendProcess($q.Handle); if ($rc -eq 0) { $ok += $q } else { "  could not pause $($q.Name) rc 0x{0:x}" -f $rc } } catch { "  could not pause $($q.Name): $($_.Exception.Message)" } }
  try { Watch "$s paused ($($ok.Count))" $Sec } finally { foreach ($q in $ok) { [void][SR]::NtResumeProcess($q.Handle) } }
}
$p.Dispose()
