import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../models/task_model.dart';
import '../services/alarm_audio_service.dart';
import '../services/db_helper.dart';
import '../services/notification_helper.dart';
import '../theme/constants.dart';
import 'package:expressive_snack/expressive_snack.dart';

/// Full-screen persistent alarm ringing interface.
///
/// Matches Kato's pitch-black and card aesthetic. Displays real-time digital clock,
/// breathing pulse halo animation, task details, and accessible Snooze / Complete actions.
class RingingScreen extends StatefulWidget {
  final Task task;
  final String? reminderContext;
  final int? snoozeMinutes;

  const RingingScreen({
    super.key,
    required this.task,
    this.reminderContext,
    this.snoozeMinutes,
  });

  @override
  State<RingingScreen> createState() => _RingingScreenState();
}

class _RingingScreenState extends State<RingingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  Timer? _clockTimer;
  DateTime _currentTime = DateTime.now();
  bool _isActionTaken = false;
  int _snoozeMinutes = 10;

  @override
  void initState() {
    super.initState();
    _snoozeMinutes = widget.snoozeMinutes ?? 10;
    _loadSnoozeDuration();

    // Start pulsing halo animation (looping 1.8s)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 1.6).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    _pulseOpacity = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    // Update real-time clock every second
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _currentTime = DateTime.now());
      }
    });

    // Ensure alarm sound is actively playing for this task
    if (!AlarmAudioService.instance.isRinging) {
      AlarmAudioService.instance.startAlarm(taskId: widget.task.id);
    }
  }

  Future<void> _loadSnoozeDuration() async {
    if (widget.snoozeMinutes == null) {
      final mins = await NotificationHelper.getSnoozeDurationMinutes();
      if (mounted) {
        setState(() {
          _snoozeMinutes = mins;
        });
      }
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pulseController.dispose();
    AlarmAudioService.instance.stopAlarm();
    super.dispose();
  }

  /// Safely closes the ringing screen and ensures alarm audio is silenced.
  void _safePop() {
    _clockTimer?.cancel();
    _pulseController.stop();
    AlarmAudioService.instance.stopAlarm();

    try {
      if (mounted) {
        Navigator.of(context).pop();
        return;
      }
    } catch (_) {}

    try {
      final nav = NotificationHelper.navigatorKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
        return;
      }
    } catch (_) {}
  }

  void _showFeedback(String message, IconData icon) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final navState = NotificationHelper.navigatorKey.currentState;
        final targetOverlay = navState?.overlay;
        final targetContext = NotificationHelper.navigatorKey.currentContext;

        if (targetOverlay != null || targetContext != null) {
          showExpressiveSnack(
            context: targetContext,
            overlay: targetOverlay,
            message: message,
            icon: icon,
          );
        }
      } catch (e) {
        debugPrint('RingingScreen feedback snack error: $e');
      }
    });
  }

  /// Snoozes the alarm by configured duration and dismisses the ringing screen.
  Future<void> _handleSnooze() async {
    if (_isActionTaken) return;
    _isActionTaken = true;

    // 1. Immediately silence audio and dismiss screen
    _safePop();

    // 2. Schedule snooze alarm in background with configured duration
    try {
      await NotificationHelper.snoozeTask(widget.task, minutes: _snoozeMinutes);
    } catch (e) {
      debugPrint('Error scheduling snooze: $e');
    }

    // 3. Show confirmation feedback on underlying screen
    final durationStr = NotificationHelper.formatSnoozeDuration(_snoozeMinutes);
    _showFeedback(
      'Snoozed for $durationStr: ${widget.task.title}',
      CupertinoIcons.stopwatch_fill,
    );
  }

  /// Marks task as completed, cancels reminders, and dismisses the ringing screen.
  Future<void> _handleComplete() async {
    if (_isActionTaken) return;
    _isActionTaken = true;

    // 1. Immediately silence audio and dismiss screen
    _safePop();

    // 2. Mark completed in DB and cancel pending reminders
    try {
      final completedTask = widget.task.copyWith(isCompleted: true);
      await DatabaseHelper.instance.updateTask(completedTask);
      await NotificationHelper.cancelTaskNotificationsById(widget.task.id);
    } catch (e) {
      debugPrint('Error marking task completed: $e');
    }

    // 3. Show confirmation feedback on underlying screen
    _showFeedback(
      'Marked as complete: ${widget.task.title}',
      CupertinoIcons.checkmark_seal_fill,
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeFormat = DateFormat('hh:mm');
    final periodFormat = DateFormat('a');
    final dateFormat = DateFormat('EEEE, MMMM d');

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          AlarmAudioService.instance.stopAlarm();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 20.w,
                        vertical: 16.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Top Tag: Kato Pro Alarm Active
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 6.h,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A84FF).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20.r),
                              border: Border.all(
                                color: const Color(0xFF0A84FF).withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  CupertinoIcons.alarm_fill,
                                  color: Color(0xFF0A84FF),
                                  size: 14,
                                ),
                                SizedBox(width: 6.w),
                                Text(
                                  'KATO ALARM RINGING',
                                  style: TextStyle(
                                    color: const Color(0xFF0A84FF),
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                    fontFamily: 'Nunito',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 16.h),

                          // Digital Clock (wrapped in FittedBox to never overflow)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  timeFormat.format(_currentTime),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 52.sp,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'Nunito',
                                    letterSpacing: -1,
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Text(
                                  periodFormat.format(_currentTime),
                                  style: TextStyle(
                                    color: const Color(0xFF0A84FF),
                                    fontSize: 20.sp,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Nunito',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            dateFormat.format(_currentTime),
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 14.sp,
                              fontFamily: 'Nunito',
                              fontWeight: FontWeight.w500,
                            ),
                          ),

                          const Spacer(flex: 1),

                          // Pulsing Ring Animation Visual Centerpiece
                          Center(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                AnimatedBuilder(
                                  animation: _pulseController,
                                  builder: (context, child) {
                                    return Transform.scale(
                                      scale: _pulseScale.value,
                                      child: Container(
                                        width: 130.w,
                                        height: 130.w,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFF0A84FF).withValues(
                                            alpha: _pulseOpacity.value,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                Container(
                                  width: 100.w,
                                  height: 100.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF1E1E22),
                                    border: Border.all(
                                      color: const Color(0xFF0A84FF),
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF0A84FF).withValues(alpha: 0.3),
                                        blurRadius: 30,
                                        spreadRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    CupertinoIcons.bell_fill,
                                    color: const Color(0xFF0A84FF),
                                    size: 44.sp,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const Spacer(flex: 1),

                          // Task Details Card
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(18.w),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(20.r),
                              border: Border.all(
                                color: const Color(0xFF2C2C2E),
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10.w,
                                        vertical: 4.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white12,
                                        borderRadius: BorderRadius.circular(8.r),
                                      ),
                                      child: Text(
                                        widget.task.type.toUpperCase(),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                    if (widget.task.isHighPriority) ...[
                                      SizedBox(width: 8.w),
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8.w,
                                          vertical: 4.h,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.redAccent.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(8.r),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              CupertinoIcons.exclamationmark_triangle_fill,
                                              color: Colors.redAccent,
                                              size: 11.sp,
                                            ),
                                            SizedBox(width: 4.w),
                                            Text(
                                              'HIGH PRIORITY',
                                              style: TextStyle(
                                                color: Colors.redAccent,
                                                fontSize: 10.sp,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                SizedBox(height: 10.h),

                                // Title
                                Text(
                                  widget.task.title,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 20.sp,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Nunito',
                                  ),
                                ),
                                SizedBox(height: 4.h),

                                // Due Info / Context
                                Row(
                                  children: [
                                    Icon(
                                      CupertinoIcons.clock,
                                      color: const Color(0xFF0A84FF),
                                      size: 14.sp,
                                    ),
                                    SizedBox(width: 6.w),
                                    Text(
                                      widget.reminderContext ??
                                          'Due: ${DateFormat('h:mm a, MMM d').format(widget.task.dueDate)}',
                                      style: TextStyle(
                                        color: const Color(0xFF0A84FF),
                                        fontSize: 13.sp,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),

                                if (widget.task.description != null &&
                                    widget.task.description!.trim().isNotEmpty) ...[
                                  SizedBox(height: 8.h),
                                  Text(
                                    widget.task.description!.trim(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.sp,
                                      fontFamily: 'Nunito',
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: 20.h),

                          // Controls Row: Snooze & Complete ONLY
                          Row(
                            children: [
                              // Snooze Button
                              Expanded(
                                child: SizedBox(
                                  height: 54.h,
                                  child: OutlinedButton(
                                    onPressed: _isActionTaken ? null : _handleSnooze,
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                        color: Color(0xFF0A84FF),
                                        width: 1.5,
                                      ),
                                      backgroundColor: const Color(0xFF1E1E22),
                                      foregroundColor: const Color(0xFF0A84FF),
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16.r),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          CupertinoIcons.stopwatch_fill,
                                          size: 18.sp,
                                          color: const Color(0xFF0A84FF),
                                        ),
                                        SizedBox(width: 6.w),
                                        Flexible(
                                          child: Text(
                                            'Snooze ${NotificationHelper.formatSnoozeDuration(_snoozeMinutes)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14.sp,
                                              fontWeight: FontWeight.w800,
                                              fontFamily: 'Nunito',
                                              color: const Color(0xFF0A84FF),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: 12.w),

                              // Complete Button
                              Expanded(
                                child: SizedBox(
                                  height: 54.h,
                                  child: ElevatedButton(
                                    onPressed: _isActionTaken ? null : _handleComplete,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0A84FF),
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.zero,
                                      elevation: 4,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16.r),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          CupertinoIcons.checkmark_seal_fill,
                                          size: 18.sp,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 6.w),
                                        Flexible(
                                          child: Text(
                                            'Complete',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 15.sp,
                                              fontWeight: FontWeight.w800,
                                              fontFamily: 'Nunito',
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
