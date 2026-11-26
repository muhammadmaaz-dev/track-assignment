import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'pomodoro_engine.dart';

/// Lightweight log entry for completed or skipped sessions.
class PomodoroHistoryEntry {
  final String id;
  final String sessionType;
  final int plannedMinutes;
  final DateTime startedAt;
  final DateTime endedAt;
  final bool completed;
  final String? assignedTaskId;
  final String? categoryTag;
  final String? reflectionNote;

  const PomodoroHistoryEntry({
    required this.id,
    required this.sessionType,
    required this.plannedMinutes,
    required this.startedAt,
    required this.endedAt,
    required this.completed,
    this.assignedTaskId,
    this.categoryTag,
    this.reflectionNote,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sessionType': sessionType,
        'plannedMinutes': plannedMinutes,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt.toIso8601String(),
        'completed': completed,
        'assignedTaskId': assignedTaskId,
        'categoryTag': categoryTag,
        'reflectionNote': reflectionNote,
      };

  factory PomodoroHistoryEntry.fromJson(Map<String, dynamic> json) =>
      PomodoroHistoryEntry(
        id: json['id'] as String,
        sessionType: json['sessionType'] as String,
        plannedMinutes: json['plannedMinutes'] as int,
        startedAt: DateTime.parse(json['startedAt'] as String),
        endedAt: DateTime.parse(json['endedAt'] as String),
        completed: json['completed'] as bool,
        assignedTaskId: json['assignedTaskId'] as String?,
        categoryTag: json['categoryTag'] as String?,
        reflectionNote: json['reflectionNote'] as String?,
      );
}

/// Global settings model for the Pomodoro Timer.
class PomodoroSettings {
  final int focusDurationMinutes;
  final int shortBreakDurationMinutes;
  final int longBreakDurationMinutes;
  final int roundsBeforeLongBreak;
  final bool autoStartBreaks;
  final bool autoStartFocus;
  final bool keepScreenAwake;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool strictMode;
  final String ambientSound;

  const PomodoroSettings({
    this.focusDurationMinutes = 25,
    this.shortBreakDurationMinutes = 5,
    this.longBreakDurationMinutes = 15,
    this.roundsBeforeLongBreak = 4,
    this.autoStartBreaks = false,
    this.autoStartFocus = false,
    this.keepScreenAwake = false,
    this.soundEnabled = true,
    this.vibrationEnabled = false,
    this.strictMode = false,
    this.ambientSound = 'none',
  });

  PomodoroSettings copyWith({
    int? focusDurationMinutes,
    int? shortBreakDurationMinutes,
    int? longBreakDurationMinutes,
    int? roundsBeforeLongBreak,
    bool? autoStartBreaks,
    bool? autoStartFocus,
    bool? keepScreenAwake,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? strictMode,
    String? ambientSound,
  }) {
    return PomodoroSettings(
      focusDurationMinutes: focusDurationMinutes ?? this.focusDurationMinutes,
      shortBreakDurationMinutes:
          shortBreakDurationMinutes ?? this.shortBreakDurationMinutes,
      longBreakDurationMinutes:
          longBreakDurationMinutes ?? this.longBreakDurationMinutes,
      roundsBeforeLongBreak:
          roundsBeforeLongBreak ?? this.roundsBeforeLongBreak,
      autoStartBreaks: autoStartBreaks ?? this.autoStartBreaks,
      autoStartFocus: autoStartFocus ?? this.autoStartFocus,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      strictMode: strictMode ?? this.strictMode,
      ambientSound: ambientSound ?? this.ambientSound,
    );
  }
}

/// Repository responsible for persisting Pomodoro session snapshots and daily stats.
class PomodoroStorageRepository {
  static const String _snapshotKey = 'pomodoro_active_snapshot_v1';
  static const String _historyKey = 'pomodoro_session_history_v1';

  // Preference keys
  static const String keyFocusMinutes = 'pomodoro_pref_focus_minutes';
  static const String keyShortBreakMinutes = 'pomodoro_pref_short_break_minutes';
  static const String keyLongBreakMinutes = 'pomodoro_pref_long_break_minutes';
  static const String keyRoundsBeforeLongBreak = 'pomodoro_pref_rounds_before_long_break';
  static const String keyAutoStartBreaks = 'pomodoro_pref_auto_start_breaks';
  static const String keyAutoStartFocus = 'pomodoro_pref_auto_start_focus';
  static const String keyKeepScreenAwake = 'pomodoro_pref_keep_screen_awake';
  static const String keySoundEnabled = 'pomodoro_pref_sound_enabled';
  static const String keyVibrationEnabled = 'pomodoro_pref_vibration_enabled';
  static const String keyStrictMode = 'pomodoro_pref_strict_mode';
  static const String keyAmbientSound = 'pomodoro_pref_ambient_sound';

  final SharedPreferences? _prefs;

  PomodoroStorageRepository({SharedPreferences? prefs}) : _prefs = prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  String _dateKey(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  /// Saves the current engine snapshot to persistent storage.
  Future<void> saveSnapshot(PomodoroSnapshot snapshot) async {
    final prefs = await _getPrefs();
    final jsonStr = jsonEncode(snapshot.toJson());
    await prefs.setString(_snapshotKey, jsonStr);
  }

  /// Restores the last active snapshot if available.
  Future<PomodoroSnapshot?> loadSnapshot() async {
    final prefs = await _getPrefs();
    final jsonStr = prefs.getString(_snapshotKey);
    if (jsonStr == null || jsonStr.isEmpty) return null;

    try {
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return PomodoroSnapshot.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  /// Clears active snapshot when timer is reset or completed.
  Future<void> clearSnapshot() async {
    final prefs = await _getPrefs();
    await prefs.remove(_snapshotKey);
  }

  /// Loads full Pomodoro configuration settings.
  Future<PomodoroSettings> loadSettings() async {
    final prefs = await _getPrefs();
    return PomodoroSettings(
      focusDurationMinutes: prefs.getInt(keyFocusMinutes) ?? 25,
      shortBreakDurationMinutes: prefs.getInt(keyShortBreakMinutes) ?? 5,
      longBreakDurationMinutes: prefs.getInt(keyLongBreakMinutes) ?? 15,
      roundsBeforeLongBreak: prefs.getInt(keyRoundsBeforeLongBreak) ?? 4,
      autoStartBreaks: prefs.getBool(keyAutoStartBreaks) ?? false,
      autoStartFocus: prefs.getBool(keyAutoStartFocus) ?? false,
      keepScreenAwake: prefs.getBool(keyKeepScreenAwake) ?? false,
      soundEnabled: prefs.getBool(keySoundEnabled) ?? true,
      vibrationEnabled: prefs.getBool(keyVibrationEnabled) ?? false,
      strictMode: prefs.getBool(keyStrictMode) ?? false,
      ambientSound: prefs.getString(keyAmbientSound) ?? 'none',
    );
  }

  /// Saves full Pomodoro configuration settings.
  Future<void> saveSettings(PomodoroSettings settings) async {
    final prefs = await _getPrefs();
    await prefs.setInt(keyFocusMinutes, settings.focusDurationMinutes);
    await prefs.setInt(keyShortBreakMinutes, settings.shortBreakDurationMinutes);
    await prefs.setInt(keyLongBreakMinutes, settings.longBreakDurationMinutes);
    await prefs.setInt(keyRoundsBeforeLongBreak, settings.roundsBeforeLongBreak);
    await prefs.setBool(keyAutoStartBreaks, settings.autoStartBreaks);
    await prefs.setBool(keyAutoStartFocus, settings.autoStartFocus);
    await prefs.setBool(keyKeepScreenAwake, settings.keepScreenAwake);
    await prefs.setBool(keySoundEnabled, settings.soundEnabled);
    await prefs.setBool(keyVibrationEnabled, settings.vibrationEnabled);
    await prefs.setBool(keyStrictMode, settings.strictMode);
    await prefs.setString(keyAmbientSound, settings.ambientSound);
  }

  /// Loads daily stats for today (session count and focus minutes).
  Future<({int sessions, int minutes})> loadDailyStats(DateTime now) async {
    final prefs = await _getPrefs();
    final today = _dateKey(now);
    final sessions = prefs.getInt('pomodoro_sessions_$today') ?? 0;
    final minutes = prefs.getInt('pomodoro_minutes_$today') ?? 0;
    return (sessions: sessions, minutes: minutes);
  }

  /// Updates daily stats in SharedPreferences for today.
  Future<void> saveDailyStats({
    required DateTime date,
    required int completedSessions,
    required int totalMinutes,
  }) async {
    final prefs = await _getPrefs();
    final today = _dateKey(date);
    await prefs.setInt('pomodoro_sessions_$today', completedSessions);
    await prefs.setInt('pomodoro_minutes_$today', totalMinutes);
  }

  /// Appends a session history entry to the local log (capped at 100 most recent).
  Future<void> logSession(PomodoroHistoryEntry entry) async {
    final prefs = await _getPrefs();
    final list = prefs.getStringList(_historyKey) ?? [];
    list.insert(0, jsonEncode(entry.toJson()));

    // Keep log bounded
    if (list.length > 100) {
      list.removeRange(100, list.length);
    }
    await prefs.setStringList(_historyKey, list);
  }
}
