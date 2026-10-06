package top.mynora.noramusic

import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.tag.FieldKey
import java.io.File
import java.util.concurrent.Executors

/** Only edits a private temporary copy. Publication belongs to the Dart download service. */
class DownloadTagPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var dataDir: File? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        dataDir = binding.applicationContext.dataDir.canonicalFile
        channel = MethodChannel(binding.binaryMessenger, "noramusic/download_tags")
        channel!!.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        dataDir = null
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "write" && call.method != "read") {
            result.notImplemented()
            return
        }
        val root = dataDir
        if (root == null) {
            result.error("TAG_UNAVAILABLE", "Tag writer unavailable", null)
            return
        }
        worker.execute {
            val outcome = runCatching {
                val path = call.argument<String>("path") ?: error("Missing path")
                val file = File(path).canonicalFile
                require(file.parentFile?.canonicalPath?.startsWith("${root.path}/") == true)
                require(file.isFile)
                require(file.extension.lowercase() in setOf("mp3", "flac", "m4a"))
                val deadline = call.argument<Number>("deadline")?.toLong() ?: error("Missing deadline")
                check(System.currentTimeMillis() <= deadline)
                val audio = AudioFileIO.read(file)
                if (call.method == "read") {
                    val tag = audio.tag
                    val includeArtwork = call.argument<Boolean>("includeArtwork") != false
                    val artwork = if (includeArtwork) tag?.firstArtwork?.binaryData?.takeIf { it.size <= 8 * 1024 * 1024 } else null
                    fun field(key: FieldKey): String? = runCatching { tag?.getFirst(key) }.getOrNull()
                    val header = audio.audioHeader
                    fun headerValue(block: () -> Any?): String? =
                        runCatching { block()?.toString()?.takeIf { it.isNotBlank() } }.getOrNull()
                    check(System.currentTimeMillis() <= deadline)
                    return@runCatching mapOf(
                        "title" to field(FieldKey.TITLE),
                        "artist" to field(FieldKey.ARTIST),
                        "album" to field(FieldKey.ALBUM),
                        "lyrics" to if (includeArtwork) field(FieldKey.LYRICS) else null,
                        "artwork" to artwork,
                        "format" to headerValue { header.format },
                        "encoding" to headerValue { header.encodingType },
                        "bitrate" to headerValue { header.bitRate },
                        "sampleRate" to headerValue { header.sampleRate },
                        "bitsPerSample" to headerValue { header.bitsPerSample },
                        "channels" to headerValue { header.channels },
                        "trackLength" to headerValue { header.trackLength },
                        "lossless" to runCatching { header.isLossless }.getOrNull(),
                    )
                }
                require(file.name.contains(".tag-"))
                val tag = audio.tagOrCreateAndSetDefault
                val fields = mapOf(
                    FieldKey.TITLE to call.argument<String>("title"),
                    FieldKey.ARTIST to call.argument<String>("artist"),
                    FieldKey.ALBUM to call.argument<String>("album"),
                    FieldKey.LYRICS to call.argument<String>("lyrics"),
                )
                for ((key, value) in fields) {
                    if (!value.isNullOrBlank()) tag.setField(key, value)
                }
                val cover = call.argument<ByteArray>("cover")
                if (cover != null) {
                    require(cover.isNotEmpty() && cover.size <= 5 * 1024 * 1024)
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(cover, 0, cover.size, bounds)
                    DownloadArtworkWriter.write(
                        tag, cover, call.argument<String>("coverMime") ?: "image/jpeg",
                        bounds.outWidth, bounds.outHeight,
                    )
                }
                audio.commit()
                check(System.currentTimeMillis() <= deadline)
                val readBack = AudioFileIO.read(file).tag ?: error("Missing written tag")
                for ((key, value) in fields) {
                    if (!value.isNullOrBlank()) check(readBack.getFirst(key) == value)
                }
                if (cover != null) check(readBack.firstArtwork?.binaryData?.contentEquals(cover) == true)
                true
            }
            main.post {
                if (outcome.isSuccess) result.success(outcome.getOrNull())
                else {
                    val error = outcome.exceptionOrNull()
                    val details = mapOf(
                        "operation" to call.method,
                        "exceptionType" to error?.javaClass?.name,
                        "exceptionMessage" to error?.message,
                        "stackTrace" to error?.stackTraceToString(),
                    )
                    result.error(
                        "TAG_${call.method.uppercase()}_FAILED",
                        "Tag ${call.method} failed",
                        details,
                    )
                }
            }
        }
    }
}
