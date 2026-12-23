import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tally/core/theme/app_colors.dart';
import 'package:tally/core/theme/app_theme.dart';
import 'package:tally/core/theme/theme_controller.dart';
import 'package:tally/data/data_sources/local/app_database.dart';
import 'package:tally/data/repositories/in_memory_exam_repository.dart';
import 'package:tally/data/repositories/in_memory_template_repository.dart';
import 'package:tally/data/repositories/sqlite_exam_repository.dart';
import 'package:tally/data/repositories/sqlite_template_repository.dart';
import 'package:tally/data/services/backup/database_backup_service.dart';
import 'package:tally/domain/models/exam/exam.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';
import 'package:tally/ui/features/scanner/views/scanner_hub_view.dart';
import 'package:tally/ui/features/settings/views/settings_view.dart';
import 'package:tally/ui/features/templates/views/templates_overview_view.dart';

void main() {
  sqfliteFfiInit();

  group('Çevrimdışı Yedekleme/Geri Yükleme, Silme Koruması ve Sistem Çubuğu Testleri', () {
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();

    test(
      'DatabaseBackupService zaman damgalı .db yedeği üretir, geçersiz dosyayı reddeder '
      've geçerli yedeği geri yükleyip tüm depoları yeniler',
      () async {
        final Directory tempDir = await Directory.systemTemp.createTemp(
          'tally_backup_test_',
        );

        try {
          final String fileName = DatabaseBackupService.buildTimestampedFileName(
            DateTime(2026, 12, 22, 21, 35),
          );
          expect(fileName, equals('tally_backup_20261222_2135.db'));

          final String liveDbPath = p.join(tempDir.path, 'live_tally.db');
          final AppDatabase appDb = AppDatabase(
            customDatabasePath: liveDbPath,
            databaseFactory: databaseFactoryFfi,
          );
          final SqliteTemplateRepository tplRepo = SqliteTemplateRepository(
            appDatabase: appDb,
          );
          final SqliteExamRepository examRepo = SqliteExamRepository(
            appDatabase: appDb,
          );

          int reloadNotifications = 0;
          tplRepo.addListener(() => reloadNotifications++);
          examRepo.addListener(() => reloadNotifications++);

          fs.XFile? nextPickedFile;
          final DatabaseBackupService backupService = DatabaseBackupService(
            appDatabase: appDb,
            databaseFactory: databaseFactoryFfi,
            pickFileOverride: () async => nextPickedFile,
            onDatabaseRestored: () {
              tplRepo.notifyExternalReload();
              examRepo.notifyExternalReload();
            },
          );

          // 1. Canlı veritabanına 1 form ve 1 sınav eklenir ve yedek alınır
          final OpticalTemplateMap tplA = generator.execute(
            const TemplateGenerationParams(
              id: 'tpl_backup_a',
              name: 'Yedeklenen Fizik Formu',
              questionCount: 20,
            ),
          );
          await tplRepo.saveTemplate(tplA);

          final DateTime now = DateTime.utc(2026, 12, 22);
          await examRepo.saveExam(
            Exam(
              id: 'exam_backup_a',
              title: 'Yedeklenen Fizik Sınavı',
              templateId: tplA.id,
              createdAt: now,
              updatedAt: now,
            ),
          );

          final Directory exportDir = Directory(p.join(tempDir.path, 'exports'));
          final String backupFilePath = await backupService.saveBackupToDevice(
            overrideDirectory: exportDir,
            timestamp: DateTime(2026, 12, 22, 21, 35),
          );
          expect(File(backupFilePath).existsSync(), isTrue);
          expect(
            p.basename(backupFilePath),
            equals('tally_backup_20261222_2135.db'),
          );

          // 2. Bozuk / SQLite olmayan dosya kesinlikle reddedilir ve mevcut veri korunur
          await expectLater(
            () => backupService.validateBackupBytes(
              bytes: Uint8List.fromList('bu-bir-sqlite-degil'.codeUnits),
              fileName: 'bozuk.db',
            ),
            throwsA(isA<BackupException>()),
          );

          // 3. Canlı veritabanındaki veriler silinir, ardından yedekten geri yüklenir
          await examRepo.deleteExam('exam_backup_a');
          await tplRepo.deleteTemplate('tpl_backup_a');
          expect(await tplRepo.getAllTemplates(), isEmpty);
          expect(await examRepo.getAllExams(), isEmpty);

          reloadNotifications = 0;
          nextPickedFile = fs.XFile(backupFilePath);
          final ValidatedBackupPayload? validated = await backupService
              .pickAndValidateBackup();
          expect(validated, isNotNull);
          expect(validated!.templateCount, equals(1));
          expect(validated.examCount, equals(1));

          await backupService.restoreValidatedBackup(validated);

          expect(reloadNotifications, greaterThanOrEqualTo(2));
          final List<OpticalTemplateMap> restoredTemplates = await tplRepo
              .getAllTemplates();
          final List<Exam> restoredExams = await examRepo.getAllExams();
          expect(restoredTemplates.single.name, equals('Yedeklenen Fizik Formu'));
          expect(restoredExams.single.title, equals('Yedeklenen Fizik Sınavı'));

          await appDb.close();
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    testWidgets(
      'TemplatesOverviewView sınava bağlı optik formun silinmesini Türkçe uyarı diyaloğuyla engeller',
      (WidgetTester tester) async {
        final OpticalTemplateMap tpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_protected',
            name: '12. Sınıf Deneme Formu',
            includeStudentId: false,
            questionCount: 30,
          ),
        );
        final InMemoryTemplateRepository tplRepo = InMemoryTemplateRepository(
          initialTemplates: <OpticalTemplateMap>[tpl],
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        final DateTime now = DateTime.utc(2026, 12, 22);
        await examRepo.saveExam(
          Exam(
            id: 'ex_linked_ui',
            title: 'TYT Türkçe Denemesi',
            templateId: tpl.id,
            createdAt: now,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TemplatesOverviewView(
                templateRepository: tplRepo,
                examRepository: examRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Formu Sil'));
        await tester.pumpAndSettle();

        expect(find.text('Bu Optik Form Silinemez'), findsOneWidget);
        expect(find.textContaining('TYT Türkçe Denemesi'), findsOneWidget);

        await tester.tap(find.text('Tamam'));
        await tester.pumpAndSettle();
        expect((await tplRepo.getAllTemplates()).length, equals(1));
      },
    );

    testWidgets(
      'SettingsView Veri Yedekleme ve Geri Yükleme bölümünü gösterir ve sistem çubuğu stilleri uyumludur',
      (WidgetTester tester) async {
        expect(
          AppTheme.lightSystemOverlayStyle.systemNavigationBarColor,
          equals(AppColors.lightSurface),
        );
        expect(
          AppTheme.lightSystemOverlayStyle.systemNavigationBarIconBrightness,
          equals(Brightness.dark),
        );
        expect(
          AppTheme.darkSystemOverlayStyle.systemNavigationBarColor,
          equals(AppColors.darkSurface),
        );
        expect(
          AppTheme.darkSystemOverlayStyle.systemNavigationBarIconBrightness,
          equals(Brightness.light),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SettingsView(themeController: ThemeController()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Veri Yedekleme ve Geri Yükleme'), findsOneWidget);
        expect(find.text('Yedek Al'), findsOneWidget);
        expect(find.text('Yedekten Geri Yükle'), findsOneWidget);
        expect(find.text('Çevrimdışı Çalışma ve Gizlilik'), findsOneWidget);
      },
    );

    testWidgets(
      '360dp dar telefon ekranında Kağıt Okuyucu ve Ayarlar kartlarındaki ikili '
      'aksiyon butonları alt alta kaymadan tek satırda yan yana kalır',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final OpticalTemplateMap tpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_narrow_360',
            name: '20 Soruluk Optik Form',
            questionCount: 20,
          ),
        );
        final InMemoryTemplateRepository tplRepo = InMemoryTemplateRepository(
          initialTemplates: <OpticalTemplateMap>[tpl],
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        final DateTime now = DateTime.utc(2026, 12, 23);
        await examRepo.saveExam(
          Exam(
            id: 'exam_narrow_360',
            title: 'Dar Ekran Sınavı',
            templateId: tpl.id,
            createdAt: now,
            updatedAt: now,
          ),
        );

        // 1. Kağıt Okuyucu (Aktif Sınav + Sınavsız Form Okut kartları)
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ScannerHubView(
                templateRepository: tplRepo,
                examRepository: examRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder cameraButtons = find.text('Kamera ile Okut');
        final Finder galleryButtons = find.text('Galeriden Seç');
        expect(cameraButtons, findsNWidgets(2));
        expect(galleryButtons, findsNWidgets(2));

        // Aktif Sınav kartındaki iki buton aynı yatay satırda olmalı
        expect(
          (tester.getCenter(cameraButtons.first).dy -
                  tester.getCenter(galleryButtons.first).dy)
              .abs(),
          lessThan(1.0),
        );
        // Sınavsız Form Okut kartındaki iki buton aynı yatay satırda olmalı
        expect(
          (tester.getCenter(cameraButtons.last).dy -
                  tester.getCenter(galleryButtons.last).dy)
              .abs(),
          lessThan(1.0),
        );

        // 2. Ayarlar (Yedek Al + Yedekten Geri Yükle butonları)
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SettingsView(themeController: ThemeController()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Yedekten Geri Yükle'),
          120,
        );
        await tester.pumpAndSettle();

        final double backupDy = tester.getCenter(find.text('Yedek Al')).dy;
        final double restoreDy =
            tester.getCenter(find.text('Yedekten Geri Yükle')).dy;
        expect((backupDy - restoreDy).abs(), lessThan(1.0));
      },
    );
  });
}
