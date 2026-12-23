import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/data/data_sources/local/app_database.dart';
import 'package:tally/data/data_sources/local/local_database_contract.dart';
import 'package:tally/data/repositories/sqlite_exam_repository.dart';
import 'package:tally/data/repositories/sqlite_template_repository.dart';
import 'package:tally/domain/exceptions/template_in_use_exception.dart';
import 'package:tally/domain/models/exam/exam.dart';
import 'package:tally/domain/models/exam/student_exam_result.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';

void main() {
  sqfliteFfiInit();

  group('Gerçek SQLite Kalıcılık, v2->v3 Yükseltme ve Veri Bütünlüğü Testleri', () {
    late Database rawDb;
    late AppDatabase appDb;
    late SqliteTemplateRepository templateRepo;
    late SqliteExamRepository examRepo;
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: LocalDatabaseContract.databaseVersion,
          onConfigure: (Database db) async {
            await db.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: (Database db, int v) async {
            await AppDatabase.createSchema(db);
          },
        ),
      );
      appDb = AppDatabase.fromDatabase(rawDb);
      templateRepo = SqliteTemplateRepository(appDatabase: appDb);
      examRepo = SqliteExamRepository(appDatabase: appDb);
    });

    tearDown(() async {
      await appDb.close();
    });

    test(
      'Modüler şablonlar (Öğrenci No / Kitapçık kapalı dahil) kaydedilir, sıralanır ve '
      'sınava bağlı şablonun silinmesi TemplateInUseException ile engellenir',
      () async {
        expect(await templateRepo.getAllTemplates(), isEmpty);

        final OpticalTemplateMap t1 = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_first',
            name: 'Sade Cevap Formu',
            includeStudentId: false,
            includeBookletType: false,
            questionCount: 15,
            optionLabels: AppConstants.fourChoiceLabels,
          ),
          timestamp: DateTime.utc(2026, 12, 22, 8, 0),
        );
        await templateRepo.saveTemplate(t1);

        final OpticalTemplateMap t2 = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_second',
            name: 'Tam Kimlikli Form',
            questionCount: 25,
            optionLabels: AppConstants.fiveChoiceLabels,
            showHeaderFullName: true,
          ),
          timestamp: DateTime.utc(2026, 12, 22, 9, 0),
        );
        await templateRepo.saveTemplate(t2);

        final List<OpticalTemplateMap> oldestFirst = await templateRepo
            .getAllTemplates(oldestFirst: true);
        expect(
          oldestFirst.map((OpticalTemplateMap e) => e.id).toList(),
          <String>['tpl_first', 'tpl_second'],
        );
        expect(oldestFirst.first.hasStudentId, isFalse);
        expect(oldestFirst.last.showHeaderFullName, isTrue);

        // t2 şablonunu kullanan bir sınav oluşturulur
        final DateTime now = DateTime.utc(2026, 12, 22, 10, 0);
        final Exam linkedExam = Exam(
          id: 'exam_linked',
          title: '11-B Fizik Sınavı',
          templateId: 'tpl_second',
          createdAt: now,
          updatedAt: now,
        );
        await examRepo.saveExam(linkedExam);

        // Bağlı sınav varken t2 silinemez!
        await expectLater(
          () => templateRepo.deleteTemplate('tpl_second'),
          throwsA(
            isA<TemplateInUseException>().having(
              (TemplateInUseException e) => e.linkedExamTitles,
              'linkedExamTitles',
              contains('11-B Fizik Sınavı'),
            ),
          ),
        );

        // Bağlı olmayan t1 silinebilir
        await templateRepo.deleteTemplate('tpl_first');
        expect((await templateRepo.getAllTemplates()).length, equals(1));

        // Sınav silindikten sonra t2 de güvenle silinebilir
        await examRepo.deleteExam('exam_linked');
        await templateRepo.deleteTemplate('tpl_second');
        expect(await templateRepo.getAllTemplates(), isEmpty);
      },
    );

    test(
      'v2 şemasından (template_code sütunlu) v3 şemasına yükseltme veri kaybı olmadan çalışır',
      () async {
        final Database legacyDb = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 2,
            singleInstance: false,
            onCreate: (Database db, int v) async {
              await db.execute('''
                CREATE TABLE templates (
                  id TEXT PRIMARY KEY,
                  template_code INTEGER NOT NULL UNIQUE,
                  name TEXT NOT NULL,
                  config_json TEXT NOT NULL,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL,
                  is_synced INTEGER NOT NULL DEFAULT 0
                )
              ''');
            },
          ),
        );

        try {
          final OpticalTemplateMap legacyTpl = generator.execute(
            const TemplateGenerationParams(
              id: 'tpl_legacy_v2',
              name: 'Eski Sürüm Formu',
              questionCount: 20,
            ),
          );
          await legacyDb.insert('templates', <String, Object?>{
            'id': legacyTpl.id,
            'template_code': 17,
            'name': legacyTpl.name,
            'config_json': legacyTpl.toJsonString(),
            'created_at': legacyTpl.createdAt.toIso8601String(),
            'updated_at': legacyTpl.updatedAt.toIso8601String(),
            'is_synced': 0,
          });

          await AppDatabase.upgradeSchema(legacyDb, 2, 3);

          final AppDatabase migratedWrapper = AppDatabase.fromDatabase(
            legacyDb,
          );
          final SqliteTemplateRepository migratedRepo =
              SqliteTemplateRepository(appDatabase: migratedWrapper);

          final List<OpticalTemplateMap> loaded = await migratedRepo
              .getAllTemplates();
          expect(loaded.length, equals(1));
          expect(loaded.first.name, equals('Eski Sürüm Formu'));

          // Yeni kayıt da template_code olmadan sorunsuz eklenir
          final OpticalTemplateMap newTpl = generator.execute(
            const TemplateGenerationParams(
              id: 'tpl_new_v3',
              name: 'Yeni v3 Formu',
              includeStudentId: false,
            ),
          );
          await migratedRepo.saveTemplate(newTpl);
          expect((await migratedRepo.getAllTemplates()).length, equals(2));
        } finally {
          await legacyDb.close();
        }
      },
    );

    test(
      'Sınav, kitapçık cevap anahtarları ve öğrenci sonuçları SQLite üzerinde saklanır',
      () async {
        final DateTime now = DateTime.utc(2026, 12, 22, 10, 0);
        final Exam exam = Exam(
          id: 'exam_mat_1',
          title: 'Matematik 1. Yazılı',
          templateId: 'tpl_any',
          scoringMode: ExamScoringMode.hundredPointScale,
          wrongPenaltyRatio: 4,
          answerKeys: const <String, Map<int, String>>{
            'A': <int, String>{1: 'A', 2: 'C', 3: 'D'},
          },
          createdAt: now,
          updatedAt: now,
        );
        await examRepo.saveExam(exam);

        final StudentExamResult student = StudentExamResult(
          id: 'res_1',
          examId: 'exam_mat_1',
          studentNumber: '002418',
          studentName: 'AYŞE YILMAZ',
          bookletType: 'A',
          gradedAnswers: const <GradedQuestionItem>[
            GradedQuestionItem(
              questionNumber: 1,
              studentOption: 'A',
              correctOption: 'A',
              evaluationStatus: QuestionEvaluationStatus.correct,
            ),
          ],
          correctCount: 16,
          wrongCount: 4,
          blankCount: 0,
          netScore: 15.0,
          finalScore: 75.0,
          scannedAt: now,
        );
        await examRepo.saveStudentResult(student);

        final StudentExamResult? dup = await examRepo.findResultByStudentNumber(
          examId: 'exam_mat_1',
          studentNumber: '002418',
        );
        expect(dup, isNotNull);
        expect(dup!.finalScore, equals(75.0));
      },
    );
  });
}
