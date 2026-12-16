# Run on a dedicated interactive Windows desktop with a stationary playlist.
param(
    [Parameter(Mandatory)] [int]$TargetPid,
    [Parameter(Mandatory)] [int]$X,
    [Parameter(Mandatory)] [int]$Y,
    [ValidateRange(1,100)] [int]$Count = 12,
    [string]$OutputDirectory = "$PSScriptRoot\menu-$TargetPid"
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public static class MenuProbe {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern void mouse_event(int flags,int x,int y,int data,int extra);
    [DllImport("user32.dll")] static extern void keybd_event(byte key,byte scan,int flags,int extra);
    static void Check(IntPtr target) {
        if (target == IntPtr.Zero || GetForegroundWindow()!=target)
            throw new InvalidOperationException("Target lost focus");
    }
    public static string Measure(IntPtr target,int x,int y,string path) {
        Check(target);
        using (var b=new Bitmap(160,120,PixelFormat.Format32bppArgb))
        using (var g=Graphics.FromImage(b)) {
            var rect=new Rectangle(0,0,b.Width,b.Height);
            int[] before=new int[b.Width*b.Height], now=new int[before.Length];
            Action<int[]> sample = a => {
                g.CopyFromScreen(x,y+24,0,0,b.Size);
                var raw=b.LockBits(rect,ImageLockMode.ReadOnly,b.PixelFormat);
                try { Marshal.Copy(raw.Scan0,a,0,a.Length); }
                finally { b.UnlockBits(raw); }
            };
            sample(before);
            double first=-1, gap=0, last=0;
            int changes=0, samples=0;
            var watch=Stopwatch.StartNew();
            mouse_event(8,0,0,0,0);
            mouse_event(16,0,0,0,0);
            while(watch.ElapsedMilliseconds<1000) {
                sample(now);
                double elapsed=watch.Elapsed.TotalMilliseconds;
                if(first<0) gap=Math.Max(gap,elapsed-last);
                last=elapsed;
                samples++;
                changes=0;
                for(int k=0;k<before.Length;k++)
                    if(Math.Abs((before[k]&255)-(now[k]&255))>12) changes++;
                if(first<0 && changes>before.Length/20) first=elapsed;
                Thread.Sleep(first<0?2:30);
            }
            if(path.Length>0) {
                using(var full=new Bitmap(1280,800))
                using(var canvas=Graphics.FromImage(full)) {
                    canvas.CopyFromScreen(0,0,0,0,full.Size);
                    full.Save(path,ImageFormat.Png);
                }
            }
            Check(target);
            if (first<0 || changes<=before.Length/20)
                throw new InvalidOperationException("No persistent popup in sampling area");
            keybd_event(27,0,0,0);
            keybd_event(27,0,2,0);
            Thread.Sleep(900);
            sample(now);
            int residual=0;
            for(int k=0;k<before.Length;k++)
                if(Math.Abs((before[k]&255)-(now[k]&255))>12) residual++;
            if(residual>before.Length/20) throw new InvalidOperationException("Baseline did not return");
            return String.Format(System.Globalization.CultureInfo.InvariantCulture,
                "{0:F2},{1:F2},{2},{3}",first,gap,changes,samples);
        }
    }
}
'@
$p=Get-Process -Id $TargetPid
$target=$p.MainWindowHandle
$null=(New-Object -ComObject WScript.Shell).AppActivate($TargetPid)
Start-Sleep -Seconds 2
if ([MenuProbe]::GetForegroundWindow() -ne $target) { throw 'Focus failed' }
$null=[MenuProbe]::SetCursorPos($X,$Y)
Start-Sleep -Seconds 2
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$csv=Join-Path $OutputDirectory 'samples.csv'
'trial,visible_ms,max_gap_ms,final_changed_pixels,samples' | Set-Content -Encoding ascii $csv
for($i=1;$i -le $Count;$i++) {
    $path=if($i -eq 1 -or $i -eq $Count){Join-Path $OutputDirectory "menu-$i.png"}else{''}
    $row=[MenuProbe]::Measure($target,$X,$Y,$path)
    "$i,$row" | Add-Content -Encoding ascii $csv
}
