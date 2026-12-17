# Phase 8. Silent Windows playback

The Windows 11 guest ran the installed 14.2.30 baseline and the 14.2.31 upgrade. Both used the same silent device.

## Audio isolation

The local Podman container uses these QEMU arguments in its startup configuration.

```text
-audiodev none,id=silent -device intel-hda -device hda-output,audiodev=silent
```

Windows detected Speakers (High Definition Audio Device) and reported that Windows Audio was running. The host discards the mixed output. The VM has no sound relay to the laptop. Recreating the container can lose this local override. Check the running QEMU arguments and the Windows endpoint before starting a test.

## Installed player

I restored playback from the eight-song test queue and opened the lyrics panel. The [playing screen](audit/screens/phase8-playing.webp) showed the active lyric at 19 seconds. The highlight moved to a later line by 28 seconds. This checks live tracking, without measuring alignment to the singer.

I measured two short QEMU mixer captures at 48 kHz, stereo, 16-bit PCM. Peak absolute amplitude was 18,820 during playback and 1 while paused. The temporary audio file was removed. This comparison verifies decoded output without listening through speakers.

## Repeat the engine checks

Close Metrolist in the isolated guest. Run the following command from Windows PowerShell.

```powershell
.\scripts\check-playback.ps1 -SilentVm
```

The switch confirms that you checked isolation. It does not configure the audio device. The check creates a fresh signed-out portable profile in the Windows temporary directory, mutes the player, and searches online. It logs playback positions in milliseconds. Search results, streams, and timed lyrics depend on external providers. The script reports unavailable lyrics separately.

## Clock fix and Windows verification

The original player treats a Flutter-only desktop as having no visible Compose window. Its cached clock can update as slowly as once per second. One baseline run reported 2,080 ms twice across consecutive one-second samples. The duplicate failed the progress check. The next run passed, so the failure was intermittent.

Version 14.2.31 reads the current playback position on the existing bridge schedule. It leaves the engine's background sampling policy unchanged. The [Windows log](audit/playback31.txt) records 47 passing checks. The engine reported 241 advances in 60.447 seconds and stayed at 65,183 ms while paused. After seeking, the harness calculated four successive active line indices from 95 timed lines. Play next, repeat one, and automatic advancement with repeat off passed.

The installer upgraded Windows to 14.2.31. SHA-256 matched the tested runner, Flutter app.so, shared JAR, and desktop JAR. The [installed player](audit/screens/phase8-upgrade.webp) resumed the saved track. The lyric highlight advanced between 41 and 47 seconds. The mixer peaked at 22,938 while playing and 1 while paused. The temporary capture was removed.

All 103 Flutter tests passed on Windows and Linux. Static analysis passed. The test does not establish physical speaker quality, exact vocal alignment, multi-hour stability, or recovery from a forced network outage.
