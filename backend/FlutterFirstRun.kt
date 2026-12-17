package com.metrolist.desktop

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.awt.ComposePanel
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import coil3.compose.setSingletonImageLoaderFactory
import com.metrolist.desktop.input.desktopScrollConfig
import com.metrolist.desktop.state.app.AppState
import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.desktop.ui.screens.DesktopOnboarding
import com.metrolist.desktop.ui.theme.MetrolistTheme
import com.metrolist.desktop.utils.DesktopImageLoader
import com.metrolist.desktop.utils.SentryManager
import com.metrolist.desktop.utils.saveImage
import com.metrolist.shared.generated.resources.Res
import com.metrolist.shared.generated.resources.lyrics_share_filename
import com.metrolist.shared.generated.resources.lyrics_share_save_image
import com.metrolist.shared.settings.DensityScale
import com.metrolist.shared.settings.Settings
import com.metrolist.shared.ui.components.lyrics.LyricsShareDialog
import com.metrolist.shared.ui.utils.LocalMouseScrollFactors
import com.metrolist.shared.ui.utils.desktopMouseScrollFactors
import com.metrolist.shared.utils.isCrashReportingAvailable
import java.awt.EventQueue
import java.awt.Frame
import java.awt.GraphicsEnvironment
import java.awt.event.WindowAdapter
import java.awt.event.WindowEvent
import javax.swing.JFrame
import org.jetbrains.compose.resources.stringResource

private var onboardingFrame: JFrame? = null
private var lyricsFrame: JFrame? = null
private var roomFrame: JFrame? = null
private var castFrame: JFrame? = null
private var lyricsToolsFrame: JFrame? = null

private fun JFrame.raiseWindow() {
    extendedState = Frame.NORMAL
    toFront()
    requestFocus()
}

private fun flutterFrame(title: String, width: Int, height: Int, content: @Composable (JFrame) -> Unit): JFrame {
    val frame = JFrame(title)
    frame.defaultCloseOperation = JFrame.DISPOSE_ON_CLOSE
    frame.addWindowListener(object : WindowAdapter() {
        override fun windowClosed(e: WindowEvent) {
            if (onboardingFrame === frame) onboardingFrame = null
            if (roomFrame === frame) roomFrame = null
            if (castFrame === frame) castFrame = null
            if (lyricsToolsFrame === frame) lyricsToolsFrame = null
            if (lyricsFrame === frame) lyricsFrame = null
        }
    })
    val bounds = GraphicsEnvironment.getLocalGraphicsEnvironment().maximumWindowBounds
    frame.setSize(minOf(width, bounds.width), minOf(height, bounds.height))
    frame.setLocationRelativeTo(null)
    val panel = ComposePanel()
    frame.contentPane.add(panel)
    panel.setContent {
        val system = LocalDensity.current
        val scale = DensityScale.fromValue(Settings.shared.densityScaleFactor).value
        CompositionLocalProvider(LocalDensity provides Density(system.density * scale, system.fontScale)) {
            CompositionLocalProvider(
                LocalMouseScrollFactors provides desktopMouseScrollFactors(LocalDensity.current),
                desktopScrollConfig(),
            ) {
                MetrolistTheme {
                    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surfaceContainer) {
                        content(frame)
                    }
                }
            }
        }
    }
    frame.isVisible = true
    frame.toFront()
    return frame
}

// Main.kt migrates existing profiles before starting the Flutter command loop.
internal fun showFlutterOnboarding(onLogin: () -> Unit) {
    EventQueue.invokeLater {
        val settings = Settings.shared
        if (settings.desktopOnboardingComplete) return@invokeLater
        onboardingFrame?.takeIf { it.isDisplayable }?.let {
            it.raiseWindow()
            return@invokeLater
        }
        onboardingFrame = flutterFrame("Metrolist Setup", 880, 760) { frame ->
            DesktopOnboarding { consent, openLogin ->
                EventQueue.invokeLater finish@{
                    if (!frame.isDisplayable || settings.desktopOnboardingComplete) return@finish
                    if (isCrashReportingAvailable()) SentryManager.setEnabled(consent)
                    settings.desktopOnboardingComplete = true
                    frame.dispose()
                    if (openLogin) onLogin()
                }
            }
        }
    }
}

// Pass only Cast callbacks. The separate device pairing flow stays out of this window.
internal fun showFlutterCast() {
    EventQueue.invokeLater {
        castFrame?.takeIf { it.isDisplayable }?.let {
            it.raiseWindow()
            return@invokeLater
        }
        castFrame = flutterFrame("Metrolist Cast", 460, 540) { frame ->
            com.metrolist.shared.ui.components.CastDeviceDialog(
                devices = PlayerState.castManager.devices.collectAsState().value,
                state = PlayerState.castManager.state.collectAsState().value,
                onDismiss = { EventQueue.invokeLater { frame.dispose() } },
                onStartDiscovery = PlayerState::startCastDiscovery,
                onStopDiscovery = PlayerState::stopCastDiscovery,
                onDeviceClick = PlayerState::castTo,
                onDisconnect = PlayerState::disconnectCast,
            )
        }
    }
}

internal fun showFlutterRoom() {
    EventQueue.invokeLater {
        roomFrame?.takeIf { it.isDisplayable }?.let {
            it.raiseWindow()
            return@invokeLater
        }
        roomFrame = flutterFrame("Metrolist Listen Together", 720, 700) { frame ->
            if (com.metrolist.shared.settings.Settings.shared.listenTogetherEnabled) {
                com.metrolist.desktop.ui.screens.ListenTogetherScreen(
                    com.metrolist.desktop.state.playback.ListenTogetherState.listenTogetherManager
                )
            } else androidx.compose.runtime.LaunchedEffect(Unit) { frame.dispose() }
        }
    }
}

internal fun showFlutterLyricsTools(trackId: String) {
    EventQueue.invokeLater {
        if (PlayerState.currentTrack?.id != trackId) return@invokeLater
        lyricsToolsFrame?.takeIf { it.isDisplayable }?.let {
            it.raiseWindow()
            return@invokeLater
        }
        lyricsToolsFrame = flutterFrame("Metrolist Lyrics tools", 520, 720) { frame ->
            com.metrolist.desktop.ui.components.DesktopLyricsContent(
                onClose = { EventQueue.invokeLater { frame.dispose() } },
                modifier = Modifier.fillMaxSize(),
            )
            com.metrolist.desktop.ui.components.LyricsSearchDialogs()
        }
    }
}

internal fun shareFlutterLyrics(text: String) {
    if (text.isBlank()) return
    EventQueue.invokeLater {
        val track = PlayerState.currentTrack ?: return@invokeLater
        val artwork = PlayerState.currentArtworkUrl
        lyricsFrame?.takeIf { it.isDisplayable }?.let {
            it.raiseWindow()
            return@invokeLater
        }
        lyricsFrame = flutterFrame("Metrolist Lyrics", 680, 960) { frame ->
            setSingletonImageLoaderFactory { DesktopImageLoader.create(it) }
            val title = stringResource(Res.string.lyrics_share_save_image)
            val filename = stringResource(Res.string.lyrics_share_filename)
            LyricsShareDialog(
                text = text,
                songId = track.id,
                title = track.title,
                artist = track.artists.joinToString { it.name },
                artworkUrl = artwork,
                isLocal = track.isLocal,
                exportLabel = title,
                onExport = { saveImage(it, title, filename) },
                onShareText = AppState::copyToClipboard,
                onDismiss = { EventQueue.invokeLater { frame.dispose() } },
            )
        }
    }
}

internal fun closeFlutterFirstRunWindows() {
    onboardingFrame?.dispose()
    onboardingFrame = null
    roomFrame?.dispose()
    roomFrame = null
    castFrame?.dispose()
    castFrame = null
    lyricsToolsFrame?.dispose()
    lyricsToolsFrame = null
    lyricsFrame?.dispose()
    lyricsFrame = null
}
