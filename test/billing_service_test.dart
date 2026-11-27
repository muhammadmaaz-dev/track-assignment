import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assignment_tracker/providers/billing_provider.dart';
import 'package:assignment_tracker/screens/home_screen.dart';
import 'package:assignment_tracker/screens/setting_screen.dart';
import 'package:assignment_tracker/services/ad_service.dart';
import 'package:assignment_tracker/services/billing_service.dart';
import 'package:assignment_tracker/services/premium_service.dart';
import 'package:assignment_tracker/widgets/ad_banner_widget.dart';

class _FakeInAppPurchase extends Fake implements InAppPurchase {
  final StreamController<List<PurchaseDetails>> controller =
      StreamController<List<PurchaseDetails>>.broadcast();

  bool available = true;
  bool buyCalled = false;
  bool restoreCalled = false;
  bool completeCalled = false;
  Set<String>? lastQueriedIds;

  final ProductDetails fakeProduct = ProductDetails(
    id: BillingService.kProProductId,
    title: 'Kato Pro (Lifetime)',
    description: 'Unlock all Pro features forever',
    price: r'$9.99',
    rawPrice: 9.99,
    currencyCode: 'USD',
  );

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    lastQueriedIds = identifiers;
    if (identifiers.contains(BillingService.kProProductId)) {
      return ProductDetailsResponse(
        productDetails: [fakeProduct],
        notFoundIDs: const [],
      );
    }
    return ProductDetailsResponse(
      productDetails: const [],
      notFoundIDs: identifiers.toList(),
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    buyCalled = true;
    return true;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restoreCalled = true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completeCalled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeInAppPurchase fakeIap;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PremiumService.instance.setPremium(false);
    fakeIap = _FakeInAppPurchase();
    BillingService.instance.dispose();
    BillingService.instance.testInAppPurchase = fakeIap;
  });

  tearDown(() async {
    BillingService.instance.dispose();
    BillingService.instance.testInAppPurchase = null;
    await fakeIap.controller.close();
  });

  test('BillingService queries kato_premium and unlocks + completes purchase',
      () async {
    await BillingService.instance.init();

    expect(BillingService.instance.isStoreAvailable, isTrue);
    expect(fakeIap.lastQueriedIds, equals({BillingService.kProProductId}));
    expect(BillingService.instance.proProductDetails?.price, equals(r'$9.99'));

    final started = await BillingService.instance.buyPro();
    expect(started, isTrue);
    expect(fakeIap.buyCalled, isTrue);

    final purchase = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([purchase]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(PremiumService.instance.isPremium, isTrue);
    expect(fakeIap.completeCalled, isTrue);
  });

  test('BillingService handles PurchaseStatus.restored and completes purchase',
      () async {
    await BillingService.instance.init();
    await BillingService.instance.restorePurchases();
    expect(fakeIap.restoreCalled, isTrue);

    final restored = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.restored,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([restored]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(PremiumService.instance.isPremium, isTrue);
    expect(fakeIap.completeCalled, isTrue);
  });

  test('proStatusProvider & billingProvider expose cached offline Pro state',
      () async {
    await PremiumService.instance.setPremium(true);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(proStatusProvider), isTrue);
    expect(container.read(billingProvider).productPrice, equals(r'$9.99'));
  });

  test('Purchasing kato_premium disables AdService ads & interstitials',
      () async {
    await BillingService.instance.init();
    expect(AdService.instance.isAdFreeActive, isFalse);

    final purchase = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([purchase]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(AdService.instance.isAdFreeActive, isTrue);

    bool callbackCalled = false;
    await AdService.instance.showInterstitialAd(
      respectCooldown: false,
      onComplete: () {
        callbackCalled = true;
      },
    );
    expect(callbackCalled, isTrue);
  });

  testWidgets(
      'Purchasing kato_premium reactively hides AdBannerWidget & updates SettingScreen',
      (tester) async {
    await BillingService.instance.init();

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
            home: Column(
              children: [
                Expanded(child: SettingScreen()),
                AdBannerWidget(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Before purchase: Upgrade banner is shown
    expect(find.text('Upgrade'), findsOneWidget);
    expect(find.text('Kato Pro Member'), findsNothing);

    // Simulate Google Play purchase completion
    final purchase = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([purchase]);
    await tester.pumpAndSettle();

    // After purchase: SettingScreen switches to Pro Member & AdBannerWidget is shrunk
    expect(find.text('Kato Pro Member'), findsOneWidget);
    expect(find.text('Upgrade'), findsNothing);
    final bannerSize = tester.getSize(find.byType(AdBannerWidget));
    expect(bannerSize.height, equals(0.0));
  });

  testWidgets(
      'Purchasing kato_premium hides HomeScreen top bar crown badge reactively',
      (tester) async {
    await BillingService.instance.init();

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
            home: HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Before purchase: crown badge is visible
    expect(find.byKey(const Key('home_crown_button')), findsOneWidget);

    // Simulate Google Play purchase completion
    final purchase = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([purchase]);
    await tester.pump(const Duration(milliseconds: 200));

    // After purchase: crown badge disappears
    expect(find.byKey(const Key('home_crown_button')), findsNothing);
  });

  test('Purchase with empty verificationData does not unlock Pro', () async {
    await BillingService.instance.init();

    final invalidPurchase = PurchaseDetails(
      productID: BillingService.kProProductId,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: '',
        source: 'google_play',
      ),
      transactionDate: '1700000000000',
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

    fakeIap.controller.add([invalidPurchase]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(PremiumService.instance.isPremium, isFalse);
    expect(fakeIap.completeCalled, isTrue);
  });
}
