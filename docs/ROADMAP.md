# Flutter desktop roadmap

See [Phase 6 history, statistics and settings](PHASE_6.md), [Phase 7 performance results](PHASE_7.md) and [feature parity](FEATURE_PARITY.md) for current behavior and the Windows checklist.

1. Verify playback and timed lyrics on the [silent Windows VM](PHASE_8.md).
2. Move advanced settings into Flutter while retaining the shared v14 preference store. Check that changes in either interface reach the other.
3. Restore an original Metrolist backup in an isolated profile. Verify session restoration and online playlist edits with the restored session.
4. Repeat the [Windows measurements](WINDOWS_MENU.md) on physical hardware. Trace first-open raster work and input-to-presentation delay.
5. Recheck desktop interactions against v14 and run the Windows regression suite.

## Scope

Defer video playback and interactive account login. Use an original Metrolist backup for account restoration. Exclude Last.fm and other scrobblers, Discord integration, upload management, additional interface languages, podcasts, and device pairing. Existing controls may still be available.
