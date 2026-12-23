import 'dart:io';
import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/core/utils/turkish_string_utils.dart';
import 'package:tally/data/services/export/exam_excel_export_service.dart';
import 'package:tally/domain/models/exam/exam.dart';
import 'package:tally/domain/models/exam/student_exam_result.dart';
import 'package:tally/domain/models/scan/bubble_read_status.dart';
import 'package:tally/domain/models/scan/scan_result.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';
import 'package:tally/domain/use_cases/grade_scan_result_use_case.dart';

void main() {
  group('Otomatik Puanlama, Kimliksiz/Kitapçıksız Mod ve Doğrudan Excel Kayıt Testleri', () {
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();
    const GradeScanResultUseCase grader = GradeScanResultUseCase();
    const ExamExcelExportService excelExporter = ExamExcelExportService();

    final OpticalTemplateMap template = generator.execute(
      const TemplateGenerationParams(
        id: 'tpl_10q',
        name: '10 Soruluk Test',
        studentIdDigits: 6,
        bookletOptionCount: 2,
        questionCount: 10,
        optionLabels: AppConstants.fiveChoiceLabels,
      ),
    );

    final Map<int, String> bookletBKey = <int, String>{
      for (int i = 1; i <= 10; i++) i: 'B',
    };

    final ScanResult scan = ScanResult(
      templateId: 'tpl_10q',
      templateName: '10 Soruluk Test',
      studentId: '004219',
      hasStudentIdWarning: false,
      bookletType: 'B',
      bookletStatus: BubbleGroupStatus.marked,
      fullName: 'KEREM ÇELİK',
      answers: <DetectedQuestionAnswer>[
        for (int i = 1; i <= 6; i++)
          DetectedQuestionAnswer(
            questionNumber: i,
            status: BubbleGroupStatus.marked,
            selectedOption: 'B',
            fillRatio: 0.85,
          ),
        const DetectedQuestionAnswer(
          questionNumber: 7,
          status: BubbleGroupStatus.marked,
          selectedOption: 'A',
          fillRatio: 0.80,
        ),
        const DetectedQuestionAnswer(
          questionNumber: 8,
          status: BubbleGroupStatus.marked,
          selectedOption: 'E',
          fillRatio: 0.82,
        ),
        const DetectedQuestionAnswer(
          questionNumber: 9,
          status: BubbleGroupStatus.multipleMarks,
          markedOptions: <String>['B', 'C'],
          fillRatio: 0.79,
        ),
        const DetectedQuestionAnswer(
          questionNumber: 10,
          status: BubbleGroupStatus.blank,
          fillRatio: 0.05,
        ),
      ],
      debugOverlayPngBytes: Uint8List(16),
      scannedAt: DateTime.utc(2026, 12, 22, 11, 0),
    );

    test(
      'Ceza kurallarını, Öğrenci No & Kitapçık kapalı şablonları hesaplar ve .xlsx kaydeder',
      () async {
        final DateTime now = DateTime.utc(2026, 12, 22);

        final Exam noPenaltyExam = Exam(
          id: 'ex_0',
          title: 'Çağdaş Türkçe Sınavı',
          templateId: 'tpl_10q',
          wrongPenaltyRatio: 0,
          answerKeys: <String, Map<int, String>>{'B': bookletBKey},
          createdAt: now,
          updatedAt: now,
        );
        final StudentExamResult r0 = grader.execute(
          exam: noPenaltyExam,
          template: template,
          scanResult: scan,
        );
        expect(r0.netScore, equals(6.0));
        expect(r0.finalScore, equals(60.0));

        // Öğrenci No KAPALI ve Kitapçık KAPALI şablon doğrudan varsayılan anahtarla puanlanır
        final OpticalTemplateMap minimalTpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_min',
            name: 'Sade Form',
            includeStudentId: false,
            includeBookletType: false,
            questionCount: 10,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
        );
        final Exam generalExam = Exam(
          id: 'ex_gen',
          title: 'Kitapçıksız Sınav',
          templateId: 'tpl_min',
          wrongPenaltyRatio: 4,
          answerKeys: <String, Map<int, String>>{
            Exam.defaultBookletKey: bookletBKey,
          },
          createdAt: now,
          updatedAt: now,
        );
        final StudentExamResult rMinimal = grader.execute(
          exam: generalExam,
          template: minimalTpl,
          scanResult: ScanResult(
            templateId: 'tpl_min',
            templateName: 'Sade Form',
            studentId: '',
            hasStudentIdWarning: false,
            answers: scan.answers,
            debugOverlayPngBytes: Uint8List(8),
            scannedAt: now,
          ),
          fallbackStudentNumber: 'Kağıt #3',
        );
        expect(rMinimal.studentNumber, equals('Kağıt #3'));
        expect(rMinimal.bookletType, equals('-'));
        expect(rMinimal.netScore, equals(5.25));
        expect(rMinimal.finalScore, equals(52.5));

        final Directory tempDir = await Directory.systemTemp.createTemp(
          'tally_xlsx_test_',
        );
        try {
          final String savedPath = await excelExporter.saveExcelToDevice(
            exam: noPenaltyExam,
            results: <StudentExamResult>[r0],
            overrideDirectory: tempDir,
          );
          final File savedFile = File(savedPath);
          expect(await savedFile.exists(), isTrue);

          final Uint8List diskBytes = await savedFile.readAsBytes();
          final Excel decoded = Excel.decodeBytes(diskBytes);
          final Sheet sheet = decoded['Sonuçlar'];
          expect(sheet.rows[1][0]?.value.toString(), equals('004219'));
          expect(sheet.rows[1][1]?.value.toString(), equals('KEREM ÇELİK'));
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test('Türkçe büyük/küçük harf dönüşümleri İ/i ve I/ı ayrımını korur', () {
      expect(
        TurkishStringUtils.toUpperCaseTr('1. dönem fizik ilk sınavı ğüşiöç'),
        equals('1. DÖNEM FİZİK İLK SINAVI ĞÜŞİÖÇ'),
      );
      expect(
        TurkishStringUtils.toLowerCaseTr('İSMAİL IŞIL ÇAĞRI ÖZGÜR ÜMİT'),
        equals('ismail ışıl çağrı özgür ümit'),
      );
    });
  });
}
