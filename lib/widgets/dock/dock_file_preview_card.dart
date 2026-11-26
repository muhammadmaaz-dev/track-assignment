import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../models/dock_models.dart';
import '../../services/dock_file_storage_service.dart';
import '../../services/pdf_thumbnail_service.dart';

class DockFilePreviewCard extends StatefulWidget {
  final DockFile file;
  final VoidCallback? onMoreOptions;

  const DockFilePreviewCard({
    super.key,
    required this.file,
    this.onMoreOptions,
  });

  @override
  State<DockFilePreviewCard> createState() => _DockFilePreviewCardState();
}

class _DockFilePreviewCardState extends State<DockFilePreviewCard> {
  String? _dynamicThumbPath;
  bool _isGeneratingThumb = false;

  @override
  void initState() {
    super.initState();
    _checkAndGeneratePdfThumbnail();
  }

  @override
  void didUpdateWidget(covariant DockFilePreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id ||
        oldWidget.file.thumbnailPath != widget.file.thumbnailPath) {
      _checkAndGeneratePdfThumbnail();
    }
  }

  void _checkAndGeneratePdfThumbnail() {
    if (widget.file.fileType == DockFileType.pdf &&
        (widget.file.thumbnailPath == null ||
            widget.file.thumbnailPath!.isEmpty) &&
        !_isGeneratingThumb) {
      _isGeneratingThumb = true;
      PdfThumbnailService.instance
          .generateOrExtractThumbnail(
        pdfPath: widget.file.localPath,
        fileId: widget.file.id,
      )
          .then((thumbPath) {
        if (mounted && thumbPath != null) {
          setState(() {
            _dynamicThumbPath = thumbPath;
            _isGeneratingThumb = false;
          });
        } else {
          _isGeneratingThumb = false;
        }
      }).catchError((_) {
        _isGeneratingThumb = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Layer 1: Visual Preview Content
        _buildVisualPreview(),

        // Layer 2: Clean Type Badge Overlaid on Top-Left
        Positioned(
          top: 6.h,
          left: 6.w,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(6.r),
              border: Border.all(
                color: file.badgeColor.withValues(alpha: 0.45),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(file.badgeIcon, color: file.badgeColor, size: 11.sp),
                SizedBox(width: 3.5.w),
                Text(
                  file.typeBadgeText,
                  style: TextStyle(
                    color: file.badgeColor,
                    fontSize: 9.5.sp,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Nunito',
                  ),
                ),
              ],
            ),
          ),
        ),

        // Layer 3: Clean 3-Dots Menu Button Overlaid on Top-Right
        Positioned(
          top: 6.h,
          right: 6.w,
          child: GestureDetector(
            onTap: widget.onMoreOptions,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: EdgeInsets.all(5.w),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFF2C2C2E),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.more_vert_rounded,
                color: Colors.white,
                size: 13.sp,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVisualPreview() {
    final file = widget.file;

    // Check if an existing thumbnail image exists on disk
    final explicitThumb = file.thumbnailPath;
    if (explicitThumb != null && explicitThumb.isNotEmpty) {
      final cleanThumbPath =
          DockFileStorageService.normalizePath(explicitThumb);
      final thumbFile = File(cleanThumbPath);
      return Image.file(
        thumbFile,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildTypeSpecificPreview(),
      );
    }

    // Check if dynamic thumbnail was just generated for this session
    if (_dynamicThumbPath != null && _dynamicThumbPath!.isNotEmpty) {
      final cleanPath =
          DockFileStorageService.normalizePath(_dynamicThumbPath!);
      final thumbFile = File(cleanPath);
      return Image.file(
        thumbFile,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildTypeSpecificPreview(),
      );
    }

    return _buildTypeSpecificPreview();
  }

  Widget _buildTypeSpecificPreview() {
    final file = widget.file;

    switch (file.fileType) {
      case DockFileType.image:
        return _buildImageThumbnail();
      case DockFileType.pdf:
        return _buildPdfStyledCard();
      case DockFileType.doc:
        return _buildWordStyledCard();
      case DockFileType.sheet:
        return _buildExcelStyledCard();
      case DockFileType.ppt:
        return _buildPowerPointStyledCard();
      case DockFileType.txt:
        return _buildTextStyledCard();
      case DockFileType.other:
        return _buildSmartFallbackCard();
    }
  }

  // ==================== IMAGE THUMBNAIL ====================

  Widget _buildImageThumbnail() {
    final cleanPath =
        DockFileStorageService.normalizePath(widget.file.localPath);
    final imageFile = File(cleanPath);

    return Image.file(
      imageFile,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => _buildFallbackImageCard(),
    );
  }

  Widget _buildFallbackImageCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF221428), Color(0xFF140D18)],
        ),
      ),
      child: Center(
        child: Container(
          width: 56.w,
          height: 68.h,
          decoration: BoxDecoration(
            color: const Color(0xFF2A1734),
            borderRadius: BorderRadius.circular(8.r),
            border: Border.all(
              color: const Color(0xFFBF5AF2).withValues(alpha: 0.4),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.image_outlined,
                color: const Color(0xFFBF5AF2),
                size: 26.sp,
              ),
              SizedBox(height: 4.h),
              Text(
                'IMG',
                style: TextStyle(
                  color: const Color(0xFFBF5AF2).withValues(alpha: 0.8),
                  fontSize: 9.sp,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Nunito',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== PDF PREVIEW CARD ====================

  Widget _buildPdfStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF241315), Color(0xFF140D0E)],
        ),
      ),
      child: Center(
        child: Container(
          width: 58.w,
          height: 72.h,
          decoration: BoxDecoration(
            color: const Color(0xFF2A1719),
            borderRadius: BorderRadius.circular(7.r),
            border: Border.all(
              color: const Color(0xFFFF453A).withValues(alpha: 0.38),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF453A).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 5.h,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF453A),
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(5.5.r)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 4.h),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        CupertinoIcons.doc_text_fill,
                        color: const Color(0xFFFF453A),
                        size: 24.sp,
                      ),
                      SizedBox(height: 5.h),
                      Container(
                        height: 2.h,
                        width: 32.w,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF453A).withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                      SizedBox(height: 2.5.h),
                      Container(
                        height: 2.h,
                        width: 22.w,
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFFF453A).withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== WORD DOCUMENT PREVIEW ====================

  Widget _buildWordStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10192A), Color(0xFF0C121E)],
        ),
      ),
      child: Center(
        child: Container(
          width: 58.w,
          height: 72.h,
          decoration: BoxDecoration(
            color: const Color(0xFF142036),
            borderRadius: BorderRadius.circular(7.r),
            border: Border.all(
              color: const Color(0xFF0A84FF).withValues(alpha: 0.38),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0A84FF).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 5.h,
                decoration: BoxDecoration(
                  color: const Color(0xFF0A84FF),
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(5.5.r)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 4.h),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.description_rounded,
                        color: const Color(0xFF0A84FF),
                        size: 24.sp,
                      ),
                      SizedBox(height: 5.h),
                      Container(
                        height: 2.h,
                        width: 34.w,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A84FF).withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                      SizedBox(height: 2.5.h),
                      Container(
                        height: 2.h,
                        width: 28.w,
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF0A84FF).withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                      SizedBox(height: 2.5.h),
                      Container(
                        height: 2.h,
                        width: 18.w,
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF0A84FF).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== EXCEL SPREADSHEET PREVIEW ====================

  Widget _buildExcelStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E2016), Color(0xFF0A160F)],
        ),
      ),
      child: Center(
        child: Container(
          width: 62.w,
          height: 72.h,
          decoration: BoxDecoration(
            color: const Color(0xFF14291D),
            borderRadius: BorderRadius.circular(7.r),
            border: Border.all(
              color: const Color(0xFF30D158).withValues(alpha: 0.38),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF30D158).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 6.h,
                decoration: BoxDecoration(
                  color: const Color(0xFF30D158),
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(5.5.r)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(5.w),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.table_chart_rounded,
                        color: const Color(0xFF30D158),
                        size: 22.sp,
                      ),
                      SizedBox(height: 4.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildGridCell(),
                          _buildGridCell(),
                          _buildGridCell(),
                        ],
                      ),
                      SizedBox(height: 2.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildGridCell(),
                          _buildGridCell(),
                          _buildGridCell(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGridCell() {
    return Container(
      width: 13.w,
      height: 4.h,
      decoration: BoxDecoration(
        color: const Color(0xFF30D158).withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(1.r),
      ),
    );
  }

  // ==================== POWERPOINT SLIDE PREVIEW ====================

  Widget _buildPowerPointStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF24180E), Color(0xFF160F09)],
        ),
      ),
      child: Center(
        child: Container(
          width: 66.w,
          height: 48.h,
          decoration: BoxDecoration(
            color: const Color(0xFF2C1E12),
            borderRadius: BorderRadius.circular(6.r),
            border: Border.all(
              color: const Color(0xFFFF9F0A).withValues(alpha: 0.38),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF9F0A).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 4.h,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF9F0A),
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(5.r)),
                ),
              ),
              Expanded(
                child: Center(
                  child: Icon(
                    Icons.slideshow_rounded,
                    color: const Color(0xFFFF9F0A),
                    size: 22.sp,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== TEXT / NOTES PREVIEW ====================

  Widget _buildTextStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E1E26), Color(0xFF0A1318)],
        ),
      ),
      child: Center(
        child: Container(
          width: 58.w,
          height: 72.h,
          decoration: BoxDecoration(
            color: const Color(0xFF12242E),
            borderRadius: BorderRadius.circular(7.r),
            border: Border.all(
              color: const Color(0xFF64D2FF).withValues(alpha: 0.38),
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.text_snippet_rounded,
                color: const Color(0xFF64D2FF),
                size: 24.sp,
              ),
              SizedBox(height: 5.h),
              Container(
                height: 2.h,
                width: 32.w,
                decoration: BoxDecoration(
                  color: const Color(0xFF64D2FF).withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(1.r),
                ),
              ),
              SizedBox(height: 2.5.h),
              Container(
                height: 2.h,
                width: 26.w,
                decoration: BoxDecoration(
                  color: const Color(0xFF64D2FF).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(1.r),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== SMART FALLBACK PREVIEW ====================

  Widget _buildSmartFallbackCard() {
    final ext = widget.file.fileExtension.toLowerCase();

    // If extension suggests image, attempt rendering
    if (ext == '.jpg' ||
        ext == '.jpeg' ||
        ext == '.png' ||
        ext == '.webp' ||
        ext == '.gif' ||
        ext == '.bmp') {
      return _buildImageThumbnail();
    }
    if (ext == '.pdf') return _buildPdfStyledCard();
    if (ext == '.doc' || ext == '.docx') return _buildWordStyledCard();
    if (ext == '.xls' || ext == '.xlsx' || ext == '.csv') {
      return _buildExcelStyledCard();
    }
    if (ext == '.ppt' || ext == '.pptx') return _buildPowerPointStyledCard();
    if (ext == '.txt' || ext == '.md') return _buildTextStyledCard();

    return _buildGenericStyledCard();
  }

  // ==================== GENERIC FILE PREVIEW ====================

  Widget _buildGenericStyledCard() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B1B1E), Color(0xFF131315)],
        ),
      ),
      child: Center(
        child: Container(
          width: 58.w,
          height: 72.h,
          decoration: BoxDecoration(
            color: const Color(0xFF222226),
            borderRadius: BorderRadius.circular(7.r),
            border: Border.all(
              color: const Color(0xFF8E8E93).withValues(alpha: 0.38),
              width: 1.2,
            ),
          ),
          child: Center(
            child: Icon(
              Icons.insert_drive_file_rounded,
              color: const Color(0xFF8E8E93),
              size: 26.sp,
            ),
          ),
        ),
      ),
    );
  }
}
