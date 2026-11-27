package com.xevonlabs.kato

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_LOCKED_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            val now = System.currentTimeMillis()
            val alarms = AlarmStorage.getAllAlarms(context)
            for (alarm in alarms) {
                if (alarm.triggerAtMillis > now) {
                    AlarmScheduler.scheduleExactAlarm(
                        context = context,
                        id = alarm.id,
                        taskId = alarm.taskId,
                        title = alarm.title,
                        reminderContext = alarm.reminderContext,
                        triggerAtMillis = alarm.triggerAtMillis,
                    )
                } else {
                    AlarmStorage.removeAlarm(context, alarm.id)
                }
            }
        }
    }
}
