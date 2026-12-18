# Windows verification for 14.2.42+43

Tested on Fri, 18 Dec 2026 in the Windows 11 Pro KVM guest. QEMU discarded audio output. Playback checks used muted, signed-out profiles. No personal backup was used.

## Phase 20. Settings and lyrics

- [Storage](audit/screens/phase20-storage.webp) shows downloads, cache usage and limits, the download folder and blocked artists and songs. Clear, lower-limit and unblock-all actions ask for confirmation where data would be lost.
- [Lyrics translation](audit/screens/phase20-translation.webp) includes provider, activation, target and skipped languages, supported modes, DeepL formality, translation visibility and romanization. The Flutter player can show secondary lyric lines and request manual translation. Provider credentials, prompts, models and endpoints stay in Advanced settings.
- The Flutter account menu no longer offers Integrations. The Flutter song menu omits room suggestions. The original engine still contains optional integrations.
- [24 backup and settings checks](audit/archive42.txt) covered a signed-out backup, replacement of another library, rejection of damaged input, storage changes and restored settings. The harness also checked that the preference response omitted translation secrets.

## Phase 21. Desktop parity

The [v14 storage window](audit/screens/phase20-native-storage.webp) and Flutter showed the same usage on the test profile. Flutter uses grouped rows with limits beside usage. The original adds a total and bars. Flutter groups blocked lists with storage and omits the video cache. These captures compare the original window on 14.2.40 with the Flutter pages on 14.2.41. The final change after those captures kept the floating window alive during pauses.

Selecting **Use song artwork** copies a local image or supported HTTPS thumbnail from a playlist song. Remote images must come from the allowed YouTube or Google image hosts, without redirects, up to 8 MB. Row swipes stop while an editable playlist is unlocked for reordering.

The [129 collection checks](audit/collections42.txt) include a 205-event history fixture, queue locks, album saves, artist blocking, local cover removal and copying remote artwork. Widget tests also exercise cover selection, swipe direction and remove behavior. An earlier candidate received empty online suggestions. The final run returned suggestions and completed.

## Phase 22. Playback and recovery

The initial replacement-seek test exposed a lost retry. Sending a second seek to the blocked decoder could also leave playback at zero for over 200 seconds. The adapter now keeps the latest target during the connectivity check. It verifies the playback command, track and queue entry before retrying. See [reproduction commands](NETWORK_RECOVERY.md).

| Windows scenario | Result |
| --- | --- |
| [45-second interruption](audit/resume42.txt) | 17 checks. Playback resumed at the requested part of the original track. |
| [Replace seek after 8 seconds offline](audit/seek42.txt) | 17 checks. The target changed from two thirds to one third. After reconnection the first sample was 1,298,114 ms against a target of 1,295,893 ms. |
| [Pause while offline](audit/pause42.txt) | 15 checks. Playback stayed paused for 15 seconds after reconnection. |
| [Offline start](audit/network42.txt) | 40 checks. Three routes used the downloaded file. An uncached stream started without user input after reconnection. |

No test firewall rules remained. Earlier runs where buffering masked the interruption were excluded. In the final replacement test the player stayed near 45 seconds while blocked, far short of the new target.

The floating lyrics host now keeps observing playback while hidden. On the installed build, the overlay appeared on Play, hid during a [five-second pause](audit/screens/phase22-paused.webp) and [returned on resume](audit/screens/phase22-resumed.webp). That test exercised window visibility with the no-synced-lyrics placeholder.

### Sustained playback

The [extended run](audit/extended42.txt) passed 97 checks covering timers, transport, synced lyrics, queue changes, downloads and repeat. Its five-minute repeat segment recorded 310,876 ms of playback in 310,881 ms.

The separate [two-hour run](audit/soak42.txt) passed 38 checks. It repeated a downloaded track in a disposable engine copy. The playback clock advanced 7,205,036 ms in 7,210,661 ms of wall time with no stall longer than five seconds. The harness sampled the engine process 722 times at approximately ten-second intervals. Private memory ranged from 209 to 218 MiB and ended at 214 MiB. Working set ranged from 78 to 212 MiB. The harness labels these values MB but divides by 1,048,576. These values exclude the Flutter UI. Other builds ran concurrently on the VM, so working set changes cannot establish a performance improvement.

To repeat on a silent Windows VM, run `scripts\check-playback.ps1 -SilentVm -SoakMinutes 120 -Engine C:\test\backend\Metrolist.exe`. This checks downloaded playback. The outage checks above exercise streaming separately.

## Build checks

Flutter 3.38.10 passed 177 tests on Windows and 177 on Linux. Static analysis was clean. The engine compiled with Java 25. The Windows runner was built in the VM, then bundled with the Windows runtime and rebuilt JVM classes using the local NSIS packaging workflow. The per-user upgrade reported 14.2.42. SHA-256 matched the staged runner, Flutter app and both engine JARs.

Unsigned installer SHA-256 is `a1e8d1a8282e8229b162aa9458a11c760af6c43f775c6ef47a4798840740b938`.

## Limits

These checks do not establish physical audio quality, hardware frame timings, network adapter switching, signed-in sync, private backup compatibility, live third-party translation or pixel parity across every window. The [roadmap](ROADMAP.md) lists excluded features.
