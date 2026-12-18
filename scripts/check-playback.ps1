# Run from an interactive Windows PowerShell session with Metrolist closed.
# Silent playback check for a test VM. This online integration test uses a
# fresh, signed-out portable profile and mutes the player before it plays.
# -Translation or -AutomaticTranslation checks Japanese output from Google Translate.
# -Extended adds: download one search track, replay it from Downloads, Library
# and search, then at least 5 minutes of repeat-one playback with engine memory
# samples (recorded, no pass/fail limit). Allow up to 26 minutes in total.
# -NetworkRecovery runs a separate outage check. Only use a disposable engine
# copy. A temporary outbound firewall block targets its executable alone.
param(
    [switch]$SilentVm,
    [switch]$Extended,
    [switch]$Translation,
    [switch]$AutomaticTranslation,
    [ValidateRange(0, 720)][int]$SoakMinutes = 0,
    [switch]$NetworkRecovery,
    [switch]$InterruptStream,
    [ValidateSet("Resume","SeekAgain","Pause")][string]$DuringOutage = "Resume",
    [ValidateRange(12,60)][int]$OutageSeconds = 12,
    [string]$Engine = "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe"
)
$ErrorActionPreference = "Stop"
if ($AutomaticTranslation) { $Translation = $true }
if ($Translation -and ($Extended -or $SoakMinutes -or $NetworkRecovery -or $InterruptStream)) {
    throw "Run -Translation separately."
}
if ($SoakMinutes) { $Extended = $true }
if (!$SilentVm) { throw "This test starts real playback. Pass -SilentVm to confirm you are on a silent test VM." }
if (Get-Process -Name Metrolist -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Resolve-Path -LiteralPath $Engine).Path }) { throw "Close Metrolist before running this test." }
if ($InterruptStream) { $NetworkRecovery = $true }
if ($NetworkRecovery -and ($Extended -or !$PSBoundParameters.ContainsKey('Engine'))) {
    throw 'Pass a disposable -Engine path and omit -Extended for the network check.'
}
$Engine = (Resolve-Path $Engine).Path
if ($NetworkRecovery -and $Engine -eq "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe") {
    throw 'Use a separate test engine copy.'
}
$root = Join-Path $env:TEMP ("metrolist-check-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $root | Out-Null
New-Item -ItemType File -Path "$root\portable.txt" | Out-Null
Add-Type -ReferencedAssemblies System,System.Core,System.Management,System.Web.Extensions -OutputAssembly "$root\check.exe" -OutputType ConsoleApplication -TypeDefinition @'
using System;
using System.Linq;
using System.IO;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Threading;
using Dict=System.Collections.Generic.Dictionary<string,object>;
public class Test {
  static JavaScriptSerializer json = new JavaScriptSerializer(){MaxJsonLength=20000000};
  static BlockingCollection<string> inbox = new BlockingCollection<string>();
  static Dict prefs, state, results, queue, lyrics, sleep, reply;
  static Dict[] downloads = new Dict[0];
  static string stage = "startup";
  static int messages, advances;
  static void Log(string s){File.AppendAllText(Environment.GetEnvironmentVariable("CHECKLOG"),s+"\r\n");}
  static void Send(string s){Console.WriteLine(s); Console.Out.Flush();}
  static void Check(bool ok,string label){if(!ok)throw new Exception(label);Log("PASS "+label);}
  static void Stage(string s){stage=s;Log("stage "+s);}
  static object[] List(Dict row,string key){return ((System.Collections.IEnumerable)row[key]).Cast<object>().ToArray();}
  static Dict[] Rows(Dict row,string key){return List(row,key).Cast<Dict>().ToArray();}
  static string Id(Dict d){return (string)d["id"];}
  static bool Flag(string key){return state!=null && state.ContainsKey(key) && (bool)state[key];}
  static long Number(string key){return state!=null && state.ContainsKey(key) ? Convert.ToInt64(state[key]) : -1L;}
  static long Position(){return Number("position");}
  static string Track(){return state!=null && state.ContainsKey("track") ? Id((Dict)state["track"]) : "";}
  // Error text can carry signed stream URLs, so strip them before logging.
  static string Safe(object value){
    var s=Regex.Replace(Convert.ToString(value),@"[a-zA-Z]+://\S+","<url>").Replace("\r"," ").Replace("\n"," ");
    return s.Length>200 ? s.Substring(0,200) : s;
  }
  static void Receive(string line){
    var e=json.Deserialize<Dict>(line); messages++;
    if(e.ContainsKey("position")){
      long previous=Position();
      state=e;
      if(Position()>previous) advances++;
    }
    if(e.ContainsKey("results") && e.ContainsKey("request")) results=e;
    if(e.ContainsKey("queue") && !(e["queue"] is string)) queue=e;
    if(e.ContainsKey("sleepTimer")) sleep=(Dict)e["sleepTimer"];
    if(e.ContainsKey("settings") && e["settings"] is Dict) prefs=(Dict)((Dict)e["settings"])["advanced"];
    if(e.ContainsKey("sheetLines")) lyrics=e;
    if(e.ContainsKey("downloads") && !(e["downloads"] is string)) downloads=Rows(e,"downloads");
    if(e.ContainsKey("mediaId")) reply=e;
    if(e.ContainsKey("failed")) throw new Exception("engine reported a failed view");
    if(e.ContainsKey("collectionError")) throw new Exception("engine reported a collection error");
    if(e.ContainsKey("position") && e.ContainsKey("error") && stage!="network recovery") throw new Exception("player error: "+Safe(e["error"]));
  }
  // The engine only sends state when it changes, so reads must never block forever.
  static void Pump(int milliseconds){
    var clock=Stopwatch.StartNew();
    while(true){
      int left=(int)Math.Max(0,milliseconds-clock.ElapsedMilliseconds);
      string line;
      if(inbox.TryTake(out line,left)) Receive(line);
      else if(inbox.IsCompleted) throw new Exception("EOF");
      if(clock.ElapsedMilliseconds>=milliseconds) return;
    }
  }
  static void Until(Func<bool> done,int seconds,string label){
    var clock=Stopwatch.StartNew();
    while(!done()){
      if(clock.Elapsed.TotalSeconds>=seconds) throw new TimeoutException("timed out after "+seconds+"s: "+label);
      Pump(100);
    }
    Log("PASS "+label);
  }
  static bool Running(){return Flag("playing") && !Flag("loading");}
  static void Advancing(string label){
    Until(()=>Running() && Position()>500,60,label+" started");
    var samples=new List<long>{Position()};
    var clock=Stopwatch.StartNew();
    for(int i=0;i<4;i++){Pump(1000);samples.Add(Position());}
    long wall=clock.ElapsedMilliseconds, moved=samples.Last()-samples.First();
    Log(label+" samples ms="+String.Join(",",samples)+" wall="+wall);
    Check(Running() && samples.Zip(samples.Skip(1),(a,b)=>b>a).All(x=>x),label+" position advances every sample");
    Check(moved>=wall/2 && moved<=wall+2000,label+" advances near real time");
  }
  static int ActiveLine(){
    if(lyrics==null) return -1;
    long now=Position(); int active=-1;
    var lines=Rows(lyrics,"sheetLines");
    for(int i=0;i<lines.Length;i++){long t=Convert.ToInt64(lines[i]["time"]); if(t>=0 && t<=now) active=i;}
    return active;
  }
  // Lyrics come from third-party providers, so this only records what happened.
  static void ObserveLyrics(){
    Stage("lyrics");
    Send("sheet lyrics");
    var clock=Stopwatch.StartNew();
    while(clock.Elapsed.TotalSeconds<20){
      Pump(200);
      if(lyrics!=null && !(bool)lyrics["waiting"] && Rows(lyrics,"sheetLines").Length>0) break;
    }
    var lines=lyrics==null ? new Dict[0] : Rows(lyrics,"sheetLines");
    int timed=lines.Count(l=>Convert.ToInt64(l["time"])>=0);
    if(timed==0){Log("INFO timed lyrics unavailable, lines="+lines.Length);return;}
    var seen=new List<string>(); int last=-2;
    for(int i=0;i<20;i++){
      int active=ActiveLine();
      if(active!=last){seen.Add(active+"@"+Position());last=active;}
      Pump(500);
    }
    Log("INFO timed lyric lines="+timed+" active line@ms="+String.Join(",",seen));
  }
  static string[] QueueIds(){return queue==null ? new string[0] : Rows(queue,"queue").Select(Id).ToArray();}
  static void Cycle(string mode){
    Send("repeat");
    Until(()=>(string)state["repeat"]==mode,10,"repeat "+mode);
  }
  static void NearEnd(){
    long end=Number("duration");
    Check(end>30000,"track duration available");
    Send("seek "+(end-6000));
    Until(()=>Running() && Position()>=end-8000,30,"playing near end");
  }
  static int serial = 9000, view = 1;
  static Dict Media(string id,string action){
    int sent=++serial;
    Send("media "+sent+" "+id+" "+action);
    Until(()=>reply!=null && Convert.ToInt32(reply["mediaId"])==sent,30,"media "+action+" reply");
    return reply;
  }
  static string DownloadState(string id){
    var row=downloads.FirstOrDefault(d=>Id(d)==id);
    return row==null ? "" : (string)row["state"];
  }
  static void Replayed(string id,string source){
    Until(()=>Track()==id && Running() && Position()<15000,60,source+" restarted the downloaded track");
    Advancing(source+" playback");
    Check(Flag("downloadPlayback"),source+" uses downloaded audio");
    // Move away from the start so the next source has to visibly restart it.
    Send("seek 60000");
    Until(()=>Running() && Position()>=55000,30,"seek before next source");
  }
  static void PlayFromView(string route,string id,string source){
    int request=++view;
    Send("view "+request+" "+route);
    Until(()=>Convert.ToInt32(results["request"])==request && List(results,"results").Length>0,60,source+" view loaded");
    int index=Array.FindIndex(Rows(results,"results"),r=>Id(r)==id);
    Check(index>=0,"downloaded track listed in "+source);
    Send("collection "+request+" play shelf "+index);
    Replayed(id,source);
  }
  // The harness is started by the engine JVM, so its parent is the playing process.
  static Process Engine(){
    int self=Process.GetCurrentProcess().Id;
    using(var search=new System.Management.ManagementObjectSearcher(
        "SELECT ParentProcessId FROM Win32_Process WHERE ProcessId="+self))
      foreach(System.Management.ManagementObject row in search.Get())
        return Process.GetProcessById(Convert.ToInt32(row["ParentProcessId"]));
    throw new Exception("parent process not found");
  }
  static void Extended(Dict[] found,string[] used){
    Stage("download");
    int pick=Array.FindIndex(found,r=>Convert.ToInt64(r["seconds"])>=180 && !used.Contains(Id(r)));
    Check(pick>=0,"unplayed search track to download");
    string id=Id(found[pick]);
    Send("download 1 "+pick);
    Until(()=>{
      if(DownloadState(id)=="FAILED") throw new Exception("download failed");
      return DownloadState(id)=="DOWNLOADED";
    },300,"download completed");

    Stage("format");
    var format=Media(id,"format");
    long bytes=format.ContainsKey("bytes") ? Convert.ToInt64(format["bytes"]) : 0L;
    Log("INFO format bytes="+bytes+
      " mime="+(format.ContainsKey("mime") ? Safe(format["mime"]) : "none")+
      " codec="+(format.ContainsKey("codec") ? Safe(format["codec"]) : "none"));
    Check(bytes>100000,"format reports audio bytes");
    // The command falls back to the stream length, so require a file of that exact size.
    var files=new DirectoryInfo(Environment.GetEnvironmentVariable("CHECKROOT"))
      .GetFiles("*",SearchOption.AllDirectories).Where(f=>f.Length==bytes).ToArray();
    Check(files.Length>0,"format bytes match a file in the test profile");
    Log("INFO matching file extension="+files[0].Extension);

    Check((bool)Media(id,"addLibrary")["success"],"add downloaded track to library");

    Stage("play from downloads");
    Send("view "+(++view)+" downloads");
    Send("playDownload "+id);
    Replayed(id,"downloads");
    Stage("play from library");
    PlayFromView("library",id,"library");
    Stage("play from search");
    PlayFromView("search 0 ed sheeran",id,"search");


    Stage("long playback");
    Cycle("ALL");
    Cycle("ONE");
    var engine=Engine();
    Log("INFO memory process="+engine.ProcessName+" pid="+engine.Id);
    var working=new List<long>();
    var owned=new List<long>();
    long played=0, previous=Position(), stalled=0, sampled=0, last=0;
    var clock=Stopwatch.StartNew();
    long required=Math.Max(300000,60000L*Int32.Parse(Environment.GetEnvironmentVariable("SOAK_MINUTES")));
    while(clock.ElapsedMilliseconds<required+10000){
      Pump(1000);
      long now=clock.ElapsedMilliseconds, at=Position(), step=at-previous;
      bool wrapped=step<0 && at<10000 && previous>Number("duration")-10000;
      if(step<0 && !wrapped) throw new Exception("position jumped back at ms="+now);
      if(Track()!=id) throw new Exception("track changed at ms="+now);
      if(Running() && (step>0 || wrapped)){played+=wrapped ? Number("duration")-previous+at : step;stalled=0;}
      else stalled+=now-last;
      if(stalled>5000) throw new Exception("playback stalled at ms="+now);
      previous=at; last=now;
      if(now>=sampled){
        engine.Refresh();
        working.Add(engine.WorkingSet64/1048576);
        owned.Add(engine.PrivateMemorySize64/1048576);
        Log("memory s="+(now/1000)+" workingSetMB="+working.Last()+" privateMB="+owned.Last()+" position="+at);
        sampled+=10000;
      }
    }
    Log("long ms played="+played+" wall="+clock.ElapsedMilliseconds);
    Check(played>=required,"requested playback duration reached");
    Log("INFO working set MB first="+working.First()+" min="+working.Min()+" max="+working.Max()+" last="+working.Last());
    Log("INFO private MB first="+owned.First()+" min="+owned.Min()+" max="+owned.Max()+" last="+owned.Last());
    Cycle("OFF");
  }
  static void InterruptStream(Dict[] found,int[] picks){
    Stage("start remote stream");
    var id=Id(found[picks[0]]);
    Send("collection 1 play shelf "+picks[0]);
    Until(()=>Track()==id && Running() && !Flag("downloadPlayback"),60,"remote stream selected");
    Advancing("stream before interruption");
    string root=Environment.GetEnvironmentVariable("CHECKROOT");
    File.WriteAllText(Path.Combine(root,"block"),"");
    Until(()=>File.Exists(Path.Combine(root,"blocked")),30,"outbound block applied");
    Stage("network recovery");
    long target=Number("duration")*2/3;
    Send("seek "+target);
    string action=Environment.GetEnvironmentVariable("OUTAGE_ACTION");
    int total=Int32.Parse(Environment.GetEnvironmentVariable("OUTAGE_SECONDS"));
    Pump(8000);
    if(action=="Pause"){
      Check(Flag("playing"),"playback requested before pause");
      Send("toggle");
      Until(()=>!Flag("playing"),5,"user paused while offline");
    } else if(action=="SeekAgain"){
      target=Number("duration")/3;
      Send("seek "+target);
      Log("INFO replaced first seek while offline");
    }
    Pump((total-12)*1000);
    long held=Position();
    Pump(4000);
    bool stalled=!Running() || Flag("reconnecting") || Position()<target-1000 || Position()-held<1000;
    Log("INFO interrupted seek target="+target+" held="+held+" position="+Position());
    Log(stalled ? "INFO interruption observed" : "INFO stream continued from buffer");
    File.WriteAllText(Path.Combine(root,"resume"),"");
    Until(()=>File.Exists(Path.Combine(root,"online")),20,"outbound block removed");
    if(action=="Pause"){
      Pump(15000);
      Check(!Flag("playing") && Math.Abs(Position()-held)<1500,"reconnection respects pause");
      return;
    }
    Check(stalled,"seek was interrupted");
    Until(()=>Track()==id && Running() && Position()>target+2000 && Position()<target+120000,75,"original stream advancing without user input");
    Advancing("stream after interruption");
  }
  static void NetworkRecovery(Dict[] found,int[] picks){
    string id=Id(found[picks[0]]);
    Stage("prepare offline copy");
    Send("download 1 "+picks[0]);
    Until(()=>{
      if(DownloadState(id)=="FAILED") throw new Exception("download failed");
      return DownloadState(id)=="DOWNLOADED";
    },300,"offline copy ready");
    Check((bool)Media(id,"addLibrary")["success"],"added to library");
    var remote=Id(found[picks[1]]);
    Check((bool)Media(remote,"addLibrary")["success"],"streaming song in library");
    string root=Environment.GetEnvironmentVariable("CHECKROOT");
    File.WriteAllText(Path.Combine(root,"block"),"");
    Until(()=>File.Exists(Path.Combine(root,"blocked")),30,"outbound block applied");
    Stage("offline playback");
    Send("playDownload "+id);
    Replayed(id,"downloads");
    // The search response is still loaded. Do not run a new search offline.
    Send("collection 1 play shelf "+picks[0]);
    Replayed(id,"search");
    PlayFromView("library",id,"library");
    Stage("network recovery");
    Send("toggle");
    Until(()=>!Flag("playing"),10,"paused offline track");
    // This result was never played or downloaded. It needs a new network request.
    int index=Array.FindIndex(Rows(results,"results"),r=>Id(r)==remote);
    Check(index>=0,"streaming song available for outage test");
    Send("collection "+view+" play shelf "+index);
    Pump(8000);
    Check(!(Track()==Id(found[picks[1]]) && Running() && Position()>1000),"unavailable stream did not advance");
    File.WriteAllText(Path.Combine(root,"resume"),"");
    Until(()=>File.Exists(Path.Combine(root,"online")),20,"outbound block removed");
    Until(()=>Track()==remote && Running(),45,"stream recovered without user input");
    Advancing("recovered stream");
  }
  static void Run(){
    Stage("startup");
    Until(()=>state!=null && results!=null,120,"engine ready");
    Check(!Flag("signedIn"),"signed out");
    Check(Track()=="" && !Flag("playing"),"fresh profile is idle");
    Send("volume 0");
    Until(()=>state.ContainsKey("volume") && Convert.ToDouble(state["volume"])==0,15,"player muted");

    Stage("search");
    bool interrupt=Environment.GetEnvironmentVariable("CHECKINTERRUPT")=="1";
    Send("view 1 search 0 "+(interrupt ? "1 hour relaxing piano music" : "ed sheeran"));
    Until(()=>Convert.ToInt32(results["request"])==1 && List(results,"results").Length>0,60,"search results");
    var found=Rows(results,"results");
    if(Int32.Parse(Environment.GetEnvironmentVariable("SOAK_MINUTES"))>0){
      Extended(found,new string[0]);
      return;
    }
    if(interrupt) {
      int pick=Array.FindIndex(found,r=>Convert.ToInt64(r["seconds"])>=1800);
      Check(pick>=0,"long track for unbuffered seek");
      InterruptStream(found,new[]{pick});
      return;
    }
    var picks=Enumerable.Range(0,found.Length)
      .Where(i=>Convert.ToInt64(found[i]["seconds"])>=180)
      .GroupBy(i=>Id(found[i])).Select(g=>g.First()).Take(4).ToArray();
    Check(picks.Length==4,"four distinct search results");
    var ids=picks.Select(i=>Id(found[i])).ToArray();

    if(Environment.GetEnvironmentVariable("CHECKNETWORK")=="1"){
      NetworkRecovery(found,picks);
      return;
    }
    string activation=Environment.GetEnvironmentVariable("CHECK_TRANSLATION");
    bool translate=!String.IsNullOrEmpty(activation);
    if(translate){
      Send("preference lyricsAiProvider Google Translate");
      Send("preference lyricsAiTargetLanguage ja");
      Send("preference lyricsAiActivationMode "+activation);
      Send("preference lyricsRomanizationEnabled false");
      Send("preference lyricsAiTranslationEnabled true");
      Send("preferencesReady");
      Until(()=>prefs!=null && (string)prefs["lyricsAiProvider"]=="Google Translate" &&
        (string)prefs["lyricsAiTargetLanguage"]=="ja" && (string)prefs["lyricsAiActivationMode"]==activation &&
        (bool)prefs["lyricsAiTranslationEnabled"],15,activation+" Google Translate configured for Japanese");
    }
    Stage("play");
    Send("sheet queue");
    Send("collection 1 play shelf "+String.Join(",",picks.Take(3)));
    Until(()=>Track()==ids[0] && QueueIds().Take(3).SequenceEqual(ids.Take(3)),60,"first song and queue loaded");
    Advancing("playback");
    Check(Convert.ToDouble(state["volume"])==0,"still muted");
    if(translate){
      Stage("live translation");
      Send("sheet lyrics");
      Until(()=>lyrics!=null && !(bool)lyrics["waiting"] && Rows(lyrics,"sheetLines").Length>5,60,"source lyrics available");
      Func<int> count=()=>Rows(lyrics,"sheetLines").Count(r=>r.ContainsKey("translation") &&
        ((string)r["translation"]).Any(c=>c>=0x3041 && c<=0x30ff));
      if(activation=="Manual"){
        Check(count()==0,"no Japanese lines before manual request");
        Send("translateLyrics "+Track());
      }
      Until(()=>count()>=5,120,"Japanese translations received");
      Log("translated line count="+count());
      Send("preference lyricsShowTranslations false");
      Until(()=>count()==0 && Rows(lyrics,"sheetLines").Length>5,10,"hide translations");
      return;
    }
    Stage("sleep timer defaults");
    Until(()=>sleep!=null,10,"timer available");
    Check(!(bool)sleep["active"] && Convert.ToInt32(sleep["defaultMinutes"])==15,"initial timer defaults");
    Send("sleepTimer default 73 true true");
    Until(()=>Convert.ToInt32(sleep["defaultMinutes"])==73 && (bool)sleep["defaultFade"] &&
      (bool)sleep["defaultFinish"],10,"save defaults without starting");
    Check(!(bool)sleep["active"],"saving keeps timer idle");
    Send("sleepTimer start 1440 false false");
    Pump(1000);
    Check(!(bool)sleep["active"],"reject duration beyond 23h59m");
    Send("sleepTimer start 2 true false");
    Until(()=>(bool)sleep["active"] && (bool)sleep["fade"],10,"start with fade");
    Send("sleepTimer cancel");
    Until(()=>!(bool)sleep["active"] && Running(),10,"cancel keeps playing");
    Stage("sustained playback");
    Send("sleepTimer start 1 false true");
    Until(()=>(bool)sleep["active"] && (bool)sleep["finish"],10,"finish song when timer expires");
    int initial=advances;
    long start=Position(), previous=start;
    var elapsed=Stopwatch.StartNew();
    for(int i=0;i<60;i++){
      Pump(1000);
      if(i==3) Check(Convert.ToInt64(sleep["remainingMs"])<59000 && Convert.ToInt64(sleep["remainingMs"])>50000,"live countdown");
      if(!Running() || Track()!=ids[0] || Position()<=previous)
        throw new Exception("playback interrupted at sample "+(i+1));
      previous=Position();
    }
    Log("sustained ms="+(previous-start)+" wall="+elapsed.ElapsedMilliseconds);
    Check(Math.Abs(previous-start-elapsed.ElapsedMilliseconds)<2000,"one minute of continuous playback");

    Log("position advances="+(advances-initial));
    Check(advances-initial>=120,"at least two position updates per second on average");

    Until(()=>(bool)sleep["endOfSong"] && Running(),10,"deadline switches to end of song");
    Send("sleepTimer cancel");
    Until(()=>!(bool)sleep["active"],10,"cancel end of song");
    Stage("pause");
    var deadline=Stopwatch.StartNew();
    Send("sleepTimer start 1 false false");
    Until(()=>(bool)sleep["active"] && !(bool)sleep["finish"],10,"start one-minute timer");
    Until(()=>!(bool)sleep["active"] && !Flag("playing"),75,"paused");
    Log("expiry ms="+deadline.ElapsedMilliseconds);
    Check(deadline.ElapsedMilliseconds>=59000 && deadline.ElapsedMilliseconds<65000,"timer paused at deadline");
    Pump(1500);
    long held=Position();
    Pump(3000);
    Log("paused ms="+held+","+Position());
    Check(!Flag("playing") && Math.Abs(Position()-held)<=100,"paused position stationary");

    Stage("resume");
    Send("toggle");
    Until(()=>Running(),30,"resumed");
    Check(Position()>=held-1000,"resume keeps position");
    Advancing("resume");

    Stage("seek");
    long duration=Number("duration");
    Check(duration>=60000,"duration known");
    long target=duration/3;
    Send("seek "+target);
    Until(()=>Position()>=target-2000 && Position()<=target+10000,30,"seek reached "+target);
    Advancing("after seek");
    Check(Position()>=target,"position continues from seek target");

    ObserveLyrics();

    Stage("play next");
    Send("sheet queue");
    Send("playNext 1 "+picks[3]);
    Until(()=>{var q=QueueIds(); return q.Length>=4 && q[0]==ids[0] && q[1]==ids[3] && q[2]==ids[1];},30,"play next inserted after current");

    Stage("next");
    Send("next");
    Until(()=>Track()==ids[3] && Position()<15000,60,"next selects queued song");
    Advancing("next song");
    Stage("repeat one");
    Cycle("ALL");
    Cycle("ONE");
    NearEnd();
    Until(()=>Track()==ids[3] && Running() && Position()<10000,40,"same song restarted");
    Advancing("repeat");
    Cycle("OFF");
    Stage("automatic advance");
    NearEnd();
    Until(()=>Track()==ids[1] && Position()<15000,60,"automatic advance follows queue order");
    Advancing("following song");

    Stage("sleep at end of song");
    Send("sleepTimer start 0 true false");
    Until(()=>(bool)sleep["endOfSong"] && (bool)sleep["fade"],10,"end of song with fade");
    NearEnd();
    Until(()=>!(bool)sleep["active"] && !Flag("playing"),40,"stopped");
    Pump(1500);
    Check(!Flag("playing") && Track()==ids[1],"sleep prevents automatic next song");

    if(Environment.GetEnvironmentVariable("CHECKEXTENDED")=="1") Extended(found,ids);
  }
  static void Main(){
    int limit=Environment.GetEnvironmentVariable("CHECKEXTENDED")=="1" ? 1500000 + 60000*Int32.Parse(Environment.GetEnvironmentVariable("SOAK_MINUTES")) : 480000;
    var watchdog=new Timer(_=>{Log("FAIL TIMEOUT watchdog at stage "+stage);Environment.Exit(1);},null,limit,Timeout.Infinite);
    var reader=new Thread(()=>{
      try{
        using(var input=new StreamReader(Console.OpenStandardInput(),System.Text.Encoding.UTF8)){
          string line;
          while((line=input.ReadLine())!=null)inbox.Add(line);
        }
      }
      finally{inbox.CompleteAdding();}
    }){IsBackground=true};
    reader.Start();
    try{Run();Log("DONE");}
    catch(Exception ex){
      // Exception text from parsing could echo engine data, so it is sanitized too.
      Log("FAIL stage="+stage+" "+ex.GetType().Name+": "+Safe(ex.Message));
      Log("diagnostics messages="+messages+" playing="+Flag("playing")+" loading="+Flag("loading")+
        " position="+Position()+" duration="+Number("duration")+" track="+Track()+
        " queue="+QueueIds().Length+" lyrics="+(lyrics!=null));
    }
    GC.KeepAlive(watchdog);
  }
}
'@
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = $Engine
$start.UseShellExecute = $false
$start.EnvironmentVariables["LOCALAPPDATA"] = $root
$start.EnvironmentVariables["APPIMAGE"] = "$root\launcher"
$start.EnvironmentVariables["METROLIST_MYGO"] = "$root\check.exe"
$start.EnvironmentVariables["METROLIST_BACKUP"] = ""
$start.EnvironmentVariables["CHECKLOG"] = "$root\checks.log"
$start.EnvironmentVariables["CHECK_TRANSLATION"] = if ($AutomaticTranslation) { "Automatic" } elseif ($Translation) { "Manual" } else { "" }
$start.EnvironmentVariables["CHECKROOT"] = $root
$start.EnvironmentVariables["CHECKEXTENDED"] = if ($Extended) { "1" } else { "" }
$start.EnvironmentVariables["OUTAGE_ACTION"] = $DuringOutage
$start.EnvironmentVariables["OUTAGE_SECONDS"] = "$OutageSeconds"
$start.EnvironmentVariables["CHECKINTERRUPT"] = if ($InterruptStream) { "1" } else { "" }
$start.EnvironmentVariables["CHECKNETWORK"] = if ($NetworkRecovery) { "1" } else { "" }
$start.EnvironmentVariables["SOAK_MINUTES"] = "$SoakMinutes"
$seconds = if ($Extended) { 1560 + 60*$SoakMinutes } else { 540 }
Write-Output "Test files in $root"
$process = [System.Diagnostics.Process]::Start($start)
if ($NetworkRecovery) {
    $rule = 'MetrolistTest-' + [guid]::NewGuid().ToString('N')
    $deadline = (Get-Date).AddSeconds($seconds)
    try {
        while (!$process.WaitForExit(250) -and (Get-Date) -lt $deadline) {
            if (Test-Path "$root\block") {
                New-NetFirewallRule -Name $rule -DisplayName $rule -Program $Engine -Action Block -Direction Outbound | Out-Null
                New-Item -ItemType File -Path "$root\blocked" | Out-Null
                $stop = (Get-Date).AddSeconds(90)
                while (!$process.WaitForExit(250) -and !(Test-Path "$root\resume") -and (Get-Date) -lt $stop) {}
                break
            }
        }
    } finally {
        Get-NetFirewallRule -Name $rule -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        New-Item -ItemType File -Path "$root\online" | Out-Null
    }
}
$exited = $process.WaitForExit($seconds * 1000)
if (!$exited) { $process.Kill() }
if (!(Test-Path "$root\checks.log")) { throw "Engine never started the test harness (exited=$exited)." }
$checks = @(Get-Content "$root\checks.log")
$checks
if ($checks[-1] -ne "DONE") { throw "Playback checks failed." }
if (!$exited) { throw "Engine did not exit within $seconds seconds." }
