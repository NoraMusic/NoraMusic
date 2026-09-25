package top.mynora.noramusic

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import top.mynora.noramusic.lx.LxHostGateway
import top.mynora.noramusic.lx.LxRuntimeEventApi

class MainActivity : FlutterActivity() {
  private var gateway: LxHostGateway? = null
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    val messenger = flutterEngine.dartExecutor.binaryMessenger
    val eventApi = LxRuntimeEventApi(messenger)
    val host = LxHostGateway(applicationContext) { dto ->
      scope.launch { runCatching { eventApi.runtimeEvent(dto) } }
    }
    host.register(messenger)
    gateway = host
  }

  override fun onDestroy() {
    gateway?.dispose()
    gateway = null
    super.onDestroy()
  }
}
