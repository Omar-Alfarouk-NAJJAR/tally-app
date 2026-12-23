import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../core/widgets/tally_dropdown_field.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../templates/views/sheet_designer_view.dart';

/// Öğretmenin sınav başlığını (tüm Türkçe karakterler destekli), kullanılacak
/// optik formu (`String` kimlik tabanlı) ve puanlama kurallarını seçtiği ekran.
class CreateExamView extends StatefulWidget {
  /// Yeni bir [CreateExamView.new] oluşturur.
  const CreateExamView({
    super.key,
    required this.examRepository,
    required this.templateRepository,
  });

  /// Oluşturulan sınavın kaydedileceği depo.
  final ExamRepository examRepository;

  /// Seçilebilir optik formların okunduğu depo.
  final TemplateRepository templateRepository;

  @override
  State<CreateExamView> createState() => _CreateExamViewState();
}

class _CreateExamViewState extends State<CreateExamView> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _customPointsController = TextEditingController();

  List<OpticalTemplateMap> _templates = <OpticalTemplateMap>[];
  String? _selectedTemplateId;
  ExamScoringMode _scoringMode = ExamScoringMode.hundredPointScale;
  WrongPenaltyRule _penaltyRule = WrongPenaltyRule.none;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _customPointsController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    final List<OpticalTemplateMap> items = await widget.templateRepository
        .getAllTemplates(oldestFirst: true);
    if (!mounted) return;
    setState(() {
      _templates = items;
      final bool currentStillExists =
          _selectedTemplateId != null &&
          items.any((OpticalTemplateMap t) => t.id == _selectedTemplateId);
      if (!currentStillExists) {
        _selectedTemplateId = items.isNotEmpty ? items.last.id : null;
      }
    });
  }

  Future<void> _openDesignerAndReload() async {
    final Set<String> previousIds = _templates
        .map((OpticalTemplateMap t) => t.id)
        .toSet();

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            SheetDesignerView(templateRepository: widget.templateRepository),
      ),
    );

    final List<OpticalTemplateMap> refreshed = await widget.templateRepository
        .getAllTemplates(oldestFirst: true);
    if (!mounted) return;

    // Yeni oluşturulan bir şablon varsa otomatik olarak onu seç.
    String? newlyCreatedId;
    for (final OpticalTemplateMap t in refreshed) {
      if (!previousIds.contains(t.id)) {
        newlyCreatedId = t.id;
      }
    }

    setState(() {
      _templates = refreshed;
      if (newlyCreatedId != null) {
        _selectedTemplateId = newlyCreatedId;
      } else if (_selectedTemplateId == null ||
          !refreshed.any(
            (OpticalTemplateMap t) => t.id == _selectedTemplateId,
          )) {
        _selectedTemplateId = refreshed.isNotEmpty ? refreshed.last.id : null;
      }
    });
  }

  OpticalTemplateMap? _resolveSelectedTemplate() {
    final String? id = _selectedTemplateId;
    if (id == null) return null;
    for (final OpticalTemplateMap t in _templates) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> _handleCreateExam() async {
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Lütfen bir sınav adı girin'),
          ),
        );
      return;
    }

    final OpticalTemplateMap? template = _resolveSelectedTemplate();
    if (template == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Lütfen bu sınavda kullanılacak optik formu seçin.'),
          ),
        );
      return;
    }

    double resolvedCustomPoints = 5.0;
    if (_scoringMode == ExamScoringMode.customPointsPerQuestion) {
      final double? parsed = double.tryParse(
        _customPointsController.text.trim().replaceAll(',', '.'),
      );
      if (parsed == null || parsed <= 0) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Lütfen soru başına geçerli bir puan girin.'),
            ),
          );
        return;
      }
      resolvedCustomPoints = parsed;
    }

    setState(() => _isSaving = true);
    try {
      final DateTime now = DateTime.now().toUtc();
      final Exam exam = Exam(
        id: 'exam_${now.microsecondsSinceEpoch}',
        title: title,
        templateId: template.id,
        scoringMode: _scoringMode,
        customPointsPerQuestion: resolvedCustomPoints,
        wrongPenaltyRatio: _penaltyRule.ratio,
        answerKeys: const <String, Map<int, String>>{},
        createdAt: now,
        updatedAt: now,
      );
      await widget.examRepository.saveExam(exam);
      if (!mounted) return;
      Navigator.of(context).pop(exam);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Yeni Sınav Oluştur'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _isSaving ? null : _handleCreateExam,
              child: Text(
                'Oluştur',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.accent,
                ),
              ),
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
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: <Widget>[
                TallyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Sınav Bilgileri',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 14),
                      Text('Sınav Başlığı', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _titleController,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.next,
                        enableSuggestions: true,
                        autocorrect: true,
                        decoration: const InputDecoration(
                          hintText: 'Örn: 1. Dönem Matematik Sınavı',
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              'Kullanılacak Optik Form',
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _openDesignerAndReload,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Yeni Form Tasarla'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (_templates.isEmpty)
                        Text(
                          'Kayıtlı optik form bulunamadı. Lütfen önce bir form tasarlayın.',
                          style: theme.textTheme.bodyMedium,
                        )
                      else
                        TallyDropdownField(
                          selectedId: _selectedTemplateId,
                          hintText: 'Optik form seçin',
                          options: _templates
                              .map(
                                (OpticalTemplateMap t) => TallyDropdownOption(
                                  id: t.id,
                                  label:
                                      '${t.name} (${t.questionsSection.questionCount} Soru)',
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (String? newId) {
                            setState(() => _selectedTemplateId = newId);
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                TallyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Puanlama ve Değerlendirme Kuralı',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 14),
                      Text('Yanlış Kuralı', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: WrongPenaltyRule.values
                            .map(
                              (WrongPenaltyRule rule) => _RuleChip(
                                label: rule.displayLabel,
                                isSelected: _penaltyRule == rule,
                                onTap: () =>
                                    setState(() => _penaltyRule = rule),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Puanlama Ölçeği',
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: ExamScoringMode.values
                            .map(
                              (ExamScoringMode mode) => _RuleChip(
                                label: mode.displayLabel,
                                isSelected: _scoringMode == mode,
                                onTap: () =>
                                    setState(() => _scoringMode = mode),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      if (_scoringMode ==
                          ExamScoringMode.customPointsPerQuestion) ...<Widget>[
                        const SizedBox(height: 16),
                        Text(
                          'Her Net Doğru Soru Kaç Puan?',
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 160,
                          child: TextField(
                            controller: _customPointsController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Örn: 5 veya 2.5',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _handleCreateExam,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Sınavı Oluştur'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(color: textColor),
          ),
        ),
      ),
    );
  }
}
