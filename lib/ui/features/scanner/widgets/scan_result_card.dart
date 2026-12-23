import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/tally_badge.dart';
import '../../../../../core/widgets/tally_card.dart';
import '../../../../../domain/models/exam/student_exam_result.dart';
import '../../../../../domain/models/scan/bubble_read_status.dart';
import '../../../../../domain/models/scan/scan_result.dart';
import '../../../../../domain/models/template/optical_template_map.dart';

/// Taranan bir öğrenci kağıdının kimlik bilgilerini, aktif sınav modundaysa
/// otomatik sınav puanı özetini, "Sınavsız Form Okut" test modundaysa yalnızca
/// ham okunan değerleri ve renk kodlu doğrulama görselini sunan kart.
class ScanResultCard extends StatelessWidget {
  /// Yeni bir [ScanResultCard.new] oluşturur.
  const ScanResultCard({
    super.key,
    required this.result,
    this.sessionToken = 0,
    this.gradedResult,
    this.gradedExamTitle,
    this.template,
    this.isTestMode = false,
    this.onClose,
  });

  /// Gösterilecek ham OMR okuma sonucu.
  final ScanResult result;

  /// Oturumlar arası görsel önbellek karışmasını önleyen benzersiz oturum sayacı.
  final int sessionToken;

  /// Aktif bir sınava göre puanlanmışsa öğrenci sınav sonucu.
  final StudentExamResult? gradedResult;

  /// Puanlamanın kaydedildiği sınavın başlığı.
  final String? gradedExamTitle;

  /// Okumada kullanılan optik form şablonu (hangi alanların açık olduğunu belirlemek için).
  final OpticalTemplateMap? template;

  /// Sonucun "Sınavsız Form Okut" test moduna ait olup olmadığı.
  final bool isTestMode;

  /// Kartı kapatıp okuyucu durumunu sıfırlamak için isteğe bağlı geri çağırma.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudentExamResult? graded = isTestMode ? null : gradedResult;
    final bool showStudentId =
        template?.hasStudentId ?? result.studentId.isNotEmpty;
    final bool showBooklet =
        template?.hasBookletType ?? (result.bookletStatus != null);
    final bool hasIdentityFields =
        showStudentId ||
        showBooklet ||
        result.fullName != null ||
        graded != null;

    final String uniqueImageKey =
        '${sessionToken}_${result.templateId}_${result.scannedAt.microsecondsSinceEpoch}_'
        '${result.debugOverlayPngBytes.length}_$isTestMode';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 1. Üst Durum Rozetleri ve Kimlik Bilgileri
        TallyCard(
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
                          label: isTestMode
                              ? 'Test Modu (Kaydedilmez)'
                              : (graded != null
                                    ? 'Puanlandı ve Kaydedildi'
                                    : 'Okuma Tamamlandı'),
                          isAccent: !isTestMode,
                          leadingDot: true,
                        ),
                        if (gradedExamTitle != null && graded != null)
                          TallyBadge(label: gradedExamTitle!),
                        TallyBadge(label: result.templateName),
                      ],
                    ),
                  ),
                  if (onClose != null) ...<Widget>[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: onClose,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Kapat'),
                    ),
                  ],
                ],
              ),
              if (hasIdentityFields) ...<Widget>[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 24,
                  runSpacing: 14,
                  children: <Widget>[
                    if (showStudentId || graded != null)
                      _IdentityField(
                        label: 'Öğrenci No',
                        value: graded != null
                            ? graded.studentNumber
                            : (result.studentId.isEmpty
                                  ? '-'
                                  : result.studentId),
                        isWarning: result.hasStudentIdWarning,
                      ),
                    if (showBooklet && result.bookletStatus != null)
                      _IdentityField(
                        label: 'Kitapçık',
                        value: switch (result.bookletStatus!) {
                          BubbleGroupStatus.marked => result.bookletType ?? '-',
                          BubbleGroupStatus.blank => 'Boş',
                          BubbleGroupStatus.multipleMarks => 'Çift İşaretli',
                        },
                        isWarning:
                            result.bookletStatus != BubbleGroupStatus.marked,
                      ),
                    if (result.fullName != null)
                      _IdentityField(
                        label: 'Ad - Soyad',
                        value: result.fullName!.isEmpty
                            ? 'Kodlanmamış'
                            : result.fullName!,
                        isWarning: result.fullName!.isEmpty,
                      ),
                    if (graded != null) ...<Widget>[
                      _IdentityField(
                        label: 'Net',
                        value: '${graded.netScore}',
                      ),
                      _IdentityField(
                        label: 'Sınav Puanı',
                        value: graded.finalScore.toStringAsFixed(1),
                        isAccent: true,
                      ),
                    ],
                  ],
                ),
              ],
              if (graded != null) ...<Widget>[
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    TallyBadge(
                      label: 'Doğru: ${graded.correctCount}',
                      isAccent: true,
                    ),
                    TallyBadge(label: 'Yanlış: ${graded.wrongCount}'),
                    TallyBadge(label: 'Boş: ${graded.blankCount}'),
                    TallyBadge(label: 'Net: ${graded.netScore}'),
                    TallyBadge(
                      label: 'Puan: ${graded.finalScore.toStringAsFixed(1)}',
                      isAccent: true,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Soru Bazlı Cevap Izgarası
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                graded != null
                    ? 'Soru Bazlı Değerlendirme'
                    : 'Okunan Cevaplar',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              if (graded != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: graded.gradedAnswers
                      .map(
                        (GradedQuestionItem item) =>
                            _GradedAnswerPill(item: item),
                      )
                      .toList(growable: false),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: result.answers
                      .map(
                        (DetectedQuestionAnswer ans) =>
                            _RawAnswerPill(answer: ans),
                      )
                      .toList(growable: false),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Yakınlaştırılabilir Görsel Doğrulama Önizlemesi
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Kağıt Okuma Önizlemesi', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                isTestMode
                    ? 'Yakınlaştırarak okunan şıkların üzerindeki mavi tespit halkalarını inceleyebilirsiniz.'
                    : 'Yakınlaştırarak doğru cevapları yeşil, yanlış veya çift işaretlemeleri kırmızı halkalarla inceleyebilirsiniz.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Container(
                constraints: const BoxConstraints(maxHeight: 460),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.dividerColor, width: 1.0),
                ),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.5,
                  child: Center(
                    child: Image.memory(
                      result.debugOverlayPngBytes,
                      key: ValueKey<String>(uniqueImageKey),
                      gaplessPlayback: false,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IdentityField extends StatelessWidget {
  const _IdentityField({
    required this.label,
    required this.value,
    this.isWarning = false,
    this.isAccent = false,
  });

  final String label;
  final String value;
  final bool isWarning;
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color valueColor = isAccent
        ? AppColors.accent
        : (isWarning ? AppColors.warning : theme.colorScheme.onSurface);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.textTheme.labelMedium),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(color: valueColor),
        ),
      ],
    );
  }
}

class _GradedAnswerPill extends StatelessWidget {
  const _GradedAnswerPill({required this.item});

  final GradedQuestionItem item;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    late final Color bg;
    late final Color border;
    late final Color textColor;
    late final String label;

    switch (item.evaluationStatus) {
      case QuestionEvaluationStatus.correct:
        bg = isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight;
        border = AppColors.accent.withValues(alpha: 0.45);
        textColor = isDark ? AppColors.accent : AppColors.accentPressed;
        label = '${item.questionNumber}. ${item.studentOption}';
      case QuestionEvaluationStatus.wrong:
        bg = AppColors.error.withValues(alpha: 0.10);
        border = AppColors.error.withValues(alpha: 0.45);
        textColor = AppColors.error;
        label =
            '${item.questionNumber}. ${item.studentOption} → ${item.correctOption ?? "-"}';
      case QuestionEvaluationStatus.invalidMultiple:
        bg = AppColors.error.withValues(alpha: 0.10);
        border = AppColors.error.withValues(alpha: 0.45);
        textColor = AppColors.error;
        label = '${item.questionNumber}. Çift (${item.studentOption})';
      case QuestionEvaluationStatus.blank:
        bg = theme.colorScheme.surfaceContainerHighest;
        border = theme.dividerColor;
        textColor = theme.colorScheme.onSurfaceVariant;
        label = '${item.questionNumber}. Boş';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _RawAnswerPill extends StatelessWidget {
  const _RawAnswerPill({required this.answer});

  final DetectedQuestionAnswer answer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    late final Color bg;
    late final Color border;
    late final Color textColor;
    late final String valueLabel;

    switch (answer.status) {
      case BubbleGroupStatus.marked:
        bg = isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight;
        border = AppColors.accent.withValues(alpha: 0.45);
        textColor = isDark ? AppColors.accent : AppColors.accentPressed;
        valueLabel = answer.selectedOption ?? '-';
      case BubbleGroupStatus.blank:
        bg = theme.colorScheme.surfaceContainerHighest;
        border = theme.dividerColor;
        textColor = theme.colorScheme.onSurfaceVariant;
        valueLabel = 'Boş';
      case BubbleGroupStatus.multipleMarks:
        bg = AppColors.error.withValues(alpha: 0.10);
        border = AppColors.error.withValues(alpha: 0.45);
        textColor = AppColors.error;
        valueLabel = 'Çift (${answer.markedOptions.join(",")})';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Text(
        '${answer.questionNumber}: $valueLabel',
        style: theme.textTheme.labelMedium?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
