# Run on an interactive Windows desktop with both menu.dart release bundles.
param(
    [Parameter(Mandatory)] [string]$Baseline,
    [Parameter(Mandatory)] [string]$Candidate,
    [Parameter(Mandatory)] [string]$OutputDirectory,
    [ValidateRange(1, 50)] [int]$Pairs = 5
)
$ErrorActionPreference = 'Stop'
$apps = [ordered]@{
    base = (Resolve-Path "$Baseline\metrolist_flutter.exe").Path
    new = (Resolve-Path "$Candidate\metrolist_flutter.exe").Path
}
$dir = New-Item -ItemType Directory -Path $OutputDirectory
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class MenuFocus {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
'@
$shell = New-Object -ComObject WScript.Shell
$previous = $env:MENU_TIMINGS
try {
    foreach ($run in 1..$Pairs) {
        foreach ($side in $apps.Keys) {
            $env:MENU_TIMINGS = Join-Path $dir.FullName "$side$run.csv"
            $process = Start-Process -FilePath $apps[$side] -PassThru
            Start-Sleep -Milliseconds 1200
            $null = $shell.AppActivate($process.Id)
            Start-Sleep -Milliseconds 500
            $process.Refresh()
            if ($process.MainWindowHandle -eq 0 -or
                [MenuFocus]::GetForegroundWindow() -ne $process.MainWindowHandle) {
                throw "$side$run could not gain focus"
            }
            $target = $process.MainWindowHandle
            $watch = [Diagnostics.Stopwatch]::StartNew()
            while (!$process.WaitForExit(100)) {
                if ($watch.Elapsed.TotalSeconds -gt 60) { throw "$side$run timed out" }
                if ([MenuFocus]::GetForegroundWindow() -ne $target -and
                    !$process.WaitForExit(300)) {
                    throw "$side$run lost focus"
                }
            }
            if ($process.ExitCode -ne 0) {
                $details = Get-Content "$env:MENU_TIMINGS.error" -ErrorAction SilentlyContinue
                throw "$side$run failed $details"
            }
            $trials = Import-Csv $env:MENU_TIMINGS | Group-Object trial
            if ($trials.Count -ne 12) { throw "Missing trials in $side$run" }
            $times = foreach ($trial in $trials) {
                $frame = $trial.Group[0]
                if ([long]$frame.raster_finish_us -le [long]$frame.build_start_us) {
                    throw "Invalid frame in $side$run"
                }
                if ($trial.Name -ne '1') { [long]$frame.raster_finish_us }
            }
            $median = ($times | Sort-Object)[5]
            Write-Output "$side$run warm median $median us"
        }
    }
} finally {
    $env:MENU_TIMINGS = $previous
}
