# Windows translation and settings checks

On Fri, 18 Dec 2026, the silent Windows 11 VM ran the [live translation check](audit/translation44.txt) against the 14.2.42 engine bundled unchanged in Flutter 14.2.45+46.

Run `scripts\check-playback.ps1 -SilentVm -Translation` with the player closed on a silent test VM. It uses a fresh signed-out profile and sends the selected track's lyrics to Google Translate. The check reads UTF-8 directly from the engine and records counts without saving lyrics to the report.

The engine confirmed manual activation, Japanese as the target, and Google Translate as the provider. There were no Japanese secondary lines before the request. Afterwards, 44 lines contained kana. Turning off translation visibility left source lyrics available. This checks delivery and visibility, not linguistic accuracy. Other providers and credential-based configurations remain unverified.

### Automatic translation remains open

Run `scripts\check-playback.ps1 -SilentVm -AutomaticTranslation` separately. Two fresh profiles confirmed the automatic setting and loaded source lyrics, but [the check timed out](audit/automatic45.txt) after 120 seconds on both attempts. The language detection pack was present. This does not identify whether selection, translation or publication failed. A [manual repeat](audit/manual45.txt) on the upgraded app also timed out. During that run an independent short request to the same endpoint from Windows returned HTTP 302 to Google's traffic challenge page. This prevents reliable verification and does not establish the cause of the earlier failures. Further provider requests were stopped. The original successful run used the same engine with manual activation, equivalent to **Lyrics tools > Toggle translation**.

## Settings comparison

The [v14 reference](audit/screens/phase20-native-storage.webp) and [previous Flutter page](audit/screens/phase20-storage.webp) showed the same cache sizes. The [updated Flutter page](audit/screens/storage45.webp) sums song, image and animated artwork usage. Downloads use disk capacity separately. The aggregate follows v14's 16 GiB allocation for an unlimited song cache. The [navigation](audit/screens/groups45.webp) now groups related rows under shared headings, including filtered search results. Flutter retains separate limit buttons and blocked lists. Video cache is excluded by design.

Flutter analysis was clean and all 177 tests passed on both Windows and Linux.

Windows reported version 14.2.45 after the upgrade. SHA-256 checks matched the installed runner, Flutter application and both JVM libraries against the staged build. The unsigned installer SHA-256 is `6dab0232bdb8afaeb0dbad03d778a2b2cfacfbb0c04c04e74a067697ca46bd2d`.
