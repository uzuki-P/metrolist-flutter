# Phase 4 library and media actions

Flutter 14.2.21+22, Wed, 16 Dec 2026. The tests use Windows 11 Pro on KVM and the same v14 Kotlin engine as the desktop client.

## What changed

- The song menu opens before the engine returns state. It enables pinning, library membership, dislike, artist blocking and metadata editing after the response. Dislike and blocking offer Undo. Edit supports resetting local title and artist changes.
- Library All combines playlists, saved albums and artists. Tracks now uses the v14 library query. Playing a song or adding it to a playlist alone does not make it a saved track. The layout preference is shared across tabs and sort settings are stored per tab and playlist ID.
- My Top 100 uses the desktop listening history. Cached uses the engine's cache index. Uploaded uses stored tracks and requests a refresh when signed in. Quick settings controls the visibility of these three lists.
- Albums have a favorite toggle, artist links, and a version picker when the service supplies alternatives. Artists have a subscription toggle, Mix and About when a description is available.
- The playlist editor accepts JPEG and PNG covers, copies the selected image into the portable profile and handles cover and description changes in one request. Covers are local. Removing a cover preserves remote artwork.
- Search includes up to six media recommendations with artwork below text suggestions. Keyboard selection spans both groups. A suggested song can play by ID before a results page exists.

## Windows checks

Static analysis passed. All 52 Flutter tests passed on both Linux and Windows. The tests cover narrow headers, album links and versions, artist controls, scoped playlist filtering, grid and list sorting, saved sort preferences, cover commands, asynchronous menu state, Undo, metadata and suggestion navigation.

The [Windows engine check](../scripts/check-collections.ps1) runs against the installed backend by default. Close the player first and run it on an interactive Windows desktop. It creates a fresh signed-out profile under the temporary directory, checks the initial session, and leaves its log there. It requires internet access and starts an artist Mix at the end. Search results and available alternative versions can change.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check-collections.ps1
```

The staged Windows engine returned five media recommendations for Ed Sheeran. The run verified pin and unpin, dislike and undo, artist block and unblock, adding and removing a library song, title and artist changes and reset, subscription changes, album credits and favorites, playlist cover replacement and removal, all three automatic routes and a nonempty artist Mix queue. The album service returned one alternate release.

## Interactive checks

On 14.2.20, [search recommendations](audit/screens/qa20search.webp) opened the artist page. Subscribe changed to Subscribed, and About opened a scrollable description. Opening the latest release, favoriting it and opening [artist credits](audit/screens/qa20credits.webp) showed both artists. The [song menu](audit/screens/qa20menu.webp) added a track to the library. Reopening the menu offered Remove from library. Editing the title changed the displayed track.

The native Windows file picker selected a PNG for a new [test playlist](audit/screens/qa20saved.webp). The [All grid](audit/screens/qa20grid.webp) displayed that cover, the favorite album and the subscribed artist alongside the automatic playlists. These checks used a separate local profile.

The original artist screen uses the English label “Latest release”. The first Windows pass exposed the internal key in its place. Version 14.2.21 fixes the label and retains the tested 14.2.20 Kotlin engine.

Windows reported 14.2.21 after upgrading the installed 14.2.20 build. After restarting with the same test profile, the [playlist cover and Title sort](audit/screens/qa21persist.webp), grid layout, edited track title and subscription persisted. The [artist page](audit/screens/qa21artist.webp) showed the corrected heading.

## Limits

The Windows checks used a signed-out session. Remote account synchronization, upload refresh with an actual account and remote playlist editing remain unverified. The test profile had no existing listening history, cached audio or uploads, so the three automatic pages were checked in their empty state. Menu state now arrives asynchronously. The earlier timing measurements do not establish frame pacing for this release.
