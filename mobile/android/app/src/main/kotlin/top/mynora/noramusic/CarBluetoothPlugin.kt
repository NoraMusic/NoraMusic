package top.mynora.noramusic

import android.Manifest
import android.bluetooth.BluetoothManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

internal class CarBluetoothPlugin :
    FlutterPlugin, ActivityAware, PluginRegistry.RequestPermissionsResultListener {
    private lateinit var context: Context
    private lateinit var settings: MethodChannel
    private lateinit var requests: MethodChannel
    private var activityBinding: ActivityPluginBinding? = null
    private var permissionResult: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        settings = MethodChannel(binding.binaryMessenger, "noramusic/car_bluetooth")
        settings.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "selectedDevice" -> result.success(CarBluetoothDevices.selected(context))
                    "requestPermission" -> requestPermission(result)
                    "pairedDevices" -> result.success(CarBluetoothDevices.paired(context))
                    "selectDevice" -> {
                        CarBluetoothDevices.select(context, call.arguments as String?)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) {
                result.error("PERMISSION", "需要附近设备权限", null)
            } catch (_: IllegalStateException) {
                result.error("BLUETOOTH_OFF", "请开启手机蓝牙并配对车机", null)
            } catch (_: IllegalArgumentException) {
                result.error("NOT_PAIRED", "这台设备已取消配对", null)
            }
        }
        requests = MethodChannel(binding.binaryMessenger, "noramusic/playback_requests")
        requests.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    CarBluetoothPlayback.attach(requests)
                    result.success(null)
                }
                "canResume" -> result.success(CarBluetoothPlayback.canResume(call.arguments as? Int))
                else -> result.notImplemented()
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        CarBluetoothPlayback.detach(requests)
        settings.setMethodCallHandler(null)
        requests.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    override fun onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges()
        permissionResult?.success(false)
        permissionResult = null
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (CarBluetoothDevices.hasPermission(context)) {
            result.success(true)
            return
        }
        val activity = activityBinding?.activity
        if (activity == null || permissionResult != null) {
            result.success(false)
            return
        }
        permissionResult = result
        try {
            activity.requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PERMISSION_REQUEST)
        } catch (error: RuntimeException) {
            permissionResult = null
            throw error
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        permissionResult?.success(CarBluetoothDevices.hasPermission(context))
        permissionResult = null
        return true
    }

    private companion object {
        const val PERMISSION_REQUEST = 7210
    }
}

internal object CarBluetoothDevices {
    fun hasPermission(context: Context) = Build.VERSION.SDK_INT < 31 ||
        context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED

    private fun preferences(context: Context) =
        context.getSharedPreferences("car_bluetooth", Context.MODE_PRIVATE)

    fun selectedAddress(context: Context): String? = preferences(context).getString("address", null)

    fun selected(context: Context): Map<String, String>? = selectedAddress(context)?.let { address ->
        mapOf("id" to address, "name" to (preferences(context).getString("name", null) ?: "蓝牙设备"))
    }

    fun paired(context: Context): List<Map<String, String>> {
        if (!hasPermission(context)) throw SecurityException()
        val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
        check(adapter?.isEnabled == true)
        return adapter.bondedDevices.map { device ->
            val name = if (Build.VERSION.SDK_INT >= 30) device.alias ?: device.name else device.name
            mapOf("id" to device.address, "name" to (name?.trim()?.takeIf { it.isNotEmpty() } ?: "蓝牙设备"))
        }.sortedBy { it["name"] }
    }

    fun select(context: Context, address: String?) {
        val device = address?.let { id ->
            requireNotNull(paired(context).firstOrNull { it["id"] == id })
        }
        val receiver = ComponentName(context, CarBluetoothReceiver::class.java)
        val receiverState = if (device == null) PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            else PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        context.packageManager.setComponentEnabledSetting(receiver, receiverState, PackageManager.DONT_KILL_APP)
        CarBluetoothPlayback.selectionChanged()
        val edit = preferences(context).edit()
        if (device == null) {
            edit.remove("address").remove("name").apply()
            return
        }
        edit.putString("address", device.getValue("id")).putString("name", device.getValue("name")).apply()
    }
}
