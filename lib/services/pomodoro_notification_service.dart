import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'pomodoro_engine.dart';

/// Service responsible for scheduling background notifications when a Pomodoro timer expires.
class PomodoroNotificationService {
  static final PomodoroNotificationService instance =
      PomodoroNotificationService._internal();

  PomodoroNotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  static const int _notificationId = 88812;
  static const int _strictViolationNotificationId = 88813;
  AudioPlayer? _chimePlayer;

  static const String _focusChannelId = 'pomodoro_focus_channel';
  static const String _focusChannelName = 'Pomodoro Focus Alerts';
  static const String _breakChannelId = 'pomodoro_break_channel';
  static const String _breakChannelName = 'Pomodoro Break Alerts';

  /// Initializes timezone data and local notification channels.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      tz.initializeTimeZones();
    } catch (e) {
      debugPrint('Timezone initialization warning: $e');
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    try {
      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          debugPrint('Pomodoro notification tapped: ${response.payload}');
        },
      );
      _isInitialized = true;
    } catch (e) {
      debugPrint('Error initializing local notifications: $e');
    }
  }

  /// Requests notification permissions on Android (13+) and iOS.
  Future<bool> requestPermissions() async {
    if (!_isInitialized) await initialize();

    try {
      if (Platform.isAndroid) {
        final androidImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl != null) {
          final granted =
              await androidImpl.requestNotificationsPermission() ?? false;
          final exactAlarmGranted =
              await androidImpl.requestExactAlarmsPermission() ?? false;
          return granted || exactAlarmGranted;
        }
      } else if (Platform.isIOS) {
        final iosImpl = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        if (iosImpl != null) {
          return await iosImpl.requestPermissions(
                alert: true,
                badge: true,
                sound: true,
              ) ??
              false;
        }
      }
    } catch (e) {
      debugPrint('Error requesting notification permissions: $e');
    }
    return true;
  }

  /// Schedules an exact background notification for the moment the session ends.
  Future<void> scheduleSessionEnd({
    required PomodoroSessionType sessionType,
    required DateTime endTime,
    int? nextBreakMinutes,
    bool soundEnabled = true,
    bool vibrationEnabled = true,
  }) async {
    if (!_isInitialized) await initialize();

    await cancelSessionEnd();

    final now = DateTime.now();
    if (endTime.isBefore(now)) return;

    final isFocus = sessionType == PomodoroSessionType.focus;
    final title = isFocus ? 'Focus Session Complete!' : 'Break Completed!';
    final body = isFocus
        ? (nextBreakMinutes != null
            ? 'Great work! Time for a $nextBreakMinutes min break.'
            : 'Great work! Time for a well-deserved break.')
        : '⚡ Break is over! Ready for your next focus session?';

    final androidDetails = AndroidNotificationDetails(
      isFocus ? _focusChannelId : _breakChannelId,
      isFocus ? _focusChannelName : _breakChannelName,
      channelDescription: 'Alerts when your Pomodoro timer finishes',
      importance: Importance.max,
      priority: Priority.high,
      sound: soundEnabled
          ? const RawResourceAndroidNotificationSound('alarm_chime')
          : null,
      playSound: soundEnabled,
      enableVibration: vibrationEnabled,
      fullScreenIntent: true,
      visibility: NotificationVisibility.public,
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: soundEnabled,
      sound: soundEnabled ? 'alarm_chime.wav' : null,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      final scheduledDate = tz.TZDateTime.from(endTime, tz.local);

      await _notificationsPlugin.zonedSchedule(
        _notificationId,
        title,
        body,
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      // Fallback if exact alarms are disallowed by battery optimizer
      debugPrint('Warning: exact zonedSchedule fallback triggered: $e');
      try {
        final scheduledDate = tz.TZDateTime.from(endTime, tz.local);
        await _notificationsPlugin.zonedSchedule(
          _notificationId,
          title,
          body,
          scheduledDate,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (inner) {
        debugPrint('Notification scheduling failed gracefully: $inner');
      }
    }
  }

  /// Cancels any scheduled session end notification.
  Future<void> cancelSessionEnd() async {
    try {
      await _notificationsPlugin.cancel(_notificationId);
    } catch (e) {
      debugPrint('Error canceling notification: $e');
    }
  }

  /// Plays completion chime sound and/or vibration when timer finishes in foreground.
  Future<void> playForegroundAlert({
    bool playSound = true,
    bool vibrate = true,
  }) async {
    if (vibrate) {
      HapticFeedback.heavyImpact();
    }
    if (!playSound) return;

    try {
      _chimePlayer ??= AudioPlayer();
      await _chimePlayer!.stop();
      await _chimePlayer!.setReleaseMode(ReleaseMode.stop);
      await _chimePlayer!.setVolume(1.0);
      await _chimePlayer!.play(AssetSource('audio/meow_meow_alarm.mp3'));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PomodoroNotificationService: chime playback error: $e');
      }
    }
  }

  /// Alerts the user immediately if they leave the app during Strict Focus Mode.
  Future<void> showStrictViolationAlert() async {
    try {
      if (!_isInitialized) await initialize();
      const androidDetails = AndroidNotificationDetails(
        _focusChannelId,
        _focusChannelName,
        channelDescription: 'Alerts when Strict Focus Mode pauses your timer',
        importance: Importance.high,
        priority: Priority.high,
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
      await _notificationsPlugin.show(
        _strictViolationNotificationId,
        'Strict Focus Mode Paused',
        'You left Kato during a focus session. Return to resume!',
        const NotificationDetails(android: androidDetails, iOS: iosDetails),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PomodoroNotificationService: strict alert error: $e');
      }
    }
  }
}
