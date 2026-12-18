# Run from an interactive Windows PowerShell session with Metrolist closed.
# This online integration test uses a fresh, signed-out portable profile.
param(
    [string]$HistoryFixture,
    [string]$Engine = "$env:LOCALAPPDATA\Programs\Metrolist Flutter\backend\Metrolist.exe"
)
$ErrorActionPreference = "Stop"
$Engine = (Resolve-Path $Engine).Path
$root = Join-Path $env:TEMP ("metrolist-check-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $root | Out-Null
New-Item -ItemType File -Path "$root\portable.txt" | Out-Null
if ($HistoryFixture) {
    $data = New-Item -ItemType Directory -Force -Path "$root\.metrolist\data\metrolist"
    Copy-Item -LiteralPath $HistoryFixture -Destination "$data\history.db"
}
Add-Type -AssemblyName System.Drawing
$image = New-Object System.Drawing.Bitmap 120,120
try {
    $image.SetPixel(0,0,[System.Drawing.Color]::Blue)
    $image.Save("$root\cover image.png",[System.Drawing.Imaging.ImageFormat]::Png)
} finally {
    $image.Dispose()
}
Add-Type -ReferencedAssemblies System.Web.Extensions,System.Core -OutputAssembly "$root\check.exe" -OutputType ConsoleApplication -TypeDefinition @'
using System;
using System.Linq;
using System.IO;
using System.Collections.Generic;
using System.Web.Script.Serialization;
using System.Threading;
using Dict=System.Collections.Generic.Dictionary<string,object>;
public class Test {
  static JavaScriptSerializer json = new JavaScriptSerializer(){MaxJsonLength=20000000};
  static void Log(string s){File.AppendAllText(Environment.GetEnvironmentVariable("CHECKLOG"),s+"\r\n");}
  static void Send(string s){Console.WriteLine(s); Console.Out.Flush();}
  static void Check(bool ok,string label){if(!ok)throw new Exception(label);Log("PASS "+label);}
  static Dict Wait(string name,object value) {
    Log("waiting "+name);while(true){
      string line=Console.ReadLine(); if(line==null)throw new Exception("EOF");
      var e=json.Deserialize<Dict>(line); if(e.ContainsKey(name)&&!(name=="playlists"&&e[name] is string)&&(value==null||value.Equals(e[name])))return e;
    }
  }
  static object[] List(Dict row,string key){return ((System.Collections.IEnumerable)row[key]).Cast<object>().ToArray();}
  static Dict Row(Dict row,string key,int i){return (Dict)List(row,key)[i];}
  static string Id(Dict d){return (string)d["id"];}
  static Dict View(int n,string path){Send("view "+n+" "+path);var r=Wait("request",n); Check(!r.ContainsKey("failed"),"load "+n);return r;}
  static int serial;
  static Dict Media(string id,string action, object data=null){
    Send("media "+(++serial)+" "+id+" "+action+" "+json.Serialize(data));
    var r=Wait("mediaId",serial);
    if(action!="state" && action!="newPlaylist" && action!="libraryIndex") Check((bool)r["success"],action);
    return r;
  }
  static void Pair(string id,string key,string add,string remove){
    var before=(bool)Media(id,"state")[key];
    Check(!before,"initial "+key);
    Media(id,add);
    Check((bool)Media(id,"state")[key],"applied "+key);
    Media(id,remove);
    Check(!(bool)Media(id,"state")[key],"restored "+key);
  }
  static Dict[] Cards(Dict response) {
    return List((Dict)response["page"],"shelves").Cast<Dict>().SelectMany(x=>List(x,"items").Cast<Dict>()).ToArray();
  }
  static void CheckPreferences(){
    Send("preference theme pure_black");
    Send("preference lyricsPosition LEFT");
    Send("preference captionPosition RIGHT");
    Send("preference seekSeconds 25");
    Send("preference lineSpacing 2.5");
    Send("preference lyricsSize 10");
    Send("preference swipeToSong true");
    Send("preference swipeToRemoveSong true");
    Send("preference hidePlaylistRecommendations true");
    Send("preferencesReady");
    var prefs=(Dict)Wait("settings",null)["settings"];
    Check((bool)prefs["playlistEditLock"],"playlist defaults to locked");
    Check((bool)prefs["swipeToSong"] && (bool)prefs["swipeToRemoveSong"] && (bool)prefs["hidePlaylistRecommendations"],"swipe and recommendation settings");
    Check((string)prefs["theme"]=="PURE_BLACK","pure black theme");
    Check((string)prefs["lyricsPosition"]=="LEFT" && (string)prefs["captionPosition"]=="RIGHT","independent lyric alignment");
    Check(Convert.ToInt32(prefs["seekSeconds"])==25,"seek interval");
    Check(Convert.ToDouble(prefs["lineSpacing"])==2.5 && Convert.ToInt32(prefs["lyricsSize"])==10,"lyric size and spacing");
  }
  static void CheckHistory(){
    var first=(Dict)View(40,"history")["page"];
    Log("Loaded "+List(first,"history").Length+" entries, more="+first["historyMore"]);
    Check(List(first,"history").Length==200 && (bool)first["historyMore"],"history first page");
    var historyPage=(Dict)View(41,"history 400")["page"];
    Check(List(historyPage,"history").Length==205 && !(bool)historyPage["historyMore"],"history next page");
    var entries=List(historyPage,"history").Cast<Dict>().ToArray();
    var ids=entries.Select(e=>e["eventId"]).ToArray();
    Check(ids.Distinct().Count()==205 && entries.Select(Id).Distinct().Count()==205,"distinct listen IDs");
    var stats=(Dict)((Dict)View(42,"stats month")["page"])["stats"];
    Check(Convert.ToInt32(stats["plays"])==206,"stats count repeated plays");
    foreach(string name in new[]{"daily","hourly"})
      Check(List(stats,name).Cast<Dict>().Sum(b=>Convert.ToInt32(b["plays"]))==206,name+" buckets");
    var time=entries[0]["playedAt"].ToString();
    var one=(Dict)((Dict)View(48,"stats range "+time+" "+time)["page"])["stats"];
    Check(Convert.ToInt32(one["plays"])==1,"inclusive custom range");
    var filtered=(Dict)View(45,"history 200 "+json.Serialize(new {query="Recording 205",sort="title",asc=true}))["page"];
    Check(List(filtered,"history").Length==1 && Id(Row(filtered,"history",0))==Id(entries.Last()),"history filter includes final page");
    var oldest=Row((Dict)View(46,"history 200 "+json.Serialize(new {sort="date",asc=true}))["page"],"history",0);
    Check(oldest["eventId"].Equals(ids.Last()),"oldest first across pages");
    Media("history","editHistory",new {ids=new[]{ids[0]},title="Updated",artist="New artist",album="New album"});
    var changed=List((Dict)View(43,"history")["page"],"history").Cast<Dict>().ToArray();
    Check((string)changed[0]["title"]=="Updated" && (string)changed[10]["title"]!="Updated","single listen edit");
    Media("history","deleteHistory",new {ids=new[]{ids[0],ids[1]},remote=false});
    var left=List((Dict)View(44,"history 400")["page"],"history").Cast<Dict>().Select(e=>e["eventId"]);
    Check(left.Take(203).SequenceEqual(ids.Skip(2)) && left.Count()==204,"delete exact listens");
    var previous=Row((Dict)View(47,"history 400")["page"],"history",203);
    Check(Id(previous)==Id(entries[0]) && !previous["eventId"].Equals(ids[0]) && (string)previous["title"]=="Recording 1","previous play survives");
  }
  static void Main(){
    var timer=new Timer(_=>{Log("TIMEOUT");Environment.Exit(1);},null,240000,Timeout.Infinite);
    try{
      Check(List(Wait("playlists",null),"playlists").Length==0,"empty isolated profile");
      Check(!(bool)Wait("signedIn",null)["signedIn"],"signed out");
      CheckPreferences();
      Send("surprisePin true");
      Wait("surprisePinned",true);
      Send("surprisePin false");
      Wait("surprisePinned",false);
      Log("PASS surprise tile pin and unpin");
      Media("history","pinHistory",new {ids=new int[0]});
      Check((bool)((Dict)((Dict)View(48,"history")["page"])["details"])["pinned"],"history header pinned");
      Media("history","unpinHistory",new {ids=new int[0]});
      if(Environment.GetEnvironmentVariable("HISTORY_FIXTURE")=="1") CheckHistory();
      Send("suggest 1 ed sheeran");
      var suggestions=Wait("suggestionId",1);
      Check(List(suggestions,"suggestions").Length>0,"text suggestions");
      Log("rich cards "+List(suggestions,"recommendations").Length);
      var search=View(1,"search 0 ed sheeran");
      var song=List(search,"results").Cast<Dict>().First(r=>!String.IsNullOrEmpty((string)r["artistId"]));
      string id=Id(song);
      var artistId=(string)song["artistId"];
      Pair(id,"pinned","pin","unpin");
      Pair(id,"disliked","dislike","undislike");
      Pair(id,"artistBlocked","blockArtist","unblockArtist");
      Media(id,"addLibrary");
      var library=View(2,"library");
      Check(List(library,"results").Cast<Dict>().Any(x=>Id(x)==id),"library added");
      Media(id,"edit",new {title="Test Title",artist="Test Credit"});
      Thread.Sleep(500);
      var edited=Row(View(3,"library"),"results",0);
      Check((string)edited["title"]=="Test Title" && (string)edited["artist"]=="Test Credit","custom metadata");
      Media(id,"resetMetadata");
      Thread.Sleep(500);
      Check((string)Row(View(4,"library"),"results",0)["title"]!="Test Title","reset metadata");
      Media(id,"removeLibrary");
      Check(List(View(5,"library"),"results").Length==0,"library removed");
      var artist=(Dict)((Dict)View(6,"artist "+artistId)["page"])["details"];
      Log("artist description characters "+((string)artist["about"]).Length);
      Media(Id(artist),"save");
      Check(Cards(View(7,"library_artists")).Any(x=>Id(x)==Id(artist)),"subscribed artist");
      View(8,"artist "+artistId);
      Media(Id(artist),"unsave");
      var albumCard=Cards(View(9,"search 1 ed sheeran")).First(x=>(string)x["kind"]=="album");
      var album=(Dict)((Dict)View(10,"album "+Id(albumCard))["page"])["details"];
      Log("versions "+List(album,"versions").Length);
      Check(List(album,"artists").Length>0,"album credits");
      Media(Id(album),"save");
      Check(Cards(View(11,"library_all")).Any(x=>Id(x)==Id(album)),"favorite listed");
      var again=(Dict)((Dict)View(12,"album "+Id(albumCard))["page"])["details"];
      Check((bool)again["saved"],"favorite persisted");
      Media(Id(album),"unsave");
      Send("createPlaylist Artwork");
      var playlist=Id(Row(Wait("playlists",null),"playlists",0));
      View(13,"playlist 0");
      Send("playlistEdit 13 "+playlist+" "+json.Serialize(new {name="Artwork",description="Test",cover=Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"),"cover image.png")}));
      Check((bool)Wait("playlistChanged",playlist)["success"],"store cover");
      var page=(Dict)View(14,"playlist 0")["page"];
      var cover=(string)page["art"];
      Check(File.Exists(cover) && (string)page["description"]=="Test","cover and description");
      Send("playlistEdit 14 "+playlist+" "+json.Serialize(new {name="Artwork",description="Test",cover=""}));
      Check((bool)Wait("playlistChanged",playlist)["success"] && !File.Exists(cover),"remove cover");
      Send("songAction 14 "+id+" add "+playlist);
      Check((bool)Wait("playlistChanged",playlist)["success"],"add song for artwork");
      var artwork=(string)Row(View(140,"playlist 0"),"results",0)["art"];
      Check(artwork.StartsWith("https://"),"remote song artwork available");
      Send("playlistEdit 140 "+playlist+" "+json.Serialize(new {name="Artwork",description="Test",cover=artwork}));
      Check((bool)Wait("playlistChanged",playlist)["success"],"use remote song artwork");
      Check(File.Exists((string)((Dict)View(141,"playlist 0")["page"])["art"]),"song artwork copied locally");
      int n=15;
      foreach(var route in new[]{"top100","cached","uploaded"}){
        var result=View(n++,route);
        Check(((Dict)result["page"]).ContainsKey("title"),route);
      }
      Send("sheet queue");Wait("queue",null);
      Send("collection 17 play mix "+artistId);
      Check(List(Wait("queue",null),"queue").Length>0,"artist mix");
      Send("sheet none");
      Send("queueLock true");
      var queue=List(View(18,"queue"),"queue").Cast<Dict>().ToArray();
      Check(queue.Length>=3,"queue loaded");
      string first=queue[0]["key"].ToString(),second=queue[1]["key"].ToString();
      Send("move "+first+" "+second);
      Send("queueRemove "+second);
      Send("queueClear");
      var locked=List(View(19,"queue"),"queue").Cast<Dict>().ToArray();
      Check(locked.Select(x=>x["key"]).SequenceEqual(queue.Select(x=>x["key"])),"queue lock guards edits");
      Send("queueLock false");
      Send("move "+second+" "+first);
      var moved=List(View(20,"queue"),"queue").Cast<Dict>().ToArray();
      Check(moved[0]["key"].ToString()==second && moved[1]["key"].ToString()==first,"reorder by occurrence");
      Send("queueRemove "+first);
      var remaining=List(View(21,"queue"),"queue").Cast<Dict>().ToArray();
      Check(remaining.Length==queue.Length-1 && !remaining.Any(x=>x["key"].ToString()==first),"remove by occurrence");
      Send("queuePlay "+second);
      Send("view 22 now_playing");
      var lines=Wait("sheetLines",null);
      Check(lines.ContainsKey("waiting"),"now playing requests lyrics without drawer");
      Send("queueSave Queue test");
      var lists=List(Wait("playlists",null),"playlists").Cast<Dict>().ToList();
      Check((bool)Wait("queueSaved",null)["queueSaved"],"save queue");
      var saved=lists.FindIndex(x=>(string)x["title"]=="Queue test");
      Check(saved>=0,"saved playlist listed");
      var rows=List(View(23,"playlist "+saved),"results").Cast<Dict>();
      Check(rows.Select(Id).SequenceEqual(remaining.Select(Id)),"saved playlist order");
      Send("queueClear");
      Check(List(View(24,"queue"),"queue").Length==0,"clear queue");
      var source=List(View(25,"search 0 ed sheeran"),"results").Cast<Dict>().ToArray();
      Send("sheet queue");Wait("queue",null);
      Send("collection 25 play shelf 0,1,0,2");
      var duplicates=List(Wait("queue",null),"queue").Cast<Dict>().ToArray();
      Check(duplicates.Length>=4 && Id(duplicates[0])==Id(source[0]) &&
          Id(duplicates[0])==Id(duplicates[2]) &&
          !duplicates[0]["key"].Equals(duplicates[2]["key"]),"distinct duplicate occurrences");
      Send("queueSave Duplicate test");
      var snapshots=List(Wait("playlists",null),"playlists").Cast<Dict>().ToList();
      Check((bool)Wait("queueSaved",null)["queueSaved"],"save repeated tracks");
      int duplicateList=snapshots.FindIndex(x=>(string)x["title"]=="Duplicate test");
      var restored=List(View(26,"playlist "+duplicateList),"results").Cast<Dict>();
      Check(restored.Take(4).Select(Id).SequenceEqual(duplicates.Take(4).Select(Id)),"repeated tracks persist in order");
      string stored=Id(snapshots[duplicateList]);
      Check(restored.Select(s=>s["addedAt"]).Distinct().Count()==restored.Count(),"unique insertion order");
      Send("playlistMove 26 0 1 "+stored);
      Check(!(bool)Wait("playlistChanged",stored)["success"],"blocked locked playlist move");
      Send("preference playlistEditLock false");
      Send("playlistMove 26 0 1 "+stored);
      Check((bool)Wait("playlistChanged",stored)["success"],"unlocked playlist move");
      var movedPlaylist=List(View(28,"playlist "+duplicateList),"results").Cast<Dict>().ToList();
      Check(Id(movedPlaylist[0])==Id(restored.ElementAt(1)) && movedPlaylist[1]["addedAt"].Equals(restored.First()["addedAt"]),"reorder keeps insertion keys");
      Send("queueRemove "+duplicates[2]["key"]);
      var undo=Wait("queueRemoved",null)["queueRemoved"];
      var afterRemove=List(View(27,"queue"),"queue").Cast<Dict>().ToArray();
      Check(afterRemove[0]["key"].Equals(duplicates[0]["key"]) &&
          !afterRemove.Any(x=>x["key"].Equals(duplicates[2]["key"])),"only requested duplicate removed");
      Send("queueUndo "+undo);
      var undone=List(View(29,"queue"),"queue").Cast<Dict>();
      Check(undone.Select(Id).SequenceEqual(duplicates.Select(Id)),"undo restores duplicate order");
      Send("queueClear");
      var index=Media("local","libraryIndex",new {query=(string)duplicates[0]["title"]});
      Check(List(index,"matches").Contains("playlist:"+stored),"find playlist by song title");
      var created=Media("local","newPlaylist",new {name="From picker"});
      Check(!String.IsNullOrEmpty((string)created["stored"]),"create from picker");
      Log("DONE");
    }catch(Exception ex){Log("FAIL "+ex.ToString());}
    GC.KeepAlive(timer);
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
$start.EnvironmentVariables["HISTORY_FIXTURE"] = [int][bool]$HistoryFixture
$start.EnvironmentVariables["CHECKLOG"] = "$root\checks.log"
Write-Output "Test files in $root"
$process = [System.Diagnostics.Process]::Start($start)
if (!$process.WaitForExit(330000)) { throw "Engine did not exit within 330 seconds." }
$checks = Get-Content "$root\checks.log"
$checks
if ($checks[-1] -ne "DONE") { throw "Collection checks failed." }
