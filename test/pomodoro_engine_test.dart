import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assignment_tracker/services/pomodoro_engine.dart';
import 'package:assignment_tracker/services/pomodoro_storage_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PomodoroEngine - Drift-free & State Machine Unit Tests', () {
    late DateTime currentTime;
    DateTime mockClock() => currentTime;

    setUp(() {
      currentTime = DateTime(2026, 11, 22, 10, 0, 0);
    });

    test('Full 4-cycle state machine: 4 focus sessions ending in long break, then reset', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
        shortBreakDuration: const Duration(minutes: 5),
        longBreakDuration: const Duration(minutes: 15),
        roundsBeforeLongBreak: 4,
      );

      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(1));
      expect(engine.remainingSeconds, equals(25 * 60));

      // --- Round 1: Focus ---
      engine.start();
      expect(engine.isRunning, isTrue);
      currentTime = currentTime.add(const Duration(minutes: 25));
      final expired1 = engine.sync();
      expect(expired1, isTrue);
      expect(engine.completedSessionsToday, equals(1));
      expect(engine.totalFocusMinutesToday, equals(25));
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.currentRound, equals(1));
      expect(engine.isIdle, isTrue);

      // Finish Short Break 1
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(2));

      // --- Round 2: Focus ---
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 25));
      engine.sync();
      expect(engine.completedSessionsToday, equals(2));
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.currentRound, equals(2));

      // Finish Short Break 2
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(3));

      // --- Round 3: Focus ---
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 25));
      engine.sync();
      expect(engine.completedSessionsToday, equals(3));
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.currentRound, equals(3));

      // Finish Short Break 3
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(4));

      // --- Round 4: Focus -> Long Break ---
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 25));
      engine.sync();
      expect(engine.completedSessionsToday, equals(4));
      expect(engine.totalFocusMinutesToday, equals(100));
      expect(engine.sessionType, equals(PomodoroSessionType.longBreak));
      expect(engine.currentRound, equals(4));

      // Finish Long Break -> Cycle resets to Round 1 Focus
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 15));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(1)); // Cycle reset!
      expect(engine.completedSessionsToday, equals(4));
    });

    test('Pause and resume with zero clock drift', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      engine.start();
      expect(engine.remainingSeconds, equals(25 * 60));

      // Advance by 10 minutes and 15 seconds
      currentTime = currentTime.add(const Duration(minutes: 10, seconds: 15));
      expect(engine.remainingSeconds, equals((14 * 60) + 45));

      // Pause the timer
      engine.pause();
      expect(engine.isPaused, isTrue);

      // Advance clock while paused by 45 minutes
      currentTime = currentTime.add(const Duration(minutes: 45));

      // Remaining MUST be exactly unchanged
      expect(engine.remainingSeconds, equals((14 * 60) + 45));

      // Resume
      engine.start();
      expect(engine.isRunning, isTrue);

      // Advance by 4 minutes and 45 seconds
      currentTime = currentTime.add(const Duration(minutes: 4, seconds: 45));
      expect(engine.remainingSeconds, equals(10 * 60));
    });

    test('Skip and reset behavior (skip never counts as completed stats)', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      // Test Reset
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      expect(engine.remainingSeconds, equals(20 * 60));
      engine.reset();
      expect(engine.isIdle, isTrue);
      expect(engine.remainingSeconds, equals(25 * 60));
      expect(engine.completedSessionsToday, equals(0));

      // Test Skip
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      engine.skip();
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.completedSessionsToday, equals(0)); // NOT credited!
      expect(engine.totalFocusMinutesToday, equals(0));
      expect(engine.remainingSeconds, equals(5 * 60));
    });

    test('Restore snapshot after app kill (running and paused states)', () {
      final engine1 = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      // Running when killed
      engine1.start();
      currentTime = currentTime.add(const Duration(minutes: 10));
      final runningSnapshot = engine1.createSnapshot();

      // App killed, reopened 5 minutes later
      currentTime = currentTime.add(const Duration(minutes: 5));
      final engine2 = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );
      engine2.restoreFromSnapshot(runningSnapshot);

      expect(engine2.isRunning, isTrue);
      expect(engine2.remainingSeconds, equals(10 * 60)); // 25 - 10 - 5 = 10m

      // Paused when killed
      engine2.pause();
      final pausedSnapshot = engine2.createSnapshot();

      // App killed, reopened 2 hours later
      currentTime = currentTime.add(const Duration(hours: 2));
      final engine3 = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );
      engine3.restoreFromSnapshot(pausedSnapshot);

      expect(engine3.isPaused, isTrue);
      expect(engine3.remainingSeconds, equals(10 * 60)); // Exact preserved paused time
    });

    test('Sync after being backgrounded past the end time (no runaway chaining)', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      engine.start();
      // App backgrounded for 2 hours (far beyond 25m focus)
      currentTime = currentTime.add(const Duration(hours: 2));

      final expired = engine.sync();
      expect(expired, isTrue);
      // Completed focus session credited once
      expect(engine.completedSessionsToday, equals(1));
      expect(engine.totalFocusMinutesToday, equals(25));
      // Advanced to Short Break in IDLE state (does NOT auto-chain without user)
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.isIdle, isTrue);
      expect(engine.remainingSeconds, equals(5 * 60));
    });

    test('Settings change applies to next session only, without corrupting active timer', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 10));
      expect(engine.remainingSeconds, equals(15 * 60));

      // User changes setting mid-session to 30 mins
      engine.updateDurations(newFocus: const Duration(minutes: 30));

      // Active session remains unaffected
      expect(engine.remainingSeconds, equals(15 * 60));
      expect(engine.focusDuration, equals(const Duration(minutes: 25)));

      // Reset applies the new setting cleanly
      engine.reset();
      expect(engine.focusDuration, equals(const Duration(minutes: 30)));
      expect(engine.remainingSeconds, equals(30 * 60));
    });

    test('Progress calculates smooth fractional value without 1-second step jumps', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 10), // 600,000 ms
      );

      engine.start();
      expect(engine.progress, equals(0.0));

      // Advance by 150 seconds (1/4 of 10 min)
      currentTime = currentTime.add(const Duration(seconds: 150));
      expect(engine.progress, closeTo(0.25, 0.001));

      // Advance by another 150 seconds (1/2 of 10 min)
      currentTime = currentTime.add(const Duration(seconds: 150));
      expect(engine.progress, closeTo(0.50, 0.001));
    });

    test('Customizable durations and on-the-fly +/- adjustments', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      expect(engine.remainingSeconds, equals(25 * 60));

      // Fast tweak: +5 minutes
      engine.adjustRemaining(const Duration(minutes: 5));
      expect(engine.remainingSeconds, equals(30 * 60));

      // Fast tweak: -1 minute
      engine.adjustRemaining(const Duration(minutes: -1));
      expect(engine.remainingSeconds, equals(29 * 60));

      // Tap-to-edit duration override
      engine.setCustomDurationForCurrentMode(const Duration(minutes: 45));
      expect(engine.remainingSeconds, equals(45 * 60));
      expect(engine.focusDuration, equals(const Duration(minutes: 45)));
    });

    test('Quick adjustments (+5m, -1m, etc.) are preserved on Start without resetting', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 25),
      );

      // User taps +5m before starting
      engine.adjustRemaining(const Duration(minutes: 5));
      expect(engine.remainingSeconds, equals(30 * 60));

      // User clicks Start
      engine.start();
      expect(engine.isRunning, isTrue);
      // MUST NOT reset to default 25m!
      expect(engine.remainingSeconds, equals(30 * 60));
      expect(engine.progress, equals(0.0));

      // Advance by 1 minute
      currentTime = currentTime.add(const Duration(minutes: 1));
      expect(engine.remainingSeconds, equals(29 * 60));

      // Reset
      engine.reset();
      expect(engine.isIdle, isTrue);

      // User taps -5m before starting
      engine.adjustRemaining(const Duration(minutes: -5));
      expect(engine.remainingSeconds, equals(25 * 60)); // 30 - 5 = 25m

      // User taps another -5m
      engine.adjustRemaining(const Duration(minutes: -5));
      expect(engine.remainingSeconds, equals(20 * 60));

      // User clicks Start
      engine.start();
      expect(engine.isRunning, isTrue);
      expect(engine.remainingSeconds, equals(20 * 60));
      expect(engine.progress, equals(0.0));
    });

    test('Customizable cycles count before long break (2 cycles)', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        focusDuration: const Duration(minutes: 20),
        shortBreakDuration: const Duration(minutes: 5),
        longBreakDuration: const Duration(minutes: 15),
        roundsBeforeLongBreak: 2,
      );

      // Round 1 Focus
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 20));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(engine.currentRound, equals(1));

      // Round 1 Short Break
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 5));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.focus));
      expect(engine.currentRound, equals(2));

      // Round 2 Focus -> Long Break
      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 20));
      engine.sync();
      expect(engine.sessionType, equals(PomodoroSessionType.longBreak));
      expect(engine.currentRound, equals(2));
    });

    test('Flow mode / Stopwatch counting up from zero', () {
      final engine = PomodoroEngine(
        clock: mockClock,
      );

      engine.setFlowMode(true);
      expect(engine.flowModeEnabled, isTrue);
      expect(engine.remainingSeconds, equals(0));

      engine.start();
      currentTime = currentTime.add(const Duration(minutes: 12, seconds: 34));
      engine.sync();
      expect(engine.remainingSeconds, equals(12 * 60 + 34));
    });

    test('Strict mode pauses timer and fires violation when app exits', () {
      final engine = PomodoroEngine(
        clock: mockClock,
        strictModeEnabled: true,
      );

      bool violationFired = false;
      engine.onStrictViolation = () {
        violationFired = true;
      };

      engine.start();
      expect(engine.isRunning, isTrue);

      engine.handleAppPaused();
      expect(engine.isPaused, isTrue);
      expect(violationFired, isTrue);
    });
  });

  group('PomodoroStorageRepository Unit Tests', () {
    test('Persists snapshot, retrieves it, and handles daily stats and settings', () async {
      SharedPreferences.setMockInitialValues({});
      final repository = PomodoroStorageRepository();

      // Test PomodoroSettings persistence
      final customSettings = PomodoroSettings(
        focusDurationMinutes: 45,
        shortBreakDurationMinutes: 8,
        longBreakDurationMinutes: 20,
        roundsBeforeLongBreak: 3,
        autoStartBreaks: true,
        autoStartFocus: true,
        keepScreenAwake: true,
        soundEnabled: false,
        vibrationEnabled: true,
        strictMode: true,
        ambientSound: 'rain',
      );
      await repository.saveSettings(customSettings);
      final loadedSettings = await repository.loadSettings();

      expect(loadedSettings.focusDurationMinutes, equals(45));
      expect(loadedSettings.shortBreakDurationMinutes, equals(8));
      expect(loadedSettings.longBreakDurationMinutes, equals(20));
      expect(loadedSettings.roundsBeforeLongBreak, equals(3));
      expect(loadedSettings.autoStartBreaks, isTrue);
      expect(loadedSettings.autoStartFocus, isTrue);
      expect(loadedSettings.keepScreenAwake, isTrue);
      expect(loadedSettings.soundEnabled, isFalse);
      expect(loadedSettings.vibrationEnabled, isTrue);
      expect(loadedSettings.strictMode, isTrue);
      expect(loadedSettings.ambientSound, equals('rain'));

      final now = DateTime(2026, 11, 22, 12, 0);
      final snapshot = PomodoroSnapshot(
        sessionType: PomodoroSessionType.shortBreak,
        runState: PomodoroRunState.paused,
        endTime: null,
        remaining: const Duration(minutes: 4, seconds: 30),
        currentRound: 3,
        completedSessionsToday: 2,
        totalFocusMinutesToday: 50,
        assignedTaskId: 'task_xyz',
      );

      await repository.saveSnapshot(snapshot);
      final loaded = await repository.loadSnapshot();

      expect(loaded, isNotNull);
      expect(loaded!.sessionType, equals(PomodoroSessionType.shortBreak));
      expect(loaded.runState, equals(PomodoroRunState.paused));
      expect(loaded.remaining.inSeconds, equals(270));
      expect(loaded.currentRound, equals(3));
      expect(loaded.completedSessionsToday, equals(2));
      expect(loaded.totalFocusMinutesToday, equals(50));
      expect(loaded.assignedTaskId, equals('task_xyz'));

      // Test Daily Stats
      await repository.saveDailyStats(
        date: now,
        completedSessions: 3,
        totalMinutes: 75,
      );
      final stats = await repository.loadDailyStats(now);
      expect(stats.sessions, equals(3));
      expect(stats.minutes, equals(75));

      // Test Session History Logging
      await repository.logSession(PomodoroHistoryEntry(
        id: 'session_1',
        sessionType: 'focus',
        plannedMinutes: 25,
        startedAt: now.subtract(const Duration(minutes: 25)),
        endedAt: now,
        completed: true,
      ));

      final prefs = await SharedPreferences.getInstance();
      final logs = prefs.getStringList('pomodoro_session_history_v1');
      expect(logs, isNotNull);
      expect(logs!.length, equals(1));

      // Clear snapshot
      await repository.clearSnapshot();
      expect(await repository.loadSnapshot(), isNull);
    });
  });
}
