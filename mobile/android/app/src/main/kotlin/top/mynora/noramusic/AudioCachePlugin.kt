package top.mynora.noramusic

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max

/** Validates every encoded sample by decoding to a discarded PCM buffer. */
class AudioCachePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var cacheRoot: File? = null
    private var audioRoots = emptyList<File>()
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        cacheRoot = File(binding.applicationContext.cacheDir, "NoraMusic/audio-cache").canonicalFile
        val documents = binding.applicationContext.getDir("flutter", 0)
        audioRoots = listOfNotNull(
            cacheRoot,
            File(documents, "NoraMusic/imports").canonicalFile,
            File(documents, "NoraMusic/downloads").canonicalFile,
        )
        channel = MethodChannel(binding.binaryMessenger, "noramusic/audio_cache").also {
            it.setMethodCallHandler(this)
        }
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        cacheRoot = null
        audioRoots = emptyList()
        worker.shutdownNow()
    }
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "availableBytes") {
            val volume = cacheRoot?.parentFile?.parentFile
            result.success(volume?.takeIf { it.isDirectory }?.usableSpace)
            return
        }
        if (call.method == "analyzeEdge") {
            val roots = audioRoots
            val deadline = SystemClock.elapsedRealtime() + 4500
            worker.execute {
                val levels = runCatching {
                    val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                    require(file.isFile && roots.any { file.path.startsWith(it.path + File.separator) })
                    val window = requireNotNull(call.argument<Int>("windowMs")).coerceIn(100, 12000)
                    val frame = requireNotNull(call.argument<Int>("frameMs")).coerceIn(50, 500)
                    TrackEdgeAnalyzer.read(file, call.argument<Boolean>("tail") == true, window, frame, deadline)
                }.getOrNull()
                main.post { result.success(levels) }
            }
            return
        }
        if (call.method != "validate") { result.notImplemented(); return }
        val root = cacheRoot ?: run { result.error("CACHE_UNAVAILABLE", "Cache unavailable", null); return }
        worker.execute {
            val outcome = runCatching {
                val file = File(call.argument<String>("path") ?: error("Missing path")).canonicalFile
                require(file.parentFile == root && file.isFile && file.length() > 0)
                val deadline = call.argument<Number>("deadline")?.toLong() ?: error("Missing deadline")
                val expected = call.argument<Number>("expectedDurationMs")?.toLong()?.times(1000)
                val extractor = MediaExtractor()
                var decoder: MediaCodec? = null
                try {
                    extractor.setDataSource(file.path)
                    val index = (0 until extractor.trackCount).firstOrNull {
                        extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
                    } ?: error("Missing audio track")
                    extractor.selectTrack(index)
                    val format = extractor.getTrackFormat(index)
                    val mime = format.getString(MediaFormat.KEY_MIME) ?: error("Missing mime")
                    val codec = MediaCodec.createDecoderByType(mime)
                    decoder = codec
                    codec.configure(format, null, null, 0)
                    codec.start()
                    var inputEnd = false
                    var outputEnd = false
                    var samples = 0L
                    var pcmBytes = 0L
                    var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    var bytesPerSample = 2
                    var lastTime = 0L
                    val info = MediaCodec.BufferInfo()
                    while (!outputEnd) {
                        check(!Thread.currentThread().isInterrupted && System.currentTimeMillis() < deadline)
                        if (!inputEnd) {
                            val input = codec.dequeueInputBuffer(1000)
                            if (input >= 0) {
                                val buffer = codec.getInputBuffer(input) ?: error("Missing input buffer")
                                val size = extractor.readSampleData(buffer, 0)
                                if (size < 0) {
                                    inputEnd = true
                                    codec.queueInputBuffer(input, 0, 0, lastTime, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                } else {
                                    val stamp = extractor.sampleTime
                                    require(stamp >= 0 && size > 0)
                                    lastTime = max(lastTime, stamp)
                                    codec.queueInputBuffer(input, 0, size, stamp, 0)
                                    samples++
                                    extractor.advance()
                                }
                            }
                        }
                        val output = codec.dequeueOutputBuffer(info, 1000)
                        if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                            val actual = codec.outputFormat
                            channels = actual.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            rate = actual.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            if (actual.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                                bytesPerSample = when (actual.getInteger(MediaFormat.KEY_PCM_ENCODING)) {
                                    2 -> 2 // PCM 16 bit
                                    3 -> 1 // PCM 8 bit
                                    4, 22 -> 4 // float or PCM 32 bit
                                    21 -> 3 // packed PCM 24 bit
                                    else -> error("Unsupported PCM encoding")
                                }
                            }
                        } else if (output >= 0) {
                            pcmBytes += info.size
                            outputEnd = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                            codec.releaseOutputBuffer(output, false)
                        }
                    }
                    require(samples > 0 && pcmBytes > 0 && channels > 0 && rate > 0)
                    val decodedDuration = pcmBytes * 1000000 / (channels * rate * bytesPerSample)
                    val declared = if (format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION) else 0L
                    fun checkDuration(duration: Long) {
                        if (duration > 0) require(decodedDuration >= duration - max(2000000L, duration / 100)) { "Truncated or preview audio" }
                    }
                    checkDuration(declared)
                    checkDuration(expected ?: 0L)
                } finally {
                    runCatching { decoder?.stop() }
                    decoder?.release()
                    extractor.release()
                }
            }
            main.post {
                if (outcome.isSuccess) result.success(null)
                else result.error("CACHE_INVALID", "Audio integrity validation failed", null)
            }
        }
    }
}
