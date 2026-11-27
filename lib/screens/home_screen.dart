import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/cupertino.dart';
import 'package:cupertino_modal_sheet/cupertino_modal_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/task_model.dart';
import '../providers/billing_provider.dart';
import '../providers/home_tasks_provider.dart';
import '../widgets/task_widgets.dart';
import '../services/ad_service.dart';
import '../services/db_helper.dart';
import '../services/app_update_and_review_service.dart';
import '../theme/constants.dart';
import 'new_task_sheet.dart';
import 'paywall_screen.dart';
import 'task_detail_screen.dart';
import 'setting_screen.dart';
import 'dart:async';
import 'package:expressive_snack/expressive_snack.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final DatabaseHelper _databaseHelper;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateAndReviewService.instance.initStartupPrompts();
      }
    });

    _databaseHelper = ref.read(homeDatabaseHelperProvider);
    ref.read(homeTasksControllerProvider.notifier).loadTasks();
    _databaseHelper.onDatabaseChanged.addListener(_onDbChanged);

    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (mounted) {
        ref
            .read(homeTasksControllerProvider.notifier)
            .refreshTaskBucketsForCurrentTime();
      }
    });
  }

  void _onDbChanged() {
    if (mounted) {
      ref.read(homeTasksControllerProvider.notifier).loadTasks();
    }
  }

  @override
  void dispose() {
    _databaseHelper.onDatabaseChanged.removeListener(_onDbChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _openNewTaskSheet() async {
    HapticFeedback.lightImpact();
    await AdService.instance.showInterstitialAd(
      respectCooldown: false,
      onComplete: () async {
        if (!mounted) return;
        final Task? newTask = await showCupertinoModalSheet<Task>(
          context: context,
          builder: (context) => const NewTaskSheet(),
        );

        if (newTask != null) {
          await ref.read(homeTasksControllerProvider.notifier).addTask(newTask);
        }
      },
    );
  }

  Future<bool> _confirmDelete(Task task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text(
            'Delete Task?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Remove "${task.title}"? You can undo this right after.',
            style: const TextStyle(color: Colors.grey),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () {
                HapticFeedback.heavyImpact();
                Navigator.pop(context, true);
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _deleteTaskWithUndo(Task task) async {
    await ref.read(homeTasksControllerProvider.notifier).deleteTask(task);
    if (mounted) {
      showExpressiveSnack(
        context: context,
        message: 'Task deleted',
        icon: Icons.delete_outline_rounded,
        actionLabel: 'Undo',
        onAction: () {
          DatabaseHelper.instance.restoreTasks([task]);
        },
      );
    }
  }

  Future<void> _completeTaskFromSwipe(Task task) async {
    HapticFeedback.mediumImpact();
    await ref
        .read(homeTasksControllerProvider.notifier)
        .markTaskCompleted(task.id);
  }

  Widget _swipeBackground({required bool isDelete, EdgeInsets? margin}) {
    return Container(
      margin: margin,
      padding: EdgeInsets.symmetric(horizontal: 24.w),
      decoration: BoxDecoration(
        color: isDelete ? Colors.red : Colors.green,
        borderRadius: BorderRadius.circular(20.r),
      ),
      alignment: isDelete ? Alignment.centerRight : Alignment.centerLeft,
      child: Icon(
        isDelete ? Icons.delete_outline : Icons.check_circle_outline,
        color: Colors.white,
        size: 26.sp,
      ),
    );
  }

  /// confirmDismiss handler. Right-to-left asks to delete (returns the dialog
  /// result; the actual delete + undo runs in onDismissed). Left-to-right
  /// toggles completion instantly and returns false so the widget stays in the
  /// tree — the list rebuild reflects the new state, avoiding the "dismissed
  /// widget still in tree" assertion.
  Future<bool> _onSwipe(DismissDirection direction, Task task) async {
    if (direction == DismissDirection.endToStart) {
      return _confirmDelete(task);
    } else {
      await _completeTaskFromSwipe(task);
      return false;
    }
  }

  void _showTaskActionSheet(BuildContext context, Task task) {
    showCupertinoModalPopup(
      context: context,
      builder: (BuildContext context) => CupertinoActionSheet(
        title: Text('Task Options'),
        message: Text(task.title),
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(context);
              final Task? updatedTask = await showCupertinoModalSheet<Task>(
                context: context,
                builder: (context) => NewTaskSheet(taskToEdit: task),
              );
              if (updatedTask != null) {
                await ref
                    .read(homeTasksControllerProvider.notifier)
                    .updateTask(updatedTask);
              }
            },
            child: Text('Edit'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(context);
              _deleteTaskWithUndo(task);
            },
            child: Text('Delete'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () {
            Navigator.pop(context);
          },
          child: Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(
      homeTasksControllerProvider.select((state) => state.isLoading),
    );
    final todaysFocusTasks = ref.watch(
      homeTasksControllerProvider.select((state) => state.todaysFocusTasks),
    );
    final upcomingTasks = ref.watch(
      homeTasksControllerProvider.select((state) => state.upcomingTasks),
    );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 20.4.w,
        title: Text(
          'Today\'s Focus',
          style: TextStyle(
            color: Colors.white,
            fontSize: 28.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
            fontFamily: 'Nunito',
          ),
        ),
        actions: [
          if (!ref.watch(proStatusProvider))
            Padding(
              padding: EdgeInsets.only(right: 10.w),
              child: GestureDetector(
                key: const Key('home_crown_button'),
                onTap: () {
                  HapticFeedback.lightImpact();
                  PaywallScreen.show(context);
                },
                child: Container(
                  padding: EdgeInsets.all(9.w),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF0A84FF).withValues(alpha: 0.24),
                        const Color(0xFF0066FF).withValues(alpha: 0.14),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF0A84FF).withValues(alpha: 0.6),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    color: const Color(0xFF0A84FF),
                    size: 19.sp,
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(right: 20.4.w),
            child: GestureDetector(
              key: const Key('home_settings_button'),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (context) => const SettingScreen(),
                  ),
                );
              },
              child: Container(
                padding: EdgeInsets.all(9.w),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 1,
                  ),
                ),
                child: Icon(
                  CupertinoIcons.gear_alt_fill,
                  color: Colors.white,
                  size: 19.sp,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: ref.watch(proStatusProvider) ? 88.h : 144.h,
        ),
        child: FloatingActionButton(
          onPressed: _openNewTaskSheet,
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, color: Colors.white),
        ),
      ),
      body: isLoading
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20.4.w, 8.h, 20.4.w, 88.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (todaysFocusTasks.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.h),
                        child: const EmptyState(
                          icon: Icons.check_circle_outline,
                          title: 'All caught up!',
                          subtitle: 'No tasks left for today.',
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: todaysFocusTasks.length,
                        itemBuilder: (context, index) {
                          final bool isTopTask = index == 0;
                          final Task originalTask = todaysFocusTasks[index];
                          final Task displayTask = originalTask.copyWith(
                            isHighPriority: isTopTask,
                          );

                          return Dismissible(
                            key: ValueKey(originalTask.id),
                            background: _swipeBackground(
                              isDelete: false,
                              margin: EdgeInsets.only(bottom: 13.6.h),
                            ),
                            secondaryBackground: _swipeBackground(
                              isDelete: true,
                              margin: EdgeInsets.only(bottom: 13.6.h),
                            ),
                            confirmDismiss: (direction) =>
                                _onSwipe(direction, originalTask),
                            onDismissed: (direction) {
                              if (direction == DismissDirection.endToStart) {
                                _deleteTaskWithUndo(originalTask);
                              }
                            },
                            child: GestureDetector(
                              onTap: () async {
                                final result = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        TaskDetailScreen(task: originalTask),
                                  ),
                                );

                                if (result == true) {
                                  await ref
                                      .read(homeTasksControllerProvider.notifier)
                                      .markTaskCompleted(originalTask.id);
                                }
                              },
                              onLongPress: () {
                                _showTaskActionSheet(context, originalTask);
                              },
                              child: TodaysFocusCard(task: displayTask),
                            ),
                          );
                        },
                      ),
                    SizedBox(height: 32.h),
                    Text(
                      'Upcoming',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24.sp,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    if (upcomingTasks.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 24.h),
                        child: const EmptyState(
                          icon: Icons.event_available_outlined,
                          title: 'Clear horizon.',
                          subtitle: 'No upcoming assignments scheduled.',
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: upcomingTasks.length,
                        separatorBuilder: (context, index) =>
                            Divider(color: Colors.grey.shade800, height: 1),
                        itemBuilder: (context, index) {
                          final Task originalTask = upcomingTasks[index];

                          return Dismissible(
                            key: ValueKey(originalTask.id),
                            background: _swipeBackground(isDelete: false),
                            secondaryBackground: _swipeBackground(
                              isDelete: true,
                            ),
                            confirmDismiss: (direction) =>
                                _onSwipe(direction, originalTask),
                            onDismissed: (direction) {
                              if (direction == DismissDirection.endToStart) {
                                _deleteTaskWithUndo(originalTask);
                              }
                            },
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () async {
                                final result = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        TaskDetailScreen(task: originalTask),
                                  ),
                                );

                                if (result == true) {
                                  await ref
                                      .read(homeTasksControllerProvider.notifier)
                                      .markTaskCompleted(originalTask.id);
                                }
                              },
                              onLongPress: () {
                                _showTaskActionSheet(context, originalTask);
                              },
                              child: UpcomingTaskTile(task: originalTask),
                            ),
                          );
                        },
                      ),
                    SizedBox(height: 80.h),
                  ],
                ),
              ),
    );
  }
}
