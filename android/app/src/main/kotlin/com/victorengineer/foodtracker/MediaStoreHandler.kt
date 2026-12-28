package com.victorengineer.foodtracker

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MediaStoreHandler(context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/media_store"
        private const val DEFAULT_RELATIVE_PATH = "Pictures/FoodTracker/images"
        private const val DEFAULT_MIME_TYPE = "image/jpeg"
    }

    private val appContext: Context = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newFixedThreadPool(2)
    @Volatile
    private var disposed = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveImageToPublicGallery" -> handleSaveImage(call, result)
            "deletePublicImage" -> handleDeletePublicImage(call, result)
            "scanFile" -> handleScanFile(call, result)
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

    private fun handleSaveImage(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null || bytes.isEmpty()) {
            result.error("INVALID_ARGUMENTS", "bytes must not be null or empty", null)
            return
        }
        val relativePath = sanitizeRelativePath(call.argument<String>("relativePath"))
        val displayName = sanitizeDisplayName(call.argument<String>("displayName"))
        val mimeType = sanitizeMimeType(call.argument<String>("mimeType"))
        submitIo(result) {
            saveImage(bytes, relativePath, displayName, mimeType)
        }
    }

    private fun handleDeletePublicImage(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        if (filePath.isNullOrBlank()) {
            result.success(false)
            return
        }
        submitIo(result) { deletePublicImage(filePath) }
    }

    private fun handleScanFile(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        if (filePath.isNullOrBlank()) {
            result.success(false)
            return
        }
        submitIo(result) {
            try {
                MediaScannerConnection.scanFile(appContext, arrayOf(filePath), null, null)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun <T> submitIo(result: MethodChannel.Result, task: () -> T) {
        if (disposed) {
            result.error("DISPOSED", "MediaStoreHandler was disposed", null)
            return
        }
        try {
            executor.execute {
                try {
                    val value = task()
                    mainHandler.post {
                        if (!disposed) result.success(value)
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        if (!disposed) {
                            result.error(
                                "MEDIASTORE_ERROR",
                                e.localizedMessage ?: "MediaStore operation failed",
                                null
                            )
                        }
                    }
                }
            }
        } catch (e: Exception) {
            result.error("MEDIASTORE_ERROR", e.localizedMessage ?: "Executor unavailable", null)
        }
    }

    private fun saveImage(
        bytes: ByteArray,
        relativePath: String,
        displayName: String,
        mimeType: String
    ): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveImageApi29Plus(bytes, relativePath, displayName, mimeType)
        } else {
            saveImageLegacy(bytes, relativePath, displayName, mimeType)
        }
    }

    private fun saveImageApi29Plus(
        bytes: ByteArray,
        relativePath: String,
        displayName: String,
        mimeType: String
    ): String {
        val resolver = appContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, normalizeRelativePath(relativePath))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        var uri: Uri? = null
        try {
            uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("MediaStore insert returned null")
            val output = resolver.openOutputStream(uri)
                ?: throw IOException("Unable to open MediaStore output stream")
            output.use { stream ->
                stream.write(bytes)
                stream.flush()
            }
            val completedValues = ContentValues().apply {
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            resolver.update(uri, completedValues, null, null)
            val dataPath = queryDataPath(resolver, uri)
            if (!dataPath.isNullOrBlank()) return dataPath
            return buildPublicFile(relativePath, displayName).absolutePath
        } catch (e: Exception) {
            if (uri != null) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                }
            }
            throw e
        }
    }

    private fun saveImageLegacy(
        bytes: ByteArray,
        relativePath: String,
        displayName: String,
        mimeType: String
    ): String {
        val file = buildPublicFile(relativePath, displayName)
        val parent = file.parentFile
            ?: throw IOException("Unable to resolve public pictures directory")
        if (!parent.exists() && !parent.mkdirs() && !parent.exists()) {
            throw IOException("Unable to create directory: ${parent.absolutePath}")
        }
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(
            appContext,
            arrayOf(file.absolutePath),
            arrayOf(mimeType),
            null
        )
        return file.absolutePath
    }

    @Suppress("DEPRECATION")
    private fun queryDataPath(resolver: ContentResolver, uri: Uri): String? {
        try {
            resolver.query(
                uri,
                arrayOf(MediaStore.Images.Media.DATA),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val columnIndex = cursor.getColumnIndex(MediaStore.Images.Media.DATA)
                    if (columnIndex >= 0) {
                        val value = cursor.getString(columnIndex)
                        if (!value.isNullOrBlank()) return value
                    }
                }
            }
        } catch (_: Exception) {
        }
        return null
    }

    @Suppress("DEPRECATION")
    private fun buildPublicFile(relativePath: String, displayName: String): File {
        val picturesRoot =
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
        val normalized = relativePath.trim('/')
        val picturesPrefix = "${Environment.DIRECTORY_PICTURES}/"
        val subPath = if (normalized.startsWith(picturesPrefix)) {
            normalized.removePrefix(picturesPrefix)
        } else {
            normalized
        }
        return File(picturesRoot, "$subPath/$displayName")
    }

    private fun deletePublicImage(filePath: String): Boolean {
        val file = File(filePath)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val displayName = file.name
                val relativePath = extractRelativePathForQuery(filePath)
                if (displayName.isNotBlank() && relativePath.isNotBlank()) {
                    val deletedRows = appContext.contentResolver.delete(
                        MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                        "${MediaStore.Images.Media.RELATIVE_PATH} = ? AND ${MediaStore.Images.Media.DISPLAY_NAME} = ?",
                        arrayOf(relativePath, displayName)
                    )
                    if (deletedRows > 0) return true
                }
            } catch (_: Exception) {
            }
        }
        val deleted = try {
            file.exists() && file.delete()
        } catch (_: Exception) {
            false
        }
        try {
            MediaScannerConnection.scanFile(appContext, arrayOf(filePath), null, null)
        } catch (_: Exception) {
        }
        return deleted
    }

    private fun extractRelativePathForQuery(filePath: String): String {
        val normalized = filePath.replace('\\', '/')
        val parent = normalized.substringBeforeLast('/', missingDelimiterValue = "")
        if (parent.isEmpty()) return normalizeRelativePath(DEFAULT_RELATIVE_PATH)
        val picturesMarker = "/${Environment.DIRECTORY_PICTURES}/"
        val markerIdx = parent.indexOf(picturesMarker)
        if (markerIdx >= 0) {
            val rel = parent.substring(markerIdx + 1)
            return normalizeRelativePath(rel)
        }
        if (parent.endsWith("/${Environment.DIRECTORY_PICTURES}")) {
            return "${Environment.DIRECTORY_PICTURES}/"
        }
        return normalizeRelativePath(DEFAULT_RELATIVE_PATH)
    }

    private fun sanitizeRelativePath(raw: String?): String {
        val segments = raw.orEmpty()
            .replace('\\', '/')
            .split('/')
            .map { it.trim().replace("..", "") }
            .filter { it.isNotEmpty() && it != "." }
        return if (segments.isEmpty()) DEFAULT_RELATIVE_PATH else segments.joinToString("/")
    }

    private fun normalizeRelativePath(relativePath: String): String {
        return if (relativePath.endsWith("/")) relativePath else "$relativePath/"
    }

    private fun sanitizeDisplayName(raw: String?): String {
        val base = raw.orEmpty()
            .replace('\\', '/')
            .substringAfterLast('/')
            .replace("..", "")
            .trim()
        return base.ifEmpty { "meal_${System.currentTimeMillis()}.jpg" }
    }

    private fun sanitizeMimeType(raw: String?): String {
        val value = raw?.trim().orEmpty()
        return if (value.startsWith("image/")) value else DEFAULT_MIME_TYPE
    }
}
