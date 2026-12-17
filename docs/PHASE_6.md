# Phase 6. History, statistics, settings and integrations

## History

The desktop database returns the most recent listen for each song. Statistics count every play. Deleting the latest listen can therefore bring an earlier listen back into view. Editing the title or album preserves the original list of artist credits. Changing the artist field replaces the credit with the entered name.

Right-click a row or use its overflow menu to edit, select or delete. Delete requires confirmation. Remote deletion starts unchecked and only appears if the engine reports a feedback token. History sync uses the current YouTube session.

Search waits 200 ms after typing. The engine applies the query and sort order before taking the first 200 rows. Load more requests another 200 and replaces the visible prefix. This preserves playback indices at the cost of resending the previous rows. The client ignores superseded requests.

## Statistics

Use the six preset periods or choose local calendar dates. A custom range includes the entire last day. Top songs, albums and artists have context menus. Entries without playable IDs fall back to search. Local results appear first. If a connected Last.fm account supplies additional plays, the shared v14 repository merges them before the second update.

The charts use the engine's daily and hourly play counts. Aggregate listening time comes from measured playback. Legacy imports can have play counts without listening time. The calendar appears when more than 31 days have activity. Summary saves the current period as a PNG. Wrapped opens the original v14 year-to-date report in its own desktop window.

## Settings

Quick settings adds Pure black, separate lyric and caption alignment, and links to Integrations and Advanced settings. The lyric size range is 10 to 40, line spacing ranges from 1 to 2.5, and seek steps run from 5 to 30 seconds. Closing the desktop settings window clears the selected integration and account-switch dialog state.

## Windows checks

The 14.2.25 and 14.2.26 Windows 11 engines each passed 107 checks in a disposable portable profile. The fixture has 206 listens for 205 songs. The checks cover the 200-row boundary, a search that matches only the oldest song, reverse chronological order, daily and hourly totals, an inclusive timestamp range, theme and lyric settings, a single edit, batch deletion and the reappearance of the older play. Earlier checks include online search, artist and album actions, song metadata, cover persistence and duplicate queue entries.

Generate the fixture with Python 3 on the host and transfer the resulting database to the guest alongside the PowerShell script.

```sh
python3 scripts/history-fixture.py history.db
```

Run from an interactive Windows PowerShell session with the installed app closed.

```powershell
.\check-collections.ps1 -HistoryFixture .\history.db
```

The checks use a signed-out profile. Authenticated Last.fm imports, YouTube sync and deletion, and external account login remain unverified. The Windows desktop run opened [History](audit/screens/phase6-history.webp), found Recording 205 through [search and its action menu](audit/screens/phase6-menuhistory.webp), and opened the [edit dialog](audit/screens/phase6-edit.webp). The [monthly summary](audit/screens/phase6-summary.webp) showed 206 plays. The native Save As dialog wrote a [720 by 878 PNG](audit/screens/phase6-export.png), which was copied back and decoded. The [original Wrapped screen](audit/screens/phase6-wrapped2.webp) and [advanced settings](audit/screens/phase6-advanced.webp) both opened in their own windows. These captures use the 14.2.25 release candidate and a synthetic profile.

In the 14.2.25 desktop check, short series were [pushed to the right](audit/screens/phase6-graph.webp). The 14.2.26 Flutter build [spreads the bars across the available width](audit/screens/phase6-chart.webp) and keeps longer series scrollable. The [month view](audit/screens/phase6-month.webp) also shows the corrected singular and plural play counts.
