import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/dock_models.dart';
import 'dock_file_storage_service.dart';

class DockDatabaseService {
  static final DockDatabaseService instance = DockDatabaseService._init();
  static Database? _database;

  final ValueNotifier<bool> onDockDataChanged = ValueNotifier(false);

  DockDatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('dock.db');
    return _database!;
  }

  void _notifyListeners() {
    onDockDataChanged.value = !onDockDataChanged.value;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 3,
      onCreate: _createDB,
      onUpgrade: _onUpgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE dock_folders (
        id TEXT PRIMARY KEY,
        parentId TEXT,
        name TEXT NOT NULL,
        code TEXT,
        colorValue INTEGER NOT NULL,
        iconKey TEXT NOT NULL,
        isPinned INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE dock_files (
        id TEXT PRIMARY KEY,
        folderId TEXT,
        name TEXT NOT NULL,
        originalPath TEXT,
        localPath TEXT NOT NULL,
        thumbnailPath TEXT,
        fileType TEXT NOT NULL,
        fileExtension TEXT NOT NULL,
        sizeInBytes INTEGER NOT NULL,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    // Create index for fast folder-based file queries
    await db.execute('''
      CREATE INDEX idx_dock_files_folder ON dock_files(folderId)
    ''');

    // Create index for fast parent-child folder queries
    await db.execute('''
      CREATE INDEX idx_dock_folders_parent ON dock_folders(parentId)
    ''');
  }

  Future<void> _onUpgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE dock_folders ADD COLUMN parentId TEXT');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_dock_folders_parent ON dock_folders(parentId)',
      );
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE dock_files ADD COLUMN thumbnailPath TEXT');
      } catch (_) {}
    }
  }

  // ==================== FOLDERS ====================

  Future<void> insertFolder(DockFolder folder) async {
    final db = await database;
    await db.insert(
      'dock_folders',
      folder.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    if (folder.parentId != null && folder.parentId!.isNotEmpty) {
      await db.update(
        'dock_folders',
        {'updatedAt': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [folder.parentId],
      );
    }

    _notifyListeners();
  }

  Future<List<DockFolder>> getFolders() async {
    try {
      final db = await database;
      // Fetch folders ordered by pinned first, then newest updated
      final folderMaps = await db.query(
        'dock_folders',
        orderBy: 'isPinned DESC, updatedAt DESC',
      );

      // Fetch file item counts per folder
      final countResults = await db.rawQuery('''
        SELECT folderId, COUNT(*) as count 
        FROM dock_files 
        WHERE folderId IS NOT NULL 
        GROUP BY folderId
      ''');

      // Fetch child folder counts per folder
      final subfolderCountResults = await db.rawQuery('''
        SELECT parentId, COUNT(*) as count 
        FROM dock_folders 
        WHERE parentId IS NOT NULL 
        GROUP BY parentId
      ''');

      final Map<String, int> counts = {};
      for (final row in countResults) {
        final fid = row['folderId'] as String;
        counts[fid] = (counts[fid] ?? 0) + (row['count'] as int? ?? 0);
      }
      for (final row in subfolderCountResults) {
        final pid = row['parentId'] as String;
        counts[pid] = (counts[pid] ?? 0) + (row['count'] as int? ?? 0);
      }

      return folderMaps.map((map) {
        final id = map['id'] as String;
        return DockFolder.fromMap(map, itemCount: counts[id] ?? 0);
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('DockDatabaseService: getFolders error: $e');
      return [];
    }
  }

  Future<DockFolder?> getFolderById(String id) async {
    try {
      final db = await database;
      final maps = await db.query(
        'dock_folders',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (maps.isEmpty) return null;

      final countResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM dock_files WHERE folderId = ?',
        [id],
      );
      final subfolderCountResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM dock_folders WHERE parentId = ?',
        [id],
      );

      final fileCount = countResult.isNotEmpty
          ? (countResult.first['count'] as int? ?? 0)
          : 0;
      final subfolderCount = subfolderCountResult.isNotEmpty
          ? (subfolderCountResult.first['count'] as int? ?? 0)
          : 0;

      return DockFolder.fromMap(
        maps.first,
        itemCount: fileCount + subfolderCount,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('DockDatabaseService: getFolderById error: $e');
      return null;
    }
  }

  Future<int> updateFolder(DockFolder folder) async {
    final db = await database;
    final count = await db.update(
      'dock_folders',
      folder.toMap(),
      where: 'id = ?',
      whereArgs: [folder.id],
    );
    _notifyListeners();
    return count;
  }

  Future<void> togglePinFolder(String id) async {
    final db = await database;
    final folder = await getFolderById(id);
    if (folder == null) return;

    await db.update(
      'dock_folders',
      {
        'isPinned': folder.isPinned ? 0 : 1,
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    _notifyListeners();
  }

  Future<List<String>> getAllDescendantFolderIds(String rootFolderId) async {
    try {
      final db = await database;
      final List<String> descendantIds = [];
      final List<String> toProcess = [rootFolderId];

      while (toProcess.isNotEmpty) {
        final currentId = toProcess.removeLast();
        final childFolders = await db.query(
          'dock_folders',
          columns: ['id'],
          where: 'parentId = ?',
          whereArgs: [currentId],
        );
        for (final row in childFolders) {
          final childId = row['id'] as String;
          descendantIds.add(childId);
          toProcess.add(childId);
        }
      }
      return descendantIds;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DockDatabaseService: getAllDescendantFolderIds error: $e');
      }
      return [];
    }
  }

  Future<void> deleteFolder(
    String id, {
    bool deleteContainedFiles = false,
  }) async {
    final db = await database;
    final allFolderIds = [id, ...await getAllDescendantFolderIds(id)];

    if (deleteContainedFiles) {
      // Find all files in folder and any descendant subfolders to delete local storage copies
      for (final fId in allFolderIds) {
        final files = await getFilesByFolderId(fId);
        for (final file in files) {
          await DockFileStorageService.instance
              .deletePersistentFile(file.localPath);
          if (file.thumbnailPath != null) {
            await DockFileStorageService.instance
                .deletePersistentFile(file.thumbnailPath!);
          }
        }
        await db.delete('dock_files', where: 'folderId = ?', whereArgs: [fId]);
      }
    } else {
      // Unlink files so they become uncategorized instead of deleted
      for (final fId in allFolderIds) {
        await db.update(
          'dock_files',
          {'folderId': null},
          where: 'folderId = ?',
          whereArgs: [fId],
        );
      }
    }

    for (final fId in allFolderIds) {
      await db.delete('dock_folders', where: 'id = ?', whereArgs: [fId]);
    }
    _notifyListeners();
  }

  // ==================== FILES ====================

  Future<void> insertFile(DockFile file) async {
    final db = await database;
    await db.insert(
      'dock_files',
      file.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    // Update folder's updatedAt timestamp if file belongs to a folder
    if (file.folderId != null && file.folderId!.isNotEmpty) {
      await db.update(
        'dock_folders',
        {'updatedAt': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [file.folderId],
      );
    }

    _notifyListeners();
  }

  Future<void> insertFiles(List<DockFile> files) async {
    if (files.isEmpty) return;
    final db = await database;
    final batch = db.batch();

    final touchedFolders = <String>{};
    for (final file in files) {
      batch.insert(
        'dock_files',
        file.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (file.folderId != null && file.folderId!.isNotEmpty) {
        touchedFolders.add(file.folderId!);
      }
    }

    final nowStr = DateTime.now().toIso8601String();
    for (final folderId in touchedFolders) {
      batch.update(
        'dock_folders',
        {'updatedAt': nowStr},
        where: 'id = ?',
        whereArgs: [folderId],
      );
    }

    await batch.commit(noResult: true);
    _notifyListeners();
  }

  Future<List<DockFile>> getAllFiles() async {
    try {
      final db = await database;
      final maps = await db.query(
        'dock_files',
        orderBy: 'updatedAt DESC',
      );
      return maps.map((m) => DockFile.fromMap(m)).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('DockDatabaseService: getAllFiles error: $e');
      return [];
    }
  }

  Future<List<DockFile>> getFilesByFolderId(String? folderId) async {
    try {
      final db = await database;
      final List<Map<String, dynamic>> maps;
      if (folderId == null || folderId.isEmpty) {
        maps = await db.query(
          'dock_files',
          where: 'folderId IS NULL OR folderId = ""',
          orderBy: 'updatedAt DESC',
        );
      } else {
        maps = await db.query(
          'dock_files',
          where: 'folderId = ?',
          whereArgs: [folderId],
          orderBy: 'updatedAt DESC',
        );
      }
      return maps.map((m) => DockFile.fromMap(m)).toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DockDatabaseService: getFilesByFolderId error: $e');
      }
      return [];
    }
  }

  Future<int> updateFile(DockFile file) async {
    final db = await database;
    final count = await db.update(
      'dock_files',
      file.toMap(),
      where: 'id = ?',
      whereArgs: [file.id],
    );
    _notifyListeners();
    return count;
  }

  Future<void> renameFile(String id, String newName) async {
    final db = await database;
    await db.update(
      'dock_files',
      {
        'name': newName,
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    _notifyListeners();
  }

  Future<void> moveFileToFolder(String id, String? targetFolderId) async {
    final db = await database;
    await db.update(
      'dock_files',
      {
        'folderId': (targetFolderId == null || targetFolderId.isEmpty)
            ? null
            : targetFolderId,
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    _notifyListeners();
  }

  Future<void> deleteFile(String id) async {
    final db = await database;
    final maps = await db.query(
      'dock_files',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isNotEmpty) {
      final file = DockFile.fromMap(maps.first);
      await DockFileStorageService.instance.deletePersistentFile(file.localPath);
      if (file.thumbnailPath != null) {
        await DockFileStorageService.instance
            .deletePersistentFile(file.thumbnailPath!);
      }
    }
    await db.delete('dock_files', where: 'id = ?', whereArgs: [id]);
    _notifyListeners();
  }

  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
