import 'dart:io' show Platform;
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:assignment_tracker/models/task_model.dart';
import 'package:assignment_tracker/screens/ringing_screen.dart';
import 'package:assignment_tracker/services/alarm_audio_service.dart';
import 'package:assignment_tracker/services/db_helper.dart';
import 'package:assignment_tracker/services/native_alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationHelper {
  static const String _notificationsEnabledKey = 'notifications_enabled';
  static const String _ringEnabledKey = 'ring_enabled';
  static const String _persistentAlarmEnabledKey = 'persistent_alarm_enabled';
  static const String _snoozeDurationMinutesKey = 'snooze_duration_minutes';

  static const String soundChannelKey = 'task_channel_sound';
  static const String silentChannelKey = 'task_channel_silent';
  static const String alarmChannelKey = 'task_channel_alarm';
  static const String taskChannelGroupKey = 'task_alerts_group';

  /// Global navigator key allowing headless/background notification callbacks
  /// to route to the [RingingScreen].
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static String? _activeRingingTaskId;

  /// Upper bound on reminders per task. Reserves a contiguous block of
  /// [maxRemindersPerTask + 1] unique IDs per task.
  static const int maxRemindersPerTask = 15;

  static String? _cachedTimeZone;

  /// Returns the system's local IANA timezone identifier (e.g. "Asia/Karachi", "America/New_York").
  /// Ensures notifications are scheduled against valid IANA timezones instead of 3-letter abbreviations.
  static Future<String> get localTimeZone async {
    if (_cachedTimeZone != null && _cachedTimeZone!.isNotEmpty) {
      return _cachedTimeZone!;
    }
    try {
      final tz = await AwesomeNotifications().getLocalTimeZoneIdentifier();
      if (tz.isNotEmpty) {
        _cachedTimeZone = tz;
        return tz;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NotificationHelper: Failed to get local timezone: $e');
      }
    }
    _cachedTimeZone = AwesomeNotifications.localTimeZoneIdentifier;
    return _cachedTimeZone!;
  }

  /// Centralized initialization called during app bootstrap (`main.dart`).
  static Future<void> initialize() async {
    try {
      await AwesomeNotifications().initialize(
        'resource://drawable/notification_icon',
        [
          NotificationChannel(
            channelGroupKey: taskChannelGroupKey,
            channelKey: soundChannelKey,
            channelName: 'Task Alerts with Sound',
            channelDescription:
                'Plays audible ringtone and vibration for task deadlines and reminders.',
            playSound: true,
            importance: NotificationImportance.Max,
            defaultColor: Colors.deepPurple,
            ledColor: Colors.white,
            enableVibration: true,
            enableLights: true,
            criticalAlerts: true,
            defaultRingtoneType: DefaultRingtoneType.Notification,
            icon: 'resource://drawable/notification_icon',
          ),
          NotificationChannel(
            channelGroupKey: taskChannelGroupKey,
            channelKey: silentChannelKey,
            channelName: 'Task Alerts Silent',
            channelDescription:
                'Silent visual banner alerts for task deadlines and reminders.',
            playSound: false,
            importance: NotificationImportance.High,
            defaultColor: Colors.deepPurple,
            ledColor: Colors.white,
            enableVibration: false,
            enableLights: true,
            icon: 'resource://drawable/notification_icon',
          ),
          NotificationChannel(
            channelGroupKey: taskChannelGroupKey,
            channelKey: alarmChannelKey,
            channelName: 'Task Persistent Alarms (Pro)',
            channelDescription:
                'High-priority persistent looping alarms for deadlines and urgent reminders.',
            playSound: true,
            importance: NotificationImportance.Max,
            criticalAlerts: true,
            defaultRingtoneType: DefaultRingtoneType.Alarm,
            enableVibration: true,
            enableLights: true,
            defaultColor: const Color(0xFF0A84FF),
            ledColor: const Color(0xFF0A84FF),
            icon: 'resource://drawable/notification_icon',
          ),
        ],
        channelGroups: [
          NotificationChannelGroup(
            channelGroupKey: taskChannelGroupKey,
            channelGroupName: 'Task Notifications',
          ),
        ],
        debug: kDebugMode,
      );

      // Cache native timezone at startup
      await localTimeZone;

      // Register top-level notification event listeners
      await AwesomeNotifications().setListeners(
        onActionReceivedMethod: onActionReceivedMethod,
        onNotificationCreatedMethod: onNotificationCreatedMethod,
        onNotificationDisplayedMethod: onNotificationDisplayedMethod,
        onDismissActionReceivedMethod: onDismissActionReceivedMethod,
      );

      NativeAlarmService.instance.init();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NotificationHelper: Initialization failed: $e');
      }
    }
  }

  @pragma('vm:entry-point')
  static Future<void> onActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    if (kDebugMode) {
      debugPrint(
        'NotificationHelper: onActionReceivedMethod payload: ${receivedAction.payload}, button: ${receivedAction.buttonKeyPressed}',
      );
    }

    final buttonKey = receivedAction.buttonKeyPressed;
    final payload = receivedAction.payload ?? {};
    final taskId = payload['taskId'];

    if (buttonKey == 'ACTION_DISMISS') {
      await AlarmAudioService.instance.stopAlarm();
      return;
    }

    if (buttonKey == 'ACTION_SNOOZE_10' ||
        buttonKey == 'ACTION_SNOOZE_CUSTOM') {
      await AlarmAudioService.instance.stopAlarm();
      if (taskId != null && taskId.isNotEmpty) {
        final snoozeMins = await getSnoozeDurationMinutes();
        await snoozeTaskById(taskId, minutes: snoozeMins);
      }
      return;
    }

    // Default action (tap on notification banner or 'Open' button)
    final isAlarm = payload['isAlarm'] == 'true';
    if (isAlarm && taskId != null && taskId.isNotEmpty) {
      final persistentAlarmEnabled = await isPersistentAlarmEnabled();
      if (persistentAlarmEnabled) {
        await openRingingScreenForTaskId(
          taskId,
          reminderContext: payload['reminderContext'],
        );
      }
    }
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationCreatedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    if (kDebugMode) {
      debugPrint(
        'NotificationHelper: onNotificationCreatedMethod id: ${receivedNotification.id}',
      );
    }
  }

  @pragma('vm:entry-point')
  static Future<void> onNotificationDisplayedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    if (kDebugMode) {
      debugPrint(
        'NotificationHelper: onNotificationDisplayedMethod id: ${receivedNotification.id}, payload: ${receivedNotification.payload}',
      );
    }

    final payload = receivedNotification.payload ?? {};
    final isAlarm = payload['isAlarm'] == 'true';
    final taskId = payload['taskId'];

    if (isAlarm && taskId != null && taskId.isNotEmpty) {
      final persistentAlarmEnabled = await isPersistentAlarmEnabled();
      if (persistentAlarmEnabled) {
        // Start continuous looping alarm playback & haptics
        await AlarmAudioService.instance.startAlarm(taskId: taskId);
        // Immediately open full-screen RingingScreen
        await openRingingScreenForTaskId(
          taskId,
          reminderContext: payload['reminderContext'],
        );
      }
    }
  }

  @pragma('vm:entry-point')
  static Future<void> onDismissActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    if (kDebugMode) {
      debugPrint(
        'NotificationHelper: onDismissActionReceivedMethod id: ${receivedAction.id}',
      );
    }
    final payload = receivedAction.payload ?? {};
    if (payload['isAlarm'] == 'true') {
      await AlarmAudioService.instance.stopAlarm();
    }
  }

  /// Opens the full-screen [RingingScreen] for a given task ID.
  static Future<void> openRingingScreenForTaskId(
    String taskId, {
    String? reminderContext,
  }) async {
    if (_activeRingingTaskId == taskId) return;

    try {
      final tasks = await DatabaseHelper.instance.getAllTasks();
      final matches = tasks.where((t) => t.id == taskId);
      final task = matches.isNotEmpty
          ? matches.first
          : Task(
              id: taskId,
              title: 'Task Reminder',
              type: 'Task',
              dueDate: DateTime.now(),
              isAlarm: true,
            );

      final nav = navigatorKey.currentState;
      if (nav != null) {
        _activeRingingTaskId = taskId;
        nav
            .push(
              MaterialPageRoute(
                builder: (_) => RingingScreen(
                  task: task,
                  reminderContext: reminderContext,
                ),
              ),
            )
            .whenComplete(() {
              if (_activeRingingTaskId == taskId) {
                _activeRingingTaskId = null;
              }
            });
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NotificationHelper: Error navigating to RingingScreen: $e');
      }
    }
  }

  /// Reschedules an alarm for a task by its ID by [minutes] in the future.
  static Future<void> snoozeTaskById(String taskId, {int? minutes}) async {
    try {
      final tasks = await DatabaseHelper.instance.getAllTasks();
      final matches = tasks.where((t) => t.id == taskId);
      if (matches.isNotEmpty) {
        await snoozeTask(matches.first, minutes: minutes);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NotificationHelper: Error snoozing task by id: $e');
      }
    }
  }

  /// Schedules a snooze reminder [minutes] from now.
  /// If [minutes] is omitted, uses the user's saved snooze duration from settings.
  static Future<void> snoozeTask(Task task, {int? minutes}) async {
    final int snoozeMins = minutes ?? await getSnoozeDurationMinutes();
    final String formatted = formatSnoozeDuration(snoozeMins);
    final int baseId = getTaskBaseNotificationId(task.id);
    final int snoozeId = baseId + maxRemindersPerTask; // Top slot reserved for snooze
    final snoozeTime = DateTime.now().add(Duration(minutes: snoozeMins));

    if (!kIsWeb && Platform.isAndroid) {
      final scheduledNative = await NativeAlarmService.instance.scheduleAlarm(
        id: snoozeId,
        taskId: task.id,
        title: 'Snoozed: ${task.title}',
        reminderContext: 'Snoozed alarm ($formatted)',
        triggerAt: snoozeTime,
      );
      if (scheduledNative) return;
    }

    final String tz = await localTimeZone;

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: snoozeId,
        channelKey: alarmChannelKey,
        title: '⏰ Snoozed: ${task.title}',
        body: 'Snooze expired ($formatted). Time to finish your ${task.type.toLowerCase()}!',
        notificationLayout: NotificationLayout.Default,
        category: NotificationCategory.Alarm,
        fullScreenIntent: true,
        wakeUpScreen: true,
        autoDismissible: false,
        icon: 'resource://drawable/notification_icon',
        largeIcon: 'asset://assets/images/app_icon.png',
        payload: {
          'taskId': task.id,
          'type': 'snooze',
          'isAlarm': 'true',
          'reminderContext': 'Snoozed alarm ($formatted)',
          'title': task.title,
        },
      ),
      actionButtons: [
        NotificationActionButton(
          key: 'ACTION_SNOOZE_CUSTOM',
          label: 'Snooze ($formatted)',
          actionType: ActionType.SilentAction,
          autoDismissible: true,
        ),
        NotificationActionButton(
          key: 'ACTION_DISMISS',
          label: 'Dismiss',
          actionType: ActionType.DismissAction,
          autoDismissible: true,
          isDangerousOption: true,
        ),
        NotificationActionButton(
          key: 'ACTION_OPEN',
          label: 'Open',
          actionType: ActionType.Default,
          autoDismissible: true,
        ),
      ],
      schedule: NotificationCalendar(
        year: snoozeTime.year,
        month: snoozeTime.month,
        day: snoozeTime.day,
        hour: snoozeTime.hour,
        minute: snoozeTime.minute,
        second: snoozeTime.second,
        timeZone: tz,
        preciseAlarm: true,
        allowWhileIdle: true,
      ),
    );
  }

  /// Immediately simulates an alarm ring & opens the [RingingScreen] for verification.
  static Future<void> simulateAlarmRinging({Task? task}) async {
    final sampleTask = task ??
        Task(
          id: 'test_alarm_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Data Structures Final Project',
          type: 'Assignment',
          dueDate: DateTime.now().add(const Duration(minutes: 5)),
          isHighPriority: true,
          description:
              'Complete B-Tree index implementation and run integration tests.',
          isAlarm: true,
        );

    await AlarmAudioService.instance.startAlarm(taskId: sampleTask.id);

    final nav = navigatorKey.currentState;
    if (nav != null) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => RingingScreen(
            task: sampleTask,
            reminderContext: 'Live Simulator Alarm',
          ),
        ),
      );
    }
  }

  /// Requests all necessary permissions for exact reminders and heads-up alerts.
  static Future<bool> requestNotificationPermissions({bool force = false}) async {
    try {
      final isAllowed = await AwesomeNotifications().isNotificationAllowed();
      if (!isAllowed || force) {
        return await AwesomeNotifications().requestPermissionToSendNotifications(
          permissions: const [
            NotificationPermission.Alert,
            NotificationPermission.Sound,
            NotificationPermission.Badge,
            NotificationPermission.Vibration,
            NotificationPermission.Light,
            NotificationPermission.PreciseAlarms,
          ],
        );
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NotificationHelper: Error requesting permissions: $e');
      }
      return false;
    }
  }

  static Future<bool> areNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationsEnabledKey) ?? true;
  }

  static Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationsEnabledKey, enabled);

    if (!enabled) {
      await AwesomeNotifications().cancelAllSchedules();
      await AwesomeNotifications().cancelAll();
      return;
    }

    await requestNotificationPermissions();
    await rescheduleAllPendingTaskNotifications();
  }

  static Future<bool> isRingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_ringEnabledKey) ?? true;
  }

  static Future<void> setRingEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_ringEnabledKey, enabled);

    if (await areNotificationsEnabled()) {
      await AwesomeNotifications().cancelAllSchedules();
      await rescheduleAllPendingTaskNotifications();
    }
  }

  /// Whether full-screen looping alarm reminders are globally enabled.
  /// When false, reminders gracefully fall back to standard notification alerts.
  static Future<bool> isPersistentAlarmEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_persistentAlarmEnabledKey) ?? true;
  }

  static Future<void> setPersistentAlarmEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_persistentAlarmEnabledKey, enabled);

    if (await areNotificationsEnabled()) {
      await AwesomeNotifications().cancelAllSchedules();
      await rescheduleAllPendingTaskNotifications();
    }
  }

  /// Returns user's configured snooze duration in minutes (defaults to 10 minutes).
  static Future<int> getSnoozeDurationMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_snoozeDurationMinutesKey) ?? 10;
  }

  /// Saves the user's preferred snooze duration in minutes.
  static Future<void> setSnoozeDurationMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_snoozeDurationMinutesKey, minutes);
  }

  /// Formats duration in minutes to user-friendly string (e.g. "10 min", "1 hr", "2 hr").
  static String formatSnoozeDuration(int minutes) {
    if (minutes < 60) {
      return '$minutes min';
    } else {
      final hours = minutes ~/ 60;
      final remainingMinutes = minutes % 60;
      if (remainingMinutes == 0) {
        return hours == 1 ? '1 hr' : '$hours hr';
      } else {
        return '$hours hr $remainingMinutes min';
      }
    }
  }

  /// Generates a strictly positive, deterministic 31-bit integer base ID for a task.
  ///
  /// Allocates an isolated block of 16 IDs per task (0 for deadline, 1..15 for reminders)
  /// using FNV-1a hashing. This prevents collisions across tasks and guarantees that
  /// IDs remain within the valid range (1 to 2,147,483,633).
  static int getTaskBaseNotificationId(String taskId) {
    var hash = 2166136261;
    for (final unit in taskId.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }
    final slot = hash & 0x07FFFFFF; // 0 to 134,217,727
    return slot * 16 + 1; // 1 to 2,147,483,633
  }

  /// Cancels the deadline alarm and all reminder slots for a task id.
  static Future<void> cancelTaskNotificationsById(String taskId) async {
    final baseId = getTaskBaseNotificationId(taskId);
    await AwesomeNotifications().cancel(baseId);
    await NativeAlarmService.instance.cancelAlarm(baseId);
    for (int i = 1; i <= maxRemindersPerTask; i++) {
      await AwesomeNotifications().cancel(baseId + i);
      await NativeAlarmService.instance.cancelAlarm(baseId + i);
    }
  }

  /// Reschedules all uncompleted tasks whose deadline is still in the future.
  /// Called on app startup or settings toggles to recover from device reboots.
  static Future<void> rescheduleAllPendingTaskNotifications() async {
    try {
      final allTasks = await DatabaseHelper.instance.getAllTasks();
      final now = DateTime.now();

      for (final task in allTasks) {
        if (task.isCompleted) continue;
        if (task.dueDate.isBefore(now)) continue;

        await _scheduleTaskNotificationsInternal(task);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'NotificationHelper: Error rescheduling pending notifications: $e',
        );
      }
    }
  }

  /// Schedules deadline and reminder notifications for a task.
  /// Clears any prior schedule for this task first to avoid stale alarms.
  static Future<void> scheduleTaskNotifications(Task task) async {
    await cancelTaskNotificationsById(task.id);

    if (task.isCompleted) return;

    final enabled = await areNotificationsEnabled();
    if (!enabled) return;

    await _scheduleTaskNotificationsInternal(task);
  }

  static Future<void> _scheduleTaskNotificationsInternal(Task task) async {
    final int baseId = getTaskBaseNotificationId(task.id);
    final String tz = await localTimeZone;

    final ringEnabled = await isRingEnabled();
    final persistentAlarmGlobal = await isPersistentAlarmEnabled();
    final bool isAlarmMode =
        ringEnabled && task.isAlarm && persistentAlarmGlobal;

    final String activeChannelKey = isAlarmMode
        ? alarmChannelKey
        : (ringEnabled ? soundChannelKey : silentChannelKey);

    final now = DateTime.now();

    // 1. Schedule Task Deadline Alarm
    if (task.dueDate.isAfter(now)) {
      if (isAlarmMode && !kIsWeb && Platform.isAndroid) {
        await NativeAlarmService.instance.scheduleAlarm(
          id: baseId,
          taskId: task.id,
          title: task.title,
          reminderContext: 'Deadline: Due Now',
          triggerAt: task.dueDate,
        );
      } else {
        try {
          await AwesomeNotifications().createNotification(
          content: NotificationContent(
            id: baseId,
            channelKey: activeChannelKey,
            title: isAlarmMode ? '🚨 ALARM: Deadline Reached!' : '🚨 Deadline Reached!',
            body: 'Your ${task.type.toLowerCase()} "${task.title}" is due now!',
            notificationLayout: NotificationLayout.Default,
            category: isAlarmMode ? NotificationCategory.Alarm : NotificationCategory.Reminder,
            wakeUpScreen: true,
            fullScreenIntent: isAlarmMode,
            autoDismissible: !isAlarmMode,
            displayOnForeground: true,
            icon: 'resource://drawable/notification_icon',
            largeIcon: 'asset://assets/images/app_icon.png',
            payload: {
              'taskId': task.id,
              'type': 'deadline',
              'title': task.title,
              'isAlarm': isAlarmMode ? 'true' : 'false',
              'reminderContext': 'Deadline: Due Now',
            },
          ),
          actionButtons: isAlarmMode
              ? [
                  NotificationActionButton(
                    key: 'ACTION_SNOOZE_10',
                    label: 'Snooze 10m',
                    actionType: ActionType.SilentAction,
                    autoDismissible: true,
                  ),
                  NotificationActionButton(
                    key: 'ACTION_DISMISS',
                    label: 'Dismiss',
                    actionType: ActionType.DismissAction,
                    autoDismissible: true,
                    isDangerousOption: true,
                  ),
                  NotificationActionButton(
                    key: 'ACTION_OPEN',
                    label: 'Open Alarm',
                    actionType: ActionType.Default,
                    autoDismissible: true,
                  ),
                ]
              : null,
          schedule: NotificationCalendar(
            year: task.dueDate.year,
            month: task.dueDate.month,
            day: task.dueDate.day,
            hour: task.dueDate.hour,
            minute: task.dueDate.minute,
            second: 0,
            timeZone: tz,
            preciseAlarm: true,
            allowWhileIdle: true,
          ),
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            'NotificationHelper: Error scheduling deadline for ${task.id}: $e',
          );
        }
      }
      }
    }

    // 2. Schedule Configured Reminders (Up to maxRemindersPerTask)
    final reminderLimit = task.reminders.length < maxRemindersPerTask
        ? task.reminders.length
        : maxRemindersPerTask;

    for (int i = 0; i < reminderLimit; i++) {
      final String reminderString = task.reminders[i];
      final DateTime? reminderTime = calculateReminderTime(
        task.dueDate,
        reminderString,
      );

      if (reminderTime != null && reminderTime.isAfter(now)) {
        if (isAlarmMode && !kIsWeb && Platform.isAndroid) {
          await NativeAlarmService.instance.scheduleAlarm(
            id: baseId + i + 1,
            taskId: task.id,
            title: task.title,
            reminderContext: 'Reminder: $reminderString',
            triggerAt: reminderTime,
          );
        } else {
          try {
            await AwesomeNotifications().createNotification(
            content: NotificationContent(
              id: baseId + i + 1,
              channelKey: activeChannelKey,
              title: isAlarmMode
                  ? '⏰ PRO ALARM: ${task.title}'
                  : '⏰ Reminder: ${task.title}',
              body:
                  'Due in $reminderString (${task.type.toLowerCase()}). Don\'t forget to finish!',
              notificationLayout: NotificationLayout.Default,
              category: isAlarmMode ? NotificationCategory.Alarm : NotificationCategory.Reminder,
              wakeUpScreen: true,
              fullScreenIntent: isAlarmMode,
              autoDismissible: !isAlarmMode,
              displayOnForeground: true,
              icon: 'resource://drawable/notification_icon',
              largeIcon: 'asset://assets/images/app_icon.png',
              payload: {
                'taskId': task.id,
                'type': 'reminder',
                'reminder': reminderString,
                'title': task.title,
                'isAlarm': isAlarmMode ? 'true' : 'false',
                'reminderContext': 'Reminder: $reminderString',
              },
            ),
            actionButtons: isAlarmMode
                ? [
                    NotificationActionButton(
                      key: 'ACTION_SNOOZE_10',
                      label: 'Snooze 10m',
                      actionType: ActionType.SilentAction,
                      autoDismissible: true,
                    ),
                    NotificationActionButton(
                      key: 'ACTION_DISMISS',
                      label: 'Dismiss',
                      actionType: ActionType.DismissAction,
                      autoDismissible: true,
                      isDangerousOption: true,
                    ),
                    NotificationActionButton(
                      key: 'ACTION_OPEN',
                      label: 'Open Alarm',
                      actionType: ActionType.Default,
                      autoDismissible: true,
                    ),
                  ]
                : null,
            schedule: NotificationCalendar(
              year: reminderTime.year,
              month: reminderTime.month,
              day: reminderTime.day,
              hour: reminderTime.hour,
              minute: reminderTime.minute,
              second: 0,
              timeZone: tz,
              preciseAlarm: true,
              allowWhileIdle: true,
            ),
          );
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              'NotificationHelper: Error scheduling reminder "$reminderString" for ${task.id}: $e',
            );
          }
        }
        }
      }
    }
  }

  /// Calculates the exact trigger time for a reminder option string relative to the deadline.
  ///
  /// Supports:
  /// - Minutes: "5 min before", "10 mins before", "15 minutes before"
  /// - Hours: "1 hour before", "2 hours before"
  /// - Days: "1 day before", "2 days before"
  /// - Weeks: "1 week before", "2 weeks before"
  static DateTime? calculateReminderTime(
    DateTime dueDate,
    String reminderOption,
  ) {
    final lower = reminderOption.toLowerCase().trim();
    final match = RegExp(r'^(\d+)\s*(min|minute|hour|day|week)').firstMatch(
      lower,
    );

    if (match == null) return null;

    final int value = int.tryParse(match.group(1) ?? '') ?? 0;
    final String unit = match.group(2) ?? '';

    Duration duration;
    if (unit.startsWith('min')) {
      duration = Duration(minutes: value);
    } else if (unit.startsWith('hour')) {
      duration = Duration(hours: value);
    } else if (unit.startsWith('day')) {
      duration = Duration(days: value);
    } else if (unit.startsWith('week')) {
      duration = Duration(days: value * 7);
    } else {
      return null;
    }

    return dueDate.subtract(duration);
  }

  /// Triggers an immediate test reminder to allow users to verify sound, banner,
  /// and vibration configurations on their current device.
  static Future<bool> sendTestNotification() async {
    final ringEnabled = await isRingEnabled();
    final String activeChannelKey =
        ringEnabled ? soundChannelKey : silentChannelKey;

    await requestNotificationPermissions();

    return await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 999999,
        channelKey: activeChannelKey,
        title: '🔔 Kato Reminder Test',
        body: ringEnabled
            ? 'Sound & banner reminders are active and working perfectly!'
            : 'Silent visual reminder test (sound is disabled in settings).',
        notificationLayout: NotificationLayout.Default,
        category: NotificationCategory.Reminder,
        wakeUpScreen: true,
        displayOnForeground: true,
        icon: 'resource://drawable/notification_icon',
        largeIcon: 'asset://assets/images/app_icon.png',
      ),
    );
  }
}
