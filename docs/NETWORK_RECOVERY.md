# Windows playback recovery

In 14.2.37, [a new stream requested offline](audit/network36.txt) needed another Play command. A [seek during an outage](audit/long37.txt) left playback near the beginning instead of the requested position.

The Flutter desktop adapter now keeps the requested position for an active, non-live seek. The decoder can report the requested position before playing audio there. After five seconds, the adapter checks for progress beyond the target. A failed start uses the engine's terminal failure classification and the playback command that requested it.

Recovery checks service availability with an HTTPS HEAD request to music.youtube.com, at most 20 times with three seconds between attempts. It allows one reload for that playback command using v14's pending-track path. A new explicit playback command, track or queue occurrence invalidates the previous retry. The original queue stays in place.

## Reproduction

Use an elevated interactive Windows VM with [silent audio](PHASE_8.md). Close Metrolist and copy the installed backend to a separate test folder. Each command creates a fresh signed-out profile and temporarily blocks outbound traffic for that executable.

```powershell
.\scripts\check-playback.ps1 -SilentVm -InterruptStream -Engine C:\test\backend\Metrolist.exe
.\scripts\check-playback.ps1 -SilentVm -NetworkRecovery -Engine C:\test\backend\Metrolist.exe
```

The first check seeks two thirds into a long track while offline. Look for an observed interruption before counting a recovery. The second checks downloaded playback from three routes and requests an uncached track while blocked. The test no longer issues a manual Play command. Both checks sample the playback clock after recovery.

## Windows 11 results for 14.2.38+39

The first candidate accepted the decoder's provisional seek position. Playback stayed near the beginning after the interruption. Requiring progress beyond the target fixed that false positive.

The [long stream](audit/long38.txt) passed 16 checks. The target was 2,591,787 ms. While offline, the clock stayed near 10,604 ms. After reconnecting, samples advanced from 2,593,984 to 2,598,014 ms in 4,027 ms without user input.

The [offline start](audit/network38.txt) passed 40 checks. Downloads, Search and Library used the downloaded file. A new uncached track started without input when connectivity returned. Its clock advanced 4,020 ms in 4,027 ms. Windows reported no remaining test firewall rules.

Static analysis was clean. All 161 Flutter tests passed on Windows and Linux. These two outage tests cover specific failures on a silent VM. They do not establish recovery after every network change or continuous playback across a long outage. Cancellation by a new user command was checked in code only.

The unsigned Windows installer upgraded the VM to 14.2.38. SHA-256 hashes of the installed runner, Flutter app and both engine JARs matched the staged files.

## Replacement seeks and Pause

A second seek can arrive while the decoder has stopped for an earlier seek.
The adapter keeps playback requested while recovery is active for the same
command, track and queue entry. A replacement seek inherits that request.
Pause explicitly clears playback intent and invalidates the retry.

Run these checks on an isolated silent Windows VM with a disposable engine.

```powershell
.\scripts\check-playback.ps1 -SilentVm -InterruptStream -DuringOutage SeekAgain -OutageSeconds 45 -Engine C:\test\backend\Metrolist.exe
.\scripts\check-playback.ps1 -SilentVm -InterruptStream -DuringOutage Pause -Engine C:\test\backend\Metrolist.exe
```

The first check replaces a seek to two thirds of the track with one to one
third. The second pauses while the network is blocked, then checks for
unwanted playback 15 seconds after the firewall rule is removed.
