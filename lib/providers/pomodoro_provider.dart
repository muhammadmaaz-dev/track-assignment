import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/task_model.dart';
import '../services/ambient_sound_service.dart';
import '../services/db_helper.dart';
import '../services/pomodoro_engine.dart';
import '../services/pomodoro_notification_service.dart';
import '../services/pomodoro_storage_repository.dart';

/// Immutable UI state emitted by the Pomodoro controller.
class PomodoroUiState {
  final PomodoroSessionType sessionType;
  final PomodoroRunState runState;
  final int remainingSeconds;
  final double progress;
  final int currentRound;
  final int completedSessionsToday;
  final int totalFocusMinutesToday;
  final String? assignedTaskId;
  final String categoryTag;
  final bool flowModeEnabled;
  final AmbientSoundType ambientSound;
  final double ambientVolume;
  final PomodoroSettings settings;
  final bool strictViolationOccurred;
  final bool promptReflection;

  const PomodoroUiState({
    required this.sessionType,
    required this.runState,
    required this.remainingSeconds,
    required this.progress,
    required this.currentRound,
    required this.completedSessionsToday,
    required this.totalFocusMinutesToday,
    this.assignedTaskId,
    this.categoryTag = 'Study',
    this.flowModeEnabled = false,
    this.ambientSound = AmbientSoundType.none,
    this.ambientVolume = 0.5,
    this.settings = const PomodoroSettings(),
    this.strictViolationOccurred = false,
    this.promptReflection = false,
  });

  bool get isRunning => runState == PomodoroRunState.running;
  bool get isPaused => runState == PomodoroRunState.paused;
  bool get isIdle => runState == PomodoroRunState.idle;

  PomodoroUiState copyWith({
    PomodoroSessionType? sessionType,
    PomodoroRunState? runState,
    int? remainingSeconds,
    double? progress,
    int? currentRound,
    int? completedSessionsToday,
    int? totalFocusMinutesToday,
    String? assignedTaskId,
    bool clearAssignedTask = false,
    String? categoryTag,
    bool? flowModeEnabled,
    AmbientSoundType? ambientSound,
    double? ambientVolume,
    PomodoroSettings? settings,
    bool? strictViolationOccurred,
    bool? promptReflection,
  }) {
    return PomodoroUiState(
      sessionType: sessionType ?? this.sessionType,
      runState: runState ?? this.runState,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      progress: progress ?? this.progress,
      currentRound: currentRound ?? this.currentRound,
      completedSessionsToday:
          completedSessionsToday ?? this.completedSessionsToday,
      totalFocusMinutesToday:
          totalFocusMinutesToday ?? this.totalFocusMinutesToday,
      assignedTaskId: clearAssignedTask
          ? null
          : (assignedTaskId ?? this.assignedTaskId),
      categoryTag: categoryTag ?? this.categoryTag,
      flowModeEnabled: flowModeEnabled ?? this.flowModeEnabled,
      ambientSound: ambientSound ?? this.ambientSound,
      ambientVolume: ambientVolume ?? this.ambientVolume,
      settings: settings ?? this.settings,
      strictViolationOccurred:
          strictViolationOccurred ?? this.strictViolationOccurred,
      promptReflection: promptReflection ?? this.promptReflection,
    );
  }
}

final pomodoroStorageProvider = Provider<PomodoroStorageRepository>((ref) {
  return PomodoroStorageRepository();
});

final pomodoroNotificationServiceProvider =
    Provider<PomodoroNotificationService>((ref) {
  return PomodoroNotificationService.instance;
});

final ambientSoundServiceProvider = Provider<AmbientSoundService>((ref) {
  return AmbientSoundService.instance;
});

final pomodoroControllerProvider =
    NotifierProvider<PomodoroController, PomodoroUiState>(
  PomodoroController.new,
);

/// Controller managing Pomodoro engine lifecycle, 60fps ticker, and persistence.
class PomodoroController extends Notifier<PomodoroUiState>
    with WidgetsBindingObserver {
  late final PomodoroEngine _engine;
  late final PomodoroStorageRepository _storage;
  late final PomodoroNotificationService _notificationService;
  late final AmbientSoundService _ambientService;

  late final Ticker _ticker;

  /// High-performance ValueNotifier ticking continuously per-frame
  /// for smooth progress bar rendering without rebuilding whole screen.
  final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);

  /// High-performance ValueNotifier updating only when displayed second changes.
  final ValueNotifier<int> secondNotifier = ValueNotifier<int>(25 * 60);

  DateTime? _sessionStartedAt;
  PomodoroSettings _settings = const PomodoroSettings();
  bool _strictViolationOccurred = false;
  bool _promptReflection = false;

  @override
  PomodoroUiState build() {
    _storage = ref.read(pomodoroStorageProvider);
    _notificationService = ref.read(pomodoroNotificationServiceProvider);
    _ambientService = ref.read(ambientSoundServiceProvider);

    _engine = PomodoroEngine(
      clock: DateTime.now,
      focusDuration: const Duration(minutes: 25),
      shortBreakDuration: const Duration(minutes: 5),
      longBreakDuration: const Duration(minutes: 15),
    );

    _ticker = Ticker(_onFrameTick);

    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _ticker.dispose();
      progressNotifier.dispose();
      secondNotifier.dispose();
      _setWakelock(false);
      _ambientService.stop();
    });

    _engine.onSessionCompleted = _handleSessionCompleted;
    _engine.onStateChanged = _handleEngineStateChanged;
    _engine.onStrictViolation = _handleStrictViolation;

    // Asynchronously restore persisted session snapshot, settings and daily stats
    _initializeAsync();

    return _buildCurrentState();
  }

  PomodoroEngine get engine => _engine;

  Future<void> _initializeAsync() async {
    await _notificationService.initialize();

    final now = DateTime.now();
    final settings = await _storage.loadSettings();
    final dailyStats = await _storage.loadDailyStats(now);
    final snapshot = await _storage.loadSnapshot();

    // Apply settings to engine
    _engine.updateDurations(
      newFocus: Duration(minutes: settings.focusDurationMinutes),
      newShortBreak: Duration(minutes: settings.shortBreakDurationMinutes),
      newLongBreak: Duration(minutes: settings.longBreakDurationMinutes),
      newRoundsBeforeLongBreak: settings.roundsBeforeLongBreak,
      newAutoStartBreaks: settings.autoStartBreaks,
      newAutoStartFocus: settings.autoStartFocus,
      newStrictMode: settings.strictMode,
    );

    final ambientType = AmbientSoundType.values.firstWhere(
      (e) => e.name == settings.ambientSound,
      orElse: () => AmbientSoundType.none,
    );
    await _ambientService.setSoundType(ambientType);

    if (snapshot != null) {
      _engine.restoreFromSnapshot(snapshot);
      if (_engine.isRunning && _engine.endTime != null) {
        _ticker.start();
        _scheduleNotificationForCurrentSession();
        _setWakelock(settings.keepScreenAwake);
        if (_engine.sessionType == PomodoroSessionType.focus) {
          _ambientService.play();
        }
      }
    } else {
      _engine.restoreFromSnapshot(PomodoroSnapshot(
        sessionType: PomodoroSessionType.focus,
        runState: PomodoroRunState.idle,
        endTime: null,
        remaining: _engine.currentSessionTotalDuration,
        currentRound: 1,
        completedSessionsToday: dailyStats.sessions,
        totalFocusMinutesToday: dailyStats.minutes,
        categoryTag: 'Study',
      ));
    }

    _settings = settings;
    _syncUiState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Wall-clock sync immediately upon foregrounding
      _engine.sync();
      _syncUiState();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_engine.strictModeEnabled &&
          _engine.isRunning &&
          _engine.sessionType == PomodoroSessionType.focus) {
        _engine.handleAppPaused();
      }
    }
  }

  void _onFrameTick(Duration elapsed) {
    if (!_engine.isRunning) return;

    // Per-frame smooth progress value
    final currentProgress = _engine.progress;
    progressNotifier.value = currentProgress;

    // Update integer seconds display only when changed
    final currentSec = _engine.remainingSeconds;
    if (secondNotifier.value != currentSec) {
      secondNotifier.value = currentSec;
    }

    // Check if session finished
    if (_engine.sync()) {
      _syncUiState();
    }
  }

  void _handleEngineStateChanged(PomodoroSnapshot snapshot) {
    _storage.saveSnapshot(snapshot);
    _syncUiState();
  }

  void _handleStrictViolation() {
    pause();
    _strictViolationOccurred = true;
    _notificationService.showStrictViolationAlert();
    _syncUiState();
  }

  void dismissStrictViolation() {
    _strictViolationOccurred = false;
    _syncUiState();
  }

  void _handleSessionCompleted(
      PomodoroSessionType completedType, bool wasSkipped) async {
    final now = DateTime.now();
    _notificationService.cancelSessionEnd();
    _ambientService.pause();
    _setWakelock(false);

    if (!wasSkipped) {
      if (_settings.soundEnabled || _settings.vibrationEnabled) {
        _notificationService.playForegroundAlert(
          playSound: _settings.soundEnabled,
          vibrate: _settings.vibrationEnabled,
        );
      }

      // Persist daily stats
      await _storage.saveDailyStats(
        date: now,
        completedSessions: _engine.completedSessionsToday,
        totalMinutes: _engine.totalFocusMinutesToday,
      );

      // Log session in history
      final plannedMins = completedType == PomodoroSessionType.focus
          ? _engine.focusDuration.inMinutes
          : (completedType == PomodoroSessionType.shortBreak
              ? _engine.shortBreakDuration.inMinutes
              : _engine.longBreakDuration.inMinutes);

      final started = _sessionStartedAt ?? now.subtract(Duration(minutes: plannedMins));

      final historyEntry = PomodoroHistoryEntry(
        id: 'pomodoro_${now.millisecondsSinceEpoch}',
        sessionType: completedType.name,
        plannedMinutes: plannedMins,
        startedAt: started,
        endedAt: now,
        completed: true,
        assignedTaskId: _engine.assignedTaskId,
        categoryTag: _engine.categoryTag,
      );
      await _storage.logSession(historyEntry);

      // Also log completed task directly into DatabaseHelper for the History tab
      if (completedType == PomodoroSessionType.focus) {
        try {
          final completedTask = Task(
            id: historyEntry.id,
            title: 'Focus: ${_engine.categoryTag ?? "Deep Work"}',
            type: 'Focus',
            dueDate: now,
            isCompleted: true,
            description: 'Completed focus session (${plannedMins}m)',
          );
          await DatabaseHelper.instance.insertTask(completedTask);
        } catch (_) {}
      }

      // Trigger 1-line reflection prompt for completed focus sessions
      if (completedType == PomodoroSessionType.focus) {
        _promptReflection = true;
      }
    }

    _sessionStartedAt = null;

    if (_engine.isRunning && _engine.endTime != null) {
      _scheduleNotificationForCurrentSession();
      if (_engine.sessionType == PomodoroSessionType.focus) {
        _ambientService.play();
      }
    } else {
      _ticker.stop();
    }
    _syncUiState();
  }

  Future<void> submitReflection(String note) async {
    _promptReflection = false;
    _syncUiState();
    if (note.trim().isEmpty) return;

    final now = DateTime.now();
    try {
      final reflectionTask = Task(
        id: 'reflection_${now.millisecondsSinceEpoch}',
        title: 'Reflection: ${_engine.categoryTag ?? "Study"}',
        type: 'Focus',
        dueDate: now,
        isCompleted: true,
        description: note.trim(),
      );
      await DatabaseHelper.instance.insertTask(reflectionTask);
    } catch (_) {}
  }

  void dismissReflection() {
    _promptReflection = false;
    _syncUiState();
  }

  void _scheduleNotificationForCurrentSession() {
    if (_engine.endTime == null || _engine.flowModeEnabled) return;
    final nextBreakMins = _engine.currentRound >= _engine.roundsBeforeLongBreak
        ? _engine.longBreakDuration.inMinutes
        : _engine.shortBreakDuration.inMinutes;

    _notificationService.scheduleSessionEnd(
      sessionType: _engine.sessionType,
      endTime: _engine.endTime!,
      nextBreakMinutes: nextBreakMins,
      soundEnabled: _settings.soundEnabled,
      vibrationEnabled: _settings.vibrationEnabled,
    );
  }

  void _syncUiState() {
    progressNotifier.value = _engine.progress;
    secondNotifier.value = _engine.remainingSeconds;
    state = _buildCurrentState();
  }

  void _setWakelock(bool enable) {
    try {
      Future<void>.sync(
        () => enable ? WakelockPlus.enable() : WakelockPlus.disable(),
      ).catchError((_) {});
    } catch (_) {
      // Gracefully ignore on unsupported test harnesses
    }
  }

  PomodoroUiState _buildCurrentState() {
    return PomodoroUiState(
      sessionType: _engine.sessionType,
      runState: _engine.runState,
      remainingSeconds: _engine.remainingSeconds,
      progress: _engine.progress,
      currentRound: _engine.currentRound,
      completedSessionsToday: _engine.completedSessionsToday,
      totalFocusMinutesToday: _engine.totalFocusMinutesToday,
      assignedTaskId: _engine.assignedTaskId,
      categoryTag: _engine.categoryTag ?? 'Study',
      flowModeEnabled: _engine.flowModeEnabled,
      ambientSound: _ambientService.currentType,
      ambientVolume: _ambientService.volume,
      settings: _settings,
      strictViolationOccurred: _strictViolationOccurred,
      promptReflection: _promptReflection,
    );
  }

  // --- Public API methods called by UI ---

  void start() {
    _strictViolationOccurred = false;
    _sessionStartedAt = DateTime.now();
    _engine.start();
    _scheduleNotificationForCurrentSession();
    _setWakelock(_settings.keepScreenAwake);

    if (_engine.sessionType == PomodoroSessionType.focus) {
      _ambientService.play();
    } else {
      _ambientService.pause();
    }

    if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void pause() {
    _engine.pause();
    _notificationService.cancelSessionEnd();
    _ambientService.pause();
    _setWakelock(false);

    if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void toggle() {
    if (_engine.isRunning) {
      pause();
    } else {
      start();
    }
  }

  void reset() {
    _engine.reset();
    _notificationService.cancelSessionEnd();
    _ambientService.pause();
    _setWakelock(false);

    if (_ticker.isActive) {
      _ticker.stop();
    }
    _sessionStartedAt = null;
  }

  void skip() {
    _engine.skip();
    _notificationService.cancelSessionEnd();
    _ambientService.pause();
    _setWakelock(false);

    if (!_engine.isRunning && _ticker.isActive) {
      _ticker.stop();
    }
    _sessionStartedAt = null;
  }

  void switchMode(PomodoroSessionType mode) {
    _engine.switchMode(mode);
    _notificationService.cancelSessionEnd();
    _ambientService.pause();
    _setWakelock(false);

    if (_ticker.isActive) {
      _ticker.stop();
    }
    _sessionStartedAt = null;
  }

  void adjustRemaining(Duration delta) {
    _engine.adjustRemaining(delta);
    if (_engine.isRunning) {
      _scheduleNotificationForCurrentSession();
    } else if (_engine.isIdle) {
      final mins = _engine.currentSessionTotalDuration.inMinutes;
      PomodoroSettings updated = _settings;
      if (_engine.sessionType == PomodoroSessionType.focus) {
        updated = updated.copyWith(focusDurationMinutes: mins);
      } else if (_engine.sessionType == PomodoroSessionType.shortBreak) {
        updated = updated.copyWith(shortBreakDurationMinutes: mins);
      } else {
        updated = updated.copyWith(longBreakDurationMinutes: mins);
      }
      _settings = updated;
      _storage.saveSettings(updated);
    }
    _syncUiState();
  }

  void setCustomDurationForCurrentMode(Duration duration) async {
    _engine.setCustomDurationForCurrentMode(duration);

    // Save to settings
    final mins = duration.inMinutes;
    PomodoroSettings updated = _settings;
    if (_engine.sessionType == PomodoroSessionType.focus) {
      updated = updated.copyWith(focusDurationMinutes: mins);
    } else if (_engine.sessionType == PomodoroSessionType.shortBreak) {
      updated = updated.copyWith(shortBreakDurationMinutes: mins);
    } else {
      updated = updated.copyWith(longBreakDurationMinutes: mins);
    }
    _settings = updated;
    await _storage.saveSettings(updated);
    _syncUiState();

    if (_engine.isRunning) {
      _scheduleNotificationForCurrentSession();
    }
  }

  void toggleFlowMode() {
    final next = !_engine.flowModeEnabled;
    _engine.setFlowMode(next);
    _ambientService.pause();
    _setWakelock(false);
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _syncUiState();
  }

  void setCategoryTag(String tag) {
    _engine.setCategoryTag(tag);
    _syncUiState();
  }

  void setAssignedTask(String? taskId) {
    _engine.setAssignedTask(taskId);
    _syncUiState();
  }

  Future<void> setAmbientSound(AmbientSoundType type) async {
    await _ambientService.setSoundType(type);
    final updated = _settings.copyWith(ambientSound: type.name);
    _settings = updated;
    await _storage.saveSettings(updated);
    _syncUiState();

    if (_engine.isRunning && _engine.sessionType == PomodoroSessionType.focus) {
      await _ambientService.play();
    }
  }

  Future<void> setAmbientVolume(double volume) async {
    await _ambientService.setVolume(volume);
    _syncUiState();
  }

  Future<void> updateSettings(PomodoroSettings settings) async {
    _settings = settings;
    await _storage.saveSettings(settings);
    _engine.updateDurations(
      newFocus: Duration(minutes: settings.focusDurationMinutes),
      newShortBreak: Duration(minutes: settings.shortBreakDurationMinutes),
      newLongBreak: Duration(minutes: settings.longBreakDurationMinutes),
      newRoundsBeforeLongBreak: settings.roundsBeforeLongBreak,
      newAutoStartBreaks: settings.autoStartBreaks,
      newAutoStartFocus: settings.autoStartFocus,
      newStrictMode: settings.strictMode,
    );
    _setWakelock(_engine.isRunning && settings.keepScreenAwake);
    if (_engine.isRunning) {
      _scheduleNotificationForCurrentSession();
    }
    _syncUiState();
  }
}
