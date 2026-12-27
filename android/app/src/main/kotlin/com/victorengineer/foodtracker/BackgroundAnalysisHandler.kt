package com.victorengineer.foodtracker

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel bridge managing [AnalysisForegroundService] lifecycle and
 * exposing Android network metering/connectivity state to Dart.
 */
class BackgroundAnalysisHandler(context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.victorengineer.foodtracker/background_analysis"
        private const val DEFAULT_TITLE = "Food Tracker"
        private const val DEFAULT_TEXT = "Analyzing meal..."
    }

    private val appContext: Context = context.applicationContext
    private var disposed = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val title = call.argument<String>("title")?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_TITLE
                val text = call.argument<String>("text")?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_TEXT
                result.success(startService(title, text))
            }
            "update" -> {
                val title = call.argument<String>("title")?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_TITLE
                val text = call.argument<String>("text")?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_TEXT
                result.success(updateService(title, text))
            }
            "stop" -> result.success(stopService())
            "isMeteredNetwork" -> result.success(isMeteredNetwork())
            "isOnline" -> result.success(isOnline())
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        disposed = true
    }

    private fun startService(title: String, text: String): Boolean {
        if (disposed) return false
        return try {
            val intent = Intent(appContext, AnalysisForegroundService::class.java).apply {
                action = AnalysisForegroundService.ACTION_START
                putExtra(AnalysisForegroundService.EXTRA_TITLE, title)
                putExtra(AnalysisForegroundService.EXTRA_TEXT, text)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ContextCompat.startForegroundService(appContext, intent)
            } else {
                appContext.startService(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun updateService(title: String, text: String): Boolean {
        if (disposed || !AnalysisForegroundService.isRunning) return false
        return try {
            val intent = Intent(appContext, AnalysisForegroundService::class.java).apply {
                action = AnalysisForegroundService.ACTION_UPDATE
                putExtra(AnalysisForegroundService.EXTRA_TITLE, title)
                putExtra(AnalysisForegroundService.EXTRA_TEXT, text)
            }
            appContext.startService(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopService(): Boolean {
        return try {
            val intent = Intent(appContext, AnalysisForegroundService::class.java)
            appContext.stopService(intent)
        } catch (_: Exception) {
            false
        }
    }

    private fun isMeteredNetwork(): Boolean {
        return try {
            val cm = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
            cm.isActiveNetworkMetered
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun isOnline(): Boolean {
        return try {
            val cm = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return true
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val network = cm.activeNetwork ?: return false
                val capabilities = cm.getNetworkCapabilities(network) ?: return false
                capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            } else {
                cm.activeNetworkInfo?.isConnected == true
            }
        } catch (_: Exception) {
            true
        }
    }
}
