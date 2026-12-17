# Windows menu timing in 14.2.30

Flutter finished the first menu layout earlier in all five release comparisons. The first reported raster completion also improved in all five pairs, but its range overlaps the baseline.

## Release comparison

The Windows 11 VM ran the same 1,500 songs and 100 playlists with each build. Both used the same benchmark. The control used the menu from `9acf03e`. Each process opened and dismissed the same menu 12 times. The runner alternated control and candidate for five pairs, checking the foreground window every 100 ms. All 120 trials completed. Each row shows the median and range of five process medians in milliseconds. Each process median uses openings 2 through 12.

| Elapsed from menu request | Control | Candidate |
| --- | ---: | ---: |
| Flutter end of frame | 29.59 (25.50 to 36.84) | 5.45 (4.49 to 5.49) |
| First reported raster finish | 32.93 (28.32 to 40.03) | 29.44 (10.52 to 34.15) |

The control waited a median 24.16 ms before building. On Windows, the candidate asks Flutter for a warm-up frame after pushing the route. This lets Flutter lay out the menu while it waits for the next scheduled frame. Reduced motion keeps the existing path.

Flutter can omit a warm-up frame from the timing callbacks. The first reported frame can therefore be a later animation frame. Neither measurement includes Windows composition or physical display latency. The median number of reported frames per warm opening was seven for both builds.

An earlier trial with higher Windows timer resolution had overlapping ranges and lost two of five pairs. The app leaves timer resolution alone.

[Raw frame timings](audit/menus30.csv) include one row per reported frame. Use the first row of each trial for raster completion. The stopwatch value in `first_frame_us` repeats for every row in a trial.

## Reproduce the comparison

1. Build each bundle with `flutter build windows --release -t benchmark/menu.dart`. Use the same benchmark source for both. Save each Release directory separately.
2. On an interactive Windows desktop, run `benchmark\compare-menu.ps1 -Baseline control -Candidate candidate -OutputDirectory results` with a new output directory.
3. Keep the desktop free of other input. The script reports each process's warm median in microseconds.

## Installed Windows app

Windows reported 14.2.30 after the upgrade. SHA-256 matched the tested executable, Flutter app.so, and both Kotlin JARs. The engine is unchanged from 14.2.29. All 103 Flutter tests passed on Windows and Linux. Static analysis passed.

The [installed song menu](audit/screens/menu30.webp) opened and dismissed on every trial. The desktop probe sent 12 right-clicks per version at (620, 232) on the same eight-song playlist. It checked for a persistent pixel change and a return to the original screen after Escape.

| Version | First click | Median of 11 warm clicks | Warm range |
| --- | ---: | ---: | ---: |
| [14.2.29](audit/flutter29-repeat.csv) | 123.58 ms | 93.03 ms | 61.94 to 108.73 ms |
| [14.2.30](audit/flutter30.csv) | 110.32 ms | 77.53 ms | 50.31 to 110.96 ms |

The observed difference was 15.50 ms. Capture gaps reached 78.96 ms. One desktop series per version cannot establish a visible speedup or sustained 60 fps.
