package com.xevonlabs.kato

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

data class ScheduledAlarmRecord(
    val id: Int,
    val taskId: String,
    val title: String,
    val reminderContext: String,
    val triggerAtMillis: Long,
)

object AlarmStorage {
    private const val PREFS_NAME = "kato_native_alarms"
    private const val KEY_ALARMS = "scheduled_alarms_json"

    fun saveAlarm(context: Context, record: ScheduledAlarmRecord) {
        val list = getAllAlarms(context).filter { it.id != record.id }.toMutableList()
        list.add(record)
        writeAll(context, list)
    }

    fun removeAlarm(context: Context, id: Int) {
        val list = getAllAlarms(context).filter { it.id != id }
        writeAll(context, list)
    }

    fun getAllAlarms(context: Context): List<ScheduledAlarmRecord> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ALARMS, null) ?: return emptyList()
        val result = mutableListOf<ScheduledAlarmRecord>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                result.add(
                    ScheduledAlarmRecord(
                        id = obj.getInt("id"),
                        taskId = obj.getString("taskId"),
                        title = obj.getString("title"),
                        reminderContext = obj.optString("reminderContext", "Reminder"),
                        triggerAtMillis = obj.getLong("triggerAtMillis"),
                    )
                )
            }
        } catch (_: Exception) {}
        return result
    }

    private fun writeAll(context: Context, list: List<ScheduledAlarmRecord>) {
        val arr = JSONArray()
        for (item in list) {
            val obj = JSONObject().apply {
                put("id", item.id)
                put("taskId", item.taskId)
                put("title", item.title)
                put("reminderContext", item.reminderContext)
                put("triggerAtMillis", item.triggerAtMillis)
            }
            arr.put(obj)
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ALARMS, arr.toString())
            .apply()
    }
}
