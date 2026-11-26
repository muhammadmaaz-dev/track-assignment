import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expressive_snack/expressive_snack.dart';
import '../screens/paywall_screen.dart';

/// Manages premium tier status, feature gating, and upgrade presentations.
class PremiumService {
  static const String _prefKeyIsPremium = 'kato_is_premium';

  static final PremiumService instance = PremiumService._internal();
  PremiumService._internal();

  final ValueNotifier<bool> isPremiumNotifier = ValueNotifier<bool>(false);

  /// Initializes cached state at startup.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isPrem = prefs.getBool(_prefKeyIsPremium) ?? false;
    isPremiumNotifier.value = isPrem;
  }

  /// Synchronously returns currently cached status.
  bool get isPremium => isPremiumNotifier.value;

  /// Asynchronously queries persisted status.
  Future<bool> isPremiumUser() async {
    final prefs = await SharedPreferences.getInstance();
    final isPrem = prefs.getBool(_prefKeyIsPremium) ?? false;
    isPremiumNotifier.value = isPrem;
    return isPrem;
  }

  /// Sets premium status (e.g. after in-app purchase or developer test toggle).
  Future<void> setPremium(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyIsPremium, value);
    isPremiumNotifier.value = value;
  }

  /// Displays the beautiful Kato Pro Paywall featuring one-time lifetime subscription.
  Future<bool?> showPaywall(
    BuildContext context, {
    String? featureName,
  }) {
    return PaywallScreen.show(context, featureName: featureName);
  }

  /// Displays the polished upgrade paywall matching Kato's UI.
  Future<bool?> showUpgradeSheet(
    BuildContext context, {
    required String featureName,
  }) {
    return showPaywall(context, featureName: featureName);
  }
}

class _UpgradeSheet extends StatefulWidget {
  final String featureName;

  const _UpgradeSheet({required this.featureName});

  @override
  State<_UpgradeSheet> createState() => _UpgradeSheetState();
}

class _UpgradeSheetState extends State<_UpgradeSheet> {
  int _selectedPlanIndex = 1; // 0 = Monthly, 1 = Yearly (Best Value)
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
        border: Border.all(
          color: const Color(0xFF2C2C2E),
          width: 1,
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 16.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top drag handle
              Center(
                child: Container(
                  width: 44.w,
                  height: 4.5.h,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
              ),
              SizedBox(height: 20.h),

              // Crown Badge
              Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0A84FF), Color(0xFF0066CC)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20.r),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0A84FF).withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.sparkles,
                        color: Colors.white,
                        size: 16.sp,
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        'KATO PRO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 16.h),

              // Headline
              Text(
                'Unlock ${widget.featureName}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22.sp,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Nunito',
                ),
              ),
              SizedBox(height: 8.h),
              Text(
                'Never miss a deadline again with persistent alarm-style ringing, lock-screen wake up, and priority reminders.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13.5.sp,
                  height: 1.35,
                  fontFamily: 'Nunito',
                ),
              ),
              SizedBox(height: 24.h),

              // Feature Highlights List
              _buildFeatureItem(
                icon: CupertinoIcons.alarm_fill,
                title: 'Persistent Looping Alarms',
                subtitle:
                    'Alarms continuously ring until you manually snooze or dismiss them.',
                color: const Color(0xFF0A84FF),
              ),
              _buildFeatureItem(
                icon: CupertinoIcons.shield_lefthalf_fill,
                title: 'Lock-Screen Wake & DND Override',
                subtitle:
                    'Full-screen wake up ensures you notice urgent exams and assignments.',
                color: const Color(0xFF64B5F6),
              ),
              _buildFeatureItem(
                icon: CupertinoIcons.clock_fill,
                title: 'Custom Snooze (+10 mins)',
                subtitle:
                    'Quick snooze right from the ringing screen or notification shade.',
                color: const Color(0xFF81C784),
              ),
              SizedBox(height: 20.h),

              // Plan Selector
              Row(
                children: [
                  Expanded(
                    child: _buildPlanCard(
                      index: 0,
                      title: 'Monthly',
                      price: '\$1.99',
                      subtitle: 'per month',
                      badge: null,
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: _buildPlanCard(
                      index: 1,
                      title: 'Yearly',
                      price: '\$14.99',
                      subtitle: '\$1.25/month',
                      badge: 'SAVE 37%',
                    ),
                  ),
                ],
              ),
              SizedBox(height: 24.h),

              // CTA Button
              ElevatedButton(
                onPressed: _isProcessing ? null : _handleSubscribe,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0A84FF),
                  foregroundColor: Colors.white,
                  elevation: 6,
                  shadowColor: const Color(0xFF0A84FF).withValues(alpha: 0.4),
                  padding: EdgeInsets.symmetric(vertical: 15.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                ),
                child: _isProcessing
                    ? SizedBox(
                        height: 20.h,
                        width: 20.h,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(CupertinoIcons.sparkles, size: 18.sp),
                          SizedBox(width: 8.w),
                          Text(
                            'Unlock Kato Pro',
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
              ),
              SizedBox(height: 12.h),

              // Free Fallback info
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  'Keep Standard Reminder for Now',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 13.sp,
                    fontFamily: 'Nunito',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 14.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(7.w),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Icon(icon, color: color, size: 18.sp),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Nunito',
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 12.sp,
                    height: 1.3,
                    fontFamily: 'Nunito',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard({
    required int index,
    required String title,
    required String price,
    required String subtitle,
    required String? badge,
  }) {
    final isSelected = _selectedPlanIndex == index;

    return GestureDetector(
      onTap: () => setState(() => _selectedPlanIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0A84FF).withValues(alpha: 0.12)
              : const Color(0xFF1E1E22),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isSelected ? const Color(0xFF0A84FF) : const Color(0xFF333336),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isSelected ? const Color(0xFF0A84FF) : Colors.white70,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A84FF),
                      borderRadius: BorderRadius.circular(6.r),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: 6.h),
            Text(
              price,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18.sp,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                color: Colors.white54,
                fontSize: 11.sp,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSubscribe() async {
    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(milliseconds: 600));
    await PremiumService.instance.setPremium(true);

    if (mounted) {
      setState(() => _isProcessing = false);
      showExpressiveSnack(
        context: context,
        message: 'Welcome to Kato Pro! Persistent Alarms unlocked.',
        icon: CupertinoIcons.sparkles,
      );
      Navigator.of(context).pop(true);
    }
  }
}
