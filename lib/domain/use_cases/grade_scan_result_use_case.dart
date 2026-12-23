import 'dart:math' as math;

import '../models/exam/exam.dart';
import '../models/exam/student_exam_result.dart';
import '../models/scan/bubble_read_status.dart';
import '../models/scan/scan_result.dart';
import '../models/template/optical_template_map.dart';

/// Puanlama sırasında cevap anahtarı eksikliği veya okunamayan kitapçık durumu
/// yaşandığında fırlatılan öğretmen dostu hata sınıfı.
class GradingException implements Exception {
  /// Anlaşılır Türkçe [message] ile yeni bir [GradingException.new] oluşturur.
  const GradingException(this.message);

  /// Öğretmene gösterilecek Türkçe uyarı metni.
  final String message;

  @override
  String toString() => message;
}

/// Ham OMR okuma çıktısını ([ScanResult]) doğrudan seçili aktif sınavın ([Exam])
/// optik form şablonu, cevap anahtarı ve ceza kurallarıyla puanlayan kullanım senaryosu.
class GradeScanResultUseCase {
  /// Sabit durumsuz [GradeScanResultUseCase.new] oluşturur.
  const GradeScanResultUseCase();

  /// Öğrenci kağıdını değerlendirir ve kaydedilmeye hazır [StudentExamResult] üretir.
  StudentExamResult execute({
    required Exam exam,
    required OpticalTemplateMap template,
    required ScanResult scanResult,
    String? existingResultId,
    String? fallbackStudentNumber,
  }) {
    // 1. Hangi kitapçık cevap anahtarının kullanılacağı belirlenir.
    late final String bookletKey;
    late final String displayBooklet;
    Map<int, String>? keyForBooklet;

    if (!template.hasBookletType) {
      bookletKey = Exam.defaultBookletKey;
      displayBooklet = '-';
      keyForBooklet = exam.answerKeys[Exam.defaultBookletKey];
      if ((keyForBooklet == null || keyForBooklet.isEmpty) &&
          exam.answerKeys.length == 1) {
        keyForBooklet = exam.answerKeys.values.first;
      }
    } else {
      final List<String> options = template.bookletTypeSection!.options;
      if (options.length == 1) {
        bookletKey = options.first;
        displayBooklet = scanResult.bookletType ?? options.first;
      } else {
        final String? detected = scanResult.bookletType;
        if (detected == null ||
            detected.isEmpty ||
            !options.contains(detected)) {
          throw const GradingException(
            'Öğrenci kağıdında kitapçık türü işaretlenmemiş veya çift işaretlenmiş. '
            'Lütfen kağıttaki kitapçık alanını kontrol edin.',
          );
        }
        bookletKey = detected;
        displayBooklet = detected;
      }
      keyForBooklet = exam.answerKeys[bookletKey];
    }

    if (keyForBooklet == null || keyForBooklet.isEmpty) {
      final String label = bookletKey == Exam.defaultBookletKey
          ? 'bu sınav'
          : '$bookletKey kitapçığı';
      throw GradingException(
        'Henüz $label için cevap anahtarı girilmemiş. Lütfen önce sınavın cevap anahtarını tamamlayın.',
      );
    }

    // 2. Sorular tek tek cevap anahtarıyla karşılaştırılır.
    int correctCount = 0;
    int wrongCount = 0;
    int blankCount = 0;
    final List<GradedQuestionItem> gradedItems = <GradedQuestionItem>[];

    for (final DetectedQuestionAnswer ans in scanResult.answers) {
      final String? correctOpt = keyForBooklet[ans.questionNumber];

      switch (ans.status) {
        case BubbleGroupStatus.blank:
          blankCount++;
          gradedItems.add(
            GradedQuestionItem(
              questionNumber: ans.questionNumber,
              studentOption: null,
              correctOption: correctOpt,
              evaluationStatus: QuestionEvaluationStatus.blank,
            ),
          );
        case BubbleGroupStatus.multipleMarks:
          wrongCount++;
          gradedItems.add(
            GradedQuestionItem(
              questionNumber: ans.questionNumber,
              studentOption: ans.markedOptions.join(','),
              correctOption: correctOpt,
              evaluationStatus: QuestionEvaluationStatus.invalidMultiple,
            ),
          );
        case BubbleGroupStatus.marked:
          if (correctOpt == null) {
            blankCount++;
            gradedItems.add(
              GradedQuestionItem(
                questionNumber: ans.questionNumber,
                studentOption: ans.selectedOption,
                correctOption: null,
                evaluationStatus: QuestionEvaluationStatus.blank,
              ),
            );
          } else if (ans.selectedOption == correctOpt) {
            correctCount++;
            gradedItems.add(
              GradedQuestionItem(
                questionNumber: ans.questionNumber,
                studentOption: ans.selectedOption,
                correctOption: correctOpt,
                evaluationStatus: QuestionEvaluationStatus.correct,
              ),
            );
          } else {
            wrongCount++;
            gradedItems.add(
              GradedQuestionItem(
                questionNumber: ans.questionNumber,
                studentOption: ans.selectedOption,
                correctOption: correctOpt,
                evaluationStatus: QuestionEvaluationStatus.wrong,
              ),
            );
          }
      }
    }

    // 3. Net ve Puan hesabı yapılır.
    final double rawNet = exam.wrongPenaltyRatio > 0
        ? (correctCount - (wrongCount / exam.wrongPenaltyRatio))
        : correctCount.toDouble();
    final double netScore = _round2(rawNet);

    final double effectiveNet = math.max(0.0, rawNet);
    final int totalQuestions = math.max(
      1,
      template.questionsSection.questionCount,
    );

    final double rawFinalScore = switch (exam.scoringMode) {
      ExamScoringMode.hundredPointScale =>
        (effectiveNet / totalQuestions) * 100.0,
      ExamScoringMode.customPointsPerQuestion =>
        effectiveNet * exam.customPointsPerQuestion,
    };
    final double finalScore = _round2(rawFinalScore);

    final String resolvedStudentNumber;
    if (template.hasStudentId && scanResult.studentId.trim().isNotEmpty) {
      resolvedStudentNumber = scanResult.studentId.trim();
    } else if (fallbackStudentNumber != null &&
        fallbackStudentNumber.trim().isNotEmpty) {
      resolvedStudentNumber = fallbackStudentNumber.trim();
    } else {
      resolvedStudentNumber = 'Kağıt #1';
    }

    final String resultId =
        existingResultId ??
        'res_${exam.id}_${DateTime.now().microsecondsSinceEpoch}';

    return StudentExamResult(
      id: resultId,
      examId: exam.id,
      studentNumber: resolvedStudentNumber,
      studentName: scanResult.fullName ?? '',
      bookletType: displayBooklet,
      gradedAnswers: gradedItems,
      correctCount: correctCount,
      wrongCount: wrongCount,
      blankCount: blankCount,
      netScore: netScore,
      finalScore: finalScore,
      scannedAt: scanResult.scannedAt,
      isSynced: false,
    );
  }

  static double _round2(double value) =>
      double.parse(value.toStringAsFixed(2));
}
