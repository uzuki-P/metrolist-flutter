# Phase 13 desktop interaction audit

Flutter `14.2.34+35` at `c12461d` has the core player controls. The largest player gaps are the sleep timer, the separate miniplayer, queue selection and undo, and the lyrics actions menu. Speed and pitch are in Settings. The player has no shortcut to those controls.

This comparison fixes Flutter and its Kotlin bridge at `c12461d`. It excludes concurrent work in the checkout. The v14 reference is the prepared desktop and shared source under `build/backend`. `scripts/prepare` pins `097d9b19962b348c916cba3de6d4ff961cb659dc` and applies local adaptations. The copied Flutter bridge in that directory is not evidence of an original v14 action.

**Implemented** means a reachable handler covers the stated interaction. **Partial** identifies what differs. **Missing** means no corresponding entry point or action was found. **Unknown** needs runtime evidence or further tracing. **Skipped** covers exclusions. No VM, playback session, or live service was used.

| Source key | Directory |
| --- | --- |
| D | `build/backend/desktopApp/src/jvmMain/kotlin/com/metrolist/desktop` |
| C | `D/ui/components` |
| V | `D/ui/screens` |
| S | `build/backend/shared/src/commonMain/kotlin/com/metrolist/shared/ui` |
| F | `lib/ui` |
| B | `backend` |

Flutter routes and commands below pass through `lib/services/backend_ipc.dart` and `B/MyGoPlayer.kt` unless a separate handler is named. The comparisons update [the original interaction audit](V14_INTERACTIONS.md), which describes `9f23e91`.

## Player and windows

The v14 entry points are `C/Player.kt`, `C/PlayerContentComponents.kt`, `C/PlayerMenu.kt`, `C/FullscreenPlayer.kt`, and `C/Miniplayer.kt`. Flutter uses `F/bottom_player.dart`, `F/now_playing_view.dart`, `F/app_shell.dart`, and `F/media_menu.dart`.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Play, pause, previous, next, like, shuffle, cycle repeat | Implemented | The bar and expanded controls dispatch to the corresponding `PlayerState` methods. Narrow layouts move controls into overflow. |
| Seek, preview a drag, mute, adjust volume | Implemented | The bar previews the seek fraction and commits the position. The volume popup accepts slider and wheel input. Keyboard shortcuts include percentage jumps. |
| Open expanded playback, toggle fullscreen, return, toggle queue or lyrics | Implemented | The shell distinguishes the Now Playing route, fullscreen state, and side sheets. Compact sheets can occupy a route. |
| Open album or artist from the current track | Partial | `TrackLink` checks an album ID or one artist ID. The song model lacks a list for choosing among credited artists. |
| Radio, add to playlist, copy a song link, edit metadata, inspect details | Partial | Now Playing opens `showSongContextMenu`. Basic actions exist. Details omit stream format, bitrate, codec, sample rate, and file size. |
| Change tempo and pitch while the player menu is open | Partial | v14 opens a tempo and pitch dialog from `PlayerMenuPanel`. `F/settings_view.dart` exposes speed, linked pitch, and independent pitch. |
| Set a duration, stop after this song, fade out, finish the song, see time left, cancel | Missing | `C/Player.kt` wires `SleepTimerDialog` to `PlayerState`. The pinned bridge has no timer command or snapshot. The queue also lacks the timer entry. |
| Open, resize, or close a separate miniplayer and switch focus mode | Missing | v14 toggles `showMiniplayer`. Flutter's compact bar stays inside the main window. |
| Discover Cast receivers, cast, disconnect | Missing | `C/DesktopCastDialog.kt` calls `startCastDiscovery`, `castTo`, and `disconnectCast`. No equivalent Flutter command was found. Device pairing is excluded. |
| Show reconnecting state and recover from a stream error | Unknown | v14 distinguishes reconnecting in the bar and fullscreen player. The bridge emits a player error. Recovery and status timing need a failing stream. |

## Queue and lyrics

Compare `C/QueueSideSheet.kt` and `S/player/QueueScreen.kt` with `F/queue_panel.dart`. Compare `C/LyricsSideSheet.kt`, `C/PlayerMenu.kt`, and `S/components/lyrics/LyricsView.kt` with `F/widgets.dart`, `F/now_playing_view.dart`, and the bridge's `sheetLines` payload.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Play a queue occurrence, jump to current, reorder, remove, lock edits | Implemented | The panel uses occurrence keys for duplicate tracks. Drag, move commands, Alt with arrows, Home or End, and Delete reach the queue handlers. The bridge checks the lock before mutations. |
| Clear the queue or save it as a new playlist | Implemented | `queueClear` removes the current snapshot's entries. `queueSave` inserts a local playlist and ordered mappings in a transaction. |
| Like, download, or add one queued song to a playlist | Partial | **More actions** opens the song menu. v14 also has direct row events. The Flutter panel has no equivalent of v14's suggested-track removal flag. |
| Select several entries, select all, like, download, add to a playlist, delete selected | Missing | v14 handles `SelectTrack` and the selected-entry events. Flutter long-press opens a menu. Saving the entire queue cannot target selected entries. |
| Undo queue removal | Missing | v14 passes removal results to `showRemovalUndo`. The bridge discards the result of `removeQueueOccurrence`. |
| Follow synced lines, scroll away, resume, seek by line, show captions on artwork | Implemented | `SyncedLyricsList` tracks playback, suspends automatic scrolling, and exposes a resume control. The bridge combines track and global offsets. |
| Select lyrics, keyboard copy, share | Implemented | The list supports selection and copying. `shareLyrics` checks the current track ID before sharing. |
| Search providers by title and artist, choose a result, refetch, edit lyrics, copy all from menu | Missing | v14 uses `LyricsSearchDialogs` and `LyricsActionsMenuCard`. Flutter's provider order and enable switches do not invoke these track actions. |
| Adjust this track's offset, toggle interval gaps and positioning, show timed words | Partial | Settings exposes global timing. The bridge sends line time and text only. The drawer lacks the track offset editor and presentation switches. |
| Floating lyrics | Implemented | `F/settings_view.dart` provides window preferences. The Kotlin bridge launches `FloatingLyricsWindow`. Window placement and always-on-top behavior remain untested. |

## Home, search, and browse

Reference files are `V/HomeScreen.kt`, `S/screens/HomeContent.kt`, `C/FloatingSearchOverlay.kt`, `V/SearchResultsList.kt`, `S/screens/SearchContent.kt`, and `V/BrowseScreen.kt`. Flutter uses `F/home_view.dart`, `F/shelf_actions.dart`, `F/search_overlay.dart`, `F/app_shell.dart`, `B/FlutterSuggestions.kt`, and `B/MyGoBrowse.kt`.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Toggle a Home chip, refresh, retry, load further shelves | Partial | Chip selection, inline retry, near-end loading, and explicit load more exist. The horizontal chip list lacks v14's desktop arrow controls. |
| Click a shelf title, play all, shuffle | Partial | The old first-item playback finding is stale. `_openShelf` routes to Browse or Library, selects a matching search filter, or opens a dialog of loaded items. Local sections lack a dedicated route. Playback uses song keys for the shelf action. |
| Roll the Speed Dial dice and pin the surprise tile | Partial | The random pick and animation exist. The dice has no equivalent of `setSpeedDialSurprisePinned`. Song pinning is separate. |
| Open a song, artist, album, playlist, or browse card | Partial | Regular kinds route through `playCard`. Playlist cards still open `remote` without v14's built-in History and automatic collection dispatch. |
| Focus inline or floating search, navigate suggestions, insert text, submit, remove recent queries | Implemented | Ctrl+F, Ctrl+K, and slash reach search. `SearchKeys` handles arrows, Enter, and Escape. Single-item removal and clear history exist. |
| Clear the top search field | Partial | Clearing a results query still calls `openLibraryTab`. It can take a user who started on Home to Library. |
| Inspect summary and filtered results, use quick actions | Partial | Summary shelves remain. Filtered results use vertical rows with song like, album or playlist play, and artist shuffle. Like differs from v14's song save picker. Inline artist mix, metadata sublinks, and search row swipes are absent. |
| Continue a filtered search after the first page or a failure | Partial | `searchMore` uses the saved continuation and offers **Load more** or **Retry**. v14 loads on scroll. |
| Continue Browse and play a whole song section | Missing | `loadBrowse` tries a continuation when initial sections are empty. No ongoing Browse paging command or equivalent song-only page toolbar was found. Home and search have separate continuation paths. |

## Library, artists, and albums

Compare `V/LibraryScreen.kt`, `S/screens/LibraryContent.kt`, `V/LocalPlaylistScreen.kt`, `V/ArtistScreenHost.kt`, `V/AboutArtistScreenHost.kt`, and `V/AlbumScreen.kt` with `F/library_view.dart`, `lib/services/library_prefs.dart`, `F/phase4_header.dart`, `F/home_view.dart`, `B/MyGoBrowse.kt`, and `B/FlutterCollections.kt`.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Open All, Tracks, Playlists, Artists, Albums, Downloaded, Liked | Implemented | All exists. `libraryCollections` queries albums and artists with `includeBookmarked = true`. The old local-song grouping limitation is stale. |
| Sort, reverse, switch grid and list, drag into manual order | Partial | Flutter persists tab-specific sort choices and shares `playlistGrid`. Manual library ordering, grid pinch sizing, and the full v14 play-count options are absent. |
| Search inside saved collections | Partial | Loaded entries filter by text. There is no equivalent of `onLoadMoreContentMatches` for songs inside collections. |
| Open Liked, Downloads, My Top 100, and Cached | Implemented | Special cards honor visibility settings. Top 100 and Cached have bridge routes. Their card menus offer fewer actions than Liked and Downloads. |
| Hide items and restore them from a hidden-items list | Missing | No Flutter counterpart to the Library hide callbacks and restore dialog. Removing a song from the library changes membership. |
| Create or import from Library | Partial | Create publishes the updated playlist list without navigating into the new playlist. The Library button lacks v14's shortcut into Settings import. |
| Artist playback, shuffle, mix, subscribe, read About | Partial | Artist details expose audience text, subscription, Mix, and About when metadata exists. Playback uses loaded songs. The text dialog lacks the dedicated artist page and photo navigation. |
| Open an artist's full section | Partial | `loadArtist` passes title and items without the section browse ID and params. The fallback shows loaded rows. It no longer plays the first item. |
| Favorite an album, choose an artist, read About, switch versions | Implemented | `albumDetails` supplies artists and versions. `Phase4Header` links them and sends save or unsave. Options depend on returned metadata. |
| Search album tracks, select a range, play or queue selected tracks, swipe | Implemented | Album routes use `DetailTracksView` and the playlist selection controls. The old missing-selection claim is stale. |

## Playlists and context menus

Compare `V/PlaylistScreen.kt`, `S/screens/PlaylistContent.kt`, `C/AddSongDialog.kt`, `C/AddToPlaylistDialog.kt`, `C/ItemContextMenu.kt`, and `C/SongSwipeActions.kt` with `F/playlist_editor.dart`, `F/playlist_controls.dart`, `F/home_view.dart`, `F/media_menu.dart`, `F/song_actions.dart`, `F/collection_menu.dart`, `B/FlutterRemote.kt`, and `B/FlutterSongActions.kt`.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Open a playlist, inspect description, play, shuffle, download | Implemented | Local and remote detail pages show metadata and actions when tracks are available. The remote loader completes additional playlist pages. |
| Rename, edit description, choose or remove a cover, delete | Partial | Editable playlists support the details editor and file picker. Delete requires confirmation. v14's alternate cover selection flow is absent. |
| Open an editable remote playlist, bookmark a read-only playlist | Partial | `openEditable` resolves an editable stored playlist. `saveCollection` handles albums and artists only. No equivalent bookmark toggle for eligible remote playlists was found. |
| Search for a song inside a playlist, add suggestions, confirm duplicates | Partial | Candidates use library or online songs. Existing IDs are filtered out. v14 passes `allowDuplicate` to the add operation. |
| Add a song to another playlist | Partial | The searchable picker lists editable targets. v14 also lets the user create a playlist inside the picker. |
| Filter, sort, lock, drag, move up or down | Implemented | The original order, lock, query, and selection state gate drag. Menu moves and `playlistMove` exist. |
| Select all, Shift-select a range, play, shuffle, queue next or last, download, add, remove | Implemented | `SongSelectionBar` and batch handlers cover applicable actions. Selection and reorder mode disable swipes. |
| Swipe a playlist song left or right | Partial | The old audit assumes desktop swipe-to-remove. The desktop wrapper omits the removal callback in `S/components/SwipeGestureHandler.kt`, so left queues and right plays next when enabled. Flutter can remove on left swipe in an editable playlist when `swipeToRemoveSong` is enabled. |
| Export playlists | Missing | v14's playlist menu opens an export dialog. No equivalent playlist action was found in Flutter. |
| Explicit playlist sync | Unknown | The old audit names `PlaylistSyncAction`. The inspected desktop menu and screen do not establish a universal sync button. Remote edits alone do not prove full synchronization. |
| Secondary click, keyboard menu, overflow | Implemented | `MediaMenuTarget` and `MenuOverflow` cover song rows and collection cards, including album and artist cards. Context Menu and Shift+F10 are handled. |
| Song library membership, pin, dislike, block artist, edit, reset, refetch | Implemented | The asynchronous song menu and Kotlin handlers provide these actions where applicable. Refetch is a metadata operation. |
| Album, artist, and remote playlist menus | Partial | Open, play, shuffle, copy link, play next, and queue exist for supported kinds. Card menus lack collection pinning, album add-to-playlist, album and playlist downloads, and artist blocking. Some save actions live in headers. |
| Local playlist menu | Partial | Open, play, shuffle, rename, and delete exist. Play next, enqueue entire playlist, pin, and manage downloads directly from the card are missing. |

The old menu matrix overstates v14's default actions. In `C/ItemContextMenu.kt`, favorite, subscription, hide, and additional actions depend on the caller. The base artist menu does not wire a download callback. The base album menu does not wire playlist export.

## History, statistics, and downloads

Reference files are `V/HistoryScreen.kt`, `S/screens/HistoryContent.kt`, `V/StatsScreen.kt`, `S/screens/StatisticsScreen.kt`, and `V/LocalPlaylistScreen.kt`. Flutter uses `F/history_stats_view.dart`, `F/stats_charts.dart`, `F/library_view.dart`, `F/home_view.dart`, `B/FlutterHistory.kt`, and `B/FlutterSettings.kt`.

| Interaction | Status | Evidence at c12461d |
| --- | --- | --- |
| Group, search, sort, play, inspect, and load older history | Implemented | The initial 200 rows are a page. The controller increases the requested limit. Kotlin accepts title, artist, listening time, date, and direction. |
| Edit an entry, sync, select, delete locally or also remotely | Partial | Entry IDs drive updates and batch deletion. Select all adds the displayed entries. The v14 built-in History header menu remains absent. Remote deletion depends on feedback tokens. |
| Choose rolling periods, calendar periods, or custom dates | Partial | Rolling periods and date ranges reach the statistics repository. The activity calendar displays listening data. It does not switch period calculation to calendar mode. |
| Play or shuffle top songs, open ranked artists and albums | Partial | Shuffle exists. The separate ordered play-all action is missing. Kotlin limits rankings to 40 songs and 25 each for albums and artists. Missing IDs now offer search. Valid IDs have collection menus. |
| View charts, export PNG, open Wrapped | Implemented | Daily and hourly charts, a calendar, and summary PNG export exist. The desktop settings host opens `WrappedScreen` with its own export callback when available. |
| Download, inspect progress, retry, remove, cancel all, clear completed files | Implemented | Song menus, detail headers, and the Downloaded tab expose these actions. Both bulk controls have confirmations. |
| Inspect completed files, manage collection downloads | Partial | Rows show state without file size. Card-level download management still differs from v14. |
| Play downloaded audio offline from every route | Unknown | Downloads uses `playDownload`. Other routes pass songs to `PlayerState.playTrack`. Different commands alone cannot establish whether the engine reads a local file. |

## Shell, settings, and scope

| Interaction | Status | Evidence |
| --- | --- | --- |
| Back, forward, refresh, Escape, keyboard playback and search | Implemented | `D/state/app/DesktopNavigation.kt` and `C/ShortcutsOverlay.kt` correspond to `F/app_shell.dart` and the route stacks in `lib/services/backend_ipc.dart`. |
| Search keyboard shortcuts | Missing | `F/desktop_shortcuts.dart` displays a scrollable list. v14's overlay filters actions by query. |
| Keep the previous page while inspecting queue or lyrics | Partial | Wide sheets send `sheet`. Compact `toggleSheet` can call `open` and replace the active request. Response IDs guard page results. Rapid transitions and scroll restoration remain unverified. |
| Retry failed pages | Partial | Home and filtered continuation have retry controls. The old blanket absence is stale. Detail, History, and Stats do not consistently offer v14's inline recovery. |
| Search settings, change appearance, playback, audio, queue, layout, content, and lyric preferences | Implemented | `F/settings_view.dart` exposes searchable sections. `B/FlutterSettings.kt` hosts `V/settings/SettingsOverlay.kt` for advanced settings. This confirms entry points, not every preference's effect. |
| Backup, restore, onboarding, open logs | Implemented | `B/FlutterFirstRun.kt`, the archive handlers, and `B/FlutterSettings.kt` reuse desktop flows. No archive was restored. |
| Listen Together | Partial | Integration settings are reachable. No Flutter room route matching `D/ui/layouts/AppContentHost.kt` and `V/ListenTogetherScreen.kt` was found. Guest queue suggestions are absent. |
| Tray hide, restore, quit, media keys | Partial | `D/Main.kt` includes desktop tray support. Flutter gates `supportsTray` on Windows. The Kotlin bridge initializes `SystemMediaManager`. OS-level delivery is unverified. |
| macOS application menu | Skipped | `D/Main.kt` guards `C/DesktopMenuBar.kt` with `OsUtil.isMac`. Those menu items do not establish Windows or Linux gaps. |
| Excluded interactions | Skipped | Equalizer, fonts, Discord, scrobbling including Last.fm, additional languages, podcasts, device pairing, uploads, login, and video. |
