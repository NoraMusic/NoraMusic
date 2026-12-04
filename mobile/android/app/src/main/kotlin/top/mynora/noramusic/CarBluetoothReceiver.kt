package top.mynora.noramusic

import android.bluetooth.BluetoothA2dp
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRouter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.ryanheise.audioservice.AudioService
import io.flutter.plugin.common.MethodChannel

class CarBluetoothReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED ||
            !CarBluetoothDevices.hasPermission(context)) return
        val device = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
        } ?: return

        when (intent.getIntExtra(BluetoothProfile.EXTRA_STATE, -1)) {
            BluetoothProfile.STATE_CONNECTED ->
                CarBluetoothPlayback.connected(context.applicationContext, device.address)
            BluetoothProfile.STATE_DISCONNECTING, BluetoothProfile.STATE_DISCONNECTED ->
                CarBluetoothPlayback.disconnected(device.address)
        }
    }
}

/** One attempt per connection, with the actual media output checked again before playback. */
internal object CarBluetoothPlayback {
    private const val OUTPUT_WAIT_MS = 8_000L
    private const val REQUEST_AGE_MS = 40_000L
    private val handler = Handler(Looper.getMainLooper())
    private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
    private var channel: MethodChannel? = null
    private var nextRequest = 0
    private var connectedAddress: String? = null
    private var pending: Request? = null

    private class Request(val id: Int, val context: Context, val address: String) {
        val created = SystemClock.elapsedRealtime()
        var serviceReady = false
        var dispatched = false
    }

    fun connected(context: Context, address: String) {
        if (CarBluetoothDevices.selectedAddress(context) != address ||
            connectedAddress == address) return
        connectedAddress = address
        val request = Request(++nextRequest, context, address)
        pending = request
        if (!AudioService.startForPlayback(context) {
                if (pending === request) {
                    request.serviceReady = true
                    dispatch(request)
                }
            }) {
            pending = null
        }
    }

    fun disconnected(address: String) {
        if (connectedAddress == address) connectedAddress = null
        if (pending?.address == address) pending = null
    }

    fun selectionChanged() {
        connectedAddress = null
        pending = null
    }

    fun attach(channel: MethodChannel) {
        this.channel = channel
        pending?.let(::dispatch)
    }

    fun detach(channel: MethodChannel) {
        if (this.channel !== channel) return
        this.channel = null
        pending = null
    }

    fun canResume(id: Int?): Boolean {
        val request = pending ?: return false
        return request.id == id && request.dispatched &&
            SystemClock.elapsedRealtime() - request.created < REQUEST_AGE_MS &&
            isCarOutput(request)
    }

    private fun dispatch(request: Request) {
        val target = channel ?: return
        if (pending !== request || request.dispatched || !request.serviceReady) return
        if (SystemClock.elapsedRealtime() - request.created >= OUTPUT_WAIT_MS) {
            pending = null
            return
        }
        if (!isCarOutput(request)) {
            handler.postDelayed({ dispatch(request) }, 250)
            return
        }
        request.dispatched = true
        target.invokeMethod("resume", request.id, object : MethodChannel.Result {
            override fun success(result: Any?) = finish(request)
            override fun error(code: String, message: String?, details: Any?) = finish(request)
            override fun notImplemented() = finish(request)
        })
    }

    private fun finish(request: Request) {
        if (pending === request) pending = null
    }

    private fun isCarOutput(request: Request): Boolean {
        val context = request.context
        if (CarBluetoothDevices.selectedAddress(context) != request.address ||
            !CarBluetoothDevices.hasPermission(context)) return false
        return try {
            if (Build.VERSION.SDK_INT >= 33) {
                val audio = context.getSystemService(AudioManager::class.java) ?: return false
                val output = audio.getAudioDevicesForAttributes(attributes).singleOrNull()
                    ?: return false
                if (output.type != AudioDeviceInfo.TYPE_BLUETOOTH_A2DP) return false
                if (output.address.isNotBlank()) return output.address.equals(request.address, true)
            }
            // On older Android versions MediaRouter exposes the selected output by name.
            val route = context.getSystemService(MediaRouter::class.java)
                ?.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO) ?: return false
            if (route.deviceType != MediaRouter.RouteInfo.DEVICE_TYPE_BLUETOOTH) return false
            val names = CarBluetoothDevices.paired(context)
                .filter { it["name"].equals(route.name.toString(), ignoreCase = true) }
            names.singleOrNull()?.get("id") == request.address
        } catch (_: SecurityException) {
            false
        } catch (_: IllegalStateException) {
            false
        }
    }
}
