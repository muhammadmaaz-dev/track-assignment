import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum DockFileType {
  pdf,
  ppt,
  doc,
  sheet,
  image,
  txt,
  other,
}

enum DockFilterCategory {
  all,
  folders,
  pdf,
  ppt,
  sheets,
  images,
}

class DockFolder {
  final String id;
  final String? parentId;
  final String name;
  final String? code;
  final int colorValue;
  final String iconKey;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int itemCount;

  const DockFolder({
    required this.id,
    this.parentId,
    required this.name,
    this.code,
    required this.colorValue,
    required this.iconKey,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
    this.itemCount = 0,
  });

  Color get color => Color(colorValue);

  IconData get iconData {
    switch (iconKey) {
      case 'book':
        return CupertinoIcons.book_fill;
      case 'code':
        return Icons.code_rounded;
      case 'database':
        return Icons.storage_rounded;
      case 'cpu':
        return Icons.memory_rounded;
      case 'flask':
        return Icons.science_rounded;
      case 'briefcase':
        return Icons.work_rounded;
      case 'folder':
      default:
        return CupertinoIcons.folder_fill;
    }
  }

  String get formattedUpdatedTime {
    final now = DateTime.now();
    final diff = now.difference(updatedAt);
    if (diff.inMinutes < 1) {
      return 'Just now';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return DateFormat('MMM d').format(updatedAt);
    }
  }

  DockFolder copyWith({
    String? id,
    String? parentId,
    bool clearParentId = false,
    String? name,
    String? code,
    int? colorValue,
    String? iconKey,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? itemCount,
  }) {
    return DockFolder(
      id: id ?? this.id,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      name: name ?? this.name,
      code: code ?? this.code,
      colorValue: colorValue ?? this.colorValue,
      iconKey: iconKey ?? this.iconKey,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      itemCount: itemCount ?? this.itemCount,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'parentId': parentId,
      'name': name,
      'code': code,
      'colorValue': colorValue,
      'iconKey': iconKey,
      'isPinned': isPinned ? 1 : 0,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory DockFolder.fromMap(Map<String, dynamic> map, {int itemCount = 0}) {
    return DockFolder(
      id: map['id'] as String,
      parentId: map['parentId'] as String?,
      name: map['name'] as String,
      code: map['code'] as String?,
      colorValue: map['colorValue'] as int? ?? 0xFF0A84FF,
      iconKey: map['iconKey'] as String? ?? 'folder',
      isPinned: (map['isPinned'] as int? ?? 0) == 1,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
      itemCount: itemCount,
    );
  }
}

class DockFile {
  final String id;
  final String? folderId;
  final String name;
  final String? originalPath;
  final String localPath;
  final String? thumbnailPath;
  final DockFileType fileType;
  final String fileExtension;
  final int sizeInBytes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const DockFile({
    required this.id,
    this.folderId,
    required this.name,
    this.originalPath,
    required this.localPath,
    this.thumbnailPath,
    required this.fileType,
    required this.fileExtension,
    required this.sizeInBytes,
    required this.createdAt,
    required this.updatedAt,
  });

  String get formattedSize {
    if (sizeInBytes < 1024) {
      return '$sizeInBytes B';
    } else if (sizeInBytes < 1024 * 1024) {
      return '${(sizeInBytes / 1024).toStringAsFixed(1)} KB';
    } else if (sizeInBytes < 1024 * 1024 * 1024) {
      return '${(sizeInBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(sizeInBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }

  String get formattedDate {
    return DateFormat('MMM d, yyyy').format(updatedAt);
  }

  String get relativeTime {
    final now = DateTime.now();
    final diff = now.difference(updatedAt);
    if (diff.inMinutes < 1) {
      return 'Just now';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return DateFormat('MMM d').format(updatedAt);
    }
  }

  String get typeBadgeText {
    switch (fileType) {
      case DockFileType.pdf:
        return 'PDF';
      case DockFileType.ppt:
        return 'PPT';
      case DockFileType.sheet:
        return 'XLS';
      case DockFileType.doc:
        return 'DOC';
      case DockFileType.image:
        return 'IMG';
      case DockFileType.txt:
        return 'TXT';
      case DockFileType.other:
        return fileExtension.replaceAll('.', '').toUpperCase().isNotEmpty
            ? fileExtension.replaceAll('.', '').toUpperCase()
            : 'FILE';
    }
  }

  Color get badgeColor {
    switch (fileType) {
      case DockFileType.pdf:
        return const Color(0xFFFF453A); // Red tint
      case DockFileType.ppt:
        return const Color(0xFFFF9F0A); // Orange tint
      case DockFileType.sheet:
        return const Color(0xFF30D158); // Green tint
      case DockFileType.doc:
        return const Color(0xFF0A84FF); // Blue tint
      case DockFileType.image:
        return const Color(0xFFBF5AF2); // Purple tint
      case DockFileType.txt:
        return const Color(0xFF64D2FF); // Cyan tint
      case DockFileType.other:
        return const Color(0xFF8E8E93); // Slate gray
    }
  }

  IconData get badgeIcon {
    switch (fileType) {
      case DockFileType.pdf:
        return CupertinoIcons.doc_text_fill;
      case DockFileType.ppt:
        return Icons.slideshow_rounded;
      case DockFileType.sheet:
        return Icons.table_chart_rounded;
      case DockFileType.doc:
        return Icons.description_rounded;
      case DockFileType.image:
        return Icons.image_rounded;
      case DockFileType.txt:
        return Icons.text_snippet_rounded;
      case DockFileType.other:
        return Icons.insert_drive_file_rounded;
    }
  }

  DockFile copyWith({
    String? id,
    String? folderId,
    String? name,
    String? originalPath,
    String? localPath,
    String? thumbnailPath,
    DockFileType? fileType,
    String? fileExtension,
    int? sizeInBytes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DockFile(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      name: name ?? this.name,
      originalPath: originalPath ?? this.originalPath,
      localPath: localPath ?? this.localPath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      fileType: fileType ?? this.fileType,
      fileExtension: fileExtension ?? this.fileExtension,
      sizeInBytes: sizeInBytes ?? this.sizeInBytes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'folderId': folderId,
      'name': name,
      'originalPath': originalPath,
      'localPath': localPath,
      'thumbnailPath': thumbnailPath,
      'fileType': fileType.name,
      'fileExtension': fileExtension,
      'sizeInBytes': sizeInBytes,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory DockFile.fromMap(Map<String, dynamic> map) {
    return DockFile(
      id: map['id'] as String,
      folderId: map['folderId'] as String?,
      name: map['name'] as String,
      originalPath: map['originalPath'] as String?,
      localPath: map['localPath'] as String,
      thumbnailPath: map['thumbnailPath'] as String?,
      fileType: DockFileType.values.firstWhere(
        (e) => e.name == map['fileType'],
        orElse: () => DockFileType.other,
      ),
      fileExtension: map['fileExtension'] as String? ?? '',
      sizeInBytes: map['sizeInBytes'] as int? ?? 0,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
    );
  }
}
