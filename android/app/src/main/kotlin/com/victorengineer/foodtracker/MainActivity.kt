package com.victorengineer.foodtracker

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

open class MainActivity: FlutterActivity() {
    private val installerChannelName = "com.victorengineer.foodtracker/app_installer"
    private var voiceRecorderChannel: MethodChannel? = null
    private var voiceRecorderHandler: VoiceRecorderHandler? = null
    private var mediaStoreChannel: MethodChannel? = null
    private var mediaStoreHandler: MediaStoreHandler? = null
    private var backgroundAnalysisChannel: MethodChannel? = null
    private var backgroundAnalysisHandler: BackgroundAnalysisHandler? = null
    private var imageTransformChannel: MethodChannel? = null
    private var imageTransformHandler: ImageTransformHandler? = null
    private var speechRecognizerChannel: MethodChannel? = null
    private var speechRecognizerHandler: SpeechRecognizerHandler? = null
    private var mlKitChannel: MethodChannel? = null
    private var mlKitHandler: MlKitHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        voiceRecorderChannel?.setMethodCallHandler(null)
        voiceRecorderHandler?.dispose()
        val handler = VoiceRecorderHandler(this)
        voiceRecorderHandler = handler
        voiceRecorderChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VoiceRecorderHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(handler)
        }

        releaseMediaStoreHandler()
        val storeHandler = MediaStoreHandler(this)
        mediaStoreHandler = storeHandler
        mediaStoreChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MediaStoreHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(storeHandler)
        }

        releaseBackgroundAnalysisHandler()
        val bgHandler = BackgroundAnalysisHandler(this)
        backgroundAnalysisHandler = bgHandler
        backgroundAnalysisChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BackgroundAnalysisHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(bgHandler)
        }

        releaseImageTransformHandler()
        val imgHandler = ImageTransformHandler(this)
        imageTransformHandler = imgHandler
        imageTransformChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ImageTransformHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(imgHandler)
        }

        releaseSpeechRecognizerHandler()
        val speechHandler = SpeechRecognizerHandler(this) { speechRecognizerChannel }
        speechRecognizerHandler = speechHandler
        speechRecognizerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SpeechRecognizerHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(speechHandler)
        }

        releaseMlKitHandler()
        val kitHandler = MlKitHandler(this)
        mlKitHandler = kitHandler
        mlKitChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MlKitHandler.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler(kitHandler)
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, installerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_ARGUMENTS", "filePath must not be null or empty", null)
                            return@setMethodCallHandler
                        }

                        val file = File(filePath)
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "APK file does not exist at path: $filePath", null)
                            return@setMethodCallHandler
                        }

                        try {
                            val contentUri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.fileprovider",
                                file
                            )

                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(contentUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }

                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.localizedMessage, e.message)
                        }
                    }
                    "canRequestPackageInstalls" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            result.success(packageManager.canRequestPackageInstalls())
                        } else {
                            result.success(true)
                        }
                    }
                    "getSupportedAbis" -> {
                        result.success(Build.SUPPORTED_ABIS.toList())
                    }
                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            try {
                                val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                                    data = Uri.parse("package:$packageName")
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("SETTINGS_ERROR", e.localizedMessage, e.message)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    "shareFile" -> {
                        val filePath = call.argument<String>("filePath")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val title = call.argument<String>("title") ?: "Compartir archivo"
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_ARGUMENTS", "filePath must not be null or empty", null)
                            return@setMethodCallHandler
                        }
                        val file = File(filePath)
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "File does not exist at: $filePath", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val contentUri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.fileprovider",
                                file
                            )
                            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                type = mimeType
                                putExtra(Intent.EXTRA_STREAM, contentUri)
                                clipData = ClipData.newRawUri("", contentUri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val chooser = Intent.createChooser(shareIntent, title).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(chooser)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SHARE_ERROR", e.localizedMessage, e.message)
                        }
                    }
                    "openFile" -> {
                        val filePath = call.argument<String>("filePath")
                        val mimeType = call.argument<String>("mimeType") ?: "*/*"
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_ARGUMENTS", "filePath must not be null or empty", null)
                            return@setMethodCallHandler
                        }
                        val file = File(filePath)
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "File does not exist at: $filePath", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val contentUri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.fileprovider",
                                file
                            )
                            val openIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(contentUri, mimeType)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(openIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_ERROR", e.localizedMessage, e.message)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (voiceRecorderHandler?.handlePermissionResult(requestCode, grantResults) == true) {
            return
        }
        if (speechRecognizerHandler?.handlePermissionResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (mlKitHandler?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        releaseVoiceRecorderHandler()
        releaseMediaStoreHandler()
        releaseBackgroundAnalysisHandler()
        releaseImageTransformHandler()
        releaseSpeechRecognizerHandler()
        releaseMlKitHandler()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        releaseVoiceRecorderHandler()
        releaseMediaStoreHandler()
        releaseBackgroundAnalysisHandler()
        releaseImageTransformHandler()
        releaseSpeechRecognizerHandler()
        releaseMlKitHandler()
        super.onDestroy()
    }

    private fun releaseVoiceRecorderHandler() {
        voiceRecorderChannel?.setMethodCallHandler(null)
        voiceRecorderChannel = null
        voiceRecorderHandler?.dispose()
        voiceRecorderHandler = null
    }

    private fun releaseMediaStoreHandler() {
        mediaStoreChannel?.setMethodCallHandler(null)
        mediaStoreChannel = null
        mediaStoreHandler?.dispose()
        mediaStoreHandler = null
    }

    private fun releaseBackgroundAnalysisHandler() {
        backgroundAnalysisChannel?.setMethodCallHandler(null)
        backgroundAnalysisChannel = null
        backgroundAnalysisHandler?.dispose()
        backgroundAnalysisHandler = null
    }

    private fun releaseImageTransformHandler() {
        imageTransformChannel?.setMethodCallHandler(null)
        imageTransformChannel = null
        imageTransformHandler?.dispose()
        imageTransformHandler = null
    }

    private fun releaseSpeechRecognizerHandler() {
        speechRecognizerChannel?.setMethodCallHandler(null)
        speechRecognizerChannel = null
        speechRecognizerHandler?.dispose()
        speechRecognizerHandler = null
    }

    private fun releaseMlKitHandler() {
        mlKitChannel?.setMethodCallHandler(null)
        mlKitChannel = null
        mlKitHandler?.dispose()
        mlKitHandler = null
    }
}
