import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:expressive_snack/expressive_snack.dart';
import '../models/dock_models.dart';
import '../providers/billing_provider.dart';
import '../providers/dock_provider.dart';
import '../services/ad_service.dart';
import '../theme/constants.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/dock/camera_preview_sheet.dart';
import '../widgets/dock/dock_file_preview_card.dart';
import '../widgets/dock/file_options_sheet.dart';
import '../widgets/dock/new_folder_sheet.dart';
import 'image_viewer_screen.dart';

class FolderDetailScreen extends ConsumerStatefulWidget {
  final String folderId;
  final void Function(int tabIndex)? onSelectTab;

  const FolderDetailScreen({
    super.key,
    required this.folderId,
    this.onSelectTab,
  });

  @override
  ConsumerState<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FolderDetailScreenState extends ConsumerState<FolderDetailScreen> {
  void _openFile(DockFile file) async {
    HapticFeedback.lightImpact();
    final ext = file.fileExtension.toLowerCase();
    final isImage = file.fileType == DockFileType.image ||
        ext == '.jpg' ||
        ext == '.jpeg' ||
        ext == '.png' ||
        ext == '.webp' ||
        ext == '.gif' ||
        ext == '.bmp';

    if (isImage) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(file: file),
        ),
      );
      return;
    }

    try {
      final result = await OpenFilex.open(file.localPath);
      if (result.type != ResultType.done && mounted) {
        showExpressiveSnack(
          context: context,
          message: 'No external app found for this file.',
          icon: Icons.open_in_new_off_rounded,
          actionLabel: 'Share',
          onAction: () {
            SharePlus.instance.share(
              ShareParams(
                files: [XFile(file.localPath)],
                text: file.name,
              ),
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Could not open file: $e',
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  void _showAddMenu(DockFolder folder, List<DockFolder> allFolders) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Material(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            border: Border.all(color: const Color(0xFF2C2C2E)),
          ),
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
          child: SingleChildScrollView(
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
            SizedBox(height: 16.h),
            Text(
              'Add to "${folder.name}"',
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 17.sp,
                fontWeight: FontWeight.bold,
                fontFamily: 'Nunito',
              ),
            ),
            SizedBox(height: 14.h),

            // Option 1: New Subfolder
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: folder.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.create_new_folder_rounded,
                  color: folder.color,
                  size: 20.sp,
                ),
              ),
              title: Text(
                'New Subfolder',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              subtitle: Text(
                'Create a nested folder inside ${folder.name}',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                AdService.instance.showInterstitialAd(
                  respectCooldown: false,
                  onComplete: () {
                    if (!mounted) return;
                    NewFolderSheet.show(
                      context,
                      parentId: folder.id,
                      onSave: ({
                        required name,
                        code,
                        required colorValue,
                        required iconKey,
                        parentId,
                      }) {
                        ref.read(dockNotifierProvider.notifier).createFolder(
                              name: name,
                              code: code,
                              colorValue: colorValue,
                              iconKey: iconKey,
                              parentId: folder.id,
                            );
                      },
                    );
                  },
                );
              },
            ),

            // Option 2: Take Photo
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: const Color(0xFF30D158).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.camera_alt_rounded,
                  color: const Color(0xFF30D158),
                  size: 20.sp,
                ),
              ),
              title: Text(
                'Take Photo (Camera)',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              subtitle: Text(
                'Snap notes, whiteboard, or documents',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _takePhotoCamera(folder, allFolders);
              },
            ),

            // Option 3: Pick Photos from Gallery
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFBF5AF2).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.photo_library_rounded,
                  color: const Color(0xFFBF5AF2),
                  size: 20.sp,
                ),
              ),
              title: Text(
                'Pick Photos (Gallery)',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              subtitle: Text(
                'Import photos directly from your phone gallery',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhotosGallery(folder.id);
              },
            ),

            // Option 4: Upload Files / Documents
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.upload_file_rounded,
                  color: AppColors.accent,
                  size: 20.sp,
                ),
              ),
              title: Text(
                'Upload Files & Photos',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
              subtitle: Text(
                'Import PDFs, slides, sheets, Word, or images',
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 11.sp,
                  fontFamily: 'Nunito',
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _uploadFilesAndPhotos(folder.id);
              },
            ),
          ],
        ),
      ),
      ),
    ),
  );
}

  Future<void> _takePhotoCamera(
      DockFolder folder, List<DockFolder> allFolders) async {
    HapticFeedback.lightImpact();
    try {
      final picker = ImagePicker();
      final XFile? photo = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
      );

      if (photo != null) {
        final bytes = await photo.readAsBytes();
        if (mounted) {
          _showCameraPreviewSheet(
            bytes: bytes,
            folder: folder,
            allFolders: allFolders,
          );
        }
      }
    } catch (e) {
      final isChannelError = e is PlatformException &&
          (e.code == 'channel-error' ||
              (e.message?.contains('channel') ?? false) ||
              (e.message?.contains('ImagePicker') ?? false));

      if (isChannelError && mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Camera requires app restart. Run "flutter run" in terminal.',
          icon: Icons.restart_alt_rounded,
        );
      }

      // Fallback: pick image using FilePicker (which is already compiled into native binary)
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
          allowMultiple: false,
        );
        if (result != null && result.files.isNotEmpty) {
          final filePath = result.files.first.path;
          if (filePath != null) {
            final bytes = await File(filePath).readAsBytes();
            if (mounted) {
              _showCameraPreviewSheet(
                bytes: bytes,
                folder: folder,
                allFolders: allFolders,
              );
            }
          }
        }
      } catch (err) {
        if (!isChannelError && mounted) {
          showExpressiveSnack(
            context: context,
            message: 'Camera unavailable: $err',
            icon: Icons.videocam_off_rounded,
          );
        }
      }
    }
  }

  void _showCameraPreviewSheet({
    required Uint8List bytes,
    required DockFolder folder,
    required List<DockFolder> allFolders,
  }) {
    CameraPreviewSheet.show(
      context,
      imageBytes: bytes,
      availableFolders: allFolders,
      initialFolderId: folder.id,
      onSave: ({required bytes, required fileName, folderId}) {
        ref.read(dockNotifierProvider.notifier).saveScannedNote(
              bytes: bytes,
              fileName: fileName,
              targetFolderId: folderId ?? folder.id,
            );
      },
      onCreateFolder: (
          {required name, code, required colorValue, required iconKey, parentId}) {
        ref.read(dockNotifierProvider.notifier).createFolder(
              name: name,
              code: code,
              colorValue: colorValue,
              iconKey: iconKey,
              parentId: parentId,
            );
      },
    );
  }

  Future<void> _pickPhotosGallery(String folderId) async {
    HapticFeedback.lightImpact();
    try {
      final picker = ImagePicker();
      final List<XFile> images = await picker.pickMultiImage(imageQuality: 88);
      if (images.isNotEmpty) {
        final items = <({String? path, String name, Uint8List? bytes})>[];
        for (final img in images) {
          items.add((
            path: img.path,
            name: img.name.isNotEmpty
                ? img.name
                : 'Photo_${DateTime.now().millisecondsSinceEpoch}.jpg',
            bytes: null,
          ));
        }
        await ref.read(dockNotifierProvider.notifier).importFiles(
              fileItems: items,
              targetFolderId: folderId,
            );
        if (mounted) {
          showExpressiveSnack(
            context: context,
            message:
                'Added ${items.length} photo${items.length > 1 ? 's' : ''} to folder',
            icon: Icons.check_circle_outline_rounded,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Gallery picker error: $e',
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  Future<void> _uploadFilesAndPhotos(String folderId) async {
    HapticFeedback.lightImpact();
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'ppt',
          'pptx',
          'doc',
          'docx',
          'xls',
          'xlsx',
          'csv',
          'txt',
          'jpg',
          'jpeg',
          'png',
          'webp',
        ],
      );

      if (result != null && result.files.isNotEmpty) {
        final items = result.files
            .where((f) => f.path != null || f.bytes != null)
            .map((f) => (
                  path: f.path,
                  name: f.name,
                  bytes: f.bytes,
                ))
            .toList();

        if (items.isNotEmpty) {
          await ref.read(dockNotifierProvider.notifier).importFiles(
                fileItems: items,
                targetFolderId: folderId,
              );
          if (mounted) {
            showExpressiveSnack(
              context: context,
              message:
                  'Added ${items.length} item${items.length > 1 ? 's' : ''} to folder',
              icon: Icons.check_circle_outline_rounded,
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Upload error: $e',
          icon: Icons.error_outline_rounded,
        );
      }
    }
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
                _showDeleteFolderDialog(context, folder);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

  void _showDeleteFolderDialog(BuildContext context, DockFolder folder) {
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
              Navigator.pop(context);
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

  void _showFileOptions(DockFile file, List<DockFolder> folders) {
    FileOptionsSheet.showFileActionMenu(
      context: context,
      file: file,
      folders: folders,
      onOpen: () => _openFile(file),
      onRename: (newName) {
        ref.read(dockNotifierProvider.notifier).renameFile(file.id, newName);
      },
      onMove: (targetFolderId) {
        ref.read(dockNotifierProvider.notifier).moveFile(file.id, targetFolderId);
      },
      onDelete: () {
        ref.read(dockNotifierProvider.notifier).deleteFile(file.id);
      },
    );
  }

  Widget _buildBreadcrumbs(List<DockFolder> folderPath) {
    return Container(
      height: 36.h,
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: folderPath.length + 1,
        separatorBuilder: (_, _) => Padding(
          padding: EdgeInsets.symmetric(horizontal: 6.w),
          child: Icon(
            CupertinoIcons.chevron_right,
            size: 11.sp,
            color: AppColors.mutedText.withValues(alpha: 0.4),
          ),
        ),
        itemBuilder: (context, index) {
          if (index == 0) {
            return GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.folder_fill,
                    size: 13.sp,
                    color: AppColors.mutedText,
                  ),
                  SizedBox(width: 4.w),
                  Text(
                    'Dock',
                    style: TextStyle(
                      color: AppColors.mutedText,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Nunito',
                    ),
                  ),
                ],
              ),
            );
          }

          final pathIndex = index - 1;
          final current = folderPath[pathIndex];
          final isCurrentFolder = pathIndex == folderPath.length - 1;

          if (isCurrentFolder) {
            return Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: current.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8.r),
                  border: Border.all(
                    color: current.color.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Text(
                  current.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: current.color,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Nunito',
                  ),
                ),
              ),
            );
          }

          return GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              final popCount = folderPath.length - 1 - pathIndex;
              for (int p = 0; p < popCount; p++) {
                Navigator.of(context).pop();
              }
            },
            child: Center(
              child: Text(
                current.name,
                style: TextStyle(
                  color: AppColors.mutedText,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Nunito',
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSubfolderCard(DockFolder subfolder) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FolderDetailScreen(
              folderId: subfolder.id,
              onSelectTab: widget.onSelectTab,
            ),
          ),
        );
      },
      onLongPress: () => _showFolderOptions(context, subfolder),
      child: Container(
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(16.r),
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
                  padding: EdgeInsets.all(8.w),
                  decoration: BoxDecoration(
                    color: subfolder.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Icon(
                    subfolder.iconData,
                    color: subfolder.color,
                    size: 20.sp,
                  ),
                ),
                GestureDetector(
                  onTap: () => _showFolderOptions(context, subfolder),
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
                  subfolder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Nunito',
                  ),
                ),
                SizedBox(height: 3.h),
                Text(
                  '${subfolder.itemCount} ${subfolder.itemCount == 1 ? 'item' : 'items'}',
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

  @override
  Widget build(BuildContext context) {
    final dockState = ref.watch(dockNotifierProvider);
    final folder = dockState.getFolderById(widget.folderId);

    if (folder == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: Center(
          child: Text(
            'Folder not found or has been deleted.',
            style: TextStyle(
              color: AppColors.mutedText,
              fontSize: 14.sp,
              fontFamily: 'Nunito',
            ),
          ),
        ),
      );
    }

    final subfolders = dockState.getSubfolders(folder.id);
    final filesInFolder = dockState.getFilesForFolder(folder.id);
    final folderPath = dockState.getFolderPath(folder.id);
    final hasContent = subfolders.isNotEmpty || filesInFolder.isNotEmpty;

    String itemsSubtitle;
    if (subfolders.isNotEmpty && filesInFolder.isNotEmpty) {
      itemsSubtitle =
          '${subfolders.length} ${subfolders.length == 1 ? 'subfolder' : 'subfolders'} • ${filesInFolder.length} ${filesInFolder.length == 1 ? 'file' : 'files'}';
    } else if (subfolders.isNotEmpty) {
      itemsSubtitle =
          '${subfolders.length} ${subfolders.length == 1 ? 'subfolder' : 'subfolders'}';
    } else if (filesInFolder.isNotEmpty) {
      itemsSubtitle =
          '${filesInFolder.length} ${filesInFolder.length == 1 ? 'file' : 'files'}';
    } else {
      itemsSubtitle = '0 items';
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const SafeArea(
        top: false,
        child: Center(heightFactor: 1, child: AdBannerWidget()),
      ),
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Bar
                Padding(
                  padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 8.h),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          CupertinoIcons.back,
                          color: Colors.white,
                          size: 24.sp,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Container(
                        padding: EdgeInsets.all(7.w),
                        decoration: BoxDecoration(
                          color: folder.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Icon(
                          folder.iconData,
                          color: folder.color,
                          size: 16.sp,
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              folder.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.primaryText,
                                fontSize: 17.sp,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Nunito',
                              ),
                            ),
                            Text(
                              itemsSubtitle,
                              style: TextStyle(
                                color: AppColors.mutedText,
                                fontSize: 11.sp,
                                fontFamily: 'Nunito',
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.more_vert_rounded,
                          color: AppColors.mutedText,
                          size: 22.sp,
                        ),
                        onPressed: () => _showFolderOptions(context, folder),
                      ),
                    ],
                  ),
                ),

                // Breadcrumb Navigation
                if (folderPath.isNotEmpty) _buildBreadcrumbs(folderPath),

                const Divider(color: Color(0xFF222226), height: 1),

                // Content: Subfolders and Files or Empty State
                Expanded(
                  child: !hasContent
                      ? _buildEmptyFolderState(folder)
                      : CustomScrollView(
                          slivers: [
                            // Subfolders section
                            if (subfolders.isNotEmpty) ...[
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                      16.w, 12.h, 16.w, 8.h),
                                  child: Row(
                                    children: [
                                      Icon(
                                        CupertinoIcons.folder_fill,
                                        size: 14.sp,
                                        color: folder.color,
                                      ),
                                      SizedBox(width: 6.w),
                                      Text(
                                        'SUBFOLDERS (${subfolders.length})',
                                        style: TextStyle(
                                          color: AppColors.mutedText,
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                          fontFamily: 'Nunito',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding:
                                    EdgeInsets.symmetric(horizontal: 16.w),
                                sliver: SliverGrid(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 10.w,
                                    mainAxisSpacing: 10.h,
                                    childAspectRatio: 1.15,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final subfolder = subfolders[index];
                                      return _buildSubfolderCard(subfolder);
                                    },
                                    childCount: subfolders.length,
                                  ),
                                ),
                              ),
                            ],

                            // Files section
                            if (filesInFolder.isNotEmpty) ...[
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16.w,
                                    subfolders.isNotEmpty ? 18.h : 12.h,
                                    16.w,
                                    8.h,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        CupertinoIcons.doc_fill,
                                        size: 14.sp,
                                        color: AppColors.accent,
                                      ),
                                      SizedBox(width: 6.w),
                                      Text(
                                        'FILES (${filesInFolder.length})',
                                        style: TextStyle(
                                          color: AppColors.mutedText,
                                          fontSize: 11.sp,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                          fontFamily: 'Nunito',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                    16.w, 0, 16.w, 100.h),
                                sliver: SliverGrid(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 10.w,
                                    mainAxisSpacing: 10.h,
                                    childAspectRatio: 1.05,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final file = filesInFolder[index];
                                      return _buildItemCard(
                                          file, dockState.folders);
                                    },
                                    childCount: filesInFolder.length,
                                  ),
                                ),
                              ),
                            ] else ...[
                              SliverToBoxAdapter(
                                  child: SizedBox(height: 100.h)),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),

          // Floating Action Button to Add Files / Photos inside Folder
          ValueListenableBuilder<bool>(
            valueListenable: AdService.instance.adFreePassNotifier,
            builder: (context, hasPass, _) {
              final hideAds = ref.watch(proStatusProvider) ||
                  hasPass ||
                  AdService.instance.isAdFreeActive;
              return Positioned(
                right: 20.w,
                bottom: hideAds ? 30.h : 86.h,
                child: GestureDetector(
              onTap: () => _showAddMenu(folder, dockState.folders),
              child: Container(
                width: 56.w,
                height: 56.h,
                decoration: BoxDecoration(
                  color: folder.color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: folder.color.withValues(alpha: 0.45),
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
          );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFolderState(DockFolder folder) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 32.w),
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
                CupertinoIcons.doc_on_clipboard,
                color: AppColors.mutedText.withValues(alpha: 0.5),
                size: 40.sp,
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              'Folder is empty',
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
                fontFamily: 'Nunito',
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              'Tap the + button to upload files or take photos',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.mutedText,
                fontSize: 12.sp,
                fontFamily: 'Nunito',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemCard(DockFile file, List<DockFolder> folders) {
    return GestureDetector(
      onTap: () => _openFile(file),
      onLongPress: () => _showFileOptions(file, folders),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: const Color(0xFF242428)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Preview Area
            Expanded(
              child: DockFilePreviewCard(
                file: file,
                onMoreOptions: () => _showFileOptions(file, folders),
              ),
            ),

            // Bottom Filename & Info
            Padding(
              padding: EdgeInsets.all(10.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Nunito',
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    '${file.formattedSize} • ${file.relativeTime}',
                    style: TextStyle(
                      color: AppColors.mutedText,
                      fontSize: 10.sp,
                      fontFamily: 'Nunito',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
