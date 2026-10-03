package top.mynora.noramusic

import android.media.audiofx.AudioEffect
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.PresetReverb
import android.os.Build
import androidx.annotation.RequiresApi
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max

/** Engine-scoped: activity recreation and background playback keep one effect chain. */
class AudioEffectsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var session: Int? = null
    private var dynamics: DynamicsProcessing? = null
    private var reverb: PresetReverb? = null
    private var revision = -1L

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "noramusic/audio_effects")
        channel!!.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        release()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "apply") {
            result.notImplemented()
            return
        }
        try {
            val incoming = call.argument<Number>("revision")!!.toLong()
            val deadline = call.argument<Number>("deadline")!!.toLong()
            if (incoming <= revision || System.currentTimeMillis() > deadline) {
                // Reject stale work without tearing down the newer active chain.
                result.error("STALE_AUDIO_EFFECT", "Audio effect request expired", null)
                return
            }
            revision = incoming
            val nextSession = call.argument<Number>("sessionId")?.toInt()?.takeIf { it > 0 }
            if (nextSession != session) {
                release()
                session = nextSession
            }
            if (nextSession != null) {
                if (Build.VERSION.SDK_INT >= 28) {
                    if (dynamics == null) {
                        dynamics = runCatching {
                            val config = DynamicsProcessing.Config.Builder(
                                DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                                2, true, 10, true, 1, false, 0, true,
                            ).build()
                            DynamicsProcessing(0, nextSession, config)
                        }.getOrNull()
                    }
                    dynamics?.let { applyDynamics(it, call) }
                }
                // Auxiliary-only implementations cannot be attached to this session.
                // Do not report their existence as usable insert reverb.
                if (reverb == null && AudioEffect.queryEffects()?.any {
                        it.type == AudioEffect.EFFECT_TYPE_PRESET_REVERB &&
                            it.connectMode == AudioEffect.EFFECT_INSERT
                    } == true) {
                    reverb = runCatching { PresetReverb(0, nextSession) }.getOrNull()
                }
                reverb?.let {
                    check(it.hasControl())
                    val enabled = call.argument<Boolean>("reverb") == true
                    it.preset = if (enabled) PresetReverb.PRESET_MEDIUMHALL
                        else PresetReverb.PRESET_NONE
                    check(it.setEnabled(enabled) == AudioEffect.SUCCESS)
                }
            }
            result.success(mapOf(
                "equalizer" to (dynamics != null),
                "balance" to (dynamics != null),
                "compressor" to (dynamics != null),
                "reverb" to (reverb != null),
            ))
        } catch (_: Exception) {
            // A partial apply is not success. Release the chain to restore dry audio.
            release()
            result.error("AUDIO_EFFECT_FAILED", "Audio effect application failed", null)
        }
    }

    @RequiresApi(28)
    private fun applyDynamics(effect: DynamicsProcessing, call: MethodCall) {
        check(effect.hasControl())
        val bands = call.argument<List<Number>>("bands")!!
        require(bands.size == 10 && bands.all { it.toDouble() in -12.0..12.0 })
        val bass = call.argument<Boolean>("bass") == true
        val balance = if (call.argument<Boolean>("balanceEnabled") == true)
            call.argument<Number>("balance")!!.toFloat() else 0f
        require(balance.isFinite() && balance in -1f..1f)
        val compress = call.argument<Boolean>("compressor") == true
        val preamp = call.argument<Number>("preampDb")?.toFloat() ?: 0f
        require(preamp.isFinite() && preamp in -12f..0f)
        val cutoffs = floatArrayOf(44f, 88f, 177f, 354f, 707f, 1414f, 2828f, 5657f, 11314f, 22000f)
        val gains = bands.mapIndexed { i, value ->
            value.toFloat() + if (bass && i < 3) (3 - i).toFloat() else 0f
        }
        // Reserve headroom for positive EQ/bass gain; never raise the other channel
        // to implement balance, which could otherwise introduce clipping.
        val headroom = max(0f, gains.max())
        for (i in gains.indices) {
            effect.setPreEqBandAllChannelsTo(
                i, DynamicsProcessing.EqBand(true, cutoffs[i], gains[i]),
            )
        }
        for (i in 0 until effect.channelCount) {
            val attenuate = (i == 0 && balance > 0) || (i == 1 && balance < 0)
            val gain = if (attenuate)
                max(-96f, 20f * log10(max(0.00001585f, 1f - abs(balance)))) else 0f
            effect.setInputGainbyChannel(i, -headroom + preamp + gain)
        }
        val mbc = effect.getMbcByChannelIndex(0)
        mbc.isEnabled = compress
        val band = mbc.getBand(0)
        band.isEnabled = true
        band.cutoffFrequency = 22000f
        band.attackTime = 15f
        band.releaseTime = 180f
        band.ratio = 2f
        band.threshold = -20f
        band.kneeWidth = 6f
        band.noiseGateThreshold = -90f
        band.expanderRatio = 1f
        band.preGain = 0f
        band.postGain = 0f
        mbc.setBand(0, band)
        effect.setMbcAllChannelsTo(mbc)
        // Keep the DynamicsProcessing limiter in the signal path even for a
        // flat profile; this is the final guard against transient clipping.
        check(effect.setEnabled(true) == AudioEffect.SUCCESS)
    }

    private fun release() {
        runCatching { dynamics?.release() }
        runCatching { reverb?.release() }
        dynamics = null
        reverb = null
        session = null
    }
}
