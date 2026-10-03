package top.mynora.noramusic

import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRouter
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Publishes the selected local media output without persisting hardware IDs. */
class AudioRoutePlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var context: Context? = null
    private var audioManager: AudioManager? = null
    private var mediaRouter: MediaRouter? = null
    private var registered = false

    private val handler = Handler(Looper.getMainLooper())
    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<AudioDeviceInfo>) {
            emitCurrent()
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<AudioDeviceInfo>) {
            emitCurrent()
        }
    }

    private val routeCallback = object : MediaRouter.SimpleCallback() {
        override fun onRouteSelected(
            router: MediaRouter,
            type: Int,
            route: MediaRouter.RouteInfo,
        ) = emitCurrent()

        override fun onRouteUnselected(
            router: MediaRouter,
            type: Int,
            route: MediaRouter.RouteInfo,
        ) = emitCurrent()

        override fun onRouteChanged(router: MediaRouter, route: MediaRouter.RouteInfo) {
            emitCurrent()
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        audioManager = context?.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        mediaRouter = context?.getSystemService(Context.MEDIA_ROUTER_SERVICE) as? MediaRouter
        methodChannel = MethodChannel(binding.binaryMessenger, "noramusic/audio_routes")
        methodChannel?.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, "noramusic/audio_route_events")
        eventChannel?.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        unregister()
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        context = null
        audioManager = null
        mediaRouter = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "current") {
            result.notImplemented()
            return
        }
        result.success(currentRoute())
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        register()
        emitCurrent()
    }

    override fun onCancel(arguments: Any?) {
        unregister()
        eventSink = null
    }

    private fun register() {
        if (registered) return
        registered = true
        audioManager?.registerAudioDeviceCallback(deviceCallback, handler)
        mediaRouter?.addCallback(MediaRouter.ROUTE_TYPE_LIVE_AUDIO, routeCallback)
    }

    private fun unregister() {
        if (!registered) return
        registered = false
        audioManager?.unregisterAudioDeviceCallback(deviceCallback)
        mediaRouter?.removeCallback(routeCallback)
    }

    private fun emitCurrent() {
        val snapshot = currentRoute() ?: return
        handler.post { eventSink?.success(snapshot) }
    }

    private fun currentRoute(): Map<String, Any> {
        val route = mediaRouter?.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO)
        val routeName = route?.name?.toString()?.trim().orEmpty()
        val devices = audioManager?.getDevices(AudioManager.GET_DEVICES_OUTPUTS).orEmpty()
        val namedDevice = devices.firstOrNull {
            routeName.isNotEmpty() &&
                it.productName?.toString()?.trim()?.equals(routeName, ignoreCase = true) == true
        }
        if (route?.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE &&
            namedDevice == null
        ) {
            val name = routeName.ifEmpty { "远程输出" }
            return mapOf(
                "kind" to RouteKind.remote.name,
                "key" to routeKey(RouteKind.remote, name, routeId(route)),
                "name" to name,
                "remote" to true,
            )
        }
        val device = chooseDevice(
            devices,
            routeName,
            route?.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_LOCAL,
        )
        val kind = deviceKind(device)
        val name = when {
            routeName.isNotEmpty() && routeName != "手机" -> routeName
            device?.productName?.toString()?.trim()?.isNotEmpty() == true ->
                device.productName.toString().trim()
            else -> defaultName(kind)
        }
        return mapOf(
            "kind" to kind.name,
            "key" to routeKey(kind, name, routeId(route)),
            "name" to name,
            "remote" to (route?.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE),
        )
    }

    private fun chooseDevice(
        devices: Array<out AudioDeviceInfo>,
        routeName: String,
        localRoute: Boolean,
    ): AudioDeviceInfo? {
        val named = devices.firstOrNull {
            routeName.isNotEmpty() &&
                it.productName?.toString()?.trim()?.equals(routeName, ignoreCase = true) == true
        }
        if (named != null) return named
        if (localRoute) {
            devices.firstOrNull {
                it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER ||
                    it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE
            }?.let { return it }
        }
        return devices.maxByOrNull { priority(it.type) }
    }

    private fun priority(type: Int): Int = when (type) {
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER,
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_HEADSET,
        -> 3
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE,
        -> 2
        else -> 1
    }

    private fun deviceKind(device: AudioDeviceInfo?): RouteKind = when (device?.type) {
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE,
        -> RouteKind.builtinSpeaker
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER,
        -> RouteKind.bluetooth
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        -> RouteKind.wiredHeadphone
        AudioDeviceInfo.TYPE_USB_ACCESSORY,
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_HEADSET,
        -> RouteKind.usb
        else -> RouteKind.unknown
    }

    private fun normalize(value: String): String = value
        .lowercase()
        .replace(Regex("[^a-z0-9\\u4e00-\\u9fff]+"), "-")
        .trim('-')
        .ifEmpty { "unknown" }

    private fun routeKey(kind: RouteKind, name: String, routeId: String?): String {
        val normalizedRouteId = routeId?.trim().orEmpty()
        return if (normalizedRouteId.isNotEmpty()) {
            "${kind.name}:route:${normalize(normalizedRouteId)}"
        } else {
            "${kind.name}:name:${normalize(name)}"
        }
    }

    // The framework MediaRouter API does not expose a public route ID on all
    // Android releases. Use it when an OEM exposes the method, otherwise keep
    // the normalized kind/name fallback without persisting a hardware address.
    private fun routeId(route: MediaRouter.RouteInfo?): String? = route?.let {
        runCatching {
            it.javaClass.methods.firstOrNull { method ->
                method.name == "getId" && method.parameterTypes.isEmpty()
            }?.invoke(it) as? String
        }.getOrNull()
    }

    private fun defaultName(kind: RouteKind): String = when (kind) {
        RouteKind.builtinSpeaker -> "手机扬声器"
        RouteKind.bluetooth -> "蓝牙设备"
        RouteKind.wiredHeadphone -> "有线耳机"
        RouteKind.usb -> "USB 音频设备"
        RouteKind.remote -> "远程输出"
        RouteKind.unknown -> "未知输出"
    }

    private enum class RouteKind {
        builtinSpeaker,
        bluetooth,
        wiredHeadphone,
        usb,
        remote,
        unknown,
    }
}
