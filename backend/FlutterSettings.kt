package com.metrolist.desktop

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import com.metrolist.desktop.state.playback.DesktopPlaybackController
import com.metrolist.desktop.utils.saveImage
import com.metrolist.shared.db.MusicDatabase
import com.metrolist.shared.ui.wrapped.WrappedScreen
import androidx.compose.ui.graphics.toArgb
import com.metrolist.shared.ui.theme.parseThemeSeedColor
import com.metrolist.desktop.state.auth.AuthState
import com.metrolist.desktop.ui.screens.LoginDialog
import com.metrolist.shared.state.GlobalYouTubeRepository
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.awt.ComposeWindow
import androidx.compose.ui.window.DialogProperties
import com.metrolist.desktop.backup.DesktopBackupRestoreManager
import com.metrolist.desktop.state.app.UiState
import com.metrolist.desktop.ui.screens.settings.ApplicationLogsDialog
import com.metrolist.desktop.ui.screens.settings.IntegrationsOverlay
import com.metrolist.desktop.ui.screens.settings.SettingsOverlay
import com.metrolist.desktop.ui.theme.MetrolistTheme
import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.desktop.state.DesktopLocaleManager
import com.metrolist.shared.api.lyrics.AiProviderPresets
import com.metrolist.shared.model.LyricsProvider
import com.metrolist.shared.settings.AppLayout
import com.metrolist.shared.settings.BlockedContent
import com.metrolist.desktop.state.app.AppState
import kotlinx.coroutines.launch
import com.metrolist.shared.settings.LoudnessLevel
import com.metrolist.shared.settings.ResumeOnOpenMode
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.settings.SliderStyle
import com.metrolist.shared.settings.ThemeMode
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.awt.EventQueue
import java.awt.Frame
import com.metrolist.desktop.utils.DesktopFontManager
import java.awt.event.WindowAdapter
import java.awt.event.WindowEvent
import javax.swing.JFrame

// The top-level overlay fills its own desktop window. Nested dialogs stay modal.
@Composable
@Suppress("UNUSED_PARAMETER")
internal fun SettingsFrame(onDismissRequest: () -> Unit, properties: DialogProperties, content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { content() }
}

internal class FlutterSettings(private val database: MusicDatabase, private val emit: (String) -> Unit) {
    private var window: ComposeWindow? = null
    private var section = ""
    private var previous = ""

    fun show(target: String) {
        val integration = target == "integrations"
        val wrapped = target == "wrapped"
        window?.let {
            if (section == target) {
                it.extendedState = Frame.NORMAL
                it.toFront()
                it.requestFocus()
                return
            }
            close()
        }
        section = target
        UiState.showSettings = !integration && !wrapped
        UiState.showIntegrationsSettings = integration
        val frame = ComposeWindow()
        window = frame
        frame.title = when {
            wrapped -> "Metrolist Wrapped"
            integration -> "Metrolist Integrations"
            else -> "Metrolist Settings"
        }
        frame.defaultCloseOperation = JFrame.DO_NOTHING_ON_CLOSE
        frame.addWindowListener(object : WindowAdapter() {
            override fun windowClosing(e: WindowEvent) = close()
        })
        val bounds = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().maximumWindowBounds
        frame.setSize(minOf(1150, bounds.width), minOf(820, bounds.height))
        frame.setLocationRelativeTo(null)
        frame.setContent {
            MetrolistTheme {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surfaceContainer) {
                    val visible = if (integration) UiState.showIntegrationsSettings else UiState.showSettings
                    if (wrapped) {
                        val scope = rememberCoroutineScope()
                        WrappedScreen(
                            database = database,
                            playbackController = remember { DesktopPlaybackController(scope) },
                            onBack = { EventQueue.invokeLater { if (window === frame) close() } },
                            onExport = { saveImage(it, "Save image", "metrolist-wrapped.png") },
                            exportLabel = "Save image",
                            desktopLayout = true,
                            showBackButton = true,
                        )
                    } else if (!visible) {
                        LaunchedEffect(Unit) { EventQueue.invokeLater { if (window === frame) close() } }
                    } else if (integration) {
                        IntegrationsOverlay(MaterialTheme.colorScheme)
                    } else {
                        SettingsOverlay(MaterialTheme.colorScheme) { action, id ->
                            emit(buildJsonObject {
                                if (action == "settingsArtist") put(action, id) else put(action, true)
                            }.toString())
                        }
                    }
                    if (UiState.showSwitchChannel) {
                        LoginDialog(
                            onDismissRequest = { UiState.showSwitchChannel = false },
                            onAuthDataExtracted = { cookie, visitor, sync, user ->
                                AuthState.updateAuth(cookie, visitor, sync, user, accountInfo = GlobalYouTubeRepository.instance.lastAccountInfo)
                                UiState.showSwitchChannel = false
                            },
                            isSwitchingChannel = true,
                        )
                    }
                    if (UiState.showLogViewer) ApplicationLogsDialog(onDismiss = { UiState.showLogViewer = false })
                    if (UiState.restartRequested) LaunchedEffect(Unit) {
                        UiState.restartRequested = false
                        DesktopBackupRestoreManager.restart()
                    }
                }
            }
        }
        frame.isVisible = true
        frame.toFront()
    }

    fun close() {
        val frame = window ?: return
        window = null
        UiState.showSettings = false
        UiState.showIntegrationsSettings = false
        UiState.showLogViewer = false
        UiState.showSwitchChannel = false
        UiState.integrationsInitialPage = null
        frame.dispose()
        emit("""{"settingsClosed":true}""")
    }

    private fun directTranslationProvider(id: String) = id == "DeepL (keyless)" || id == "Google Translate"

    private val translationLanguages by lazy { DesktopLocaleManager.languages().filterNot { it.isSystem } }

    // Reports only whether credentials exist. Keys, OAuth tokens, prompts and endpoints are never published.
    private fun translationConfigured(): Boolean = with(Settings.shared) {
        val preset = AiProviderPresets.find(lyricsAiProvider) ?: return false
        when {
            directTranslationProvider(preset.id) || preset.keyless -> true
            preset.id == "DeepL" -> lyricsDeepLApiKey.isNotBlank()
            else -> lyricsAiApiKeyFor(preset.id).isNotBlank() || (preset.supportsOAuth && lyricsOpenRouterOAuthKey.isNotBlank())
        }
    }

    fun update(arg: String) = with(Settings.shared) {
        val value = arg.substringAfter(' ')
        when (arg.substringBefore(' ')) {
            "audioNormalization" -> value.toBooleanStrictOrNull()?.let { audioNormalization = it }
            "skipSilence" -> value.toBooleanStrictOrNull()?.let { skipSilence = it }
            "keepPausedOnSongChange" -> value.toBooleanStrictOrNull()?.let { keepPausedOnSongChange = it }
            "autoSkipNextOnError" -> value.toBooleanStrictOrNull()?.let { autoSkipNextOnError = it }
            "crossfadeEnabled" -> value.toBooleanStrictOrNull()?.let { crossfadeEnabled = it }
            "crossfadeGapless" -> value.toBooleanStrictOrNull()?.let { crossfadeGapless = it }
            "useLegacyShuffle" -> value.toBooleanStrictOrNull()?.let { useLegacyShuffle = it }
            "persistentQueue" -> value.toBooleanStrictOrNull()?.let { persistentQueue = it }
            "persistentShuffleAcrossQueues" -> value.toBooleanStrictOrNull()?.let { persistentShuffleAcrossQueues = it }
            "preventDuplicateTracksInQueue" -> value.toBooleanStrictOrNull()?.let { preventDuplicateTracksInQueue = it }
            "rememberShuffleAndRepeat" -> value.toBooleanStrictOrNull()?.let { rememberShuffleAndRepeat = it }
            "hideShortSongs" -> value.toBooleanStrictOrNull()?.let {
                hideShortSongs = it
                BlockedContent.contentFiltersChanged()
            }
            "hideVideoSongs" -> value.toBooleanStrictOrNull()?.let {
                hideVideoSongs = it
                BlockedContent.contentFiltersChanged()
            }
            "hideNonMusicalVideos" -> value.toBooleanStrictOrNull()?.let {
                hideNonMusicalVideos = it
                BlockedContent.contentFiltersChanged()
            }
            "blockAiSlopArtists" -> value.toBooleanStrictOrNull()?.let {
                blockAiSlopArtists = it
                BlockedContent.contentFiltersChanged()
                if (it) AppState.scope.launch { BlockedContent.refreshAiSlopBlocklist(force = true) }
            }
            "pauseListenHistory" -> value.toBooleanStrictOrNull()?.let { pauseListenHistory = it }
            "historyPlaylistsEnabled" -> value.toBooleanStrictOrNull()?.let { historyPlaylistsEnabled = it }
            "queueYouTubeHistoryWhenOffline" -> value.toBooleanStrictOrNull()?.let { queueYouTubeHistoryWhenOffline = it }
            "songCacheEnabled" -> value.toBooleanStrictOrNull()?.let { songCacheEnabled = it }
            "autoDownloadOnLike" -> value.toBooleanStrictOrNull()?.let { autoDownloadOnLike = it }
            "autoDownloadSavedCollections" -> value.toBooleanStrictOrNull()?.let { autoDownloadSavedCollections = it }
            "preferWordSyncedLyrics" -> value.toBooleanStrictOrNull()?.let { preferWordSyncedLyrics = it }
            "lyricsYoutubeCaptionsEnabled" -> value.toBooleanStrictOrNull()?.let { lyricsYoutubeCaptionsEnabled = it }
            "lyricsProviderOrder", "lyricsEnabledProviders" -> {
                val providers = value.split(",")
                val valid = LyricsProvider.userConfigurable.map { it.name }
                if (arg.startsWith("lyricsProviderOrder ")) {
                    if (providers.sorted() == valid.sorted()) lyricsProviderOrder = value
                } else if (value == "NONE" || providers.all { it in valid }) {
                    lyricsEnabledProviders = value
                }
            }
            "lyricsShowTranslations" -> value.toBooleanStrictOrNull()?.let { lyricsShowTranslations = it }
            "lyricsRomanizationEnabled" -> value.toBooleanStrictOrNull()?.let { lyricsRomanizationEnabled = it }
            "lyricsAiSkipLanguages" -> {
                val tags = value.split(',').filter { it.isNotBlank() && it != "NONE" }.distinct()
                if (tags.all { tag -> translationLanguages.any { it.tag == tag } }) lyricsAiSkipLanguages = tags.joinToString(",")
            }
            "lyricsAiTranslationEnabled" -> value.toBooleanStrictOrNull()?.let {
                lyricsAiTranslationEnabled = it
                if (it) lyricsShowTranslations = true
            }
            "lyricsAiActivationMode" -> if (value in setOf("Automatic", "Manual")) lyricsAiActivationMode = value
            "lyricsAiTranslationMode" -> if (value in setOf("Literal", "Transcribed") && !directTranslationProvider(lyricsAiProvider)) {
                lyricsAiTranslationMode = value
            }
            "lyricsAiTargetLanguage" -> if (value == "device" || translationLanguages.any { it.tag == value }) lyricsAiTargetLanguage = value
            "lyricsDeepLFormality" -> if (value in setOf("default", "prefer_more", "prefer_less")) lyricsDeepLFormality = value
            "lyricsAiProvider" -> AiProviderPresets.all.firstOrNull { it.id == value }?.let { selected ->
                setLyricsAiApiKey(lyricsAiProvider, lyricsAiApiKeyFor(lyricsAiProvider))
                lyricsAiProvider = selected.id
                if (selected.id != "OpenRouter") lyricsOpenRouterOAuthSession = ""
                if (selected.endpoint.isNotBlank()) lyricsAiBaseUrl = selected.endpoint
                lyricsAiModel = selected.defaultModel
                if (directTranslationProvider(selected.id)) lyricsAiTranslationMode = "Literal"
            }
            "floatingLyricsWordAnimation" -> if (value in setOf("SWEEP", "GLOW", "LIFT", "NONE")) floatingLyricsWordAnimation = value
            "floatingLyricsActiveLinePosition" -> value.toIntOrNull()?.let { floatingLyricsActiveLinePosition = it.coerceIn(5, 50) / 100f }
            "floatingLyricsLineSpacing" -> value.toIntOrNull()?.let { floatingLyricsLineSpacing = it.coerceIn(0, 40) }
            "floatingLyricsRomanizationTextSize" -> value.toIntOrNull()?.let { floatingLyricsRomanizationTextSize = it.coerceIn(8, 30) }
            "floatingLyricsTranslationTextSize" -> value.toIntOrNull()?.let { floatingLyricsTranslationTextSize = it.coerceIn(8, 30) }
            "floatingLyricsEnabled" -> value.toBooleanStrictOrNull()?.let { floatingLyricsEnabled = it }
            "floatingLyricsClickThrough" -> value.toBooleanStrictOrNull()?.let { floatingLyricsClickThrough = it }
            "floatingLyricsAlwaysShowControls" -> value.toBooleanStrictOrNull()?.let { floatingLyricsAlwaysShowControls = it }
            "floatingLyricsBarAtTop" -> value.toBooleanStrictOrNull()?.let { floatingLyricsBarAtTop = it }
            "floatingLyricsHideWhenPaused" -> value.toBooleanStrictOrNull()?.let { floatingLyricsHideWhenPaused = it }
            "floatingLyricsActiveLineZoom" -> value.toBooleanStrictOrNull()?.let { floatingLyricsActiveLineZoom = it }
            "floatingLyricsTextOutline" -> value.toBooleanStrictOrNull()?.let { floatingLyricsTextOutline = it }
            "minimumSongDurationSeconds" -> value.toIntOrNull()?.let {
                minimumSongDurationSeconds = it.coerceIn(15, 180)
                BlockedContent.contentFiltersChanged()
            }
            "historyDuration" -> value.toIntOrNull()?.let { historyDuration = it.coerceIn(5, 60).toFloat() }
            "crossfadeDuration" -> value.toIntOrNull()?.let { crossfadeDuration = it.coerceIn(1, 15).toFloat() }
            "globalLyricsOffsetMs" -> value.toIntOrNull()?.let { globalLyricsOffsetMs = it.coerceIn(-10000, 10000) }
            "floatingLyricsTextSize" -> value.toIntOrNull()?.let { floatingLyricsTextSize = it.coerceIn(12, 48) }
            "floatingLyricsBackgroundOpacity" -> value.toIntOrNull()?.let { floatingLyricsBackgroundOpacity = it.coerceIn(0, 100) / 100f }
            "loudnessLevel" -> LoudnessLevel.entries.find { it.name == value }?.let { loudnessLevel = it }
            "resumeOnOpenMode" -> ResumeOnOpenMode.entries.find { it.name == value }?.let { resumeOnOpenMode = it }
            "appLayout" -> AppLayout.entries.find { it.name == value }?.let { appLayout = it }
            "audioQuality" -> if (value in setOf("AUTO", "LOW", "HIGH")) audioQuality = value
            "explicitFilter" -> if (value in setOf("ALL", "HIDE", "ONLY")) {
                hideExplicit = value == "HIDE"
                explicitOnly = value == "ONLY"
                BlockedContent.contentFiltersChanged()
            }
            "varispeed" -> value.toBooleanStrictOrNull()?.let {
                varispeed = it
                if (it) PlayerState.setPlaybackPitch(playbackSpeed)
            }
            "playbackSpeed" -> value.toFloatOrNull()?.let {
                PlayerState.setPlaybackSpeed(it)
                if (varispeed) PlayerState.setPlaybackPitch(playbackSpeed)
            }
            "playbackPitch" -> if (!varispeed) value.toFloatOrNull()?.let(PlayerState::setPlaybackPitch)
            "queueWidth" -> value.toFloatOrNull()?.let { desktopQueuePaneWidth = it.coerceIn(280f, 1200f) }
            "lyricsWidth" -> value.toFloatOrNull()?.let { desktopLyricsPaneWidth = it.coerceIn(280f, 1200f) }
            "density" -> value.toFloatOrNull()?.let { densityScaleFactor = it.coerceIn(0.75f, 2f) }
            "bottomNav" -> forceBottomNavBar = value.toBoolean()
            "floatingSearch" -> floatingSearch = value.toBoolean()
            "multiline" -> multilineSongTitles = value.toBoolean()
            "swipeToSong" -> swipeToSong = value.toBoolean()
            "swipeToRemoveSong" -> swipeToRemoveSong = value.toBoolean()
            "hidePlaylistRecommendations" -> hidePlaylistRecommendations = value.toBoolean()
            "playlistEditLock" -> playlistEditLock = value.toBoolean()
            "showTop" -> showTopPlaylist = value.toBoolean()
            "showCached" -> showCachedPlaylist = value.toBoolean()
            "showUploaded" -> showUploadedPlaylist = value.toBoolean()
            "showLiked" -> showLikedPlaylist = value.toBoolean()
            "showDownloads" -> showDownloadedPlaylist = value.toBoolean()
            "taskbar" -> showTaskbarProgress = value.toBoolean()
            "neutralLyrics" -> lyricsNeutralColor = value.toBoolean()
            "lyricsPosition" -> if (value in setOf("LEFT", "CENTER", "RIGHT")) lyricsTextPosition = value
            "captionPosition" -> if (value in setOf("LEFT", "CENTER", "RIGHT")) activeLyricsTextPosition = value
            "captionTop" -> activeLyricsAboveArtwork = value.toBoolean()
            "pauseSearch" -> pauseSearchHistory = value.toBoolean()
            "hideRecent" -> hideRecentSearches = value.toBoolean()
            "autoScroll" -> lyricsAutoScroll = value.toBoolean()
            "tapSeek" -> lyricsClickToSeek = value.toBoolean()
            "caption" -> showLyricsOnPlayer = value.toBoolean()
            "seekSeconds" -> value.toIntOrNull()?.let { seekDurationSeconds = it.coerceIn(5, 30) }
            "lyricsSize" -> value.toFloatOrNull()?.let { lyricsTextSize = it.coerceIn(10f, 40f) }
            "lineSpacing" -> value.toFloatOrNull()?.let { lyricsLineSpacing = it.coerceIn(1f, 2.5f) }
            "thickness" -> value.toFloatOrNull()?.let { sliderTrackThicknessDp = it.coerceIn(2f, 10f) }
            "theme" -> themeMode = when (value) {
                "pure_black" -> ThemeMode.PURE_BLACK
                "dark" -> ThemeMode.DARK
                "light" -> ThemeMode.LIGHT
                else -> ThemeMode.AUTO
            }
            "dynamic" -> dynamicTheme = value.toBoolean()
            "close" -> minimizeToTrayOnClose = value.toBoolean()
            "minimize" -> hideToTrayOnMinimize = value.toBoolean()
            "toggle" -> desktopTrayToggleOnClick = value.toBoolean()
            "wave" -> sliderStyle = if (value.toBoolean()) SliderStyle.WAVY else SliderStyle.DEFAULT
        }
    }

    fun publish() = with(Settings.shared) {
        if (window == null && UiState.showSettings) show("desktop")
        val state = buildJsonObject {
            put("advanced", buildJsonObject {
                put("audioNormalization", audioNormalization)
                put("skipSilence", skipSilence)
                put("keepPausedOnSongChange", keepPausedOnSongChange)
                put("autoSkipNextOnError", autoSkipNextOnError)
                put("crossfadeEnabled", crossfadeEnabled)
                put("crossfadeGapless", crossfadeGapless)
                put("useLegacyShuffle", useLegacyShuffle)
                put("persistentQueue", persistentQueue)
                put("persistentShuffleAcrossQueues", persistentShuffleAcrossQueues)
                put("preventDuplicateTracksInQueue", preventDuplicateTracksInQueue)
                put("rememberShuffleAndRepeat", rememberShuffleAndRepeat)
                put("hideShortSongs", hideShortSongs)
                put("hideVideoSongs", hideVideoSongs)
                put("hideNonMusicalVideos", hideNonMusicalVideos)
                put("blockAiSlopArtists", blockAiSlopArtists)
                put("pauseListenHistory", pauseListenHistory)
                put("historyPlaylistsEnabled", historyPlaylistsEnabled)
                put("queueYouTubeHistoryWhenOffline", queueYouTubeHistoryWhenOffline)
                put("songCacheEnabled", songCacheEnabled)
                put("autoDownloadOnLike", autoDownloadOnLike)
                put("autoDownloadSavedCollections", autoDownloadSavedCollections)
                put("preferWordSyncedLyrics", preferWordSyncedLyrics)
                put("lyricsYoutubeCaptionsEnabled", lyricsYoutubeCaptionsEnabled)
                put("lyricsProviderOrder", LyricsProvider.parseUserOrderFromStoredCsv(lyricsProviderOrder).joinToString(",") { it.name })
                put("lyricsEnabledProviders", LyricsProvider.parseEnabledFromStoredCsv(lyricsEnabledProviders).joinToString(",") { it.name })
                put("lyricsShowTranslations", lyricsShowTranslations)
                put("lyricsRomanizationEnabled", lyricsRomanizationEnabled)
                put("lyricsAiSkipLanguages", lyricsAiSkipLanguages)
                put("lyricsAiTranslationEnabled", lyricsAiTranslationEnabled)
                put("lyricsAiActivationMode", lyricsAiActivationMode)
                put("lyricsAiTranslationMode", lyricsAiTranslationMode)
                put("lyricsAiTargetLanguage", lyricsAiTargetLanguage)
                put("lyricsDeepLFormality", lyricsDeepLFormality)
                put("lyricsAiProvider", AiProviderPresets.find(lyricsAiProvider)?.id ?: lyricsAiProvider)
                put("lyricsAiConfigured", translationConfigured())
                put("lyricsTranslationLanguages", buildJsonArray {
                    translationLanguages.forEach {
                        add(buildJsonObject {
                            put("id", it.tag)
                            put("label", it.displayName ?: it.tag)
                        })
                    }
                })
                put("floatingLyricsWordAnimation", floatingLyricsWordAnimation)
                put("floatingLyricsActiveLinePosition", floatingLyricsActiveLinePosition)
                put("floatingLyricsLineSpacing", floatingLyricsLineSpacing)
                put("floatingLyricsRomanizationTextSize", floatingLyricsRomanizationTextSize)
                put("floatingLyricsTranslationTextSize", floatingLyricsTranslationTextSize)
                put("floatingLyricsEnabled", floatingLyricsEnabled)
                put("floatingLyricsClickThrough", floatingLyricsClickThrough)
                put("floatingLyricsAlwaysShowControls", floatingLyricsAlwaysShowControls)
                put("floatingLyricsBarAtTop", floatingLyricsBarAtTop)
                put("floatingLyricsHideWhenPaused", floatingLyricsHideWhenPaused)
                put("floatingLyricsActiveLineZoom", floatingLyricsActiveLineZoom)
                put("floatingLyricsTextOutline", floatingLyricsTextOutline)
                put("minimumSongDurationSeconds", minimumSongDurationSeconds)
                put("historyDuration", historyDuration)
                put("crossfadeDuration", crossfadeDuration)
                put("globalLyricsOffsetMs", globalLyricsOffsetMs)
                put("floatingLyricsTextSize", floatingLyricsTextSize)
                put("floatingLyricsBackgroundOpacity", floatingLyricsBackgroundOpacity)
                put("loudnessLevel", loudnessLevel.name)
                put("resumeOnOpenMode", resumeOnOpenMode.name)
                put("appLayout", if (appLayout in setOf(AppLayout.FOCUSED, AppLayout.DYNAMIC)) "FOCUSED" else "EXPRESS")
                put("audioQuality", audioQuality)
                put("varispeed", varispeed)
                put("playbackSpeed", playbackSpeed)
                put("playbackPitch", playbackPitch)
                put("explicitFilter", if (explicitOnly) "ONLY" else if (hideExplicit) "HIDE" else "ALL")
            })
            put("density", densityScaleFactor)
            put("topPlayer", appLayout.name in setOf("FOCUSED", "DYNAMIC"))
            put("bottomNav", forceBottomNavBar)
            put("floatingSearch", floatingSearch)
            put("multiline", multilineSongTitles)
            put("playlistEditLock", playlistEditLock)
            put("swipeToSong", swipeToSong)
            put("swipeToRemoveSong", swipeToRemoveSong)
            put("hidePlaylistRecommendations", hidePlaylistRecommendations)
            put("showTop", showTopPlaylist)
            put("showCached", showCachedPlaylist)
            put("showUploaded", showUploadedPlaylist)
            put("showLiked", showLikedPlaylist)
            put("showDownloads", showDownloadedPlaylist)
            put("queueWidth", desktopQueuePaneWidth)
            put("lyricsWidth", desktopLyricsPaneWidth)
            put("taskbar", showTaskbarProgress)
            put("font", appFont.name)
            put("fontRevision", DesktopFontManager.revision)
            put("fontPath", DesktopFontManager.flutterFontPath(appFont))
            put("neutralLyrics", lyricsNeutralColor)
            put("captionTop", activeLyricsAboveArtwork)
            put("captionPosition", activeLyricsTextPosition.uppercase())
            put("theme", themeMode.name)
            put("dynamic", dynamicTheme)
            put("close", minimizeToTrayOnClose)
            put("minimize", hideToTrayOnMinimize)
            put("toggle", desktopTrayToggleOnClick)
            put("slider", sliderStyle.name)
            put("thickness", sliderTrackThicknessDp)
            put("pauseSearch", pauseSearchHistory)
            put("hideRecent", hideRecentSearches)
            put("seekSeconds", seekDurationSeconds)
            put("autoScroll", lyricsAutoScroll)
            put("tapSeek", lyricsClickToSeek)
            put("caption", showLyricsOnPlayer)
            put("lyricsPosition", lyricsTextPosition.uppercase())
            put("lyricsSize", lyricsTextSize)
            put("lineSpacing", lyricsLineSpacing)
            put("seed", parseThemeSeedColor(selectedThemeColor).toArgb())
            put("material", materialYouEnabled)
        }.toString()
        if (previous != state) {
            emit("""{"settings":$state}""")
            previous = state
        }
    }
}
