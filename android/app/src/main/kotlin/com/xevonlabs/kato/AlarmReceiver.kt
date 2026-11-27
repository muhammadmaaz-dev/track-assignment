package com.xevonlabs.kato

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import androidx.core.content.ContextCompat

class AlarmReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE_ALARM = "com.xevonlabs.kato.ACTION_FIRE_ALARM"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AlarmForegroundService.EXTRA_ALARM_ID, 0)
        val taskId = intent.getStringExtra(AlarmForegroundService.EXTRA_TASK_ID) ?: return
        val title = intent.getStringExtra(AlarmForegroundService.EXTRA_TITLE) ?: "Task Reminder"
        val reminderContext =
            intent.getStringExtra(AlarmForegroundService.EXTRA_CONTEXT) ?: "Deadline: Due Now"

        // Acquire a brief wake lock so CPU & screen wake immediately
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        @Suppress("DEPRECATION")
        val wakeLock = powerManager.newWakeLock(
            PowerManager.FULL_WAKE_LOCK or
                PowerManager.ACQUIRE_CAUSES_WAKEUP or
                PowerManager.ON_AFTER_RELEASE,
            "kato:AlarmReceiverWakeLock",
        )
        wakeLock.acquire(15_000L)

        AlarmStorage.removeAlarm(context, id)

        val serviceIntent = Intent(context, AlarmForegroundService::class.java).apply {
            action = AlarmForegroundService.ACTION_START_ALARM
            putExtra(AlarmForegroundService.EXTRA_ALARM_ID, id)
            putExtra(AlarmForegroundService.EXTRA_TASK_ID, taskId)
            putExtra(AlarmForegroundService.EXTRA_TITLE, title)
            putExtra(AlarmForegroundService.EXTRA_CONTEXT, reminderContext)
        }
        ContextCompat.startForegroundService(context, serviceIntent)
    }
}
