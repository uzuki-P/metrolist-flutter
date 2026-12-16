# Phase 3 desktop interactions

Flutter 14.2.19+20, Wed, 16 Dec 2026. The [original inventory](V14_INTERACTIONS.md) records the gaps before this pass.

## Changes

- Shelf headings use their own destinations or play and shuffle actions. Collection menus cover albums, artists, playlists, browse cards and automatic playlists. They expose actions backed by available metadata and the engine.
- Ctrl+F and Ctrl+K open search. The field combines recent searches with live text suggestions after a 300 ms pause. Arrow keys navigate or complete a query. Escape dismisses suggestions before leaving the page. Search filters use rows and support continuation when supplied by the service.
- Playlists support sorting by playlist order, title, artist, album and duration. Selection works with long press, Shift-click or the selection button. Playback and queue commands carry the displayed order. Drag handles require original order, no filter and no selection.
- The playlist editor saves the name and description and offers song search. Batch removal checks the original mapping IDs before changing the playlist. Batch additions run in order and can stop after a partial success.
- Right-click menus use grouped actions, keyboard traversal and a cursor-based scale animation. See [Windows performance](PLAYBACK_PERFORMANCE.md) for the frame timings and limitations.

## Verification

Static analysis passed. All 35 Flutter tests passed on Linux and Windows 11. The Windows installer upgraded 14.2.18 to 14.2.19 and the uninstall registry entry reported the new version.

A test client in a fresh portable profile on the interactive Windows desktop exercised the packaged Kotlin code. It requested suggestions, searched for Ed Sheeran, loaded another page and added rows 2, 0 and 1 to a new local playlist. Reloading confirmed the selected order. The test edited the name and description, checked the saved description, searched for Queen, inserted one result and verified four songs. It removed rows 2 and 0, verified the two survivors and queued them in reverse order.

In the installed app, Ctrl+F showed [history and live suggestions](audit/screens/fl19Suggestions.webp). Selecting Mellow Pop opened results with the Mellow Pop Classics playlist. The 49-song page supported [sorting by title and selecting two songs](audit/screens/fl19Selected.webp). Escape left selection mode. Filtering matched Passenger. Back returned to the results, where the Songs filter displayed vertical rows. The [Speed dial heading](audit/screens/fl19Shelf.webp) opened the list without starting playback.

In the isolated profile, creating a playlist, editing its description, [searching for Passenger](audit/screens/fl19Picker.webp) and adding Let Her Go produced [one track with artwork](audit/screens/fl19Local.webp). Remove from playlist returned the count to zero. The [right-click menu](audit/screens/flutter19.webp) appeared and dismissed in all 12 measurements.

## Remaining differences

- Search recommendations with artwork, persistent sort preferences, additional sort fields and custom playlist covers remain open.
- Song pinning, dislike, blocking, library membership and metadata edits still need engine support in this client. Album saving, artist subscription and mixes remain incomplete.
- Library All, additional automatic playlists, history editing, detailed statistics charts and Wrapped remain open. Some advanced settings still use the original desktop windows.
- Authenticated remote edits, integrations, physical display frame pacing and a complete settings regression pass were outside these checks. English only, no podcasts and no device pairing remain the approved scope.
