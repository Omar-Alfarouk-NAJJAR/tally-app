import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../domain/models/exam/student_exam_result.dart';

/// Bir öğrencinin soru bazlı cevaplarını (doğru, yanlış, boş) gösteren alt sayfa.
class StudentAnswersSheet extends StatelessWidget {
  /// Yeni bir [StudentAnswersSheet.new] oluşturur.
  const StudentAnswersSheet({super.key, required this.result});

  /// Ayrıntıları gösterilecek öğrenci sonucu.
  final StudentExamResult result;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (BuildContext context, ScrollController controller) {
          return ListView(
            controller: controller,
            padding: const EdgeInsets.all(20),
            children: <Widget>[
              Text(
                result.studentName.isEmpty
                    ? 'Öğrenci ${result.studentNumber}'
                    : result.studentName,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'No: ${result.studentNumber} · Kitapçık: ${result.bookletType}',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  TallyBadge(label: 'Doğru: ${result.correctCount}', isAccent: true),
                  TallyBadge(label: 'Yanlış: ${result.wrongCount}'),
                  TallyBadge(label: 'Boş: ${result.blankCount}'),
                  TallyBadge(label: 'Net: ${result.netScore}'),
                  TallyBadge(label: 'Puan: ${result.finalScore}', isAccent: true),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: result.gradedAnswers
                    .map((GradedQuestionItem item) => _AnswerChip(item: item))
                    .toList(growable: false),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnswerChip extends StatelessWidget {
  const _AnswerChip({required this.item});

  final GradedQuestionItem item;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    late final Color color;
    late final String text;

    switch (item.evaluationStatus) {
      case QuestionEvaluationStatus.correct:
        color = AppColors.accent;
        text = '${item.questionNumber}. ${item.studentOption}';
      case QuestionEvaluationStatus.wrong:
        color = AppColors.error;
        text =
            '${item.questionNumber}. ${item.studentOption} (Doğru: ${item.correctOption ?? '-'})';
      case QuestionEvaluationStatus.invalidMultiple:
        color = AppColors.error;
        text = '${item.questionNumber}. Çift (${item.studentOption})';
      case QuestionEvaluationStatus.blank:
        color = theme.colorScheme.onSurfaceVariant;
        text = '${item.questionNumber}. Boş';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.0),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
