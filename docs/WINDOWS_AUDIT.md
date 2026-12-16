# Windows parity audit

Tested on Wed, 16 Dec 2026 in the Windows 11 Pro KVM guest. The original was Metrolist 14.1.0. The baseline client was Flutter 14.2.16, commit `9f23e91`. Both used the same guest, separate empty portable profiles, English, default light appearance, no account, and approximately 1080 by 720 windows. The catalog is live and the order of recommendations varied. Timings and fixtures are in [the performance report](PLAYBACK_PERFORMANCE.md).

## Windows observations

Links open actual guest captures. Use the [detailed action matrix](V14_INTERACTIONS.md) for per-action evidence, including untested source findings. A screenshot establishes a visible state only.

| Surface | Original | Flutter baseline | Observed difference |
|---|---|---|---|
| First launch | [Welcome](audit/screens/origHome.webp), [diagnostics](audit/screens/origPrivacy.webp), [region and lyrics](audit/screens/origSetup3.webp), [casting](audit/screens/origSetup4.webp), [account and restore](audit/screens/origSetup5.webp) | [Direct to Home](audit/screens/flFeed.webp) | Flutter bypassed setup. I declined optional reporting on v14. Verify the Flutter consent defaults separately. An English interface does not remove the need for region, lyrics or restore choices. |
| Home | [Original](audit/screens/origFeed.webp) | [Flutter](audit/screens/flFeed.webp) | The empty player consumes vertical space in Flutter. v14 shows larger tiles, square grouped artwork and a different shelf header. |
| Mellow Pop Classics | [Original](audit/screens/origPlaylist.webp) | [Flutter](audit/screens/flPlaylist.webp) | Same 49 songs and first track. Original groups the description with metadata, has ordering controls and a search trigger, and places Shuffle first. Flutter shows a permanent search field, fewer rows and no description. |
| Thinking Out Loud, secondary click | [Original](audit/screens/original16.webp) | [Flutter](audit/screens/flutter16.webp) | Original offers Share, separate Like and Play rows, descriptions for queue actions, pin, library, dislike and block. Flutter uses compact header buttons and Copy link. Both open at the cursor and adjust to fit. Escape returned the sampled region to baseline on all 12 trials per client. |
| Ctrl+F | [Original](audit/screens/origSearch.webp) | [Flutter](audit/screens/flSearch.webp) | Original focused global search. Flutter required Ctrl+K. |
| Typing “mellow pop” | [Original](audit/screens/origSuggest.webp) | [Flutter](audit/screens/flSuggest.webp) | Original showed live suggestions and recommendations. Flutter filtered playlist rows while the playlist field stayed empty. |
| Enter | [Original](audit/screens/origResults.webp) | [Flutter](audit/screens/flResults.webp) | Original has a ranked result with Play and Save. Flutter has carousels. Both exposed podcast filters despite the Flutter exclusion. |
| Library | [Original](audit/screens/origLibrary.webp) | [Flutter](audit/screens/flLibrary.webp) | Original has five automatic playlists, local search, date sort and a floating New playlist button. Flutter showed two automatic playlists and name ordering. |
| Empty history | [Original](audit/screens/origHistory.webp) | [Flutter](audit/screens/flHistory.webp) | Original offers refresh and overflow. Flutter shows inline search and sorting. |
| Empty statistics | [Original](audit/screens/origStats.webp) | [Flutter](audit/screens/flStats.webp) | Original offers Wrapped, period mode, Shuffle and category drill-down. Flutter puts four totals first. |
| Account | [Original](audit/screens/origAccount.webp) | [Flutter](audit/screens/flAccount.webp) | Original offers token login and version information. Flutter separates Quick settings and full Settings. |

## Player and desktop controls

Source comparisons below use [the reference revision](https://github.com/uzuki-P/Metrolist/tree/097d9b19962b348c916cba3de6d4ff961cb659dc). Desktop paths start at `desktopApp/src/jvmMain/kotlin/com/metrolist/desktop`. Flutter paths start at `lib/ui`.

| Area | Original and Flutter evidence | Acceptance check still needed |
|---|---|---|
| Playback controls | `ui/components/PlayerMenu.kt` exposes tempo, pitch, equalizer, sleep timer and lyrics actions. `bottom_player.dart` and `now_playing_view.dart` cover transport, volume, seeking and queue controls. The same advanced player menu is absent. | Change speed, pitch and a timer during playback. Confirm the actual audio effect, persistence and timer cancellation. |
| Now Playing | `DesktopPlayerMotion.kt` shares artwork bounds with a 300 ms tween and 200 ms fade. Flutter uses route transitions and its own wide and stacked layouts. | Record expand, collapse, resize and opening lyrics mid-transition at the same window sizes. Check the artwork path and focus after closing. |
| Queue | `QueueSideSheet.kt` covers suggestions, undo and a sleep dialog. Flutter `app_shell.dart` provides queue lock, remove, drag and playback. No equivalent suggestion and undo workflow was found. | Queue duplicate songs, remove the active occurrence, undo and restore after restart. Check lock, selection and radio continuation. |
| Lyrics | `LyricsSideSheet.kt` and `PlayerMenu.kt` expose offset, provider search and editing. Flutter `widgets.dart` implements line emphasis, auto-scroll, manual pause, resume and seek. | Verify offset editing, translation, word timing, missing lyrics, manual scrolling and active-line alignment with a real audio device. |
| Shell | `window/WindowsTaskbarController.kt`, `utils/ComposeTrayManager.kt` and Flutter `windows/runner/flutter_window.cpp` cover native controls. | Earlier testing verified thumbnail commands with a test sink and a simulated queue. Still need audible multi-track playback, Explorer restart and mixed-DPI displays. |
| Account and integrations | `backend/FlutterSettings.kt` hosts the Kotlin overlays. `settings_view.dart` handles session import separately. | Verify a real authenticated session, remote edits, scrobbling and full backup round trip against an isolated account. No account credentials were used in this audit. |

## Input checklist

Compared `input/DesktopShortcuts.kt` and `app_shell.dart` plus `media_menu.dart`. These rows describe bindings. Focus and action results still require interaction tests except where pictured above.

| Binding | Reference behavior and Flutter difference |
|---|---|
| Ctrl+K, Ctrl+F, / | Focus search. Ctrl+F missing in baseline. |
| Ctrl+/, Ctrl+grave | Original shortcuts overlay. Flutter opens the About section for Ctrl+/ and lacks Ctrl+grave. |
| Ctrl+comma, Ctrl+Shift+L, F5 | Settings, logs, refresh. Check that modal focus returns correctly. |
| Escape, mouse Back and Forward | Original unwinds selection, overlays and navigation. Flutter Escape covers some surfaces, with no general mouse history handler found. |
| Space, arrows, M, plus/minus, digits | Transport, seek interval, volume, mute and seek by tenth. Compare text input, focused lists, modifiers and numpad separately. |
| Ctrl+Left/Right, P/N, S/R, T, L/Q | Previous/next, shuffle/repeat, expanded player and drawers. Video fullscreen routing differs. |
| C, V, F | Reference caption, video and fullscreen actions have no matching Flutter bindings. |
| Ctrl+P, Ctrl+M, Ctrl+R | Extra Flutter play/pause, mute and refresh bindings. Retain or remove only after review. |

## Settings inventory

[457 preference declarations](audit/settings.csv) include defaults, platform-specific values and internal state. This is not a count of user-facing settings. Regenerate with `python3 scripts/audit-settings.py` using the pinned local checkout. Source references come from explicit settings accesses. A blank means the scanner did not see that literal in the listed files. Indirect bindings and engine-only effects need manual checks.

Original guest captures cover [appearance](audit/screens/origSettings.webp), [content](audit/screens/origContent.webp), [audio](audit/screens/origAudio.webp) and [lyrics](audit/screens/origLyrics.webp). The engine hosts the original advanced screens, with adaptations in `scripts/settings-host.py`. Check each relevant switch by changing it, observing its effect, reopening both interfaces, restarting, then restoring the profile. Automatic backup destinations, encryption, service credentials, local file access and destructive operations need isolated fixtures.

## Recommended order

1. Correct shelf destinations and missing secondary actions for albums, artists and automatic playlists. Check that a menu never starts playback on the wrong item.
2. Match playlist metadata, sort and selection, then search suggestions, result actions and pagination. Preserve independent local and global search fields.
3. Recheck first-run choices, playback menus, navigation, queue and lyric controls. Verify advanced preferences by effect before replacing any original screen.
4. Run long playback, large-library, network loss, physical audio and authenticated checks. Only non-English interface choices, podcasts and device pairing are excluded.

## Upgrade checks

The guest upgraded from 14.2.16 to 14.2.17 using the bundled installer. Windows reported the new version in the per-user uninstall key. In the isolated profile, Ctrl+F from Home opened search. The [result categories](audit/screens/fl17Results.webp) omitted Podcasts and Episodes. Opening the same [49-track playlist](audit/screens/fl17Playlist.webp) and right-clicking the first song produced [this menu](audit/screens/flutter17.webp).

Filtering the playlist for [Passenger](audit/screens/fl17Local.webp) showed Let Her Go. Ctrl+F moved focus to [global search](audit/screens/fl17Global4.webp) without discarding the local filter. Clearing the local field and entering [an unmatched global query](audit/screens/fl17Global.webp) left all rows visible. After submitting with Enter, Ctrl+F sometimes stopped responding. An automated test reproduced this even with an empty query and no menu interaction. The 14.2.18 shell keeps the shortcut handler above a local focus scope.

The final installer upgraded the same Windows profile to Flutter 14.2.18+19 with the 14.2.17 Kotlin engine. The uninstall key reported 14.2.18. From Home, Ctrl+F, Enter on an empty field and Ctrl+F again allowed a [successful search](audit/screens/fl18Results.webp). The first song opened the [expected menu](audit/screens/flutter18.webp). All 12 Escape dismissals restored the sampled region. Ctrl+F then [accepted input](audit/screens/fl18Focus.webp) without an intervening click. After typing Passenger into the local filter and pressing Enter, Ctrl+F again focused the [independent global field](audit/screens/fl18Local.webp). The Flutter suite passed all 20 tests on both Windows and Linux. These were silent installer upgrades, so the wizard pages were not exercised in this pass.
