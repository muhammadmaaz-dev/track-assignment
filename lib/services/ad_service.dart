import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'premium_service.dart';

/// Manages Google Mobile Ads (AdMob) initialization, preloading, and display.
/// Automatically skips all ads when the user owns `kato_premium` or has an
/// active 24h rewarded ad-free pass.
class AdService {
  static final AdService instance = AdService._internal();
  AdService._internal();

  static const String _prefKeyAdFreeUntil = 'kato_ad_free_until_ms';

  // Official Google test IDs in debug mode; production AdMob IDs in release.
  static const String _testBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _testInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String _testRewardedAdUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  static const String _prodBannerAdUnitId =
      'ca-app-pub-5102754532475723/3513646587';
  static const String _prodInterstitialAdUnitId =
      'ca-app-pub-5102754532475723/2503817246';
  static const String _prodRewardedAdUnitId =
      'ca-app-pub-5102754532475723/3873186349';

  static String get bannerAdUnitId =>
      kDebugMode ? _testBannerAdUnitId : _prodBannerAdUnitId;
  static String get interstitialAdUnitId =>
      kDebugMode ? _testInterstitialAdUnitId : _prodInterstitialAdUnitId;
  static String get rewardedAdUnitId =>
      kDebugMode ? _testRewardedAdUnitId : _prodRewardedAdUnitId;

  bool _isInitialized = false;
  bool _isLoadingInterstitial = false;
  bool _isLoadingRewarded = false;
  InterstitialAd? _interstitialAd;
  RewardedAd? _rewardedAd;
  DateTime? _lastInterstitialShownAt;
  DateTime? _adFreeUntil;

  /// Notifies listeners when temporary 24h ad-free status changes.
  final ValueNotifier<bool> adFreePassNotifier = ValueNotifier<bool>(false);

  /// Minimum cooldown between automatic interstitials to avoid spamming.
  static const Duration minCooldown = Duration(seconds: 45);

  bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  /// True when the user owns `kato_premium` OR has an active 24h ad-free pass.
  bool get isAdFreeActive {
    if (PremiumService.instance.isPremium) return true;
    final until = _adFreeUntil;
    if (until == null) return false;
    final active = DateTime.now().isBefore(until);
    if (!active && adFreePassNotifier.value) {
      adFreePassNotifier.value = false;
    }
    return active;
  }

  /// Grants 24 hours of ad-free focus after watching a rewarded video.
  Future<void> grant24hAdFree() async {
    final until = DateTime.now().add(const Duration(hours: 24));
    _adFreeUntil = until;
    adFreePassNotifier.value = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefKeyAdFreeUntil, until.millisecondsSinceEpoch);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AdService: grant24hAdFree persist error: $e');
      }
    }
  }

  /// Initializes the Mobile Ads SDK and preloads ads if free.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(_prefKeyAdFreeUntil);
      if (ms != null) {
        final until = DateTime.fromMillisecondsSinceEpoch(ms);
        if (DateTime.now().isBefore(until)) {
          _adFreeUntil = until;
          adFreePassNotifier.value = true;
        }
      }
    } catch (_) {}

    if (_isInitialized || !_isSupportedPlatform) return;
    if (PremiumService.instance.isPremium) return;

    try {
      await MobileAds.instance.initialize();
      _isInitialized = true;
      if (!isAdFreeActive) {
        loadInterstitial();
      }
      loadRewardedAd();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AdService: init error: $e');
      }
    }
  }

  /// Preloads an interstitial ad in the background for instant display.
  void loadInterstitial() {
    if (!_isInitialized || !_isSupportedPlatform) return;
    if (isAdFreeActive) return;
    if (_isLoadingInterstitial || _interstitialAd != null) return;

    _isLoadingInterstitial = true;
    try {
      InterstitialAd.load(
        adUnitId: interstitialAdUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (InterstitialAd ad) {
            _interstitialAd = ad;
            _isLoadingInterstitial = false;
          },
          onAdFailedToLoad: (LoadAdError error) {
            _interstitialAd = null;
            _isLoadingInterstitial = false;
            if (kDebugMode) {
              debugPrint('AdService: Interstitial failed to load: $error');
            }
          },
        ),
      );
    } catch (e) {
      _isLoadingInterstitial = false;
      if (kDebugMode) {
        debugPrint('AdService: loadInterstitial error: $e');
      }
    }
  }

  /// Preloads a rewarded video ad in the background.
  void loadRewardedAd() {
    if (!_isInitialized || !_isSupportedPlatform) return;
    if (_isLoadingRewarded || _rewardedAd != null) return;

    _isLoadingRewarded = true;
    try {
      RewardedAd.load(
        adUnitId: rewardedAdUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (RewardedAd ad) {
            _rewardedAd = ad;
            _isLoadingRewarded = false;
          },
          onAdFailedToLoad: (LoadAdError error) {
            _rewardedAd = null;
            _isLoadingRewarded = false;
            if (kDebugMode) {
              debugPrint('AdService: RewardedAd failed to load: $error');
            }
          },
        ),
      );
    } catch (e) {
      _isLoadingRewarded = false;
      if (kDebugMode) {
        debugPrint('AdService: loadRewardedAd error: $e');
      }
    }
  }

  /// Shows a preloaded interstitial ad if the user is not ad-free and cooldown
  /// allows, then invokes [onComplete]. Never blocks if no ad is ready.
  Future<void> showInterstitialAd({
    required FutureOr<void> Function() onComplete,
    bool respectCooldown = true,
  }) async {
    if (isAdFreeActive || !_isSupportedPlatform) {
      await onComplete();
      return;
    }

    if (respectCooldown && _lastInterstitialShownAt != null) {
      final elapsed = DateTime.now().difference(_lastInterstitialShownAt!);
      if (elapsed < minCooldown) {
        await onComplete();
        return;
      }
    }

    final ad = _interstitialAd;
    if (ad == null) {
      loadInterstitial();
      await onComplete();
      return;
    }

    _interstitialAd = null;
    final completer = Completer<void>();

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (InterstitialAd dismissedAd) {
        dismissedAd.dispose();
        _lastInterstitialShownAt = DateTime.now();
        loadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (InterstitialAd failedAd, AdError err) {
        failedAd.dispose();
        loadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
    );

    try {
      await ad.show();
      await completer.future;
    } catch (e) {
      ad.dispose();
      loadInterstitial();
    }

    await onComplete();
  }

  /// Shows a preloaded rewarded video ad. Calls [onRewardEarned] only when
  /// the user finishes watching and earns the reward.
  Future<bool> showRewardedAd({
    required FutureOr<void> Function() onRewardEarned,
    VoidCallback? onUnavailable,
  }) async {
    if (!_isSupportedPlatform) {
      onUnavailable?.call();
      return false;
    }

    final ad = _rewardedAd;
    if (ad == null) {
      loadRewardedAd();
      onUnavailable?.call();
      return false;
    }

    _rewardedAd = null;
    bool earned = false;
    final completer = Completer<void>();

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (RewardedAd dismissedAd) {
        dismissedAd.dispose();
        loadRewardedAd();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (RewardedAd failedAd, AdError err) {
        failedAd.dispose();
        loadRewardedAd();
        if (!completer.isCompleted) completer.complete();
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (AdWithoutView adView, RewardItem reward) {
          earned = true;
        },
      );
      await completer.future;
    } catch (e) {
      ad.dispose();
      loadRewardedAd();
    }

    if (earned) {
      await onRewardEarned();
    }
    return earned;
  }

  void dispose() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
    _rewardedAd?.dispose();
    _rewardedAd = null;
  }
}
