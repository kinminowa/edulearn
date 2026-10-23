package ph.edulearn.edulearn

import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var tts: TextToSpeech? = null
    private var ready = false
    private var generation = 0
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "ph.edulearn/gabay_speech")
        channel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "stop" -> { generation++; tts?.stop(); state(false); result.success(null) }
                "read" -> {
                    val text = call.argument<String>("text")?.trim() ?: ""
                    val language = call.argument<String>("language") ?: "fil-PH"
                    val rate = call.argument<Double>("rate")?.toFloat() ?: .9f
                    if (text.isEmpty() || text.length > 20000) {
                        result.error("invalid-text", "Choose a lesson reading to hear.", null)
                    } else {
                        val token = ++generation
                        val speak = {
                            if (token != generation || isFinishing) {
                                result.error("cancelled", "Reading stopped.", null)
                            } else {
                                val languages = when {
                                    language.startsWith("zh") -> setOf("zh", "cmn")
                                    language.startsWith("fil") -> setOf("fil", "tl")
                                    else -> setOf("en")
                                }
                                val country = java.util.Locale.forLanguageTag(language).country
                                val candidates = tts?.voices?.filter {
                                    !it.isNetworkConnectionRequired && it.locale.language in languages &&
                                    !(language.startsWith("zh") && it.locale.language == "zh" && it.locale.country in setOf("HK", "MO"))
                                } ?: emptyList()
                                val voice = candidates.firstOrNull { it.locale.country == country } ?: candidates.firstOrNull()
                                if (voice == null) {
                                    val name = if (language.startsWith("zh")) "Mandarin Chinese" else if (language.startsWith("fil")) "Filipino" else "English"
                                    result.error("voice-unavailable", "An offline $name voice is not installed. Install it in Android text-to-speech settings; the lesson text remains available.", null)
                                } else {
                                    tts!!.setVoice(voice)
                                    tts!!.setSpeechRate(rate.coerceIn(.5f, 1.2f))
                                    tts!!.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                                        override fun onStart(id: String?) { if (token == generation) state(true) }
                                        override fun onDone(id: String?) { if (id?.endsWith("-last") == true && token == generation) state(false) }
                                        @Deprecated("Deprecated in Java")
                                        override fun onError(id: String?) { if (token == generation) state(false) }
                                    })
                                    tts!!.stop()
                                    val chunks = text.chunked(TextToSpeech.getMaxSpeechInputLength() - 1)
                                    var failed = false
                                    chunks.forEachIndexed { index, chunk ->
                                        val id = "$token-$index${if (index == chunks.lastIndex) "-last" else ""}"
                                        if (tts!!.speak(chunk, if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, id) == TextToSpeech.ERROR) failed = true
                                    }
                                    if (failed) { tts!!.stop(); state(false); result.error("speech-error", "The device could not read this lesson. Please try again.", null) }
                                    else result.success(null)
                                }
                            }
                        }
                        if (ready) speak() else {
                            tts?.shutdown()
                            tts = TextToSpeech(this) { status ->
                                runOnUiThread {
                                    ready = status == TextToSpeech.SUCCESS
                                    if (ready) speak() else result.error("voice-unavailable", "The device speech engine could not start.", null)
                                }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    private fun state(value: Boolean) { runOnUiThread { channel?.invokeMethod("speechState", value) } }
    override fun onPause() { generation++; tts?.stop(); state(false); super.onPause() }
    override fun onDestroy() { generation++; tts?.stop(); tts?.shutdown(); channel = null; super.onDestroy() }
}
