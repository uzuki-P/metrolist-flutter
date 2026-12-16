package com.metrolist.desktop

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.awt.ComposeWindow
import com.metrolist.desktop.input.DesktopShortcutLayer
import com.metrolist.desktop.state.app.UiState
import com.metrolist.desktop.state.playback.PlayerState
import com.metrolist.desktop.ui.components.VideoFullscreenOverlay
import com.metrolist.desktop.ui.theme.MetrolistTheme
import com.metrolist.shared.settings.Settings
import java.awt.EventQueue
import java.awt.event.WindowAdapter
import java.awt.event.WindowEvent
import javax.swing.JFrame

// Keep decoded frames in the engine. Flutter only requests a viewer.
internal object FlutterVideo {
    private var window: ComposeWindow? = null

    fun toggle() {
        if (window != null) return close()
        val track = PlayerState.currentTrack ?: return
        if (!Settings.shared.musicVideoPlaybackEnabled || track.id.startsWith("local_")) return
        val frame = ComposeWindow()
        frame.title = "Metrolist Video"
        frame.defaultCloseOperation = JFrame.DO_NOTHING_ON_CLOSE
        frame.setSize(960, 600)
        frame.setLocationRelativeTo(null)
        frame.addWindowListener(object : WindowAdapter() {
            override fun windowClosing(e: WindowEvent) = close()
        })
        window = frame
        PlayerState.enterExpanded()
        PlayerState.requestVideoMode()
        UiState.showVideoFullscreen = true
        PlayerState.setVideoWindowVisible(true)
        val fullscreen = {
            val screen = frame.graphicsConfiguration.device
            screen.fullScreenWindow = if (screen.fullScreenWindow == frame) null else frame
        }
        frame.setContent {
            MetrolistTheme {
                DesktopShortcutLayer(
                    isPlaybackBackgroundFocused = { true },
                    onForward = {},
                    toggleWindowFullscreen = fullscreen,
                ) {
                    if (!UiState.showVideoFullscreen || PlayerState.currentTrack == null || !PlayerState.isExpanded) {
                        LaunchedEffect(Unit) { EventQueue.invokeLater { if (window === frame) close() } }
                    } else if (PlayerState.isVideoAvailable) {
                        VideoFullscreenOverlay(MaterialTheme.colorScheme, fullscreen)
                    } else {
                        Text(if (PlayerState.isVideoResolving) "Loading video..." else "Video unavailable")
                    }
                }
            }
        }
        frame.isVisible = true
    }

    fun close() {
        val frame = window ?: return
        window = null
        val screen = frame.graphicsConfiguration.device
        if (screen.fullScreenWindow == frame) screen.fullScreenWindow = null
        PlayerState.setVideoWindowVisible(false)
        PlayerState.closeVideoViewer()
        PlayerState.exitExpanded()
        frame.dispose()
    }
}
