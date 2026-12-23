import '../../../core/constants/app_constants.dart';
import 'bubble_coordinate.dart';
import 'normalized_point.dart';

/// Tek bir çoktan seçmeli sorunun (1..N) şık baloncuklarını temsil eder.
class QuestionRowTemplate {
  /// Yeni bir [QuestionRowTemplate.new] oluşturur.
  const QuestionRowTemplate({
    required this.questionNumber,
    required this.options,
  });

  /// JSON haritasından [QuestionRowTemplate] üretir.
  factory QuestionRowTemplate.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawOptions = json['options'] as List<dynamic>;
    return QuestionRowTemplate(
      questionNumber: json['question_number'] as int,
      options: rawOptions
          .map(
            (dynamic item) =>
                BubbleCoordinate.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  /// 1 tabanlı soru numarası.
  final int questionNumber;

  /// Soruya ait seçeneklerin (ör. A-D veya A-E) bağıl baloncuk koordinatları.
  final List<BubbleCoordinate> options;

  /// Satırın beklenen seçenek sayısıyla geçerli olup olmadığını kontrol eder.
  bool isValidForOptionCount(int expectedOptionCount) =>
      questionNumber >= 1 &&
      options.length == expectedOptionCount &&
      options.every((BubbleCoordinate b) => b.isValid);

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'question_number': questionNumber,
    'options': options.map((BubbleCoordinate b) => b.toJson()).toList(),
  };
}

/// Soru sayısının ve şık aralığının (A-D, A-E vb.) dinamik olarak yapılandırıldığı Soru Bloğu.
class QuestionsSection {
  /// Yeni bir [QuestionsSection.new] oluşturur.
  const QuestionsSection({
    required this.questionCount,
    required this.optionLabels,
    required this.columnGroupCount,
    required this.boundingBox,
    required this.questions,
  });

  /// JSON haritasından [QuestionsSection] üretir ve soru-seçenek tutarlılığını doğrular.
  factory QuestionsSection.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawLabels = json['option_labels'] as List<dynamic>;
    final List<dynamic> rawQuestions = json['questions'] as List<dynamic>;

    final QuestionsSection section = QuestionsSection(
      questionCount: json['question_count'] as int,
      optionLabels: rawLabels.cast<String>().toList(growable: false),
      columnGroupCount: json['column_group_count'] as int,
      boundingBox: NormalizedRect.fromJson(
        json['bounding_box'] as Map<String, dynamic>,
      ),
      questions: rawQuestions
          .map(
            (dynamic item) =>
                QuestionRowTemplate.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );

    if (!section.isValid) {
      throw FormatException(
        'Soru bölümü geçersiz: questionCount=${section.questionCount}, '
        'options=${section.optionLabels.length}.',
      );
    }

    return section;
  }

  /// Formdaki toplam soru sayısı.
  final int questionCount;

  /// Her sorudaki şık etiketleri (ör. `['A', 'B', 'C', 'D']` veya `['A', 'B', 'C', 'D', 'E']`).
  final List<String> optionLabels;

  /// Soruların form üzerinde kaç dikey sütun grubuna dağıtıldığı.
  final int columnGroupCount;

  /// Soru bloğunun bağıl sınırlayıcı dikdörtgeni.
  final NormalizedRect boundingBox;

  /// Sıralı soru satırlarının ve baloncuk koordinatlarının listesi.
  final List<QuestionRowTemplate> questions;

  /// Soru bloğundaki toplam baloncuk sayısını hesaplar.
  int get totalBubbles => questions.fold<int>(
    0,
    (int sum, QuestionRowTemplate q) => sum + q.options.length,
  );

  /// Soru bloğunun yapılandırma sınırları içinde geçerli olup olmadığını belirtir.
  bool get isValid =>
      questionCount >= AppConstants.minQuestionCount &&
      questionCount <= AppConstants.maxQuestionCount &&
      optionLabels.length >= 2 &&
      optionLabels.length <= 6 &&
      columnGroupCount >= 1 &&
      boundingBox.isValid &&
      questions.length == questionCount &&
      questions.every(
        (QuestionRowTemplate q) =>
            q.isValidForOptionCount(optionLabels.length),
      );

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'question_count': questionCount,
    'option_labels': optionLabels,
    'column_group_count': columnGroupCount,
    'bounding_box': boundingBox.toJson(),
    'questions': questions.map((QuestionRowTemplate q) => q.toJson()).toList(),
  };
}
