import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../providers/pomodoro_provider.dart';
import '../services/ambient_sound_service.dart';
import '../services/pomodoro_engine.dart';
import '../theme/constants.dart';

// Backward-compatible alias for existing tests and call sites
export '../services/pomodoro_engine.dart' show PomodoroSessionType, PomodoroMode;

class PomodoroScreen extends ConsumerStatefulWidget {
  const PomodoroScreen({super.key});

  @override
  ConsumerState<PomodoroScreen> createState() => _PomodoroScreenState();
}

class _PomodoroScreenState extends ConsumerState<PomodoroScreen> {
  Color _getModeColor(PomodoroSessionType mode) {
    switch (mode) {
      case PomodoroSessionType.focus:
        return AppColors.accent; // Electric Blue #0A84FF
      case PomodoroSessionType.shortBreak:
        return const Color(0xFF30D158); // Emerald Teal
      case PomodoroSessionType.longBreak:
        return const Color(0xFF5E5CE6); // Indigo / Purple
    }
  }

  void _switchMode(PomodoroSessionType mode) {
    HapticFeedback.lightImpact();
    ref.read(pomodoroControllerProvider.notifier).switchMode(mode);
  }

  void _toggleTimer() {
    HapticFeedback.lightImpact();
    ref.read(pomodoroControllerProvider.notifier).toggle();
  }

  void _resetTimer() {
    HapticFeedback.lightImpact();
    ref.read(pomodoroControllerProvider.notifier).reset();
  }

  void _skipTimer() {
    HapticFeedback.lightImpact();
    ref.read(pomodoroControllerProvider.notifier).skip();
  }

  String _formatTime(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');
    return '$mStr:$sStr';
  }

  String _getModeTitle(PomodoroSessionType mode) {
    switch (mode) {
      case PomodoroSessionType.focus:
        return 'Focus';
      case PomodoroSessionType.shortBreak:
        return 'Short Break';
      case PomodoroSessionType.longBreak:
        return 'Long Break';
    }
  }

  void _showTapToEditSheet(
    BuildContext context,
    PomodoroSessionType mode,
    Duration currentDuration,
  ) {
    HapticFeedback.lightImpact();
    int selectedMinutes = currentDuration.inMinutes;
    if (selectedMinutes <= 0) selectedMinutes = 25;

    final presets = mode == PomodoroSessionType.focus
        ? const [10, 15, 25, 45, 60]
        : mode == PomodoroSessionType.shortBreak
            ? const [3, 5, 10]
            : const [15, 20, 30];

    final modeTitle = _getModeTitle(mode);
    final modeColor = _getModeColor(mode);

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
                        'Set $modeTitle Duration',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'Choose a quick preset or adjust minutes below.',
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 13.sp,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 20.h),
                      Text(
                        'QUICK PRESETS',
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
                                horizontal: 16.w,
                                vertical: 8.h,
                              ),
                              decoration: BoxDecoration(
                                color: isSel ? modeColor : const Color(0xFF2C2C2E),
                                borderRadius: BorderRadius.circular(12.r),
                              ),
                              child: Text(
                                '${mins}m',
                                style: TextStyle(
                                  color: isSel ? Colors.white : AppColors.mutedText,
                                  fontSize: 13.sp,
                                  fontWeight:
                                      isSel ? FontWeight.bold : FontWeight.w500,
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
                                icon: const Icon(CupertinoIcons.minus_circle,
                                    color: Colors.white70),
                                onPressed: selectedMinutes > 1
                                    ? () {
                                        HapticFeedback.lightImpact();
                                        setSheetState(() {
                                          selectedMinutes =
                                              (selectedMinutes - 1).clamp(1, 120);
                                        });
                                      }
                                    : null,
                              ),
                              IconButton(
                                icon: const Icon(CupertinoIcons.plus_circle,
                                    color: Colors.white70),
                                onPressed: selectedMinutes < 120
                                    ? () {
                                        HapticFeedback.lightImpact();
                                        setSheetState(() {
                                          selectedMinutes =
                                              (selectedMinutes + 1).clamp(1, 120);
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
                          activeTrackColor: modeColor,
                          inactiveTrackColor: const Color(0xFF2C2C2E),
                          thumbColor: Colors.white,
                          trackHeight: 4.h,
                        ),
                        child: Slider(
                          value: selectedMinutes.toDouble().clamp(1.0, 120.0),
                          min: 1.0,
                          max: 120.0,
                          divisions: 119,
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
                            backgroundColor: modeColor,
                            padding: EdgeInsets.symmetric(vertical: 14.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(pomodoroControllerProvider.notifier)
                                .setCustomDurationForCurrentMode(
                                  Duration(minutes: selectedMinutes),
                                );
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Apply Duration',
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

  void _showAmbientSoundSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    final controller = ref.read(pomodoroControllerProvider.notifier);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(pomodoroControllerProvider);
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
                        'Ambient Soundscape',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'Loops soothing audio during active focus sessions.',
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 13.sp,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 20.h),
                      ...AmbientSoundType.values.map((sound) {
                        final isSel = state.ambientSound == sound;
                        return InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            controller.setAmbientSound(sound);
                          },
                          borderRadius: BorderRadius.circular(12.r),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12.w,
                              vertical: 12.h,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  sound == AmbientSoundType.none
                                      ? Icons.volume_off_rounded
                                      : sound == AmbientSoundType.rain
                                          ? CupertinoIcons.cloud_rain_fill
                                          : sound == AmbientSoundType.lofi
                                              ? CupertinoIcons.music_note_2
                                              : sound == AmbientSoundType.brownNoise
                                                  ? CupertinoIcons.waveform
                                                  : Icons.coffee_rounded,
                                  color: isSel
                                      ? AppColors.accent
                                      : AppColors.mutedText,
                                  size: 20.sp,
                                ),
                                SizedBox(width: 14.w),
                                Expanded(
                                  child: Text(
                                    sound.displayName,
                                    style: TextStyle(
                                      color:
                                          isSel ? AppColors.accent : Colors.white,
                                      fontSize: 15.sp,
                                      fontWeight: isSel
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontFamily: 'Nunito',
                                    ),
                                  ),
                                ),
                                if (isSel)
                                  Icon(
                                    CupertinoIcons.checkmark_circle_fill,
                                    color: AppColors.accent,
                                    size: 20.sp,
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                      if (state.ambientSound != AmbientSoundType.none) ...[
                        SizedBox(height: 16.h),
                        Divider(
                          color: Colors.white.withValues(alpha: 0.05),
                          height: 1,
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Volume: ${(state.ambientVolume * 100).round()}%',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'Nunito',
                              ),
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
                            value: state.ambientVolume.clamp(0.0, 1.0),
                            min: 0.0,
                            max: 1.0,
                            onChanged: (val) {
                              controller.setAmbientVolume(val);
                            },
                          ),
                        ),
                      ],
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

  void _showReflectionSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    final textController = TextEditingController();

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
              padding: EdgeInsets.only(
                left: 20.w,
                right: 20.w,
                top: 16.h,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16.h,
              ),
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
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: const Color(0xFF30D158).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          CupertinoIcons.checkmark_alt,
                          color: Color(0xFF30D158),
                          size: 20,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Session Complete!',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                          Text(
                            'Great work staying focused.',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 12.sp,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: 20.h),
                  Text(
                    'What did you accomplish in this session?',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  SizedBox(height: 8.h),
                  TextField(
                    controller: textController,
                    autofocus: true,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.sp,
                      fontFamily: 'Nunito',
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g., Read chapter 4, solved 3 problems...',
                      hintStyle: TextStyle(
                        color: AppColors.mutedText.withValues(alpha: 0.6),
                        fontSize: 13.sp,
                        fontFamily: 'Nunito',
                      ),
                      filled: true,
                      fillColor: const Color(0xFF2C2C2E),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.r),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 12.h,
                      ),
                    ),
                  ),
                  SizedBox(height: 16.h),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            ref
                                .read(pomodoroControllerProvider.notifier)
                                .submitReflection('');
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Skip',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 14.sp,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            padding: EdgeInsets.symmetric(vertical: 12.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                          ),
                          onPressed: () {
                            ref
                                .read(pomodoroControllerProvider.notifier)
                                .submitReflection(textController.text.trim());
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Save Note',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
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
        );
      },
    );
  }

  Widget _buildTweakChip(String label, VoidCallback onTap, Color color) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(10.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(
            color: color.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11.sp,
            fontWeight: FontWeight.w700,
            fontFamily: 'Nunito',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pomodoroState = ref.watch(pomodoroControllerProvider);
    final controller = ref.read(pomodoroControllerProvider.notifier);
    final modeTitle = _getModeTitle(pomodoroState.sessionType);
    final activeColor = _getModeColor(pomodoroState.sessionType);

    ref.listen<PomodoroUiState>(pomodoroControllerProvider, (prev, next) {
      if (next.promptReflection && (prev == null || !prev.promptReflection)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showReflectionSheet(context);
          }
        });
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(21.w, 12.h, 21.w, 88.h),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 100.h).clamp(0.0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
              // Fixed Top Bar Header
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pomodoro Timer',
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 28.sp,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                    fontFamily: 'Nunito',
                  ),
                ),
              ),

              SizedBox(height: 8.h),

              // Strict Mode Violation Alert Banner
              if (pomodoroState.strictViolationOccurred) ...[
                Container(
                  margin: EdgeInsets.only(bottom: 12.h),
                  padding:
                      EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF453A).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: const Color(0xFFFF453A).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        CupertinoIcons.exclamationmark_triangle_fill,
                        color: const Color(0xFFFF453A),
                        size: 18.sp,
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Text(
                          'Strict Mode: App was exited during focus! Session paused.',
                          style: TextStyle(
                            color: const Color(0xFFFF453A),
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Nunito',
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            color: Color(0xFFFF453A), size: 16),
                        onPressed: () {
                          controller.dismissStrictViolation();
                        },
                      ),
                    ],
                  ),
                ),
              ],

              // Mode Selector Tabs
              Container(
                padding: EdgeInsets.all(3.w),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16.r),
                ),
                child: Row(
                  children: [
                    _buildModeTab(
                      'Focus',
                      PomodoroSessionType.focus,
                      activeColor: _getModeColor(PomodoroSessionType.focus),
                      isSelected:
                          pomodoroState.sessionType == PomodoroSessionType.focus,
                      onTap: () => _switchMode(PomodoroSessionType.focus),
                    ),
                    _buildModeTab(
                      'Short Break',
                      PomodoroSessionType.shortBreak,
                      activeColor: _getModeColor(PomodoroSessionType.shortBreak),
                      isSelected: pomodoroState.sessionType ==
                          PomodoroSessionType.shortBreak,
                      onTap: () => _switchMode(PomodoroSessionType.shortBreak),
                    ),
                    _buildModeTab(
                      'Long Break',
                      PomodoroSessionType.longBreak,
                      activeColor: _getModeColor(PomodoroSessionType.longBreak),
                      isSelected: pomodoroState.sessionType ==
                          PomodoroSessionType.longBreak,
                      onTap: () => _switchMode(PomodoroSessionType.longBreak),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 12.h),

              // Circular Countdown Timer & Quick Tweak Chips
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 220.w,
                      height: 220.w,
                      child: ValueListenableBuilder<double>(
                        valueListenable: controller.progressNotifier,
                        builder: (context, currentProgress, _) {
                          return CustomPaint(
                            painter: _PomodoroRingPainter(
                              progress: currentProgress,
                              color: activeColor,
                              backgroundColor: AppColors.element,
                              strokeWidth: 10.w,
                            ),
                          );
                        },
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 3.h,
                          ),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Text(
                            pomodoroState.flowModeEnabled
                                ? 'FLOW MODE'
                                : modeTitle.toUpperCase(),
                            style: TextStyle(
                              color: activeColor,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ),
                        SizedBox(height: 6.h),
                        GestureDetector(
                          onTap: !pomodoroState.isRunning
                              ? () {
                                  _showTapToEditSheet(
                                    context,
                                    pomodoroState.sessionType,
                                    Duration(
                                      seconds: pomodoroState.remainingSeconds,
                                    ),
                                  );
                                }
                              : null,
                          child: Column(
                            children: [
                              ValueListenableBuilder<int>(
                                valueListenable: controller.secondNotifier,
                                builder: (context, currentSec, _) {
                                  return Text(
                                    _formatTime(currentSec),
                                    style: TextStyle(
                                      color: AppColors.primaryText,
                                      fontSize: 44.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.0,
                                      fontFamily: 'Nunito',
                                    ),
                                  );
                                },
                              ),
                              if (!pomodoroState.isRunning) ...[
                                SizedBox(height: 2.h),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      color: AppColors.mutedText
                                          .withValues(alpha: 0.6),
                                      size: 11.sp,
                                    ),
                                    SizedBox(width: 4.w),
                                    Text(
                                      'tap to edit',
                                      style: TextStyle(
                                        color: AppColors.mutedText
                                            .withValues(alpha: 0.6),
                                        fontSize: 10.sp,
                                        fontFamily: 'Nunito',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          'Cycle ${pomodoroState.currentRound} of ${pomodoroState.settings.roundsBeforeLongBreak}',
                          style: TextStyle(
                            color: AppColors.mutedText,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w500,
                            fontFamily: 'Nunito',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // On-the-fly quick tweak buttons when paused/idle
              if (!pomodoroState.isRunning &&
                  !pomodoroState.flowModeEnabled) ...[
                SizedBox(height: 12.h),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8.w,
                  runSpacing: 6.h,
                  children: [
                    _buildTweakChip(
                      '-5m',
                      () => controller.adjustRemaining(
                        const Duration(minutes: -5),
                      ),
                      activeColor,
                    ),
                    _buildTweakChip(
                      '-1m',
                      () => controller.adjustRemaining(
                        const Duration(minutes: -1),
                      ),
                      activeColor,
                    ),
                    _buildTweakChip(
                      '+1m',
                      () => controller.adjustRemaining(
                        const Duration(minutes: 1),
                      ),
                      activeColor,
                    ),
                    _buildTweakChip(
                      '+5m',
                      () => controller.adjustRemaining(
                        const Duration(minutes: 5),
                      ),
                      activeColor,
                    ),
                  ],
                ),
              ],
                ],
              ),

              SizedBox(height: 12.h),

              // Timer Controls & Quick Pills
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Timer Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Reset Button
                  IconButton(
                    onPressed: _resetTimer,
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: AppColors.mutedText,
                      size: 28.sp,
                    ),
                    tooltip: 'Reset',
                  ),
                  SizedBox(width: 16.w),

                  // Play/Pause Main Button
                  GestureDetector(
                    onTap: _toggleTimer,
                    child: Container(
                      width: 68.w,
                      height: 68.w,
                      decoration: BoxDecoration(
                        color: activeColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        pomodoroState.isRunning
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 34.sp,
                      ),
                    ),
                  ),
                  SizedBox(width: 16.w),

                  // Skip Button
                  IconButton(
                    onPressed: _skipTimer,
                    icon: Icon(
                      Icons.skip_next_rounded,
                      color: AppColors.mutedText,
                      size: 28.sp,
                    ),
                    tooltip: 'Skip',
                  ),
                ],
              ),

              SizedBox(height: 14.h),

              // Ambient Sound & Flow Mode Quick Pills
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10.w,
                runSpacing: 8.h,
                children: [
                  // Ambient Sound Pill
                  GestureDetector(
                    onTap: () => _showAmbientSoundSheet(context),
                    child: Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20.r),
                        border: Border.all(
                          color: pomodoroState.ambientSound !=
                                  AmbientSoundType.none
                              ? activeColor.withValues(alpha: 0.4)
                              : Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.headphones,
                            color: pomodoroState.ambientSound !=
                                    AmbientSoundType.none
                                ? activeColor
                                : AppColors.mutedText,
                            size: 14.sp,
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            pomodoroState.ambientSound == AmbientSoundType.none
                                ? 'Soundscapes'
                                : pomodoroState.ambientSound.displayName,
                            style: TextStyle(
                              color: pomodoroState.ambientSound !=
                                      AmbientSoundType.none
                                  ? Colors.white
                                  : AppColors.mutedText,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Flow Mode Toggle Pill
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      controller.toggleFlowMode();
                    },
                    child: Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
                      decoration: BoxDecoration(
                        color: pomodoroState.flowModeEnabled
                            ? activeColor.withValues(alpha: 0.15)
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(20.r),
                        border: Border.all(
                          color: pomodoroState.flowModeEnabled
                              ? activeColor.withValues(alpha: 0.5)
                              : Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.stopwatch,
                            color: pomodoroState.flowModeEnabled
                                ? activeColor
                                : AppColors.mutedText,
                            size: 14.sp,
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            pomodoroState.flowModeEnabled
                                ? 'Flow Active'
                                : 'Flow Mode',
                            style: TextStyle(
                              color: pomodoroState.flowModeEnabled
                                  ? activeColor
                                  : AppColors.mutedText,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
                ],
              ),

              SizedBox(height: 12.h),

              // Daily Productivity Summary Pills
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 12.h,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16.r),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TODAY\'S SESSIONS',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              fontFamily: 'Nunito',
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            '${pomodoroState.completedSessionsToday}',
                            style: TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 20.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 12.h,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16.r),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL FOCUS',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              fontFamily: 'Nunito',
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            '${pomodoroState.totalFocusMinutesToday}m',
                            style: TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 20.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildModeTab(
    String label,
    PomodoroSessionType mode, {
    required Color activeColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(vertical: 10.h),
          decoration: BoxDecoration(
            color: isSelected ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(12.r),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : AppColors.mutedText,
              fontSize: 12.sp,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontFamily: 'Nunito',
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth circular ring painter supporting real-time sweep with subtle glow
class _PomodoroRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color backgroundColor;
  final double strokeWidth;

  _PomodoroRingPainter({
    required this.progress,
    required this.color,
    required this.backgroundColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Track
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, bgPaint);

    if (progress <= 0.0) return;

    final clampedProgress = progress.clamp(0.0, 1.0);
    final sweepAngle = 2 * math.pi * clampedProgress;
    const startAngle = -math.pi / 2;

    // Subtle glow blur behind active stroke
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 4.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      glowPaint,
    );

    // Active crisp stroke
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PomodoroRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}
