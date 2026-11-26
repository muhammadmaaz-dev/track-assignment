import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../providers/billing_provider.dart';
import '../services/ad_service.dart';

/// Displays an anchored Google AdMob banner and automatically hides itself
/// whenever `proStatusProvider` is `true` or a 24h rewarded ad-free pass is active.
class AdBannerWidget extends ConsumerStatefulWidget {
  const AdBannerWidget({super.key});

  @override
  ConsumerState<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends ConsumerState<AdBannerWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  @override
  void initState() {
    super.initState();
    if (_isSupportedPlatform &&
        !ref.read(proStatusProvider) &&
        !AdService.instance.isAdFreeActive) {
      _loadBanner();
    }
  }

  void _loadBanner() {
    if (_bannerAd != null) return;
    try {
      final ad = BannerAd(
        adUnitId: AdService.bannerAdUnitId,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (Ad ad) {
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() => _isLoaded = true);
          },
          onAdFailedToLoad: (Ad ad, LoadAdError error) {
            ad.dispose();
            _bannerAd = null;
            if (mounted) {
              setState(() => _isLoaded = false);
            }
            if (kDebugMode) {
              debugPrint('AdBannerWidget: failed to load: $error');
            }
          },
        ),
      );
      _bannerAd = ad;
      ad.load();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AdBannerWidget: load exception: $e');
      }
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    _bannerAd = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(proStatusProvider);

    return ValueListenableBuilder<bool>(
      valueListenable: AdService.instance.adFreePassNotifier,
      builder: (context, hasPass, _) {
        if (isPro || hasPass || AdService.instance.isAdFreeActive) {
          if (_bannerAd != null) {
            _bannerAd?.dispose();
            _bannerAd = null;
            _isLoaded = false;
          }
          return const SizedBox.shrink();
        }

        if (!_isSupportedPlatform || !_isLoaded || _bannerAd == null) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 4.0),
          child: SizedBox(
            width: _bannerAd!.size.width.toDouble(),
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
        );
      },
    );
  }
}
