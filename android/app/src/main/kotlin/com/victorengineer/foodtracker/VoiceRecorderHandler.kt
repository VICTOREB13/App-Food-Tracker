package com.victorengineer.foodtracker

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class VoiceRecorderHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/voice_recorder"
        const val REQUEST_CODE_AUDIO = 4102
        private const val SAMPLE_RATE_HZ = 16000
        private const val BIT_RATE_BPS = 32000
        private const val MAX_AMPLITUDE_SCALE = 32767.0
        private const val MAX_DURATION_MS = 180_000
        private const val MAX_FILE_BYTES = 2 * 1024 * 1024L
        private const val TEMP_FILE_PREFIX = "voice_meal_"
        private const val TEMP_FILE_SUFFIX = ".m4a"
    }

    private var recorder: MediaRecorder? = null
    private var outputFile: File? = null
    private var pendingStartResult: MethodChannel.Result? = null
    private var isRecording: Boolean = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> handleStart(result)
            "getAmplitude" -> result.success(currentNormalizedAmplitude())
            "stop" -> result.success(stopAndReadBytes())
            "cancel" -> {
                val pending = pendingStartResult
                pendingStartResult = null
                pending?.success(false)
                releaseRecorder(deleteFile = true)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun handlePermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE_AUDIO) return false
        val pending = pendingStartResult ?: return true
        pendingStartResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            startRecording(pending)
        } else {
            pending.success(false)
        }
        return true
    }

    fun dispose() {
        val pending = pendingStartResult
        pendingStartResult = null
        pending?.success(false)
        releaseRecorder(deleteFile = true)
    }

    private fun handleStart(result: MethodChannel.Result) {
        if (isRecording) {
            result.success(true)
            return
        }
        if (pendingStartResult != null) {
            result.success(false)
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pendingStartResult = result
            try {
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.RECORD_AUDIO),
                    REQUEST_CODE_AUDIO
                )
            } catch (_: Exception) {
                pendingStartResult = null
                result.success(false)
            }
            return
        }
        startRecording(result)
    }

    private fun startRecording(result: MethodChannel.Result) {
        releaseRecorder(deleteFile = true)
        sweepStaleTempFiles()
        val file = File(activity.cacheDir, "$TEMP_FILE_PREFIX${System.currentTimeMillis()}$TEMP_FILE_SUFFIX")
        var mediaRecorder: MediaRecorder? = null
        try {
            mediaRecorder = createMediaRecorder().apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(SAMPLE_RATE_HZ)
                setAudioEncodingBitRate(BIT_RATE_BPS)
                setMaxDuration(MAX_DURATION_MS)
                setMaxFileSize(MAX_FILE_BYTES)
                setOutputFile(file.absolutePath)
                prepare()
                start()
            }
            recorder = mediaRecorder
            outputFile = file
            isRecording = true
            result.success(true)
        } catch (e: Exception) {
            mediaRecorder?.let { safeRelease(it) }
            if (file.exists()) {
                file.delete()
            }
            recorder = null
            outputFile = null
            isRecording = false
            result.error(
                "RECORDER_ERROR",
                e.localizedMessage ?: "Failed to start recording",
                null
            )
        }
    }

    private fun sweepStaleTempFiles() {
        try {
            activity.cacheDir.listFiles { file ->
                file.isFile &&
                    file.name.startsWith(TEMP_FILE_PREFIX) &&
                    file.name.endsWith(TEMP_FILE_SUFFIX)
            }?.forEach { stale ->
                try {
                    stale.delete()
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun createMediaRecorder(): MediaRecorder {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(activity)
        } else {
            MediaRecorder()
        }
    }

    private fun currentNormalizedAmplitude(): Double {
        val activeRecorder = recorder ?: return 0.0
        if (!isRecording) return 0.0
        return try {
            (activeRecorder.maxAmplitude / MAX_AMPLITUDE_SCALE).coerceIn(0.0, 1.0)
        } catch (_: Exception) {
            0.0
        }
    }

    private fun stopAndReadBytes(): ByteArray? {
        val activeRecorder = recorder
        val file = outputFile
        val wasRecording = isRecording
        recorder = null
        outputFile = null
        isRecording = false

        var stopSucceeded = false
        if (activeRecorder != null) {
            try {
                if (wasRecording) {
                    activeRecorder.stop()
                    stopSucceeded = true
                }
            } catch (_: RuntimeException) {
                stopSucceeded = false
            } finally {
                safeRelease(activeRecorder)
            }
        }

        return try {
            if (stopSucceeded && file != null && file.exists()) {
                val length = file.length()
                if (length <= 0L || length > MAX_FILE_BYTES) {
                    null
                } else {
                    val bytes = file.readBytes()
                    if (bytes.isNotEmpty()) bytes else null
                }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            if (file != null && file.exists()) {
                file.delete()
            }
        }
    }

    private fun releaseRecorder(deleteFile: Boolean) {
        val activeRecorder = recorder
        val file = outputFile
        val wasRecording = isRecording
        recorder = null
        outputFile = null
        isRecording = false

        if (activeRecorder != null) {
            if (wasRecording) {
                try {
                    activeRecorder.stop()
                } catch (_: RuntimeException) {
                }
            }
            safeRelease(activeRecorder)
        }
        if (deleteFile && file != null && file.exists()) {
            file.delete()
        }
    }

    private fun safeRelease(mediaRecorder: MediaRecorder) {
        try {
            mediaRecorder.reset()
        } catch (_: Exception) {
        }
        try {
            mediaRecorder.release()
        } catch (_: Exception) {
        }
    }
}
