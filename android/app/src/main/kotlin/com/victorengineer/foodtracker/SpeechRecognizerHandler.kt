package com.victorengineer.foodtracker

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Main-thread bridge for Android's on-device [SpeechRecognizer] preferring
 * offline recognition (`EXTRA_PREFER_OFFLINE = true`), partial transcript
 * callbacks, bounded timeout, and safe cleanup.
 */
class SpeechRecognizerHandler(
    private val activity: Activity,
    private val channelProvider: () -> MethodChannel?
) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/speech_recognizer"
        const val REQUEST_CODE_SPEECH = 4103
        private const val DEFAULT_TIMEOUT_MS = 15_000L
        private const val MIN_TIMEOUT_MS = 3_000L
        private const val MAX_TIMEOUT_MS = 60_000L
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var activeResult: MethodChannel.Result? = null
    private var resultReplied = AtomicBoolean(false)
    private var lastPartialTranscript: String = ""
    private var pendingRequest: ListenRequest? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var disposed = false

    private val timeoutRunnable = Runnable {
        val partial = lastPartialTranscript.trim()
        destroyRecognizer()
        if (partial.isNotEmpty()) {
            deliverSuccess(partial)
        } else {
            deliverError("TIMEOUT", "Speech recognition timed out")
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> runOnMain {
                val available = try {
                    SpeechRecognizer.isRecognitionAvailable(activity.applicationContext)
                } catch (_: Exception) {
                    false
                }
                result.success(available)
            }
            "startListening" -> handleStartListening(call, result)
            "stopListening" -> runOnMain {
                try {
                    recognizer?.stopListening()
                } catch (_: Exception) {
                }
                result.success(true)
            }
            "cancel" -> runOnMain {
                cancelPendingPermission()
                destroyRecognizer()
                deliverSuccess(null)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    fun handlePermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE_SPEECH) return false
        val pendingRes = pendingPermissionResult ?: return true
        val req = pendingRequest
        pendingPermissionResult = null
        pendingRequest = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted && req != null && !disposed) {
            startRecognizerOnMain(req, pendingRes)
        } else {
            pendingRes.error("INSUFFICIENT_PERMISSIONS", "Microphone permission denied", null)
        }
        return true
    }

    fun dispose() {
        disposed = true
        mainHandler.removeCallbacksAndMessages(null)
        cancelPendingPermission()
        destroyRecognizer()
        deliverSuccess(null)
    }

    private fun handleStartListening(call: MethodCall, result: MethodChannel.Result) {
        runOnMain {
            if (disposed) {
                result.error("DISPOSED", "SpeechRecognizerHandler was disposed", null)
                return@runOnMain
            }
            val language = call.argument<String>("language")?.trim().orEmpty()
            val preferOffline = call.argument<Boolean>("preferOffline") ?: true
            val timeoutMs = (call.argument<Int>("timeoutMs")?.toLong() ?: DEFAULT_TIMEOUT_MS)
                .coerceIn(MIN_TIMEOUT_MS, MAX_TIMEOUT_MS)
            val request = ListenRequest(language, preferOffline, timeoutMs)

            val granted = ContextCompat.checkSelfPermission(
                activity,
                Manifest.permission.RECORD_AUDIO
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                cancelPendingPermission()
                pendingRequest = request
                pendingPermissionResult = result
                try {
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQUEST_CODE_SPEECH
                    )
                } catch (_: Exception) {
                    pendingRequest = null
                    pendingPermissionResult = null
                    result.error("PERMISSION_ERROR", "Unable to request microphone permission", null)
                }
                return@runOnMain
            }

            startRecognizerOnMain(request, result)
        }
    }

    private fun startRecognizerOnMain(request: ListenRequest, result: MethodChannel.Result) {
        val available = try {
            SpeechRecognizer.isRecognitionAvailable(activity.applicationContext)
        } catch (_: Exception) {
            false
        }
        if (!available) {
            result.error("UNAVAILABLE", "On-device speech recognition is unavailable", null)
            return
        }

        // Cancel any previous in-flight session cleanly.
        destroyRecognizer()
        deliverSuccess(null)

        activeResult = result
        resultReplied = AtomicBoolean(false)
        lastPartialTranscript = ""

        val instance = try {
            SpeechRecognizer.createSpeechRecognizer(activity.applicationContext)
        } catch (e: Exception) {
            deliverError("UNAVAILABLE", e.localizedMessage ?: "Failed to create SpeechRecognizer")
            return
        }

        recognizer = instance
        instance.setRecognitionListener(buildListener())

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
            )
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, request.preferOffline)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            val localeTag = resolveLocaleTag(request.language)
            if (localeTag.isNotEmpty()) {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeTag)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, localeTag)
            }
        }

        mainHandler.postDelayed(timeoutRunnable, request.timeoutMs)
        try {
            instance.startListening(intent)
        } catch (e: Exception) {
            destroyRecognizer()
            deliverError("START_ERROR", e.localizedMessage ?: "Failed to start listening")
        }
    }

    private fun buildListener(): RecognitionListener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}

        override fun onError(error: Int) {
            val code = mapErrorCode(error)
            val partial = lastPartialTranscript.trim()
            destroyRecognizer()
            if (error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT && partial.isNotEmpty()) {
                deliverSuccess(partial)
            } else {
                deliverError(code, "Speech recognition error: $code")
            }
        }

        override fun onResults(results: Bundle?) {
            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            val text = matches?.firstOrNull()?.trim()
                ?.takeIf { it.isNotEmpty() }
                ?: lastPartialTranscript.trim().takeIf { it.isNotEmpty() }
            destroyRecognizer()
            deliverSuccess(text)
        }

        override fun onPartialResults(partialResults: Bundle?) {
            val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            val text = matches?.firstOrNull()?.trim().orEmpty()
            if (text.isNotEmpty()) {
                lastPartialTranscript = text
                try {
                    channelProvider()?.invokeMethod("onPartialResult", text)
                } catch (_: Exception) {
                }
            }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun resolveLocaleTag(raw: String): String {
        val lower = raw.lowercase()
        return when {
            lower.isEmpty() -> ""
            lower.contains('-') || lower.contains('_') -> raw.replace('_', '-')
            lower.startsWith("en") -> "en-US"
            lower.startsWith("es") -> "es-ES"
            else -> raw
        }
    }

    private fun mapErrorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_AUDIO -> "AUDIO"
        SpeechRecognizer.ERROR_CLIENT -> "CLIENT"
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "INSUFFICIENT_PERMISSIONS"
        SpeechRecognizer.ERROR_NETWORK -> "NETWORK"
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "NETWORK_TIMEOUT"
        SpeechRecognizer.ERROR_NO_MATCH -> "NO_MATCH"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "RECOGNIZER_BUSY"
        SpeechRecognizer.ERROR_SERVER -> "SERVER"
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "SPEECH_TIMEOUT"
        12 -> "LANGUAGE_NOT_SUPPORTED" // API 31+ ERROR_LANGUAGE_NOT_SUPPORTED
        13 -> "LANGUAGE_UNAVAILABLE"   // API 31+ ERROR_LANGUAGE_UNAVAILABLE
        else -> "UNKNOWN"
    }

    private fun cancelPendingPermission() {
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        pendingRequest = null
        pending?.success(null)
    }

    private fun destroyRecognizer() {
        mainHandler.removeCallbacks(timeoutRunnable)
        val instance = recognizer
        recognizer = null
        lastPartialTranscript = ""
        if (instance != null) {
            try {
                instance.cancel()
            } catch (_: Exception) {
            }
            try {
                instance.destroy()
            } catch (_: Exception) {
            }
        }
    }

    private fun deliverSuccess(value: String?) {
        val callback = activeResult ?: return
        if (resultReplied.compareAndSet(false, true)) {
            activeResult = null
            callback.success(value)
        }
    }

    private fun deliverError(code: String, message: String) {
        val callback = activeResult ?: return
        if (resultReplied.compareAndSet(false, true)) {
            activeResult = null
            callback.error(code, message, null)
        }
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    private data class ListenRequest(
        val language: String,
        val preferOffline: Boolean,
        val timeoutMs: Long
    )
}
