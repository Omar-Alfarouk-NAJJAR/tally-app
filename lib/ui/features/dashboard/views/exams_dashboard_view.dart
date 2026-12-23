import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../core/widgets/tally_shimmer.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../exams/views/create_exam_view.dart';
import '../../exams/views/exam_detail_view.dart';

/// Öğretmenin tüm sınavlarını yönettiği, yeni sınav ("Sınav Oluştur") eklediği
/// ve sınav sonuç / Excel dışa aktarım detaylarına eriştiği "Sınavlar" ekranı.
class ExamsDashboardView extends StatefulWidget {
  /// Yeni bir [ExamsDashboardView.new] oluşturur.
  const ExamsDashboardView({
    super.key,
    required this.examRepository,
    required this.templateRepository,
    this.onStartScanningForExam,
  });

  /// Sınavların okunduğu ve yönetildiği kalıcı depo.
  final ExamRepository examRepository;

  /// Optik form şablonlarının okunduğu kalıcı depo.
  final TemplateRepository templateRepository;

  /// Seçilen sınav için doğrudan Okuyucu sekmesine geçiş sağlayan geri çağırma.
  final ValueChanged<String>? onStartScanningForExam;

  @override
  State<ExamsDashboardView> createState() => _ExamsDashboardViewState();
}

class _ExamsDashboardViewState extends State<ExamsDashboardView> {
  List<Exam>? _exams;

  @override
  void initState() {
    super.initState();
    widget.examRepository.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.examRepository.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final List<Exam> items = await widget.examRepository.getAllExams();
    if (mounted) {
      setState(() => _exams = items);
    }
  }

  Future<void> _createExam() async {
    final Object? created = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (BuildContext context) => CreateExamView(
          examRepository: widget.examRepository,
          templateRepository: widget.templateRepository,
        ),
      ),
    );
    if (created is Exam && mounted) {
      _openExam(created);
    }
  }

  void _openExam(Exam exam) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ExamDetailView(
          examId: exam.id,
          examRepository: widget.examRepository,
          templateRepository: widget.templateRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<Exam>? exams = _exams;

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
                  Text('Sınavlar', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Sınav oluşturun, cevap anahtarını girin ve sonuçları Excel olarak dışa aktarın.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: _createExam,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Sınav Oluştur'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (exams == null) ...<Widget>[
            const TallyShimmer(width: double.infinity, height: 92),
            const SizedBox(height: 12),
            const TallyShimmer(width: double.infinity, height: 92),
          ] else if (exams.isEmpty)
            TallyCard(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Column(
                children: <Widget>[
                  Text(
                    'Henüz oluşturulmuş bir sınav yok.',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Önce bir optik form tasarlayın veya mevcut formunuzu seçerek yeni bir sınav oluşturun.',
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: _createExam,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('İlk Sınavı Oluştur'),
                  ),
                ],
              ),
            )
          else
            ...exams.map(
              (Exam exam) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TallyCard(
                  onTap: () => _openExam(exam),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              exam.title,
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: <Widget>[
                                TallyBadge(
                                  label: exam.hasAnyAnswerKey
                                      ? 'Cevap Anahtarı Hazır'
                                      : 'Cevap Anahtarı Girilmedi',
                                  isAccent: exam.hasAnyAnswerKey,
                                ),
                                TallyBadge(
                                  label: exam.penaltyRule.displayLabel,
                                ),
                                TallyBadge(
                                  label: exam.scoringMode.displayLabel,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
