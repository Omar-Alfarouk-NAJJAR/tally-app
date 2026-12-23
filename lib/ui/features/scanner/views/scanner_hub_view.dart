import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../core/widgets/tally_dropdown_field.dart';
import '../../../../data/services/camera/camera_device_gateway.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/exam/student_exam_result.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../shell/view_models/navigation_view_model.dart';
import '../view_models/scanner_view_model.dart';
import '../widgets/scan_result_card.dart';
import 'live_camera_scanner_view.dart';

/// Üstte "Aktif Sınav" puanlamalı okuma kartını ve hemen altında
/// herhangi bir optik formu sınav oluşturmadan/kaydetmeden test etmeye yarayan
/// "Sınavsız Form Okut" kartını birbirinden tamamen yalıtılmış oturumlarla sunan Okuyucu ekranı.
class ScannerHubView extends StatefulWidget {
  /// Yeni bir [ScannerHubView.new] oluşturur.
  const ScannerHubView({
    super.key,
    required this.templateRepository,
    required this.examRepository,
    this.navigationViewModel,
    this.cameraGatewayBuilder,
  });

  /// Kayıtlı optik formlar deposu.
  final TemplateRepository templateRepository;

  /// Aktif sınav ve öğrenci sonuçlarının kaydedildiği depo.
  final ExamRepository examRepository;

  /// Sınav detayından yönlendirilen sınav seçimini dinlemek için isteğe bağlı gezinme modeli.
  final NavigationViewModel? navigationViewModel;

  /// Testlerde özel kamera geçidi enjekte etmek için isteğe bağlı üretici.
  final CameraDeviceGateway Function()? cameraGatewayBuilder;

  @override
  State<ScannerHubView> createState() => _ScannerHubViewState();
}

class _ScannerHubViewState extends State<ScannerHubView> {
  late final ScannerViewModel _viewModel;
  String? _lastHandledRequestedExamId;
  bool _isShowingDuplicateDialog = false;

  @override
  void initState() {
    super.initState();
    _viewModel = ScannerViewModel(
      templateRepository: widget.templateRepository,
      examRepository: widget.examRepository,
    );
    _viewModel.addListener(_checkDuplicatePrompt);
    widget.navigationViewModel?.addListener(_syncRequestedExam);
    _syncRequestedExam();
  }

  @override
  void dispose() {
    widget.navigationViewModel?.removeListener(_syncRequestedExam);
    _viewModel.removeListener(_checkDuplicatePrompt);
    _viewModel.dispose();
    super.dispose();
  }

  void _syncRequestedExam() {
    final String? req = widget.navigationViewModel?.requestedExamIdForScanner;
    if (req != null && req != _lastHandledRequestedExamId) {
      _lastHandledRequestedExamId = req;
      _viewModel.selectActiveExamId(req);
    }
  }

  Future<void> _openLiveCameraScanner() async {
    final Exam? exam = _viewModel.activeExam;
    if (exam == null) return;

    // Yeni sınav tarama oturumuna girerken önceki tüm sonuç durumları sıfırlanır.
    _viewModel.clearActiveScanState();

    final LiveCameraSessionOutcome? outcome = await Navigator.of(context)
        .push<LiveCameraSessionOutcome>(
          MaterialPageRoute<LiveCameraSessionOutcome>(
            builder: (BuildContext context) => LiveCameraScannerView(
              templateRepository: widget.templateRepository,
              examRepository: widget.examRepository,
              initialExamId: exam.id,
              cameraGateway: widget.cameraGatewayBuilder?.call(),
            ),
          ),
        );

    if (!mounted) return;
    if (outcome == null || outcome.scannedCount <= 0) {
      _viewModel.clearActiveScanState();
      return;
    }

    final OpticalTemplateMap? resolvedTemplate =
        outcome.lastTemplate ??
        await widget.templateRepository.getTemplateById(exam.templateId);
    if (!mounted) return;

    _viewModel.applyExamLiveSessionResult(
      exam: exam,
      scanResult: outcome.lastScanResult,
      gradedResult: outcome.lastGradedResult,
      scannedCount: outcome.scannedCount,
      template: resolvedTemplate,
    );

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            '${outcome.scannedCount} öğrenci kağıdı kaydedildi.',
          ),
        ),
      );
  }

  Future<void> _openLiveTestCameraScanner() async {
    final OpticalTemplateMap? targetTemplate = _viewModel.selectedTestTemplate;
    if (targetTemplate == null) return;

    // Test modu kamera oturumuna girerken önceki sınav/test sonuçları tamamen temizlenir.
    _viewModel.clearActiveScanState();

    await Navigator.of(context).push<LiveCameraSessionOutcome>(
      MaterialPageRoute<LiveCameraSessionOutcome>(
        builder: (BuildContext context) => LiveCameraScannerView(
          examRepository: widget.examRepository,
          explicitTemplate: targetTemplate,
          isTestMode: true,
          customHeaderLabel: 'Test Modu (Kaydedilmez)',
          customHeaderTitle: targetTemplate.name,
          cameraGateway: widget.cameraGatewayBuilder?.call(),
        ),
      ),
    );

    if (!mounted) return;
    // Test Modu kamerası "Kapat" veya "X" ile kapatıldığında hiçbir geçici test verisi sızmaz.
    _viewModel.clearActiveScanState();
  }

  Future<void> _checkDuplicatePrompt() async {
    final StudentExamResult? pending = _viewModel.pendingDuplicateResult;
    if (pending == null || _isShowingDuplicateDialog || !mounted) return;

    _isShowingDuplicateDialog = true;
    final bool? overwrite = await showDialog<bool>(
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
          title: const Text('Öğrenci Zaten Okutulmuş'),
          content: Text(
            '${pending.studentNumber} numaralı öğrencinin bu sınavda kayıtlı '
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
    _isShowingDuplicateDialog = false;

    if (overwrite == true) {
      await _viewModel.confirmOverwriteDuplicate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Öğrenci sonucu güncellendi.'),
          ),
        );
      }
    } else {
      _viewModel.dismissDuplicatePrompt();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: _viewModel,
        builder: (BuildContext context, _) {
          final List<Exam> exams = _viewModel.exams;
          final Exam? activeExam = _viewModel.activeExam;
          final bool canScanExam = !_viewModel.isScanning && activeExam != null;

          final List<OpticalTemplateMap> templates = _viewModel.templates;
          final OpticalTemplateMap? selectedTestTemplate =
              _viewModel.selectedTestTemplate;
          final bool canTestForm =
              !_viewModel.isScanning && selectedTestTemplate != null;

          final ActiveScannerDisplayState? activeDisplay =
              _viewModel.displayState;

          final List<TallyDropdownOption> examDropdownOptions = exams
              .map(
                (Exam exam) => TallyDropdownOption(
                  id: exam.id,
                  label: exam.title,
                ),
              )
              .toList(growable: false);

          final List<TallyDropdownOption> templateDropdownOptions = templates
              .map(
                (OpticalTemplateMap tpl) => TallyDropdownOption(
                  id: tpl.id,
                  label:
                      '${tpl.name} (${tpl.questionsSection.questionCount} Soru)',
                ),
              )
              .toList(growable: false);

          return ListView(
            padding: const EdgeInsets.all(24),
            children: <Widget>[
              Text('Kağıt Okuyucu', style: theme.textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(
                'Aktif sınavı seçerek kağıtları 4 köşe hizalamasıyla canlı kameradan veya galeriden okutup puanlayabilirsiniz.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),

              // 1. Birincil Kart: Aktif Sınav
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Aktif Sınav', style: theme.textTheme.labelMedium),
                    const SizedBox(height: 6),
                    if (exams.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Henüz kayıtlı bir sınav bulunmuyor. Kağıt okutmak için önce Sınavlar sekmesinden bir sınav oluşturup cevap anahtarını girin.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    else
                      TallyDropdownField(
                        selectedId: activeExam?.id,
                        hintText: 'Sınav seçin',
                        enabled: !_viewModel.isScanning,
                        options: examDropdownOptions,
                        onChanged: _viewModel.selectActiveExamId,
                      ),
                    const SizedBox(height: 18),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton(
                            onPressed: canScanExam
                                ? _openLiveCameraScanner
                                : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(Icons.camera_alt_outlined, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    'Kamera ile Okut',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canScanExam
                                ? _viewModel.pickAndScanFromGallery
                                : null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.photo_library_outlined,
                                    size: 18,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Galeriden Seç',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 2. İkincil Kart: Sınavsız Form Okut (Test Modu - Kaydedilmez)
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Sınavsız Form Okut',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Herhangi bir optik formu sınav oluşturmadan ve kaydetmeden hızlıca test edin.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    Text('Optik Form', style: theme.textTheme.labelMedium),
                    const SizedBox(height: 6),
                    if (templates.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Henüz kayıtlı optik form bulunmuyor. Önce Formlar sekmesinden bir form tasarlayın.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    else
                      TallyDropdownField(
                        selectedId: selectedTestTemplate?.id,
                        hintText: 'Optik form seçin',
                        enabled: !_viewModel.isScanning,
                        options: templateDropdownOptions,
                        onChanged: _viewModel.selectTestTemplateId,
                      ),
                    const SizedBox(height: 18),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canTestForm
                                ? _openLiveTestCameraScanner
                                : null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              foregroundColor: isDark
                                  ? AppColors.accent
                                  : AppColors.accentPressed,
                              backgroundColor: isDark
                                  ? AppColors.accentSubtleDark
                                  : AppColors.accentSubtleLight,
                              side: BorderSide(
                                color: AppColors.accent.withValues(alpha: 0.65),
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(Icons.camera_alt_outlined, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    'Kamera ile Okut',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canTestForm
                                ? _viewModel.pickAndTestTemplateFromGallery
                                : null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.photo_library_outlined,
                                    size: 18,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Galeriden Seç',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              if (_viewModel.isScanning) ...<Widget>[
                const SizedBox(height: 16),
                TallyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Optik kağıt okunuyor...',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          color: AppColors.accent,
                          backgroundColor: theme.dividerColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_viewModel.errorMessage != null) ...<Widget>[
                const SizedBox(height: 16),
                TallyCard(
                  borderColor: AppColors.error.withValues(alpha: 0.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.error,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _viewModel.errorMessage!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (activeDisplay != null && !_viewModel.isScanning) ...<Widget>[
                const SizedBox(height: 20),
                ScanResultCard(
                  key: ValueKey<String>(
                    'scan_card_${activeDisplay.sessionToken}_${activeDisplay.isTestMode}',
                  ),
                  sessionToken: activeDisplay.sessionToken,
                  result: activeDisplay.scanResult,
                  gradedResult: switch (activeDisplay) {
                    final ExamScanDisplayState examState =>
                      examState.gradedResult,
                    TestScanDisplayState() => null,
                  },
                  gradedExamTitle: switch (activeDisplay) {
                    final ExamScanDisplayState examState => examState.examTitle,
                    TestScanDisplayState() => null,
                  },
                  template: activeDisplay.template,
                  isTestMode: activeDisplay.isTestMode,
                  onClose: _viewModel.clearActiveScanState,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
