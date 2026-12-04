package top.mynora.noramusic

import android.app.Application
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import top.mynora.noramusic.lx.LxHostGateway
import top.mynora.noramusic.lx.LxRuntimeEventApi
import top.mynora.noramusic.network.RequestBudgetApi
import top.mynora.noramusic.network.RequestBudgetHost

class NoraApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AudioServicePlugin.setEngineInitializer { engine ->
            engine.plugins.add(AudioEffectsPlugin())
            engine.plugins.add(AudioRoutePlugin())
            engine.plugins.add(AudioCachePlugin())
            engine.plugins.add(DownloadTagPlugin())
            engine.plugins.add(PlaybackRuntimePlugin())
            engine.plugins.add(CarBluetoothPlugin())
        }
    }
}

/** Native playback resources belong to the shared engine, including starts without an Activity. */
private class PlaybackRuntimePlugin : FlutterPlugin {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var gateway: LxHostGateway? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = binding.binaryMessenger
        RequestBudgetApi.setUp(messenger, RequestBudgetHost)
        val events = LxRuntimeEventApi(messenger)
        gateway = LxHostGateway(binding.applicationContext) { event ->
            scope.launch {
                if (gateway != null) runCatching { events.runtimeEvent(event) }
            }
        }.also { it.register(messenger) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        gateway?.dispose()
        gateway = null
        scope.cancel()
        RequestBudgetHost.cancelOwner("dart")
        RequestBudgetApi.setUp(binding.binaryMessenger, null)
    }
}
