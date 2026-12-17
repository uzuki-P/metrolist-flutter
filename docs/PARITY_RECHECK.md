# Rechecking phases 1 to 5 in 14.2.27 through 14.2.29

The older phase reports record what was available in each build. English is the only interface language. Podcasts and device pairing remain excluded.

## Changes since 14.2.26

- First launch uses the v14 wizard. The empty player stays hidden until a track is available. The Home continuation uses the current feed and supports retry.
- Playlist moves require an explicit unlock. The engine checks the lock again before changing stored order. The original mapping ID distinguishes the order songs were added from their current position. Sorting, filtering and selection prevent drag reordering.
- The detail view offers album and playlist sorting, including track number, year and listening time where available. Swipes can queue songs or remove a specific playlist occurrence according to preferences.
- The remote editor verifies edit access, refetches unfiltered membership and checks the account, stored mappings and occurrence IDs before caching. Recommendations require a remote playlist and respect the preference to hide them.
- Song details include additional metadata. Refetch can replace custom metadata. Selected lyric lines open the original image export dialog. The video window reports visibility before requesting the video resource.

## Verification

Flutter analysis passed. The initial 99 tests passed on Linux and Windows 11. A Windows release runner with synthetic playback events sent seeks for 0 and 4 seconds. Right-clicking the second line and clicking the third sent the two lines in order with the expected track ID when Share was pressed.

### Windows 11, 14.2.27

The installer upgraded 14.2.26 in place. The per-user registry entry and SHA-256 hashes of the installed runner, Flutter app.so, shared JAR and desktop JAR matched the local build. The engine passed 114 assertions in a signed-out portable profile. The checks include history and statistics, playlist covers and descriptions, lock enforcement, stable insertion keys, queue order and duplicate removal.

I opened the [original wizard](audit/screens/qa27welcome.webp) on a separate clean profile, declined diagnostics and used the [Windows restore picker](audit/screens/qa27restore.webp) to load a previous disposable desktop backup. The app restarted. Setup was marked complete and both app layout and floating search matched the archive. This test did not involve a signed-in account or validate every backup entry.

On the installed eight-song profile, [unlocking](audit/screens/qa27unlock.webp) exposed the drag handles. Relocking restored the [sort choices](audit/screens/qa27sort.webp). I tried Date added and then returned to playlist order. Right-clicking a [timed line](audit/screens/qa27sel.webp) opened selection. Share opened the [original artwork editor](audit/screens/qa27image.webp). Saving produced a readable 2160 by 2160 PNG.

Playback showed the [missing audio output warning](audit/screens/qa27return.webp). Windows had no audio endpoint. The video viewer opened but remained on Loading for over 45 seconds. This led to a delayed Retry action in 14.2.28. The wizard also still described a language picker, so 14.2.28 describes only the lyric options on that page.

### Windows 11, 14.2.28

All 101 Flutter tests passed on Linux and Windows. Two new tests cover suggestion actions and the remote editor's permission and error states. The engine again passed all 114 assertions. Windows reported 14.2.28 after the upgrade. The runner, app.so and both installed JARs matched the release files.

On a fresh profile I declined crash reporting, checked the [corrected Lyrics page](audit/screens/qa28lyrics.webp), and finished setup without signing in. Home initially returned no shelves. F5 [loaded the feed](audit/screens/qa28refresh.webp). I closed the app and relaunched the same profile. [Home loaded](audit/screens/qa28restart.webp) with no setup window. The profile recorded onboarding completion.

The installed video viewer showed a progress indicator followed by [Retry](audit/screens/qa28retry.webp) after 20 seconds. Clicking Retry created a new viewer and restarted loading. No decoded frames were observed.

### Windows 11, 14.2.29+30

This local installer uses the verified 14.2.28 engine. Flutter now retries a completely empty default Home response twice, after two and four seconds. After that the user can retry manually. Changing routes or disposing the controller cancels the timer. A response with chips, a continuation or content does not trigger these retries.

Static analysis was clean. All 103 Flutter tests passed on Linux and Windows, including the retry limit and cancellation cases.

On a new Windows profile [Home populated](audit/screens/qa29home.webp) during onboarding without F5. That shows the user-visible result. The controlled Flutter tests cover the retry count because a populated feed alone cannot tell whether the timer ran.

The unsigned installer upgraded 14.2.28 to 14.2.29. The uninstall entry reported 14.2.29. The hashes of the four installed files matched the local release. The installer SHA-256 is `d4ed3be79a6e715f30ed3cfa43ba759a9d2d4d7f749db6f8b6eb0fe8da58c7d3`.

The upgraded profile opened its [eight-song playlist](audit/screens/qa29installed.webp) without repeating setup. The [song menu](audit/screens/qa29menu.webp) appeared and dismissed on all 12 attempts using scripts/measure-menu.ps1 at (620, 232). The [raw samples](audit/flutter29.csv) measured 121.81 ms to the first visible change on the cold trial, with an 11-trial warm median of 95.29 ms and range of 46.80 to 124.02 ms. Gaps between captures reached 78.14 ms. This measures time until the probe observes a change. It cannot isolate rendering time or demonstrate a speedup. Menu latency remains open.

## Verification limits

No authenticated changes were made. Remote edits, account synchronization, uploads and external integrations still need signed-in checks. The guest had no audio endpoint. Hearing audio, checking synchronization during sustained playback and verifying video decoding remain open. The guest's screen captures cannot certify frame pacing on a physical display.
