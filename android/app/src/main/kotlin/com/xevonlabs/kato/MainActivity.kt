package com.xevonlabs.kato

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val pdfChannelName = "com.xevonlabs.kato/pdf_thumbnail"
    private val alarmChannelName = "com.xevonlabs.kato/native_alarm"

    private var alarmChannel: MethodChannel? = null
    private var pendingAlarmLaunch: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyLockScreenFlags()
        extractAlarmIntent(intent, notifyIfAttached = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applyLockScreenFlags()
        extractAlarmIntent(intent, notifyIfAttached = true)
    }

    private fun applyLockScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun extractAlarmIntent(intent: Intent?, notifyIfAttached: Boolean) {
        val taskId = intent?.getStringExtra(AlarmForegroundService.EXTRA_TASK_ID) ?: return
        if (taskId.isEmpty()) return

        val payload = mapOf(
            "taskId" to taskId,
            "title" to (intent.getStringExtra(AlarmForegroundService.EXTRA_TITLE) ?: "Task Reminder"),
            "reminderContext" to (intent.getStringExtra(AlarmForegroundService.EXTRA_CONTEXT) ?: "Deadline: Due Now"),
        )

        if (notifyIfAttached && alarmChannel != null) {
            alarmChannel?.invokeMethod("onAlarmTriggered", payload)
        } else {
            pendingAlarmLaunch = payload
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        alarmChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, alarmChannelName).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleAlarm" -> {
                        val id = call.argument<Int>("id")
                        val taskId = call.argument<String>("taskId")
                        val title = call.argument<String>("title") ?: "Task Reminder"
                        val reminderContext = call.argument<String>("reminderContext") ?: "Deadline: Due Now"
                        val triggerAtMillis = call.argument<Number>("triggerAtMillis")?.toLong()

                        if (id == null || taskId == null || triggerAtMillis == null) {
                            result.error("INVALID_ARGS", "Missing alarm parameters", null)
                            return@setMethodCallHandler
                        }

                        AlarmScheduler.scheduleExactAlarm(
                            context = applicationContext,
                            id = id,
                            taskId = taskId,
                            title = title,
                            reminderContext = reminderContext,
                            triggerAtMillis = triggerAtMillis,
                        )
                        result.success(true)
                    }

                    "cancelAlarm" -> {
                        val id = call.argument<Int>("id")
                        if (id != null) {
                            AlarmScheduler.cancelAlarm(applicationContext, id)
                        }
                        result.success(true)
                    }

                    "stopAlarmService" -> {
                        AlarmForegroundService.stop(applicationContext)
                        result.success(true)
                    }

                    "isNativeAlarmRinging" -> {
                        result.success(AlarmForegroundService.isServiceRinging)
                    }

                    "getPendingAlarmLaunch" -> {
                        val payload = pendingAlarmLaunch
                        pendingAlarmLaunch = null
                        result.success(payload)
                    }

                    "canUseFullScreenIntent" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            result.success(nm.canUseFullScreenIntent())
                        } else {
                            result.success(true)
                        }
                    }

                    "openFullScreenIntentSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val settingsIntent = Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                        }
                        result.success(true)
                    }

                    "canScheduleExactAlarms" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                            result.success(am.canScheduleExactAlarms())
                        } else {
                            result.success(true)
                        }
                    }

                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val settingsIntent = Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                        }
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pdfChannelName).setMethodCallHandler { call, result ->
            if (call.method == "renderPdfFirstPage") {
                val filePath = call.argument<String>("filePath")
                val outputPath = call.argument<String>("outputPath")
                val targetWidth = call.argument<Int>("width") ?: 400

                if (filePath == null || outputPath == null) {
                    result.error("INVALID_ARGS", "filePath and outputPath must not be null", null)
                    return@setMethodCallHandler
                }

                try {
                    val file = File(filePath)
                    if (!file.exists()) {
                        result.error("FILE_NOT_FOUND", "File does not exist: $filePath", null)
                        return@setMethodCallHandler
                    }

                    val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                    val renderer = PdfRenderer(pfd)
                    if (renderer.pageCount == 0) {
                        renderer.close()
                        pfd.close()
                        result.error("EMPTY_PDF", "PDF has 0 pages", null)
                        return@setMethodCallHandler
                    }

                    val page = renderer.openPage(0)
                    val scale = targetWidth.toFloat() / page.width.toFloat()
                    val targetHeight = (page.height * scale).toInt().coerceAtLeast(1)

                    val bitmap = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
                    bitmap.eraseColor(Color.WHITE)

                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                    val outFile = File(outputPath)
                    outFile.parentFile?.mkdirs()
                    val fos = FileOutputStream(outFile)
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, fos)
                    fos.flush()
                    fos.close()

                    bitmap.recycle()
                    page.close()
                    renderer.close()
                    pfd.close()

                    result.success(outputPath)
                } catch (e: Exception) {
                    result.error("RENDER_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
