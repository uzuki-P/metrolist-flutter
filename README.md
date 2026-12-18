# Metrolist Flutter 14.2.53

Native Flutter 3.38.10 Material 3 desktop UI powered by the isolated Metrolist+ v14 Kotlin/JVM backend over newline-delimited JSON stdio IPC.

## Project layout

- `lib/models/models.dart`: Track, playlist, lyric, shelf, history, and statistics models.
- `lib/services/backend_ipc.dart`: Stdin/stdout JSON IPC client, reactive `ChangeNotifier` state, and dynamic artwork color extraction via `ColorScheme.fromImageProvider`.
- `lib/services/prefs_store.dart`: Persisted JSON user preferences (`prefs.json`).
- `lib/theme/metrolist_theme.dart`: Material 3 Expressive theme builder.
- `lib/ui/`:
  - `app_shell.dart`: Top bar (Back/Forward/Refresh, `Ctrl+F` and `Ctrl+K` search pill, Account/Settings menu), 4-destination nav rail, inset rounded content sheet, and right-side Queue/Lyrics side sheets.
  - `bottom_player.dart`: M3 Expressive thick seek bar with vertical pill thumb, morphing Play/Pause pill, connected toggle cluster, and Volume popover.
  - `home_view.dart`: Home shelves, mood chips, Speed Dial with Random tile and gradient scrims, carousels, and detail track lists.
  - `library_view.dart`: Unified Library filter tabs (`Playlists`, `Artists`, `Albums`, `Downloaded`, `Liked`, `Tracks`), sorting, playlist list and grid views, and playlist management.
  - `media_menu.dart` provides the shared cursor menu, grouped actions and searchable playlist picker.
  - `history_stats_view.dart`: History editing, search and selection, statistics periods and Wrapped.
  - `stats_charts.dart` renders daily and hourly activity, the calendar and the PNG summary.
  - `now_playing_view.dart`: Split artwork + expressive seek bar + large pill transport view.
  - `queue_panel.dart` shares occurrence-based queue actions across docked, compact and expanded views.
  - `desktop_shortcuts.dart` lists playback and navigation shortcuts in the help dialog and Settings.
  - `settings_view.dart`: Settings and account actions.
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

Press **Ctrl+,** or choose **Settings** in the account menu to open Flutter settings.
**Advanced settings** opens the original v14 window. Both interfaces use the same
engine and profile.

Under **Account & backup**, choose **Create backup** to save your library and
portable preferences. Keep the archive private. It can contain account credentials.
**Restore full backup** replaces the library and restarts Metrolist. A signed-out
archive can sign you out. **Import account only** leaves your library in place.

Flutter applies the engine's theme, tray behavior, search privacy, seek
interval and seek bar settings. It also reads lyric alignment, relative size,
line spacing, automatic scrolling, tap to seek and active line visibility.
The Stage layout moves playback above the workspace. Canvas puts it
below. Display density, bottom navigation, floating search, playlist
visibility, imported fonts, Windows taskbar progress and the two pane
widths are shared. The interface stays in English, including after a backup
restore. Content and lyric translation languages remain independent.
Podcasts are hidden and excluded from startup choices.

Search Settings for **Storage** to review cache usage, change limits or
unblock songs and artists. **Lyrics translation** controls the provider,
language and display. Configure provider credentials in **Advanced settings**.
In an editable playlist, choose **Use song artwork** to copy an available
song image into the profile. Unlocking the playlist for reordering disables
row swipes.

See [Phases 20 through 22](docs/PHASES_20_22.md) for Windows results.

Use Ctrl+, for Settings, Ctrl+/ for shortcut help, Ctrl+Shift+L for logs,
and / for search. With text input unfocused, Space toggles playback,
P and N change track, Q and L open queue and lyrics, T expands the player,
S and R control shuffle and repeat, and 0 through 9 seek by tenths.
The arrow keys seek and adjust volume. F toggles fullscreen, C toggles artwork
lyrics, and V requests the engine video viewer when music videos are enabled.
Use Ctrl+/ for the full list. These are fixed shortcuts.

Run `scripts/prepare` before rebuilding the engine. The script applies
`scripts/settings-host.py` to the disposable checkout. Package the updated
engine alongside Flutter. Older engines hide the new controls.

## Desktop parity

See [Windows network recovery](docs/NETWORK_RECOVERY.md) for 14.2.38.

See [Phases 15 through 19](docs/PHASES_15_19.md) for the latest changes and Windows verification.

See [feature parity and Windows checks](docs/FEATURE_PARITY.md) and the
[Flutter roadmap](docs/ROADMAP.md). See the [Phase 7 performance results](docs/PHASE_7.md), [Phase 6 history and statistics checks](docs/PHASE_6.md), [Phase 5 player checks](docs/PHASE_5.md), [Phase 4 library and media checks](docs/PHASE_4.md), [Phase 3 Windows checks](docs/PHASE_3.md), [Windows audit](docs/WINDOWS_AUDIT.md) and [menu and playback benchmarks](docs/PLAYBACK_PERFORMANCE.md). With a song loaded, hover over the
Windows taskbar icon for Previous, Play/Pause and Next. Settings
includes layout, library, search privacy, lyrics and seek controls.
