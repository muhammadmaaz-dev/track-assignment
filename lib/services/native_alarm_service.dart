import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'notification_helper.dart';

/// Bridges Flutter with the native Android exact-alarm pipeline
/// (`AlarmManager.setAlarmClock` + `AlarmReceiver` + `AlarmForegroundService`).
class NativeAlarmService {
  static final NativeAlarmService instance = NativeAlarmService._internal();
  NativeAlarmService._internal();

  static const MethodChannel _channel = MethodChannel(
    'com.xevonlabs.kato/native_alarm',
  );

  bool _initialized = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  /// Registers the method call handler so background/foreground alarm wakes
  /// immediately push [RingingScreen].
  void init() {
    if (_initialized || !_isAndroid) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAlarmTriggered') {
        final args = call.arguments;
        if (args is Map) {
          final taskId = args['taskId']?.toString();
          final reminderContext = args['reminderContext']?.toString();
          if (taskId != null && taskId.isNotEmpty) {
            await NotificationHelper.openRingingScreenForTaskId(
              taskId,
              reminderContext: reminderContext,
            );
          }
        }
      }
    });
  }

  /// Checks if `MainActivity` was cold-launched by a native alarm
  /// `FullScreenIntent` and opens [RingingScreen] immediately.
  Future<void> checkPendingAlarmLaunch() async {
    if (!_isAndroid) return;
    try {
      final result = await _channel.invokeMethod<dynamic>(
        'getPendingAlarmLaunch',
      );
      if (result is Map) {
        final taskId = result['taskId']?.toString();
        final reminderContext = result['reminderContext']?.toString();
        if (taskId != null && taskId.isNotEmpty) {
          await NotificationHelper.openRingingScreenForTaskId(
            taskId,
            reminderContext: reminderContext,
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NativeAlarmService: checkPendingAlarmLaunch error: $e');
      }
    }
  }

  /// Schedules an exact Android `AlarmClock` trigger.
  Future<bool> scheduleAlarm({
    required int id,
    required String taskId,
    required String title,
    required String reminderContext,
    required DateTime triggerAt,
  }) async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('scheduleAlarm', {
        'id': id,
        'taskId': taskId,
        'title': title,
        'reminderContext': reminderContext,
        'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
      });
      return result ?? false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('NativeAlarmService: scheduleAlarm error: $e');
      }
      return false;
    }
  }

  /// Cancels a scheduled native alarm by its ID.
  Future<void> cancelAlarm(int id) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelAlarm', {'id': id});
    } catch (_) {}
  }

  /// Stops the active `AlarmForegroundService` (`MediaPlayer` + `Vibrator` + notification).
  Future<void> stopAlarmService() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopAlarmService');
    } catch (_) {}
  }

  /// Returns `true` if `AlarmForegroundService` is currently playing audio.
  Future<bool> isNativeAlarmRinging() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isNativeAlarmRinging');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks Android 14+ `USE_FULL_SCREEN_INTENT` runtime permission.
  Future<bool> canUseFullScreenIntent() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('canUseFullScreenIntent') ??
          true;
    } catch (_) {
      return true;
    }
  }

  Future<void> openFullScreenIntentSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openFullScreenIntentSettings');
    } catch (_) {}
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!_isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('canScheduleExactAlarms') ??
          true;
    } catch (_) {
      return true;
    }
  }

  Future<void> openExactAlarmSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } catch (_) {}
  }
}
