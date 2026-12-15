# Metrolist Flutter 14.2.0

Native Flutter 3.32.8 Material 3 desktop UI powered by the isolated Metrolist+ v14 Kotlin/JVM backend over newline-delimited JSON stdio IPC.

## Project layout

- `lib/models/models.dart`: Track, playlist, lyric, shelf, history, and statistics models.
- `lib/services/backend_ipc.dart`: Stdin/stdout JSON IPC client, reactive `ChangeNotifier` state, and dynamic artwork color extraction via `ColorScheme.fromImageProvider`.
- `lib/services/prefs_store.dart`: Persisted JSON user preferences (`prefs.json`).
- `lib/theme/metrolist_theme.dart`: Material 3 Expressive theme builder.
- `lib/ui/`:
  - `app_shell.dart`: Top bar (Back/Forward/Refresh, `Ctrl+K` search pill, Account/Settings menu), 4-destination nav rail, inset rounded content sheet, and right-side Queue/Lyrics side sheets.
  - `bottom_player.dart`: M3 Expressive thick seek bar with vertical pill thumb, morphing Play/Pause pill, connected toggle cluster, and Volume popover.
  - `home_view.dart`: Home shelves, mood chips, Speed Dial with Random tile and gradient scrims, carousels, and detail track lists.
  - `library_view.dart`: Unified Library filter tabs (`Playlists`, `Artists`, `Albums`, `Downloaded`, `Liked`, `Tracks`), sorting, and playlist Create/Rename/Delete CRUD.
  - `history_stats_view.dart`: Date-grouped History and 6-period Statistics screens.
  - `now_playing_view.dart`: Split artwork + expressive seek bar + large pill transport view.
  - `settings_view.dart`: 2-pane Settings screen.
- `backend/`: Isolated Kotlin v14 adapter (`MyGoPlayer.kt`, `MyGoBrowse.kt`) and patches (`backend.patch`, `download.patch`).
- `scripts/prepare`: Exports pinned Metrolist+ v14 backend into `build/backend`.

## Commands

- `just check`: Run `flutter analyze`.
- `just build-linux`: Build Linux x64 release bundle.
- `just run`: Build and launch the Linux app with the installed Kotlin backend.
- `just dev`: Build isolated Kotlin backend + Flutter Linux app and run together.
