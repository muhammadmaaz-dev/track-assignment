import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../models/dock_models.dart';
import '../../theme/constants.dart';
import 'new_folder_sheet.dart';

class CameraPreviewSheet extends StatefulWidget {
  final Uint8List imageBytes;
  final List<DockFolder> availableFolders;
  final String? initialFolderId;
  final Function({
    required Uint8List bytes,
    required String fileName,
    String? folderId,
  }) onSave;
  final Function({
    required String name,
    String? code,
    required int colorValue,
    required String iconKey,
    String? parentId,
  }) onCreateFolder;

  const CameraPreviewSheet({
    super.key,
    required this.imageBytes,
    required this.availableFolders,
    this.initialFolderId,
    required this.onSave,
    required this.onCreateFolder,
  });

  static Future<void> show(
    BuildContext context, {
    required Uint8List imageBytes,
    required List<DockFolder> availableFolders,
    String? initialFolderId,
    required Function({
      required Uint8List bytes,
      required String fileName,
      String? folderId,
    }) onSave,
    required Function({
      required String name,
      String? code,
      required int colorValue,
      required String iconKey,
      String? parentId,
    }) onCreateFolder,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: CameraPreviewSheet(
          imageBytes: imageBytes,
          availableFolders: availableFolders,
          initialFolderId: initialFolderId,
          onSave: onSave,
          onCreateFolder: onCreateFolder,
        ),
      ),
    );
  }

  @override
  State<CameraPreviewSheet> createState() => _CameraPreviewSheetState();
}

class _CameraPreviewSheetState extends State<CameraPreviewSheet> {
  late final TextEditingController _nameController;
  int _rotationQuarterTurns = 0;
  String? _selectedFolderId;

  @override
  void initState() {
    super.initState();
    final defaultName =
        'Note_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.jpg';
    _nameController = TextEditingController(text: defaultName);
    _selectedFolderId = widget.initialFolderId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _rotateImage() {
    HapticFeedback.selectionClick();
    setState(() {
      _rotationQuarterTurns = (_rotationQuarterTurns + 1) % 4;
    });
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }

    HapticFeedback.lightImpact();
    widget.onSave(
      bytes: widget.imageBytes,
      fileName: name.endsWith('.jpg') || name.endsWith('.png')
          ? name
          : '$name.jpg',
      folderId: _selectedFolderId,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        border: Border.all(color: const Color(0xFF2C2C2E), width: 1),
      ),
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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

            // Header Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.camera_alt_rounded,
                      color: AppColors.accent,
                      size: 20.sp,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      'Save Scanned Note',
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Nunito',
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.xmark_circle_fill,
                    color: AppColors.mutedText,
                    size: 20.sp,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // Image Preview with Rotate overlay
            Center(
              child: Stack(
                alignment: Alignment.topRight,
                children: [
                  Container(
                    width: double.infinity,
                    height: 200.h,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(color: const Color(0xFF2C2C2E)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RotatedBox(
                      quarterTurns: _rotationQuarterTurns,
                      child: Image.memory(
                        widget.imageBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(10.w),
                    child: GestureDetector(
                      onTap: _rotateImage,
                      child: Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF3A3A3C)),
                        ),
                        child: Icon(
                          Icons.rotate_right_rounded,
                          color: Colors.white,
                          size: 20.sp,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // Filename input
            Text(
              'NOTE TITLE / FILENAME',
              style: TextStyle(
                color: AppColors.mutedText,
                fontSize: 10.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                fontFamily: 'Nunito',
              ),
            ),
            SizedBox(height: 6.h),
            TextField(
              controller: _nameController,
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 14.sp,
                fontFamily: 'Nunito',
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF222226),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: const BorderSide(color: Color(0xFF2C2C2E)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: const BorderSide(color: Color(0xFF2C2C2E)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide:
                      const BorderSide(color: AppColors.accent, width: 1.5),
                ),
              ),
            ),
            SizedBox(height: 16.h),

            // Subject Folder Selector
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SAVE TO SUBJECT FOLDER',
                  style: TextStyle(
                    color: AppColors.mutedText,
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    fontFamily: 'Nunito',
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    NewFolderSheet.show(
                      context,
                      parentId: widget.initialFolderId,
                      onSave: widget.onCreateFolder,
                    );
                  },
                  child: Text(
                    '+ New Folder',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Nunito',
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Uncategorized Option
                  _buildFolderChip(
                    id: null,
                    name: 'Uncategorized',
                    color: const Color(0xFF8E8E93),
                    icon: CupertinoIcons.tray_fill,
                  ),
                  SizedBox(width: 8.w),
                  ...widget.availableFolders.map((folder) => Padding(
                        padding: EdgeInsets.only(right: 8.w),
                        child: _buildFolderChip(
                          id: folder.id,
                          name: folder.name,
                          color: folder.color,
                          icon: folder.iconData,
                        ),
                      )),
                ],
              ),
            ),
            SizedBox(height: 22.h),

            // Save Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  padding: EdgeInsets.symmetric(vertical: 14.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  elevation: 0,
                ),
                onPressed: _submit,
                child: Text(
                  'Save Note to Dock',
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
    );
  }

  Widget _buildFolderChip({
    required String? id,
    required String name,
    required Color color,
    required IconData icon,
  }) {
    final isSelected = _selectedFolderId == id;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedFolderId = id;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.22)
              : const Color(0xFF222226),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isSelected ? color : const Color(0xFF2C2C2E),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14.sp,
              color: isSelected ? color : AppColors.mutedText,
            ),
            SizedBox(width: 6.w),
            Text(
              name,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.mutedText,
                fontSize: 12.sp,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontFamily: 'Nunito',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
