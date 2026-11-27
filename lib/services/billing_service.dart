import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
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

  InAppPurchaseAndroidPlatformAddition? _getAndroidAddition() {
    if (_iapOverride != null || kIsWeb || !Platform.isAndroid) return null;
    try {
      return _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    } catch (_) {
      return null;
    }
  }

  /// Strictly verifies that [purchase] represents an active, valid `kato_premium`
  /// entitlement (not pending, unspecified, or missing verification token).
  bool _isValidProPurchase(PurchaseDetails purchase) {
    if (purchase.productID != kProProductId) return false;
    if (purchase.status != PurchaseStatus.purchased &&
        purchase.status != PurchaseStatus.restored) {
      return false;
    }
    if (purchase.verificationData.serverVerificationData.trim().isEmpty) {
      return false;
    }
    if (purchase is GooglePlayPurchaseDetails) {
      if (purchase.billingClientPurchase.purchaseState !=
          PurchaseStateWrapper.purchased) {
        return false;
      }
    }
    return true;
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

      if (silentRestore) {
        await _syncAndroidOrRestore(silent: true);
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

  /// Triggers Google Play purchase restoration and revokes local Pro status
  /// if Google Play confirms `kato_premium` is no longer owned.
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

      await _syncAndroidOrRestore(silent: false);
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

  Future<void> _syncAndroidOrRestore({required bool silent}) async {
    final androidAddition = _getAndroidAddition();
    if (androidAddition != null) {
      final response = await androidAddition.queryPastPurchases();
      if (response.error != null) {
        if (!silent) {
          _notify(
            isRestoring: false,
            errorMessage: 'Restore failed. Please check your network connection.',
          );
        }
        return;
      }

      GooglePlayPurchaseDetails? validPro;
      for (final p in response.pastPurchases) {
        if (_isValidProPurchase(p)) {
          validPro = p;
          if (p.pendingCompletePurchase) {
            try {
              await _iap.completePurchase(p);
            } catch (_) {}
          }
        }
      }

      if (validPro != null) {
        await PremiumService.instance.setPremium(true);
        _notify(
          isRestoring: false,
          isPro: true,
          statusMessage:
              silent ? null : 'Kato Pro Lifetime Access restored successfully.',
        );
      } else {
        // Revoke local entitlement if Google Play no longer reports ownership
        if (PremiumService.instance.isPremium) {
          await PremiumService.instance.setPremium(false);
        }
        _notify(
          isRestoring: false,
          isPro: false,
          statusMessage:
              silent ? null : 'No previous purchases found for this account.',
        );
      }
      return;
    }

    await _iap.restorePurchases();
    if (!silent) {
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
    }
  }

  /// Debug-only helper to consume a cached `kato_premium` test purchase on Android
  /// and reset local Pro status so the purchase flow can be re-tested from scratch.
  Future<String> debugConsumeProPurchase() async {
    if (!kDebugMode) {
      return 'Unavailable in release builds.';
    }

    await PremiumService.instance.setPremium(false);
    _notify(isPro: false);

    final androidAddition = _getAndroidAddition();
    if (androidAddition == null) {
      return 'Local Pro reset. (Google Play consume only runs on Android.)';
    }

    try {
      final response = await androidAddition.queryPastPurchases();
      final matches = response.pastPurchases
          .where((p) => p.productID == kProProductId)
          .toList();

      if (matches.isEmpty) {
        return 'No cached kato_premium purchase found; local Pro cleared.';
      }

      for (final purchase in matches) {
        await androidAddition.consumePurchase(purchase);
      }
      return 'Consumed kato_premium test purchase & reset Pro status.';
    } catch (e) {
      return 'Local Pro cleared; consume error: $e';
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
          if (_isValidProPurchase(purchase)) {
            await PremiumService.instance.setPremium(true);
            _notify(
              isPending: false,
              isRestoring: false,
              isPro: true,
              statusMessage: purchase.status == PurchaseStatus.restored
                  ? 'Kato Pro Lifetime Access restored successfully.'
                  : 'Welcome to Kato Pro! Lifetime Access is now active.',
            );
          } else if (purchase.productID == kProProductId) {
            _notify(
              isPending: false,
              isRestoring: false,
              errorMessage: 'Purchase could not be verified.',
            );
          }

          // Critical: always complete pending purchases so Google Play does not
          // automatically refund the transaction after 3 days / 3 minutes in test.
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
