import 'dart:typed_data';
import 'package:assignment_tracker/models/dock_models.dart';
import 'package:assignment_tracker/providers/dock_provider.dart';
import 'package:assignment_tracker/screens/dock_screen.dart';
import 'package:assignment_tracker/screens/folder_detail_screen.dart';
import 'package:assignment_tracker/services/dock_file_storage_service.dart';
import 'package:assignment_tracker/widgets/dock/dock_file_preview_card.dart';
import 'package:assignment_tracker/widgets/dock/new_folder_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Dock Models & Serialization Unit Tests', () {
    test('DockFolder serialization and getters', () {
      final now = DateTime(2026, 11, 22, 10, 30);
      final folder = DockFolder(
        id: 'f1',
        name: 'Operating Systems',
        code: 'CS301',
        colorValue: 0xFF0A84FF,
        iconKey: 'cpu',
        isPinned: true,
        createdAt: now,
        updatedAt: now,
        itemCount: 8,
      );

      expect(folder.name, 'Operating Systems');
      expect(folder.code, 'CS301');
      expect(folder.color, const Color(0xFF0A84FF));
      expect(folder.iconData, Icons.memory_rounded);
      expect(folder.isPinned, isTrue);
      expect(folder.itemCount, 8);
      expect(folder.parentId, isNull);

      final map = folder.toMap();
      expect(map['id'], 'f1');
      expect(map['parentId'], isNull);
      expect(map['name'], 'Operating Systems');
      expect(map['code'], 'CS301');
      expect(map['isPinned'], 1);

      final fromMap = DockFolder.fromMap(map, itemCount: 8);
      expect(fromMap.id, 'f1');
      expect(fromMap.parentId, isNull);
      expect(fromMap.name, 'Operating Systems');
      expect(fromMap.isPinned, isTrue);
      expect(fromMap.itemCount, 8);

      // Test subfolder serialization
      final subfolder = folder.copyWith(
        id: 'sub1',
        parentId: 'f1',
        name: 'Lab Exercises',
      );
      expect(subfolder.parentId, 'f1');
      expect(subfolder.name, 'Lab Exercises');

      final subMap = subfolder.toMap();
      expect(subMap['id'], 'sub1');
      expect(subMap['parentId'], 'f1');

      final fromSubMap = DockFolder.fromMap(subMap);
      expect(fromSubMap.id, 'sub1');
      expect(fromSubMap.parentId, 'f1');
      expect(fromSubMap.name, 'Lab Exercises');
    });

    test('DockFile serialization and badges', () {
      final now = DateTime(2026, 11, 22, 14, 0);
      final pdfFile = DockFile(
        id: 'file_1',
        folderId: 'f1',
        name: 'Lecture_01_Introduction.pdf',
        originalPath: '/downloads/Lecture_01_Introduction.pdf',
        localPath: '/app/docs/Lecture_01_Introduction.pdf',
        fileType: DockFileType.pdf,
        fileExtension: '.pdf',
        sizeInBytes: 2500000,
        createdAt: now,
        updatedAt: now,
      );

      expect(pdfFile.typeBadgeText, 'PDF');
      expect(pdfFile.badgeColor, const Color(0xFFFF453A));
      expect(pdfFile.badgeIcon, CupertinoIcons.doc_text_fill);
      expect(pdfFile.formattedSize, contains('MB'));

      final map = pdfFile.toMap();
      expect(map['thumbnailPath'], isNull);
      final fromMap = DockFile.fromMap(map);
      expect(fromMap.id, 'file_1');
      expect(fromMap.name, 'Lecture_01_Introduction.pdf');
      expect(fromMap.fileType, DockFileType.pdf);
      expect(fromMap.sizeInBytes, 2500000);
      expect(fromMap.thumbnailPath, isNull);

      final withThumb = pdfFile.copyWith(thumbnailPath: '/storage/thumb.jpg');
      expect(withThumb.thumbnailPath, '/storage/thumb.jpg');
      expect(withThumb.toMap()['thumbnailPath'], '/storage/thumb.jpg');
      expect(DockFile.fromMap(withThumb.toMap()).thumbnailPath,
          '/storage/thumb.jpg');
    });

    test('DockFileStorageService detects file types correctly', () {
      final service = DockFileStorageService.instance;
      expect(service.detectFileType('notes.pdf'), DockFileType.pdf);
      expect(service.detectFileType('slides.pptx'), DockFileType.ppt);
      expect(service.detectFileType('presentation.ppt'), DockFileType.ppt);
      expect(service.detectFileType('grades.xlsx'), DockFileType.sheet);
      expect(service.detectFileType('data.csv'), DockFileType.sheet);
      expect(service.detectFileType('assignment.docx'), DockFileType.doc);
      expect(service.detectFileType('whiteboard.jpg'), DockFileType.image);
      expect(service.detectFileType('diagram.png'), DockFileType.image);
      expect(service.detectFileType('diagram.webp'), DockFileType.image);
      expect(service.detectFileType('readme.txt'), DockFileType.txt);
      expect(service.detectFileType('archive.zip'), DockFileType.other);
    });

    test('DockFileStorageService detects extension from binary magic bytes', () {
      // JPEG SOI: 0xFF, 0xD8, 0xFF
      final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      expect(DockFileStorageService.detectExtensionFromBytes(jpegBytes), '.jpg');

      // PNG: 0x89, 0x50, 0x4E, 0x47
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
      expect(DockFileStorageService.detectExtensionFromBytes(pngBytes), '.png');

      // PDF: 0x25, 0x50, 0x44, 0x46 ('%PDF')
      final pdfBytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);
      expect(DockFileStorageService.detectExtensionFromBytes(pdfBytes), '.pdf');

      // WebP: RIFF ... WEBP
      final webpBytes = Uint8List.fromList([
        0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50
      ]);
      expect(DockFileStorageService.detectExtensionFromBytes(webpBytes), '.webp');

      // GIF: GIF
      final gifBytes = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(DockFileStorageService.detectExtensionFromBytes(gifBytes), '.gif');

      // Unknown bytes
      final unknownBytes = Uint8List.fromList([0x00, 0x11, 0x22, 0x33]);
      expect(DockFileStorageService.detectExtensionFromBytes(unknownBytes), isNull);
    });
  });

  group('DockState Filtering & Search Logic Unit Tests', () {
    final now = DateTime.now();
    final f1 = DockFolder(
      id: 'f1',
      name: 'Advanced Database Systems',
      code: 'CS402',
      colorValue: 0xFF0A84FF,
      iconKey: 'database',
      isPinned: true,
      createdAt: now,
      updatedAt: now,
    );
    final f2 = DockFolder(
      id: 'f2',
      name: 'Computer Networks',
      code: 'CS403',
      colorValue: 0xFF30D158,
      iconKey: 'code',
      isPinned: false,
      createdAt: now,
      updatedAt: now,
    );

    final file1 = DockFile(
      id: 'doc1',
      folderId: 'f1',
      name: 'SQL_Query_Optimization.pdf',
      localPath: '/local/doc1.pdf',
      fileType: DockFileType.pdf,
      fileExtension: '.pdf',
      sizeInBytes: 1048576,
      createdAt: now,
      updatedAt: now,
    );

    final file2 = DockFile(
      id: 'doc2',
      folderId: 'f2',
      name: 'Network_Topology_Slides.pptx',
      localPath: '/local/doc2.pptx',
      fileType: DockFileType.ppt,
      fileExtension: '.pptx',
      sizeInBytes: 3000000,
      createdAt: now,
      updatedAt: now,
    );

    test('Filters folders and files by search query', () {
      final state = DockState(
        folders: [f1, f2],
        files: [file1, file2],
        searchQuery: 'Database',
      );

      expect(state.filteredFolders.length, 1);
      expect(state.filteredFolders.first.name, 'Advanced Database Systems');
      expect(state.filteredFiles.length, 1);
    });

    test('Hierarchy helpers: rootFolders, getSubfolders, getFolderPath, countAllDescendants', () {
      final root1 = DockFolder(
        id: 'root_1',
        name: 'Physics',
        colorValue: 0xFF0A84FF,
        iconKey: 'folder',
        createdAt: now,
        updatedAt: now,
      );
      final sub1 = DockFolder(
        id: 'sub_1',
        parentId: 'root_1',
        name: 'Photos',
        colorValue: 0xFF30D158,
        iconKey: 'folder',
        createdAt: now,
        updatedAt: now,
      );
      final subSub1 = DockFolder(
        id: 'sub_sub_1',
        parentId: 'sub_1',
        name: 'Lab 1',
        colorValue: 0xFFFF9F0A,
        iconKey: 'flask',
        createdAt: now,
        updatedAt: now,
      );

      final f1 = DockFile(
        id: 'f_doc1',
        folderId: 'sub_sub_1',
        name: 'Experiment.pdf',
        localPath: '/p/exp.pdf',
        fileType: DockFileType.pdf,
        fileExtension: '.pdf',
        sizeInBytes: 500,
        createdAt: now,
        updatedAt: now,
      );

      final state = DockState(
        folders: [root1, sub1, subSub1],
        files: [f1],
      );

      // Root folders only contains folders without parentId
      expect(state.rootFolders.map((f) => f.id).toList(), ['root_1']);

      // Direct subfolders
      expect(state.getSubfolders('root_1').map((f) => f.id).toList(), ['sub_1']);
      expect(state.getSubfolders('sub_1').map((f) => f.id).toList(), ['sub_sub_1']);
      expect(state.getSubfolders('sub_sub_1'), isEmpty);

      // Path breadcrumbs
      final path = state.getFolderPath('sub_sub_1');
      expect(path.map((f) => f.name).toList(), ['Physics', 'Photos', 'Lab 1']);

      // Recursive descendant count
      final rootCounts = state.countAllDescendants('root_1');
      expect(rootCounts.subfolderCount, 2);
      expect(rootCounts.fileCount, 1);
    });
  });

  group('DockScreen & FolderDetailScreen Widget Tests', () {
    testWidgets('DockScreen renders minimal clean header and empty state',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => const MaterialApp(
            home: DockScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Dock'), findsOneWidget);
      expect(find.text('No folders yet'), findsOneWidget);
      expect(find.text('Tap the + button to create a folder'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    });

    testWidgets('Tapping FAB opens New Folder bottom sheet asking for name, color, and icon',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => const MaterialApp(
            home: DockScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final fabFinder = find.byIcon(Icons.add_rounded);
      expect(fabFinder, findsOneWidget);

      await tester.tap(fabFinder);
      await tester.pumpAndSettle();

      expect(find.byType(NewFolderSheet), findsOneWidget);
      expect(find.text('New Folder'), findsOneWidget);
      expect(find.text('FOLDER NAME'), findsOneWidget);
      expect(find.text('COLOR'), findsOneWidget);
      expect(find.text('ICON'), findsOneWidget);
      expect(find.text('Create Folder'), findsOneWidget);
    });

    testWidgets(
        'FolderDetailScreen renders folder title and action buttons inside folder',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final testFolder = DockFolder(
        id: 'test_folder_1',
        name: 'Software Engineering',
        colorValue: 0xFF0A84FF,
        iconKey: 'code',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dockNotifierProvider
                .overrideWith(() => _MockDockNotifier([testFolder])),
          ],
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => MaterialApp(
              home: FolderDetailScreen(
                folderId: testFolder.id,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Software Engineering'), findsNWidgets(2)); // Header + Breadcrumb
      expect(find.text('Folder is empty'), findsOneWidget);
      expect(find.text('Tap the + button to upload files or take photos'),
          findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);

      // Verify actions are accessible via the FAB
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();

      expect(find.text('New Subfolder'), findsOneWidget);
      expect(find.text('Take Photo (Camera)'), findsOneWidget);
      expect(find.text('Upload Files & Photos'), findsOneWidget);
    });

    testWidgets(
        'FolderDetailScreen renders both subfolders and files cleanly with breadcrumbs',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final parentFolder = DockFolder(
        id: 'f_physics',
        name: 'Physics',
        colorValue: 0xFF0A84FF,
        iconKey: 'folder',
        createdAt: now,
        updatedAt: now,
      );

      final subFolder = DockFolder(
        id: 'f_photos',
        parentId: 'f_physics',
        name: 'Photos',
        colorValue: 0xFF30D158,
        iconKey: 'folder',
        createdAt: now,
        updatedAt: now,
        itemCount: 2,
      );

      final sampleFile = DockFile(
        id: 'file_phys_1',
        folderId: 'f_physics',
        name: 'Formula_Sheet.pdf',
        localPath: '/local/Formula_Sheet.pdf',
        fileType: DockFileType.pdf,
        fileExtension: '.pdf',
        sizeInBytes: 1048576,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dockNotifierProvider.overrideWith(() => _MockDockNotifier(
                  [parentFolder, subFolder],
                  [sampleFile],
                )),
          ],
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => MaterialApp(
              home: FolderDetailScreen(
                folderId: parentFolder.id,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Title & Subtitle
      expect(find.text('Physics'), findsNWidgets(2)); // Header + Breadcrumb
      expect(find.text('1 subfolder • 1 file'), findsOneWidget);

      // Breadcrumb trail contains "Dock"
      expect(find.text('Dock'), findsOneWidget);

      // Subfolders Section & Card
      expect(find.text('SUBFOLDERS (1)'), findsOneWidget);
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget);

      // Files Section & Card
      expect(find.text('FILES (1)'), findsOneWidget);
      expect(find.text('Formula_Sheet.pdf'), findsOneWidget);
    });

    testWidgets(
        'Tapping New Subfolder in FAB menu opens NewFolderSheet in subfolder mode',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final parentFolder = DockFolder(
        id: 'f_parent',
        name: 'Parent Subject',
        colorValue: 0xFF0A84FF,
        iconKey: 'folder',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dockNotifierProvider.overrideWith(
                () => _MockDockNotifier([parentFolder])),
          ],
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (context, child) => MaterialApp(
              home: FolderDetailScreen(
                folderId: parentFolder.id,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap FAB
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();

      // Tap New Subfolder
      await tester.tap(find.text('New Subfolder'));
      await tester.pumpAndSettle();

      // Verify sheet opened in subfolder mode
      expect(find.byType(NewFolderSheet), findsOneWidget);
      expect(find.text('SUBFOLDER NAME'), findsOneWidget);
      expect(find.text('Create Subfolder'), findsOneWidget);
    });

    testWidgets(
        'DockFilePreviewCard renders visual document preview cards and overlaid badges',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final pdfFile = DockFile(
        id: 'f_pdf',
        name: 'Calculus.pdf',
        localPath: '/non_existent/Calculus.pdf',
        fileType: DockFileType.pdf,
        fileExtension: '.pdf',
        sizeInBytes: 1024,
        createdAt: now,
        updatedAt: now,
      );

      final docFile = DockFile(
        id: 'f_doc',
        name: 'Report.docx',
        localPath: '/non_existent/Report.docx',
        fileType: DockFileType.doc,
        fileExtension: '.docx',
        sizeInBytes: 2048,
        createdAt: now,
        updatedAt: now,
      );

      final sheetFile = DockFile(
        id: 'f_sheet',
        name: 'Grades.xlsx',
        localPath: '/non_existent/Grades.xlsx',
        fileType: DockFileType.sheet,
        fileExtension: '.xlsx',
        sizeInBytes: 4096,
        createdAt: now,
        updatedAt: now,
      );

      final imageFile = DockFile(
        id: 'f_img',
        name: 'Whiteboard.jpg',
        localPath: '/non_existent/Whiteboard.jpg',
        fileType: DockFileType.image,
        fileExtension: '.jpg',
        sizeInBytes: 8192,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, child) => MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    width: 150,
                    height: 100,
                    child: DockFilePreviewCard(file: pdfFile),
                  ),
                  SizedBox(
                    width: 150,
                    height: 100,
                    child: DockFilePreviewCard(file: docFile),
                  ),
                  SizedBox(
                    width: 150,
                    height: 100,
                    child: DockFilePreviewCard(file: sheetFile),
                  ),
                  SizedBox(
                    width: 150,
                    height: 100,
                    child: DockFilePreviewCard(file: imageFile),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pump();

      // Badges overlaid on top
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('DOC'), findsOneWidget);
      expect(find.text('XLS'), findsOneWidget);
      expect(find.text('IMG'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert_rounded), findsNWidgets(4));
    });
  });
}

class _MockDockNotifier extends DockNotifier {
  final List<DockFolder> initialFolders;
  final List<DockFile> initialFiles;

  _MockDockNotifier(this.initialFolders, [this.initialFiles = const []]);

  @override
  DockState build() {
    return DockState(
      folders: initialFolders,
      files: initialFiles,
      isLoading: false,
    );
  }
}
