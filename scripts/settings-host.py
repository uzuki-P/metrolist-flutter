"""Adapt v14 desktop integration in the disposable engine checkout."""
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
replace(root / 'utils/DesktopRelaunch.kt', '        environment().remove("_JPACKAGE_LAUNCHER")',
        '''        environment().remove("_JPACKAGE_LAUNCHER")
        environment().remove("METROLIST_BACKUP")
        environment().remove("METROLIST_RESTORE_SESSION")''')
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

# Apply the desktop scope even when restoring a multilingual v14 profile.
replace(root / 'Main.kt', '    DesktopLocaleManager.apply(settings.appLanguage)',
        '''    settings.appLanguage = "en"
    DesktopLocaleManager.apply("en")
    settings.hidePodcasts = true''')
replace(overlay, 'SettingsHostChoice.APP_LANGUAGE to appLanguageChoices,',
        'SettingsHostChoice.APP_LANGUAGE to emptyList(),')
shared = root.parents[6] / 'shared/src/commonMain/kotlin/com/metrolist/shared/ui/settings'
content = shared / 'ContentSettingsRegistration.kt'
source = content.read_text(encoding='utf-8')
start = '            switch(\n                id = "hidePodcasts",'
end = '            switch(\n                id = "hidePlaylistRecommendations",'
if start in source:
    source = source[:source.index(start)] + source[source.index(end, source.index(start)):]
    content.write_text(source, encoding='utf-8')
elif '"hidePodcasts"' in source:
    raise SystemExit('Unexpected v14 podcast settings')
replace(root / 'state/DesktopLocaleManager.kt',
        'Locale.setDefault(if (selectedTag == SYSTEM) systemLocale else Locale.forLanguageTag(selectedTag))',
        'Locale.setDefault(Locale.ENGLISH)')
replace(root / 'ui/screens/DesktopOnboarding.kt',
        'SettingsHostChoice.APP_LANGUAGE to languages',
        'SettingsHostChoice.APP_LANGUAGE to emptyList()')
replace(root / 'ui/screens/DesktopOnboarding.kt',
        'OnboardingPage.LANGUAGE_LYRICS -> stringResource(Res.string.settings_localization)',
        'OnboardingPage.LANGUAGE_LYRICS -> "Lyrics"')
replace(root / 'ui/screens/DesktopOnboarding.kt',
        'stringResource(Res.string.onboarding_language_lyrics_description)',
        '"Choose how lyrics appear."')
replace(root / 'state/content/HomeState.kt', '    fun refetchSongMetadata(song: SongItem) {',
        '''    fun updateFlutterMetadata(song: SongItem) = homeViewModel.updateSongMetadata(song)

    fun refetchSongMetadata(song: SongItem) {''')

# Flutter polls the timer through IPC without a Compose window or a Flow subscriber.
# Keep v14's deadline and gain logic, but publish countdown updates while active.
replace(root / 'state/playback/SleepTimerDeadline.kt',
        'if (visible || untilFade == 0L)',
        'if (visible || untilFade == 0L || !System.getenv("METROLIST_MYGO").isNullOrBlank())')

# Reuse v14's pending-track path so a reconnect preserves the queue occurrence.
replace(root / 'state/playback/PlayerState.kt', '    private fun retryPendingTrack(): Boolean {',
        '''    internal fun retryFlutterStream(position: Long?) {
        val track = currentTrack ?: return
        if (castManager.state.value.isConnected || isListenTogetherGuest() || deviceConnect.isActive) return
        if (position != null) pendingResumePosition = track.id to position
        interruptedNetworkPlaybackInstanceId = null
        showPlayerError = false
        playTrackInternal(track, emptyList())
    }

    private fun retryPendingTrack(): Boolean {''')
replace(root / 'state/playback/PlayerState.kt', '    private fun handleTerminalPlaybackFailure(',
        '''    internal var flutterFailureGeneration: Long? = null
        private set

    private fun handleTerminalPlaybackFailure(''')
replace(root / 'state/playback/PlayerState.kt',
        '        val hasSuccessor = queue.peekNext() != null || (repeatMode == RepeatMode.ALL && queue.items.value.isNotEmpty())',
        '''        flutterFailureGeneration = when (category) {
            PlaybackFailureCategory.NETWORK, PlaybackFailureCategory.TIMEOUT, PlaybackFailureCategory.UNKNOWN ->
                explicitPlaybackGeneration.takeIf { desiredPlayback.value }
            else -> null
        }
        val hasSuccessor = queue.peekNext() != null || (repeatMode == RepeatMode.ALL && queue.items.value.isNotEmpty())''')
