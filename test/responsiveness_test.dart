import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assignment_tracker/models/task_model.dart';
import 'package:assignment_tracker/screens/dock_screen.dart';
import 'package:assignment_tracker/screens/history_screen.dart';
import 'package:assignment_tracker/screens/home_screen.dart';
import 'package:assignment_tracker/screens/onboarding_screen.dart';
import 'package:assignment_tracker/screens/paywall_screen.dart';
import 'package:assignment_tracker/screens/pomodoro_screen.dart';
import 'package:assignment_tracker/screens/ringing_screen.dart';
import 'package:assignment_tracker/screens/setting_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final deviceSizes = <String, Size>{
    'Small Phone (320x568)': const Size(320, 568),
    'Standard Phone (390x844)': const Size(390, 844),
    'Tablet (800x1280)': const Size(800, 1280),
  };

  Future<void> pumpScreenAtSize(
    WidgetTester tester,
    Size logicalSize,
    Widget screen,
  ) async {
    tester.view.physicalSize = logicalSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, child) => MaterialApp(
            home: screen,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }

  for (final entry in deviceSizes.entries) {
    group('Responsiveness Check - ${entry.key}', () {
      setUp(() {
        SharedPreferences.setMockInitialValues({});
      });

      testWidgets('HomeScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const HomeScreen());
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('PomodoroScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const PomodoroScreen());
        expect(find.byType(PomodoroScreen), findsOneWidget);
      });

      testWidgets('DockScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const DockScreen());
        expect(find.byType(DockScreen), findsOneWidget);
      });

      testWidgets('HistoryScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const HistoryScreen());
        expect(find.byType(HistoryScreen), findsOneWidget);
      });

      testWidgets('SettingScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const SettingScreen());
        expect(find.byType(SettingScreen), findsOneWidget);
      });

      testWidgets('PaywallScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const PaywallScreen());
        expect(find.byType(PaywallScreen), findsOneWidget);
      });

      testWidgets('OnboardingScreen renders with no overflow', (tester) async {
        await pumpScreenAtSize(tester, entry.value, const OnboardingScreen());
        expect(find.byType(OnboardingScreen), findsOneWidget);
      });

      testWidgets('RingingScreen renders with no overflow', (tester) async {
        final task = Task(
          id: 'resp_alarm_1',
          title: 'Final Exam Deadline',
          type: 'Exam',
          dueDate: DateTime.now().add(const Duration(hours: 1)),
          isAlarm: true,
        );
        await pumpScreenAtSize(tester, entry.value, RingingScreen(task: task));
        expect(find.byType(RingingScreen), findsOneWidget);
      });
    });
  }
}
