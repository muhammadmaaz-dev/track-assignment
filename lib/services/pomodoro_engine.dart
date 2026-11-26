/// Types of Pomodoro sessions in a full cycle.
enum PomodoroSessionType {
  focus,
  shortBreak,
  longBreak,
}

/// Backward-compatible alias for existing code.
typedef PomodoroMode = PomodoroSessionType;

/// Execution state of the Pomodoro timer.
enum PomodoroRunState {
  idle,
  running,
  paused,
}

/// Snapshot of the Pomodoro engine state for persistence and recovery.
class PomodoroSnapshot {
  final PomodoroSessionType sessionType;
  final PomodoroRunState runState;
  final DateTime? endTime;
  final Duration remaining;
  final int currentRound;
  final int completedSessionsToday;
  final int totalFocusMinutesToday;
  final String? assignedTaskId;
  final String? categoryTag;
  final bool flowModeEnabled;
  final int flowElapsedMs;

  const PomodoroSnapshot({
    required this.sessionType,
    required this.runState,
    required this.endTime,
    required this.remaining,
    required this.currentRound,
    required this.completedSessionsToday,
    required this.totalFocusMinutesToday,
    this.assignedTaskId,
    this.categoryTag,
    this.flowModeEnabled = false,
    this.flowElapsedMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'sessionType': sessionType.name,
        'runState': runState.name,
        'endTime': endTime?.toIso8601String(),
        'remainingMs': remaining.inMilliseconds,
        'currentRound': currentRound,
        'completedSessionsToday': completedSessionsToday,
        'totalFocusMinutesToday': totalFocusMinutesToday,
        'assignedTaskId': assignedTaskId,
        'categoryTag': categoryTag,
        'flowModeEnabled': flowModeEnabled,
        'flowElapsedMs': flowElapsedMs,
      };

  factory PomodoroSnapshot.fromJson(Map<String, dynamic> json) {
    return PomodoroSnapshot(
      sessionType: PomodoroSessionType.values.firstWhere(
        (e) => e.name == json['sessionType'],
        orElse: () => PomodoroSessionType.focus,
      ),
      runState: PomodoroRunState.values.firstWhere(
        (e) => e.name == json['runState'],
        orElse: () => PomodoroRunState.idle,
      ),
      endTime: json['endTime'] != null ? DateTime.tryParse(json['endTime']) : null,
      remaining: Duration(milliseconds: json['remainingMs'] ?? 25 * 60 * 1000),
      currentRound: json['currentRound'] ?? 1,
      completedSessionsToday: json['completedSessionsToday'] ?? 0,
      totalFocusMinutesToday: json['totalFocusMinutesToday'] ?? 0,
      assignedTaskId: json['assignedTaskId'],
      categoryTag: json['categoryTag'],
      flowModeEnabled: json['flowModeEnabled'] ?? false,
      flowElapsedMs: json['flowElapsedMs'] ?? 0,
    );
  }
}

/// Pure Dart, drift-free, timestamp-based Pomodoro Engine.
///
/// Principles:
/// - Never decrements a tick counter in a loop.
/// - When running, remaining duration is always: `endTime - clock()`.
/// - Supports injectable clock for exact, deterministic unit testing.
/// - Tracks customizable cycles (Focus -> Short Break -> Long Break).
/// - Supports Stopwatch / Flow mode (counting up) and Strict Mode.
class PomodoroEngine {
  /// Injectable clock function for drift-free timestamp math and unit tests.
  final DateTime Function() _clock;

  // Session durations
  Duration focusDuration;
  Duration shortBreakDuration;
  Duration longBreakDuration;
  int roundsBeforeLongBreak;
  bool autoStartBreaks;
  bool autoStartFocus;
  bool strictModeEnabled;
  bool flowModeEnabled;

  // Next planned durations if settings changed mid-session
  Duration? _nextFocusDuration;
  Duration? _nextShortBreakDuration;
  Duration? _nextLongBreakDuration;

  // Current State
  PomodoroSessionType _sessionType = PomodoroSessionType.focus;
  PomodoroRunState _runState = PomodoroRunState.idle;
  DateTime? _endTime;
  DateTime? _flowStartTime;
  Duration _remaining;
  Duration _flowElapsed = Duration.zero;
  int _currentRound = 1;

  // Daily statistics
  int _completedSessionsToday = 0;
  int _totalFocusMinutesToday = 0;

  // Linked task & category
  String? _assignedTaskId;
  String? _categoryTag = 'Study';

  // State change callbacks
  void Function(PomodoroSnapshot snapshot)? onStateChanged;
  void Function(PomodoroSessionType completedType, bool wasSkipped)? onSessionCompleted;
  void Function()? onStrictViolation;

  PomodoroEngine({
    DateTime Function()? clock,
    this.focusDuration = const Duration(minutes: 25),
    this.shortBreakDuration = const Duration(minutes: 5),
    this.longBreakDuration = const Duration(minutes: 15),
    this.roundsBeforeLongBreak = 4,
    this.autoStartBreaks = false,
    this.autoStartFocus = false,
    this.strictModeEnabled = false,
    this.flowModeEnabled = false,
    int initialCompletedSessions = 0,
    int initialFocusMinutes = 0,
    String? initialCategoryTag = 'Study',
  })  : _clock = clock ?? DateTime.now,
        _remaining = focusDuration,
        _completedSessionsToday = initialCompletedSessions,
        _totalFocusMinutesToday = initialFocusMinutes,
        _categoryTag = initialCategoryTag;

  // Getters
  PomodoroSessionType get sessionType => _sessionType;
  PomodoroRunState get runState => _runState;
  bool get isRunning => _runState == PomodoroRunState.running;
  bool get isPaused => _runState == PomodoroRunState.paused;
  bool get isIdle => _runState == PomodoroRunState.idle;
  DateTime? get endTime => _endTime;
  int get currentRound => _currentRound;
  int get completedSessionsToday => _completedSessionsToday;
  int get totalFocusMinutesToday => _totalFocusMinutesToday;
  String? get assignedTaskId => _assignedTaskId;
  String? get categoryTag => _categoryTag;

  /// Duration allocated for the current session type.
  Duration get currentSessionTotalDuration {
    switch (_sessionType) {
      case PomodoroSessionType.focus:
        return focusDuration;
      case PomodoroSessionType.shortBreak:
        return shortBreakDuration;
      case PomodoroSessionType.longBreak:
        return longBreakDuration;
    }
  }

  /// Exact remaining duration computed dynamically against the clock.
  /// If in Flow (stopwatch) mode, returns elapsed time.
  Duration get remainingDuration {
    if (flowModeEnabled) {
      if (_runState == PomodoroRunState.running && _flowStartTime != null) {
        return _flowElapsed + _clock().difference(_flowStartTime!);
      }
      return _flowElapsed;
    }

    if (_runState == PomodoroRunState.running && _endTime != null) {
      final now = _clock();
      final diff = _endTime!.difference(now);
      if (diff <= Duration.zero) {
        return Duration.zero;
      }
      return diff;
    }
    return _remaining;
  }

  /// Remaining seconds as an integer for standard MM:SS text displays.
  int get remainingSeconds => remainingDuration.inSeconds;

  /// Normalized progress from 0.0 (session start) to 1.0 (session complete).
  ///
  /// Continuous across frame ticks without 1-second step artifacts.
  double get progress {
    if (flowModeEnabled) {
      // Flow mode rotates smoothly every minute
      final ms = remainingDuration.inMilliseconds % 60000;
      return (ms / 60000.0).clamp(0.0, 1.0);
    }

    final totalMs = currentSessionTotalDuration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    final remainingMs = remainingDuration.inMilliseconds;
    final p = 1.0 - (remainingMs / totalMs);
    return p.clamp(0.0, 1.0);
  }

  /// Sets or clears the linked task for this session.
  void setAssignedTask(String? taskId) {
    _assignedTaskId = taskId;
    _notifyState();
  }

  /// Sets category tag for reflection and stats (e.g. Study, Coding, Reading).
  void setCategoryTag(String? tag) {
    _categoryTag = tag;
    _notifyState();
  }

  /// Toggles Flow (Stopwatch) mode.
  void setFlowMode(bool enabled) {
    if (flowModeEnabled == enabled) return;
    flowModeEnabled = enabled;
    _flowElapsed = Duration.zero;
    _flowStartTime = null;
    _endTime = null;
    _runState = PomodoroRunState.idle;
    _remaining = currentSessionTotalDuration;
    _notifyState();
  }

  /// Adjusts duration on-the-fly (e.g. +1m, -1m, +5m, -5m).
  void adjustRemaining(Duration delta) {
    if (flowModeEnabled) return;

    if (_runState == PomodoroRunState.running && _endTime != null) {
      final newEnd = _endTime!.add(delta);
      final newDiff = newEnd.difference(_clock());
      if (newDiff >= const Duration(minutes: 1) && newDiff <= const Duration(hours: 3)) {
        _endTime = newEnd;
        _remaining = newDiff;
        if (newDiff > currentSessionTotalDuration) {
          _updateCurrentModeDuration(newDiff);
        }
        _notifyState();
      }
    } else {
      final newRemaining = _remaining + delta;
      if (newRemaining >= const Duration(minutes: 1) && newRemaining <= const Duration(hours: 3)) {
        _remaining = newRemaining;
        if (_runState == PomodoroRunState.idle || newRemaining > currentSessionTotalDuration) {
          _updateCurrentModeDuration(newRemaining);
        }
        _notifyState();
      }
    }
  }

  void _updateCurrentModeDuration(Duration duration) {
    switch (_sessionType) {
      case PomodoroSessionType.focus:
        focusDuration = duration;
        break;
      case PomodoroSessionType.shortBreak:
        shortBreakDuration = duration;
        break;
      case PomodoroSessionType.longBreak:
        longBreakDuration = duration;
        break;
    }
  }

  /// Sets custom duration for the current mode directly via tap-to-edit.
  void setCustomDurationForCurrentMode(Duration duration) {
    if (duration < const Duration(minutes: 1) || duration > const Duration(hours: 3)) return;

    switch (_sessionType) {
      case PomodoroSessionType.focus:
        focusDuration = duration;
        break;
      case PomodoroSessionType.shortBreak:
        shortBreakDuration = duration;
        break;
      case PomodoroSessionType.longBreak:
        longBreakDuration = duration;
        break;
    }

    if (_runState == PomodoroRunState.idle || _runState == PomodoroRunState.paused) {
      _remaining = duration;
      _endTime = null;
    } else if (_runState == PomodoroRunState.running) {
      _endTime = _clock().add(duration);
    }
    _notifyState();
  }

  /// Updates session duration settings across modes.
  void updateDurations({
    Duration? newFocus,
    Duration? newShortBreak,
    Duration? newLongBreak,
    int? newRoundsBeforeLongBreak,
    bool? newAutoStartBreaks,
    bool? newAutoStartFocus,
    bool? newStrictMode,
  }) {
    if (newRoundsBeforeLongBreak != null) roundsBeforeLongBreak = newRoundsBeforeLongBreak;
    if (newAutoStartBreaks != null) autoStartBreaks = newAutoStartBreaks;
    if (newAutoStartFocus != null) autoStartFocus = newAutoStartFocus;
    if (newStrictMode != null) strictModeEnabled = newStrictMode;

    if (_runState == PomodoroRunState.idle) {
      if (newFocus != null) focusDuration = newFocus;
      if (newShortBreak != null) shortBreakDuration = newShortBreak;
      if (newLongBreak != null) longBreakDuration = newLongBreak;
      _remaining = currentSessionTotalDuration;
      _notifyState();
    } else {
      // Hold for next session so active timer math isn't corrupted
      if (newFocus != null) _nextFocusDuration = newFocus;
      if (newShortBreak != null) _nextShortBreakDuration = newShortBreak;
      if (newLongBreak != null) _nextLongBreakDuration = newLongBreak;
    }
  }

  /// Starts or resumes the timer.
  void start() {
    if (_runState == PomodoroRunState.running) return;

    final now = _clock();
    if (flowModeEnabled) {
      _flowStartTime = now;
      _endTime = null;
    } else {
      _endTime = now.add(_remaining);
    }
    _runState = PomodoroRunState.running;
    _notifyState();
  }

  /// Pauses the running timer, freezing remaining duration and clearing end time.
  void pause() {
    if (_runState != PomodoroRunState.running) return;

    if (flowModeEnabled) {
      if (_flowStartTime != null) {
        _flowElapsed += _clock().difference(_flowStartTime!);
      }
      _flowStartTime = null;
    } else {
      _remaining = remainingDuration;
      _endTime = null;
    }
    _runState = PomodoroRunState.paused;
    _notifyState();
  }

  /// Toggles between running and paused.
  void toggle() {
    if (isRunning) {
      pause();
    } else {
      start();
    }
  }

  /// Resets the current session without advancing or logging stats.
  void reset() {
    _applyPendingDurationSettings();
    _endTime = null;
    _flowStartTime = null;
    _flowElapsed = Duration.zero;
    _runState = PomodoroRunState.idle;
    _remaining = currentSessionTotalDuration;
    _notifyState();
  }

  /// Switches directly to a chosen session type (Focus, Short Break, Long Break).
  void switchMode(PomodoroSessionType mode) {
    if (_sessionType == mode && _runState == PomodoroRunState.idle) return;
    _applyPendingDurationSettings();
    _sessionType = mode;
    _runState = PomodoroRunState.idle;
    _endTime = null;
    _flowStartTime = null;
    _flowElapsed = Duration.zero;
    _remaining = currentSessionTotalDuration;
    _notifyState();
  }

  /// Skips the active session without counting it toward completed stats.
  void skip() {
    _endTime = null;
    _flowStartTime = null;
    final finishedType = _sessionType;
    onSessionCompleted?.call(finishedType, true);
    _advanceToNextSession(manualSkip: true);
  }

  /// Handles app paused for strict focus mode.
  void handleAppPaused() {
    if (strictModeEnabled && isRunning && _sessionType == PomodoroSessionType.focus) {
      pause();
      onStrictViolation?.call();
    }
  }

  /// Synchronizes state against the current clock time.
  ///
  /// Call on frame ticks and on `AppLifecycleState.resumed`.
  /// Handles session expiration when backgrounded or locked.
  bool sync() {
    if (_runState != PomodoroRunState.running) return false;

    if (flowModeEnabled) {
      // Flow mode keeps accumulating continuously
      return false;
    }

    if (_endTime == null) return false;

    final now = _clock();
    if (now.isAfter(_endTime!) || now.isAtSameMomentAs(_endTime!)) {
      _remaining = Duration.zero;
      _endTime = null;
      final finishedType = _sessionType;

      // Credit completed stats only if not skipped
      if (finishedType == PomodoroSessionType.focus) {
        _completedSessionsToday++;
        _totalFocusMinutesToday += (focusDuration.inMinutes);
      }

      onSessionCompleted?.call(finishedType, false);
      _advanceToNextSession(manualSkip: false);
      return true; // Expired and advanced
    }

    return false;
  }

  /// Completes flow session manually.
  void completeFlowSession() {
    if (!flowModeEnabled) return;
    final mins = remainingDuration.inMinutes;
    if (mins > 0) {
      _completedSessionsToday++;
      _totalFocusMinutesToday += mins;
    }
    onSessionCompleted?.call(PomodoroSessionType.focus, false);
    reset();
  }

  /// Advances to the next session according to the customizable cycles.
  void _advanceToNextSession({required bool manualSkip}) {
    _applyPendingDurationSettings();

    final prevType = _sessionType;
    PomodoroSessionType nextType;
    int nextRound = _currentRound;

    if (prevType == PomodoroSessionType.focus) {
      if (_currentRound >= roundsBeforeLongBreak) {
        nextType = PomodoroSessionType.longBreak;
      } else {
        nextType = PomodoroSessionType.shortBreak;
      }
    } else {
      // Finishing shortBreak or longBreak
      nextType = PomodoroSessionType.focus;
      if (prevType == PomodoroSessionType.longBreak) {
        nextRound = 1; // Cycle completed, reset back to round 1
      } else {
        nextRound++;
      }
    }

    _sessionType = nextType;
    _currentRound = nextRound;
    _remaining = currentSessionTotalDuration;
    _endTime = null;
    _flowElapsed = Duration.zero;
    _flowStartTime = null;

    final shouldAutoStart = nextType == PomodoroSessionType.focus
        ? autoStartFocus
        : autoStartBreaks;

    if (shouldAutoStart && !manualSkip) {
      _runState = PomodoroRunState.running;
      _endTime = _clock().add(_remaining);
    } else {
      _runState = PomodoroRunState.idle;
    }

    _notifyState();
  }

  void _applyPendingDurationSettings() {
    if (_nextFocusDuration != null) {
      focusDuration = _nextFocusDuration!;
      _nextFocusDuration = null;
    }
    if (_nextShortBreakDuration != null) {
      shortBreakDuration = _nextShortBreakDuration!;
      _nextShortBreakDuration = null;
    }
    if (_nextLongBreakDuration != null) {
      longBreakDuration = _nextLongBreakDuration!;
      _nextLongBreakDuration = null;
    }
  }

  /// Restores engine state from a persisted snapshot.
  void restoreFromSnapshot(PomodoroSnapshot snapshot) {
    _sessionType = snapshot.sessionType;
    _currentRound = snapshot.currentRound;
    _completedSessionsToday = snapshot.completedSessionsToday;
    _totalFocusMinutesToday = snapshot.totalFocusMinutesToday;
    _assignedTaskId = snapshot.assignedTaskId;
    _categoryTag = snapshot.categoryTag ?? 'Study';
    flowModeEnabled = snapshot.flowModeEnabled;

    if (snapshot.runState == PomodoroRunState.running && snapshot.endTime != null && !flowModeEnabled) {
      final now = _clock();
      if (now.isAfter(snapshot.endTime!) || now.isAtSameMomentAs(snapshot.endTime!)) {
        // Session expired while app was dead/killed:
        if (_sessionType == PomodoroSessionType.focus) {
          _completedSessionsToday++;
          _totalFocusMinutesToday += (focusDuration.inMinutes);
        }
        onSessionCompleted?.call(_sessionType, false);
        _advanceToNextSession(manualSkip: false);
        _runState = PomodoroRunState.idle;
        _endTime = null;
      } else {
        // Still running! Re-anchor remaining duration
        _endTime = snapshot.endTime;
        _runState = PomodoroRunState.running;
        _remaining = _endTime!.difference(now);
      }
    } else {
      _runState = snapshot.runState;
      _endTime = null;
      _remaining = snapshot.remaining;
      _flowElapsed = Duration(milliseconds: snapshot.flowElapsedMs);
    }

    _notifyState();
  }

  /// Captures current snapshot for persistence.
  PomodoroSnapshot createSnapshot() {
    return PomodoroSnapshot(
      sessionType: _sessionType,
      runState: _runState,
      endTime: _endTime,
      remaining: remainingDuration,
      currentRound: _currentRound,
      completedSessionsToday: _completedSessionsToday,
      totalFocusMinutesToday: _totalFocusMinutesToday,
      assignedTaskId: _assignedTaskId,
      categoryTag: _categoryTag,
      flowModeEnabled: flowModeEnabled,
      flowElapsedMs: _flowElapsed.inMilliseconds,
    );
  }

  void _notifyState() {
    onStateChanged?.call(createSnapshot());
  }
}
