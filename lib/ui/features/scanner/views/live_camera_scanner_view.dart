import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../data/services/camera/camera_device_gateway.dart';
import '../../../../data/services/omr/live_frame_analyzer.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/exam/student_exam_result.dart';
import '../../../../domain/models/scan/scan_result.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../view_models/live_camera_scanner_view_model.dart';
import '../widgets/camera_alignment_overlay.dart';
import '../widgets/live_scan_result_sheet.dart';

/// Tamamlanan canlı tarama oturumunun özet çıktısı.
class LiveCameraSessionOutcome {
  /// Yeni bir [LiveCameraSessionOutcome.new] oluşturur.
  const LiveCameraSessionOutcome({
    this.lastScanResult,
    this.lastGradedResult,
    this.lastTemplate,
    required this.scannedCount,
  });

  /// Oturumda kaydedilen (veya tekli modda okunan) en son optik kağıt sonucu.
  final ScanResult? lastScanResult;

  /// Oturumda kaydedilen en son öğrenci sınav sonucu.
  final StudentExamResult? lastGradedResult;

  /// Oturumda kaydedilen okumada kullanılan optik form şablonu.
  final OpticalTemplateMap? lastTemplate;

  /// Oturum boyunca SQLite'a kaydedilen toplam kağıt sayısı.
  final int scannedCount;
}

/// Otomatik 4 köşe hizalama / sabitleme algılayıcılı (Auto-Capture), manuel
/// deklanşörlü, fener destekli ve `Tekrar Çek` / `Sonraki Kağıt` / `Kaydet ve Çık`
/// onay akışlı canlı kamera OMR okuyucu ekranı.
class LiveCameraScannerView extends StatefulWidget {
  /// Yeni bir [LiveCameraScannerView.new] oluşturur.
  const LiveCameraScannerView({
    super.key,
    this.templateRepository,
    required this.examRepository,
    this.initialExamId,
    this.explicitTemplate,
    this.singleScanMode = false,
    this.isTestMode = false,
    this.customHeaderLabel,
    this.customHeaderTitle,
    this.cameraGateway,
    this.frameAnalyzer = const LiveFrameAnalyzer(),
    this.stabilityTracker,
    this.imagePicker,
    this.frameAnalysisInterval = const Duration(milliseconds: 260),
  }) : assert(
         templateRepository != null || explicitTemplate != null,
         'templateRepository veya explicitTemplate sağlanmalıdır.',
       );

  /// Aktif sınavın şablonunu çözümlemek için şablon deposu.
  final TemplateRepository? templateRepository;

  /// Puanlama ve sonuç kaydı için sınav deposu.
  final ExamRepository examRepository;

  /// Seçili aktif sınav kimliği.
  final String? initialExamId;

  /// Sabit bir şablona göre okuma yapılacaksa (ör. cevap anahtarı veya sınavsız test) hedef optik şablon.
  final OpticalTemplateMap? explicitTemplate;

  /// `true` ise ilk başarılı okumadan hemen sonra sonucu döndürerek ekranı otomatik kapatır.
  final bool singleScanMode;

  /// `true` ise "Sınavsız Form Okut" test modunda çalışır (puanlama ve SQLite kaydı yapılmaz).
  final bool isTestMode;

  /// Üst çubukta gösterilecek özel üst etiket (ör. `'Cevap Anahtarı Okutma'`).
  final String? customHeaderLabel;

  /// Üst çubukta gösterilecek özel ana başlık.
  final String? customHeaderTitle;

  /// İsteğe bağlı dışarıdan enjekte edilebilen kamera donanım geçidi (testler için).
  final CameraDeviceGateway? cameraGateway;

  /// İsteğe bağlı canlı kare analizcisi.
  final LiveFrameAnalyzer frameAnalyzer;

  /// İsteğe bağlı kararlılık izleyicisi.
  final FrameStabilityTracker? stabilityTracker;

  /// İsteğe bağlı galeri seçicisi.
  final ImagePicker? imagePicker;

  /// Canlı kare analizi örnekleme aralığı.
  final Duration frameAnalysisInterval;

  @override
  State<LiveCameraScannerView> createState() => _LiveCameraScannerViewState();
}

class _LiveCameraScannerViewState extends State<LiveCameraScannerView>
    with WidgetsBindingObserver {
  late final LiveCameraScannerViewModel _viewModel;
  bool _didAutoCloseSingleScan = false;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewModel = LiveCameraScannerViewModel(
      templateRepository: widget.templateRepository,
      examRepository: widget.examRepository,
      initialExamId: widget.initialExamId,
      explicitTemplate: widget.explicitTemplate,
      singleScanMode: widget.singleScanMode,
      isTestMode: widget.isTestMode,
      cameraGateway: widget.cameraGateway,
      frameAnalyzer: widget.frameAnalyzer,
      stabilityTracker: widget.stabilityTracker,
      imagePicker: widget.imagePicker,
      frameAnalysisInterval: widget.frameAnalysisInterval,
    );
    _viewModel.addListener(_handleViewModelUpdate);
    _viewModel.initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _viewModel.removeListener(_handleViewModelUpdate);
    _viewModel.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _viewModel.handleAppPaused();
      case AppLifecycleState.resumed:
        _viewModel.handleAppResumed();
    }
  }

  void _handleViewModelUpdate() {
    if (_viewModel.isSingleScanCompleted &&
        !_didAutoCloseSingleScan &&
        mounted) {
      _didAutoCloseSingleScan = true;
      _closeScanner();
    }
  }

  Future<void> _handleToggleTorch() async {
    final String? err = await _viewModel.toggleTorch();
    if (err != null && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(err),
          ),
        );
    }
  }

  Future<void> _promptEditStudentNumber() async {
    final StudentExamResult? staged = _viewModel.activeGradedResult;
    if (staged == null || !mounted) return;

    final TextEditingController controller = TextEditingController(
      text: staged.studentNumber,
    );
    final String? updated = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          elevation: 0,
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.dividerColor, width: 1.0),
          ),
          title: Text(
            _viewModel.stagedTemplateHasStudentId
                ? 'Öğrenci Numarasını Düzenle'
                : 'Kağıt Etiketini Düzenle',
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Örn: 1024 veya Kağıt #1',
            ),
            onSubmitted: (String val) => Navigator.of(dialogContext).pop(val),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Uygula'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (updated != null && updated.trim().isNotEmpty) {
      _viewModel.updateStagedStudentNumber(updated);
    }
  }

  /// Onay bekleyen sonucu kontrol eder (mükerrerse onay ister) ve SQLite'a kaydeder.
  Future<bool> _confirmAndSaveStaged({required bool resumeScanning}) async {
    final StudentExamResult? existing = await _viewModel
        .checkExistingDuplicateForStaged();

    String? overwriteId;
    if (existing != null) {
      if (!mounted) return false;
      final bool? overwrite = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          final ThemeData theme = Theme.of(dialogContext);
          return AlertDialog(
            elevation: 0,
            backgroundColor: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.dividerColor, width: 1.0),
            ),
            title: const Text('Öğrenci Zaten Okutulmuş'),
            content: Text(
              '${existing.studentNumber} numaralı öğrencinin bu sınavda kayıtlı '
              'bir sonucu bulunuyor. Yeni okuma ile güncellensin mi?',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Güncelle'),
              ),
            ],
          );
        },
      );

      if (overwrite != true) {
        return false;
      }
      overwriteId = existing.id;
    }

    final bool saved = await _viewModel.commitStagedResult(
      overwriteExistingId: overwriteId,
      resumeScanning: resumeScanning,
    );

    if (saved && overwriteId != null && resumeScanning && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(16, 0, 16, 96),
            duration: Duration(seconds: 2),
            content: Text('Öğrenci sonucu güncellendi.'),
          ),
        );
    }

    return saved;
  }

  Future<void> _handleSaveAndNext() async {
    await _confirmAndSaveStaged(resumeScanning: true);
  }

  Future<void> _handleSaveAndExit() async {
    final bool saved = await _confirmAndSaveStaged(resumeScanning: false);
    if (saved && mounted) {
      _closeScanner();
    }
  }

  /// Kaydedilmemiş tarama varsa kaydetmeden iptal eder ve kamera ekranından çıkar.
  void _closeScanner() {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    _viewModel.discardUnsavedOnExit();
    Navigator.of(context).pop(
      LiveCameraSessionOutcome(
        lastScanResult: _viewModel.lastCompletedScanResult,
        lastGradedResult: _viewModel.lastCompletedGradedResult,
        lastTemplate: _viewModel.lastCompletedTemplate,
        scannedCount: _viewModel.sessionScanCount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.cameraSystemOverlayStyle,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, Object? _) {
          if (!didPop) {
            _closeScanner();
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.darkBackground,
          body: ListenableBuilder(
            listenable: _viewModel,
            builder: (BuildContext context, _) {
              final Exam? exam = _viewModel.activeExam;
              final bool isCameraReady =
                  _viewModel.cameraStatus == LiveCameraLifecycleStatus.ready;
              final ScanResult? currentResult = _viewModel.activeResult;
              final bool showResultSheet = currentResult != null;

              return Column(
                children: <Widget>[
                  // 1. Üst Çubuk (Aktif Sınav + Kayıt Sayacı + Fener + Kapat)
                  _LiveScannerTopBar(
                    headerLabel: widget.customHeaderLabel,
                    examTitle: widget.customHeaderTitle ?? exam?.title,
                    scannedCount: (widget.singleScanMode || widget.isTestMode)
                        ? 0
                        : _viewModel.sessionScanCount,
                    isCameraReady: isCameraReady,
                    isTorchEnabled: _viewModel.isTorchEnabled,
                    onToggleTorch: _handleToggleTorch,
                    onClose: _closeScanner,
                  ),

                  // 2. Orta Alan: Kamera Önizleme + 4 Köşe Hizalama veya Yedek Kartı
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        _buildCameraStage(context),

                        if (showResultSheet)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: LiveScanResultSheet(
                              scanResult: currentResult,
                              gradedResult: _viewModel.activeGradedResult,
                              examTitle: exam?.title,
                              hasStudentIdOnTemplate:
                                  _viewModel.stagedTemplateHasStudentId,
                              hasBookletOnTemplate:
                                  _viewModel.stagedTemplateHasBooklet,
                              isTestMode: _viewModel.isTestMode,
                              isSaving: _viewModel.isSavingResult,
                              onEditStudentNumber:
                                  (!_viewModel.isTestMode &&
                                      _viewModel.activeGradedResult != null)
                                  ? _promptEditStudentNumber
                                  : null,
                              onRetake: _viewModel.discardStagedAndRescan,
                              onSaveAndNext: _handleSaveAndNext,
                              onSaveAndExit: _handleSaveAndExit,
                              onCloseTestMode: _closeScanner,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // 3. Alt Deklanşör ve Mod Çubuğu (Sonuç onay paneli kapalıyken gösterilir)
                  if (!showResultSheet && isCameraReady)
                    _LiveScannerBottomControls(
                      isProcessing: _viewModel.isProcessingCapture,
                      isAutoCaptureEnabled: _viewModel.isAutoCaptureEnabled,
                      isAligned: _viewModel.isSheetAligned,
                      onToggleAutoCapture: _viewModel.toggleAutoCapture,
                      onManualShutter: _viewModel.captureManualAndScan,
                      onPickFromGallery: _viewModel.pickFromGalleryAndScan,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCameraStage(BuildContext context) {
    switch (_viewModel.cameraStatus) {
      case LiveCameraLifecycleStatus.initializing:
      case LiveCameraLifecycleStatus.pausedByLifecycle:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const CircularProgressIndicator(color: AppColors.accent),
              const SizedBox(height: 16),
              Text(
                _viewModel.isProcessingCapture
                    ? 'Okunuyor...'
                    : 'Kamera hazırlanıyor...',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.darkTextPrimary,
                ),
              ),
            ],
          ),
        );

      case LiveCameraLifecycleStatus.unavailable:
        return _CameraUnavailableFallback(
          failureKind: _viewModel.cameraFailureKind,
          message:
              _viewModel.cameraUnavailableMessage ??
              'Kameraya erişilemiyor. Galeriden fotoğraf seçerek devam edebilirsiniz.',
          transientError: _viewModel.transientScanError,
          isProcessing: _viewModel.isProcessingCapture,
          onPickFromGallery: _viewModel.pickFromGalleryAndScan,
          onRetryCamera: _viewModel.initializeCamera,
        );

      case LiveCameraLifecycleStatus.ready:
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _viewModel.cameraGateway.buildPreview(),
            CameraAlignmentOverlay(
              guidanceState: _viewModel.guidanceState,
              statusText: _viewModel.statusHintText,
              stabilityProgress: _viewModel.stabilityProgress,
              errorMessage: _viewModel.transientScanError,
            ),
          ],
        );
    }
  }
}

class _LiveScannerTopBar extends StatelessWidget {
  const _LiveScannerTopBar({
    this.headerLabel,
    required this.examTitle,
    required this.scannedCount,
    required this.isCameraReady,
    required this.isTorchEnabled,
    required this.onToggleTorch,
    required this.onClose,
  });

  final String? headerLabel;
  final String? examTitle;
  final int scannedCount;
  final bool isCameraReady;
  final bool isTorchEnabled;
  final VoidCallback onToggleTorch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String resolvedLabel = headerLabel ?? 'Aktif Sınav';

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.darkSurface,
        border: Border(
          bottom: BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'Kapat',
                onPressed: onClose,
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.darkTextPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      resolvedLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.darkTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      examTitle ?? 'Optik Kağıt Okuyucu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.darkTextPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (scannedCount > 0) ...<Widget>[
                const SizedBox(width: 8),
                TallyBadge(
                  label: '$scannedCount kaydedildi',
                  isAccent: true,
                ),
              ],
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: isCameraReady ? onToggleTorch : null,
                style: TextButton.styleFrom(
                  foregroundColor: isTorchEnabled
                      ? AppColors.accent
                      : AppColors.darkTextPrimary,
                  backgroundColor: isTorchEnabled
                      ? AppColors.accentSubtleDark
                      : AppColors.darkSurfaceMuted,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: isTorchEnabled
                          ? AppColors.accent.withValues(alpha: 0.6)
                          : AppColors.darkBorder,
                    ),
                  ),
                ),
                icon: Icon(
                  isTorchEnabled
                      ? Icons.flashlight_on_rounded
                      : Icons.flashlight_off_outlined,
                  size: 18,
                ),
                label: const Text('Fener'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveScannerBottomControls extends StatelessWidget {
  const _LiveScannerBottomControls({
    required this.isProcessing,
    required this.isAutoCaptureEnabled,
    required this.isAligned,
    required this.onToggleAutoCapture,
    required this.onManualShutter,
    required this.onPickFromGallery,
  });

  final bool isProcessing;
  final bool isAutoCaptureEnabled;
  final bool isAligned;
  final VoidCallback onToggleAutoCapture;
  final VoidCallback onManualShutter;
  final VoidCallback onPickFromGallery;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.darkSurface,
        border: Border(
          top: BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: <Widget>[
              // Otomatik Yakalama Anahtarı
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: isProcessing ? null : onToggleAutoCapture,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isAutoCaptureEnabled
                            ? AppColors.accentSubtleDark
                            : AppColors.darkSurfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isAutoCaptureEnabled
                              ? AppColors.accent.withValues(alpha: 0.55)
                              : AppColors.darkBorder,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            isAutoCaptureEnabled
                                ? Icons.auto_awesome_rounded
                                : Icons.pan_tool_alt_outlined,
                            size: 16,
                            color: isAutoCaptureEnabled
                                ? AppColors.accent
                                : AppColors.darkTextSecondary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isAutoCaptureEnabled ? 'Otomatik' : 'Manuel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: isAutoCaptureEnabled
                                    ? AppColors.accent
                                    : AppColors.darkTextSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Manuel Deklanşör Düğmesi
              Semantics(
                button: true,
                enabled: !isProcessing,
                label: 'Fotoğraf Çek',
                child: GestureDetector(
                  onTap: isProcessing ? null : onManualShutter,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isAligned ? AppColors.accent : Colors.white,
                        width: 3,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isProcessing
                            ? AppColors.darkSurfaceMuted
                            : (isAligned ? AppColors.accent : Colors.white),
                      ),
                      child: isProcessing
                          ? const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.accent,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.camera_alt_rounded,
                              size: 24,
                              color: isAligned
                                  ? Colors.white
                                  : AppColors.darkBackground,
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Galeriden Seç Kısayolu
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: isProcessing ? null : onPickFromGallery,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.darkTextPrimary,
                      backgroundColor: AppColors.darkSurfaceMuted,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: AppColors.darkBorder),
                      ),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 17),
                    label: const Text(
                      'Galeri',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CameraUnavailableFallback extends StatelessWidget {
  const _CameraUnavailableFallback({
    required this.failureKind,
    required this.message,
    required this.transientError,
    required this.isProcessing,
    required this.onPickFromGallery,
    required this.onRetryCamera,
  });

  final CameraFailureKind? failureKind;
  final String message;
  final String? transientError;
  final bool isProcessing;
  final VoidCallback onPickFromGallery;
  final VoidCallback onRetryCamera;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isPermission =
        failureKind == CameraFailureKind.permissionDenied;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TallyCard(
            backgroundColor: AppColors.darkSurface,
            borderColor: AppColors.darkBorder,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.darkSurfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.darkBorder),
                  ),
                  child: Icon(
                    isPermission
                        ? Icons.lock_outline_rounded
                        : Icons.no_photography_outlined,
                    color: AppColors.warning,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isPermission
                      ? 'Kamera İzni Gerekli'
                      : 'Kamera Kullanılamıyor',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.darkTextPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.darkTextSecondary,
                  ),
                ),
                if (transientError != null) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      transientError!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.darkTextPrimary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                if (isProcessing)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: CircularProgressIndicator(color: AppColors.accent),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: onPickFromGallery,
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: const Text('Galeriden Seç'),
                      ),
                      OutlinedButton.icon(
                        onPressed: onRetryCamera,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.darkTextPrimary,
                          side: const BorderSide(color: AppColors.darkBorder),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Tekrar Dene'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
