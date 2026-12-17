# Flutter desktop and Metrolist+ v14

This document tracks the Flutter client separately from the Go client. The engine uses the repository revision pinned in scripts/prepare.
See the [Windows captures and shortcut checks](WINDOWS_AUDIT.md), [interaction inventory](V14_INTERACTIONS.md) and [performance measurements](PLAYBACK_PERFORMANCE.md). The audit uses 14.2.16 as the baseline. See [Phase 3](PHASE_3.md) for 14.2.19, [Phase 4](PHASE_4.md) for 14.2.21, [Phase 5](PHASE_5.md) for 14.2.24, [Phase 6](PHASE_6.md) and [Phase 7](PHASE_7.md) for 14.2.25 and 14.2.26. See the [14.2.29 recheck](PARITY_RECHECK.md) for updates to the earlier audits.


| Area | Available | Limits and checks |
| --- | --- | --- |
| Playlists | List and grid, create, rename, delete, add, remove, search, Play, Shuffle, drag handles, sorting, selection, description editing, local covers, saved sort, lock, swipe actions, song search and recommendations | Unlock reordering first. Dragging requires an editable playlist in original order with no filter or selection. The backend moves a specific occurrence before its successor. Remote edits require a signed-in account with edit access. |
| Context menus | Secondary mouse button, overflow, keyboard access, pin, library membership, dislike, block artist, metadata and searchable playlist picker | Actions depend on the item and available metadata. Cold frame times still vary on the Windows VM. |
| Search | Recent queries, live text suggestions, keyboard selection, filtered results and pagination | Media recommendations depend on the service response. |
| Library | All, Playlists, Artists, Albums, Downloaded, Liked, Tracks, My Top 100, Cached and Uploaded | Upload sync needs a signed-in test. |
| Albums and artists | Favorites, credits, versions, Subscribe, Mix and About | Versions and descriptions depend on available metadata. Remote sync needs an account. |
| History | Full-history search, sort, paging, edit, select, delete, sync | v14 shows the latest event per song. Remote changes require a connected account. |
| Statistics | Daily and hourly charts, calendar, custom dates, PNG summary and v14 Wrapped | A connected account is required to merge Last.fm history. |
| Settings | Appearance, motion, tray, audio, queue, layout, library, filters, history, lyrics providers, floating lyrics, account and shortcuts | Advanced settings and integrations open the original desktop screens in the engine. |
| Player | Docked and expanded controls, track menus, artist and album links, fullscreen, shortcuts dialog, artwork lyrics | Video opens in a separate engine window. Metadata and playable streams depend on the provider. |
| Queue | Reorder by drag or keyboard, remove by occurrence, lock, clear, scroll to playing, save in order | Saving creates a local playlist. |
| Lyrics | Synced scrolling, manual pause and resume, seek, selection, copy and image sharing | Up to five lines. Timing depends on the source. |
| Windows | Notification icon, tray playback, taskbar progress and thumbnail playback controls | Progress is optional. Thumbnail controls use the playback state independently of the progress preference. |
| Setup | Original first-run wizard, including playback and lyric choices | English only. Existing profiles use the engine migration. |
| Backups | Create an archive, restore the library and preferences, or import the account alone | Use an isolated profile when testing restoration. Account import does not restore playlists. |
| Integrations | v14 integration settings | Live authenticated service checks need test accounts. |

See the [current scope](ROADMAP.md) and [Windows verification](PHASES_9_12.md).

## Windows regression checks

Run the Flutter suite on Windows and check the installed release in an isolated profile.

1. Check the playlist grid and list, short and tall windows, search, empty results and menu placement near the screen edges.
2. Add three songs. Move the first to the end and the last to the start. Reopen the playlist to check persistence. Verify search hides the handles.
3. Try Previous, Play/Pause and Next from the thumbnail preview. Check playback with taskbar progress both enabled and disabled.
4. Change layout and lyric options in Settings, reopen the original Settings window and restart the app to check persistence.
5. Test tray dismissal, playback, restore and Quit. Test account and full backup imports separately.
