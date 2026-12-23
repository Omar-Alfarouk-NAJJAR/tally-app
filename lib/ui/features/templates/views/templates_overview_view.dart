import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../core/widgets/tally_shimmer.dart';
import '../../../../data/services/export/optical_sheet_export_service.dart';
import '../../../../domain/exceptions/template_in_use_exception.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../widgets/cropped_png_export_dialog.dart';
import 'sheet_designer_view.dart';

/// Kayıtlı optik form şablonlarını en yeniden en eskiye doğru listeleyen,
/// her formun bir sınava bağlı olup olmadığını görsel rozetle belirten,
/// kullanılan formların silinmesini engelleyen ve PDF / PNG dışa aktarım sunan ekran.
class TemplatesOverviewView extends StatefulWidget {
  /// Yeni bir [TemplatesOverviewView.new] oluşturur.
  const TemplatesOverviewView({
    super.key,
    required this.templateRepository,
    this.examRepository,
  });

  /// Optik şablonların okunduğu ve yönetildiği depo.
  final TemplateRepository templateRepository;

  /// Bir şablonun aktif sınavlar tarafından kullanılıp kullanılmadığını denetleyen depo.
  final ExamRepository? examRepository;

  @override
  State<TemplatesOverviewView> createState() => _TemplatesOverviewViewState();
}

class _TemplatesOverviewViewState extends State<TemplatesOverviewView> {
  final OpticalSheetExportService _exportService = OpticalSheetExportService();
  List<OpticalTemplateMap>? _templates;
  Set<String> _linkedTemplateIds = <String>{};
  String? _busyTemplateId;

  @override
  void initState() {
    super.initState();
    widget.templateRepository.addListener(_handleRepositoryChanged);
    widget.examRepository?.addListener(_handleRepositoryChanged);
    _loadTemplates();
  }

  @override
  void dispose() {
    widget.examRepository?.removeListener(_handleRepositoryChanged);
    widget.templateRepository.removeListener(_handleRepositoryChanged);
    super.dispose();
  }

  void _handleRepositoryChanged() {
    _loadTemplates();
  }

  Future<void> _loadTemplates() async {
    // Formlar her zaman en son oluşturulan en üstte olacak şekilde sıralanır.
    final List<OpticalTemplateMap> items = await widget.templateRepository
        .getAllTemplates(oldestFirst: false);

    Set<String> linkedIds = <String>{};
    if (widget.examRepository != null) {
      final List<Exam> allExams = await widget.examRepository!.getAllExams();
      linkedIds = allExams.map((Exam e) => e.templateId).toSet();
    }

    if (mounted) {
      setState(() {
        _templates = items;
        _linkedTemplateIds = linkedIds;
      });
    }
  }

  Future<void> _openDesigner() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            SheetDesignerView(templateRepository: widget.templateRepository),
      ),
    );
  }

  Future<void> _showTemplateInUseDialog(List<String> examTitles) async {
    if (!mounted) return;
    final TemplateInUseException info = TemplateInUseException(examTitles);
    await showDialog<void>(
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
          title: const Text('Bu Optik Form Silinemez'),
          content: Text(info.message),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Tamam'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmAndDeleteTemplate(OpticalTemplateMap template) async {
    if (widget.examRepository != null) {
      final List<Exam> linked = await widget.examRepository!
          .getExamsByTemplateId(template.id);
      if (linked.isNotEmpty) {
        await _showTemplateInUseDialog(
          linked.map((Exam e) => e.title).toList(growable: false),
        );
        return;
      }
    }

    if (!mounted) return;
    final bool? confirmed = await showDialog<bool>(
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
          title: const Text('Optik Formu Sil'),
          content: Text(
            '"${template.name}" formunu silmek istediğinize emin misiniz?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Sil'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await widget.templateRepository.deleteTemplate(template.id);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              const SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text('Optik form silindi.'),
              ),
            );
        }
      } on TemplateInUseException catch (e) {
        await _showTemplateInUseDialog(e.linkedExamTitles);
      }
    }
  }

  Future<void> _exportA4Pdf(OpticalTemplateMap template) async {
    setState(() => _busyTemplateId = template.id);
    try {
      await _exportService.printOrSaveA4Pdf(template);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('PDF hazırlanırken bir sorun oluştu.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyTemplateId = null);
      }
    }
  }

  Future<void> _exportCroppedPng(OpticalTemplateMap template) async {
    setState(() => _busyTemplateId = template.id);
    try {
      final Uint8List pngBytes = await _exportService.generateCroppedPngBytes(
        template,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => CroppedPngExportDialog(
          pngBytes: pngBytes,
          templateName: template.name,
          exportService: _exportService,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Görsel oluşturulurken bir sorun oluştu.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyTemplateId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<OpticalTemplateMap>? templates = _templates;

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Optik Formlar', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Hazır formları yazdırın veya sınavınıza özel yeni bir optik kağıt oluşturun.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: _openDesigner,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Yeni Form Tasarla'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (templates == null) ...<Widget>[
            const TallyShimmer(width: double.infinity, height: 148),
            const SizedBox(height: 14),
            const TallyShimmer(width: double.infinity, height: 148),
          ] else if (templates.isEmpty)
            TallyCard(
              child: Column(
                children: <Widget>[
                  Text(
                    'Henüz kayıtlı optik formunuz yok.',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Yeni bir optik cevap kağıdı tasarlayarak hemen başlayabilirsiniz.',
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ...templates.map(
              (OpticalTemplateMap template) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _TemplateDetailCard(
                  template: template,
                  isLinkedToExam: _linkedTemplateIds.contains(template.id),
                  isBusy: _busyTemplateId == template.id,
                  onExportPdf: () => _exportA4Pdf(template),
                  onExportPng: () => _exportCroppedPng(template),
                  onDelete: () => _confirmAndDeleteTemplate(template),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TemplateDetailCard extends StatelessWidget {
  const _TemplateDetailCard({
    required this.template,
    required this.isLinkedToExam,
    required this.isBusy,
    required this.onExportPdf,
    required this.onExportPng,
    required this.onDelete,
  });

  final OpticalTemplateMap template;
  final bool isLinkedToExam;
  final bool isBusy;
  final VoidCallback onExportPdf;
  final VoidCallback onExportPng;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String layoutLabel =
        template.layoutStyle == SheetLayoutStyle.horizontal
        ? 'Yatay (Sol-Sağ)'
        : 'Dikey (Üst-Alt)';

    return TallyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    TallyBadge(
                      label: isLinkedToExam ? 'Sınava Bağlı' : 'Sınavsız',
                      isAccent: isLinkedToExam,
                      leadingIcon: isLinkedToExam
                          ? Icons.assignment_turned_in_outlined
                          : Icons.description_outlined,
                    ),
                    TallyBadge(label: layoutLabel),
                    TallyBadge(
                      label:
                          '${template.questionsSection.questionCount} Soru · '
                          '${template.questionsSection.optionLabels.first}-${template.questionsSection.optionLabels.last}',
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Formu Sil',
                visualDensity: VisualDensity.compact,
                onPressed: isBusy ? null : onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(template.name, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: <Widget>[
              _SpecItem(
                label: 'Öğrenci No',
                value: template.hasStudentId
                    ? '${template.studentIdSection!.digitCount} Hane'
                    : 'Kapalı',
              ),
              _SpecItem(
                label: 'Kitapçık',
                value: template.hasBookletType
                    ? template.bookletTypeSection!.options.join(', ')
                    : 'Kapalı',
              ),
              if (template.hasFullNameGrid)
                const _SpecItem(label: 'Optik Ad-Soyad', value: 'Açık'),
              if (template.hasAnyHeaderField)
                _SpecItem(
                  label: 'Üst Bilgi',
                  value: <String>[
                    if (template.showHeaderFullName) 'Ad-Soyad',
                    if (template.showHeaderClassSection) 'Sınıf/Şube',
                    if (template.showHeaderDate) 'Tarih',
                  ].join(', '),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: isBusy ? null : onExportPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                label: const Text('A4 PDF'),
              ),
              OutlinedButton.icon(
                onPressed: isBusy ? null : onExportPng,
                icon: const Icon(Icons.image_outlined, size: 17),
                label: const Text('Word Görseli (PNG)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecItem extends StatelessWidget {
  const _SpecItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return RichText(
      text: TextSpan(
        style: theme.textTheme.bodySmall,
        children: <InlineSpan>[
          TextSpan(text: '$label: '),
          TextSpan(
            text: value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
