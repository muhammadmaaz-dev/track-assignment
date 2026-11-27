package com.xevonlabs.kato

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import io.flutter.FlutterInjector

class AlarmForegroundService : Service() {
    companion object {
        const val ACTION_START_ALARM = "com.xevonlabs.kato.ACTION_START_ALARM"
        const val ACTION_STOP_ALARM = "com.xevonlabs.kato.ACTION_STOP_ALARM"

        const val EXTRA_ALARM_ID = "extra_alarm_id"
        const val EXTRA_TASK_ID = "extra_task_id"
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_CONTEXT = "extra_context"

        private const val CHANNEL_ID = "kato_native_alarm_channel"
        private const val CHANNEL_NAME = "Kato Alarms"
        private const val DEFAULT_NOTIF_ID = 777001

        @Volatile
        var isServiceRinging: Boolean = false
            private set

        fun stop(context: Context) {
            val stopIntent = Intent(context, AlarmForegroundService::class.java).apply {
                action = ACTION_STOP_ALARM
            }
            try {
                context.startService(stopIntent)
            } catch (_: Exception) {
                context.stopService(Intent(context, AlarmForegroundService::class.java))
            }
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var serviceWakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP_ALARM) {
            stopAlarmAndSelf()
            return START_NOT_STICKY
        }

        val alarmId = intent?.getIntExtra(EXTRA_ALARM_ID, DEFAULT_NOTIF_ID) ?: DEFAULT_NOTIF_ID
        val taskId = intent?.getStringExtra(EXTRA_TASK_ID) ?: ""
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Task Reminder"
        val reminderContext = intent?.getStringExtra(EXTRA_CONTEXT) ?: "Deadline: Due Now"

        ensureNotificationChannel()

        val fullScreenIntent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_CONTEXT, reminderContext)
        }

        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            alarmId,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val dismissIntent = Intent(this, AlarmForegroundService::class.java).apply {
            action = ACTION_STOP_ALARM
        }
        val dismissPendingIntent = PendingIntent.getService(
            this,
            alarmId + 10000,
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.notification_icon)
            .setContentTitle("🚨 $title")
            .setContentText(reminderContext)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .addAction(0, "Dismiss", dismissPendingIntent)
            .build()

        startForeground(DEFAULT_NOTIF_ID, notification)

        isServiceRinging = true
        acquireWakeLock()
        startAlarmAudio()
        startVibration()

        // Also attempt to bring MainActivity forward directly (handles unlocked
        // background state when fullScreenIntent alone would only post a heads-up).
        try {
            startActivity(fullScreenIntent)
        } catch (_: Exception) {}

        return START_NOT_STICKY
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Full-screen persistent alarm alerts"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    // MediaPlayer plays continuous audio on USAGE_ALARM
                    setSound(null, null)
                    enableVibration(false)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun acquireWakeLock() {
        try {
            if (serviceWakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            serviceWakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "kato:AlarmForegroundWakeLock",
            ).apply {
                acquire(10 * 60 * 1000L)
            }
        } catch (_: Exception) {}
    }

    private fun startAlarmAudio() {
        stopAlarmAudio()
        try {
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            player.isLooping = true

            var loadedFromAsset = false
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                if (!loader.initialized()) {
                    loader.startInitialization(applicationContext)
                }
                val assetKey = loader.getLookupKeyForAsset("assets/audio/meow_meow_alarm.mp3")
                val afd = assets.openFd(assetKey)
                player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
                loadedFromAsset = true
            } catch (_: Exception) {}

            if (!loadedFromAsset) {
                val fallbackUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                player.setDataSource(this, fallbackUri)
            }

            player.prepare()
            player.start()
            mediaPlayer = player
        } catch (_: Exception) {}
    }

    private fun stopAlarmAudio() {
        try {
            mediaPlayer?.apply {
                if (isPlaying) stop()
                reset()
                release()
            }
        } catch (_: Exception) {}
        mediaPlayer = null
    }

    private fun startVibration() {
        stopVibration()
        try {
            val v = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            vibrator = v
            val pattern = longArrayOf(0, 600, 500)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(pattern, 0)
            }
        } catch (_: Exception) {}
    }

    private fun stopVibration() {
        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
        vibrator = null
    }

    private fun stopAlarmAndSelf() {
        isServiceRinging = false
        stopAlarmAudio()
        stopVibration()
        try {
            if (serviceWakeLock?.isHeld == true) {
                serviceWakeLock?.release()
            }
        } catch (_: Exception) {}
        serviceWakeLock = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        isServiceRinging = false
        stopAlarmAudio()
        stopVibration()
        try {
            if (serviceWakeLock?.isHeld == true) {
                serviceWakeLock?.release()
            }
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
