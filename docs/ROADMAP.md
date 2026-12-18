# Flutter desktop roadmap

See [Phase 6 history, statistics and settings](PHASE_6.md), [Phase 7 performance results](PHASE_7.md) and [feature parity](FEATURE_PARITY.md) for current behavior and the Windows checklist.

See [Phase 8](PHASE_8.md) and [Phases 9 through 12](PHASES_9_12.md) for earlier Windows checks. [Phase 13](PHASE_13.md) records the desktop audit before the [Phase 14 player changes](PHASE_14.md).

See [Phases 15 through 19](PHASES_15_19.md) for the 14.2.37 feature list, Windows results and limitations.

See [Phases 20 through 22](PHASES_20_22.md) for storage, lyrics translation, playlist editing and Windows playback checks.

See [translation and storage](TRANSLATION_AND_STORAGE.md) for the 14.2.45 Windows checks.

See the [Home comparison](audit/home46/README.md) for 14.2.47 Windows images and pixel differences.

See the [Windows screen comparison](audit/screens49/README.md) for 14.2.49 captures, differences and remaining checks.

## Remaining checks

1. Check session recovery using an original signed-in backup in an isolated profile. Keep the archive off the repository. Use a disposable remote playlist with edit permission.
2. Compare the remaining advanced controls and dialogs against v14. Check settings changes in both windows and across restarts.
3. Repeat playback, menu and animation checks on physical Windows hardware. Include a multi-hour playback run.
4. Extend the [Windows recovery checks](NETWORK_RECOVERY.md) to outages beyond the retry window and physical network changes.

## Scope

Defer video playback and interactive account login. Use an original Metrolist backup for account restoration. Exclude Cast, Listen Together, Last.fm and other scrobblers, Discord integration, upload management, additional interface languages, podcasts, device pairing, equalizer, font management and font installation. Existing controls may still be available.
