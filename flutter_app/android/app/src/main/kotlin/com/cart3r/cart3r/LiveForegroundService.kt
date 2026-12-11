package com.cart3r.cart3r

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/// Foreground service that keeps a user-started live session (screen
/// share + voice, demo, group call, 1-1 call) alive while the app is in
/// the background.
///
/// Honest-by-design rules:
///  * Started ONLY from Dart (`cart3r/live_fgs` channel) while the app is
///    in the foreground, after the user tapped Start/Accept and, for
///    screen share, after the Android system consent dialog.
///  * Always shows a calm, visible notification ("Support চলছে /
///    Support active" or the title/body Dart passes) with an End action.
///    Tapping End calls back into Dart, which ends the session on the
///    server and stops this service.
///  * Never starts on its own: if Android restarts it with a null intent
///    (process was killed, so the live session is gone anyway) it stops
///    itself immediately instead of lingering.
class LiveForegroundService : Service() {

    companion object {
        const val ACTION_START = "com.cart3r.cart3r.live.START"
        const val ACTION_STOP = "com.cart3r.cart3r.live.STOP"
        const val ACTION_END = "com.cart3r.cart3r.live.END"

        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_END_LABEL = "endLabel"
        const val EXTRA_TYPES = "types" // e.g. "mediaProjection|microphone"

        private const val CHANNEL_ID = "cart3r_live"
        private const val NOTIFICATION_ID = 4201

        /// Set by MainActivity; invoked (on the UI thread there) when the
        /// user taps End on the notification.
        @Volatile
        var endCallback: (() -> Unit)? = null
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_END -> {
                val callback = endCallback
                if (callback != null) {
                    // Dart ends the session (server + room) and then stops
                    // this service via the channel.
                    callback.invoke()
                } else {
                    // No Dart side listening (engine gone): the session
                    // cannot be alive, so do not linger.
                    stopForegroundCompat()
                    stopSelf()
                }
                return START_NOT_STICKY
            }
            ACTION_STOP -> {
                stopForegroundCompat()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val title = intent.getStringExtra(EXTRA_TITLE)
                    ?: "Support চলছে / Support active"
                val body = intent.getStringExtra(EXTRA_BODY)
                    ?: "লাইভ সেশন চলছে — শেষ করতে End চাপুন। / Live session is on — tap End to finish."
                val endLabel = intent.getStringExtra(EXTRA_END_LABEL) ?: "End"
                val types = intent.getStringExtra(EXTRA_TYPES)
                    ?: "mediaProjection|microphone"
                val notification = buildNotification(title, body, endLabel)
                startForegroundCompat(notification, types)
                acquireWakeLock()
                return START_STICKY
            }
            else -> {
                // Restarted by Android with no intent after process death:
                // the Dart room is gone, so stop instead of showing a
                // notification for a session that no longer exists.
                stopSelf()
                return START_NOT_STICKY
            }
        }
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Live session",
            // Calm: visible in the shade, no sound, no heads-up popup.
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Shows while a live support / demo / call session is active"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(title: String, body: String, endLabel: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_IMMUTABLE
            } else {
                0
            }
        val contentPending = PendingIntent.getActivity(
            this, 0, openIntent, pendingFlags,
        )
        val endIntent = Intent(this, LiveForegroundService::class.java).apply {
            action = ACTION_END
        }
        val endPending = PendingIntent.getService(
            this, 1, endIntent, pendingFlags,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(contentPending)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_CALL)
            .addAction(
                // Deprecated int-icon constructor: works on minSdk 21 too
                // (the Icon constructor needs API 23). Icon 0 = no icon.
                @Suppress("DEPRECATION")
                Notification.Action.Builder(0, endLabel, endPending).build(),
            )
            .build()
    }

    private fun startForegroundCompat(notification: Notification, types: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            var mask = 0
            if (types.contains("mediaProjection")) {
                mask = mask or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            }
            // FOREGROUND_SERVICE_TYPE_MICROPHONE exists from API 30.
            if (types.contains("microphone") &&
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
            ) {
                mask = mask or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            }
            if (mask != 0) {
                startForeground(NOTIFICATION_ID, notification, mask)
                return
            }
        }
        startForeground(NOTIFICATION_ID, notification)
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        releaseWakeLock()
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val power = getSystemService(PowerManager::class.java) ?: return
            wakeLock = power.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "cart3r:live_session",
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {
            // Wake lock is best-effort; the foreground service itself is
            // what keeps the session alive.
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {
            // Already released.
        }
        wakeLock = null
    }
}
