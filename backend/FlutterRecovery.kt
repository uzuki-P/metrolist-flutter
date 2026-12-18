package com.metrolist.desktop

import com.metrolist.desktop.state.playback.PlayerState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

internal class FlutterRecovery(private val scope: CoroutineScope) {
    private var retry: Job? = null
    private var attempted: Long? = null

    private var replacement: Long? = null
    private var pendingSeek: (() -> Boolean)? = null

    val waitingForSeek: Boolean
        get() = retry?.isActive == true && pendingSeek?.invoke() == true

    fun seek(position: Long) {
        // Avoid a second decoder seek while the first one is blocked on the network.
        if (waitingForSeek && attempted == PlayerState.explicitPlaybackGeneration) {
            replacement = position
            return
        }
        // The decoder can stop while an earlier seek is waiting for connectivity.
        val playing = PlayerState.isPlaying || waitingForSeek
        PlayerState.seekToPosition(position)
        retry?.cancel()
        if (playing && !PlayerState.isLiveStream) schedule(position)
    }

    fun observeFailure() {
        if (PlayerState.showPlayerError && retry?.isActive != true &&
            PlayerState.flutterFailureGeneration == PlayerState.explicitPlaybackGeneration &&
            attempted != PlayerState.explicitPlaybackGeneration
        ) schedule(null)
    }

    private fun schedule(target: Long?) {
        val track = PlayerState.currentTrack ?: return
        val generation = PlayerState.explicitPlaybackGeneration
        val entry = PlayerState.queue.state.value.let { it.entries.getOrNull(it.currentIndex)?.key }
        fun current(): Boolean {
            val queue = PlayerState.queue.state.value
            return PlayerState.explicitPlaybackGeneration == generation &&
                PlayerState.currentTrack?.id == track.id && queue.entries.getOrNull(queue.currentIndex)?.key == entry
        }
        replacement = null
        pendingSeek = if (target != null) ::current else null
        val started = System.nanoTime()
        fun reached(): Boolean {
            if (target == null) return !PlayerState.showPlayerError
            if (replacement != null) return false
            val elapsed = (System.nanoTime() - started) / 1_000_000
            return PlayerState.player.currentPlaybackPositionMs() in (target + 300)..(target + 1500 + elapsed * 3)
        }
        retry = scope.launch {
            // The decoder echoes an in-flight seek before any audio has played there.
            delay(if (target == null) 2000 else 5000)
            if (!current() || reached()) return@launch
            attempted = generation
            // A VM or app firewall can block the service while the OS still reports a connection.
            var offline = false
            repeat(20) {
                if (!current() || reached()) return@launch
                val online = reachable()
                if (!current() || reached()) return@launch
                if (!online) offline = true
                else if (offline || PlayerState.showPlayerError || target != null) {
                    System.err.println("Retrying Flutter stream after " + if (target == null) "load failure" else "unconfirmed seek")
                    PlayerState.retryFlutterStream(replacement ?: target)
                    return@launch
                } else return@launch
                delay(3000)
            }
        }
    }

    private suspend fun reachable() = withContext(Dispatchers.IO) {
        val connection = URI("https://music.youtube.com/").toURL().openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "HEAD"
            connection.connectTimeout = 2500
            connection.readTimeout = 2500
            connection.useCaches = false
            connection.responseCode in 200..399
        } catch (_: IOException) {
            false
        } finally {
            connection.disconnect()
        }
    }

    fun close() = retry?.cancel()
}
