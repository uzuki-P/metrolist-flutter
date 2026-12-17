# Phase 14 desktop player

Version `14.2.35+36` addresses the playback and queue gaps in the [Phase 13 audit](PHASE_13.md). The audit describes the earlier build.

## Where to find the changes

- Open the player overflow menu or Now Playing to change speed, pitch and varispeed. The controls share preferences with Sound settings.
- Open the sleep timer from the player menu, Now Playing or the queue. Save a duration as the default without starting it. A running timer can fade, pause at the deadline or wait for the song to finish. The engine maintains the countdown even with the dialog closed.
- Choose Select from a queue row menu. Select additional occurrences, then remove, like, download or add them to a playlist. Remove treats duplicates separately. The other actions use each song once. Escape exits selection. Undo applies to the latest removal while the queue is unlocked.
- Use the player menu to open the original v14 miniplayer or Cast discovery. Cast depends on its setting and is unavailable to session guests. Device pairing is excluded.
- Open Lyrics tools from the lyrics pane for the original desktop lyrics actions. The window follows the current track.
- Choose a name from a track with multiple linked artists. The player bar also shows when the engine is reconnecting.

## Verification

Flutter analysis was clean. All 128 tests passed on both Linux and Windows 11. After the Windows upgrade, the registry reported 14.2.35. SHA-256 hashes matched the staged executable, Flutter application and both Kotlin libraries.

| Windows 11 check | Result |
| --- | --- |
| [Playback](audit/playback35.txt) | 64 checks passed with the packaged engine. The one-minute timer paused playback after 60.094 seconds. Finish-current-song mode switched to end-of-song at the deadline. End-of-song sleep prevented automatic advance. |
| [Collections](audit/collections35.txt) | 116 checks passed with the installed engine, including duplicate removal and restoring queue order with Undo. |
| Installed player | Started and cancelled the [timer](audit/screens/phase14-timer.webp), paused from the [miniplayer](audit/screens/phase14-mini.webp), selected [two queue rows](audit/screens/phase14-queue.webp) with removal locked, and opened [lyrics actions](audit/screens/phase14-lyrics.webp), speed and pitch, the artist picker and Cast discovery. |

## Limits

The VM used a virtual sound card with a silent output. These tests measure playback state and timing. Audible quality and fade volume still need separate verification. The Windows Firewall prompt was cancelled and no Cast receiver was tested. The lyrics actions menu was inspected without saving edits. Forced network recovery, a signed-in backup and physical Windows hardware remain untested in this phase. See the [roadmap](ROADMAP.md) for exclusions and the [audit](PHASE_13.md) for remaining interactions outside the player.
