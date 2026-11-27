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
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.webkit.MimeTypeMap
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import top.mynora.noramusic.lx.LxHostGateway
import top.mynora.noramusic.lx.LxRuntimeEventApi
import top.mynora.noramusic.network.RequestBudgetApi
import top.mynora.noramusic.network.RequestBudgetHost
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

class MainActivity : AudioServiceActivity() {
    private companion object {
        const val PERMISSION_REQUEST_CODE = 7201
        const val IMAGE_PICK_REQUEST_CODE = 7202
        const val MEDIA_NOTIFICATION_CHANNEL_ID = "top.mynora.noramusic.playback"
        const val TOGETHER_NOTIFICATION_CHANNEL_ID = "top.mynora.noramusic.together"
        const val MAX_BACKGROUND_IMAGE_BYTES = 32L * 1024L * 1024L
        const val SPEECH_TAG = "NoraSpeech"
        const val SPEECH_TIMEOUT_MS = 8_000L
        const val AUDIO_SAMPLE_RATE = 16_000
        const val AUDIO_CHANNEL = AudioFormat.CHANNEL_IN_MONO
        const val AUDIO_ENCODING = AudioFormat.ENCODING_PCM_16BIT
    }

    private var multicast: WifiManager.MulticastLock? = null
    private var gateway: LxHostGateway? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingImagePickResult: MethodChannel.Result? = null
    private var pendingInstallFile: File? = null
    private var speechRecognizer: SpeechRecognizer? = null
    private val speechHandler = Handler(Looper.getMainLooper())
    private var speechTimeout: Runnable? = null
    private var speechAttemptId = 0
    private var audioRecord: AudioRecord? = null
    private var audioThread: Thread? = null
    private var audioFile: File? = null
    private var audioStartedAtMs: Long = 0L
    private val audioStopRequested = AtomicBoolean(false)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyHighRefreshRate()
    }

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
                        ))
                    }
                    "pickBackgroundImage" -> {
                        launchBackgroundImagePicker(result)
                        return@setMethodCallHandler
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
                        val microphone = Build.VERSION.SDK_INT < 23 ||
                            checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                                PackageManager.PERMISSION_GRANTED
                        result.success(mapOf(
                            "notifications" to notifications,
                            "mediaNotification" to mediaNotification,
                            "overlay" to overlay,
                            "background" to background,
                            "storage" to storage,
                            "microphone" to microphone,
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
                            "microphone" -> {
                                if (Build.VERSION.SDK_INT >= 23) {
                                    requestRuntimePermission(
                                        arrayOf(Manifest.permission.RECORD_AUDIO),
                                        result,
                                    )
                                    return@setMethodCallHandler
                                }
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

        MethodChannel(messenger, "noramusic/speech").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        if (Build.VERSION.SDK_INT >= 23 &&
                            checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
                                PackageManager.PERMISSION_GRANTED) {
                            result.error("MIC_PERMISSION_REQUIRED", "Microphone permission is required", null)
                            return@setMethodCallHandler
                        }
                        startSpeechRecognizer(
                            messenger,
                            call.argument<String>("locale"),
                        )
                        result.success(null)
                    }
                    "stop" -> {
                        speechAttemptId++
                        cancelSpeechTimeout()
                        speechRecognizer?.stopListening()
                        result.success(null)
                    }
                    "dispose" -> {
                        speechAttemptId++
                        cancelSpeechTimeout()
                        speechRecognizer?.destroy()
                        speechRecognizer = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("SPEECH_OPERATION_FAILED", "Speech recognition is unavailable", null)
            }
        }

        MethodChannel(messenger, "noramusic/audio_capture").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        if (Build.VERSION.SDK_INT >= 23 &&
                            checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
                                PackageManager.PERMISSION_GRANTED) {
                            result.error("MIC_PERMISSION_REQUIRED", "Microphone permission is required", null)
                            return@setMethodCallHandler
                        }
                        startAudioCapture()
                        result.success(null)
                    }
                    "stop" -> stopAudioCapture(result)
                    "cancel" -> {
                        cancelAudioCapture()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error(
                    "AUDIO_CAPTURE_FAILED",
                    error.message ?: "Audio capture is unavailable",
                    null,
                )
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
            Build.VERSION.SDK_INT >= 19 -> Intent(Intent.ACTION_PICK).apply {
                data = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                type = "image/*"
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
        applyHighRefreshRate()
        val file = pendingInstallFile
        if (file != null && Build.VERSION.SDK_INT >= 26 &&
            packageManager.canRequestPackageInstalls() && file.isFile) {
            pendingInstallFile = null
            launchUpdateInstaller(file)
        }
    }

    private fun applyHighRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        runCatching {
            val activeDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return
            val current = activeDisplay.mode
            val modes = activeDisplay.supportedModes
            val best = modes
                .filter {
                    it.physicalWidth == current.physicalWidth &&
                        it.physicalHeight == current.physicalHeight
                }
                .maxByOrNull { it.refreshRate }
                ?: modes.maxByOrNull { it.refreshRate }
            if (best != null && best.modeId != window.attributes.preferredDisplayModeId) {
                window.attributes = window.attributes.apply {
                    preferredDisplayModeId = best.modeId
                    preferredRefreshRate = best.refreshRate
                }
            }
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

    private fun startSpeechRecognizer(messenger: io.flutter.plugin.common.BinaryMessenger, locale: String?) {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            MethodChannel(messenger, "noramusic/speech").invokeMethod(
                "error",
                mapOf("message" to "当前设备没有可用的语音识别服务"),
            )
            return
        }
        startSpeechRecognizerAttempt(messenger, locale, onDevice = false)
    }

    private fun startAudioCapture() {
        if (audioThread?.isAlive == true) {
            throw IllegalStateException("录音已经在进行中")
        }
        val minimum = AudioRecord.getMinBufferSize(
            AUDIO_SAMPLE_RATE,
            AUDIO_CHANNEL,
            AUDIO_ENCODING,
        )
        if (minimum <= 0) throw IllegalStateException("当前设备不支持麦克风录音")
        val bufferSize = max(minimum, 4096)
        val record = AudioRecord(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            AUDIO_SAMPLE_RATE,
            AUDIO_CHANNEL,
            AUDIO_ENCODING,
            bufferSize,
        )
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            throw IllegalStateException("麦克风不可用，可能被其他应用占用")
        }
        val file = File(cacheDir, "nora-agent-${System.currentTimeMillis()}.wav")
        audioRecord = record
        audioFile = file
        audioStartedAtMs = System.currentTimeMillis()
        audioStopRequested.set(false)
        val thread = Thread {
            var bytesWritten = 0
            try {
                FileOutputStream(file).use { output ->
                    writeWavHeader(output, 0)
                    val buffer = ByteArray(bufferSize)
                    record.startRecording()
                    while (!audioStopRequested.get()) {
                        val count = record.read(buffer, 0, buffer.size)
                        if (count > 0) {
                            output.write(buffer, 0, count)
                            bytesWritten += count
                        } else if (count == AudioRecord.ERROR_INVALID_OPERATION ||
                            count == AudioRecord.ERROR_BAD_VALUE) {
                            break
                        }
                    }
                    output.flush()
                }
                patchWavHeader(file, bytesWritten)
            } catch (error: Exception) {
                Log.w(SPEECH_TAG, "audio capture failed", error)
            } finally {
                runCatching { record.stop() }
                record.release()
            }
        }.apply {
            name = "NoraAudioCapture"
            isDaemon = true
        }
        audioThread = thread
        thread.start()
        Log.i(SPEECH_TAG, "started device-independent PCM capture")
    }

    private fun stopAudioCapture(result: MethodChannel.Result) {
        val thread = audioThread
        val file = audioFile
        if (thread == null || file == null) {
            result.error("AUDIO_CAPTURE_NOT_ACTIVE", "当前没有正在进行的录音", null)
            return
        }
        audioStopRequested.set(true)
        Log.i(SPEECH_TAG, "stopping PCM capture after ${System.currentTimeMillis() - audioStartedAtMs} ms")
        runCatching { audioRecord?.stop() }
        scope.launch(Dispatchers.IO) {
            runCatching { thread.join(2_000) }
            withContext(Dispatchers.Main) {
                audioThread = null
                audioRecord = null
                audioFile = null
                if (file.isFile && file.length() > 44) {
                    Log.i(
                        SPEECH_TAG,
                        "PCM capture stopped in ${System.currentTimeMillis() - audioStartedAtMs} ms, bytes=${file.length()}",
                    )
                    result.success(file.absolutePath)
                } else {
                    file.delete()
                    result.error("AUDIO_CAPTURE_EMPTY", "没有录到有效语音，请再试一次", null)
                }
            }
        }
    }

    private fun cancelAudioCapture() {
        audioStopRequested.set(true)
        runCatching { audioRecord?.stop() }
        val file = audioFile
        audioThread = null
        audioRecord = null
        audioFile = null
        file?.delete()
    }

    private fun writeWavHeader(output: FileOutputStream, dataLength: Int) {
        output.write("RIFF".toByteArray(Charsets.US_ASCII))
        writeIntLe(output, 36 + dataLength)
        output.write("WAVE".toByteArray(Charsets.US_ASCII))
        output.write("fmt ".toByteArray(Charsets.US_ASCII))
        writeIntLe(output, 16)
        writeShortLe(output, 1)
        writeShortLe(output, 1)
        writeIntLe(output, AUDIO_SAMPLE_RATE)
        writeIntLe(output, AUDIO_SAMPLE_RATE * 2)
        writeShortLe(output, 2)
        writeShortLe(output, 16)
        output.write("data".toByteArray(Charsets.US_ASCII))
        writeIntLe(output, dataLength)
    }

    private fun patchWavHeader(file: File, dataLength: Int) {
        RandomAccessFile(file, "rw").use { random ->
            random.seek(4)
            writeIntLe(random, 36 + dataLength)
            random.seek(40)
            writeIntLe(random, dataLength)
        }
    }

    private fun writeIntLe(output: FileOutputStream, value: Int) {
        output.write(byteArrayOf(
            (value and 0xff).toByte(),
            ((value shr 8) and 0xff).toByte(),
            ((value shr 16) and 0xff).toByte(),
            ((value shr 24) and 0xff).toByte(),
        ))
    }

    private fun writeIntLe(output: RandomAccessFile, value: Int) {
        output.write(byteArrayOf(
            (value and 0xff).toByte(),
            ((value shr 8) and 0xff).toByte(),
            ((value shr 16) and 0xff).toByte(),
            ((value shr 24) and 0xff).toByte(),
        ))
    }

    private fun writeShortLe(output: FileOutputStream, value: Int) {
        output.write(byteArrayOf(
            (value and 0xff).toByte(),
            ((value shr 8) and 0xff).toByte(),
        ))
    }

    private fun startSpeechRecognizerAttempt(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        locale: String?,
        onDevice: Boolean,
    ) {
        cancelSpeechTimeout()
        speechRecognizer?.destroy()
        val channel = MethodChannel(messenger, "noramusic/speech")
        if (
            onDevice &&
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                !SpeechRecognizer.isOnDeviceRecognitionAvailable(this))
        ) {
            channel.invokeMethod(
                "error",
                mapOf("message" to "设备没有可用的离线语音识别服务"),
            )
            return
        }
        val recognizer = if (onDevice) {
            Log.i(SPEECH_TAG, "using standard on-device recognition")
            SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
        } else {
            Log.i(SPEECH_TAG, "using standard system recognition")
            SpeechRecognizer.createSpeechRecognizer(this)
        }
        val attemptId = ++speechAttemptId
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                Log.i(SPEECH_TAG, "onReadyForSpeech")
            }
            override fun onBeginningOfSpeech() {
                Log.i(SPEECH_TAG, "onBeginningOfSpeech")
            }
            override fun onRmsChanged(rmsdB: Float) = Unit
            override fun onBufferReceived(buffer: ByteArray?) = Unit
            override fun onEndOfSpeech() {
                Log.i(SPEECH_TAG, "onEndOfSpeech")
                cancelSpeechTimeout()
                channel.invokeMethod("end", null)
            }
            override fun onError(error: Int) {
                Log.w(SPEECH_TAG, "onError: $error")
                cancelSpeechTimeout()
                channel.invokeMethod(
                    "error",
                    mapOf("message" to speechErrorMessage(error)),
                )
            }
            override fun onResults(results: Bundle?) {
                Log.i(SPEECH_TAG, "onResults")
                cancelSpeechTimeout()
                val text = results
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull { !it.isNullOrBlank() }
                    .orEmpty()
                if (text.isBlank()) {
                    channel.invokeMethod(
                        "error",
                        mapOf("message" to "没有识别到语音内容，请确认麦克风未被录屏或其他应用占用"),
                    )
                } else {
                    channel.invokeMethod("finalResult", mapOf("text" to text))
                }
            }
            override fun onPartialResults(partialResults: Bundle?) {
                Log.i(SPEECH_TAG, "onPartialResults")
                val text = partialResults
                    ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull { !it.isNullOrBlank() }
                    .orEmpty()
                if (text.isNotBlank()) {
                    channel.invokeMethod("partialResult", mapOf("text" to text))
                }
            }
            override fun onEvent(eventType: Int, params: Bundle?) = Unit
        })
        speechRecognizer = recognizer
        val languageTag = locale?.takeIf { it.isNotBlank() } ?: run {
            val systemLocale = Locale.getDefault()
            if (systemLocale.language.equals("zh", ignoreCase = true)) {
                "zh-CN"
            } else {
                systemLocale.toLanguageTag()
            }
        }
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, languageTag)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, languageTag)
        }
        recognizer.startListening(intent)
        Log.i(SPEECH_TAG, "startListening locale=$languageTag onDevice=$onDevice")
        val timeout = Runnable {
            if (speechRecognizer === recognizer && speechAttemptId == attemptId) {
                Log.w(SPEECH_TAG, "recognition timed out without a callback")
                recognizer.cancel()
                recognizer.destroy()
                speechRecognizer = null
                speechTimeout = null
                if (
                    !onDevice &&
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    SpeechRecognizer.isOnDeviceRecognitionAvailable(this)
                ) {
                    Log.i(SPEECH_TAG, "retrying with standard on-device recognition")
                    startSpeechRecognizerAttempt(messenger, locale, onDevice = true)
                } else {
                    channel.invokeMethod(
                        "error",
                        mapOf("message" to "系统语音服务没有响应，请检查系统语音输入设置"),
                    )
                }
            }
        }
        speechTimeout = timeout
        speechHandler.postDelayed(timeout, SPEECH_TIMEOUT_MS)
    }

    private fun cancelSpeechTimeout() {
        speechTimeout?.let(speechHandler::removeCallbacks)
        speechTimeout = null
    }

    private fun speechErrorMessage(code: Int): String = when (code) {
        SpeechRecognizer.ERROR_NETWORK,
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "语音识别网络不可用"
        SpeechRecognizer.ERROR_AUDIO -> "麦克风不可用，可能被录屏、通话或其他录音应用占用"
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "没有麦克风权限"
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "当前语音服务不支持中文识别"
        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "中文语音模型尚未准备好，请先启用系统语音输入"
        SpeechRecognizer.ERROR_NO_MATCH -> "没有听清，请再试一次"
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "没有检测到语音"
        SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "系统语音服务已断开，请重试"
        else -> "语音识别失败，请重试"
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
        speechRecognizer?.destroy()
        speechRecognizer = null
        speechAttemptId++
        cancelSpeechTimeout()
        cancelAudioCapture()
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
