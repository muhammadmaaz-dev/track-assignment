import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/dock_models.dart';
import '../../theme/constants.dart';

class FileOptionsSheet {
  static void showFileActionMenu({
    required BuildContext context,
    required DockFile file,
    required List<DockFolder> folders,
    required VoidCallback onOpen,
    required Function(String newName) onRename,
    required Function(String? targetFolderId) onMove,
    required VoidCallback onDelete,
  }) {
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
            // Drag Handle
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

            // File Info Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: file.badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Icon(
                    file.badgeIcon,
                    color: file.badgeColor,
                    size: 24.sp,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Nunito',
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        '${file.formattedSize} • ${file.formattedDate}',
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
            ),
            SizedBox(height: 16.h),
            const Divider(color: Color(0xFF2C2C2E), height: 1),
            SizedBox(height: 8.h),

            // Action Items
            _buildActionTile(
              icon: CupertinoIcons.eye_fill,
              color: AppColors.accent,
              title: 'Open / Preview',
              onTap: () {
                Navigator.pop(ctx);
                onOpen();
              },
            ),
            _buildActionTile(
              icon: CupertinoIcons.folder_badge_plus,
              color: const Color(0xFF30D158),
              title: 'Move to Folder',
              onTap: () {
                Navigator.pop(ctx);
                _showMoveFolderSheet(context, file, folders, onMove);
              },
            ),
            _buildActionTile(
              icon: Icons.edit_rounded,
              color: const Color(0xFFFF9F0A),
              title: 'Rename File',
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(context, file, onRename);
              },
            ),
            _buildActionTile(
              icon: CupertinoIcons.share,
              color: const Color(0xFFBF5AF2),
              title: 'Share File',
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await SharePlus.instance.share(
                    ShareParams(
                      files: [XFile(file.localPath)],
                      text: file.name,
                    ),
                  );
                } catch (e) {
                  // ignore
                }
              },
            ),
            _buildActionTile(
              icon: CupertinoIcons.trash_fill,
              color: const Color(0xFFFF453A),
              title: 'Delete File',
              onTap: () {
                Navigator.pop(ctx);
                _showDeleteConfirmation(context, file, onDelete);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

  static Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 0),
      leading: Container(
        padding: EdgeInsets.all(8.w),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Icon(icon, color: color, size: 18.sp),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: AppColors.primaryText,
          fontSize: 14.sp,
          fontWeight: FontWeight.w600,
          fontFamily: 'Nunito',
        ),
      ),
      trailing: Icon(
        CupertinoIcons.chevron_right,
        color: AppColors.mutedText.withValues(alpha: 0.5),
        size: 14.sp,
      ),
      onTap: onTap,
    );
  }

  static void _showMoveFolderSheet(
    BuildContext context,
    DockFile file,
    List<DockFolder> folders,
    Function(String? targetFolderId) onMove,
  ) {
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
          crossAxisAlignment: CrossAxisAlignment.start,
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
            Text(
              'Move to Subject Folder',
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 17.sp,
                fontWeight: FontWeight.bold,
                fontFamily: 'Nunito',
              ),
            ),
            SizedBox(height: 12.h),

            // Option 1: Uncategorized / Root
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: const Color(0xFF222226),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  CupertinoIcons.tray_fill,
                  color: AppColors.mutedText,
                  size: 18.sp,
                ),
              ),
              title: Text(
                'Uncategorized (No Folder)',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 14.sp,
                  fontFamily: 'Nunito',
                ),
              ),
              trailing: file.folderId == null
                  ? Icon(Icons.check, color: AppColors.accent, size: 20.sp)
                  : null,
              onTap: () {
                Navigator.pop(ctx);
                onMove(null);
              },
            ),

            // Option 2: Folder list
            ...folders.map((f) {
              final parent = f.parentId != null
                  ? folders.where((p) => p.id == f.parentId).firstOrNull
                  : null;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: EdgeInsets.all(8.w),
                  decoration: BoxDecoration(
                    color: f.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Icon(f.iconData, color: f.color, size: 18.sp),
                ),
                title: Text(
                  f.name,
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 14.sp,
                    fontFamily: 'Nunito',
                  ),
                ),
                subtitle: parent != null
                    ? Text(
                        'Inside ${parent.name}',
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 11.sp,
                          fontFamily: 'Nunito',
                        ),
                      )
                    : null,
                trailing: file.folderId == f.id
                    ? Icon(Icons.check, color: f.color, size: 20.sp)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  onMove(f.id);
                },
              );
            }),
          ],
        ),
      ),
    ),
  );
}

  static void _showRenameDialog(
    BuildContext context,
    DockFile file,
    Function(String newName) onRename,
  ) {
    final controller = TextEditingController(text: file.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18.r)),
        title: Text(
          'Rename File',
          style: TextStyle(
            color: AppColors.primaryText,
            fontSize: 17.sp,
            fontWeight: FontWeight.bold,
            fontFamily: 'Nunito',
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(
            color: AppColors.primaryText,
            fontSize: 14.sp,
            fontFamily: 'Nunito',
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFF2C2C2E),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12.r),
              borderSide: BorderSide.none,
            ),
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
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                Navigator.pop(ctx);
                onRename(newName);
              }
            },
            child: Text(
              'Save',
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.bold,
                fontFamily: 'Nunito',
              ),
            ),
          ),
        ],
      ),
    );
  }

  static void _showDeleteConfirmation(
    BuildContext context,
    DockFile file,
    VoidCallback onDelete,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18.r)),
        title: Text(
          'Delete File?',
          style: TextStyle(
            color: AppColors.primaryText,
            fontSize: 17.sp,
            fontWeight: FontWeight.bold,
            fontFamily: 'Nunito',
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${file.name}"? This file will be removed from your device storage.',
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
              onDelete();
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
}
