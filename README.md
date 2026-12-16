# Metrolist Flutter 14.2.8

Native Flutter 3.38.10 Material 3 desktop UI powered by the isolated Metrolist+ v14 Kotlin/JVM backend over newline-delimited JSON stdio IPC.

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
- `just bundle-linux`: Build a standalone Linux release with the Kotlin engine under `build/linux/x64/release/bundle`.
- `just run`: Build and launch the Linux app with the installed Kotlin backend.
- `just dev`: Build isolated Kotlin backend + Flutter Linux app and run together.

## Building from source

Use Flutter 3.38.10, JDK 25 and Just. On Linux, clone the engine beside this repository before running `just dev`. Set `JAVA_HOME_25` if your Temurin installation is outside mise.

```sh
git clone https://github.com/uzuki-P/Metrolist.git ../metrolist-plus-v14
git -C ../metrolist-plus-v14 submodule update --init metroproto
just dev
```

The [Windows workflow](.github/workflows/windows-exe.yml) checks out the pinned engine, applies the adapter, builds the login helper and audio dependencies, then runs `just build-exe` with NSIS 3. The per-user x64 installer includes the Flutter runner and JVM. On Linux, `just ci-exe` uses the maintainer's ci-fetch service to retrieve a pushed build.

## License and source

This unofficial client is distributed under [GNU GPL version 3](LICENSE), following [Metrolist](https://github.com/MetrolistGroup/Metrolist). See [Metrolist+ notices](PLUS_NOTICES.md) for upstream attribution. The Flutter interface, IPC adapter and packaging are maintained in [metrolist-flutter](https://github.com/uzuki-P/metrolist-flutter). The engine and artwork derive from [Metrolist+ v14 at 097d9b1](https://github.com/uzuki-P/Metrolist/tree/097d9b19962b348c916cba3de6d4ff961cb659dc). The patches adapt startup, backup import and download handling for the separate Flutter process.

For a local Windows VM build, run the flutter-kvm helper, then run
`scripts/package-kvm build/kvm/release/backend` with a compatible Windows engine directory.
The helper's standalone package contains only the UI. Distribute the hyphenated
`metrolist-flutter-*.exe` printed by the packaging script. It uses the same
Welcome, folder selection, progress and launch pages as MyGo.

## Windows tray and settings coverage

Open Settings > Appearance > System tray. As in v14 on Windows, **Minimize to tray**
starts on and **Close to tray** starts off. Turn on Close to tray to keep the
player running after clicking X. Click the notification icon to restore the player.
Right-click for playback controls and Quit Metrolist. Windows may put the icon
in the hidden icons menu. Quit before updating.

Flutter starts the v14 engine without its Compose interface. The Flutter settings
screen currently covers theme, artwork colors, motion, Windows tray behavior,
basic playback controls, account access and keyboard shortcut information.
Restore imports a YouTube session only. Additional v14 content, privacy, lyrics,
audio and backup settings have not been ported. Settings that affect the engine
need explicit support in the Kotlin adapter and the Flutter IPC client.
