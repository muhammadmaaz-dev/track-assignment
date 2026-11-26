import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../models/dock_models.dart';
import '../../theme/constants.dart';

class NewFolderSheet extends StatefulWidget {
  final DockFolder? existingFolder;
  final String? parentId;
  final Function({
    required String name,
    String? code,
    required int colorValue,
    required String iconKey,
    String? parentId,
  }) onSave;

  const NewFolderSheet({
    super.key,
    this.existingFolder,
    this.parentId,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    DockFolder? existingFolder,
    String? parentId,
    required Function({
      required String name,
      String? code,
      required int colorValue,
      required String iconKey,
      String? parentId,
    }) onSave,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: NewFolderSheet(
          existingFolder: existingFolder,
          parentId: parentId,
          onSave: onSave,
        ),
      ),
    );
  }

  @override
  State<NewFolderSheet> createState() => _NewFolderSheetState();
}

class _NewFolderSheetState extends State<NewFolderSheet> {
  late final TextEditingController _nameController;

  static const List<int> _colorSwatches = [
    0xFF0A84FF, // Electric Blue
    0xFF30D158, // Emerald Green
    0xFFBF5AF2, // Royal Purple
    0xFFFF9F0A, // Amber Gold
    0xFFFF375F, // Rose Coral
    0xFF64D2FF, // Cyan Teal
  ];

  static const List<({String key, String label, IconData icon})> _iconChoices = [
    (key: 'folder', label: 'Folder', icon: CupertinoIcons.folder_fill),
    (key: 'book', label: 'Book', icon: CupertinoIcons.book_fill),
    (key: 'code', label: 'Code', icon: Icons.code_rounded),
    (key: 'database', label: 'Database', icon: Icons.storage_rounded),
    (key: 'cpu', label: 'CPU', icon: Icons.memory_rounded),
    (key: 'flask', label: 'Science', icon: Icons.science_rounded),
  ];

  late int _selectedColor;
  late String _selectedIconKey;

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.existingFolder?.name ?? '');
    _selectedColor = widget.existingFolder?.colorValue ?? _colorSwatches[0];
    _selectedIconKey = widget.existingFolder?.iconKey ?? _iconChoices[0].key;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }

    HapticFeedback.lightImpact();
    widget.onSave(
      name: name,
      code: widget.existingFolder?.code,
      colorValue: _selectedColor,
      iconKey: _selectedIconKey,
      parentId: widget.existingFolder?.parentId ?? widget.parentId,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingFolder != null;
    final isSubfolder = widget.parentId != null && !isEditing;
    final activeColor = Color(_selectedColor);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        border: Border.all(color: const Color(0xFF2C2C2E), width: 1),
      ),
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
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
          SizedBox(height: 16.h),

          // Title Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isEditing
                    ? 'Edit Folder'
                    : (isSubfolder ? 'New Subfolder' : 'New Folder'),
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 18.sp,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Nunito',
                ),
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
          SizedBox(height: 14.h),

          // Folder Name Input
          Text(
            isSubfolder ? 'SUBFOLDER NAME' : 'FOLDER NAME',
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
            autofocus: !isEditing,
            style: TextStyle(
              color: AppColors.primaryText,
              fontSize: 15.sp,
              fontFamily: 'Nunito',
            ),
            decoration: InputDecoration(
              hintText: isSubfolder
                  ? 'e.g. Photos, Slides, Lab Reports'
                  : 'e.g. Operating Systems, Math Notes',
              hintStyle: TextStyle(
                color: AppColors.mutedText.withValues(alpha: 0.5),
                fontSize: 14.sp,
                fontFamily: 'Nunito',
              ),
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
                borderSide: BorderSide(color: activeColor, width: 1.5),
              ),
            ),
          ),
          SizedBox(height: 18.h),

          // Color Swatches
          Text(
            'COLOR',
            style: TextStyle(
              color: AppColors.mutedText,
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              fontFamily: 'Nunito',
            ),
          ),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _colorSwatches.map((colorHex) {
              final isSelected = _selectedColor == colorHex;
              final col = Color(colorHex);
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selectedColor = colorHex;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 38.w,
                  height: 38.h,
                  decoration: BoxDecoration(
                    color: col,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? Colors.white : Colors.transparent,
                      width: 2.5,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: col.withValues(alpha: 0.6),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 18.sp,
                        )
                      : null,
                ),
              );
            }).toList(),
          ),
          SizedBox(height: 18.h),

          // Icon Choices
          Text(
            'ICON',
            style: TextStyle(
              color: AppColors.mutedText,
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              fontFamily: 'Nunito',
            ),
          ),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _iconChoices.map((choice) {
              final isSelected = _selectedIconKey == choice.key;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selectedIconKey = choice.key;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? activeColor.withValues(alpha: 0.2)
                        : const Color(0xFF222226),
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(
                      color: isSelected ? activeColor : const Color(0xFF2C2C2E),
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Icon(
                    choice.icon,
                    color: isSelected ? activeColor : AppColors.mutedText,
                    size: 20.sp,
                  ),
                ),
              );
            }).toList(),
          ),
          SizedBox(height: 24.h),

          // Submit Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: activeColor,
                padding: EdgeInsets.symmetric(vertical: 14.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                elevation: 0,
              ),
              onPressed: _submit,
              child: Text(
                isEditing
                    ? 'Save Changes'
                    : (isSubfolder ? 'Create Subfolder' : 'Create Folder'),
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
    );
  }
}
