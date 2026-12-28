package com.victorengineer.foodtracker

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Bundled 100% offline Google ML Kit bridge for Latin OCR (nutrition labels)
 * and barcode scanning (from file path or native [BarcodeScannerActivity]).
 */
class MlKitHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/mlkit"
        const val REQUEST_CODE_BARCODE = 4104
        private const val TEMP_PREFIX = "mlkit_"
        private const val TEMP_SUFFIX = ".jpg"
    }

    private val appContext: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var pendingBarcodeResult: MethodChannel.Result? = null
    private var pendingBarcodeReplied = AtomicBoolean(false)

    @Volatile
    private var disposed = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "ocrFromPath" -> handleOcrFromPath(call, result)
            "ocrFromBytes" -> handleOcrFromBytes(call, result)
            "scanBarcodeFromPath" -> handleBarcodeFromPath(call, result)
            "scanBarcodeFromCamera" -> handleBarcodeFromCamera(result)
            else -> result.notImplemented()
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE_BARCODE) return false
        val callback = pendingBarcodeResult ?: return true
        if (!pendingBarcodeReplied.compareAndSet(false, true)) return true
        pendingBarcodeResult = null
        if (resultCode == Activity.RESULT_OK) {
            val barcode = data?.getStringExtra(BarcodeScannerActivity.EXTRA_BARCODE)?.trim()
            callback.success(barcode?.takeIf { it.isNotEmpty() })
        } else {
            val error = data?.getStringExtra(BarcodeScannerActivity.EXTRA_ERROR)
            if (error == "CAMERA_PERMISSION_DENIED" || error == "CAMERA_UNAVAILABLE") {
                callback.error(error, "Camera barcode scan unavailable", null)
            } else {
                callback.success(null)
            }
        }
        return true
    }

    fun dispose() {
        disposed = true
        mainHandler.removeCallbacksAndMessages(null)
        val callback = pendingBarcodeResult
        if (callback != null && pendingBarcodeReplied.compareAndSet(false, true)) {
            pendingBarcodeResult = null
            callback.success(null)
        }
        try {
            executor.shutdownNow()
        } catch (_: Exception) {
        }
    }

    private fun handleOcrFromPath(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")?.trim().orEmpty()
        if (path.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "path must not be empty", null)
            return
        }
        runOcrFile(File(path), deleteAfter = false, result = result)
    }

    private fun handleOcrFromBytes(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null || bytes.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "bytes must not be null or empty", null)
            return
        }
        if (disposed) {
            result.error("DISPOSED", "MlKitHandler was disposed", null)
            return
        }
        try {
            executor.execute {
                val tempFile = try {
                    File.createTempFile(TEMP_PREFIX, TEMP_SUFFIX, appContext.cacheDir).also { file ->
                        FileOutputStream(file).use { stream ->
                            stream.write(bytes)
                            stream.flush()
                        }
                    }
                } catch (e: Exception) {
                    postError(result, "MLKIT_IO_ERROR", e.localizedMessage ?: "Failed to stage image")
                    return@execute
                }
                processOcrFile(tempFile, deleteAfter = true, result = result)
            }
        } catch (e: Exception) {
            result.error("MLKIT_ERROR", e.localizedMessage ?: "Executor unavailable", null)
        }
    }

    private fun runOcrFile(file: File, deleteAfter: Boolean, result: MethodChannel.Result) {
        if (disposed) {
            result.error("DISPOSED", "MlKitHandler was disposed", null)
            return
        }
        try {
            executor.execute { processOcrFile(file, deleteAfter, result) }
        } catch (e: Exception) {
            result.error("MLKIT_ERROR", e.localizedMessage ?: "Executor unavailable", null)
        }
    }

    private fun processOcrFile(file: File, deleteAfter: Boolean, result: MethodChannel.Result) {
        if (!file.exists() || !file.isFile) {
            if (deleteAfter) safeDelete(file)
            postError(result, "FILE_NOT_FOUND", "Image file does not exist")
            return
        }
        val image = try {
            InputImage.fromFilePath(appContext, Uri.fromFile(file))
        } catch (e: Exception) {
            if (deleteAfter) safeDelete(file)
            postError(result, "MLKIT_INPUT_ERROR", e.localizedMessage ?: "Unable to read image")
            return
        }

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val replied = AtomicBoolean(false)
        recognizer.process(image)
            .addOnSuccessListener { visionText ->
                val blocks = visionText.textBlocks.mapNotNull { block ->
                    block.text.trim().takeIf { it.isNotEmpty() }
                }
                if (replied.compareAndSet(false, true)) {
                    postSuccess(
                        result,
                        mapOf(
                            "text" to visionText.text,
                            "blocks" to blocks
                        )
                    )
                }
            }
            .addOnFailureListener { e ->
                if (replied.compareAndSet(false, true)) {
                    postError(result, "MLKIT_OCR_ERROR", e.localizedMessage ?: "OCR failed")
                }
            }
            .addOnCompleteListener {
                try {
                    recognizer.close()
                } catch (_: Exception) {
                }
                if (deleteAfter) safeDelete(file)
            }
    }

    private fun handleBarcodeFromPath(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")?.trim().orEmpty()
        if (path.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "path must not be empty", null)
            return
        }
        if (disposed) {
            result.error("DISPOSED", "MlKitHandler was disposed", null)
            return
        }
        try {
            executor.execute {
                val file = File(path)
                if (!file.exists() || !file.isFile) {
                    postError(result, "FILE_NOT_FOUND", "Image file does not exist")
                    return@execute
                }
                val image = try {
                    InputImage.fromFilePath(appContext, Uri.fromFile(file))
                } catch (e: Exception) {
                    postError(result, "MLKIT_INPUT_ERROR", e.localizedMessage ?: "Unable to read image")
                    return@execute
                }

                val scanner = BarcodeScanning.getClient(buildBarcodeOptions())
                val replied = AtomicBoolean(false)
                scanner.process(image)
                    .addOnSuccessListener { barcodes ->
                        val value = barcodes.firstNotNullOfOrNull {
                            it.rawValue?.trim()?.takeIf(String::isNotEmpty)
                        }
                        if (replied.compareAndSet(false, true)) {
                            postSuccess(result, value)
                        }
                    }
                    .addOnFailureListener { e ->
                        if (replied.compareAndSet(false, true)) {
                            postError(result, "MLKIT_BARCODE_ERROR", e.localizedMessage ?: "Barcode scan failed")
                        }
                    }
                    .addOnCompleteListener {
                        try {
                            scanner.close()
                        } catch (_: Exception) {
                        }
                    }
            }
        } catch (e: Exception) {
            result.error("MLKIT_ERROR", e.localizedMessage ?: "Executor unavailable", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun handleBarcodeFromCamera(result: MethodChannel.Result) {
        if (disposed) {
            result.error("DISPOSED", "MlKitHandler was disposed", null)
            return
        }
        if (pendingBarcodeResult != null) {
            result.error("SCAN_IN_PROGRESS", "A barcode scan is already active", null)
            return
        }
        pendingBarcodeResult = result
        pendingBarcodeReplied = AtomicBoolean(false)
        try {
            val intent = Intent(activity, BarcodeScannerActivity::class.java)
            activity.startActivityForResult(intent, REQUEST_CODE_BARCODE)
        } catch (e: Exception) {
            if (pendingBarcodeReplied.compareAndSet(false, true)) {
                pendingBarcodeResult = null
                result.error("CAMERA_LAUNCH_ERROR", e.localizedMessage ?: "Unable to open scanner", null)
            }
        }
    }

    private fun buildBarcodeOptions(): BarcodeScannerOptions = BarcodeScannerOptions.Builder()
        .setBarcodeFormats(
            Barcode.FORMAT_EAN_13,
            Barcode.FORMAT_EAN_8,
            Barcode.FORMAT_UPC_A,
            Barcode.FORMAT_UPC_E,
            Barcode.FORMAT_CODE_128,
            Barcode.FORMAT_CODE_39,
            Barcode.FORMAT_QR_CODE
        )
        .build()

    private fun safeDelete(file: File) {
        try {
            if (file.exists()) file.delete()
        } catch (_: Exception) {
        }
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post {
            if (!disposed) result.success(value)
        }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post {
            if (!disposed) result.error(code, message, null)
        }
    }
}
