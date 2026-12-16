"""Adapt only the outer v14 overlays in the disposable engine checkout."""
from pathlib import Path
import sys

root = Path(sys.argv[1])


def replace(path, before, after):
    source = path.read_text(encoding='utf-8')
    if after in source:
        return
    if source.count(before) != 1:
        raise SystemExit(f"Unexpected v14 settings source in {path}: {before}")
    path.write_text(source.replace(before, after), encoding='utf-8')


screens = root / 'ui/screens/settings'
for name in ('SettingsOverlay.kt', 'IntegrationsOverlay.kt'):
    replace(screens / name, 'import com.metrolist.shared.ui.components.Dialog\n',
            'import com.metrolist.desktop.SettingsFrame as Dialog\n')
overlay = screens / 'SettingsOverlay.kt'
replace(overlay, 'fun SettingsOverlay(colorScheme: ColorScheme)',
        'fun SettingsOverlay(colorScheme: ColorScheme, bridge: ((String, String) -> Unit)? = null)')
replace(overlay, 'onClearSearchHistory = SearchState::clearSearchHistory,',
        'onClearSearchHistory = { SearchState.clearSearchHistory(); bridge?.invoke("clearSearch", "") },')
replace(overlay, 'DesktopNavigation.navigate(Screen.Artist(artistId))',
        'bridge?.invoke("settingsArtist", artistId) ?: DesktopNavigation.navigate(Screen.Artist(artistId))')
replace(overlay, 'LibraryState.navigateToAutoPlaylist("downloaded")',
        'bridge?.invoke("settingsDownloads", "") ?: LibraryState.navigateToAutoPlaylist("downloaded")')
replace(root / 'Main.kt', 'if (myGo != null) return\n', '''if (myGo != null) {
            DesktopAutomaticBackupScheduler.start(applicationScope)
            applicationScope.launch {
                observeDiscordInitialization { DiscordRpcManager.init(GlobalYouTube.client) }
            }
            return
        }
''')
# A Flutter install must never offer the upstream Compose app as its own upgrade.
replace(root / 'update/DesktopUpdateManager.kt', 'repos/MetrolistGroup/Metrolist"',
        'repos/uzuki-P/metrolist-flutter"')
replace(root / 'update/DesktopUpdateManager.kt', 'github.com/MetrolistGroup/Metrolist/releases/tag/',
        'github.com/uzuki-P/metrolist-flutter/releases/tag/')
replace(screens / 'UpdatesSettingsScreen.kt',
        'DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT)',
        'java.text.SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss", java.util.Locale.ENGLISH)')
# APPIMAGE marks the portable profile here. It is not an executable.
replace(root / 'utils/DesktopRelaunch.kt', 'appImage = System.getenv("APPIMAGE"),',
        'appImage = System.getenv("APPIMAGE").takeIf { System.getenv("METROLIST_MYGO").isNullOrBlank() },')
replace(root / 'utils/DesktopFontManager.kt', '    fun installedOptions(): Set<FontOption>',
        '''    fun flutterFontPath(option: FontOption): String =
        if (option == FontOption.SYSTEM) "" else fontDirectory(option).absolutePath

    fun installedOptions(): Set<FontOption>''')
# Only the startup importer uses the restricted profile migration policy.
# The interactive Restore command validates and imports the full v14 archive.
backup = root / 'backup/DesktopBackupRestoreManager.kt'
replace(backup,
        'val portable = sourceSettings.copy(entries = sourceSettings.entries.filter { entry -> entry.key in keys })',
        '''val portable = if (System.getenv("METROLIST_BACKUP").isNullOrBlank()) {
                    sourceSettings
                } else {
                    sourceSettings.copy(entries = sourceSettings.entries.filter { entry -> entry.key in keys })
                }''')
replace(backup, '                beforeExit()\n                exitProcess(0)',
        '''                beforeExit()
                com.metrolist.desktop.utils.DesktopNativeCrashRecovery.cleanExit()
                exitProcess(0)''')
