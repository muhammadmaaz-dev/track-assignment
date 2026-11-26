import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assignment_tracker/models/task_model.dart';
import 'package:assignment_tracker/services/premium_service.dart';
import 'package:assignment_tracker/services/notification_helper.dart';
import 'package:assignment_tracker/screens/dock_screen.dart';
import 'package:assignment_tracker/screens/main_screen.dart';
import 'package:assignment_tracker/screens/paywall_screen.dart';
import 'package:assignment_tracker/screens/pomodoro_screen.dart';
import 'package:assignment_tracker/screens/ringing_screen.dart';
import 'package:assignment_tracker/screens/setting_screen.dart';
import 'package:assignment_tracker/theme/constants.dart';
import 'package:expressive_snack/expressive_snack.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task Model - isAlarm & Serialization Tests', () {
    test('Task defaults isAlarm to false when unspecified', () {
      final task = Task(
        id: 'task_default',
        title: 'Math Homework',
        type: 'Assignment',
        dueDate: DateTime(2026, 12, 1, 10, 0),
      );

      expect(task.isAlarm, isFalse);
    });

    test('Task serializes isAlarm into integer in toMap()', () {
      final taskWithAlarm = Task(
        id: 'task_alarm_true',
        title: 'Biology Exam',
        type: 'Exam',
        dueDate: DateTime(2026, 12, 1, 14, 30),
        isAlarm: true,
      );

      final taskWithoutAlarm = Task(
        id: 'task_alarm_false',
        title: 'Physics Reading',
        type: 'Assignment',
        dueDate: DateTime(2026, 12, 1, 18, 0),
        isAlarm: false,
      );

      expect(taskWithAlarm.toMap()['isAlarm'], equals(1));
      expect(taskWithoutAlarm.toMap()['isAlarm'], equals(0));
    });

    test('Task deserializes isAlarm from Map correctly', () {
      final mapWithAlarm = {
        'id': 'task_1',
        'title': 'Operating Systems Project',
        'type': 'Project',
        'dueDate': '2026-11-20T23:59:00.000',
        'isHighPriority': 1,
        'isCompleted': 0,
        'reminders': '10 min before,1 hour before',
        'isAlarm': 1,
      };

      final mapWithoutAlarm = {
        'id': 'task_2',
        'title': 'Literature Essay',
        'type': 'Assignment',
        'dueDate': '2026-11-21T12:00:00.000',
        'isHighPriority': 0,
        'isCompleted': 0,
        'isAlarm': 0,
      };

      final mapMissingAlarm = {
        'id': 'task_3',
        'title': 'History Quiz',
        'type': 'Quiz',
        'dueDate': '2026-11-22T09:00:00.000',
        'isHighPriority': 0,
        'isCompleted': 0,
      };

      final t1 = Task.fromMap(mapWithAlarm);
      final t2 = Task.fromMap(mapWithoutAlarm);
      final t3 = Task.fromMap(mapMissingAlarm);

      expect(t1.isAlarm, isTrue);
      expect(t2.isAlarm, isFalse);
      expect(t3.isAlarm, isFalse);
    });

    test('copyWith updates isAlarm properly while keeping other properties', () {
      final initial = Task(
        id: 'task_copy',
        title: 'Chemistry Lab',
        type: 'Assignment',
        dueDate: DateTime(2026, 11, 25, 11, 0),
        isAlarm: false,
      );

      final updated = initial.copyWith(isAlarm: true);
      expect(updated.isAlarm, isTrue);
      expect(updated.id, equals(initial.id));
      expect(updated.title, equals(initial.title));

      final reverted = updated.copyWith(isAlarm: false);
      expect(reverted.isAlarm, isFalse);
    });
  });

  group('PremiumService - Subscription Gating Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('PremiumService defaults to false for new users', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PremiumService.instance;
      await service.init();

      expect(service.isPremium, isFalse);
      expect(await service.isPremiumUser(), isFalse);
    });

    test('setPremium updates cached state and persists to SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PremiumService.instance;
      await service.init();

      bool listenerNotified = false;
      void listener() {
        listenerNotified = true;
      }

      service.isPremiumNotifier.addListener(listener);

      await service.setPremium(true);
      expect(service.isPremium, isTrue);
      expect(await service.isPremiumUser(), isTrue);
      expect(listenerNotified, isTrue);

      // Verify persistence in shared preferences
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('kato_is_premium'), isTrue);

      // Toggle back to false
      await service.setPremium(false);
      expect(service.isPremium, isFalse);
      expect(await service.isPremiumUser(), isFalse);
      expect(prefs.getBool('kato_is_premium'), isFalse);

      service.isPremiumNotifier.removeListener(listener);
    });
  });

  group('NotificationHelper - Positive ID & Alarm Slot Tests', () {
    test('Base task notification ID reserves top slot for Snooze without collision', () {
      final baseId1 = NotificationHelper.getTaskBaseNotificationId('task_abc');
      final baseId2 = NotificationHelper.getTaskBaseNotificationId('task_xyz');

      expect(baseId1, isPositive);
      expect(baseId2, isPositive);
      expect(baseId1, isNot(equals(baseId2)));

      // Snooze ID is baseId + maxRemindersPerTask
      final snoozeId1 = baseId1 + NotificationHelper.maxRemindersPerTask;
      final snoozeId2 = baseId2 + NotificationHelper.maxRemindersPerTask;

      expect(snoozeId1, isPositive);
      expect(snoozeId2, isPositive);
      expect(snoozeId1, isNot(equals(snoozeId2)));
    });

    test('Persistent alarm setting defaults to true and updates properly', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await NotificationHelper.isPersistentAlarmEnabled(), isTrue);

      await NotificationHelper.setPersistentAlarmEnabled(false);
      expect(await NotificationHelper.isPersistentAlarmEnabled(), isFalse);

      await NotificationHelper.setPersistentAlarmEnabled(true);
      expect(await NotificationHelper.isPersistentAlarmEnabled(), isTrue);
    });
  });

  group('RingingScreen UI & Action Tests', () {
    testWidgets('RingingScreen renders only two buttons: Snooze and Complete',
        (tester) async {
      final task = Task(
        id: 'test_ringing_task',
        title: 'Algorithms Homework',
        type: 'Assignment',
        dueDate: DateTime.now().add(const Duration(hours: 1)),
        isAlarm: true,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => MaterialApp(
            home: RingingScreen(task: task),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Verify task details
      expect(find.text('Algorithms Homework'), findsOneWidget);
      expect(find.text('KATO ALARM RINGING'), findsOneWidget);

      // Verify EXACTLY two action buttons: Snooze and Complete
      expect(find.textContaining('Snooze'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);

      // Verify old "Dismiss Alarm" button does NOT exist
      expect(find.text('Dismiss Alarm'), findsNothing);
    });

    testWidgets('Tapping Snooze pops the screen cleanly', (tester) async {
      final task = Task(
        id: 'test_snooze_task',
        title: 'Project Submission',
        type: 'Project',
        dueDate: DateTime.now().add(const Duration(hours: 2)),
        isAlarm: true,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => MaterialApp(
            navigatorKey: NotificationHelper.navigatorKey,
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => RingingScreen(task: task),
                    ),
                  );
                },
                child: const Text('Open Alarm'),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Tap to open alarm screen
      await tester.tap(find.text('Open Alarm'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Project Submission'), findsOneWidget);
      expect(find.textContaining('Snooze'), findsOneWidget);

      // Tap Snooze
      await tester.tap(find.textContaining('Snooze'));
      await tester.pumpAndSettle();

      // Ringing screen popped, back on root
      expect(find.text('Open Alarm'), findsOneWidget);
      expect(find.text('Project Submission'), findsNothing);
    });

    testWidgets('Tapping Complete pops the screen cleanly', (tester) async {
      final task = Task(
        id: 'test_complete_task',
        title: 'Final Exam Preparation',
        type: 'Exam',
        dueDate: DateTime.now().add(const Duration(hours: 3)),
        isAlarm: true,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => MaterialApp(
            navigatorKey: NotificationHelper.navigatorKey,
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => RingingScreen(task: task),
                    ),
                  );
                },
                child: const Text('Open Alarm'),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Tap to open alarm screen
      await tester.tap(find.text('Open Alarm'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Final Exam Preparation'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);

      // Tap Complete
      await tester.tap(find.text('Complete'));
      await tester.pumpAndSettle();

      // Ringing screen popped, back on root
      expect(find.text('Open Alarm'), findsOneWidget);
      expect(find.text('Final Exam Preparation'), findsNothing);
    });

    testWidgets('showExpressiveSnack handles Navigator context without crashing',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: NotificationHelper.navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      await tester.pump();

      // NotificationHelper.navigatorKey.currentContext is the Navigator widget itself
      final navContext = NotificationHelper.navigatorKey.currentContext;
      expect(navContext, isNotNull);

      // Calling showExpressiveSnack with Navigator context should find its overlay and not throw
      expect(
        () => showExpressiveSnack(
          context: navContext,
          message: 'Test message',
        ),
        returnsNormally,
      );

      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('SettingScreen Clean Layout & Permissions Tests', () {
    testWidgets('SettingScreen removes clutter rows and shows only necessary rows',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => const MaterialApp(
              home: SettingScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Desired rows exist
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Alarm Ringing Style'), findsOneWidget);
      expect(find.text('Snooze Duration'), findsOneWidget);
      expect(find.text('Set Marks'), findsOneWidget);
      expect(find.text('Kato Pro'), findsOneWidget);
      expect(find.text('Restore Purchases'), findsOneWidget);

      // Removed rows DO NOT exist
      expect(find.text('Ring'), findsNothing);
      expect(find.text('Test Reminder'), findsNothing);
      expect(find.text('Test Alarm Ringing'), findsNothing);
      expect(find.text('Kato Pro Mode (Testing)'), findsNothing);
      expect(find.text('Haptic Vibration'), findsNothing);
      expect(find.text('Auto-start Breaks'), findsNothing);
      expect(find.text('Auto-start Focus'), findsNothing);
    });
  });

  group('Snooze Duration Customization Tests', () {
    test('NotificationHelper formatSnoozeDuration formats minutes and hours cleanly', () {
      expect(NotificationHelper.formatSnoozeDuration(5), equals('5 min'));
      expect(NotificationHelper.formatSnoozeDuration(10), equals('10 min'));
      expect(NotificationHelper.formatSnoozeDuration(30), equals('30 min'));
      expect(NotificationHelper.formatSnoozeDuration(60), equals('1 hr'));
      expect(NotificationHelper.formatSnoozeDuration(120), equals('2 hr'));
      expect(NotificationHelper.formatSnoozeDuration(150), equals('2 hr 30 min'));
    });

    test('NotificationHelper snooze duration getter and setter persist to SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});

      // Defaults to 10
      expect(await NotificationHelper.getSnoozeDurationMinutes(), equals(10));

      // Update to 120 (2 hr)
      await NotificationHelper.setSnoozeDurationMinutes(120);
      expect(await NotificationHelper.getSnoozeDurationMinutes(), equals(120));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('snooze_duration_minutes'), equals(120));
    });

    testWidgets('RingingScreen dynamically displays "Snooze 2 hr" when snoozeMinutes is 120',
        (tester) async {
      final task = Task(
        id: 'snooze_test_task',
        title: 'Project Submission',
        type: 'Project',
        dueDate: DateTime(2026, 12, 1, 15, 0),
        isAlarm: true,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => MaterialApp(
            home: RingingScreen(
              task: task,
              snoozeMinutes: 120,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Snooze 2 hr'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);
    });
  });

  group('MainScreen Navigation, Pomodoro & Dock Tests', () {
    testWidgets(
        'MainScreen renders bottom bar with Home, Pomodoro, Dock, and History',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => const MaterialApp(
              home: MainScreen(),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Home'), findsOneWidget);
      expect(find.byKey(const Key('home_crown_button')), findsOneWidget);
      expect(find.byKey(const Key('home_settings_button')), findsOneWidget);
      expect(find.text('Pomodoro'), findsOneWidget);
      expect(find.text('Dock'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      // Settings is no longer in the bottom bar
      expect(find.text('Settings'), findsNothing);
    });

    testWidgets('PomodoroScreen renders timer, mode tabs, and controls cleanly',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => const MaterialApp(
              home: PomodoroScreen(),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Pomodoro Timer'), findsOneWidget);
      expect(find.text('Focus'), findsOneWidget);
      expect(find.text('Short Break'), findsOneWidget);
      expect(find.text('Long Break'), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });

    testWidgets('DockScreen renders as a clean black screen placeholder',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DockScreen(),
        ),
      );

      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, equals(AppColors.background));
    });

    testWidgets('PaywallScreen renders lifetime tier, price, and feature highlights',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            minTextAdapt: true,
            splitScreenMode: true,
            builder: (context, child) => const MaterialApp(
              home: PaywallScreen(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Headline and badges
      expect(find.text('Unlock Kato Pro'), findsOneWidget);
      expect(find.text('LIFETIME ACCESS • PAY ONCE'), findsOneWidget);

      // Verify Plans (One-Time Only, Non-Scrollable)
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.text('Lifetime Pro'), findsOneWidget);
      expect(find.text(r'$9.99'), findsOneWidget);
      expect(find.textContaining('Pay once, yours forever'), findsOneWidget);
      expect(find.text('Annual Subscription'), findsNothing);
      expect(find.text(r'$4.99 / yr'), findsNothing);

      // Verify Features list
      expect(find.text('Remove All Ads Forever'), findsOneWidget);
      expect(find.text('Persistent Looping Alarms'), findsOneWidget);
      expect(find.text('Unlimited Nested Folders in Dock'), findsOneWidget);
      expect(find.text('Document & PDF Previews'), findsOneWidget);
      expect(find.text('All Future Pro Updates Forever'), findsOneWidget);

      // Verify CTAs
      expect(find.text('Get Lifetime Access'), findsOneWidget);
      expect(find.textContaining('Watch short video'), findsNothing);
      expect(find.text('Not now'), findsNothing);
      expect(find.text('Restore'), findsOneWidget);
      expect(find.text('Guaranteed Google Play Secure Purchase'), findsOneWidget);
    });
  });
}
