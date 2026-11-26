import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'premium_service.dart';

/// Callback signature for billing state changes emitted by [BillingService].
typedef BillingUpdateCallback = void Function({
  bool? isPending,
  bool? isRestoring,
  bool? isPro,
  bool? isStoreAvailable,
  ProductDetails? productDetails,
  String? errorMessage,
  String? statusMessage,
});

/// Handles Google Play Billing via the official `in_app_purchase` plugin
/// for the one-time non-consumable product `kato_premium`.
class BillingService {
  static const String kProProductId = 'kato_premium';

  static final BillingService instance = BillingService._internal();
  BillingService._internal();

  InAppPurchase? _iapOverride;
  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;

  /// Allows injecting a mock [InAppPurchase] instance in tests.
  @visibleForTesting
  set testInAppPurchase(InAppPurchase? iap) => _iapOverride = iap;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _isInitialized = false;
  bool _isStoreAvailable = false;
  ProductDetails? _proProductDetails;

  final Set<BillingUpdateCallback> _listeners = {};

  bool get isInitialized => _isInitialized;
  bool get isStoreAvailable => _isStoreAvailable;
  ProductDetails? get proProductDetails => _proProductDetails;

  void addListener(BillingUpdateCallback listener) {
    _listeners.add(listener);
  }

  void removeListener(BillingUpdateCallback listener) {
    _listeners.remove(listener);
  }

  void _notify({
    bool? isPending,
    bool? isRestoring,
    bool? isPro,
    bool? isStoreAvailable,
    ProductDetails? productDetails,
    String? errorMessage,
    String? statusMessage,
  }) {
    for (final listener in List<BillingUpdateCallback>.from(_listeners)) {
      listener(
        isPending: isPending,
        isRestoring: isRestoring,
        isPro: isPro,
        isStoreAvailable: isStoreAvailable,
        productDetails: productDetails,
        errorMessage: errorMessage,
        statusMessage: statusMessage,
      );
    }
  }

  /// Initializes the billing client, attaches the [purchaseStream] listener
  /// immediately at startup, and queries product details for [kProProductId].
  Future<void> init({bool silentRestore = false}) async {
    if (_isInitialized) {
      if (_proProductDetails == null && _isStoreAvailable) {
        await queryProProductDetails();
      }
      return;
    }

    try {
      _isStoreAvailable = await _iap.isAvailable();
      _notify(isStoreAvailable: _isStoreAvailable);

      if (!_isStoreAvailable) {
        _isInitialized = true;
        return;
      }

      // Attach purchaseStream listener immediately so pending, interrupted,
      // or background purchases are never missed.
      _subscription?.cancel();
      _subscription = _iap.purchaseStream.listen(
        _onPurchaseUpdated,
        onDone: () {
          _subscription?.cancel();
          _subscription = null;
        },
        onError: (Object error) {
          if (kDebugMode) {
            debugPrint('BillingService: purchaseStream error: $error');
          }
          _notify(
            isPending: false,
            isRestoring: false,
            errorMessage: 'Billing connection error. Please try again.',
          );
        },
      );

      _isInitialized = true;
      await queryProProductDetails();

      if (silentRestore && !PremiumService.instance.isPremium) {
        await _iap.restorePurchases();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BillingService: init error: $e');
      }
      _isInitialized = true;
      _notify(isStoreAvailable: false);
    }
  }

  /// Queries Google Play for [kProProductId] product details.
  Future<ProductDetails?> queryProProductDetails() async {
    try {
      if (!_isStoreAvailable) {
        _isStoreAvailable = await _iap.isAvailable();
        _notify(isStoreAvailable: _isStoreAvailable);
        if (!_isStoreAvailable) return null;
      }

      final ProductDetailsResponse response = await _iap.queryProductDetails({
        kProProductId,
      });

      if (response.error != null) {
        if (kDebugMode) {
          debugPrint(
            'BillingService: queryProductDetails error: ${response.error?.message}',
          );
        }
        return null;
      }

      for (final details in response.productDetails) {
        if (details.id == kProProductId) {
          _proProductDetails = details;
          _notify(productDetails: details);
          return details;
        }
      }

      if (kDebugMode && response.notFoundIDs.isNotEmpty) {
        debugPrint(
          'BillingService: Product IDs not found: ${response.notFoundIDs}',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BillingService: queryProProductDetails exception: $e');
      }
    }
    return null;
  }

  /// Initiates a one-time non-consumable purchase for [kProProductId].
  Future<bool> buyPro() async {
    _notify(isPending: true, errorMessage: null, statusMessage: null);

    try {
      if (!_isInitialized) {
        await init();
      }

      if (!_isStoreAvailable) {
        _isStoreAvailable = await _iap.isAvailable();
        _notify(isStoreAvailable: _isStoreAvailable);
      }

      if (!_isStoreAvailable) {
        _notify(
          isPending: false,
          errorMessage: 'Google Play Store is currently unavailable.',
        );
        return false;
      }

      final details = _proProductDetails ?? await queryProProductDetails();
      if (details == null) {
        _notify(
          isPending: false,
          errorMessage:
              'Product unavailable. Please check your Play Store connection and try again.',
        );
        return false;
      }

      final purchaseParam = PurchaseParam(productDetails: details);
      final started = await _iap.buyNonConsumable(purchaseParam: purchaseParam);
      if (!started) {
        _notify(
          isPending: false,
          errorMessage: 'Unable to start purchase flow. Please try again.',
        );
        return false;
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BillingService: buyPro error: $e');
      }
      _notify(
        isPending: false,
        errorMessage: 'Purchase could not be completed. Please try again.',
      );
      return false;
    }
  }

  /// Triggers Google Play purchase restoration for previously bought non-consumables.
  Future<void> restorePurchases() async {
    _notify(isRestoring: true, errorMessage: null, statusMessage: null);

    try {
      if (!_isInitialized) {
        await init();
      }

      if (!_isStoreAvailable) {
        _isStoreAvailable = await _iap.isAvailable();
        _notify(isStoreAvailable: _isStoreAvailable);
      }

      if (!_isStoreAvailable) {
        _notify(
          isRestoring: false,
          errorMessage: 'Google Play Store is currently unavailable.',
        );
        return;
      }

      await _iap.restorePurchases();

      // If restorePurchases finishes and no restored entitlement arrived via
      // purchaseStream, clear the restoring indicator gracefully.
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (!PremiumService.instance.isPremium) {
          _notify(
            isRestoring: false,
            statusMessage: 'No previous purchases found for this account.',
          );
        } else {
          _notify(isRestoring: false);
        }
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BillingService: restorePurchases error: $e');
      }
      _notify(
        isRestoring: false,
        errorMessage: 'Restore failed. Please check your network connection.',
      );
    }
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _notify(isPending: true);
          break;

        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (purchase.productID == kProProductId) {
            await PremiumService.instance.setPremium(true);
            _notify(
              isPending: false,
              isRestoring: false,
              isPro: true,
              statusMessage: purchase.status == PurchaseStatus.restored
                  ? 'Kato Pro Lifetime Access restored successfully.'
                  : 'Welcome to Kato Pro! Lifetime Access is now active.',
            );
          }

          // Critical: always complete pending purchases so Google Play does not
          // automatically refund the transaction after 3 days.
          if (purchase.pendingCompletePurchase) {
            try {
              await _iap.completePurchase(purchase);
            } catch (e) {
              if (kDebugMode) {
                debugPrint('BillingService: completePurchase error: $e');
              }
            }
          }
          break;

        case PurchaseStatus.error:
          if (kDebugMode) {
            debugPrint(
              'BillingService: purchase error: ${purchase.error?.message}',
            );
          }
          _notify(
            isPending: false,
            isRestoring: false,
            errorMessage: purchase.error?.message.isNotEmpty == true
                ? purchase.error!.message
                : 'Unable to complete purchase. Please try again.',
          );
          if (purchase.pendingCompletePurchase) {
            try {
              await _iap.completePurchase(purchase);
            } catch (_) {}
          }
          break;

        case PurchaseStatus.canceled:
          _notify(
            isPending: false,
            isRestoring: false,
          );
          if (purchase.pendingCompletePurchase) {
            try {
              await _iap.completePurchase(purchase);
            } catch (_) {}
          }
          break;
      }
    }
  }

  /// Cancels the active [purchaseStream] subscription.
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _isInitialized = false;
  }
}
