# Phase 7. Windows interaction performance

## What changed

The song menu paints its controls immediately. When the engine replies, only the groups with song-specific actions update. The menu keeps keyboard traversal across groups and cancels a click if the pointer drags or the list scrolls. The exit animation starts moving as soon as the pane closes.

The seek bar repaints its progress and wave without rebuilding its controls. Synced lyrics update the affected lines and reuse the list while the song, text, style and selection stay the same. Reduced motion disables the animated transitions.

## Release measurements

The [raw frame data](audit/menus25.csv) comes from five alternating pairs of Windows 11 KVM runs of [the menu fixture](../benchmark/menu.dart). Each pair ran the baseline at 18c5a77 first, followed by the candidate. Both used Flutter 3.38.10 in release mode, 1,500 songs and 100 playlists. The fixture exercises the menu without active playback. Later seek bar and lyric changes were checked separately.

Each process opened the menu 12 times. The first open is cold. Each warm number below uses the median of the remaining 11 opens in each run, then the median across runs. Brackets show the range across the five runs. The first frame delay repeats on each frame row of a trial, so count it only once. Process private bytes were sampled ten seconds after launch and exclude the JVM.

| Measurement | 14.2.24 | 14.2.25 candidate |
| --- | ---: | ---: |
| Cold call to Flutter end of frame, ms | 36.1 [28.0, 40.1] | 40.3 [34.6, 46.7] |
| Warm call to Flutter end of frame, ms | 31.9 [29.8, 41.3] | 35.8 [29.0, 42.8] |
| Cold peak raster per run, ms | 68.9 [65.8, 76.6] | 58.8 [51.2, 65.0] |
| Warm median build, ms | 0.65 | 0.63 |
| Warm median raster, ms | 3.79 | 3.72 |
| Warm raster frames above 16.67 ms | 4 of 653 | 1 of 661 |
| Private memory, MiB | 79.1 [77.7, 79.9] | 77.2 [75.7, 78.6] |

The candidate spent less time rasterizing its slowest cold frame in each pair. Every cold run still exceeded the 60 Hz frame budget. Both versions met the 50 ms warm and 100 ms cold median goals for the Flutter callback. The warm ranges overlap and the new median was slower. These samples do not establish faster menu opening.

The callback stops before presentation. The fixture excludes the live engine. A subsequent fix reuses the initial menu card if the engine returns empty state. The table predates that fix. The desktop test below exercises the packaged app.

## Regression tests

All 90 Flutter tests passed on Linux and Windows. Both platforms reported 2,014 widget builds for 240 playback ticks in the library fixture. The synced lyric list updated 59 times. The app shell, library, detail list and bottom player did not rebuild. This counter measures widget builds, not display frames.

The menu tests cover the first frame, an empty engine reply, an asynchronous state update, traversal of newly enabled items, popup placement, keyboard dismissal, nested targets and reduced motion. The lyric tests cover line updates, selection, manual scrolling and motion preferences.

## Installed right-click probe

The [PowerShell probe](../scripts/measure-menu.ps1) right-clicks the first song of an eight-song local playlist on the 1280 by 800 Windows desktop, samples a 160 by 120 pixel region and dismisses the menu with Escape. It checks focus and that the pixels return to baseline between trials.

The [14.2.25 samples](audit/flutter25.csv) showed the first visible change at 109.21 ms cold and 77.29 ms warm (median of 11, range 47.57 to 95.82 ms). The largest pre-detection sample gap was 63.18 ms. The probe can miss earlier changes between captures. Use a physical display and presentation tracing before drawing conclusions about 60 Hz responsiveness.

## Upgrade verification

The Windows installer upgraded 14.2.24 to 14.2.25 and then 14.2.26. The uninstall registry reported 14.2.26. SHA-256 checks matched the executable, Flutter app.so, desktop application JAR and shared JAR against the local release files. The [playlist menu](audit/screens/menu26.webp) opened against the same eight-song profile after the upgrade. The release installer is unsigned.

The [14.2.26 samples](audit/flutter26.csv) measured 125.38 ms cold and 78.53 ms warm (median of 11, range 46.77 to 125.61 ms). All 12 menus appeared and dismissed. Gaps between captures reached 63.41 ms. Visible opening latency remains unresolved on this guest.
