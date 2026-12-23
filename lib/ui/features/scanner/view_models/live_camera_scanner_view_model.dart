import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../data/services/camera/camera_device_gateway.dart';
import '../../../../data/services/omr/live_frame_analyzer.dart';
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

/// Canlı kamera başlatma ve donanım hazırlık durumları.
enum LiveCameraLifecycleStatus {
  /// Kamera başlatılıyor.
  initializing,

  /// Kamera önizlemesi ve canlı analiz aktif.
  ready,

  /// Uygulama arka plana alındığı için kamera geçici olarak duraklatıldı.
  pausedByLifecycle,

  /// Kamera izni reddedildi veya donanım/emülatör kamerası kullanılamıyor.
  unavailable,
}

/// Canlı kamera önizlemesini, aralıklı (throttled) 4 köşe hizalama ve sabitlik
/// analizini, otomatik çekim + manuel deklanşör akışını ve **otomatik kaydetme
/// yapmadan** öğretmenin onayına (`Tekrar Çek` / `Sonraki Kağıt` / `Kaydet ve Çık`)
/// sunan OMR okuyucu ViewModel'i.
class LiveCameraScannerViewModel extends ChangeNotifier {
  /// Yeni bir [LiveCameraScannerViewModel.new] oluşturur.
  LiveCameraScannerViewModel({
    TemplateRepository? templateRepository,
    required ExamRepository examRepository,
    String? initialExamId,
    OpticalTemplateMap? explicitTemplate,
    bool singleScanMode = false,
    bool isTestMode = false,
    CameraDeviceGateway? cameraGateway,
    LiveFrameAnalyzer frameAnalyzer = const LiveFrameAnalyzer(),
    FrameStabilityTracker? stabilityTracker,
    ImagePicker? imagePicker,
    GradeScanResultUseCase gradeUseCase = const GradeScanResultUseCase(),
    Duration frameAnalysisInterval = const Duration(milliseconds: 260),
    Duration autoCaptureErrorCooldown = const Duration(milliseconds: 1400),
  }) : assert(
         templateRepository != null || explicitTemplate != null,
         'templateRepository veya explicitTemplate sağlanmalıdır.',
       ),
       _templateRepository = templateRepository, // ignore: prefer_initializing_formals
       _examRepository = examRepository, // ignore: prefer_initializing_formals
       _activeExamId = initialExamId,
       _explicitTemplate = explicitTemplate, // ignore: prefer_initializing_formals
       _singleScanMode = singleScanMode, // ignore: prefer_initializing_formals
       _isTestMode = isTestMode, // ignore: prefer_initializing_formals
       _cameraGateway = cameraGateway ?? FlutterCameraDeviceGateway(),
       _frameAnalyzer = frameAnalyzer, // ignore: prefer_initializing_formals
       _stabilityTracker = stabilityTracker ?? FrameStabilityTracker(),
       _imagePicker = imagePicker ?? ImagePicker(),
       _gradeUseCase = gradeUseCase, // ignore: prefer_initializing_formals
       _frameAnalysisInterval = frameAnalysisInterval, // ignore: prefer_initializing_formals
       _autoCaptureErrorCooldown = autoCaptureErrorCooldown { // ignore: prefer_initializing_formals
    resetSessionState(notify: false);
    _examRepository.addListener(_loadExams);
    _loadExams();
  }

  final TemplateRepository? _templateRepository;
  final ExamRepository _examRepository;
  final OpticalTemplateMap? _explicitTemplate;
  final bool _singleScanMode;
  final bool _isTestMode;
  final CameraDeviceGateway _cameraGateway;
  final LiveFrameAnalyzer _frameAnalyzer;
  final FrameStabilityTracker _stabilityTracker;
  final ImagePicker _imagePicker;
  final GradeScanResultUseCase _gradeUseCase;
  final Duration _frameAnalysisInterval;
  final Duration _autoCaptureErrorCooldown;

  List<Exam> _exams = <Exam>[];
  String? _activeExamId;

  LiveCameraLifecycleStatus _cameraStatus =
      LiveCameraLifecycleStatus.initializing;
  CameraFailureKind? _cameraFailureKind;
  String? _cameraUnavailableMessage;

  bool _isTorchEnabled = false;
  bool _isAutoCaptureEnabled = true;
  bool _isAnalyzingFrame = false;
  bool _isProcessingCapture = false;
  bool _isSavingResult = false;

  DateTime _lastFrameSampledAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _cooldownUntil = DateTime.fromMillisecondsSinceEpoch(0);

  ScanResult? _stagedResult;
  StudentExamResult? _stagedGradedResult;
  OpticalTemplateMap? _stagedTemplate;
  bool _stagedTemplateHasStudentId = true;
  bool _stagedTemplateHasBooklet = true;

  ScanResult? _lastCompletedScanResult;
  StudentExamResult? _lastCompletedGradedResult;
  OpticalTemplateMap? _lastCompletedTemplate;

  String? _transientScanError;
  int _sessionScanCount = 0;
  bool _disposed = false;

  /// Kamera donanım geçidi (önizleme bileşeni oluşturmak için).
  CameraDeviceGateway get cameraGateway => _cameraGateway;

  /// Kamera yaşam döngüsü hazırlık durumu.
  LiveCameraLifecycleStatus get cameraStatus => _cameraStatus;

  /// Kamera kullanılamıyorsa hata kategorisi.
  CameraFailureKind? get cameraFailureKind => _cameraFailureKind;

  /// Kamera kullanılamıyorsa öğretmene gösterilecek Türkçe açıklama.
  String? get cameraUnavailableMessage => _cameraUnavailableMessage;

  /// Fenerin (torch) açık olup olmadığı.
  bool get isTorchEnabled => _isTorchEnabled;

  /// Otomatik yakalamanın (Auto-Capture) etkin olup olmadığı.
  bool get isAutoCaptureEnabled => _isAutoCaptureEnabled;

  /// Fotoğraf çekimi ve OMR değerlendirmesi sürerken `true`.
  bool get isProcessingCapture => _isProcessingCapture;

  /// Sonuç SQLite'a kaydedilirken `true`.
  bool get isSavingResult => _isSavingResult;

  /// Aktif sınav kimliği.
  String? get activeExamId => _activeExamId;

  /// Seçili aktif sınav nesnesi (`Test Modu` ise her zaman `null`).
  Exam? get activeExam {
    if (_isTestMode || _activeExamId == null) return null;
    for (final Exam e in _exams) {
      if (e.id == _activeExamId) return e;
    }
    return null;
  }

  /// Bu oturumda SQLite'a kaydedilen toplam kağıt sayısı.
  int get sessionScanCount => _sessionScanCount;

  /// Henüz kaydedilmemiş, alt onay panelinde öğretmenin onayını bekleyen okuma sonucu.
  ScanResult? get activeResult => _stagedResult;

  /// Henüz kaydedilmemiş, alt onay panelinde gösterilen puanlanmış öğrenci sonucu.
  StudentExamResult? get activeGradedResult =>
      _isTestMode ? null : _stagedGradedResult;

  /// Bekleyen kağıdın şablonunda Öğrenci Numarası kodlama bölümünün olup olmadığı.
  bool get stagedTemplateHasStudentId => _stagedTemplateHasStudentId;

  /// Bekleyen kağıdın şablonunda Kitapçık Türü kodlama bölümünün olup olmadığı.
  bool get stagedTemplateHasBooklet => _stagedTemplateHasBooklet;

  /// Tarayıcının sınavsız ve kayıtsız Test Modunda çalışıp çalışmadığı.
  bool get isTestMode => _isTestMode;

  /// Oturum boyunca en son kaydedilen (veya tekli modda okunan) ham okuma sonucu.
  ScanResult? get lastCompletedScanResult => _lastCompletedScanResult;

  /// Oturum boyunca en son SQLite'a kaydedilen puanlama sonucu.
  StudentExamResult? get lastCompletedGradedResult =>
      _lastCompletedGradedResult;

  /// Oturum boyunca en son kaydedilen okumada kullanılan optik şablon.
  OpticalTemplateMap? get lastCompletedTemplate => _lastCompletedTemplate;

  /// Canlı okuma sırasında oluşan son geçici uyarı veya hata mesajı.
  String? get transientScanError => _transientScanError;

  /// `[0.0, 1.0]` aralığında otomatik çekim sabitleme ilerlemesi.
  double get stabilityProgress => _stabilityTracker.stabilityProgress;

  /// Köşeler hizalanmış ve sabit tutuluyorsa `true`.
  bool get isSheetAligned =>
      _stabilityTracker.guidanceState == LiveScannerGuidanceState.holdSteady;

  /// Anlık kamera yönlendirme aşaması.
  LiveScannerGuidanceState get guidanceState {
    if (_isProcessingCapture) {
      return LiveScannerGuidanceState.reading;
    }
    return _stabilityTracker.guidanceState;
  }

  /// Canlı hizalama çerçevesi altında gösterilecek Türkçe durum ipucu.
  String get statusHintText {
    switch (guidanceState) {
      case LiveScannerGuidanceState.reading:
        return 'Okunuyor...';
      case LiveScannerGuidanceState.holdSteady:
        return 'Sabit tutun...';
      case LiveScannerGuidanceState.alignSheet:
        return 'Kağıdı çerçeveye hizalayın';
    }
  }

  /// Onay paneli açıkken veya tekli okuma tamamlandığında canlı çekim duraklatılır.
  bool get isResultOverlayOpen =>
      _stagedResult != null || isSingleScanCompleted;

  /// Tekli okuma (ör. cevap anahtarı kağıttan okuma) başarıyla tamamlandıysa `true`.
  bool get isSingleScanCompleted =>
      _singleScanMode && _lastCompletedScanResult != null;

  @override
  void dispose() {
    _disposed = true;
    _examRepository.removeListener(_loadExams);
    _cameraGateway.disposeCamera();
    super.dispose();
  }

  /// Yeni tarama oturumu başlatılırken tüm geçici ve tamamlanmış okuma durumlarını temizler.
  void resetSessionState({bool notify = true}) {
    _stagedResult = null;
    _stagedGradedResult = null;
    _stagedTemplate = null;
    _lastCompletedScanResult = null;
    _lastCompletedGradedResult = null;
    _lastCompletedTemplate = null;
    _transientScanError = null;
    _sessionScanCount = 0;
    _stabilityTracker.reset();
    if (notify && !_disposed) {
      notifyListeners();
    }
  }

  /// Kamerayı başlatır ve canlı hizalama kare akışını devreye alır.
  Future<void> initializeCamera() async {
    if (_disposed) return;

    _cameraStatus = LiveCameraLifecycleStatus.initializing;
    _cameraFailureKind = null;
    _cameraUnavailableMessage = null;
    _stabilityTracker.reset();
    notifyListeners();

    try {
      await _cameraGateway.initialize();
      if (_disposed) {
        await _cameraGateway.disposeCamera();
        return;
      }
      _isTorchEnabled = _cameraGateway.isTorchEnabled;
      _cameraStatus = LiveCameraLifecycleStatus.ready;
      notifyListeners();

      if (!isResultOverlayOpen) {
        await _startLiveStreamIfReady();
      }
    } on CameraGatewayException catch (e) {
      if (_disposed) return;
      _cameraStatus = LiveCameraLifecycleStatus.unavailable;
      _cameraFailureKind = e.kind;
      _cameraUnavailableMessage = e.message;
      _isTorchEnabled = false;
      notifyListeners();
    } catch (_) {
      if (_disposed) return;
      _cameraStatus = LiveCameraLifecycleStatus.unavailable;
      _cameraFailureKind = CameraFailureKind.hardwareUnavailable;
      _cameraUnavailableMessage =
          'Kameraya erişilemedi. Galeriden fotoğraf seçerek kağıtları okutmaya devam edebilirsiniz.';
      _isTorchEnabled = false;
      notifyListeners();
    }
  }

  /// Uygulama arka plana geçtiğinde kamerayı güvenli şekilde serbest bırakır.
  Future<void> handleAppPaused() async {
    if (_disposed) return;
    if (_cameraStatus == LiveCameraLifecycleStatus.unavailable) return;

    _stabilityTracker.reset();
    _isTorchEnabled = false;
    _cameraStatus = LiveCameraLifecycleStatus.pausedByLifecycle;
    notifyListeners();
    await _cameraGateway.disposeCamera();
  }

  /// Uygulama tekrar ön plana döndüğünde kamerayı yeniden başlatır.
  Future<void> handleAppResumed() async {
    if (_disposed) return;
    if (_cameraStatus == LiveCameraLifecycleStatus.pausedByLifecycle) {
      await initializeCamera();
    }
  }

  /// Fener (flaş ışığı) modunu açıp kapatır.
  Future<String?> toggleTorch() async {
    if (_cameraStatus != LiveCameraLifecycleStatus.ready ||
        _isProcessingCapture) {
      return null;
    }
    try {
      _isTorchEnabled = await _cameraGateway.toggleTorch();
      if (!_disposed) notifyListeners();
      return null;
    } on CameraGatewayException catch (e) {
      return e.message;
    } catch (_) {
      return 'Fener durumu değiştirilemedi.';
    }
  }

  /// Otomatik yakalama (Auto-Capture) modunu açıp kapatır.
  void toggleAutoCapture() {
    _isAutoCaptureEnabled = !_isAutoCaptureEnabled;
    _stabilityTracker.reset();
    notifyListeners();
  }

  /// Manuel deklanşör düğmesine basıldığında yüksek çözünürlüklü fotoğraf çeker ve değerlendirir.
  Future<void> captureManualAndScan() async {
    if (_isProcessingCapture ||
        _cameraStatus != LiveCameraLifecycleStatus.ready ||
        isResultOverlayOpen) {
      return;
    }
    await _captureFromCameraAndProcess();
  }

  /// Emülatör veya izin reddi durumunda galeriden görsel seçip değerlendirir.
  Future<void> pickFromGalleryAndScan() async {
    if (_isProcessingCapture) return;

    try {
      await _cameraGateway.stopFrameStream();
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (picked == null) {
        if (!isResultOverlayOpen) {
          await _startLiveStreamIfReady();
        }
        return;
      }

      final Uint8List bytes = await picked.readAsBytes();
      await processCapturedBytes(bytes);
    } catch (_) {
      _transientScanError = 'Görsel galeriden alınamadı.';
      if (!_disposed) notifyListeners();
      if (!isResultOverlayOpen) {
        await _startLiveStreamIfReady();
      }
    }
  }

  /// Onay bekleyen sonucun öğrenci numarasını / etiketini isteğe bağlı olarak günceller.
  void updateStagedStudentNumber(String value) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty || _stagedGradedResult == null || _isTestMode) return;
    _stagedGradedResult = _stagedGradedResult!.copyWith(studentNumber: trimmed);
    notifyListeners();
  }

  /// **"Tekrar Çek"**: Mevcut okuma sonucunu SQLite'a **kaydetmeden** tamamen sıfırlar
  /// ve kamerayı anında yeniden taramaya hazır hale getirir.
  Future<void> discardStagedAndRescan() async {
    _stagedResult = null;
    _stagedGradedResult = null;
    _stagedTemplate = null;
    if (_isTestMode) {
      _lastCompletedScanResult = null;
      _lastCompletedGradedResult = null;
      _lastCompletedTemplate = null;
    }
    _transientScanError = null;
    _stabilityTracker.reset();
    if (!_disposed) notifyListeners();

    await _startLiveStreamIfReady();
  }

  /// Geri tuşu, sol üst `X` veya Test Modu `Kapat` düğmesiyle çıkılırken
  /// kaydedilmemiş tarama durumunu hiçbir veritabanı kaydı veya durum sızıntısı
  /// bırakmadan sıfırlar.
  void discardUnsavedOnExit() {
    _stagedResult = null;
    _stagedGradedResult = null;
    _stagedTemplate = null;
    _transientScanError = null;
    if (_isTestMode || (!_singleScanMode && _sessionScanCount == 0)) {
      _lastCompletedScanResult = null;
      _lastCompletedGradedResult = null;
      _lastCompletedTemplate = null;
    }
    _stabilityTracker.reset();
  }

  /// Onay bekleyen öğrenci numarası bu sınavda daha önce kaydedilmişse mevcut kaydı döner.
  Future<StudentExamResult?> checkExistingDuplicateForStaged() async {
    if (_isTestMode) return null;
    final StudentExamResult? staged = _stagedGradedResult;
    if (staged == null) return null;
    return _examRepository.findResultByStudentNumber(
      examId: staged.examId,
      studentNumber: staged.studentNumber,
    );
  }

  /// Onay bekleyen sonucu SQLite veritabanına kalıcı olarak kaydeder.
  ///
  /// [resumeScanning] `true` ise (**"Sonraki Kağıt"**) kayıttan hemen sonra
  /// canlı taramayı yeniden başlatır; `false` ise (**"Kaydet ve Çık"**) ekranın
  /// kapatılabilmesi için kamera akışını başlatmaz.
  Future<bool> commitStagedResult({
    String? overwriteExistingId,
    required bool resumeScanning,
  }) async {
    if (_isTestMode) return false;
    final ScanResult? scan = _stagedResult;
    final StudentExamResult? graded = _stagedGradedResult;
    final OpticalTemplateMap? tpl = _stagedTemplate;
    if (scan == null || _isSavingResult) return false;

    _isSavingResult = true;
    notifyListeners();

    try {
      if (graded != null) {
        final StudentExamResult toSave = overwriteExistingId != null
            ? graded.copyWith(id: overwriteExistingId)
            : graded;
        await _examRepository.saveStudentResult(toSave);
        _lastCompletedGradedResult = toSave;
      }

      _lastCompletedScanResult = _cloneFreshScanResult(scan);
      _lastCompletedTemplate = tpl;
      _sessionScanCount += 1;

      _stagedResult = null;
      _stagedGradedResult = null;
      _stagedTemplate = null;
      _transientScanError = null;
      _stabilityTracker.reset();
    } finally {
      _isSavingResult = false;
      if (!_disposed) notifyListeners();
    }

    if (resumeScanning && !_disposed) {
      await _startLiveStreamIfReady();
    }
    return true;
  }

  /// Yakalanan yüksek çözünürlüklü [imageBytes] fotoğrafını 4 köşe hizalamasıyla
  /// okur ve puanlar; ancak öğretmen onaylayana kadar SQLite'a **kaydetmez**.
  Future<void> processCapturedBytes(Uint8List imageBytes) async {
    if (_isProcessingCapture || _disposed) return;

    final Uint8List isolatedInputBytes = Uint8List.fromList(imageBytes);

    _isProcessingCapture = true;
    _stagedResult = null;
    _stagedGradedResult = null;
    _stagedTemplate = null;
    _transientScanError = null;
    _stabilityTracker.reset();
    notifyListeners();

    bool succeeded = false;

    try {
      if (_isTestMode && _explicitTemplate != null) {
        // Sınavsız Test Modu: Yalnızca seçili formun koordinatlarıyla ham okuma yapılır;
        // puan hesaplanmaz, cevap anahtarı kullanılmaz ve SQLite'a kayıt yazılmaz.
        final OpticalTemplateMap fixedTemplate = _explicitTemplate;
        final ScanResult result = await Isolate.run<ScanResult>(
          () => const OmrScannerService().scanImageBytes(
            imageBytes: isolatedInputBytes,
            template: fixedTemplate,
          ),
        );
        if (_disposed) return;
        _stagedTemplate = fixedTemplate;
        _stagedTemplateHasStudentId = fixedTemplate.hasStudentId;
        _stagedTemplateHasBooklet = fixedTemplate.hasBookletType;
        _stagedResult = _cloneFreshScanResult(result);
        _stagedGradedResult = null;
        _lastCompletedScanResult = null;
        _lastCompletedGradedResult = null;
        _lastCompletedTemplate = null;
        succeeded = true;
      } else if (_singleScanMode && _explicitTemplate != null) {
        final OpticalTemplateMap fixedTemplate = _explicitTemplate;
        final ScanResult result = await Isolate.run<ScanResult>(
          () => const OmrScannerService().scanImageBytes(
            imageBytes: isolatedInputBytes,
            template: fixedTemplate,
          ),
        );
        if (_disposed) return;
        _lastCompletedScanResult = _cloneFreshScanResult(result);
        _lastCompletedGradedResult = null;
        _lastCompletedTemplate = fixedTemplate;
        _sessionScanCount += 1;
        succeeded = true;
      } else {
        final Exam? currentExam = activeExam;
        if (currentExam == null && _explicitTemplate == null) {
          _transientScanError =
              'Okuma yapılacak aktif sınav bulunamadı. Lütfen önce sınav seçin.';
        } else if (currentExam != null) {
          final TemplateRepository templateRepo = _templateRepository!;
          final Exam freshExam =
              (await _examRepository.getExamById(currentExam.id)) ??
              currentExam;
          final OpticalTemplateMap? examTemplate =
              _explicitTemplate ??
              await templateRepo.getTemplateById(freshExam.templateId);

          if (examTemplate == null) {
            _transientScanError =
                'Aktif sınavın optik formu bulunamadığı için okuma yapılamadı.';
          } else {
            final Map<String, Map<int, String>> examAnswerKeys =
                <String, Map<int, String>>{
                  for (final MapEntry<String, Map<int, String>> entry
                      in freshExam.answerKeys.entries)
                    entry.key: Map<int, String>.unmodifiable(entry.value),
                };

            final ScanResult result = await Isolate.run<ScanResult>(
              () => const OmrScannerService().scanImageBytes(
                imageBytes: isolatedInputBytes,
                template: examTemplate,
                answerKeys: examAnswerKeys,
              ),
            );
            if (_disposed) return;

            final ScanResult isolatedScan = _cloneFreshScanResult(result);
            final List<StudentExamResult> existingResults =
                await _examRepository.getResultsForExam(freshExam.id);
            final String autoLabel = _generateNextAutoLabel(existingResults);

            final StudentExamResult graded = _gradeUseCase.execute(
              exam: freshExam,
              template: examTemplate,
              scanResult: isolatedScan,
              fallbackStudentNumber: autoLabel,
            );

            _stagedTemplate = examTemplate;
            _stagedTemplateHasStudentId = examTemplate.hasStudentId;
            _stagedTemplateHasBooklet = examTemplate.hasBookletType;
            _stagedResult = isolatedScan;
            _stagedGradedResult = graded;
            succeeded = true;
          }
        } else {
          final OpticalTemplateMap fixedTemplate = _explicitTemplate!;
          final ScanResult result = await Isolate.run<ScanResult>(
            () => const OmrScannerService().scanImageBytes(
              imageBytes: isolatedInputBytes,
              template: fixedTemplate,
            ),
          );
          if (_disposed) return;
          _stagedTemplate = fixedTemplate;
          _stagedTemplateHasStudentId = fixedTemplate.hasStudentId;
          _stagedTemplateHasBooklet = fixedTemplate.hasBookletType;
          _stagedResult = _cloneFreshScanResult(result);
          _stagedGradedResult = null;
          succeeded = true;
        }
      }
    } on GradingException catch (e) {
      _transientScanError = e.message;
    } on OmrScanException catch (e) {
      _transientScanError = e.message;
    } catch (_) {
      _transientScanError =
          'Optik kağıt okunamadı. Kağıdın dört köşesini çerçeveye hizalayıp tekrar deneyin.';
    } finally {
      _isProcessingCapture = false;
      if (!succeeded) {
        _cooldownUntil = DateTime.now().add(_autoCaptureErrorCooldown);
      }
      if (!_disposed) notifyListeners();
    }

    if (!succeeded && !_disposed && !isResultOverlayOpen) {
      await _startLiveStreamIfReady();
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

  Future<void> _startLiveStreamIfReady() async {
    if (_disposed ||
        _cameraStatus != LiveCameraLifecycleStatus.ready ||
        isResultOverlayOpen ||
        _isProcessingCapture) {
      return;
    }

    await _cameraGateway.startFrameStream(
      shouldSampleFrame: _shouldSampleIncomingFrame,
      onFrame: _handleSampledFrame,
    );
  }

  bool _shouldSampleIncomingFrame() {
    if (_disposed ||
        !_isAutoCaptureEnabled ||
        _isAnalyzingFrame ||
        _isProcessingCapture ||
        isResultOverlayOpen) {
      return false;
    }

    final DateTime now = DateTime.now();
    if (now.isBefore(_cooldownUntil)) {
      return false;
    }
    if (now.difference(_lastFrameSampledAt) < _frameAnalysisInterval) {
      return false;
    }

    _lastFrameSampledAt = now;
    return true;
  }

  Future<void> _handleSampledFrame(DownsampledGrayFrame frame) async {
    if (_isAnalyzingFrame ||
        _isProcessingCapture ||
        isResultOverlayOpen ||
        _disposed) {
      return;
    }

    _isAnalyzingFrame = true;
    final LiveScannerGuidanceState prevGuidance = guidanceState;
    final int prevStableCount = _stabilityTracker.stableFrameCount;

    try {
      final FrameAlignmentReport report = await _frameAnalyzer.analyzeFrame(
        frame,
      );
      if (_disposed || _isProcessingCapture || isResultOverlayOpen) {
        return;
      }

      final bool triggerAutoCapture = _stabilityTracker.recordReport(report);

      if (report.isAligned && _transientScanError != null) {
        _transientScanError = null;
        notifyListeners();
      } else if (guidanceState != prevGuidance ||
          _stabilityTracker.stableFrameCount != prevStableCount) {
        notifyListeners();
      }

      if (triggerAutoCapture && _isAutoCaptureEnabled) {
        await _captureFromCameraAndProcess();
      }
    } finally {
      _isAnalyzingFrame = false;
    }
  }

  Future<void> _captureFromCameraAndProcess() async {
    if (_isProcessingCapture || _disposed) return;

    _isProcessingCapture = true;
    _transientScanError = null;
    notifyListeners();

    Uint8List? photoBytes;
    try {
      photoBytes = await _cameraGateway.captureHighResPhoto();
    } on CameraGatewayException catch (e) {
      _transientScanError = e.message;
      _isProcessingCapture = false;
      _stabilityTracker.reset();
      _cooldownUntil = DateTime.now().add(_autoCaptureErrorCooldown);
      if (!_disposed) notifyListeners();
      await _startLiveStreamIfReady();
      return;
    } catch (_) {
      _transientScanError = 'Fotoğraf yakalanamadı. Lütfen tekrar deneyin.';
      _isProcessingCapture = false;
      _stabilityTracker.reset();
      _cooldownUntil = DateTime.now().add(_autoCaptureErrorCooldown);
      if (!_disposed) notifyListeners();
      await _startLiveStreamIfReady();
      return;
    }

    _isProcessingCapture = false;
    await processCapturedBytes(photoBytes);
  }

  Future<void> _loadExams() async {
    final List<Exam> loaded = await _examRepository.getAllExams();
    if (_disposed) return;
    _exams = loaded;

    if (_activeExamId != null &&
        !loaded.any((Exam e) => e.id == _activeExamId)) {
      _activeExamId = null;
    }
    notifyListeners();
  }
}
