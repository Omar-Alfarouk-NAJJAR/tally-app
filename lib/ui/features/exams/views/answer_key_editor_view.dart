import 'dart:isolate';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../data/services/camera/camera_device_gateway.dart';
import '../../../../data/services/omr/omr_exception.dart';
import '../../../../data/services/omr/omr_scanner_service.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/scan/bubble_read_status.dart';
import '../../../../domain/models/scan/scan_result.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../scanner/views/live_camera_scanner_view.dart';

/// Kitapçık sekmeleri (A/B/C/D) üzerinden hızlı dokunmatik baloncuk seçimi ve
/// "Cevap Anahtarını Kağıttan Okut" özelliğiyle cevap anahtarı düzenleme ekranı.
class AnswerKeyEditorView extends StatefulWidget {
  /// Yeni bir [AnswerKeyEditorView.new] oluşturur.
  const AnswerKeyEditorView({
    super.key,
    required this.exam,
    required this.template,
    required this.examRepository,
    this.cameraGatewayBuilder,
  });

  /// Düzenlenen sınav nesnesi.
  final Exam exam;

  /// Sınavın bağlı olduğu optik form şablonu.
  final OpticalTemplateMap template;

  /// Güncellenen cevap anahtarının kaydedileceği depo.
  final ExamRepository examRepository;

  /// Testlerde özel kamera geçidi enjekte etmek için isteğe bağlı üretici.
  final CameraDeviceGateway Function()? cameraGatewayBuilder;

  @override
  State<AnswerKeyEditorView> createState() => _AnswerKeyEditorViewState();
}

class _AnswerKeyEditorViewState extends State<AnswerKeyEditorView> {
  final ImagePicker _imagePicker = ImagePicker();
  late final List<String> _bookletTabs;
  late String _activeBooklet;
  late final Map<String, Map<int, String>> _workingKeys;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _bookletTabs = widget.template.hasBookletType
        ? widget.template.bookletTypeSection!.options
        : <String>[Exam.defaultBookletKey];
    _activeBooklet = _bookletTabs.first;

    _workingKeys = <String, Map<int, String>>{
      for (final String tab in _bookletTabs)
        tab: Map<int, String>.of(
          widget.exam.answerKeys[tab] ?? const <int, String>{},
        ),
    };
  }

  void _toggleAnswer(int questionNumber, String option) {
    setState(() {
      final Map<int, String> currentMap = _workingKeys[_activeBooklet]!;
      if (currentMap[questionNumber] == option) {
        currentMap.remove(questionNumber);
      } else {
        currentMap[questionNumber] = option;
      }
    });
  }

  Future<void> _saveAnswerKeys() async {
    setState(() => _isBusy = true);
    try {
      final Exam updated = widget.exam.copyWith(
        answerKeys: <String, Map<int, String>>{
          for (final MapEntry<String, Map<int, String>> entry
              in _workingKeys.entries)
            entry.key: Map<int, String>.unmodifiable(entry.value),
        },
        updatedAt: DateTime.now().toUtc(),
      );
      await widget.examRepository.saveExam(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Cevap anahtarı kaydedildi.'),
        ),
      );
      Navigator.of(context).pop(updated);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _promptMasterSheetSource() async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('Kamera ile Cevap Anahtarı Okut'),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Galeriden Cevap Anahtarı Seç'),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) return;
    if (source == ImageSource.camera) {
      await _scanMasterKeyFromLiveCamera();
    } else {
      await _scanMasterKeyFromGallery();
    }
  }

  Future<void> _scanMasterKeyFromLiveCamera() async {
    final LiveCameraSessionOutcome? outcome = await Navigator.of(context)
        .push<LiveCameraSessionOutcome>(
          MaterialPageRoute<LiveCameraSessionOutcome>(
            builder: (BuildContext context) => LiveCameraScannerView(
              examRepository: widget.examRepository,
              explicitTemplate: widget.template,
              singleScanMode: true,
              customHeaderLabel: 'Cevap Anahtarı Okutma',
              customHeaderTitle:
                  '${widget.exam.title} · ${widget.template.name}',
              cameraGateway: widget.cameraGatewayBuilder?.call(),
            ),
          ),
        );

    final ScanResult? scanned = outcome?.lastScanResult;
    if (!mounted || scanned == null) return;
    _applyScannedMasterResult(scanned);
  }

  Future<void> _scanMasterKeyFromGallery() async {
    setState(() => _isBusy = true);
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();
      final OpticalTemplateMap targetTemplate = widget.template;

      final ScanResult scanResult = await Isolate.run<ScanResult>(
        () => const OmrScannerService().scanImageBytes(
          imageBytes: bytes,
          template: targetTemplate,
        ),
      );

      if (!mounted) return;
      _applyScannedMasterResult(scanResult);
    } on OmrScanException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Anahtar kağıdı okunamadı. Lütfen net bir görsel deneyin.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _applyScannedMasterResult(ScanResult scanResult) {
    // Anahtar kağıdında kitapçık işaretlenmişse ilgili sekmeye geçilir.
    String targetTab = _activeBooklet;
    if (scanResult.bookletType != null &&
        _bookletTabs.contains(scanResult.bookletType)) {
      targetTab = scanResult.bookletType!;
    }

    int importedCount = 0;
    setState(() {
      _activeBooklet = targetTab;
      final Map<int, String> map = _workingKeys[targetTab]!;
      for (final DetectedQuestionAnswer ans in scanResult.answers) {
        if (ans.isAnswered && ans.selectedOption != null) {
          map[ans.questionNumber] = ans.selectedOption!;
          importedCount++;
        }
      }
    });

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            '$importedCount sorunun doğru cevabı kağıttan otomatik aktarıldı.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int totalQuestions = widget.template.questionsSection.questionCount;
    final List<String> options = widget.template.questionsSection.optionLabels;
    final Map<int, String> activeMap = _workingKeys[_activeBooklet]!;

    return Scaffold(
      appBar: AppBar(
        title: Text('Cevap Anahtarı · ${widget.exam.title}'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _isBusy ? null : _saveAnswerKeys,
              child: const Text('Kaydet'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.maxContentWidth,
            ),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: TallyCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            TallyBadge(
                              label:
                                  'İşaretlenen: ${activeMap.length} / $totalQuestions Soru',
                              isAccent: activeMap.length == totalQuestions,
                            ),
                            OutlinedButton.icon(
                              onPressed: _isBusy
                                  ? null
                                  : _promptMasterSheetSource,
                              icon: const Icon(
                                Icons.document_scanner_outlined,
                                size: 17,
                              ),
                              label: const Text(
                                'Cevap Anahtarını Kağıttan Okut',
                              ),
                            ),
                          ],
                        ),
                        if (_bookletTabs.length > 1) ...<Widget>[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _bookletTabs
                                .map((String tab) {
                                  final int filled =
                                      _workingKeys[tab]?.length ?? 0;
                                  final bool selected = tab == _activeBooklet;
                                  return _BookletTabChip(
                                    label:
                                        '$tab Kitapçığı ($filled/$totalQuestions)',
                                    isSelected: selected,
                                    onTap: () =>
                                        setState(() => _activeBooklet = tab),
                                  );
                                })
                                .toList(growable: false),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                if (_isBusy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: AppColors.accent,
                    ),
                  ),

                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: totalQuestions,
                    itemBuilder: (BuildContext context, int index) {
                      final int qNum = index + 1;
                      final String? selectedOption = activeMap[qNum];

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TallyCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 42,
                                child: Text(
                                  '$qNum.',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Expanded(
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: options
                                      .map(
                                        (String opt) => _AnswerBubbleTapButton(
                                          label: opt,
                                          isSelected: selectedOption == opt,
                                          onTap: () => _toggleAnswer(qNum, opt),
                                        ),
                                      )
                                      .toList(growable: false),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookletTabChip extends StatelessWidget {
  const _BookletTabChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color bg = isSelected
        ? (isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight)
        : theme.colorScheme.surface;
    final Color border = isSelected ? AppColors.accent : theme.dividerColor;
    final Color textColor = isSelected
        ? (isDark ? AppColors.accent : AppColors.accentPressed)
        : theme.colorScheme.onSurface;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: border, width: 1.0),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(color: textColor),
          ),
        ),
      ),
    );
  }
}

class _AnswerBubbleTapButton extends StatelessWidget {
  const _AnswerBubbleTapButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Material(
      color: isSelected ? AppColors.accent : theme.colorScheme.surface,
      shape: CircleBorder(
        side: BorderSide(
          color: isSelected ? AppColors.accent : theme.dividerColor,
          width: 1.2,
        ),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Center(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: isSelected ? Colors.white : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
