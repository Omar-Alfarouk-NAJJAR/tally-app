import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/tally_badge.dart';
import '../../../../../domain/models/exam/student_exam_result.dart';
import '../../../../../domain/models/scan/bubble_read_status.dart';
import '../../../../../domain/models/scan/scan_result.dart';

/// Canlı kamera okumasından sonra aktif sınav modunda puan ve 3 onay butonunu
/// (`Tekrar Çek`, `Sonraki Kağıt`, `Kaydet ve Çık`), "Sınavsız Form Okut"
/// test modunda ise yalnızca ham okunan değerleri ve `Tekrar Çek` / `Kapat`
/// butonlarını sunan alt onay paneli.
class LiveScanResultSheet extends StatelessWidget {
  /// Yeni bir [LiveScanResultSheet.new] oluşturur.
  const LiveScanResultSheet({
    super.key,
    required this.scanResult,
    required this.onRetake,
    required this.onSaveAndNext,
    required this.onSaveAndExit,
    this.onCloseTestMode,
    this.gradedResult,
    this.examTitle,
    this.hasStudentIdOnTemplate = true,
    this.hasBookletOnTemplate = true,
    this.isTestMode = false,
    this.isSaving = false,
    this.onEditStudentNumber,
  });

  /// Okunan ham optik kağıt sonucu.
  final ScanResult scanResult;

  /// Aktif sınav seçiliyse hesaplanan (henüz kaydedilmemiş) öğrenci sınav sonucu.
  final StudentExamResult? gradedResult;

  /// Aktif sınavın başlığı.
  final String? examTitle;

  /// Şablonda Öğrenci Numarası kodlama bölümünün etkin olup olmadığı.
  final bool hasStudentIdOnTemplate;

  /// Şablonda Kitapçık Türü kodlama bölümünün etkin olup olmadığı.
  final bool hasBookletOnTemplate;

  /// Sınavsız ve kayıtsız Test Modu aktifse `true`.
  final bool isTestMode;

  /// Veritabanına kayıt sürerken butonları kilitlemek için `true`.
  final bool isSaving;

  /// **`Tekrar Çek`**: Kaydetmeden iptal edip kameraya dönen geri çağırma.
  final VoidCallback onRetake;

  /// **`Sonraki Kağıt`**: SQLite'a kaydedip hemen sonraki kağıt için kamerayı açan geri çağırma.
  final VoidCallback onSaveAndNext;

  /// **`Kaydet ve Çık`**: SQLite'a kaydedip kamera ekranından çıkan geri çağırma.
  final VoidCallback onSaveAndExit;

  /// Test modunda **`Kapat`** butonuna basıldığında tarayıcıdan çıkan geri çağırma.
  final VoidCallback? onCloseTestMode;

  /// Öğrenci numarasını / etiketini elle düzenlemek için isteğe bağlı geri çağırma.
  final VoidCallback? onEditStudentNumber;

  Future<void> _showOverlayPreviewDialog(BuildContext context) async {
    final ThemeData theme = Theme.of(context);
    final String imgKey =
        'live_overlay_${scanResult.templateId}_${scanResult.scannedAt.microsecondsSinceEpoch}_$isTestMode';

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: theme.colorScheme.surface,
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.dividerColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Kağıt Okuma Önizlemesi',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isTestMode
                                ? 'Mavi halkalar tespit edilen şıkları gösterir.'
                                : 'Yeşil: Doğru cevap · Kırmızı: Yanlış veya çift işaretleme',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Önizlemeyi Kapat',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 500),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.dividerColor),
                    ),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.5,
                      child: Center(
                        child: Image.memory(
                          scanResult.debugOverlayPngBytes,
                          key: ValueKey<String>(imgKey),
                          gaplessPlayback: false,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isTestMode) {
      return _buildTestModeSheet(context);
    }
    return _buildExamConfirmationSheet(context);
  }

  Widget _buildTestModeSheet(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    final String? rawName =
        (scanResult.fullName == null || scanResult.fullName!.isEmpty)
        ? null
        : scanResult.fullName;

    final String? bookletDisplay = !hasBookletOnTemplate
        ? null
        : switch (scanResult.bookletStatus) {
            BubbleGroupStatus.marked => scanResult.bookletType ?? '-',
            BubbleGroupStatus.blank => 'Boş',
            BubbleGroupStatus.multipleMarks => 'Çift İşaretli',
            null => null,
          };

    final bool hasAnyIdentity =
        hasStudentIdOnTemplate || bookletDisplay != null || rawName != null;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(
          top: BorderSide(color: theme.dividerColor, width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        const TallyBadge(
                          label: 'Test Modu (Kaydedilmez)',
                          leadingDot: true,
                        ),
                        TallyBadge(
                          label: scanResult.templateName,
                          isAccent: true,
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showOverlayPreviewDialog(context),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.image_search_outlined, size: 17),
                    label: const Text('Önizleme'),
                  ),
                ],
              ),

              if (hasAnyIdentity) ...<Widget>[
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (hasStudentIdOnTemplate)
                      Expanded(
                        child: _CompactIdentityItem(
                          label: 'Öğrenci No',
                          value: scanResult.studentId.isEmpty
                              ? '-'
                              : scanResult.studentId,
                          isWarning: scanResult.hasStudentIdWarning,
                        ),
                      ),
                    if (hasStudentIdOnTemplate &&
                        (rawName != null || bookletDisplay != null))
                      const SizedBox(width: 12),
                    if (rawName != null) ...<Widget>[
                      Expanded(
                        flex: 2,
                        child: _CompactIdentityItem(
                          label: 'Ad - Soyad',
                          value: rawName,
                        ),
                      ),
                      if (bookletDisplay != null) const SizedBox(width: 12),
                    ],
                    if (bookletDisplay != null)
                      _CompactIdentityItem(
                        label: 'Kitapçık',
                        value: bookletDisplay,
                        isWarning:
                            scanResult.bookletStatus !=
                            BubbleGroupStatus.marked,
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 12),
              Text('Okunan Cevaplar', style: theme.textTheme.labelMedium),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 148),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: scanResult.answers
                        .map((DetectedQuestionAnswer ans) {
                          final String val = switch (ans.status) {
                            BubbleGroupStatus.marked =>
                              ans.selectedOption ?? '-',
                            BubbleGroupStatus.blank => 'Boş',
                            BubbleGroupStatus.multipleMarks =>
                              'Çift (${ans.markedOptions.join(",")})',
                          };
                          final bool isMarked =
                              ans.status == BubbleGroupStatus.marked;
                          final bool isMulti =
                              ans.status == BubbleGroupStatus.multipleMarks;

                          final Color bg = isMarked
                              ? (isDark
                                    ? AppColors.accentSubtleDark
                                    : AppColors.accentSubtleLight)
                              : (isMulti
                                    ? AppColors.error.withValues(alpha: 0.10)
                                    : theme.colorScheme.surfaceContainerHighest);
                          final Color border = isMarked
                              ? AppColors.accent.withValues(alpha: 0.45)
                              : (isMulti
                                    ? AppColors.error.withValues(alpha: 0.45)
                                    : theme.dividerColor);
                          final Color fg = isMarked
                              ? (isDark
                                    ? AppColors.accent
                                    : AppColors.accentPressed)
                              : (isMulti
                                    ? AppColors.error
                                    : theme.colorScheme.onSurfaceVariant);

                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              '${ans.questionNumber}: $val',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        })
                        .toList(growable: false),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Test Modu Alt Aksiyonları: Yalnızca "Tekrar Çek" ve "Kapat"
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onRetake,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Tekrar Çek'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onCloseTestMode,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Kapat'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExamConfirmationSheet(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudentExamResult? graded = gradedResult;

    final String resolvedStudentNo = graded != null
        ? graded.studentNumber
        : (scanResult.studentId.isEmpty ? 'Kağıt #1' : scanResult.studentId);

    final String? rawName = graded != null
        ? (graded.studentName.isEmpty ? null : graded.studentName)
        : ((scanResult.fullName == null || scanResult.fullName!.isEmpty)
              ? null
              : scanResult.fullName);

    final String? booklet = graded?.bookletType ?? scanResult.bookletType;
    final bool showBooklet =
        hasBookletOnTemplate &&
        booklet != null &&
        booklet.isNotEmpty &&
        booklet != '-';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(
          top: BorderSide(color: theme.dividerColor, width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        const TallyBadge(
                          label: 'Onay Bekliyor',
                          isAccent: true,
                          leadingDot: true,
                        ),
                        if (examTitle != null) TallyBadge(label: examTitle!),
                        TallyBadge(label: scanResult.templateName),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: isSaving
                        ? null
                        : () => _showOverlayPreviewDialog(context),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.image_search_outlined, size: 17),
                    label: const Text('Önizleme'),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: Row(
                      children: <Widget>[
                        Flexible(
                          child: _CompactIdentityItem(
                            label: hasStudentIdOnTemplate
                                ? 'Öğrenci No'
                                : 'Kağıt Etiketi',
                            value: resolvedStudentNo,
                            isWarning:
                                hasStudentIdOnTemplate &&
                                scanResult.hasStudentIdWarning,
                          ),
                        ),
                        if (onEditStudentNumber != null)
                          IconButton(
                            tooltip: 'Numarayı Düzenle',
                            visualDensity: VisualDensity.compact,
                            onPressed: isSaving ? null : onEditStudentNumber,
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (rawName != null) ...<Widget>[
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _CompactIdentityItem(
                        label: 'Ad - Soyad',
                        value: rawName,
                      ),
                    ),
                  ],
                  if (showBooklet) ...<Widget>[
                    const SizedBox(width: 12),
                    _CompactIdentityItem(
                      label: 'Kitapçık',
                      value: booklet,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              if (graded != null)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _ScoreMetricBox(
                        label: 'Doğru',
                        value: '${graded.correctCount}',
                        valueColor: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScoreMetricBox(
                        label: 'Yanlış',
                        value: '${graded.wrongCount}',
                        valueColor: AppColors.error,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScoreMetricBox(
                        label: 'Boş',
                        value: '${graded.blankCount}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScoreMetricBox(
                        label: 'Net',
                        value: _formatDecimal(graded.netScore),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScoreMetricBox(
                        label: 'Puan',
                        value: graded.finalScore.toStringAsFixed(1),
                        isHighlighted: true,
                      ),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    TallyBadge(
                      label: 'İşaretlenen: ${scanResult.answeredCount}',
                      isAccent: true,
                    ),
                    TallyBadge(label: 'Boş: ${scanResult.blankCount}'),
                    if (scanResult.multipleCount > 0)
                      TallyBadge(
                        label: 'Çift İşaret: ${scanResult.multipleCount}',
                      ),
                  ],
                ),

              const SizedBox(height: 16),

              FilledButton.icon(
                onPressed: isSaving ? null : onSaveAndNext,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                label: const Text('Sonraki Kağıt'),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isSaving ? null : onRetake,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text(
                        'Tekrar Çek',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isSaving ? null : onSaveAndExit,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        side: BorderSide(
                          color: AppColors.accent.withValues(alpha: 0.65),
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 17),
                      label: const Text(
                        'Kaydet ve Çık',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDecimal(double val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }
}

class _CompactIdentityItem extends StatelessWidget {
  const _CompactIdentityItem({
    required this.label,
    required this.value,
    this.isWarning = false,
  });

  final String label;
  final String value;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            color: isWarning ? AppColors.warning : theme.colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ScoreMetricBox extends StatelessWidget {
  const _ScoreMetricBox({
    required this.label,
    required this.value,
    this.valueColor,
    this.isHighlighted = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    final Color bg = isHighlighted
        ? (isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight)
        : theme.colorScheme.surfaceContainerHighest;
    final Color border = isHighlighted
        ? AppColors.accent.withValues(alpha: 0.5)
        : theme.dividerColor;
    final Color resolvedText = isHighlighted
        ? AppColors.accent
        : (valueColor ?? theme.colorScheme.onSurface);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Column(
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall,
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: resolvedText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
