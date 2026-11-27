import 'dart:async';
import 'package:assignment_tracker/screens/main_screen.dart';
import 'package:assignment_tracker/screens/onboarding_screen.dart';
import 'package:assignment_tracker/services/ad_service.dart';
import 'package:assignment_tracker/services/appwrite.dart';
import 'package:assignment_tracker/services/billing_service.dart';
import 'package:assignment_tracker/services/kato_silent_user_service.dart';
import 'package:assignment_tracker/services/native_alarm_service.dart';
import 'package:assignment_tracker/services/notification_helper.dart';
import 'package:assignment_tracker/services/premium_service.dart';
import 'package:assignment_tracker/theme/app_theme.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await NotificationHelper.initialize();
  } catch (e) {
    if (kDebugMode) debugPrint('NotificationHelper initialization error: $e');
  }

  try {
    await PremiumService.instance.init();
  } catch (e) {
    if (kDebugMode) debugPrint('PremiumService initialization error: $e');
  }

  try {
    await BillingService.instance.init(
      silentRestore: !PremiumService.instance.isPremium,
    );
  } catch (e) {
    if (kDebugMode) debugPrint('BillingService initialization error: $e');
  }

  try {
    await AdService.instance.init();
  } catch (e) {
    if (kDebugMode) debugPrint('AdService initialization error: $e');
  }

  bool hasSeenOnboarding = false;
  try {
    final prefs = await SharedPreferences.getInstance();
    hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;

    if (hasSeenOnboarding) {
      // Restore pending alarms in background on app startup (e.g. after phone reboot)
      NotificationHelper.rescheduleAllPendingTaskNotifications();
      // Update last_active in Appwrite silently on app launch
      unawaited(KatoSilentUserService.instance.registerKatoUserSilently(databases));
    }
  } catch (e) {
    if (kDebugMode) debugPrint('Startup preferences check error: $e');
  }

  runApp(ProviderScope(
    child: MyApp(hasSeenOnboarding: hasSeenOnboarding),
  ));

  // If the app was cold-launched by a native alarm FullScreenIntent or
  // AwesomeNotifications alarm, open RingingScreen immediately.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await NativeAlarmService.instance.checkPendingAlarmLaunch();

      final initialAction =
          await AwesomeNotifications().getInitialNotificationAction();
      final payload = initialAction?.payload ?? {};
      final isAlarm = payload['isAlarm'] == 'true';
      final taskId = payload['taskId'];
      if (isAlarm && taskId != null && taskId.isNotEmpty) {
        final persistentEnabled =
            await NotificationHelper.isPersistentAlarmEnabled();
        if (persistentEnabled) {
          await NotificationHelper.openRingingScreenForTaskId(
            taskId,
            reminderContext: payload['reminderContext'],
          );
        }
      }
    } catch (_) {}
  });
}

class MyApp extends StatelessWidget {
  final bool hasSeenOnboarding;

  const MyApp({super.key, this.hasSeenOnboarding = false});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) => MaterialApp(
        title: 'Kato',
        navigatorKey: NotificationHelper.navigatorKey,
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en', 'US')],
        theme: AppTheme.darkTheme,
        home: hasSeenOnboarding
            ? const MainScreen()
            : const OnboardingScreen(),
      ),
    );
  }
}
