package com.victorengineer.foodtracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/**
 * Keeps meal analysis alive when the Android screen turns off by holding a
 * dataSync foreground service notification, partial wake lock, and Wi-Fi lock
 * bounded by a 4-minute hard safety cap.
 *
 * Targets compileSdk 34 / Android 10–15 safely without overriding API 35-only
 * Service.onTimeout(Int, Int).
 */
class AnalysisForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "food_tracker_analysis_fg"
        const val NOTIFICATION_ID = 4201
        const val ACTION_START = "com.victorengineer.foodtracker.action.ANALYSIS_START"
        const val ACTION_UPDATE = "com.victorengineer.foodtracker.action.ANALYSIS_UPDATE"
        const val ACTION_STOP = "com.victorengineer.foodtracker.action.ANALYSIS_STOP"
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_TEXT = "extra_text"
        const val MAX_DURATION_MS = 4 * 60 * 1000L

        private const val CHANNEL_NAME = "Meal Analysis"
        private const val CHANNEL_DESCRIPTION =
            "Keeps meal analysis running while the screen is off"
        private const val WAKE_LOCK_TAG = "FoodTracker::AnalysisWakeLock"
        private const val WIFI_LOCK_TAG = "FoodTracker::AnalysisWifiLock"
        private const val DEFAULT_TITLE = "Food Tracker"
        private const val DEFAULT_TEXT = "Analyzing meal..."

        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var cachedContentIntent: PendingIntent? = null
    private val timeoutRunnable = Runnable { stopAndRelease() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopAndRelease()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                if (!isRunning) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                val title = readExtra(intent, EXTRA_TITLE, DEFAULT_TITLE)
                val text = readExtra(intent, EXTRA_TEXT, DEFAULT_TEXT)
                updateNotification(title, text)
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val title = readExtra(intent, EXTRA_TITLE, DEFAULT_TITLE)
                val text = readExtra(intent, EXTRA_TEXT, DEFAULT_TEXT)
                if (!startForegroundSafe(title, text)) {
                    stopAndRelease()
                    return START_NOT_STICKY
                }
                isRunning = true
                acquireLocks()
                scheduleSafetyTimeout()
                return START_NOT_STICKY
            }
            else -> {
                if (!isRunning) {
                    stopSelf()
                }
                return START_NOT_STICKY
            }
        }
    }

    override fun onDestroy() {
        isRunning = false
        releaseLocks()
        super.onDestroy()
    }

    private fun readExtra(intent: Intent, key: String, fallback: String): String {
        return intent.getStringExtra(key)?.takeIf { it.isNotBlank() } ?: fallback
    }

    private fun startForegroundSafe(title: String, text: String): Boolean {
        ensureNotificationChannel()
        val notification = buildNotification(title, text)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (_: Exception) {
            // Handles ForegroundServiceStartNotAllowedException on API 31+ gracefully.
            false
        }
    }

    private fun updateNotification(title: String, text: String) {
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            manager.notify(NOTIFICATION_ID, buildNotification(title, text))
        } catch (_: Exception) {
        }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = CHANNEL_DESCRIPTION
            setShowBadge(false)
            enableVibration(false)
            enableLights(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(channel)
    }

    private fun getOrCreateContentIntent(): PendingIntent? {
        cachedContentIntent?.let { return it }
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName) ?: return null
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(this, 0, launchIntent, pendingFlags).also {
            cachedContentIntent = it
        }
    }

    private fun buildNotification(title: String, text: String): Notification {
        val contentIntent = getOrCreateContentIntent()

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setProgress(0, 0, true)
            .apply {
                if (contentIntent != null) {
                    setContentIntent(contentIntent)
                }
            }
            .build()
    }

    private fun acquireLocks() {
        acquireWakeLock()
        acquireWifiLock()
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
                ?: return
            val lock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG)
                .apply { setReferenceCounted(false) }
            lock.acquire(MAX_DURATION_MS)
            wakeLock = lock
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireWifiLock() {
        try {
            if (wifiLock?.isHeld == true) return
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                ?: return
            val lock = wifiManager.createWifiLock(WifiManager.WIFI_MODE_FULL, WIFI_LOCK_TAG)
                .apply { setReferenceCounted(false) }
            lock.acquire()
            wifiLock = lock
        } catch (_: Exception) {
        }
    }

    private fun scheduleSafetyTimeout() {
        mainHandler.removeCallbacks(timeoutRunnable)
        mainHandler.postDelayed(timeoutRunnable, MAX_DURATION_MS)
    }

    private fun releaseLocks() {
        mainHandler.removeCallbacks(timeoutRunnable)
        try {
            wakeLock?.let { lock ->
                if (lock.isHeld) lock.release()
            }
        } catch (_: Exception) {
        } finally {
            wakeLock = null
        }
        try {
            wifiLock?.let { lock ->
                if (lock.isHeld) lock.release()
            }
        } catch (_: Exception) {
        } finally {
            wifiLock = null
        }
    }

    private fun stopAndRelease() {
        isRunning = false
        releaseLocks()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        stopSelf()
    }
}
