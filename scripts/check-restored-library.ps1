# Read-only check of an original backup. Never change the caller's installed profile.
param(
    [Parameter(Mandatory=$true)][string]$Backup,
    [string]$Engine = "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe"
)
$ErrorActionPreference = 'Stop'
$archive = (Resolve-Path -LiteralPath $Backup).Path
$root = Join-Path $env:TEMP ("metrolist-import-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
New-Item -ItemType File -Path "$root\portable.txt" | Out-Null
try {
    Add-Type -ReferencedAssemblies System.Web.Extensions,System.Core -OutputAssembly "$root\check.exe" -OutputType ConsoleApplication -TypeDefinition @'
using System;
using System.IO;
using System.Threading;
using System.Web.Script.Serialization;
using Dict=System.Collections.Generic.Dictionary<string,object>;
class CheckImport {
    static void Main() {
        var timer=new Timer(_=>Environment.Exit(1),null,120000,Timeout.Infinite);
        var json=new JavaScriptSerializer { MaxJsonLength=Int32.MaxValue };
        int songs=-1, playlists=-1;
        string status=null, line;
        while((line=Console.ReadLine())!=null) {
            var e=json.Deserialize<Dict>(line);
            if(e.ContainsKey("playlists") && e["playlists"] is object[]) playlists=((object[])e["playlists"]).Length;
            if(e.ContainsKey("results") && e["results"] is object[]) songs=((object[])e["results"]).Length;
            if(e.ContainsKey("authStatus")) status=e["authStatus"] as string;
            if(songs<0 || playlists<0 || status==null || status=="checking") continue;
            var summary="Songs "+songs+", playlists "+playlists+", account "+
                (status=="verified" ? "verified" : status=="expired" ? "expired" : status=="missing" ? "missing" : "unverified");
            File.WriteAllText(Environment.GetEnvironmentVariable("RESULT_FILE"),summary);
            return;
        }
        GC.KeepAlive(timer);
    }
}
'@
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = (Resolve-Path -LiteralPath $Engine).Path
    $start.UseShellExecute = $false
    $start.EnvironmentVariables['LOCALAPPDATA'] = $root
    $start.EnvironmentVariables['APPIMAGE'] = "$root\launcher"
    $start.EnvironmentVariables['METROLIST_MYGO'] = "$root\check.exe"
    $start.EnvironmentVariables['METROLIST_BACKUP'] = $archive
    $start.EnvironmentVariables['METROLIST_RESTORE_SESSION'] = '1'
    $start.EnvironmentVariables['RESULT_FILE'] = "$root\result.txt"
    $process = [System.Diagnostics.Process]::Start($start)
    if (!$process.WaitForExit(240000)) { throw 'Import timed out' }
    $result = Get-Content -LiteralPath "$root\result.txt"
    Write-Output $result
    if ($result -notmatch 'account verified$') { throw 'Session could not be verified' }
    if ($result -match '^Songs 0, playlists 0,') { throw 'Restored library was empty' }
} finally {
    if (!$process -or $process.HasExited) { Remove-Item -LiteralPath $root -Recurse -Force }
}
