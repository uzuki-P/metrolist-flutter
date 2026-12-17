# Windows response time and playback performance

See [Phase 7 release measurements](PHASE_7.md) for the 14.2.25 follow-up.

Wed, 16 Dec 2026. Windows 11 Pro KVM, 1280 by 800 desktop. See [comparison captures](WINDOWS_AUDIT.md). The measurements separate three different questions.

1. How long did a secondary click take to change visible pixels?
2. How long did Flutter spend building and rasterizing each frame?
3. How many widgets did a playback clock tick invalidate?

## Input to visible response

Each client displayed the same 49-track remote playlist, Mellow Pop Classics. The pointer stayed on Thinking Out Loud. The first opening was the first song menu since startup, after artwork loaded. Each following trial opened the menu with the secondary button and dismissed it with Escape. These are independent sessions, original first. There were 11 warm trials per client. One first opening cannot establish a cold-start distribution.

| Client | First opening | Warm median | Warm range | Raw samples |
|---|---:|---:|---:|---|
| v14.1.0 | 783 ms | 160 ms | 123 to 192 ms | [CSV](audit/original16.csv) |
| Flutter 14.2.16 | 187 ms | 94 ms | 63 to 140 ms | [CSV](audit/flutter16.csv) |
| Flutter 14.2.17 | 141 ms | 109 ms | 63 to 155 ms | [CSV](audit/flutter17.csv) |
| Flutter 14.2.18 | 125 ms | 125 ms | 94 to 142 ms | [CSV](audit/flutter18.csv) |
| Flutter 14.2.19 | 110 ms | 78 ms | 62 to 142 ms | [CSV](audit/flutter19.csv) |

All four Flutter sessions had a lower median than the original. The warm median rose by 31 ms from 14.2.16 to 14.2.18. This could indicate a regression, though the difference is smaller than the maximum sampling gaps. We cannot attribute a menu speedup to the playback changes. The two menus differ in size, content, position and contrast. The probe samples a 160 by 120 pixel region starting 24 pixels below the pointer. It records the first sample where more than 5% of pixels differ from the hovered baseline by over 12 blue-channel levels. The caller validates that the menu persisted and that dismissal restored the region. Full screenshots of the first and last opening allow visual checks. No display camera was used.

The 14.2.19 warm median was lower than in the preceding run, but sampling gaps reached 78 ms. Screen capture in this VM can take tens of milliseconds. See the maximum sampling gap for each trial. A change could be visible before the sample and the probe can slow rendering. The 50 ms warm and 100 ms cold targets remain unverified. A faster build phase does not guarantee a correspondingly faster click response.

To reproduce, run [measure-menu.ps1](../scripts/measure-menu.ps1) from an interactive Windows console on a dedicated desktop with the playlist already open. Supply the foreground UI process ID and absolute coordinates on a stationary row. Allow space below and to the right for the sampling area. Keep the window visible with no overlays. The original used x=680, y=245 and Flutter used x=620, y=184. Do not interact during collection.

## Idle resource sample

After closing the last menu, [measure-idle.ps1](../scripts/measure-idle.ps1) sampled CPU time for 15 seconds on the stationary playlist and queried memory at the end. Include the launcher, JVM and Flutter process where present.

| Client | CPU as % of one core | Sum of working sets | Private bytes |
|---|---:|---:|---:|
| [Original](audit/v14-idle.txt) | 0.52% | 403 MiB | 413 MiB |
| [Flutter 14.2.16](audit/flutter-idle.txt) | 0.94% | 357 MiB | 351 MiB |

Working sets can double-count shared pages. Private bytes are committed private memory, which can include nonresident pages. These single samples do not measure leaks, peak use, power or proportional memory. Compare again after extended playback and library churn.

## Playback rebuilds

[The regression fixture](../test/playback_performance_test.dart) pumps 240 snapshots at simulated 250 ms intervals in a 1280 by 800 library containing 1,500 songs and 100 playlists. The side pane has 60 synchronized lines. There are 59 line changes after the initial line. The counters use Flutter's debug rebuild hook. We replayed the test against an archive of `9f23e91` with a test entry point into the event handler and disabled the new cache identity assertion. The old client failed the new no-rebuild assertions.

| Counter | Linux baseline | Linux after | Windows after |
|---|---:|---:|---:|
| Shell notifications | 59 | 0 | 0 |
| AppShell, LibraryView, DetailTracksView and BottomPlayer rebuilds, each | 59 | 0 | 0 |
| SyncedLyricsList rebuilds | 59 | 59 | 59 |
| Total widget rebuilds | 249,231 | 114,180 | 114,180 |

The shell previously rebuilt when the lyric index changed even if only the lyrics pane needed the update. A dedicated notifier now drives the pane. As of [Phase 5](PHASE_5.md), that same notifier updates the expanded lyric list and artwork caption. A regression test checks that a line change leaves Now Playing and the shell alone. A track change still rebuilds the shell. The controller compares fresh IPC snapshots without re-encoding JSON, ignoring only playback position and comparing flat track metadata by value.

The library caches visible songs by source list identity, length, route, filter and ordering. Code that updates songs must replace the list, including for same-length edits. The expanded rail builds tiles on demand. The queue duration is calculated only for the queue pane. Repeating the same 2,000-song filter 200 times took 538 ms before and under 1 ms after in Linux debug runs. Changing filters still requires scanning the list. Timing for 40 different filter passes varied, so no cold-query improvement is claimed. The main regression guards are counts and state transitions, not wall-clock timings on a shared host.

Run `mise exec flutter@3.38.10 -- flutter test test/playback_performance_test.dart -r expanded` or use the same Flutter version on Windows. Widget tests bypass the native tray channel. They check state, rebuilding, filtering, seeking and menu availability. They do not measure actual display FPS.

## Windows release frame timings

The 14.2.17 [benchmark](../benchmark/menu.dart) creates a synthetic editable playlist with 1,500 songs and 100 playlist destinations. It opens the production song menu directly 12 times after startup. This isolates the menu from pointer dispatch, JVM, disk and network activity. Its workload differs from the real playlist above. Flutter reports timings in batches, so frames near the boundaries can include unrelated activity.

| Opening | Frames | Median build | Maximum build | Median raster | Maximum raster | Raster over 16.67 ms | Raster over 8.33 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| First | 16 | 0.25 ms | 4.28 ms | 4.86 ms | 29.61 ms | 1 | 3 |
| Next 11 | 241 | 0.26 ms | 5.89 ms | 3.55 ms | 7.92 ms | 0 | 0 |

[Raw timings](audit/frames17.csv) are in microseconds. The first frame column repeats the stopwatch reading at Flutter's endOfFrame for each trial. It was 19.33 ms on first open and 32.75 ms at the warm median. This measures time to finish framework work, including waiting for scheduling. Presentation happens later. There was one slow first-open raster frame. Warm build and raster costs alone do not explain all of the perceived delay. Record pointer dispatch, process scheduling and presentation on physical Windows hardware before changing the motion duration. These data cannot establish sustained 60 or 120 FPS.

Run from PowerShell in a disposable Windows checkout with Flutter 3.38.10. The benchmark exits on its own after about 30 seconds. Rebuild with the default entry point before packaging.

```powershell
flutter build windows --release --target benchmark/menu.dart
$env:MENU_TIMINGS = Join-Path $env:TEMP "menu-frames.csv"
Start-Process .\build\windows\x64\runner\Release\metrolist_flutter.exe -Wait
```

## Phase 3 menu timings on Windows

In 14.2.19 the menu starts at full opacity and scales from the pointer for 150 ms. The larger grouped menu includes descriptions. The widget tests count builds of its surface and tiles during the transition. Flutter can still rebuild focus and listener widgets.

The [release benchmark](audit/frames19.csv) recorded three of seven first-open raster frames above 16.67 ms, with a peak of 67.55 ms. For the next eleven openings, median build time was 0.49 ms and median raster time was 3.56 ms. One of 182 raster frames exceeded 16.67 ms, on the second opening, at 23.31 ms. The worst first-open frame was slower than in the 14.2.17 run. This is a single cold sample with different menu contents.

[Removing the shadow and using a hard clip](audit/frames19-flat.csv) still left three slow cold frames and two slow warm frames. We kept the original appearance. Neither run establishes a steady 60 FPS on a physical display.
