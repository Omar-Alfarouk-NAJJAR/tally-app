import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../data/services/omr/omr_exception.dart';
import '../../../../data/services/omr/omr_scanner_service.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/exam/student_exam_result.dart';
import '../../../../domain/models/scan/bubble_read_status.dart';
import '../../../../domain/models/scan/scan_result.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../../../domain/use_cases/grade_scan_result_use_case.dart';

/// Okuyucu ekranında gösterilen aktif tarama sonucunun modlara göre tamamen
/// yalıtılmış, değiştirilemez (immutable) görünüm durumu.
sealed class ActiveScannerDisplayState {
  /// Yeni bir [ActiveScannerDisplayState.new] oluşturur.
  const ActiveScannerDisplayState({
    required this.sessionToken,
    required this.scanResult,
    required this.template,
  });

  /// Her yeni okuma oturumunda artan benzersiz oturum anahtarı.
  final int sessionToken;

  /// Bu oturuma ait taze kopyalanmış ham OMR sonucu.
  final ScanResult scanResult;

  /// Okumada kullanılan optik form şablonu.
  final OpticalTemplateMap? template;

  /// Sonucun sınavsız Test Moduna ait olup olmadığı.
  bool get isTestMode;
}

/// "Aktif Sınav" modunda puanlanmış okuma görünüm durumu.
final class ExamScanDisplayState extends ActiveScannerDisplayState {
  /// Yeni bir [ExamScanDisplayState.new] oluşturur.
  const ExamScanDisplayState({
    required super.sessionToken,
    required super.scanResult,
    required super.template,
    required this.examId,
    required this.examTitle,
    this.gradedResult,
  });

  /// Okumanın yapıldığı sınav kimliği.
  final String examId;

  /// Okumanın yapıldığı sınav başlığı.
  final String examTitle;

  /// Kaydedilen puanlanmış öğrenci sınav sonucu (mükerrer onay bekliyorsa `null`).
  final StudentExamResult? gradedResult;

  @override
  bool get isTestMode => false;
}

/// "Sınavsız Form Okut" (Test Modu) görünüm durumu; hiçbir sınav veya puan verisi taşımaz.
final class TestScanDisplayState extends ActiveScannerDisplayState {
  /// Yeni bir [TestScanDisplayState.new] oluşturur.
  const TestScanDisplayState({
    required super.sessionToken,
    required super.scanResult,
    required OpticalTemplateMap super.template,
  });

  @override
  bool get isTestMode => true;
}

/// Seçili aktif sınava göre puanlamalı okuma ile "Sınavsız Form Okut"
/// (kaydetmeden ham okuma testi) modlarını birbirinden tamamen yalıtılmış
/// oturum durumlarıyla yöneten ViewModel.
class ScannerViewModel extends ChangeNotifier {
  /// Yeni bir [ScannerViewModel.new] oluşturur.
  ScannerViewModel({
    required TemplateRepository templateRepository,
    required ExamRepository examRepository,
    ImagePicker? imagePicker,
    GradeScanResultUseCase gradeUseCase = const GradeScanResultUseCase(),
  }) : _templateRepository = templateRepository, // ignore: prefer_initializing_formals
       _examRepository = examRepository, // ignore: prefer_initializing_formals
       _imagePicker = imagePicker ?? ImagePicker(),
       _gradeUseCase = gradeUseCase { // ignore: prefer_initializing_formals
    _examRepository.addListener(_loadExams);
    _templateRepository.addListener(_loadTemplates);
    _loadExams();
    _loadTemplates();
  }

  final TemplateRepository _templateRepository;
  final ExamRepository _examRepository;
  final ImagePicker _imagePicker;
  final GradeScanResultUseCase _gradeUseCase;

  List<Exam> _exams = <Exam>[];
  String? _activeExamId;

  List<OpticalTemplateMap> _templates = <OpticalTemplateMap>[];
  String? _selectedTestTemplateId;

  int _sessionCounter = 0;
  ActiveScannerDisplayState? _displayState;

  StudentExamResult? _pendingDuplicateResult;
  String? _errorMessage;
  bool _isScanning = false;
  bool _disposed = false;

  /// Seçilebilir kayıtlı sınavlar listesi.
  List<Exam> get exams => _exams;

  /// Seçili aktif sınavın kimliği.
  String? get activeExamId => _activeExamId;

  /// Seçili aktif sınav nesnesi.
  Exam? get activeExam {
    if (_activeExamId == null) return null;
    for (final Exam e in _exams) {
      if (e.id == _activeExamId) return e;
    }
    return null;
  }

  /// "Sınavsız Form Okut" kartında listelenecek kayıtlı tüm optik formlar.
  List<OpticalTemplateMap> get templates => _templates;

  /// "Sınavsız Form Okut" için seçili optik form kimliği.
  String? get selectedTestTemplateId => _selectedTestTemplateId;

  /// "Sınavsız Form Okut" için seçili optik form nesnesi.
  OpticalTemplateMap? get selectedTestTemplate {
    if (_selectedTestTemplateId == null) return null;
    for (final OpticalTemplateMap t in _templates) {
      if (t.id == _selectedTestTemplateId) return t;
    }
    return null;
  }

  /// Yalıtılmış aktif sonuç görünüm durumu.
  ActiveScannerDisplayState? get displayState => _displayState;

  /// En son tamamlanan ham okuma sonucu.
  ScanResult? get lastResult => _displayState?.scanResult;

  /// En son kaydedilen puanlanmış öğrenci sonucu (`Test Modu` ise her zaman `null`).
  StudentExamResult? get lastGradedResult => switch (_displayState) {
    final ExamScanDisplayState examState => examState.gradedResult,
    _ => null,
  };

  /// En son okumada kullanılan optik form şablonu.
  OpticalTemplateMap? get lastResultTemplate => _displayState?.template;

  /// En son gösterilen sonucun ait olduğu sınav başlığı (`Test Modu` ise `null`).
  String? get lastExamTitle => switch (_displayState) {
    final ExamScanDisplayState examState => examState.examTitle,
    _ => null,
  };

  /// En son gösterilen sonucun "Sınavsız Form Okut" test moduna ait olup olmadığı.
  bool get isLastResultTestMode => _displayState?.isTestMode ?? false;

  /// Aynı öğrenci numarası daha önce okutulmuşsa öğretmenin onayını bekleyen sonuç.
  StudentExamResult? get pendingDuplicateResult => _pendingDuplicateResult;

  /// Kullanıcıya gösterilecek anlaşılır hata veya uyarı mesajı.
  String? get errorMessage => _errorMessage;

  /// Görüntü işleme devam ederken `true` döner.
  bool get isScanning => _isScanning;

  @override
  void dispose() {
    _disposed = true;
    _examRepository.removeListener(_loadExams);
    _templateRepository.removeListener(_loadTemplates);
    super.dispose();
  }

  /// Yeni bir kamera veya galeri oturumuna girerken ya da sonuç kapatılırken
  /// önceki okuma durumunu, puanlamayı ve önizleme tamponunu tamamen sıfırlar.
  void clearActiveScanState({bool clearError = true}) {
    _sessionCounter += 1;
    _displayState = null;
    _pendingDuplicateResult = null;
    if (clearError) {
      _errorMessage = null;
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Aktif sınavı değiştirir ve önceki okuma görünümünü temizler.
  void selectActiveExamId(String? examId) {
    if (_activeExamId == examId) return;
    _activeExamId = examId;
    clearActiveScanState();
  }

  /// "Sınavsız Form Okut" kartındaki hedef optik formu değiştirir ve önceki sonucu temizler.
  void selectTestTemplateId(String? templateId) {
    if (_selectedTestTemplateId == templateId) return;
    _selectedTestTemplateId = templateId;
    clearActiveScanState();
  }

  /// Mükerrer öğrenci numarasının mevcut kaydın üzerine yazılmasını onaylar.
  Future<void> confirmOverwriteDuplicate() async {
    final StudentExamResult? pending = _pendingDuplicateResult;
    if (pending == null) return;
    _pendingDuplicateResult = null;
    await _examRepository.saveStudentResult(pending);

    final ActiveScannerDisplayState? current = _displayState;
    if (current is ExamScanDisplayState) {
      _sessionCounter += 1;
      _displayState = ExamScanDisplayState(
        sessionToken: _sessionCounter,
        scanResult: _cloneFreshScanResult(current.scanResult),
        template: current.template,
        examId: current.examId,
        examTitle: current.examTitle,
        gradedResult: _cloneFreshGradedResult(pending),
      );
    }
    if (!_disposed) notifyListeners();
  }

  /// Mükerrer öğrenci güncellemesini iptal eder.
  void dismissDuplicatePrompt() {
    _pendingDuplicateResult = null;
    clearActiveScanState(clearError: false);
  }

  /// Aktif Sınav canlı kamera oturumundan kaydedilerek dönen sonucu yalıtılmış olarak uygular.
  void applyExamLiveSessionResult({
    required Exam exam,
    required ScanResult? scanResult,
    required StudentExamResult? gradedResult,
    required int scannedCount,
    OpticalTemplateMap? template,
  }) {
    if (scannedCount <= 0 || scanResult == null) {
      clearActiveScanState();
      return;
    }

    _sessionCounter += 1;
    _pendingDuplicateResult = null;
    _errorMessage = null;
    _displayState = ExamScanDisplayState(
      sessionToken: _sessionCounter,
      scanResult: _cloneFreshScanResult(scanResult),
      template: template,
      examId: exam.id,
      examTitle: exam.title,
      gradedResult: gradedResult != null
          ? _cloneFreshGradedResult(gradedResult)
          : null,
    );
    if (!_disposed) notifyListeners();
  }

  /// Cihaz galerisinden bir optik form görseli seçer ve aktif sınavın şablonuna göre puanlar.
  Future<void> pickAndScanFromGallery() async {
    if (_isScanning) return;
    clearActiveScanState();

    if (activeExam == null) {
      _errorMessage = 'Lütfen önce okutma yapılacak aktif sınavı seçin.';
      notifyListeners();
      return;
    }

    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();
      await scanRawBytes(bytes);
    } catch (_) {
      _errorMessage = 'Görsel galeriden alınamadı.';
      if (!_disposed) notifyListeners();
    }
  }

  /// "Sınavsız Form Okut" kartından galeriden görsel seçer ve puanlamadan/kaydetmeden test okur.
  Future<void> pickAndTestTemplateFromGallery() async {
    if (_isScanning) return;
    clearActiveScanState();

    final OpticalTemplateMap? targetTemplate = selectedTestTemplate;
    if (targetTemplate == null) {
      _errorMessage = 'Lütfen önce test edilecek optik formu seçin.';
      notifyListeners();
      return;
    }

    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();
      await scanTestTemplateRawBytes(bytes, template: targetTemplate);
    } catch (_) {
      _errorMessage = 'Görsel galeriden alınamadı.';
      if (!_disposed) notifyListeners();
    }
  }

  /// Verilen [imageBytes] verisini [template] ile sınavsız test modunda (puanlamadan ve kaydetmeden) okur.
  Future<void> scanTestTemplateRawBytes(
    Uint8List imageBytes, {
    OpticalTemplateMap? template,
  }) async {
    clearActiveScanState();

    final OpticalTemplateMap? targetTemplate = template ?? selectedTestTemplate;
    if (targetTemplate == null) {
      _errorMessage = 'Lütfen önce test edilecek optik formu seçin.';
      notifyListeners();
      return;
    }

    final int requestToken = ++_sessionCounter;
    final Uint8List isolatedBytes = Uint8List.fromList(imageBytes);

    _isScanning = true;
    _errorMessage = null;
    _pendingDuplicateResult = null;
    notifyListeners();

    try {
      final ScanResult result = await Isolate.run<ScanResult>(
        () => const OmrScannerService().scanImageBytes(
          imageBytes: isolatedBytes,
          template: targetTemplate,
        ),
      );
      if (_disposed || requestToken != _sessionCounter) return;

      _displayState = TestScanDisplayState(
        sessionToken: requestToken,
        scanResult: _cloneFreshScanResult(result),
        template: targetTemplate,
      );
    } on OmrScanException catch (e) {
      _errorMessage = e.message;
    } catch (_) {
      _errorMessage =
          'Optik kağıt okunurken bir sorun oluştu. Lütfen dört köşenin tam göründüğü net bir fotoğraf deneyin.';
    } finally {
      _isScanning = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Doğrudan verilen [imageBytes] verisini aktif sınavın bağlı şablonuyla okur ve puanlar.
  Future<void> scanRawBytes(Uint8List imageBytes) async {
    clearActiveScanState();

    final Exam? currentExam = activeExam;
    if (currentExam == null) {
      _errorMessage =
          'Okuma yapabilmek için önce bir sınav oluşturup seçmelisiniz.';
      notifyListeners();
      return;
    }

    final int requestToken = ++_sessionCounter;
    final Uint8List isolatedBytes = Uint8List.fromList(imageBytes);

    _isScanning = true;
    _errorMessage = null;
    _pendingDuplicateResult = null;
    notifyListeners();

    try {
      final Exam freshExam =
          (await _examRepository.getExamById(currentExam.id)) ?? currentExam;
      final OpticalTemplateMap? examTemplate = await _templateRepository
          .getTemplateById(freshExam.templateId);

      if (examTemplate == null) {
        _errorMessage =
            'Aktif sınavın optik formu bulunamadığı için okuma yapılamadı.';
        return;
      }

      final Map<String, Map<int, String>> examAnswerKeys =
          <String, Map<int, String>>{
            for (final MapEntry<String, Map<int, String>> entry
                in freshExam.answerKeys.entries)
              entry.key: Map<int, String>.unmodifiable(entry.value),
          };

      final ScanResult result = await Isolate.run<ScanResult>(
        () => const OmrScannerService().scanImageBytes(
          imageBytes: isolatedBytes,
          template: examTemplate,
          answerKeys: examAnswerKeys,
        ),
      );
      if (_disposed || requestToken != _sessionCounter) return;

      final List<StudentExamResult> currentResults = await _examRepository
          .getResultsForExam(freshExam.id);
      final String autoLabel = _generateNextAutoLabel(currentResults);

      final String candidateStudentNo = examTemplate.hasStudentId
          ? result.studentId
          : autoLabel;

      final StudentExamResult? existing = examTemplate.hasStudentId
          ? await _examRepository.findResultByStudentNumber(
              examId: freshExam.id,
              studentNumber: candidateStudentNo,
            )
          : null;

      final ScanResult isolatedScan = _cloneFreshScanResult(result);
      final StudentExamResult graded = _gradeUseCase.execute(
        exam: freshExam,
        template: examTemplate,
        scanResult: isolatedScan,
        existingResultId: existing?.id,
        fallbackStudentNumber: autoLabel,
      );

      final StudentExamResult isolatedGraded = _cloneFreshGradedResult(graded);

      if (existing != null) {
        _pendingDuplicateResult = isolatedGraded;
        _displayState = ExamScanDisplayState(
          sessionToken: requestToken,
          scanResult: isolatedScan,
          template: examTemplate,
          examId: freshExam.id,
          examTitle: freshExam.title,
        );
      } else {
        await _examRepository.saveStudentResult(isolatedGraded);
        _displayState = ExamScanDisplayState(
          sessionToken: requestToken,
          scanResult: isolatedScan,
          template: examTemplate,
          examId: freshExam.id,
          examTitle: freshExam.title,
          gradedResult: isolatedGraded,
        );
      }
    } on GradingException catch (e) {
      _errorMessage = e.message;
    } on OmrScanException catch (e) {
      _errorMessage = e.message;
    } catch (_) {
      _errorMessage =
          'Optik kağıt okunurken bir sorun oluştu. Lütfen dört köşenin tam göründüğü net bir fotoğraf deneyin.';
    } finally {
      _isScanning = false;
      if (!_disposed) notifyListeners();
    }
  }

  static ScanResult _cloneFreshScanResult(ScanResult source) {
    return ScanResult(
      templateId: source.templateId,
      templateName: source.templateName,
      studentId: source.studentId,
      hasStudentIdWarning: source.hasStudentIdWarning,
      bookletType: source.bookletType,
      bookletStatus: source.bookletStatus,
      fullName: source.fullName,
      answers: List<DetectedQuestionAnswer>.unmodifiable(
        source.answers.map(
          (DetectedQuestionAnswer a) => DetectedQuestionAnswer(
            questionNumber: a.questionNumber,
            status: a.status,
            selectedOption: a.selectedOption,
            markedOptions: List<String>.unmodifiable(
              List<String>.of(a.markedOptions),
            ),
            fillRatio: a.fillRatio,
          ),
        ),
      ),
      debugOverlayPngBytes: Uint8List.fromList(source.debugOverlayPngBytes),
      scannedAt: source.scannedAt,
    );
  }

  static StudentExamResult _cloneFreshGradedResult(StudentExamResult source) {
    return StudentExamResult(
      id: source.id,
      examId: source.examId,
      studentNumber: source.studentNumber,
      studentName: source.studentName,
      bookletType: source.bookletType,
      gradedAnswers: List<GradedQuestionItem>.unmodifiable(
        List<GradedQuestionItem>.of(source.gradedAnswers),
      ),
      correctCount: source.correctCount,
      wrongCount: source.wrongCount,
      blankCount: source.blankCount,
      netScore: source.netScore,
      finalScore: source.finalScore,
      scannedAt: source.scannedAt,
      isSynced: source.isSynced,
    );
  }

  String _generateNextAutoLabel(List<StudentExamResult> existingResults) {
    final Set<String> taken = existingResults
        .map((StudentExamResult r) => r.studentNumber)
        .toSet();
    int idx = existingResults.length + 1;
    while (taken.contains('Kağıt #$idx')) {
      idx++;
    }
    return 'Kağıt #$idx';
  }

  Future<void> _loadExams() async {
    final List<Exam> loaded = await _examRepository.getAllExams();
    if (_disposed) return;
    _exams = loaded;

    if (_activeExamId != null &&
        !loaded.any((Exam e) => e.id == _activeExamId)) {
      _activeExamId = null;
      _displayState = null;
    }
    if (_activeExamId == null && loaded.isNotEmpty) {
      _activeExamId = loaded.first.id;
    }
    notifyListeners();
  }

  Future<void> _loadTemplates() async {
    final List<OpticalTemplateMap> loaded = await _templateRepository
        .getAllTemplates(oldestFirst: false);
    if (_disposed) return;
    _templates = loaded;

    if (_selectedTestTemplateId != null &&
        !loaded.any(
          (OpticalTemplateMap t) => t.id == _selectedTestTemplateId,
        )) {
      _selectedTestTemplateId = null;
      if (_displayState is TestScanDisplayState) {
        _displayState = null;
      }
    }
    if (_selectedTestTemplateId == null && loaded.isNotEmpty) {
      _selectedTestTemplateId = loaded.first.id;
    }
    notifyListeners();
  }
}
