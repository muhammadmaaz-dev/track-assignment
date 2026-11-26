import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/dock_models.dart';

class DockFileStorageService {
  static final DockFileStorageService instance = DockFileStorageService._init();

  DockFileStorageService._init();

  Future<Directory> get _storageDirectory async {
    final appDir = await getApplicationDocumentsDirectory();
    final dockDir = Directory(p.join(appDir.path, 'dock_files'));
    if (!await dockDir.exists()) {
      await dockDir.create(recursive: true);
    }
    return dockDir;
  }

  /// Inspects magic bytes (file signature) to detect image and PDF extensions.
  static String? detectExtensionFromBytes(Uint8List bytes) {
    if (bytes.length < 3) return null;

    // JPEG: 0xFF, 0xD8, 0xFF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return '.jpg';
    }

    // PNG: 0x89, 'P', 'N', 'G' (0x89, 0x50, 0x4E, 0x47)
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return '.png';
    }

    // PDF: '%', 'P', 'D', 'F' (0x25, 0x50, 0x44, 0x46)
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return '.pdf';
    }

    // WebP: 'R', 'I', 'F', 'F' ... 'W', 'E', 'B', 'P'
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return '.webp';
    }

    // GIF: 'G', 'I', 'F'
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return '.gif';
    }

    // BMP: 'B', 'M' (0x42, 0x4D)
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return '.bmp';
    }

    return null;
  }

  /// Detects the DockFileType based on the file extension.
  DockFileType detectFileType(String filePathOrExtension) {
    final ext = filePathOrExtension.contains('.')
        ? p.extension(filePathOrExtension).toLowerCase()
        : '.$filePathOrExtension'.toLowerCase();

    switch (ext) {
      case '.pdf':
        return DockFileType.pdf;
      case '.ppt':
      case '.pptx':
      case '.key':
      case '.odp':
        return DockFileType.ppt;
      case '.xls':
      case '.xlsx':
      case '.csv':
      case '.numbers':
      case '.ods':
        return DockFileType.sheet;
      case '.doc':
      case '.docx':
      case '.pages':
      case '.odt':
      case '.rtf':
        return DockFileType.doc;
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.webp':
      case '.gif':
      case '.heic':
      case '.bmp':
        return DockFileType.image;
      case '.txt':
      case '.md':
      case '.log':
        return DockFileType.txt;
      default:
        return DockFileType.other;
    }
  }

  /// Normalizes a file path or URI into a clean absolute filesystem path.
  static String normalizePath(String rawPath) {
    var path = rawPath.trim();
    if (path.startsWith('file://')) {
      try {
        path = Uri.parse(path).toFilePath();
      } catch (_) {
        path = path.replaceFirst('file://', '');
      }
    }
    return path;
  }

  /// Copies an external file into the app's persistent documents directory.
  /// Returns the permanent local path, file size in bytes, and resolved file extension.
  Future<({String localPath, int sizeInBytes, String extension})>
      persistExternalFile({
    required String sourcePath,
    required String desiredFileName,
    Uint8List? sourceBytes,
  }) async {
    final dir = await _storageDirectory;
    final cleanSourcePath = normalizePath(sourcePath);
    final sourceFile = File(cleanSourcePath);
    final fileExists = cleanSourcePath.isNotEmpty && await sourceFile.exists();

    if (!fileExists && (sourceBytes == null || sourceBytes.isEmpty)) {
      throw FileSystemException('Source file does not exist', cleanSourcePath);
    }

    var ext = p.extension(desiredFileName).isNotEmpty
        ? p.extension(desiredFileName)
        : p.extension(cleanSourcePath);

    // If extension is missing, inspect magic bytes from file or sourceBytes
    if (ext.isEmpty || ext == '.') {
      try {
        Uint8List sample = Uint8List(0);
        if (fileExists) {
          final raf = await sourceFile.open();
          sample = await raf.read(32);
          await raf.close();
        } else if (sourceBytes != null && sourceBytes.isNotEmpty) {
          sample = sourceBytes.sublist(
              0, sourceBytes.length < 32 ? sourceBytes.length : 32);
        }
        final detected = detectExtensionFromBytes(sample);
        if (detected != null) {
          ext = detected;
        }
      } catch (_) {}
    }

    final baseNameWithoutExt = p.basenameWithoutExtension(desiredFileName);
    final sanitizedBase =
        baseNameWithoutExt.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final finalFileName = '${sanitizedBase}_$timestamp$ext';
    final destinationPath = p.join(dir.path, finalFileName);

    final int size;
    if (fileExists) {
      final copiedFile = await sourceFile.copy(destinationPath);
      size = await copiedFile.length();
    } else {
      final destFile = File(destinationPath);
      await destFile.writeAsBytes(sourceBytes!, flush: true);
      size = sourceBytes.length;
    }

    return (
      localPath: destinationPath,
      sizeInBytes: size,
      extension: ext,
    );
  }

  /// Writes raw image bytes (e.g. from camera capture) to persistent storage.
  Future<({String localPath, int sizeInBytes, String extension})>
      persistImageBytes({
    required Uint8List bytes,
    required String desiredFileName,
  }) async {
    final dir = await _storageDirectory;
    var ext = p.extension(desiredFileName).isNotEmpty
        ? p.extension(desiredFileName)
        : detectExtensionFromBytes(bytes) ?? '.jpg';

    final baseNameWithoutExt = p.basenameWithoutExtension(desiredFileName);
    final sanitizedBase =
        baseNameWithoutExt.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final finalFileName = '${sanitizedBase}_$timestamp$ext';
    final destinationPath = p.join(dir.path, finalFileName);

    final file = File(destinationPath);
    await file.writeAsBytes(bytes, flush: true);
    final size = await file.length();

    return (
      localPath: destinationPath,
      sizeInBytes: size,
      extension: ext,
    );
  }

  /// Deletes the local copy of a file if it exists.
  Future<bool> deletePersistentFile(String localPath) async {
    try {
      final cleanPath = normalizePath(localPath);
      final file = File(cleanPath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DockFileStorageService: Error deleting file: $e');
      }
    }
    return false;
  }
}
