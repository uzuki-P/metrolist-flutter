# Run from an interactive Windows PowerShell session with Metrolist closed.
# Silent playback check for a test VM. This online integration test uses a
# fresh, signed-out portable profile and mutes the player before it plays.
param(
    [switch]$SilentVm,
    [string]$Engine = "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe"
)
$ErrorActionPreference = "Stop"
if (!$SilentVm) { throw "This test starts real playback. Pass -SilentVm to confirm you are on a silent test VM." }
if (Get-Process -Name Metrolist -ErrorAction SilentlyContinue) { throw "Close Metrolist before running this test." }
$Engine = (Resolve-Path $Engine).Path
$root = Join-Path $env:TEMP ("metrolist-check-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $root | Out-Null
New-Item -ItemType File -Path "$root\portable.txt" | Out-Null
Add-Type -ReferencedAssemblies System,System.Core,System.Web.Extensions -OutputAssembly "$root\check.exe" -OutputType ConsoleApplication -TypeDefinition @'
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
  static Dict state, results, queue, lyrics, sleep;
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
    if(e.ContainsKey("queue")) queue=e;
    if(e.ContainsKey("sleepTimer")) sleep=(Dict)e["sleepTimer"];
    if(e.ContainsKey("sheetLines")) lyrics=e;
    if(e.ContainsKey("failed")) throw new Exception("engine reported a failed view");
    if(e.ContainsKey("collectionError")) throw new Exception("engine reported a collection error");
    if(e.ContainsKey("position") && e.ContainsKey("error")) throw new Exception("player error: "+Safe(e["error"]));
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
  static void Run(){
    Stage("startup");
    Until(()=>state!=null && results!=null,120,"engine ready");
    Check(!Flag("signedIn"),"signed out");
    Check(Track()=="" && !Flag("playing"),"fresh profile is idle");
    Send("volume 0");
    Until(()=>state.ContainsKey("volume") && Convert.ToDouble(state["volume"])==0,15,"player muted");

    Stage("search");
    Send("view 1 search 0 ed sheeran");
    Until(()=>Convert.ToInt32(results["request"])==1 && List(results,"results").Length>0,60,"search results");
    var found=Rows(results,"results");
    var picks=Enumerable.Range(0,found.Length)
      .Where(i=>Convert.ToInt64(found[i]["seconds"])>=180)
      .GroupBy(i=>Id(found[i])).Select(g=>g.First()).Take(4).ToArray();
    Check(picks.Length==4,"four distinct search results");
    var ids=picks.Select(i=>Id(found[i])).ToArray();

    Stage("play");
    Send("sheet queue");
    Send("collection 1 play shelf "+String.Join(",",picks.Take(3)));
    Until(()=>Track()==ids[0] && QueueIds().Take(3).SequenceEqual(ids.Take(3)),60,"first song and queue loaded");
    Advancing("playback");
    Check(Convert.ToDouble(state["volume"])==0,"still muted");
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
  }
  static void Main(){
    var watchdog=new Timer(_=>{Log("FAIL TIMEOUT watchdog at stage "+stage);Environment.Exit(1);},null,480000,Timeout.Infinite);
    var reader=new Thread(()=>{
      try{string line;while((line=Console.ReadLine())!=null)inbox.Add(line);}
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
Write-Output "Test files in $root"
$process = [System.Diagnostics.Process]::Start($start)
$exited = $process.WaitForExit(540000)
if (!$exited) { $process.Kill() }
if (!(Test-Path "$root\checks.log")) { throw "Engine never started the test harness (exited=$exited)." }
$checks = @(Get-Content "$root\checks.log")
$checks
if ($checks[-1] -ne "DONE") { throw "Playback checks failed." }
if (!$exited) { throw "Engine did not exit within 540 seconds." }
