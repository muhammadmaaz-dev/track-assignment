import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:assignment_tracker/providers/billing_provider.dart';
import 'package:assignment_tracker/providers/pomodoro_provider.dart';
import 'package:assignment_tracker/services/appwrite.dart' as appwrite_cfg;
import 'package:assignment_tracker/services/kato_silent_user_service.dart';
import 'package:assignment_tracker/services/notification_helper.dart';
import 'package:assignment_tracker/theme/constants.dart';
import 'package:assignment_tracker/screens/marks_setting_screen.dart';
import 'package:assignment_tracker/screens/paywall_screen.dart';
import 'package:expressive_snack/expressive_snack.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingScreen extends ConsumerStatefulWidget {
  const SettingScreen({super.key});

  @override
  ConsumerState<SettingScreen> createState() => _SettingScreenState();
}

class _SettingScreenState extends ConsumerState<SettingScreen> {
  bool _notificationsEnabled = true;
  bool _persistentAlarmEnabled = true;
  int _snoozeDurationMinutes = 10;
  String _appVersion = '';
  bool _isPingingAppwrite = false;

  @override
  void initState() {
    super.initState();
    _loadNotificationSetting();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _appVersion = 'v${info.version}+${info.buildNumber}';
    });
  }

  Future<void> _loadNotificationSetting() async {
    final enabled = await NotificationHelper.areNotificationsEnabled();
    final persistentAlarmEnabled =
        await NotificationHelper.isPersistentAlarmEnabled();
    final snoozeMins = await NotificationHelper.getSnoozeDurationMinutes();
    final isAllowed = await AwesomeNotifications().isNotificationAllowed();
    if (!mounted) return;

    setState(() {
      _notificationsEnabled = enabled && isAllowed;
      _persistentAlarmEnabled = persistentAlarmEnabled;
      _snoozeDurationMinutes = snoozeMins;
    });
  }

  Future<void> _toggleNotifications(bool value) async {
    HapticFeedback.lightImpact();

    if (value) {
      // Trigger native notification permission dialog when user toggles on
      final granted =
          await NotificationHelper.requestNotificationPermissions(force: true);

      final isAllowed = await AwesomeNotifications().isNotificationAllowed();
      if (!isAllowed && !granted) {
        if (!mounted) return;
        setState(() {
          _notificationsEnabled = false;
        });
        await NotificationHelper.setNotificationsEnabled(false);
        if (!mounted) return;
        showExpressiveSnack(
          context: context,
          message: 'Notification permission is required to receive reminders.',
          icon: Icons.notifications_off_rounded,
        );
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _notificationsEnabled = value;
    });

    await NotificationHelper.setNotificationsEnabled(value);
  }

  Future<void> _togglePersistentAlarm(bool value) async {
    HapticFeedback.lightImpact();
    setState(() {
      _persistentAlarmEnabled = value;
    });
    await NotificationHelper.setPersistentAlarmEnabled(value);

    if (mounted) {
      showExpressiveSnack(
        context: context,
        message: value
            ? 'Alarm ringing style enabled for reminders.'
            : 'Simple notification alerts will be used for reminders.',
        icon: value ? Icons.alarm_on_rounded : Icons.notifications_none_rounded,
      );
    }
  }

  void _showSnoozeDurationPicker() {
    HapticFeedback.lightImpact();

    // Standard preset options: 5m, 10m, 15m, 30m, 45m, 1h (60m), 2h (120m), 3h (180m), 4h (240m)
    final options = [5, 10, 15, 30, 45, 60, 120, 180, 240];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            border: Border.all(
              color: const Color(0xFF2C2C2E),
              width: 1,
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40.w,
                      height: 4.h,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    'Snooze Duration',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18.sp,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    'Alarms will snooze for this duration before ringing again.',
                    style: TextStyle(
                      color: AppColors.mutedText,
                      fontSize: 13.sp,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  SizedBox(height: 16.h),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: 360.h),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: options.length,
                      separatorBuilder: (context, index) => Divider(
                        color: Colors.white.withValues(alpha: 0.05),
                        height: 1,
                      ),
                      itemBuilder: (context, index) {
                        final mins = options[index];
                        final isSelected = mins == _snoozeDurationMinutes;
                        final label =
                            NotificationHelper.formatSnoozeDuration(mins);

                        return InkWell(
                          onTap: () async {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _snoozeDurationMinutes = mins;
                            });
                            await NotificationHelper.setSnoozeDurationMinutes(mins);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (mounted) {
                              showExpressiveSnack(
                                context: this.context,
                                message: 'Snooze duration set to $label.',
                                icon: Icons.snooze_rounded,
                              );
                            }
                          },
                          borderRadius: BorderRadius.circular(12.r),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12.w,
                              vertical: 14.h,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.stopwatch,
                                  color: isSelected
                                      ? AppColors.accent
                                      : AppColors.mutedText,
                                  size: 18.sp,
                                ),
                                SizedBox(width: 14.w),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: isSelected
                                          ? AppColors.accent
                                          : Colors.white,
                                      fontSize: 15.sp,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontFamily: 'Nunito',
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    CupertinoIcons.checkmark_circle_fill,
                                    color: AppColors.accent,
                                    size: 20.sp,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showDurationPicker({
    required String title,
    required String subtitle,
    required int currentMinutes,
    required int min,
    required int max,
    required List<int> presets,
    required ValueChanged<int> onSelected,
  }) {
    HapticFeedback.lightImpact();
    int selectedMinutes = currentMinutes;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
                border: Border.all(
                  color: const Color(0xFF2C2C2E),
                  width: 1,
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40.w,
                          height: 4.h,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                        ),
                      ),
                      SizedBox(height: 16.h),
                      Text(
                        title,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 13.sp,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 20.h),
                      Text(
                        'PRESETS',
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Wrap(
                        spacing: 8.w,
                        runSpacing: 8.h,
                        children: presets.map((mins) {
                          final isSel = selectedMinutes == mins;
                          return InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              setSheetState(() {
                                selectedMinutes = mins;
                              });
                            },
                            borderRadius: BorderRadius.circular(12.r),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14.w,
                                vertical: 8.h,
                              ),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? AppColors.accent
                                    : const Color(0xFF2C2C2E),
                                borderRadius: BorderRadius.circular(12.r),
                              ),
                              child: Text(
                                '${mins}m',
                                style: TextStyle(
                                  color: isSel ? Colors.white : AppColors.mutedText,
                                  fontSize: 13.sp,
                                  fontWeight: isSel
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  fontFamily: 'Nunito',
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      SizedBox(height: 24.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Duration: $selectedMinutes min',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(CupertinoIcons.minus_circle, color: Colors.white70),
                                onPressed: selectedMinutes > min
                                    ? () {
                                        HapticFeedback.lightImpact();
                                        setSheetState(() {
                                          selectedMinutes = (selectedMinutes - 1).clamp(min, max);
                                        });
                                      }
                                    : null,
                              ),
                              IconButton(
                                icon: const Icon(CupertinoIcons.plus_circle, color: Colors.white70),
                                onPressed: selectedMinutes < max
                                    ? () {
                                        HapticFeedback.lightImpact();
                                        setSheetState(() {
                                          selectedMinutes = (selectedMinutes + 1).clamp(min, max);
                                        });
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: AppColors.accent,
                          inactiveTrackColor: const Color(0xFF2C2C2E),
                          thumbColor: Colors.white,
                          trackHeight: 4.h,
                        ),
                        child: Slider(
                          value: selectedMinutes.toDouble().clamp(min.toDouble(), max.toDouble()),
                          min: min.toDouble(),
                          max: max.toDouble(),
                          divisions: max - min,
                          onChanged: (val) {
                            setSheetState(() {
                              selectedMinutes = val.round();
                            });
                          },
                        ),
                      ),
                      SizedBox(height: 16.h),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            padding: EdgeInsets.symmetric(vertical: 14.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            onSelected(selectedMinutes);
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Save Duration',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStepper({
    required String label,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    VoidCallback? onTapLabel,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onMinus();
          },
          borderRadius: BorderRadius.circular(8.r),
          child: Container(
            width: 28.w,
            height: 28.w,
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C2E),
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: const Icon(CupertinoIcons.minus, color: Colors.white, size: 14),
          ),
        ),
        SizedBox(width: 8.w),
        GestureDetector(
          onTap: onTapLabel,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8.r),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                fontFamily: 'Nunito',
              ),
            ),
          ),
        ),
        SizedBox(width: 8.w),
        InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onPlus();
          },
          borderRadius: BorderRadius.circular(8.r),
          child: Container(
            width: 28.w,
            height: 28.w,
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C2E),
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: const Icon(CupertinoIcons.plus, color: Colors.white, size: 14),
          ),
        ),
      ],
    );
  }

  Future<void> _launchURL(String urlString) async {
    final Uri uri = Uri.parse(urlString);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Could not open browser for $urlString',
          icon: Icons.open_in_browser_rounded,
        );
      }
    } catch (e) {
      if (mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Could not launch link',
          icon: Icons.link_off_rounded,
        );
      }
    }
  }

  Future<void> _pingAppwrite() async {
    if (_isPingingAppwrite) return;
    HapticFeedback.lightImpact();
    setState(() => _isPingingAppwrite = true);
    try {
      await appwrite_cfg.client.ping();
      await KatoSilentUserService.instance.registerKatoUserSilently(
        appwrite_cfg.databases,
      );
      if (!mounted) return;
      final syncErr = KatoSilentUserService.instance.lastError;
      if (syncErr != null) {
        showExpressiveSnack(
          context: context,
          message: 'Ping OK, but DB error: $syncErr',
          icon: Icons.warning_amber_rounded,
        );
      } else {
        showExpressiveSnack(
          context: context,
          message: 'Appwrite connected & user synced!',
          icon: CupertinoIcons.checkmark_seal_fill,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showExpressiveSnack(
        context: context,
        message: 'Appwrite ping failed: $e',
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) {
        setState(() => _isPingingAppwrite = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pomodoroState = ref.watch(pomodoroControllerProvider);
    final pomodoroController = ref.read(pomodoroControllerProvider.notifier);
    final pomodoroSettings = pomodoroState.settings;
    final billingState = ref.watch(billingProvider);

    ref.listen<BillingState>(billingProvider, (prev, next) {
      if (!mounted) return;
      if (next.statusMessage != null &&
          next.statusMessage != prev?.statusMessage) {
        final msg = next.statusMessage!;
        ref.read(billingProvider.notifier).clearMessages();
        showExpressiveSnack(
          context: context,
          message: msg,
          icon: next.isPro
              ? CupertinoIcons.checkmark_seal_fill
              : CupertinoIcons.info_circle_fill,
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 21.w, vertical: 14.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (Navigator.canPop(context)) ...[
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 8.h,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 15.sp,
                        ),
                        SizedBox(width: 6.w),
                        Text(
                          'Back',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Nunito',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              SizedBox(height: 14.h),
              // Header
              Text(
                'Settings',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 30.sp,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 7.h),
              Text(
                'Personalizing your digital workspace.',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w400,
                ),
              ),
              SizedBox(height: 20.h),

              // Kato Pro Upgrade / Status Banner
              _buildProBanner(context, ref.watch(proStatusProvider)),

              // Preferences Container
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(21.r),
                ),
                child: Column(
                  children: [
                    _buildSettingsRow(
                      icon: Icons.notifications_none,
                      title: 'Notifications',
                      trailing: CupertinoSwitch(
                        value: _notificationsEnabled,
                        onChanged: _toggleNotifications,
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.element,
                        thumbColor: Colors.white,
                      ),
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.alarm_fill,
                      iconBgColor: AppColors.accent,
                      iconColor: Colors.white,
                      title: 'Alarm Ringing Style',
                      subtitle: _persistentAlarmEnabled
                          ? 'Full-screen looping alarm with chime & snooze'
                          : 'Simple notification banner alert only',
                      trailing: CupertinoSwitch(
                        value: _persistentAlarmEnabled,
                        onChanged: _togglePersistentAlarm,
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.element,
                        thumbColor: Colors.white,
                      ),
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.stopwatch,
                      iconBgColor: AppColors.accent,
                      iconColor: Colors.white,
                      title: 'Snooze Duration',
                      subtitle: 'Set how long alarms snooze for',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10.w,
                              vertical: 4.h,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10.r),
                              border: Border.all(
                                color: AppColors.accent.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              NotificationHelper.formatSnoozeDuration(
                                _snoozeDurationMinutes,
                              ),
                              style: TextStyle(
                                color: AppColors.accent,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Nunito',
                              ),
                            ),
                          ),
                          SizedBox(width: 6.w),
                          Icon(
                            Icons.chevron_right,
                            color: AppColors.mutedText.withValues(alpha: 0.5),
                            size: 18.sp,
                          ),
                        ],
                      ),
                      onTap: _showSnoozeDurationPicker,
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: Icons.my_library_books_outlined,
                      iconBgColor: Colors.white,
                      iconColor: Colors.white,
                      title: 'Set Marks',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.arrow_forward_ios,
                            color: AppColors.mutedText,
                          ),
                        ],
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const MarksSettingScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32.h),

              // Pomodoro Preferences Section
              Text(
                'POMODORO PREFERENCES',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  fontFamily: 'Nunito',
                ),
              ),
              SizedBox(height: 12.h),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Column(
                  children: [
                    _buildSettingsRow(
                      icon: CupertinoIcons.timer,
                      iconColor: AppColors.accent,
                      title: 'Focus Duration',
                      subtitle: 'Length of active focus session',
                      trailing: _buildStepper(
                        label: '${pomodoroSettings.focusDurationMinutes} min',
                        onMinus: () {
                          if (pomodoroSettings.focusDurationMinutes > 1) {
                            final next = (pomodoroSettings.focusDurationMinutes -
                                    (pomodoroSettings.focusDurationMinutes > 5 ? 5 : 1))
                                .clamp(1, 120);
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(focusDurationMinutes: next),
                            );
                          }
                        },
                        onPlus: () {
                          final next = (pomodoroSettings.focusDurationMinutes + 5)
                              .clamp(1, 120);
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(focusDurationMinutes: next),
                          );
                        },
                        onTapLabel: () {
                          _showDurationPicker(
                            title: 'Focus Duration',
                            subtitle: 'Select length of active focus session',
                            currentMinutes: pomodoroSettings.focusDurationMinutes,
                            min: 1,
                            max: 120,
                            presets: const [10, 15, 25, 45, 60],
                            onSelected: (mins) {
                              pomodoroController.updateSettings(
                                pomodoroSettings.copyWith(focusDurationMinutes: mins),
                              );
                            },
                          );
                        },
                      ),
                      onTap: () {
                        _showDurationPicker(
                          title: 'Focus Duration',
                          subtitle: 'Select length of active focus session',
                          currentMinutes: pomodoroSettings.focusDurationMinutes,
                          min: 1,
                          max: 120,
                          presets: const [10, 15, 25, 45, 60],
                          onSelected: (mins) {
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(focusDurationMinutes: mins),
                            );
                          },
                        );
                      },
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.pause_fill,
                      iconColor: const Color(0xFF30D158),
                      title: 'Short Break',
                      subtitle: 'Rest period between focus sessions',
                      trailing: _buildStepper(
                        label: '${pomodoroSettings.shortBreakDurationMinutes} min',
                        onMinus: () {
                          if (pomodoroSettings.shortBreakDurationMinutes > 1) {
                            final next = (pomodoroSettings.shortBreakDurationMinutes - 1)
                                .clamp(1, 30);
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(shortBreakDurationMinutes: next),
                            );
                          }
                        },
                        onPlus: () {
                          final next = (pomodoroSettings.shortBreakDurationMinutes + 1)
                              .clamp(1, 30);
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(shortBreakDurationMinutes: next),
                          );
                        },
                        onTapLabel: () {
                          _showDurationPicker(
                            title: 'Short Break Duration',
                            subtitle: 'Select short break duration',
                            currentMinutes:
                                pomodoroSettings.shortBreakDurationMinutes,
                            min: 1,
                            max: 30,
                            presets: const [3, 5, 10],
                            onSelected: (mins) {
                              pomodoroController.updateSettings(
                                pomodoroSettings.copyWith(shortBreakDurationMinutes: mins),
                              );
                            },
                          );
                        },
                      ),
                      onTap: () {
                        _showDurationPicker(
                          title: 'Short Break Duration',
                          subtitle: 'Select short break duration',
                          currentMinutes: pomodoroSettings.shortBreakDurationMinutes,
                          min: 1,
                          max: 30,
                          presets: const [3, 5, 10],
                          onSelected: (mins) {
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(shortBreakDurationMinutes: mins),
                            );
                          },
                        );
                      },
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.hourglass,
                      iconColor: const Color(0xFF5E5CE6),
                      title: 'Long Break',
                      subtitle: 'Extended rest after completed cycles',
                      trailing: _buildStepper(
                        label: '${pomodoroSettings.longBreakDurationMinutes} min',
                        onMinus: () {
                          if (pomodoroSettings.longBreakDurationMinutes > 5) {
                            final next = (pomodoroSettings.longBreakDurationMinutes - 5)
                                .clamp(5, 60);
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(longBreakDurationMinutes: next),
                            );
                          }
                        },
                        onPlus: () {
                          final next = (pomodoroSettings.longBreakDurationMinutes + 5)
                              .clamp(5, 60);
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(longBreakDurationMinutes: next),
                          );
                        },
                        onTapLabel: () {
                          _showDurationPicker(
                            title: 'Long Break Duration',
                            subtitle: 'Select long break duration',
                            currentMinutes:
                                pomodoroSettings.longBreakDurationMinutes,
                            min: 5,
                            max: 60,
                            presets: const [15, 20, 30],
                            onSelected: (mins) {
                              pomodoroController.updateSettings(
                                pomodoroSettings.copyWith(longBreakDurationMinutes: mins),
                              );
                            },
                          );
                        },
                      ),
                      onTap: () {
                        _showDurationPicker(
                          title: 'Long Break Duration',
                          subtitle: 'Select long break duration',
                          currentMinutes: pomodoroSettings.longBreakDurationMinutes,
                          min: 5,
                          max: 60,
                          presets: const [15, 20, 30],
                          onSelected: (mins) {
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(longBreakDurationMinutes: mins),
                            );
                          },
                        );
                      },
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.repeat,
                      iconColor: AppColors.accent,
                      title: 'Cycles Before Long Break',
                      subtitle: 'Sessions before an extended break',
                      trailing: _buildStepper(
                        label: '${pomodoroSettings.roundsBeforeLongBreak} cycles',
                        onMinus: () {
                          if (pomodoroSettings.roundsBeforeLongBreak > 2) {
                            final next = (pomodoroSettings.roundsBeforeLongBreak - 1)
                                .clamp(2, 8);
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(roundsBeforeLongBreak: next),
                            );
                          }
                        },
                        onPlus: () {
                          if (pomodoroSettings.roundsBeforeLongBreak < 8) {
                            final next = (pomodoroSettings.roundsBeforeLongBreak + 1)
                                .clamp(2, 8);
                            pomodoroController.updateSettings(
                              pomodoroSettings.copyWith(roundsBeforeLongBreak: next),
                            );
                          }
                        },
                      ),
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.sun_max_fill,
                      iconColor: AppColors.accent,
                      title: 'Keep Screen Awake',
                      subtitle: 'Prevent screen timeout during timer',
                      trailing: CupertinoSwitch(
                        value: pomodoroSettings.keepScreenAwake,
                        onChanged: (val) {
                          HapticFeedback.lightImpact();
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(keepScreenAwake: val),
                          );
                        },
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.element,
                        thumbColor: Colors.white,
                      ),
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.volume_up,
                      iconColor: AppColors.accent,
                      title: 'Session Chime',
                      subtitle: 'Play sound alert when session ends',
                      trailing: CupertinoSwitch(
                        value: pomodoroSettings.soundEnabled,
                        onChanged: (val) {
                          HapticFeedback.lightImpact();
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(soundEnabled: val),
                          );
                        },
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.element,
                        thumbColor: Colors.white,
                      ),
                    ),

                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),

                    _buildSettingsRow(
                      icon: CupertinoIcons.shield_fill,
                      iconColor: AppColors.accent,
                      title: 'Strict Focus Mode',
                      subtitle: 'Alerts if you leave app during focus',
                      trailing: CupertinoSwitch(
                        value: pomodoroSettings.strictMode,
                        onChanged: (val) {
                          HapticFeedback.lightImpact();
                          pomodoroController.updateSettings(
                            pomodoroSettings.copyWith(strictMode: val),
                          );
                        },
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.element,
                        thumbColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32.h),

              // Information Section
              Text(
                'INFORMATION',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              SizedBox(height: 12.h),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Column(
                  children: [
                    _buildSettingsRow(
                      icon: CupertinoIcons.arrow_counterclockwise,
                      iconColor: AppColors.accent,
                      title: 'Restore Purchases',
                      subtitle: 'Restore your Kato Pro lifetime purchase',
                      trailing: billingState.isRestoring
                          ? SizedBox(
                              width: 18.w,
                              height: 18.w,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.accent,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.chevron_right,
                              color: AppColors.mutedText.withValues(alpha: 0.5),
                              size: 20.sp,
                            ),
                      onTap: billingState.isRestoring
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(billingProvider.notifier)
                                  .restorePurchases();
                            },
                    ),
                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),
                    _buildSettingsRow(
                      icon: Icons.info_outline,
                      title: 'About',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _appVersion.isEmpty ? '…' : _appVersion,
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 14.sp,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          Icon(
                            Icons.chevron_right,
                            color: AppColors.mutedText.withValues(alpha: 0.5),
                            size: 20.sp,
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),
                    _buildSettingsRow(
                      icon: Icons.shield_outlined,
                      title: 'Privacy Policy',
                      trailing: Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText.withValues(alpha: 0.5),
                        size: 20.sp,
                      ),
                      onTap: () => _launchURL(
                        'https://www.xevonlabs.dev/products/kato/privacy',
                      ),
                    ),
                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),
                    _buildSettingsRow(
                      icon: Icons.article_outlined,
                      title: 'Terms of Service',
                      trailing: Icon(
                        Icons.chevron_right,
                        color: AppColors.mutedText.withValues(alpha: 0.5),
                        size: 20.sp,
                      ),
                      onTap: () => _launchURL(
                        'https://www.xevonlabs.dev/products/kato/terms',
                      ),
                    ),
                    Divider(
                      color: Colors.white.withValues(alpha: 0.05),
                      height: 1,
                    ),
                    _buildSettingsRow(
                      icon: CupertinoIcons.cloud_fill,
                      iconColor: AppColors.accent,
                      title: 'Verify Appwrite Connection',
                      subtitle: 'Ping ${appwrite_cfg.appwriteProjectName} backend',
                      trailing: _isPingingAppwrite
                          ? SizedBox(
                              width: 18.w,
                              height: 18.w,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.accent,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.chevron_right,
                              color: AppColors.mutedText.withValues(alpha: 0.5),
                              size: 20.sp,
                            ),
                      onTap: _isPingingAppwrite ? null : _pingAppwrite,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 100.h), // Spacing for bottom nav bar
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProBanner(BuildContext context, bool isPremium) {
    if (isPremium) {
      return Container(
        margin: EdgeInsets.only(bottom: 24.h),
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: const Color(0xFF161618),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: const Color(0xFF30D158).withValues(alpha: 0.35),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: const Color(0xFF30D158).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                CupertinoIcons.checkmark_seal_fill,
                color: const Color(0xFF30D158),
                size: 20.sp,
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kato Pro Member',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    'Lifetime Access Active • All Pro Features Unlocked',
                    style: TextStyle(
                      color: const Color(0xFF30D158),
                      fontSize: 11.5.sp,
                      fontFamily: 'Nunito',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        PaywallScreen.show(context);
      },
      child: Container(
        margin: EdgeInsets.only(bottom: 24.h),
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF0A84FF).withValues(alpha: 0.2),
              const Color(0xFF161618),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: const Color(0xFF0A84FF).withValues(alpha: 0.4),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0A84FF).withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Mini App Icon with Pro border
            Container(
              width: 44.w,
              height: 44.w,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(
                  color: const Color(0xFF0A84FF).withValues(alpha: 0.6),
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11.r),
                child: Image.asset(
                  'assets/images/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    CupertinoIcons.sparkles,
                    color: const Color(0xFF0A84FF),
                    size: 22.sp,
                  ),
                ),
              ),
            ),
            SizedBox(width: 12.w),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6.w,
                    children: [
                      Text(
                        'Kato Pro',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A84FF),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          'ONE-TIME',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    'Lifetime access • Alarms, subfolders & more',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.mutedText,
                      fontSize: 11.5.sp,
                      fontFamily: 'Nunito',
                    ),
                  ),
                ],
              ),
            ),

            // Upgrade Button
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0A84FF), Color(0xFF0066FF)],
                ),
                borderRadius: BorderRadius.circular(14.r),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0A84FF).withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                'Upgrade',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Nunito',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsRow({
    required IconData icon,
    required String title,
    String? subtitle,
    required Widget trailing,
    Color? iconBgColor,
    Color? iconColor,
    Color? titleColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12.0.w, vertical: 16.0.h),
        child: Row(
          children: [
            // Icon
            Icon(icon, color: iconColor ?? AppColors.primaryText, size: 18.7.w),
            SizedBox(width: 16.w),
            // Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: titleColor ?? AppColors.primaryText,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    SizedBox(height: 4.h),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.mutedText,
                        fontSize: 12.sp,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Trailing widget
            trailing,
          ],
        ),
      ),
    );
  }
}
