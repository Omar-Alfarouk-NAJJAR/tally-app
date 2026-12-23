import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../data/services/camera/camera_device_gateway.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/exam/student_exam_result.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../view_models/exam_detail_view_model.dart';
import '../widgets/student_answers_sheet.dart';
import '../../scanner/views/live_camera_scanner_view.dart';
import 'answer_key_editor_view.dart';

/// Bir sınavın sınıf özetini, aranabilir öğrenci sonuç listesini, cevap anahtarı
/// düzenlemeyi ve Excel (.xlsx) cihaza kaydetme / paylaşma işlemlerini sunan ekran.
class ExamDetailView extends StatefulWidget {
  /// Yeni bir [ExamDetailView.new] oluşturur.
  const ExamDetailView({
    super.key,
    required this.examId,
    required this.examRepository,
    required this.templateRepository,
    this.onStartScanning,
    this.cameraGatewayBuilder,
  });

  /// Görüntülenecek sınavın kimliği.
  final String examId;

  /// Sınav ve sonuç deposu.
  final ExamRepository examRepository;

  /// Optik form deposu.
  final TemplateRepository templateRepository;

  /// Okuyucu başlatıldığında tetiklenen isteğe bağlı geri çağırma.
  final VoidCallback? onStartScanning;

  /// Testlerde özel kamera geçidi enjekte etmek için isteğe bağlı üretici.
  final CameraDeviceGateway Function()? cameraGatewayBuilder;

  @override
  State<ExamDetailView> createState() => _ExamDetailViewState();
}

class _ExamDetailViewState extends State<ExamDetailView> {
  late final ExamDetailViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = ExamDetailViewModel(
      examId: widget.examId,
      examRepository: widget.examRepository,
      templateRepository: widget.templateRepository,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String message) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        final ThemeData theme = Theme.of(ctx);
        return AlertDialog(
          elevation: 0,
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.dividerColor, width: 1.0),
          ),
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Sil'),
            ),
          ],
        );
      },
    );
    return ok == true;
  }

  Future<void> _deleteExam() async {
    final bool ok = await _confirm(
      'Sınavı Sil',
      'Bu sınav ve okunan tüm öğrenci kağıtları kalıcı olarak silinecek. Emin misiniz?',
    );
    if (!ok) return;
    await _viewModel.deleteExam();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteStudent(StudentExamResult r) async {
    final bool ok = await _confirm(
      'Öğrenci Sonucunu Sil',
      '${r.studentNumber} numaralı öğrencinin sonucu silinecek. Emin misiniz?',
    );
    if (ok) await _viewModel.deleteResult(r.id);
  }

  Future<void> _downloadExcelToDevice() async {
    try {
      final String savedPath = await _viewModel.downloadExcelToDevice();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            content: Text('Excel dosyası kaydedildi: $savedPath'),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Excel dosyası cihaza kaydedilirken bir sorun oluştu.'),
          ),
        );
    }
  }

  Future<void> _shareExcel() async {
    try {
      await _viewModel.shareExcel();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Excel dosyası paylaşılırken bir sorun oluştu.'),
          ),
        );
    }
  }

  Future<void> _openAnswerKey() async {
    final Exam? exam = _viewModel.exam;
    final template = _viewModel.template;
    if (exam == null || template == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AnswerKeyEditorView(
          exam: exam,
          template: template,
          examRepository: widget.examRepository,
          cameraGatewayBuilder: widget.cameraGatewayBuilder,
        ),
      ),
    );
  }

  Future<void> _openLiveScanner() async {
    final Exam? exam = _viewModel.exam;
    if (exam == null) return;

    widget.onStartScanning?.call();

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

    if (!mounted || outcome == null || outcome.scannedCount == 0) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            '${outcome.scannedCount} öğrenci kağıdı okundu ve kaydedildi.',
          ),
        ),
      );
  }

  void _showStudent(StudentExamResult r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (BuildContext ctx) => StudentAnswersSheet(result: r),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, _) {
        final Exam? exam = _viewModel.exam;

        if (_viewModel.isLoading) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sınav')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (exam == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sınav')),
            body: const Center(child: Text('Bu sınav bulunamadı.')),
          );
        }

        final ExamSummaryStats stats = _viewModel.stats;
        final List<StudentExamResult> list = _viewModel.filteredResults;
        final bool canExportExcel =
            !_viewModel.isExporting && _viewModel.totalResultCount > 0;

        return Scaffold(
          appBar: AppBar(
            title: Text(exam.title, overflow: TextOverflow.ellipsis),
            actions: <Widget>[
              IconButton(
                tooltip: 'Sınavı Sil',
                onPressed: _deleteExam,
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: <Widget>[
                    TallyCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              TallyBadge(
                                label: exam.penaltyRule.displayLabel,
                                isAccent: true,
                              ),
                              TallyBadge(label: exam.scoringMode.displayLabel),
                              if (_viewModel.template != null)
                                TallyBadge(label: _viewModel.template!.name),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 28,
                            runSpacing: 14,
                            children: <Widget>[
                              _Stat('Okunan Kağıt', '${stats.scannedCount}'),
                              _Stat(
                                'Ortalama Puan',
                                stats.averageScore.toStringAsFixed(1),
                              ),
                              _Stat(
                                'En Yüksek',
                                stats.highestScore.toStringAsFixed(1),
                              ),
                              _Stat(
                                'En Düşük',
                                stats.lowestScore.toStringAsFixed(1),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: <Widget>[
                              OutlinedButton.icon(
                                onPressed: _viewModel.template == null
                                    ? null
                                    : _openAnswerKey,
                                icon: const Icon(
                                  Icons.fact_check_outlined,
                                  size: 17,
                                ),
                                label: Text(
                                  exam.hasAnyAnswerKey
                                      ? 'Cevap Anahtarını Düzenle'
                                      : 'Cevap Anahtarı Gir',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed:
                                    (exam.hasAnyAnswerKey &&
                                        _viewModel.template != null)
                                    ? _openLiveScanner
                                    : null,
                                icon: const Icon(
                                  Icons.center_focus_strong,
                                  size: 17,
                                ),
                                label: const Text('Kağıt Okut'),
                              ),
                              FilledButton.icon(
                                onPressed: canExportExcel
                                    ? _downloadExcelToDevice
                                    : null,
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 17,
                                ),
                                label: const Text('Cihaza Kaydet / İndir (.xlsx)'),
                              ),
                              OutlinedButton.icon(
                                onPressed: canExportExcel ? _shareExcel : null,
                                icon: const Icon(
                                  Icons.ios_share_rounded,
                                  size: 17,
                                ),
                                label: const Text('Excel Paylaş'),
                              ),
                            ],
                          ),
                          if (_viewModel.template == null) ...<Widget>[
                            const SizedBox(height: 10),
                            Text(
                              'Bu sınavın optik formu silinmiş. Cevap anahtarı düzenlenemez.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      onChanged: _viewModel.setQuery,
                      keyboardType: TextInputType.text,
                      enableSuggestions: true,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        hintText: 'Öğrenci numarası veya adıyla ara',
                        prefixIcon: Icon(Icons.search_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      TallyCard(
                        child: Text(
                          _viewModel.totalResultCount == 0
                              ? 'Henüz okunmuş öğrenci kağıdı yok. Cevap anahtarını girdikten sonra Okuyucu sekmesinden kağıtları okutabilirsiniz.'
                              : 'Aramanızla eşleşen öğrenci bulunamadı.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    else
                      ...list.map(
                        (StudentExamResult r) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TallyCard(
                            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                            onTap: () => _showStudent(r),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        r.studentName.isEmpty
                                            ? r.studentNumber
                                            : '${r.studentNumber} · ${r.studentName}',
                                        style: theme.textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Kitapçık: ${r.bookletType} · D: ${r.correctCount}  Y: ${r.wrongCount}  B: ${r.blankCount}  Net: ${r.netScore}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                TallyBadge(
                                  label: r.finalScore.toStringAsFixed(1),
                                  isAccent: true,
                                ),
                                IconButton(
                                  tooltip: 'Sil',
                                  onPressed: () => _deleteStudent(r),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.textTheme.labelMedium),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.headlineMedium),
      ],
    );
  }
}
