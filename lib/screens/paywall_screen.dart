import 'package:expressive_snack/expressive_snack.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/billing_provider.dart';
import '../theme/constants.dart';

/// A compact, single-screen paywall designed around Kato's pitch-black AMOLED
/// aesthetic and app icon identity for the one-time `kato_premium` unlock.
class PaywallScreen extends ConsumerStatefulWidget {
  final String? featureName;

  const PaywallScreen({
    super.key,
    this.featureName,
  });

  /// Presents the Paywall as a modal route.
  static Future<bool?> show(BuildContext context, {String? featureName}) {
    return Navigator.of(context).push<bool>(
      PageRouteBuilder<bool>(
        pageBuilder: (context, animation, secondaryAnimation) => PaywallScreen(
          featureName: featureName,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          const curve = Curves.easeOutCubic;
          final tween = Tween(begin: begin, end: end).chain(
            CurveTween(curve: curve),
          );
          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );
  }

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  @override
  Widget build(BuildContext context) {
    final billingState = ref.watch(billingProvider);

    ref.listen<BillingState>(billingProvider, (prev, next) {
      if (!mounted) return;

      if (next.isPro && !(prev?.isPro ?? false)) {
        final msg = next.statusMessage ??
            'Welcome to Kato Pro! Lifetime Access is now active.';
        ref.read(billingProvider.notifier).clearMessages();
        showExpressiveSnack(
          context: context,
          message: msg,
          icon: CupertinoIcons.sparkles,
        );
        Navigator.of(context).pop(true);
        return;
      }

      if (next.statusMessage != null &&
          next.statusMessage != prev?.statusMessage) {
        final msg = next.statusMessage!;
        ref.read(billingProvider.notifier).clearMessages();
        showExpressiveSnack(
          context: context,
          message: msg,
          icon: CupertinoIcons.info_circle_fill,
        );
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        final err = next.errorMessage!;
        ref.read(billingProvider.notifier).clearMessages();
        showExpressiveSnack(
          context: context,
          message: err,
          icon: Icons.error_outline_rounded,
        );
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Subtle ambient radial glow behind the hero icon
          Positioned(
            top: -50.h,
            left: 0,
            right: 0,
            height: 260.h,
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 0.9,
                  colors: [
                    const Color(0xFF0A84FF).withValues(alpha: 0.25),
                    const Color(0xFF003399).withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                _buildTopBar(context, billingState),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18.w),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildHeroHeader(),
                        _buildFeatureHighlights(),
                        _buildLifetimeCard(billingState),
                        _buildFooterActions(context, billingState),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Compact top navigation bar with Close and Restore Purchases actions.
  Widget _buildTopBar(BuildContext context, BillingState billingState) {
    final isBusy = billingState.isLoading || billingState.isRestoring;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 4.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(false);
            },
            icon: Container(
              padding: EdgeInsets.all(6.w),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E).withValues(alpha: 0.85),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white70,
                size: 16.sp,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: isBusy ? null : _handleRestore,
            icon: billingState.isRestoring
                ? SizedBox(
                    width: 13.w,
                    height: 13.w,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
                    ),
                  )
                : Icon(
                    CupertinoIcons.arrow_counterclockwise,
                    color: AppColors.accent,
                    size: 13.sp,
                  ),
            label: Text(
              'Restore',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
                fontFamily: 'Nunito',
              ),
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
              backgroundColor: const Color(0xFF0A84FF).withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Compact hero section: app icon + PRO badge + title & subtitle.
  Widget _buildHeroHeader() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 60.w,
              height: 60.w,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17.r),
                border: Border.all(
                  color: const Color(0xFF0A84FF).withValues(alpha: 0.6),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0A84FF).withValues(alpha: 0.35),
                    blurRadius: 24,
                    spreadRadius: 2,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15.5.r),
                child: Image.asset(
                  'assets/images/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: const Color(0xFF1C1C1E),
                    child: Icon(
                      CupertinoIcons.sparkles,
                      color: const Color(0xFF0A84FF),
                      size: 30.sp,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -5.h,
              right: -7.w,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFD700), Color(0xFFFFA500)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.star_fill,
                      color: Colors.black,
                      size: 8.5.sp,
                    ),
                    SizedBox(width: 2.w),
                    Text(
                      'PRO',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 8.5.sp,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 3.5.h),
          decoration: BoxDecoration(
            color: const Color(0xFF0A84FF).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(
              color: const Color(0xFF0A84FF).withValues(alpha: 0.4),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.bolt_fill,
                color: const Color(0xFF0A84FF),
                size: 11.sp,
              ),
              SizedBox(width: 5.w),
              Flexible(
                child: Text(
                  'LIFETIME ACCESS • PAY ONCE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF0A84FF),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    fontFamily: 'Nunito',
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 8.h),
        Text(
          widget.featureName != null
              ? 'Unlock ${widget.featureName}'
              : 'Unlock Kato Pro',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 22.sp,
            fontWeight: FontWeight.w900,
            fontFamily: 'Nunito',
            letterSpacing: -0.4,
          ),
        ),
        SizedBox(height: 4.h),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 10.w),
          child: Text(
            'Persistent alarms, unlimited Dock folders, and zero subscriptions.',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.mutedText,
              fontSize: 12.sp,
              height: 1.3,
              fontFamily: 'Nunito',
            ),
          ),
        ),
      ],
    );
  }

  /// Compact list of Pro features included in the one-time purchase.
  Widget _buildFeatureHighlights() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: const Color(0xFF2C2C2E),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildFeatureRow(
            icon: CupertinoIcons.nosign,
            color: const Color(0xFFFF453A),
            title: 'Remove All Ads Forever',
            subtitle: 'Enjoy a clean, distraction-free study experience.',
          ),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 10.h),
          _buildFeatureRow(
            icon: CupertinoIcons.alarm_fill,
            color: const Color(0xFF0A84FF),
            title: 'Persistent Looping Alarms',
            subtitle: 'Rings continuously until dismissed or snoozed.',
          ),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 10.h),
          _buildFeatureRow(
            icon: CupertinoIcons.folder_badge_plus,
            color: const Color(0xFFFF9500),
            title: 'Unlimited Nested Folders in Dock',
            subtitle: 'Organize assignments, notes, and slides cleanly.',
          ),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 10.h),
          _buildFeatureRow(
            icon: CupertinoIcons.doc_text_viewfinder,
            color: const Color(0xFF30D158),
            title: 'Document & PDF Previews',
            subtitle: 'Instant page 1 previews for PDF, Word, & Excel.',
          ),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 10.h),
          _buildFeatureRow(
            icon: CupertinoIcons.infinite,
            color: const Color(0xFFAF52DE),
            title: 'All Future Pro Updates Forever',
            subtitle: 'Pay once and keep every upcoming Pro feature.',
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureRow({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 30.w,
          height: 30.w,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(9.r),
          ),
          child: Icon(icon, color: color, size: 15.sp),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Nunito',
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Single focused One-Time Lifetime purchase card (no subscription tiers).
  Widget _buildLifetimeCard(BillingState billingState) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFF0A84FF).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: const Color(0xFF0A84FF),
          width: 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A84FF).withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0A84FF), Color(0xFF0055FF)],
                    ),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.sparkles,
                        color: Colors.white,
                        size: 10.sp,
                      ),
                      SizedBox(width: 4.w),
                      Flexible(
                        child: Text(
                          'ONE-TIME PURCHASE • NO RENEWALS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.sp,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            fontFamily: 'Nunito',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                width: 18.w,
                height: 18.w,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0A84FF),
                ),
                child: Icon(
                  Icons.check,
                  color: Colors.white,
                  size: 12.sp,
                ),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lifetime Pro',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Nunito',
                      ),
                    ),
                    Text(
                      'Pay once, yours forever.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5.sp,
                        fontFamily: 'Nunito',
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    billingState.productPrice,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21.sp,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  Text(
                    'one-time',
                    style: TextStyle(
                      color: const Color(0xFF0A84FF),
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// CTA button + compact trust/legal footer.
  Widget _buildFooterActions(BuildContext context, BillingState billingState) {
    final isBusy = billingState.isLoading || billingState.isRestoring;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          height: 46.h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.r),
            gradient: const LinearGradient(
              colors: [Color(0xFF0A84FF), Color(0xFF0066FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0A84FF).withValues(alpha: 0.4),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: isBusy ? null : _handlePurchase,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.r),
              ),
              padding: EdgeInsets.zero,
            ),
            child: billingState.isLoading
                ? SizedBox(
                    width: 20.w,
                    height: 20.w,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.sparkles,
                        color: Colors.white,
                        size: 17.sp,
                      ),
                      SizedBox(width: 7.w),
                      Flexible(
                        child: Text(
                          'Get Lifetime Access',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.5.sp,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Nunito',
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.checkmark_shield_fill,
              color: const Color(0xFF30D158),
              size: 13.sp,
            ),
            SizedBox(width: 5.w),
            Flexible(
              child: Text(
                'Guaranteed Google Play Secure Purchase',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 6.h),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GestureDetector(
              onTap: _openTerms,
              child: Text(
                'Terms of Service',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 10.5.sp,
                  decoration: TextDecoration.underline,
                  fontFamily: 'Nunito',
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 7.w),
              child: Text(
                '•',
                style: TextStyle(color: Colors.white24, fontSize: 10.5.sp),
              ),
            ),
            GestureDetector(
              onTap: _openPrivacy,
              child: Text(
                'Privacy Policy',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 10.5.sp,
                  decoration: TextDecoration.underline,
                  fontFamily: 'Nunito',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Handles purchase execution via Google Play Billing (`kato_premium`).
  Future<void> _handlePurchase() async {
    HapticFeedback.mediumImpact();
    await ref.read(billingProvider.notifier).buyPro();
  }

  /// Handles restore purchase execution via Google Play Billing.
  Future<void> _handleRestore() async {
    HapticFeedback.lightImpact();
    await ref.read(billingProvider.notifier).restorePurchases();
  }

  Future<void> _openTerms() async {
    HapticFeedback.lightImpact();
    final uri = Uri.parse('https://kato.app/terms');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  Future<void> _openPrivacy() async {
    HapticFeedback.lightImpact();
    final uri = Uri.parse('https://kato.app/privacy');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }
}
