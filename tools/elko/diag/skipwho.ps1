# Read-only: who is busy every N seconds, and right when mpv drops a frame?
param([int]$Seconds = 200, [double]$Period = 4.0)
$ProgressPreference = 'SilentlyContinue'
Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Threading; using System.Linq;
public class PS5 {
 [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int c, IntPtr b, int l, out int r);
 public static List<double> T = new List<double>(); public static List<Dictionary<string,ulong>> S = new List<Dictionary<string,ulong>>();
 public static volatile bool Stop;
 static Dictionary<string,ulong> Snap(IntPtr b, int len) {
  int r; var d = new Dictionary<string,ulong>(); if (NtQuerySystemInformation(5, b, len, out r) != 0) return d; long o = b.ToInt64();
  while (true) { IntPtr p = new IntPtr(o); int nx = Marshal.ReadInt32(p); ulong cyc = (ulong)Marshal.ReadInt64(p, 24); int nl = Marshal.ReadInt16(p, 56); IntPtr np = Marshal.ReadIntPtr(p, 64);
   string n = nl > 0 && np != IntPtr.Zero ? Marshal.PtrToStringUni(np, nl / 2) : "Idle"; d[n + "#" + Marshal.ReadIntPtr(p, 80)] = cyc; if (nx == 0) break; o += nx; }
  return d; }
 public static void Start() { var th = new Thread(() => { IntPtr b = Marshal.AllocHGlobal(4000000); while (!Stop) { T.Add((DateTime.Now - DateTime.Today).TotalSeconds); S.Add(Snap(b, 4000000)); Thread.Sleep(200); } }); th.IsBackground = true; th.Start(); }
 public static string Fold(double[] drops, double period) {
  var o = new List<Tuple<double,string>>(); int nb = 20; int cntS = Math.Min(S.Count, T.Count);
  foreach (var k in S.SelectMany(x => x.Keys).Distinct().Where(k => !k.StartsWith("Idle")).ToList()) {
   var bin = new double[nb]; var cnt = new int[nb]; double tot = 0, nd = 0; int ndn = 0, n = 0;
   for (int i = 1; i < cntS; i++) { ulong a, c; if (!S[i-1].TryGetValue(k, out a) || !S[i].TryGetValue(k, out c) || c < a) continue;
    double v = (c - a) / 1e6; int q = Math.Min(nb - 1, (int)((T[i] % period) / period * nb)); bin[q] += v; cnt[q]++; tot += v; n++;
    foreach (var t in drops) if (T[i] >= t - 0.15 && T[i-1] <= t + 0.05) { nd += v; ndn++; } }
   if (n < 50 || tot < 100) continue;
   var m = bin.Select((x, i) => cnt[i] > 0 ? x / cnt[i] : 0).ToArray(); double med = m.OrderBy(x => x).ElementAt(nb / 2), mx = m.Max(); int at = Array.IndexOf(m, mx);
   o.Add(Tuple.Create(mx - med, String.Format("{0,-36} avg {1,7:F1}  peak {2,7:F1} (usual {3,6:F1}) at {4:F1}s   near skips {5,7:F1}", k, tot / n, mx, med, at * period / nb, ndn > 0 ? nd / ndn : 0))); }
  return String.Join("\n", o.OrderByDescending(x => x.Item1).Take(18).Select(x => x.Item2)); }
}
"@
$pr = Get-CimInstance Win32_Process -Filter "Name='mpv.exe'" | Where-Object { $_.CommandLine -like '*nascinema-mpv-*' } | Select-Object -First 1
$null = $pr.CommandLine -match 'nascinema-mpv-\d+'; $pipe = $Matches[0]
$p = New-Object System.IO.Pipes.NamedPipeClientStream('.', $pipe, [System.IO.Pipes.PipeDirection]::InOut, [System.IO.Pipes.PipeOptions]::Asynchronous); $p.Connect(3000)
$w = New-Object System.IO.StreamWriter($p); $w.AutoFlush = $true; $r = New-Object System.IO.StreamReader($p)
$w.WriteLine('{"command":["observe_property",901,"frame-drop-count"]}')
$w.WriteLine('{"command":["observe_property",902,"pause"]}')
[PS5]::Start(); $drops = @(); $first = $true; $end = (Get-Date).AddSeconds($Seconds); $task = $r.ReadLineAsync()
while ((Get-Date) -lt $end) {
  if ($task.Wait(200)) {
    $l = $task.Result; $task = $r.ReadLineAsync(); $now = (Get-Date).TimeOfDay.TotalSeconds
    if ($l -match '"id":901') { if ($first) { $first = $false } else { $drops += $now; $w.WriteLine('{"command":["get_property","time-pos"],"request_id":777}') } }
    elseif ($l -match '"id":902') { "pause -> " + [regex]::Match($l, '"data":(\w+)').Groups[1].Value }
    elseif ($l -match '"request_id":777') { $mp = [double][regex]::Match($l, '"data":([\d\.]+)').Groups[1].Value; "skip at $([math]::Round($drops[-1],2)) (mod 4: $([math]::Round($drops[-1]%4,2)))  movie $([math]::Round($mp,2)) (mod 4: $([math]::Round($mp%4,2)))" }
  }
}
[PS5]::Stop = $true; Start-Sleep -Milliseconds 400; $p.Dispose()
"samples $([PS5]::S.Count), skips $($drops.Count), folded at $Period s (units: million CPU cycles per 0.2 s)"
[PS5]::Fold([double[]]$drops, $Period)
