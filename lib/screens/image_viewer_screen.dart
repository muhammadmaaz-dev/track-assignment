import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:share_plus/share_plus.dart';
import 'package:expressive_snack/expressive_snack.dart';
import '../models/dock_models.dart';
import '../theme/constants.dart';

class ImageViewerScreen extends StatefulWidget {
  final DockFile file;

  const ImageViewerScreen({super.key, required this.file});

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  final TransformationController _transformationController =
      TransformationController();
  bool _showControls = true;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
  }

  Future<void> _shareImage() async {
    HapticFeedback.lightImpact();
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(widget.file.localPath)],
          text: widget.file.name,
        ),
      );
    } catch (e) {
      if (mounted) {
        showExpressiveSnack(
          context: context,
          message: 'Failed to share image',
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageFile = File(widget.file.localPath);
    final exists = imageFile.existsSync();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Zoomable & Pannable Image
          GestureDetector(
            onTap: _toggleControls,
            child: SizedBox.expand(
              child: Center(
                child: exists
                    ? InteractiveViewer(
                        transformationController: _transformationController,
                        minScale: 0.8,
                        maxScale: 5.0,
                        child: Hero(
                          tag: 'dock_file_${widget.file.id}',
                          child: Image.file(
                            imageFile,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.broken_image_rounded,
                                  color: AppColors.mutedText,
                                  size: 48.sp,
                                ),
                                SizedBox(height: 8.h),
                                Text(
                                  'Unable to load image',
                                  style: TextStyle(
                                    color: AppColors.mutedText,
                                    fontSize: 14.sp,
                                    fontFamily: 'Nunito',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: const Color(0xFFFF453A),
                            size: 48.sp,
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            'Image file not found on device',
                            style: TextStyle(
                              color: AppColors.mutedText,
                              fontSize: 14.sp,
                              fontFamily: 'Nunito',
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),

          // Top Header Bar Overlay
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            top: _showControls ? 0 : -100.h,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(16.w, 50.h, 16.w, 16.h),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.85),
                    Colors.transparent,
                  ],
                ),
              ),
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
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Nunito',
                          ),
                        ),
                        Text(
                          '${widget.file.formattedSize} • ${widget.file.formattedDate}',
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
                      CupertinoIcons.share,
                      color: Colors.white,
                      size: 20.sp,
                    ),
                    onPressed: _shareImage,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
