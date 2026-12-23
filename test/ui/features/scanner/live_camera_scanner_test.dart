import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/data/data_sources/local/app_database.dart';
import 'package:tally/data/data_sources/local/local_database_contract.dart';
import 'package:tally/data/repositories/in_memory_exam_repository.dart';
import 'package:tally/data/repositories/in_memory_template_repository.dart';
import 'package:tally/data/repositories/sqlite_exam_repository.dart';
import 'package:tally/data/repositories/sqlite_template_repository.dart';
import 'package:tally/data/services/camera/camera_device_gateway.dart';
import 'package:tally/data/services/omr/live_frame_analyzer.dart';
import 'package:tally/domain/models/exam/exam.dart';
import 'package:tally/domain/models/exam/student_exam_result.dart';
import 'package:tally/domain/models/template/bubble_coordinate.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';
import 'package:tally/ui/features/exams/views/answer_key_editor_view.dart';
import 'package:tally/ui/features/exams/views/exam_detail_view.dart';
import 'package:tally/ui/features/scanner/view_models/live_camera_scanner_view_model.dart';
import 'package:tally/ui/features/scanner/view_models/scanner_view_model.dart';
import 'package:tally/ui/features/scanner/views/live_camera_scanner_view.dart';
import 'package:tally/ui/features/scanner/views/scanner_hub_view.dart';

/// Testlerde gerçek kamera donanımı olmadan canlı kare akışı, fener, yaşam döngüsü
/// ve yüksek çözünürlüklü çekimi deterministik olarak simüle eden sahte kamera geçidi.
class FakeCameraDeviceGateway implements CameraDeviceGateway {
  FakeCameraDeviceGateway({
    this.failureOnInitialize,
    Uint8List? nextCaptureBytes,
  }) : _nextCaptureBytes = nextCaptureBytes ?? Uint8List(0);

  CameraGatewayException? failureOnInitialize;
  Uint8List _nextCaptureBytes;

  bool _initialized = false;
  bool _torch = false;
  bool _streaming = false;
  int initializeCallCount = 0;
  int disposeCallCount = 0;
  int captureCallCount = 0;

  bool Function()? _shouldSampleFrame;
  void Function(DownsampledGrayFrame frame)? _onFrame;

  set nextCaptureBytes(Uint8List bytes) {
    _nextCaptureBytes = bytes;
  }

  @override
  bool get isInitialized => _initialized;

  @override
  bool get isTorchEnabled => _torch;

  @override
  bool get isStreamingFrames => _streaming;

  @override
  Future<void> initialize() async {
    initializeCallCount += 1;
    if (failureOnInitialize != null) {
      _initialized = false;
      throw failureOnInitialize!;
    }
    _initialized = true;
    _torch = false;
  }

  @override
  Future<void> startFrameStream({
    required bool Function() shouldSampleFrame,
    required void Function(DownsampledGrayFrame frame) onFrame,
  }) async {
    if (!_initialized) return;
    _streaming = true;
    _shouldSampleFrame = shouldSampleFrame;
    _onFrame = onFrame;
  }

  @override
  Future<void> stopFrameStream() async {
    _streaming = false;
  }

  void emitPreviewFrame(DownsampledGrayFrame frame) {
    if (!_streaming || _onFrame == null) return;
    if (_shouldSampleFrame != null && !_shouldSampleFrame!()) return;
    _onFrame!(frame);
  }

  @override
  Future<bool> toggleTorch() async {
    _torch = !_torch;
    return _torch;
  }

  @override
  Future<Uint8List> captureHighResPhoto() async {
    captureCallCount += 1;
    await stopFrameStream();
    return _nextCaptureBytes;
  }

  @override
  Widget buildPreview() {
    return const ColoredBox(
      key: ValueKey<String>('fake_camera_preview'),
      color: Color(0xFF1E242B),
    );
  }

  @override
  Future<void> disposeCamera() async {
    disposeCallCount += 1;
    _streaming = false;
    _initialized = false;
    _torch = false;
  }
}

/// 8-bit kod olmadan yalnızca 4 köşe hizalama karesiyle sentetik optik form üretir.
(Uint8List highResPng, DownsampledGrayFrame previewFrame) _buildSyntheticSheet({
  required OpticalTemplateMap template,
  String studentId = '',
  String booklet = 'A',
  String fullName = '',
  required Map<int, String> answers,
}) {
  const int canvasW = 1400;
  const int canvasH = 1950;

  final cv.Mat sheet = cv.Mat.ones(canvasH, canvasW, cv.MatType.CV_8UC3);
  final cv.Scalar white = cv.Scalar.fromRgb(252, 252, 252);
  final cv.Scalar black = cv.Scalar.fromRgb(12, 12, 12);
  final cv.Scalar ringGray = cv.Scalar.fromRgb(80, 90, 105);

  sheet.setTo(white);

  final double frameW = canvasW * 0.76;
  final double frameH = frameW / template.aspectRatio;
  final double originX = (canvasW - frameW) / 2.0;
  final double originY = (canvasH - frameH) / 2.0;
  final int markerHalf =
      ((frameW * template.fiducialMarkers.markerSizeRatio) / 2.0).round();

  final List<(double, double)> corners = <(double, double)>[
    (originX, originY),
    (originX + frameW, originY),
    (originX + frameW, originY + frameH),
    (originX, originY + frameH),
  ];
  for (final (double cx, double cy) in corners) {
    final cv.Rect rect = cv.Rect(
      cx.round() - markerHalf,
      cy.round() - markerHalf,
      markerHalf * 2,
      markerHalf * 2,
    );
    cv.rectangle(sheet, rect, black, thickness: -1);
    rect.dispose();
  }

  void drawBubble(BubbleCoordinate b, {required bool filled}) {
    final int bx = (originX + (b.centerX * frameW)).round();
    final int by = (originY + (b.centerY * frameH)).round();
    final int r = (b.radiusX * frameW).round();
    final cv.Point pt = cv.Point(bx, by);
    cv.circle(sheet, pt, r, ringGray, thickness: 2);
    if (filled) {
      cv.circle(sheet, pt, (r * 0.85).round(), black, thickness: -1);
    }
    pt.dispose();
  }

  if (template.studentIdSection != null && studentId.isNotEmpty) {
    for (int c = 0; c < template.studentIdSection!.columns.length; c++) {
      final String digit = studentId[c];
      for (final BubbleCoordinate b
          in template.studentIdSection!.columns[c].bubbles) {
        drawBubble(b, filled: b.label == digit);
      }
    }
  }

  if (template.bookletTypeSection != null) {
    for (final BubbleCoordinate b in template.bookletTypeSection!.bubbles) {
      drawBubble(b, filled: b.label == booklet);
    }
  }

  if (template.fullNameSection != null && fullName.isNotEmpty) {
    final List<String> chars = fullName.split('');
    for (int c = 0; c < template.fullNameSection!.columns.length; c++) {
      final String? target = (c < chars.length && chars[c] != ' ')
          ? chars[c]
          : null;
      for (final BubbleCoordinate b
          in template.fullNameSection!.columns[c].bubbles) {
        drawBubble(b, filled: b.label == target);
      }
    }
  }

  for (final qRow in template.questionsSection.questions) {
    final String? target = answers[qRow.questionNumber];
    for (final BubbleCoordinate b in qRow.options) {
      drawBubble(b, filled: b.label == target);
    }
  }

  final (bool ok, Uint8List pngBytes) = cv.imencode('.png', sheet);
  assert(ok);

  final cv.Mat grayFull = cv.cvtColor(sheet, cv.COLOR_BGR2GRAY);
  final cv.Mat graySmall = cv.resize(grayFull, (350, 488));
  final Uint8List luma = Uint8List.fromList(graySmall.data);
  final DownsampledGrayFrame frame = DownsampledGrayFrame(
    width: graySmall.cols,
    height: graySmall.rows,
    lumaBytes: luma,
  );

  graySmall.dispose();
  grayFull.dispose();
  ringGray.dispose();
  black.dispose();
  white.dispose();
  sheet.dispose();

  return (pngBytes, frame);
}

void main() {
  sqfliteFfiInit();

  const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();
  final OpticalTemplateMap sampleTemplate = generator.execute(
    const TemplateGenerationParams(
      id: 'tpl_phase5',
      name: '10 Soruluk Canlı Test Formu',
      studentIdDigits: 6,
      bookletOptionCount: 2,
      includeFullNameGrid: true,
      fullNameColumns: 10,
      questionCount: 10,
      optionLabels: AppConstants.fourChoiceLabels,
    ),
  );

  final (Uint8List student1Png, DownsampledGrayFrame student1Frame) =
      _buildSyntheticSheet(
        template: sampleTemplate,
        studentId: '102030',
        booklet: 'A',
        fullName: 'ELİF KAYA',
        answers: <int, String>{
          for (int q = 1; q <= 8; q++) q: 'A',
          9: 'C',
        },
      );

  final (Uint8List student2Png, _) = _buildSyntheticSheet(
    template: sampleTemplate,
    studentId: '204060',
    booklet: 'A',
    fullName: 'MERT DEMİR',
    answers: <int, String>{
      for (int q = 1; q <= 10; q++) q: 'A',
    },
  );

  group('Canlı Kare Analizi, Sabitlik Algılayıcı ve Onaylı SQLite Akışı Birim Testleri', () {
    test(
      'LiveFrameAnalyzer 4 köşe hizalama karesini tespit eder; boş kareleri reddeder',
      () {
        final FrameAlignmentReport alignedReport =
            LiveFrameAnalyzer.analyzeFrameSync(student1Frame);
        expect(alignedReport.isAligned, isTrue);

        final DownsampledGrayFrame blankFrame = DownsampledGrayFrame(
          width: 320,
          height: 240,
          lumaBytes: Uint8List(320 * 240),
        );
        expect(
          LiveFrameAnalyzer.analyzeFrameSync(blankFrame).isAligned,
          isFalse,
        );
      },
    );

    test(
      'Auto-Capture çekimden hemen sonra otomatik kaydetmez; Tekrar Çek iptal eder, '
      'Sonraki Kağıt SQLite veritabanına kaydeder',
      () async {
        final Database rawDb = await databaseFactoryFfi.openDatabase(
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
        final AppDatabase appDb = AppDatabase.fromDatabase(rawDb);
        final SqliteTemplateRepository templateRepo = SqliteTemplateRepository(
          appDatabase: appDb,
        );
        final SqliteExamRepository examRepo = SqliteExamRepository(
          appDatabase: appDb,
        );

        try {
          await templateRepo.saveTemplate(sampleTemplate);
          final DateTime now = DateTime.utc(2026, 12, 22);
          final Exam exam = Exam(
            id: 'exam_live_1',
            title: 'Fizik Canlı Tarama Sınavı',
            templateId: sampleTemplate.id,
            wrongPenaltyRatio: 4,
            answerKeys: <String, Map<int, String>>{
              'A': <int, String>{for (int q = 1; q <= 10; q++) q: 'A'},
            },
            createdAt: now,
            updatedAt: now,
          );
          await examRepo.saveExam(exam);

          final FakeCameraDeviceGateway fakeCamera = FakeCameraDeviceGateway(
            nextCaptureBytes: student1Png,
          );

          final LiveCameraScannerViewModel vm = LiveCameraScannerViewModel(
            templateRepository: templateRepo,
            examRepository: examRepo,
            initialExamId: exam.id,
            cameraGateway: fakeCamera,
            stabilityTracker: FrameStabilityTracker(requiredStableFrames: 2),
            frameAnalysisInterval: Duration.zero,
          );

          await vm.initializeCamera();

          // 1. sabit kare -> "Sabit tutun..."
          fakeCamera.emitPreviewFrame(student1Frame);
          while (vm.statusHintText == 'Kağıdı çerçeveye hizalayın') {
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
          expect(vm.statusHintText, equals('Sabit tutun...'));

          // 2. sabit kare -> Otomatik çekim tetiklenir, sonuç ONAY BEKLİYOR durumunda tutulur!
          fakeCamera.emitPreviewFrame(student1Frame);
          while (vm.activeGradedResult == null) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }

          // Otomatik kayıt KAPALI olduğu için SQLite hâlâ boştur!
          expect(await examRepo.getResultsForExam(exam.id), isEmpty);
          expect(vm.sessionScanCount, equals(0));

          // "Tekrar Çek" (discardStagedAndRescan) -> Kaydetmeden siler ve kamerayı açar
          await vm.discardStagedAndRescan();
          expect(vm.activeResult, isNull);
          expect(await examRepo.getResultsForExam(exam.id), isEmpty);
          expect(fakeCamera.isStreamingFrames, isTrue);

          // Yeniden okutulup "Sonraki Kağıt" (commitStagedResult) onaylandığında SQLite'a kaydedilir!
          await vm.captureManualAndScan();
          expect(vm.activeGradedResult?.studentNumber, equals('102030'));
          await vm.commitStagedResult(resumeScanning: true);

          final List<StudentExamResult> savedInDb = await examRepo
              .getResultsForExam(exam.id);
          expect(savedInDb.length, equals(1));
          expect(savedInDb.first.finalScore, equals(77.5));
          expect(vm.sessionScanCount, equals(1));

          vm.dispose();
        } finally {
          await appDb.close();
        }
      },
    );
  });

  group('LiveCameraScannerView Onay Akışı, X İptali ve Cevap Anahtarı Okutma Testleri', () {
    testWidgets(
      'Tekrar Çek kaydetmez; Sonraki Kağıt kaydedip devam eder; Kaydet ve Çık kaydedip çıkar',
      (WidgetTester tester) async {
        final InMemoryTemplateRepository templateRepo =
            InMemoryTemplateRepository(
              initialTemplates: <OpticalTemplateMap>[sampleTemplate],
            );
        final DateTime now = DateTime.utc(2026, 12, 22);
        final Exam exam = Exam(
          id: 'exam_ui_1',
          title: 'Matematik 1. Dönem Sınavı',
          templateId: sampleTemplate.id,
          wrongPenaltyRatio: 0,
          answerKeys: <String, Map<int, String>>{
            'A': <int, String>{for (int q = 1; q <= 10; q++) q: 'A'},
          },
          createdAt: now,
          updatedAt: now,
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        await examRepo.saveExam(exam);

        final FakeCameraDeviceGateway fakeCamera = FakeCameraDeviceGateway(
          nextCaptureBytes: student1Png,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ExamDetailView(
              examId: exam.id,
              examRepository: examRepo,
              templateRepository: templateRepo,
              cameraGatewayBuilder: () => fakeCamera,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Kağıt Okut'));
        await tester.pumpAndSettle();

        Future<void> pumpUntilFound(Finder target) async {
          for (int i = 0; i < 150; i++) {
            await tester.runAsync(() async {
              await Future<void>.delayed(const Duration(milliseconds: 25));
            });
            await tester.pump();
            if (target.evaluate().isNotEmpty) {
              break;
            }
          }
          await tester.pumpAndSettle();
        }

        // 1. Çekim yapılır -> 3 onay butonu görünür, henüz veritabanına KAYDEDİLMEMİŞTİR
        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        await tester.pump();
        await pumpUntilFound(find.text('Tekrar Çek'));

        expect(find.text('Onay Bekliyor'), findsOneWidget);
        expect(find.text('Tekrar Çek'), findsOneWidget);
        expect(find.text('Sonraki Kağıt'), findsOneWidget);
        expect(find.text('Kaydet ve Çık'), findsOneWidget);
        expect(await examRepo.getResultsForExam(exam.id), isEmpty);

        // 2. "Tekrar Çek" tıklanınca kaydetmeden iptal edilir
        await tester.tap(find.text('Tekrar Çek'));
        await tester.pumpAndSettle();
        expect(find.text('Onay Bekliyor'), findsNothing);
        expect(await examRepo.getResultsForExam(exam.id), isEmpty);

        // 3. Tekrar çekilir ve "Sonraki Kağıt" ile kaydedilir
        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        await tester.pump();
        await pumpUntilFound(find.text('Sonraki Kağıt'));

        await tester.tap(find.text('Sonraki Kağıt'));
        await tester.pumpAndSettle();
        expect((await examRepo.getResultsForExam(exam.id)).length, equals(1));
        expect(find.text('1 kaydedildi'), findsOneWidget);

        // 4. İkinci öğrenci okutulur; sol üst X (Kapat) basılırsa kaydedilmemiş okuma İPTAL edilir!
        fakeCamera.nextCaptureBytes = student2Png;
        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        await tester.pump();
        await pumpUntilFound(find.text('204060'));
        expect((await examRepo.getResultsForExam(exam.id)).length, equals(1));

        // Şimdi "Kaydet ve Çık" tıklanınca 2. öğrenci kaydedilir ve ExamDetailView'a dönülür!
        await tester.tap(find.text('Kaydet ve Çık'));
        await tester.pumpAndSettle();

        expect(find.byType(LiveCameraScannerView), findsNothing);
        expect((await examRepo.getResultsForExam(exam.id)).length, equals(2));
        expect(find.textContaining('204060'), findsOneWidget);
      },
    );

    testWidgets(
      'Onay bekleyen kağıt varken sol üst X (Kapat) basıldığında kaydetmeden çıkar',
      (WidgetTester tester) async {
        final InMemoryTemplateRepository templateRepo =
            InMemoryTemplateRepository(
              initialTemplates: <OpticalTemplateMap>[sampleTemplate],
            );
        final DateTime now = DateTime.utc(2026, 12, 22);
        final Exam exam = Exam(
          id: 'exam_discard_x',
          title: 'X İptal Testi',
          templateId: sampleTemplate.id,
          answerKeys: <String, Map<int, String>>{
            'A': <int, String>{for (int q = 1; q <= 10; q++) q: 'A'},
          },
          createdAt: now,
          updatedAt: now,
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        await examRepo.saveExam(exam);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ScannerHubView(
                templateRepository: templateRepo,
                examRepository: examRepo,
                cameraGatewayBuilder: () =>
                    FakeCameraDeviceGateway(nextCaptureBytes: student1Png),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Kamera ile Okut').first);
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        for (int i = 0; i < 120; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          });
          await tester.pump();
          if (find.text('Onay Bekliyor').evaluate().isNotEmpty) break;
        }
        await tester.pumpAndSettle();

        // Sol üst X düğmesine basılır -> kaydedilmeden çıkılır!
        await tester.tap(find.byTooltip('Kapat'));
        await tester.pumpAndSettle();

        expect(find.byType(LiveCameraScannerView), findsNothing);
        expect(await examRepo.getResultsForExam(exam.id), isEmpty);
      },
    );

    testWidgets(
      'AnswerKeyEditorView "Cevap Anahtarını Kağıttan Okut" -> Kamera ile Cevap Anahtarı Okut çalışır',
      (WidgetTester tester) async {
        final DateTime now = DateTime.utc(2026, 12, 22);
        final Exam exam = Exam(
          id: 'exam_ak_1',
          title: 'Biyoloji Sınavı',
          templateId: sampleTemplate.id,
          createdAt: now,
          updatedAt: now,
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        await examRepo.saveExam(exam);

        await tester.pumpWidget(
          MaterialApp(
            home: AnswerKeyEditorView(
              exam: exam,
              template: sampleTemplate,
              examRepository: examRepo,
              cameraGatewayBuilder: () =>
                  FakeCameraDeviceGateway(nextCaptureBytes: student2Png),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cevap Anahtarını Kağıttan Okut'));
        await tester.pumpAndSettle();

        expect(find.text('Kamera ile Cevap Anahtarı Okut'), findsOneWidget);
        expect(find.text('Galeriden Cevap Anahtarı Seç'), findsOneWidget);

        await tester.tap(find.text('Kamera ile Cevap Anahtarı Okut'));
        await tester.pumpAndSettle();
        expect(find.byType(LiveCameraScannerView), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        for (int i = 0; i < 120; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          });
          await tester.pump();
          if (find.byType(LiveCameraScannerView).evaluate().isEmpty) break;
        }
        await tester.pumpAndSettle();

        expect(find.text('İşaretlenen: 10 / 10 Soru'), findsOneWidget);
      },
    );

    testWidgets(
      '"Sınavsız Form Okut" kartı sınav gerekmeden ham okuma yapar, puan hesaplamaz ve '
      'yalnızca "Tekrar Çek" ile "Kapat" butonlarını gösterir',
      (WidgetTester tester) async {
        final InMemoryTemplateRepository templateRepo =
            InMemoryTemplateRepository(
              initialTemplates: <OpticalTemplateMap>[sampleTemplate],
            );
        // Hiçbir sınav oluşturulmamış boş sınav deposu!
        final InMemoryExamRepository emptyExamRepo = InMemoryExamRepository();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ScannerHubView(
                templateRepository: templateRepo,
                examRepository: emptyExamRepo,
                cameraGatewayBuilder: () =>
                    FakeCameraDeviceGateway(nextCaptureBytes: student1Png),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sınavsız Form Okut'), findsOneWidget);

        // İkinci karttaki ("Sınavsız Form Okut") Kamera ile Okut butonuna basılır
        await tester.scrollUntilVisible(
          find.text('Kamera ile Okut').last,
          120,
        );
        await tester.tap(find.text('Kamera ile Okut').last);
        await tester.pumpAndSettle();

        expect(find.byType(LiveCameraScannerView), findsOneWidget);
        expect(find.text('Test Modu (Kaydedilmez)'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Fotoğraf Çek'));
        for (int i = 0; i < 120; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          });
          await tester.pump();
          if (find.text('Okunan Cevaplar').evaluate().isNotEmpty) break;
        }
        await tester.pumpAndSettle();

        // Ham değerler gösterilir; puan, doğru/yanlış veya kayıt butonları GÖSTERİLMEZ
        expect(find.text('102030'), findsOneWidget);
        expect(find.text('1: A'), findsOneWidget);
        expect(find.text('9: C'), findsOneWidget);
        expect(find.text('10: Boş'), findsOneWidget);
        expect(find.text('Doğru'), findsNothing);
        expect(find.text('Puan'), findsNothing);
        expect(find.text('Sonraki Kağıt'), findsNothing);
        expect(find.text('Kaydet ve Çık'), findsNothing);
        expect(find.text('Tekrar Çek'), findsOneWidget);
        expect(find.text('Kapat'), findsOneWidget);

        // Kapat basılınca tarayıcıdan çıkılır ve geçici test sonucu tamamen temizlenir (sızıntı olmaz)
        await tester.tap(find.text('Kapat'));
        await tester.pumpAndSettle();

        expect(find.byType(LiveCameraScannerView), findsNothing);
        expect(find.text('Test Modu (Kaydedilmez)'), findsNothing);
        expect(find.text('102030'), findsNothing);
        expect(await emptyExamRepo.getAllExams(), isEmpty);
      },
    );

    test(
      'Aktif Sınav Modu ile Sınavsız Test Modu arasında hiçbir öğrenci numarası, '
      'cevap veya önizleme görseli sızıntısı (cross-contamination) yaşanmaz',
      () async {
        final InMemoryTemplateRepository templateRepo =
            InMemoryTemplateRepository(
              initialTemplates: <OpticalTemplateMap>[sampleTemplate],
            );
        final DateTime now = DateTime.utc(2026, 12, 23);
        final Exam exam = Exam(
          id: 'exam_iso_1',
          title: 'İzolasyon Kontrol Sınavı',
          templateId: sampleTemplate.id,
          wrongPenaltyRatio: 0,
          answerKeys: <String, Map<int, String>>{
            'A': <int, String>{for (int q = 1; q <= 10; q++) q: 'A'},
          },
          createdAt: now,
          updatedAt: now,
        );
        final InMemoryExamRepository examRepo = InMemoryExamRepository();
        await examRepo.saveExam(exam);

        final ScannerViewModel vm = ScannerViewModel(
          templateRepository: templateRepo,
          examRepository: examRepo,
        );
        // Depo yüklemelerinin tamamlanmasını bekle
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // 1. Önce Aktif Sınav modunda 1. öğrenci (102030) okutulur
        await vm.scanRawBytes(student1Png);
        expect(vm.isLastResultTestMode, isFalse);
        expect(vm.lastResult?.studentId, equals('102030'));
        expect(vm.lastGradedResult?.studentNumber, equals('102030'));
        expect(vm.lastGradedResult?.correctCount, equals(8));
        expect(vm.lastExamTitle, equals('İzolasyon Kontrol Sınavı'));
        final Uint8List examOverlayBytes = Uint8List.fromList(
          vm.lastResult!.debugOverlayPngBytes,
        );

        // 2. Ardından Sınavsız Test Modunda 2. kağıt (204060) okutulur:
        //    Önceki sınav puanı, başlığı ve öğrenci numarası tamamen temizlenmelidir!
        await vm.scanTestTemplateRawBytes(
          student2Png,
          template: sampleTemplate,
        );
        expect(vm.isLastResultTestMode, isTrue);
        expect(vm.lastResult?.studentId, equals('204060'));
        expect(vm.lastGradedResult, isNull);
        expect(vm.lastExamTitle, isNull);
        expect(vm.lastResult!.answers[8].selectedOption, equals('A'));
        expect(vm.lastResult!.debugOverlayPngBytes, isNot(equals(examOverlayBytes)));
        // Test modu SQLite/depoya yeni öğrenci kaydetmemelidir
        expect((await examRepo.getResultsForExam(exam.id)).length, equals(1));

        // 3. Kapat / yeni oturum sıfırlaması tüm alanları boşaltır
        vm.clearActiveScanState();
        expect(vm.displayState, isNull);
        expect(vm.lastResult, isNull);
        expect(vm.lastGradedResult, isNull);
        expect(vm.isLastResultTestMode, isFalse);

        vm.dispose();
      },
    );
  });
}
