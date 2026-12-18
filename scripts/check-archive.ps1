param([string]$Engine = "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe")
$ErrorActionPreference = 'Stop'
if (Get-Process -Name Metrolist -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Resolve-Path -LiteralPath $Engine).Path }) { throw 'Close Metrolist before this check.' }
$root = Join-Path $env:TEMP ("metrolist-archive-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
Add-Type -ReferencedAssemblies System.Web.Extensions,System.Core -OutputAssembly "$root\check.exe" -OutputType ConsoleApplication -TypeDefinition @'
using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Web.Script.Serialization;
using Dict=System.Collections.Generic.Dictionary<string,object>;
class Archive {
    static string Root = Environment.GetEnvironmentVariable("ARCHIVE_TEST");
    static string LogPath = Path.Combine(Root,"result.log");
    static void Log(string s) { File.AppendAllText(LogPath,s+Environment.NewLine); }
    static void Send(string s) { Console.WriteLine(s); Console.Out.Flush(); }
    static void Check(bool ok,string message) {
        if(!ok) throw new Exception(message);
        Log("PASS "+message);
    }
    static object Read(string key,bool full=false) {
        var json = new JavaScriptSerializer();
        string line;
        while ((line=Console.ReadLine())!=null) {
            var row=json.Deserialize<Dict>(line);
            if(row.ContainsKey(key) && !(row[key] is string)) return full ? row : row[key];
        }
        throw new Exception("Engine closed while waiting for "+key);
    }
    static Dict Storage(string action,object data) {
        var body = new JavaScriptSerializer().Serialize(new {action=action, data=data});
        Send("media 47 local storage "+body);
        return (Dict)Read("mediaId",true);
    }
    static string[] Playlists() {
        return ((System.Collections.IEnumerable)Read("playlists")).Cast<Dict>().Select(p=>(string)p["title"]).ToArray();
    }
    static void Main() {
        var watchdog = new Timer(_=>{Log("FAIL timeout"); Environment.Exit(1);},null,90000,Timeout.Infinite);
        try {
            var file=Path.Combine(Root,"original library.backup");
            var names=Playlists();
            Check(!(bool)Read("signedIn"),"signed out");
            if (!File.Exists(file)) {
                Check(names.Length==0,"empty source");
                Send("createPlaylist Original");
                Check(Playlists().SequenceEqual(new[]{"Original"}),"source playlist");
                var status=Storage("overview",new {});
                Check((bool)status["success"] && status.ContainsKey("blockedArtists") && status.ContainsKey("blockedSongs"),"cache and block list overview");
                Check(!(bool)Storage("setLimit",new {target="images",mb=-5})["success"],"reject negative image limit");
                Check(Convert.ToInt32(Storage("setLimit",new {target="images",mb=512})["imageLimitMb"])==512,"image cache limit");
                Check((bool)Storage("clear",new {target="songs"})["success"],"clear disposable song cache");
                Send("preference lyricsAiProvider Google Translate");
                Send("preference lyricsAiActivationMode Manual");
                Send("preference lyricsAiSkipLanguages en");
                Send("preference lyricsRomanizationEnabled true");
                Send("preference audioQuality HIGH");
                Send("preference globalLyricsOffsetMs 300");
                Send("preference explicitFilter ONLY");
                Send("preference historyDuration 99");
                Send("preference crossfadeDuration 8");
                Send("preference floatingLyricsBackgroundOpacity 65");
                Send("preference appLayout FOCUSED");
                Send("preference lyricsEnabledProviders NONE");
                Send("preference lyricsProviderOrder KUGOU,LRCLIB,LYPRIO,UNISON,BETTERLYRICS,LRCRED,PAXSENIX");
                Send("preference floatingLyricsWordAnimation GLOW");
                Send("preferencesReady");
                var prefs=(Dict)((Dict)Read("settings"))["advanced"];
                Check((string)prefs["lyricsEnabledProviders"]=="" && ((string)prefs["lyricsProviderOrder"]).StartsWith("KUGOU,"),"provider order and disabled sources");
                Check((string)prefs["floatingLyricsWordAnimation"]=="GLOW","floating lyric animation");
                Check((string)prefs["explicitFilter"]=="ONLY" && Convert.ToInt32(prefs["historyDuration"])==60,"filter and history limit");
                Check(Convert.ToInt32(prefs["crossfadeDuration"])==8 && Math.Abs(Convert.ToDouble(prefs["floatingLyricsBackgroundOpacity"])-.65)<.001,"duration and opacity");
                Send("backupFile "+file);
                Check((bool)Read("archiveSuccess"),"v14 backup created");
                Log("SAVED");
            } else if (names.Length==0) {
                Send("createPlaylist Sentinel");
                Check(Playlists().SequenceEqual(new[]{"Sentinel"}),"separate destination");
                var bad=Path.Combine(Root,"corrupt.zip");
                File.WriteAllText(bad,"invalid");
                Send("restoreFile "+bad);
                Check(!(bool)Read("archiveSuccess"),"invalid archive rejected");
                Send("restore "+file);
                Check((bool)Read("authFailed"),"account import rejects signed-out archive");
                Send("restoreFile "+file);
                while(Console.ReadLine()!=null) {}
            } else {
                Check(names.SequenceEqual(new[]{"Original"}),"destination replaced");
                Send("preferencesReady");
                var settings=(Dict)Read("settings");
                var prefs=(Dict)settings["advanced"];
                Check((bool)settings["topPlayer"] && (string)prefs["appLayout"]=="FOCUSED","layout restored");
                Check((string)prefs["audioQuality"]=="HIGH" && Convert.ToInt32(prefs["globalLyricsOffsetMs"])==300,"audio quality and lyrics offset restored");
                Check((string)prefs["lyricsEnabledProviders"]=="" && ((string)prefs["lyricsProviderOrder"]).StartsWith("KUGOU,"),"provider choices restored");
                Check((string)prefs["lyricsAiProvider"]=="Google Translate" && (string)prefs["lyricsAiActivationMode"]=="Manual","translation preferences restored");
                Check((bool)prefs["lyricsRomanizationEnabled"] && (string)prefs["lyricsAiSkipLanguages"]=="en","romanization and skipped language restored");
                Check(!prefs.ContainsKey("lyricsAiApiKey") && !prefs.ContainsKey("lyricsOpenRouterOAuthSession"),"no translation secrets in preferences");
                Log("DONE");
            }
        } catch(Exception e) { Log("FAIL "+e.Message); }
        GC.KeepAlive(watchdog);
    }
}
'@
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = (Resolve-Path $Engine).Path
$start.UseShellExecute = $false
$start.EnvironmentVariables['ARCHIVE_TEST'] = $root
$start.EnvironmentVariables['METROLIST_MYGO'] = "$root\check.exe"
$start.EnvironmentVariables['METROLIST_BACKUP'] = ''
Write-Output "Test files in $root"
foreach ($profile in @('source','destination')) {
    $dir = New-Item -ItemType Directory -Path "$root\$profile"
    New-Item -ItemType File -Path "$dir\portable.txt" | Out-Null
    $start.EnvironmentVariables['LOCALAPPDATA'] = $dir.FullName
    $start.EnvironmentVariables['APPIMAGE'] = "$dir\launcher"
    $process = [System.Diagnostics.Process]::Start($start)
    if (!$process.WaitForExit(120000)) { throw 'Engine exit timed out' }
    if ($profile -eq 'source' -and (Get-Content "$root\result.log")[-1] -ne 'SAVED') { throw 'Backup failed' }
}
$deadline = (Get-Date).AddSeconds(120)
do {
    Start-Sleep -Milliseconds 500
    $lines = Get-Content "$root\result.log"
} until ($lines[-1] -match '^(DONE|FAIL)' -or (Get-Date) -gt $deadline)
$lines
if ($lines[-1] -ne 'DONE') { throw 'Restore failed' }

Get-Process -Name Metrolist -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $start.FileName } | ForEach-Object {
    if (!$_.WaitForExit(30000)) { throw 'Restored engine did not exit' }
}
