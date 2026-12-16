# Phase 5. Player, queue, lyrics and desktop input

The Flutter client is 14.2.24+25. It uses the same Kotlin adapter as the first Phase 5 Windows build, 14.2.22. The two subsequent UI builds adjusted compact layout, menu labels and video window focus.

## Player and desktop

- T expands or collapses Now Playing. Q and L switch between the queue and lyrics. Wide windows put the active pane beside the player. In a compact window, the pane takes the artwork space so several rows remain visible above the controls.
- F uses the monitor containing the Windows app and restores the previous window placement on exit. Escape dismisses a selection or open pane before leaving fullscreen and then Now Playing. Mouse Back also dismisses open panes.
- C changes the saved artwork lyric setting. V requests the Kotlin video viewer when video is enabled. The viewer hosts the v14 video overlay in a separate window to avoid transferring decoded frames through the text protocol.
- Ctrl+/ and Ctrl+backquote toggle [shortcut help](audit/screens/qa22help.webp). Use Space, M and F5 for playback, mute and refresh. The former Flutter-only Ctrl+P, Ctrl+M and Ctrl+R bindings were removed. Both digit rows seek by tenths.
- Right-click the song or artwork for actions. Artist and album links need IDs from the provider. Queue downloads use occurrence keys so they cannot accidentally download a row from the underlying page.

## Queue and lyrics

The compact page, side pane and expanded player use the same queue controls. Unlock to drag, remove or clear. With a row focused, Alt+Up and Alt+Down move one position. Alt+Home and Alt+End move to either end. Saving creates an ordered local playlist in one transaction. It remains available while locked. Clearing requires confirmation.

Right-click or long-press a line to select it. Click additional lines to select up to five. Ctrl+C copies in song order. Escape clears the selection. Manual scrolling pauses tracking until resumed. A timed line seeks when click-to-seek is enabled. Otherwise clicking selects it.

## Verification

The [Windows engine test](../scripts/check-collections.ps1) launches a fresh, signed-out portable profile. It needs internet access and a closed app. It exercises the previous collection scenarios, queues an artist mix, checks locked edits, moves and removes entries, requests lyrics in Now Playing without an open drawer, saves and reopens the queue, and clears it.

The [performance regression test](../test/playback_performance_test.dart) checks that a lyric transition updates the expanded lyric list without rebuilding Now Playing. It also exercises 240 simulated clock updates with a library and lyric sheet. This tests rebuild scope. It does not measure display frame pacing.

## Windows desktop evidence

The 14.2.22 release runner was fed fixed playback events to check [artwork captions](audit/screens/qa22caption.webp), [active lyrics](audit/screens/qa22lyrics.webp), [two selected lines](audit/screens/qa22select.webp), [copy feedback](audit/screens/qa22copy.webp), [fullscreen](audit/screens/qa22full.webp) and [window restoration](audit/screens/qa22restore.webp). Clicking the seventh sample line emitted `seek 24000`. The first compact layout exposed only one queue row at 510 by 730, and long primary labels were truncated. Those findings led to the 14.2.23 layout change.

The installed client loaded a real album, artwork, timed lyrics and recommendations using a separate test profile. Windows Audio and Audio Endpoint Builder were running, but Windows reported no audio endpoint. QEMU reported no default audio driver when asked to attach a temporary USB audio device. Audible output, continuous real-time synchronization, video decoding and smoothness on physical hardware remain unverified.

## Final release checks

Static analysis passed. All 72 Flutter tests passed on Windows 11 and Linux. The Linux runner also passed a GTK C++ syntax check. The Windows playback fixture recorded zero shell, library, track-list and docked-player rebuilds over 240 updates. The lyric list rebuilt 59 times. The Windows engine completed all 80 assertions, including distinct keys for two copies of a song, both copies saved in order and removal of only the selected copy.

On 14.2.24 the [compact queue](audit/screens/qa24compactq.webp) and [lyrics](audit/screens/qa24compactl.webp) replaced the artwork at 510 by 730. The [queue menu](audit/screens/qa24menu.webp) showed every primary label. Move up on entry 7 emitted `move 7 6`. [Manual scrolling](audit/screens/qa24manual.webp) paused tracking and [Auto-scroll](audit/screens/qa24resume.webp) returned to the active line. Switching to [fullscreen](audit/screens/qa24wide.webp) restored the split layout. The [save dialog](audit/screens/qa24saveinput.webp) sent the two-word name intact, and [clear](audit/screens/qa24clear.webp) sent its command after confirmation. These desktop checks used the release runner with controlled input. The separate engine test checked mutations against the database.

The per-user installer upgraded the guest from 14.2.22 to 14.2.24. The registry version matched, and SHA-256 hashes for the installed runner, Flutter app.so and desktop engine JAR matched the tested files. The installed version restored the [eight-track queue](audit/screens/qa24realq.webp). Saving it while locked gave [success feedback](audit/screens/qa24rsave.webp). Opening the [new local playlist](audit/screens/qa24playlist.webp) showed eight songs and the same total duration of 28:42. V opened the video window in front of Flutter and Escape dismissed it. The viewer stayed on its loading screen during this check.
