import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:assignment_tracker/main.dart';
import 'package:assignment_tracker/screens/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App smoke test: renders OnboardingScreen when not completed', (
    WidgetTester tester,
  ) async {
    // Set typical mobile phone dimensions for ScreenUtil
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MyApp(hasSeenOnboarding: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Kato'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    // Allow fire-and-forget Appwrite registration's internal HTTP timer to settle
    await tester.pump(const Duration(milliseconds: 100));
  });
}
