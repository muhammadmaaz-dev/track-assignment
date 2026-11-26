import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'dock_file_storage_service.dart';

class PdfThumbnailService {
  static final PdfThumbnailService instance = PdfThumbnailService._init();
  static const MethodChannel _channel =
      MethodChannel('com.xevonlabs.kato/pdf_thumbnail');

  PdfThumbnailService._init();

  Future<Directory> get _thumbnailDirectory async {
    final appDir = await getApplicationDocumentsDirectory();
    final thumbDir = Directory(p.join(appDir.path, 'dock_thumbnails'));
    if (!await thumbDir.exists()) {
      await thumbDir.create(recursive: true);
    }
    return thumbDir;
  }

  /// Attempts to generate or extract a thumbnail image from the first page of a PDF.
  /// 1. Tries native Android PdfRenderer (renders actual page 0 as JPEG in high quality)
  /// 2. If native fails or on other platform, scans PDF binary for embedded JPEG
  /// Returns the persistent local thumbnail path if successful, or null if neither works.
  Future<String?> generateOrExtractThumbnail({
    required String pdfPath,
    required String fileId,
  }) async {
    try {
      final cleanPath = DockFileStorageService.normalizePath(pdfPath);
      final pdfFile = File(cleanPath);
      if (!await pdfFile.exists()) return null;

      final thumbDir = await _thumbnailDirectory;
      final thumbPath = p.join(thumbDir.path, 'thumb_$fileId.jpg');
      final thumbFile = File(thumbPath);

      // Return cached thumbnail if it already exists and is non-empty
      if (await thumbFile.exists() && await thumbFile.length() > 500) {
        return thumbPath;
      }

      // Step 1: Attempt native Android rendering
      if (!kIsWeb && Platform.isAndroid) {
        try {
          final result = await _channel.invokeMethod<String>(
            'renderPdfFirstPage',
            {
              'filePath': cleanPath,
              'outputPath': thumbPath,
              'width': 400,
            },
          );
          if (result != null &&
              await thumbFile.exists() &&
              await thumbFile.length() > 500) {
            return thumbPath;
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('PdfThumbnailService: Native render fallback: $e');
          }
        }
      }

      // Step 2: Binary stream scan for embedded JPEG
      final bytes = await pdfFile.readAsBytes();
      if (bytes.length >= 500) {
        final jpegBytes = _extractFirstJpeg(bytes);
        if (jpegBytes != null && jpegBytes.length > 2048) {
          await thumbFile.writeAsBytes(jpegBytes, flush: true);
          return thumbPath;
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PdfThumbnailService: Error generating thumbnail: $e');
      }
    }
    return null;
  }

  /// Scans the PDF binary stream for the first embedded JPEG image.
  Uint8List? _extractFirstJpeg(Uint8List bytes) {
    int start = -1;
    // Look for JPEG SOI (Start of Image) marker: 0xFF, 0xD8, 0xFF
    for (int i = 0; i < bytes.length - 3; i++) {
      if (bytes[i] == 0xFF &&
          bytes[i + 1] == 0xD8 &&
          bytes[i + 2] == 0xFF) {
        start = i;
        break;
      }
    }

    if (start == -1) return null;

    int end = -1;
    // Look for JPEG EOI (End of Image) marker: 0xFF, 0xD9
    for (int i = start + 3; i < bytes.length - 1; i++) {
      if (bytes[i] == 0xFF && bytes[i + 1] == 0xD9) {
        end = i + 2;
        break;
      }
    }

    if (end > start && (end - start) > 1024) {
      return Uint8List.sublistView(bytes, start, end);
    }
    return null;
  }

  Future<void> deleteThumbnail(String? thumbPath) async {
    if (thumbPath == null || thumbPath.isEmpty) return;
    try {
      final cleanPath = DockFileStorageService.normalizePath(thumbPath);
      final file = File(cleanPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PdfThumbnailService: Error deleting thumbnail: $e');
      }
    }
  }
}
