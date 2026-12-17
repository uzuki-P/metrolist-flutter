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
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.settings.SliderStyle
import com.metrolist.shared.settings.ThemeMode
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

    fun update(arg: String) = with(Settings.shared) {
        val value = arg.substringAfter(' ')
        when (arg.substringBefore(' ')) {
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
