# A window off the desktop with a true 3840x2160 child, mpv embedded in it (as the app does).
param([string]$Lua = 'test2.lua', [string]$Clip = 'clip.mkv')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms @'
public class QuietForm : System.Windows.Forms.Form {
  protected override bool ShowWithoutActivation { get { return true; } }
}
'@
$d = 'C:\Temp\nascinema-uitest'
$unit = [double](Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics').AppliedDPI / 96
$f = New-Object QuietForm
$f.FormBorderStyle = 'None'; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'
$f.Location = New-Object System.Drawing.Point 12000, 12000
$f.Size = New-Object System.Drawing.Size 3840, 2160
$p = New-Object System.Windows.Forms.Panel
$p.Location = New-Object System.Drawing.Point 0, 0
$k = $f.CreateGraphics().DpiX / 96; $p.Size = New-Object System.Drawing.Size ([int](3840 / $script:unit)), ([int](2160 / $script:unit))
$f.Controls.Add($p)
$f.Show()
$a = "--no-config --wid=$($p.Handle) --script=$d\$Lua --log-file=$d\mpv.log --terminal=no --ao=null --hwdec=auto --osc=no --osd-bar=no --input-vo-keyboard=no --target-colorspace-hint=yes --cache=yes --demuxer-max-bytes=1GiB --demuxer-readahead-secs=60 $env:NC_ARGS $d\$Clip"
$m = Start-Process "$d\mpv.exe" -ArgumentList $a -PassThru
$t = New-Object System.Windows.Forms.Timer
$t.Interval = 1000
$t.add_Tick({ if ($m.HasExited) { $f.Close(); [System.Windows.Forms.Application]::Exit() } })
$t.Start()
[System.Windows.Forms.Application]::Run()


