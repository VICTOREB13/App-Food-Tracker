package com.victorengineer.foodtracker

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.os.Handler
import android.os.Looper
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Off-main-thread native Android image decoder, EXIF orientator, resizer, and
 * JPEG compressor using two-pass [BitmapFactory] decode + [ExifInterface].
 * Produces the primary compressed image and an optional gate thumbnail from a
 * single decode pass, recycling every intermediate bitmap in `finally` blocks.
 */
class ImageTransformHandler(context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/image_transform"
        private const val DEFAULT_MAX_DIMENSION = 768
        private const val DEFAULT_QUALITY = 74
        private const val DEFAULT_THUMBNAIL_QUALITY = 70
        private const val TEMP_PREFIX = "img_tx_"
        private const val TEMP_SUFFIX = ".tmp"
    }

    private val appContext: Context = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile
    private var disposed = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "transformFile" -> handleTransformFile(call, result)
            "transformBytes" -> handleTransformBytes(call, result)
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        disposed = true
        mainHandler.removeCallbacksAndMessages(null)
        try {
            executor.shutdownNow()
        } catch (_: Exception) {
        }
    }

    private fun handleTransformFile(call: MethodCall, result: MethodChannel.Result) {
        val inputPath = call.argument<String>("inputPath")?.trim().orEmpty()
        if (inputPath.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "inputPath must not be empty", null)
            return
        }
        val params = parseParams(call)
        submitTask(result) {
            val file = File(inputPath)
            if (!file.exists() || !file.isFile) {
                throw IllegalArgumentException("Input image file does not exist: $inputPath")
            }
            transformFromFile(file, params)
        }
    }

    private fun handleTransformBytes(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null || bytes.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "bytes must not be null or empty", null)
            return
        }
        val params = parseParams(call)
        submitTask(result) {
            val tempFile = File.createTempFile(TEMP_PREFIX, TEMP_SUFFIX, appContext.cacheDir)
            try {
                FileOutputStream(tempFile).use { stream ->
                    stream.write(bytes)
                    stream.flush()
                }
                transformFromFile(tempFile, params)
            } finally {
                try {
                    if (tempFile.exists()) tempFile.delete()
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun parseParams(call: MethodCall): TransformParams {
        val maxDim = (call.argument<Int>("maxDimension") ?: DEFAULT_MAX_DIMENSION).coerceAtLeast(16)
        val quality = (call.argument<Int>("quality") ?: DEFAULT_QUALITY).coerceIn(1, 100)
        val thumbMax = call.argument<Int>("thumbnailMaxDimension")?.takeIf { it > 0 }?.coerceAtLeast(16)
        val thumbQuality = (call.argument<Int>("thumbnailQuality") ?: DEFAULT_THUMBNAIL_QUALITY).coerceIn(1, 100)
        val outputPath = call.argument<String>("outputPath")?.trim()?.takeIf { it.isNotEmpty() }
        val thumbOutputPath = call.argument<String>("thumbnailOutputPath")?.trim()?.takeIf { it.isNotEmpty() }
        return TransformParams(maxDim, quality, thumbMax, thumbQuality, outputPath, thumbOutputPath)
    }

    private fun submitTask(result: MethodChannel.Result, block: () -> Map<String, Any?>) {
        if (disposed) {
            result.error("DISPOSED", "ImageTransformHandler was disposed", null)
            return
        }
        try {
            executor.execute {
                try {
                    val payload = block()
                    mainHandler.post {
                        if (!disposed) result.success(payload)
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        if (!disposed) {
                            result.error(
                                "IMAGE_TRANSFORM_ERROR",
                                e.localizedMessage ?: "Native image transform failed",
                                null
                            )
                        }
                    }
                } catch (e: OutOfMemoryError) {
                    mainHandler.post {
                        if (!disposed) {
                            result.error(
                                "IMAGE_OOM",
                                e.localizedMessage ?: "Out of memory decoding image",
                                null
                            )
                        }
                    }
                }
            }
        } catch (e: Exception) {
            result.error("IMAGE_TRANSFORM_ERROR", e.localizedMessage ?: "Executor unavailable", null)
        }
    }

    private fun transformFromFile(file: File, params: TransformParams): Map<String, Any?> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, bounds)
        val srcWidth = bounds.outWidth
        val srcHeight = bounds.outHeight
        if (srcWidth <= 0 || srcHeight <= 0) {
            throw IllegalArgumentException("Unable to decode image bounds")
        }

        val orientation = readExifOrientation(file)
        val targetMax = max(params.maxDimension, params.thumbnailMaxDimension ?: 0)
        val sampleSize = calculateInSampleSize(srcWidth, srcHeight, targetMax)

        val decodeOptions = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }

        var decoded: Bitmap? = null
        var oriented: Bitmap? = null
        var primary: Bitmap? = null
        var thumbnail: Bitmap? = null

        try {
            decoded = BitmapFactory.decodeFile(file.absolutePath, decodeOptions)
                ?: throw IllegalStateException("BitmapFactory failed to decode image")

            oriented = applyExifOrientation(decoded, orientation)
            if (oriented !== decoded) {
                decoded.recycle()
                decoded = null
            }

            primary = scaleDownIfNeeded(oriented, params.maxDimension)
            if (primary !== oriented) {
                oriented.recycle()
                oriented = null
            }

            val primaryBytes = compressJpeg(primary, params.quality)
            var savedPrimaryPath: String? = null
            if (params.outputPath != null) {
                writeBytesAtomically(File(params.outputPath), primaryBytes)
                savedPrimaryPath = params.outputPath
            }

            val response = HashMap<String, Any?>()
            response["primaryWidth"] = primary.width
            response["primaryHeight"] = primary.height
            response["primaryPath"] = savedPrimaryPath
            if (savedPrimaryPath == null) {
                response["primaryBytes"] = primaryBytes
            }

            val thumbMax = params.thumbnailMaxDimension
            if (thumbMax != null) {
                thumbnail = scaleDownIfNeeded(primary, thumbMax)
                val thumbBytes = compressJpeg(thumbnail, params.thumbnailQuality)
                var savedThumbPath: String? = null
                if (params.thumbnailOutputPath != null) {
                    writeBytesAtomically(File(params.thumbnailOutputPath), thumbBytes)
                    savedThumbPath = params.thumbnailOutputPath
                }
                response["thumbnailPath"] = savedThumbPath
                if (savedThumbPath == null) {
                    response["thumbnailBytes"] = thumbBytes
                }
            }

            return response
        } finally {
            if (thumbnail != null && thumbnail !== primary && !thumbnail.isRecycled) {
                thumbnail.recycle()
            }
            if (primary != null && primary !== oriented && !primary.isRecycled) {
                primary.recycle()
            }
            if (oriented != null && oriented !== decoded && !oriented.isRecycled) {
                oriented.recycle()
            }
            if (decoded != null && !decoded.isRecycled) {
                decoded.recycle()
            }
        }
    }

    private fun readExifOrientation(file: File): Int {
        return try {
            val exif = ExifInterface(file.absolutePath)
            exif.getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun calculateInSampleSize(width: Int, height: Int, reqMaxDimension: Int): Int {
        var inSampleSize = 1
        val largest = max(width, height)
        if (largest > reqMaxDimension) {
            val halfLargest = largest / 2
            while ((halfLargest / inSampleSize) >= reqMaxDimension) {
                inSampleSize *= 2
            }
        }
        return inSampleSize.coerceAtLeast(1)
    }

    private fun applyExifOrientation(source: Bitmap, orientation: Int): Bitmap {
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                matrix.setRotate(180f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.setRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.setRotate(-90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(-90f)
            else -> return source
        }
        return Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
    }

    private fun scaleDownIfNeeded(source: Bitmap, maxDimension: Int): Bitmap {
        val width = source.width
        val height = source.height
        val largest = max(width, height)
        if (largest <= maxDimension) return source

        val scale = maxDimension.toFloat() / largest.toFloat()
        val targetWidth = (width * scale).roundToInt().coerceAtLeast(1)
        val targetHeight = (height * scale).roundToInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(source, targetWidth, targetHeight, true)
    }

    private fun compressJpeg(bitmap: Bitmap, quality: Int): ByteArray {
        val stream = ByteArrayOutputStream()
        val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(1, 100), stream)
        if (!ok) {
            throw IllegalStateException("Bitmap JPEG compression returned false")
        }
        return stream.toByteArray()
    }

    private fun writeBytesAtomically(destination: File, bytes: ByteArray) {
        destination.parentFile?.let { parent ->
            if (!parent.exists()) parent.mkdirs()
        }
        FileOutputStream(destination).use { out ->
            out.write(bytes)
            out.flush()
        }
    }

    private data class TransformParams(
        val maxDimension: Int,
        val quality: Int,
        val thumbnailMaxDimension: Int?,
        val thumbnailQuality: Int,
        val outputPath: String?,
        val thumbnailOutputPath: String?
    )
}
