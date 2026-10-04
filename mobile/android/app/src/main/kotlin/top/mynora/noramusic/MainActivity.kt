package top.mynora.noramusic

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import top.mynora.noramusic.lx.LxHostGateway
import top.mynora.noramusic.lx.LxRuntimeEventApi
import top.mynora.noramusic.network.RequestBudgetApi
import top.mynora.noramusic.network.RequestBudgetHost
import java.io.File
import java.io.FileOutputStream

class MainActivity : AudioServiceActivity() {
    private companion object {
        const val PERMISSION_REQUEST_CODE = 7201
        const val IMAGE_PICK_REQUEST_CODE = 7202
        const val MEDIA_NOTIFICATION_CHANNEL_ID = "top.mynora.noramusic.playback"
        const val TOGETHER_NOTIFICATION_CHANNEL_ID = "top.mynora.noramusic.together"
        const val MAX_BACKGROUND_IMAGE_BYTES = 32L * 1024L * 1024L
    }

    private var multicast: WifiManager.MulticastLock? = null
    private var gateway: LxHostGateway? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingImagePickResult: MethodChannel.Result? = null
    private var pendingInstallFile: File? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(AudioEffectsPlugin::class.java)) {
            flutterEngine.plugins.add(AudioEffectsPlugin())
        }
        if (!flutterEngine.plugins.has(AudioRoutePlugin::class.java)) {
            flutterEngine.plugins.add(AudioRoutePlugin())
        }
        if (!flutterEngine.plugins.has(DownloadTagPlugin::class.java)) {
            flutterEngine.plugins.add(DownloadTagPlugin())
        }
        if (!flutterEngine.plugins.has(AudioCachePlugin::class.java)) {
            flutterEngine.plugins.add(AudioCachePlugin())
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        RequestBudgetApi.setUp(messenger, RequestBudgetHost)

        val eventApi = LxRuntimeEventApi(messenger)
        val host = LxHostGateway(applicationContext) { dto ->
            scope.launch { runCatching { eventApi.runtimeEvent(dto) } }
        }
        host.register(messenger)
        gateway = host

        MethodChannel(messenger, "noramusic/system").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        require(text.isNotEmpty() && text.toByteArray().size <= 128 * 1024)
                        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }, null))
                        result.success(null)
                    }
                    "appInfo" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val abi = Build.SUPPORTED_ABIS.firstOrNull {
                            it == "arm64-v8a" || it == "armeabi-v7a"
                        } ?: "unsupported"
                        result.success(mapOf(
                            "version" to info.versionName,
                            "buildNumber" to if (Build.VERSION.SDK_INT >= 28) info.longVersionCode.toString() else @Suppress("DEPRECATION") info.versionCode.toString(),
                            "abi" to abi,
                            "sdk" to Build.VERSION.SDK_INT,
                            "microphonePermission" to
                                (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
                        ))
                    }
                    "permissionStatus" -> {
                        val power = getSystemService(POWER_SERVICE) as PowerManager
                        val notifications = Build.VERSION.SDK_INT < 33 ||
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                                PackageManager.PERMISSION_GRANTED
                        val mediaNotification = notifications && mediaNotificationChannelEnabled()
                        val overlay = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(this)
                        val background = Build.VERSION.SDK_INT < 23 ||
                            power.isIgnoringBatteryOptimizations(packageName)
                        val storage = when {
                            Build.VERSION.SDK_INT >= 33 ->
                                checkSelfPermission(Manifest.permission.READ_MEDIA_AUDIO) ==
                                    PackageManager.PERMISSION_GRANTED
                            Build.VERSION.SDK_INT >= 23 ->
                                checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                                    PackageManager.PERMISSION_GRANTED
                            else -> true
                        }
                        result.success(mapOf(
                            "notifications" to notifications,
                            "mediaNotification" to mediaNotification,
                            "microphone" to (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                                PackageManager.PERMISSION_GRANTED),
                            "overlay" to overlay,
                            "background" to background,
                            "storage" to storage,
                        ))
                    }
                    "requestPermission" -> {
                        when (call.argument<String>("permission")) {
                            "notifications" -> {
                                if (Build.VERSION.SDK_INT >= 33 &&
                                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                        PackageManager.PERMISSION_GRANTED) {
                                    requestRuntimePermission(
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        result,
                                    )
                                    return@setMethodCallHandler
                                }
                                openMediaNotificationSettings(result)
                                return@setMethodCallHandler
                            }
                            "microphone" -> {
                                requestRuntimePermission(
                                    arrayOf(Manifest.permission.RECORD_AUDIO),
                                    result,
                                )
                                return@setMethodCallHandler
                            }
                            "storage" -> {
                                val permission = if (Build.VERSION.SDK_INT >= 33) {
                                    Manifest.permission.READ_MEDIA_AUDIO
                                } else {
                                    Manifest.permission.READ_EXTERNAL_STORAGE
                                }
                                if (Build.VERSION.SDK_INT >= 23) {
                                    requestRuntimePermission(arrayOf(permission), result)
                                    return@setMethodCallHandler
                                }
                            }
                            "pickBackgroundImage" -> {
                                launchBackgroundImagePicker(result)
                                return@setMethodCallHandler
                            }
                            "overlay" -> if (Build.VERSION.SDK_INT >= 23) {
                                startActivity(Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName"),
                                ))
                            }
                            "background" -> if (Build.VERSION.SDK_INT >= 23) {
                                try {
                                    startActivity(Intent(
                                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                        Uri.parse("package:$packageName"),
                                    ))
                                } catch (_: Exception) {
                                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                }
                            }
                            "mediaNotification" -> {
                                openMediaNotificationSettings(result)
                                return@setMethodCallHandler
                            }
                            else -> throw IllegalArgumentException("Unsupported permission")
                        }
                        result.success(null)
                    }
                    "openProjectPage" -> {
                        val page = call.argument<String>("page")
                        val url = when (page) {
                            "project" -> "https://github.com/mynora-dot/NoraMusic"
                            "feedback" -> "https://github.com/mynora-dot/NoraMusic/issues"
                            else -> throw IllegalArgumentException("Unsupported project page")
                        }
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        result.success(null)
                    }
                    "multicast" -> {
                        if (call.argument<Boolean>("enabled") == true) {
                            if (multicast == null) {
                                val wifi = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
                                multicast = wifi.createMulticastLock("nora-dlna").apply {
                                    setReferenceCounted(false)
                                    acquire()
                                }
                            }
                        } else {
                            multicast?.let { if (it.isHeld) it.release() }
                            multicast = null
                        }
                        result.success(null)
                    }
                    "installUpdate" -> {
                        val file = File(call.argument<String>("path") ?: "").canonicalFile
                        require(file == File(cacheDir, "noramusic-update.apk").canonicalFile)
                        require(file.isFile)
                        @Suppress("DEPRECATION")
                        val flags = PackageManager.GET_SIGNATURES
                        @Suppress("DEPRECATION")
                        val archive = packageManager.getPackageArchiveInfo(file.path, flags)
                        @Suppress("DEPRECATION")
                        val current = packageManager.getPackageInfo(packageName, flags)
                        require(archive != null && archive.packageName == packageName)
                        @Suppress("DEPRECATION")
                        require(archive.signatures?.map { it.toCharsString() }?.toSet() ==
                            current.signatures?.map { it.toCharsString() }?.toSet() &&
                            !current.signatures.isNullOrEmpty())
                        @Suppress("DEPRECATION")
                        require(archive.versionCode > current.versionCode)
                        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            pendingInstallFile = file
                            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")))
                            result.error("INSTALL_PERMISSION_REQUIRED", "Installation permission required", null)
                        } else {
                            launchUpdateInstaller(file)
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("SYSTEM_OPERATION_FAILED", "System operation failed", null)
            }
        }

        MethodChannel(messenger, "noramusic/notifications").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "showTogetherNotification" -> {
                        val title = call.argument<String>("title")?.trim().orEmpty()
                        val body = call.argument<String>("body")?.trim().orEmpty()
                        require(title.isNotEmpty() && body.isNotEmpty())
                        result.success(postTogetherNotification(title, body))
                    }
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) {
                result.success(false)
            } catch (_: Exception) {
                result.error("NOTIFICATION_FAILED", "Notification failed", null)
            }
        }
    }

    private fun postTogetherNotification(title: String, body: String): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            return false
        }
        val manager = getSystemService(NotificationManager::class.java) ?: return false
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    TOGETHER_NOTIFICATION_CHANNEL_ID,
                    "一起听消息",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "一起听房间的聊天和点歌审批提醒"
                },
            )
        }
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= 23) {
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        } else {
            android.app.PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = android.app.PendingIntent.getActivity(this, 0, intent, flags)
        val notification = NotificationCompat.Builder(this, TOGETHER_NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()
        manager.notify((System.nanoTime() and 0x7FFFFFFF).toInt(), notification)
        return true
    }

    /**
     * Opens the platform Photo Picker so the app receives access only to the
     * image the user selected. The selected URI is copied immediately into
     * app-private cache storage; no broad photo-library permission is needed.
     */
    private fun launchBackgroundImagePicker(result: MethodChannel.Result) {
        if (pendingImagePickResult != null) {
            result.error("IMAGE_PICK_IN_PROGRESS", "Image picker already open", null)
            return
        }
        val intent = when {
            Build.VERSION.SDK_INT >= 33 -> Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                type = "image/*"
            }
            Build.VERSION.SDK_INT >= 19 -> Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
            else -> Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        pendingImagePickResult = result
        try {
            startActivityForResult(intent, IMAGE_PICK_REQUEST_CODE)
        } catch (error: Exception) {
            pendingImagePickResult = null
            result.error("IMAGE_PICK_UNAVAILABLE", "Image picker unavailable", error.message)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != IMAGE_PICK_REQUEST_CODE) return
        val result = pendingImagePickResult ?: return
        pendingImagePickResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }
        try {
            result.success(copyPickedImage(data.data!!))
        } catch (error: Exception) {
            result.error("IMAGE_PICK_FAILED", "Selected image could not be read", error.message)
        }
    }

    private fun copyPickedImage(uri: Uri): Map<String, String> {
        val mime = contentResolver.getType(uri)
        val displayName = queryDisplayName(uri)
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
            ?.lowercase()
            ?.takeIf { it == "jpg" || it == "jpeg" || it == "webp" }
            ?: displayName?.substringAfterLast('.', "")?.lowercase()
                ?.takeIf { it == "jpg" || it == "jpeg" || it == "webp" }
            ?: "jpg"
        val file = File(cacheDir, "nora-background-${System.nanoTime()}.$extension")
        var total = 0L
        try {
            val input = contentResolver.openInputStream(uri)
                ?: throw IllegalStateException("Selected image stream unavailable")
            input.use { source ->
                FileOutputStream(file).use { destination ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    while (true) {
                        val count = source.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > MAX_BACKGROUND_IMAGE_BYTES) {
                            throw IllegalArgumentException("Selected image is too large")
                        }
                        destination.write(buffer, 0, count)
                    }
                }
            }
            return mapOf(
                "path" to file.absolutePath,
                // Use the normalized extension chosen above so Flutter's
                // format validation does not trust a provider's display name.
                "name" to file.name,
            )
        } catch (error: Exception) {
            file.delete()
            throw error
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )
            if (cursor?.moveToFirst() == true) cursor.getString(0) else null
        } finally {
            cursor?.close()
        }
    }

    private fun mediaNotificationChannelEnabled(): Boolean {
        if (Build.VERSION.SDK_INT < 26) return true
        val manager = getSystemService(NotificationManager::class.java)
        val channel = manager?.getNotificationChannel(MEDIA_NOTIFICATION_CHANNEL_ID)
        // audio_service creates the channel lazily on the first notification.
        // A missing channel therefore means it has not been blocked yet.
        return channel == null || channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun openMediaNotificationSettings(result: MethodChannel.Result) {
        try {
            val intent = if (Build.VERSION.SDK_INT >= 26) {
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    putExtra(Settings.EXTRA_CHANNEL_ID, MEDIA_NOTIFICATION_CHANNEL_ID)
                }
            } else {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            }
            startActivity(intent)
            result.success(null)
        } catch (_: Exception) {
            result.error("NOTIFICATION_SETTINGS_UNAVAILABLE", "Notification settings unavailable", null)
        }
    }

    override fun onResume() {
        super.onResume()
        val file = pendingInstallFile
        if (file != null && Build.VERSION.SDK_INT >= 26 &&
            packageManager.canRequestPackageInstalls() && file.isFile) {
            pendingInstallFile = null
            launchUpdateInstaller(file)
        }
    }

    private fun launchUpdateInstaller(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            clipData = android.content.ClipData.newRawUri("update", uri)
        }
        try {
            startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                clipData = android.content.ClipData.newRawUri("update", uri)
            })
        }
    }

    private fun requestRuntimePermission(
        permissions: Array<String>,
        result: MethodChannel.Result,
    ) {
        if (pendingPermissionResult != null) {
            result.error("PERMISSION_REQUEST_IN_PROGRESS", "Permission request already in progress", null)
            return
        }
        pendingPermissionResult = result
        requestPermissions(permissions, PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE) {
            pendingPermissionResult?.success(null)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        pendingPermissionResult?.error("ACTIVITY_DESTROYED", "Activity was destroyed", null)
        pendingPermissionResult = null
        pendingImagePickResult?.error("ACTIVITY_DESTROYED", "Activity was destroyed", null)
        pendingImagePickResult = null
        gateway?.dispose()
        gateway = null
        multicast?.let { if (it.isHeld) it.release() }
        multicast = null
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RequestBudgetHost.cancelOwner("dart")
        RequestBudgetApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
