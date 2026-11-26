import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../models/dock_models.dart';
import '../providers/billing_provider.dart';
import '../providers/dock_provider.dart';
import '../services/ad_service.dart';
import '../theme/constants.dart';
import '../widgets/dock/new_folder_sheet.dart';
import 'folder_detail_screen.dart';

class DockScreen extends StatelessWidget {
  final void Function(int tabIndex)? onSelectTab;

  const DockScreen({super.key, this.onSelectTab});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: _DockScreenContent(onSelectTab: onSelectTab),
    );
  }
}

class _DockScreenContent extends ConsumerStatefulWidget {
  final void Function(int tabIndex)? onSelectTab;

  const _DockScreenContent({this.onSelectTab});

  @override
  ConsumerState<_DockScreenContent> createState() => _DockScreenContentState();
}

class _DockScreenContentState extends ConsumerState<_DockScreenContent> {
  void _openCreateFolderSheet() {
    HapticFeedback.lightImpact();
    AdService.instance.showInterstitialAd(
      respectCooldown: false,
      onComplete: () {
        if (!mounted) return;
        NewFolderSheet.show(
          context,
          onSave: ({required name, code, required colorValue, required iconKey, parentId}) {
            ref.read(dockNotifierProvider.notifier).createFolder(
                  name: name,
                  code: code,
                  colorValue: colorValue,
                  iconKey: iconKey,
                );
          },
        );
      },
    );
  }

  void _showFolderOptions(BuildContext context, DockFolder folder) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Material(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            border: Border.all(color: const Color(0xFF2C2C2E)),
          ),
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 38.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3C),
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
            ),
            SizedBox(height: 14.h),
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: folder.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Icon(folder.iconData, color: folder.color, size: 22.sp),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Text(
                    folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Nunito',
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            const Divider(color: Color(0xFF2C2C2E), height: 1),
            SizedBox(height: 8.h),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: folder.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(Icons.edit_rounded, color: folder.color, size: 18.sp),
              ),
              title: Text(
                'Rename / Edit Folder',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                NewFolderSheet.show(
                  context,
                  existingFolder: folder,
                  onSave: ({required name, code, required colorValue, required iconKey, parentId}) {
                    ref.read(dockNotifierProvider.notifier).updateFolder(
                          folder.copyWith(
                            name: name,
                            code: code,
                            colorValue: colorValue,
                            iconKey: iconKey,
                          ),
                        );
                  },
                );
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF453A).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  CupertinoIcons.trash_fill,
                  color: const Color(0xFFFF453A),
                  size: 18.sp,
                ),
              ),
              title: Text(
                'Delete Folder',
                style: TextStyle(
                  color: const Color(0xFFFF453A),
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _showDeleteConfirmation(context, folder);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

  void _showDeleteConfirmation(BuildContext context, DockFolder folder) {
    final counts =
        ref.read(dockNotifierProvider).countAllDescendants(folder.id);
    String warningMessage;
    if (counts.subfolderCount > 0 && counts.fileCount > 0) {
      warningMessage =
          'This folder contains ${counts.subfolderCount} subfolder${counts.subfolderCount > 1 ? 's' : ''} and ${counts.fileCount} file${counts.fileCount > 1 ? 's' : ''}.\n\nDeleting it will permanently delete all nested subfolders and files. This action cannot be undone.';
    } else if (counts.subfolderCount > 0) {
      warningMessage =
          'This folder contains ${counts.subfolderCount} subfolder${counts.subfolderCount > 1 ? 's' : ''}.\n\nDeleting it will permanently delete all nested subfolders. This action cannot be undone.';
    } else if (counts.fileCount > 0) {
      warningMessage =
          'This folder contains ${counts.fileCount} file${counts.fileCount > 1 ? 's' : ''}.\n\nDeleting it will permanently delete all contained files. This action cannot be undone.';
    } else {
      warningMessage = 'Are you sure you want to delete this folder?';
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18.r)),
        title: Text(
          'Delete "${folder.name}"?',
          style: TextStyle(
            color: AppColors.primaryText,
            fontSize: 17.sp,
            fontWeight: FontWeight.bold,
            fontFamily: 'Nunito',
          ),
        ),
        content: Text(
          warningMessage,
          style: TextStyle(
            color: AppColors.mutedText,
            fontSize: 13.sp,
            fontFamily: 'Nunito',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: AppColors.mutedText,
                fontFamily: 'Nunito',
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(dockNotifierProvider.notifier).deleteFolder(
                    folder.id,
                    deleteContainedFiles: true,
                  );
            },
            child: Text(
              'Delete',
              style: TextStyle(
                color: const Color(0xFFFF453A),
                fontWeight: FontWeight.bold,
                fontFamily: 'Nunito',
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dockState = ref.watch(dockNotifierProvider);
    final folders = dockState.rootFolders;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Clean Minimal Header
                Padding(
                  padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 12.h),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Dock',
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 28.sp,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.5,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      if (folders.isNotEmpty)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E1E22),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(
                              color: const Color(0xFF2C2C2E),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            '${folders.length} ${folders.length == 1 ? 'folder' : 'folders'}',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Folder List / Grid or Clean Empty State
                Expanded(
                  child: folders.isEmpty
                      ? _buildEmptyState()
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 100.h),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12.w,
                            mainAxisSpacing: 12.h,
                            childAspectRatio: 1.15,
                          ),
                          itemCount: folders.length,
                          itemBuilder: (context, index) {
                            final folder = folders[index];
                            return _buildFolderCard(folder);
                          },
                        ),
                ),
              ],
            ),
          ),

          // Clean Floating Action Button (Create Folder)
          Positioned(
            right: 20.w,
            bottom: ref.watch(proStatusProvider) ? 90.h : 146.h,
            child: GestureDetector(
              onTap: _openCreateFolderSheet,
              child: Container(
                width: 56.w,
                height: 56.h,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.45),
                      blurRadius: 18,
                      spreadRadius: 2,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 30.sp,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(22.w),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF242428),
                width: 1,
              ),
            ),
            child: Icon(
              CupertinoIcons.folder_badge_plus,
              color: AppColors.mutedText.withValues(alpha: 0.5),
              size: 44.sp,
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            'No folders yet',
            style: TextStyle(
              color: AppColors.primaryText,
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              fontFamily: 'Nunito',
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'Tap the + button to create a folder',
            style: TextStyle(
              color: AppColors.mutedText,
              fontSize: 13.sp,
              fontFamily: 'Nunito',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFolderCard(DockFolder folder) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FolderDetailScreen(
              folderId: folder.id,
              onSelectTab: widget.onSelectTab,
            ),
          ),
        );
      },
      onLongPress: () => _showFolderOptions(context, folder),
      child: Container(
        padding: EdgeInsets.all(14.w),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(
            color: const Color(0xFF242428),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: folder.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Icon(
                    folder.iconData,
                    color: folder.color,
                    size: 22.sp,
                  ),
                ),
                GestureDetector(
                  onTap: () => _showFolderOptions(context, folder),
                  child: Icon(
                    Icons.more_vert_rounded,
                    color: AppColors.mutedText,
                    size: 18.sp,
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Nunito',
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  '${folder.itemCount} ${folder.itemCount == 1 ? 'item' : 'items'}',
                  style: TextStyle(
                    color: AppColors.mutedText,
                    fontSize: 11.sp,
                    fontFamily: 'Nunito',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
