# Windows verification for 14.2.34

The goal was to move advanced desktop settings into Flutter, restore a v14 archive, reduce animation work and verify the installed Windows app. The local installer uses the 14.2.32 engine. The final Flutter build includes the settings entry point and rendering changes.

## Phase 9. Settings

Open Settings with Ctrl+, or from the account menu. Search for a section, then change its controls. The engine publishes a snapshot of the shared preferences. Flutter sends only the chosen value and displays the state returned by the engine.

- Audio and transitions covers quality, speed, pitch, varispeed, normalization, loudness, silence and crossfade.
- Queue behavior covers persistence, resume, duplicates, paused track changes, playback errors and shuffle.
- Content and privacy covers explicit, short and video filters, listening history and automatic downloads.
- Lyrics providers controls order and availability. Turning off every provider preserves v14's empty selection. Lyric timing and window includes the global offset, word timing, captions and floating window controls.
- Layout and library uses the Canvas and Stage names from v14.

Advanced settings still opens the original v14 window for tasks such as font installation, cache management, blocked lists and translation configuration. The [preference inventory](audit/settings.csv) records source references. A reference alone does not prove a setting has the intended effect.

## Phase 10. Backup restoration

Run the [archive check](../scripts/check-archive.ps1) from an interactive Windows PowerShell session with the app closed. It creates two fresh portable profiles and uses the original desktop backup manager in the pinned v14 engine.

The source profile saves a playlist and settings to a filename containing a space. The destination creates a different playlist, rejects a corrupt archive and refuses to import an account from the signed-out archive. Full restore restarts the engine. The restarted profile must contain only the source playlist and recover Stage layout, audio quality, global lyric offset and provider choices.

This checks the v14 desktop format with a generated archive. It does not prove that an existing signed-in session is valid, or that the restored account can edit a remote playlist. Downloaded files, caches and local cover files are outside this archive.

## Phase 11. Rendering

A [shell test](../test/shell_settings_test.dart) checks that opening Settings reuses the app theme and changing density still updates the layout. The controller also skips a synchronous preference write and theme regeneration when the engine changes unrelated settings.

The [first experiment](audit/lyrics-fade.csv) used a separate opacity layer for fading text and kept the layout stable. A widget test confirmed fewer text rebuilds. In five alternating Windows release pairs, median build time rose from 1.19 to 1.91 ms and raster time rose from 1.95 to 2.51 ms. All five pairs regressed on both measures. I discarded that change.

The [second experiment](audit/lyrics34.csv) groups eight lines in each repaint boundary. The original fade remains intact. The [transition test](../test/lyrics_interaction_test.dart) advances between groups, checks opacity during the fade and seeks back across the boundary.

The table gives the median of five process medians and their ranges in milliseconds. The runner alternated baseline and candidate on the same Windows 11 VM. Each run excludes the first transition. Build time fell in every pair. Raster and first-frame measurements overlapped. This does not establish smoother presentation or sustained 60 FPS.

| Metric | Original | Grouped lines |
| --- | --- | --- |
| Frame build | 1.21 (1.18 to 1.25) | 1.03 (0.93 to 1.06) |
| Raster | 1.92 (1.82 to 2.00) | 1.94 (1.79 to 1.97) |
| First raster after index change | 26.47 (17.00 to 34.98) | 26.45 (23.66 to 35.32) |

Build [the lyrics benchmark](../benchmark/lyrics.dart) with the original widgets from 87dccad and again with the updated widgets. Use the same Flutter SDK and the same benchmark for both builds. Run each command from the project root in Windows PowerShell, saving each release folder separately.

```powershell
flutter build windows --release -t benchmark/lyrics.dart
.\benchmark\compare-menu.ps1 -Baseline base -Candidate new -OutputDirectory results
```

The runner checks foreground focus. Each bundle moves through 12 lines at 700 ms intervals. The benchmark records Flutter build and raster times. These omit Windows composition and display latency.

## Phase 12. Regression checks

Flutter analysis passed. All 111 Flutter tests passed on Windows and Linux. The [17 archive checks](audit/archive32.txt) and [114 collection checks](audit/collections32.txt) passed in separate disposable Windows profiles. The latter used the 206-listen history fixture. The first online run failed when the VM container lost its network interface. Restoring the VM network and rerunning from a fresh profile recovered search and suggestions.

To repeat the checks, close Metrolist and run the following in an interactive Windows PowerShell session. The last command starts real playback. Use it only after verifying the [silent VM audio route](PHASE_8.md).

```powershell
flutter test
python scripts/history-fixture.py history.db
.\scripts\check-archive.ps1
.\scripts\check-collections.ps1 -HistoryFixture .\history.db
.\scripts\check-playback.ps1 -SilentVm
```

The [47 playback checks](audit/playback32.txt) passed with QEMU's silent audio backend. The engine clock advanced 60,451 ms over 60,452 ms of elapsed time. This is a single continuity check. The harness saw 95 timed lines and four consecutive active indices after seeking. Repeat one and automatic advance with repeat off both passed.


### Windows desktop and installer

On a disposable profile, searching for [Varispeed](audit/screens/phase9-sound.webp) and enabling it hid the independent pitch control. In [Lyrics providers](audit/screens/phase9-providers.webp), moving LRCLIB up and enabling it put it first. [Account and backup](audit/screens/phase10-archive.webp) showed separate library and account operations. Advanced settings opened the v14 window.

The unsigned x64 installer upgraded the VM installation to 14.2.34. The Windows uninstall registry entry reported that version. SHA-256 hashes matched the staged runner, Flutter app.so, desktop engine JAR and shared JAR. The local installer SHA-256 was `b492d94c38d3eba36efc98666f247597a7c0895e4c0368001b503f80d68cdc78`.

See the [decision log](audit/phases9-12.tsv) and [remaining checks](ROADMAP.md).

The installed app opened the signed-out profile. I changed audio quality from Automatic to High in Flutter and verified [High in Advanced settings](audit/screens/phase9-shared.webp). I selected Auto there and verified [Automatic back in Flutter](audit/screens/phase9-return.webp).

The profile had no custom playlist. I ran [12 menu trials](audit/menu34.csv) on a stationary song search result instead. All 12 right-clicks opened a popup and Escape returned to the previous screen. The capture gaps make these samples unsuitable for comparing input latency across versions.

The run did not check the floating window after a long pause, every advanced control, or the effect of each preference during playback.
