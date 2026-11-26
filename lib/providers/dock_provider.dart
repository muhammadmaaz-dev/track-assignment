import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../models/dock_models.dart';
import '../services/dock_database_service.dart';
import '../services/dock_file_storage_service.dart';
import '../services/pdf_thumbnail_service.dart';

class DockState {
  final List<DockFolder> folders;
  final List<DockFile> files;
  final String searchQuery;
  final DockFilterCategory activeFilter;
  final bool isGridView;
  final bool isLoading;

  const DockState({
    this.folders = const [],
    this.files = const [],
    this.searchQuery = '',
    this.activeFilter = DockFilterCategory.all,
    this.isGridView = true,
    this.isLoading = false,
  });

  DockState copyWith({
    List<DockFolder>? folders,
    List<DockFile>? files,
    String? searchQuery,
    DockFilterCategory? activeFilter,
    bool? isGridView,
    bool? isLoading,
  }) {
    return DockState(
      folders: folders ?? this.folders,
      files: files ?? this.files,
      searchQuery: searchQuery ?? this.searchQuery,
      activeFilter: activeFilter ?? this.activeFilter,
      isGridView: isGridView ?? this.isGridView,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  /// Root level folders (folders without a parent)
  List<DockFolder> get rootFolders {
    return folders
        .where((f) => f.parentId == null || f.parentId!.isEmpty)
        .toList();
  }

  /// Direct subfolders of a given parent folder
  List<DockFolder> getSubfolders(String parentFolderId) {
    return folders.where((f) => f.parentId == parentFolderId).toList();
  }

  /// Traverses up parent relationships to return full path: [root, ..., current]
  List<DockFolder> getFolderPath(String folderId) {
    final List<DockFolder> path = [];
    String? currentId = folderId;
    final Set<String> visited = {};

    while (currentId != null && !visited.contains(currentId)) {
      visited.add(currentId);
      final folder = getFolderById(currentId);
      if (folder == null) break;
      path.insert(0, folder);
      currentId = folder.parentId;
    }
    return path;
  }

  /// Counts total recursive subfolders and files contained under a folder
  ({int subfolderCount, int fileCount}) countAllDescendants(String folderId) {
    final Set<String> allFolderIds = {folderId};
    final List<String> toProcess = [folderId];

    while (toProcess.isNotEmpty) {
      final current = toProcess.removeLast();
      for (final f in folders) {
        if (f.parentId == current && !allFolderIds.contains(f.id)) {
          allFolderIds.add(f.id);
          toProcess.add(f.id);
        }
      }
    }

    final totalSubfolders = allFolderIds.length - 1;
    final totalFiles = files
        .where((f) => f.folderId != null && allFolderIds.contains(f.folderId!))
        .length;
    return (subfolderCount: totalSubfolders, fileCount: totalFiles);
  }

  /// Folders matching current search query and filter
  List<DockFolder> get filteredFolders {
    if (activeFilter != DockFilterCategory.all &&
        activeFilter != DockFilterCategory.folders) {
      return const [];
    }

    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return rootFolders;
    }

    return folders.where((f) {
      final nameMatches = f.name.toLowerCase().contains(query);
      final codeMatches = f.code?.toLowerCase().contains(query) ?? false;
      return nameMatches || codeMatches;
    }).toList();
  }

  /// Files matching current search query and filter
  List<DockFile> get filteredFiles {
    if (activeFilter == DockFilterCategory.folders) {
      return const [];
    }

    Iterable<DockFile> list = files;

    // Filter by category
    switch (activeFilter) {
      case DockFilterCategory.pdf:
        list = list.where((f) => f.fileType == DockFileType.pdf);
        break;
      case DockFilterCategory.ppt:
        list = list.where((f) => f.fileType == DockFileType.ppt);
        break;
      case DockFilterCategory.sheets:
        list = list.where((f) => f.fileType == DockFileType.sheet);
        break;
      case DockFilterCategory.images:
        list = list.where((f) => f.fileType == DockFileType.image);
        break;
      case DockFilterCategory.all:
      case DockFilterCategory.folders:
        break;
    }

    // Filter by search query
    final query = searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list.where((f) {
        final nameMatches = f.name.toLowerCase().contains(query);
        final folder = getFolderById(f.folderId);
        final folderNameMatches =
            folder?.name.toLowerCase().contains(query) ?? false;
        return nameMatches || folderNameMatches;
      });
    }

    return list.toList();
  }

  /// Recent files for dashboard
  List<DockFile> get recentFiles {
    return filteredFiles.take(15).toList();
  }

  DockFolder? getFolderById(String? folderId) {
    if (folderId == null || folderId.isEmpty) return null;
    try {
      return folders.firstWhere((f) => f.id == folderId);
    } catch (_) {
      return null;
    }
  }

  List<DockFile> getFilesForFolder(String folderId) {
    return files.where((f) => f.folderId == folderId).toList();
  }
}

class DockNotifier extends Notifier<DockState> {
  late final DockDatabaseService _dbService;
  late final DockFileStorageService _storageService;

  @override
  DockState build() {
    _dbService = DockDatabaseService.instance;
    _storageService = DockFileStorageService.instance;
    Future.microtask(() => loadData());
    return const DockState(isLoading: true);
  }

  Future<void> loadData() async {
    try {
      final folders = await _dbService.getFolders();
      final files = await _dbService.getAllFiles();

      // Check for any files that need healing (missing thumbnail, misclassified, or missing extension)
      final List<DockFile> healedFiles = [];
      bool hasHealedAny = false;

      for (final file in files) {
        var currentFile = file;
        var modified = false;

        final cleanLocalPath =
            DockFileStorageService.normalizePath(currentFile.localPath);
        final fileOnDisk = File(cleanLocalPath);

        // 1. If fileType is other or extension is empty, attempt to heal from disk bytes or filename
        if (currentFile.fileType == DockFileType.other ||
            currentFile.fileExtension.isEmpty) {
          String? detectedExt;
          if (p.extension(currentFile.name).isNotEmpty) {
            detectedExt = p.extension(currentFile.name);
          } else if (fileOnDisk.existsSync()) {
            try {
              final raf = fileOnDisk.openSync();
              final header = raf.readSync(32);
              raf.closeSync();
              detectedExt =
                  DockFileStorageService.detectExtensionFromBytes(header);
            } catch (_) {}
          }

          if (detectedExt != null && detectedExt.isNotEmpty) {
            final newType = _storageService.detectFileType(detectedExt);
            currentFile = currentFile.copyWith(
              fileExtension: detectedExt,
              fileType: newType,
              name: currentFile.name.contains('.')
                  ? currentFile.name
                  : '${currentFile.name}$detectedExt',
            );
            modified = true;
          }
        }

        // 2. If it's an image and thumbnailPath is missing or doesn't exist, set to localPath
        if (currentFile.fileType == DockFileType.image) {
          final thumbClean = currentFile.thumbnailPath != null
              ? DockFileStorageService.normalizePath(currentFile.thumbnailPath!)
              : null;
          final thumbExists =
              thumbClean != null && File(thumbClean).existsSync();
          if (!thumbExists) {
            currentFile =
                currentFile.copyWith(thumbnailPath: currentFile.localPath);
            modified = true;
          }
        }

        // 3. If it's a PDF and thumbnailPath is missing or doesn't exist, attempt generation
        if (currentFile.fileType == DockFileType.pdf) {
          final thumbClean = currentFile.thumbnailPath != null
              ? DockFileStorageService.normalizePath(currentFile.thumbnailPath!)
              : null;
          final thumbExists =
              thumbClean != null && File(thumbClean).existsSync();
          if (!thumbExists && fileOnDisk.existsSync()) {
            final thumbPath =
                await PdfThumbnailService.instance.generateOrExtractThumbnail(
              pdfPath: currentFile.localPath,
              fileId: currentFile.id,
            );
            if (thumbPath != null) {
              currentFile = currentFile.copyWith(thumbnailPath: thumbPath);
              modified = true;
            }
          }
        }

        if (modified) {
          await _dbService.updateFile(currentFile);
          hasHealedAny = true;
        }
        healedFiles.add(currentFile);
      }

      state = state.copyWith(
        folders: folders,
        files: hasHealedAny ? healedFiles : files,
        isLoading: false,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('DockNotifier: loadData error: $e');
      state = state.copyWith(isLoading: false);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setActiveFilter(DockFilterCategory filter) {
    state = state.copyWith(activeFilter: filter);
  }

  void toggleViewMode() {
    state = state.copyWith(isGridView: !state.isGridView);
  }

  // ==================== FOLDER OPERATIONS ====================

  Future<DockFolder> createFolder({
    required String name,
    String? code,
    required int colorValue,
    required String iconKey,
    String? parentId,
  }) async {
    final now = DateTime.now();
    final folder = DockFolder(
      id: 'folder_${now.millisecondsSinceEpoch}',
      parentId: parentId,
      name: name.trim(),
      code: code?.trim().isNotEmpty == true ? code!.trim() : null,
      colorValue: colorValue,
      iconKey: iconKey,
      isPinned: false,
      createdAt: now,
      updatedAt: now,
      itemCount: 0,
    );

    await _dbService.insertFolder(folder);
    await loadData();
    return folder;
  }

  Future<void> updateFolder(DockFolder folder) async {
    final updated = folder.copyWith(updatedAt: DateTime.now());
    await _dbService.updateFolder(updated);
    await loadData();
  }

  Future<void> togglePinFolder(String folderId) async {
    await _dbService.togglePinFolder(folderId);
    await loadData();
  }

  Future<void> deleteFolder(
    String folderId, {
    bool deleteContainedFiles = false,
  }) async {
    await _dbService.deleteFolder(
      folderId,
      deleteContainedFiles: deleteContainedFiles,
    );
    await loadData();
  }

  // ==================== FILE OPERATIONS ====================

  Future<List<DockFile>> importFiles({
    List<String>? sourcePaths,
    List<({String? path, String name, Uint8List? bytes})>? fileItems,
    String? targetFolderId,
  }) async {
    final List<DockFile> newFiles = [];
    final now = DateTime.now();

    final List<({String? path, String name, Uint8List? bytes})> items = [];
    if (fileItems != null && fileItems.isNotEmpty) {
      items.addAll(fileItems);
    } else if (sourcePaths != null && sourcePaths.isNotEmpty) {
      for (final src in sourcePaths) {
        final originalFileName = src.split(RegExp(r'[\\/]')).last;
        items.add((path: src, name: originalFileName, bytes: null));
      }
    }

    for (final item in items) {
      try {
        final persisted = await _storageService.persistExternalFile(
          sourcePath: item.path ?? '',
          desiredFileName: item.name,
          sourceBytes: item.bytes,
        );
        var fileType = _storageService.detectFileType(persisted.extension);
        final fileId = 'file_${DateTime.now().microsecondsSinceEpoch}';

        // Check if magic bytes reveal image/pdf even if extension was generic
        if (fileType == DockFileType.other) {
          final fileOnDisk = File(persisted.localPath);
          if (await fileOnDisk.exists()) {
            final raf = await fileOnDisk.open();
            final header = await raf.read(32);
            await raf.close();
            final detectedExt =
                DockFileStorageService.detectExtensionFromBytes(header);
            if (detectedExt != null) {
              fileType = _storageService.detectFileType(detectedExt);
            }
          }
        }

        String? thumbnailPath;
        if (fileType == DockFileType.image) {
          thumbnailPath = persisted.localPath;
        } else if (fileType == DockFileType.pdf) {
          thumbnailPath =
              await PdfThumbnailService.instance.generateOrExtractThumbnail(
            pdfPath: persisted.localPath,
            fileId: fileId,
          );
        }

        final dockFile = DockFile(
          id: fileId,
          folderId: targetFolderId,
          name: item.name,
          originalPath: item.path,
          localPath: persisted.localPath,
          thumbnailPath: thumbnailPath,
          fileType: fileType,
          fileExtension: persisted.extension,
          sizeInBytes: persisted.sizeInBytes,
          createdAt: now,
          updatedAt: now,
        );

        newFiles.add(dockFile);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('DockNotifier: importFile error for ${item.name}: $e');
        }
      }
    }

    if (newFiles.isNotEmpty) {
      await _dbService.insertFiles(newFiles);
      await loadData();
    }

    return newFiles;
  }

  Future<DockFile?> saveScannedNote({
    required Uint8List bytes,
    required String fileName,
    String? targetFolderId,
  }) async {
    try {
      final now = DateTime.now();
      final persisted = await _storageService.persistImageBytes(
        bytes: bytes,
        desiredFileName: fileName,
      );

      final fileType = _storageService.detectFileType(persisted.extension);
      final fileId = 'note_${DateTime.now().microsecondsSinceEpoch}';

      final dockFile = DockFile(
        id: fileId,
        folderId: targetFolderId,
        name: fileName.endsWith(persisted.extension)
            ? fileName
            : '$fileName${persisted.extension}',
        originalPath: null,
        localPath: persisted.localPath,
        thumbnailPath: persisted.localPath,
        fileType: fileType,
        fileExtension: persisted.extension,
        sizeInBytes: persisted.sizeInBytes,
        createdAt: now,
        updatedAt: now,
      );

      await _dbService.insertFile(dockFile);
      await loadData();
      return dockFile;
    } catch (e) {
      if (kDebugMode) debugPrint('DockNotifier: saveScannedNote error: $e');
      return null;
    }
  }

  Future<void> renameFile(String fileId, String newName) async {
    await _dbService.renameFile(fileId, newName.trim());
    await loadData();
  }

  Future<void> moveFile(String fileId, String? targetFolderId) async {
    await _dbService.moveFileToFolder(fileId, targetFolderId);
    await loadData();
  }

  Future<void> deleteFile(String fileId) async {
    await _dbService.deleteFile(fileId);
    await loadData();
  }
}

final dockNotifierProvider =
    NotifierProvider<DockNotifier, DockState>(DockNotifier.new);
