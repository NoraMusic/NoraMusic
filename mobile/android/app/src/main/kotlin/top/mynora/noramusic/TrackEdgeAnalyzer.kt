package top.mynora.noramusic

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.SystemClock
import java.io.File
import java.nio.ByteOrder
import kotlin.math.sqrt

/** Decodes only the requested edge and reduces its PCM to short RMS windows. */
internal object TrackEdgeAnalyzer {
    fun read(file: File, tail: Boolean, windowMs: Int, frameMs: Int, deadline: Long): List<Double> {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.path)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val windowUs = windowMs * 1000L
            val duration = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else 0L
            require(!tail || duration > 0)
            val start = if (tail) (duration - windowUs).coerceAtLeast(0L) else 0L
            if (start > 0) extractor.seekTo(start, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val codec = MediaCodec.createDecoderByType(requireNotNull(format.getString(MediaFormat.KEY_MIME)))
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                return decode(extractor, codec, start, windowUs, frameMs * 1000L, deadline)
            } finally {
                runCatching { codec.stop() }
                codec.release()
            }
        } finally {
            extractor.release()
        }
    }

    private fun decode(
        extractor: MediaExtractor,
        codec: MediaCodec,
        start: Long,
        window: Long,
        frame: Long,
        deadline: Long,
    ): List<Double> {
        val energy = DoubleArray(((window + frame - 1) / frame).toInt())
        val counts = IntArray(energy.size)
        val info = MediaCodec.BufferInfo()
        var inputEnded = false
        var outputEnded = false
        var channels = 0
        var rate = 0
        var format = AudioFormat.ENCODING_PCM_16BIT
        while (!outputEnded) {
            check(!Thread.currentThread().isInterrupted && SystemClock.elapsedRealtime() < deadline)
            if (!inputEnded) {
                val input = codec.dequeueInputBuffer(1000)
                if (input >= 0) {
                    val stamp = extractor.sampleTime
                    val size = if (stamp < 0 || stamp >= start + window + 100000) -1 else
                        extractor.readSampleData(requireNotNull(codec.getInputBuffer(input)), 0)
                    inputEnded = size < 0
                    if (inputEnded) {
                        codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    } else {
                        codec.queueInputBuffer(input, 0, size, stamp, 0)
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
                    format = actual.getInteger(MediaFormat.KEY_PCM_ENCODING)
                }
                require(channels > 0 && rate > 0)
            } else if (output >= 0) {
                try {
                    outputEnded = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    if (info.size == 0) continue
                    val bytes = when (format) {
                        AudioFormat.ENCODING_PCM_16BIT -> 2
                        AudioFormat.ENCODING_PCM_FLOAT -> 4
                        else -> error("Unsupported PCM output")
                    }
                    val data = requireNotNull(codec.getOutputBuffer(output)).order(ByteOrder.nativeOrder())
                    data.position(info.offset)
                    for (index in 0 until info.size / (channels * bytes)) {
                        val time = info.presentationTimeUs + index * 1000000L / rate - start
                        if (time >= window) { outputEnded = true; break }
                        val bucket = if (time >= 0) (time / frame).toInt() else -1
                        repeat(channels) {
                            val sample = if (bytes == 2) data.getShort() / 32768.0 else data.getFloat().toDouble()
                            if (bucket >= 0) energy[bucket] += sample * sample
                        }
                        if (bucket >= 0) counts[bucket] += channels
                    }
                } finally {
                    codec.releaseOutputBuffer(output, false)
                }
            }
        }
        val end = counts.indexOfLast { it > 0 }
        require(end >= 0)
        // Missing samples are unknown, so they must not be treated as silence.
        return (0..end).map { if (counts[it] == 0) 1.0 else sqrt(energy[it] / counts[it]).coerceAtMost(1.0) }
    }
}
