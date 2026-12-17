# Desktop phases 15 through 19

The [Phase 13 inventory](PHASE_13.md) describes the old build. The [Phase 14 player](PHASE_14.md) is the baseline for this round. These changes use the existing v14 engine, desktop dialogs and Flutter controls.

## Phase 15. Home, Search and Browse

- Use the arrows on an overflowing filter row or pin the surprise tile from its menu. The pin uses the original engine preference.
- Filtered searches and Browse request another page near the end. Failed requests wait for Retry. Browse uses the previous continuation token and ignores a repeated token. Play all and Shuffle use the loaded tracks in order across song sections.
- Artist section headings open a full Browse page when the source supplies a destination. Otherwise the shelf opens its loaded items.
- Filtered song rows offer playlist selection, artist and album links and swipe actions. Artist rows offer Mix. Clearing a result search returns to the previous non-search route.

## Phase 16. Library and playlists

- Drag cards or use Alt with the arrow keys in Manual order. Zoom the grid, pin cards and restore hidden items without changing library membership. Search can match a stored collection by song title or artist. Collection play counts use local listening history.
- Create and open a playlist, import through desktop settings or create inside the playlist picker. The Add song dialog asks before inserting a duplicate. Export writes the loaded playlist in its original order to CSV or M3U.
- Card menus support queue and download actions, adding an album to a playlist, and blocking an artist with Undo. Album additions skip existing songs. Eligible read-only online playlists offer bookmarks. Artist photos use the supplied thumbnail and banner.

## Phase 17. Player and downloads

- Details shows available stream format, codec, bitrate, sample rate and size. Downloaded file length takes priority over the stream estimate. The download list shows completed file sizes.
- Timed words highlight in the active line only. Lines without word timestamps retain line sync. Tap and selection continue to use the original line text.
- Queue rows offer like, download and playlist actions directly. Compact queue and lyrics overlays keep the underlying request active. Scrollable track and shelf views remember offsets per route.

## Phase 18. History, statistics and desktop

- Pin History to Speed Dial from its menu. Choose rolling or calendar statistics, play top songs in order, or open all ranked entries. History and Statistics offer Retry.
- Search the keyboard shortcuts dialog by action or key. Open Together from the rail or desktop settings. The original room interface handles creation and joining. Guests can suggest a song from its menu.

## Phase 19. Windows verification

Use the silent Windows 11 VM for playback. The test profiles are separate from the installed profile. Each check must finish before its results count as passing.

| Check | How to repeat |
| --- | --- |
| Flutter | Run `flutter test -r expanded` from the project root on Windows. |
| Playback | Run `scripts/check-playback.ps1 -SilentVm -Extended` with the app closed. The extended run records the engine working set and private memory over five minutes. |
| Network | Run `scripts/check-playback.ps1 -SilentVm -NetworkRecovery -Engine <disposable engine path>` in an elevated test VM. It temporarily blocks outbound traffic for that executable only. |
| Collections | Run `scripts/check-collections.ps1` with a generated history fixture to include History. |
| Archive | Run `scripts/check-archive.ps1` with the app closed. It generates and restores a synthetic archive. |
| Original backup | Run `scripts/check-restored-library.ps1 -Backup <path>` on a trusted machine. It uses an isolated temporary profile and reports counts and account status. Keep the archive and engine logs private. |

### Results for 14.2.37+38

The unsigned Windows x64 installer upgraded the VM to 14.2.37. Its SHA-256 was `38944286c7f8a46d580c325c4012536fc4a2d9e6f1572b52c8c3a71568c9c087`. The installed executable, Flutter application, desktop JAR and shared JAR matched the release files. Flutter analysis found no issues. All 161 tests passed on both Windows and Linux.

The [installed collection check](audit/collections37.txt) passed 123 assertions, including finding a saved playlist by song title and creating a playlist from the picker. The [signed-out archive check](audit/archive37.txt) passed all 17 assertions, including corrupt file rejection and restoration after restart. The original backup check received HTTP 401 and never produced final library counts. Authenticated edits and synchronization remain unverified.

### Playback and interruptions

The [extended run](audit/playback36.txt) and [offline run](audit/network36.txt) used the 14.2.36 engine during development. These are separate from the final installer checks.

- The first concurrent run fell outside the two-second tolerance while the VM ran widget tests. With the VM dedicated to playback, all 97 extended checks passed. Playback advanced 309.29 seconds in 310.01 seconds. Engine working set ranged from 190 to 217 MB. This sample cannot establish multi-hour stability.
- Downloads, Search and Library played downloaded audio while outbound connections were blocked. File length matched the downloaded file. The sample did not supply a codec. A new stream requested while offline needed one manual retry after 45 seconds online.
- The [short stream](audit/interrupt37.txt) on the installed engine copy kept playing from its buffer. That result alone cannot establish recovery. Use `-InterruptStream` instead of `-NetworkRecovery` to seek into a longer track during an outage.

### Coverage boundaries

Installed-engine checks included pinning and unpinning the surprise tile and History, loading both History pages, and counting repeated plays. Tests for the new Flutter controls are grouped by [Home and Search](../test/phase15_test.dart), [Library](../test/phase16_library_test.dart), [collections](../test/phase16_collection_test.dart), [playlist editing](../test/phase16_playlist_test.dart), [lyrics](../test/phase17_test.dart) and [History and Statistics](../test/phase18_test.dart).

The VM cannot establish physical sound quality, fade quality or native hardware frame pacing. This run had no Cast receiver or second Listen Together participant. It did not exercise every setting across restarts or compare every screen with v14.

### Outstanding network defect

The [long-stream check](audit/long37.txt) failed. The first attempt stopped during search when the VM lost its network interface. After restoring that interface and verifying HTTP 200, the repeat run started a 64-minute stream, blocked the disposable engine and requested a seek to 2,591,787 ms. After the rule was removed, playback failed to reach that point within 75 seconds. It stopped at 65,574 ms. The check establishes loss of the requested position. It does not isolate the cause or prove how an uninterrupted sequential stream handles buffer exhaustion. No test firewall rules remained.

### Installed desktop

On a fresh profile, minimizing hid the main window and clicking the Windows tray icon restored it. A simulated Windows Play/Pause media key resumed a search result, then paused it at 13 seconds. QEMU used silent audio.

The [original v14 menu](audit/screens/original16.webp) and [installed menu](audit/screens/phase19-menu.webp) both group radio, playlist and share across the top, then playback, queue, library and download actions below. The installed menu is narrower relative to the window and the visible area ends at Edit. These captures use different pages and window sizes. The [Home rail](audit/screens/phase19-home.webp) includes Together below Statistics. [Search](audit/screens/phase19-search.webp) exposes quick actions beside the top results.
