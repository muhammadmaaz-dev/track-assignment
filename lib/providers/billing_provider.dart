import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../services/billing_service.dart';
import '../services/premium_service.dart';

/// Immutable state representing Kato Pro entitlement and Google Play Billing status.
class BillingState {
  static const String fallbackPrice = r'$9.99';

  final bool isPro;
  final bool isLoading;
  final bool isRestoring;
  final bool isStoreAvailable;
  final ProductDetails? productDetails;
  final String? errorMessage;
  final String? statusMessage;

  const BillingState({
    this.isPro = false,
    this.isLoading = false,
    this.isRestoring = false,
    this.isStoreAvailable = false,
    this.productDetails,
    this.errorMessage,
    this.statusMessage,
  });

  /// Localized Google Play price, falling back to [fallbackPrice] when offline.
  String get productPrice => productDetails?.price ?? fallbackPrice;

  String get productTitle => productDetails?.title ?? 'Lifetime Pro';

  String get productDescription =>
      productDetails?.description ?? 'Pay once, yours forever. No renewals.';

  BillingState copyWith({
    bool? isPro,
    bool? isLoading,
    bool? isRestoring,
    bool? isStoreAvailable,
    ProductDetails? productDetails,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return BillingState(
      isPro: isPro ?? this.isPro,
      isLoading: isLoading ?? this.isLoading,
      isRestoring: isRestoring ?? this.isRestoring,
      isStoreAvailable: isStoreAvailable ?? this.isStoreAvailable,
      productDetails: productDetails ?? this.productDetails,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

/// Manages Pro entitlement state from local storage + Google Play Billing.
class BillingNotifier extends Notifier<BillingState> {
  final BillingService _billingService = BillingService.instance;
  late final BillingUpdateCallback _billingListener;
  late final void Function() _premiumNotifierListener;

  @override
  BillingState build() {
    final initialIsPro = PremiumService.instance.isPremium;

    _billingListener = ({
      bool? isPending,
      bool? isRestoring,
      bool? isPro,
      bool? isStoreAvailable,
      ProductDetails? productDetails,
      String? errorMessage,
      String? statusMessage,
    }) {
      state = state.copyWith(
        isLoading: isPending ?? state.isLoading,
        isRestoring: isRestoring ?? state.isRestoring,
        isPro: isPro ?? state.isPro,
        isStoreAvailable: isStoreAvailable ?? state.isStoreAvailable,
        productDetails: productDetails ?? state.productDetails,
        errorMessage: errorMessage,
        clearError: errorMessage == null && (isPending == true || isPro == true),
        statusMessage: statusMessage,
        clearStatus: statusMessage == null && isPending == true,
      );
    };

    _premiumNotifierListener = () {
      final prem = PremiumService.instance.isPremiumNotifier.value;
      if (prem != state.isPro) {
        state = state.copyWith(isPro: prem);
      }
    };

    _billingService.addListener(_billingListener);
    PremiumService.instance.isPremiumNotifier.addListener(_premiumNotifierListener);

    ref.onDispose(() {
      _billingService.removeListener(_billingListener);
      PremiumService.instance.isPremiumNotifier
          .removeListener(_premiumNotifierListener);
    });

    // Initialize Play Billing & silently sync purchases in the background.
    Future<void>.microtask(() async {
      await _billingService.init(silentRestore: !initialIsPro);
    });

    return BillingState(
      isPro: initialIsPro,
      isStoreAvailable: _billingService.isStoreAvailable,
      productDetails: _billingService.proProductDetails,
    );
  }

  /// Starts the one-time non-consumable purchase flow for `kato_premium`.
  Future<bool> buyPro() {
    state = state.copyWith(clearError: true, clearStatus: true);
    return _billingService.buyPro();
  }

  /// Restores previous Google Play purchases for this account.
  Future<void> restorePurchases() {
    state = state.copyWith(clearError: true, clearStatus: true);
    return _billingService.restorePurchases();
  }

  /// Clears transient error/status snack messages after display.
  void clearMessages() {
    state = state.copyWith(clearError: true, clearStatus: true);
  }

  /// Debug-only helper to consume & reset `kato_premium` on a test device.
  Future<String> debugConsumeProPurchase() {
    return _billingService.debugConsumeProPurchase();
  }
}

/// Full billing state & actions provider.
final billingProvider =
    NotifierProvider<BillingNotifier, BillingState>(BillingNotifier.new);

/// Convenience provider exposing only the reactive `isPro` boolean.
final proStatusProvider = Provider<bool>((ref) {
  return ref.watch(billingProvider).isPro;
});
