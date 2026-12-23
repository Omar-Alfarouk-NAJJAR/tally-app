import 'dart:convert';

/// Sınav puanlamasında kullanılacak ölçek türü.
enum ExamScoringMode {
  /// Toplam puanın 100 üzerinden eşit dağıtıldığı standart ölçek.
  hundredPointScale('hundred_point', '100 Puan Üzerinden'),

  /// Her net sorunun öğretmenin belirlediği sabit puanla çarpıldığı ölçek.
  customPointsPerQuestion('custom_per_question', 'Soru Başına Özel Puan');

  const ExamScoringMode(this.wireValue, this.displayLabel);

  /// Veritabanında saklanan sabit metin değeri.
  final String wireValue;

  /// Kullanıcı arayüzünde gösterilen Türkçe etiket.
  final String displayLabel;

  /// Metin değerinden ilgili [ExamScoringMode] öğesini çözümler.
  static ExamScoringMode fromWireValue(String? raw) {
    if (raw == ExamScoringMode.customPointsPerQuestion.wireValue) {
      return ExamScoringMode.customPointsPerQuestion;
    }
    return ExamScoringMode.hundredPointScale;
  }
}

/// Yanlış cevapların doğru cevapları götürme kuralı.
enum WrongPenaltyRule {
  /// Yanlış cevaplar doğru sayısını etkilemez (`0`).
  none(0, 'Yanlış Doğruyu Götürmesin'),

  /// Her 3 yanlış cevap 1 doğru cevabı götürür (`3`).
  threeWrongOneRight(3, '3 Yanlış 1 Doğru'),

  /// Her 4 yanlış cevap 1 doğru cevabı götürür (`4`).
  fourWrongOneRight(4, '4 Yanlış 1 Doğru');

  const WrongPenaltyRule(this.ratio, this.displayLabel);

  /// Kaç yanlışın 1 doğruyu götürdüğü (`0` ise ceza yok).
  final int ratio;

  /// Öğretmene gösterilen Türkçe kural adı.
  final String displayLabel;

  /// Veritabanındaki tamsayı oranından ilgili [WrongPenaltyRule] öğesini çözümler.
  static WrongPenaltyRule fromRatio(int ratio) {
    for (final WrongPenaltyRule rule in WrongPenaltyRule.values) {
      if (rule.ratio == ratio) return rule;
    }
    return WrongPenaltyRule.none;
  }
}

/// Bir sınavın başlığını, bağlı olduğu optik şablonu, puanlama kurallarını ve
/// kitapçık bazlı cevap anahtarlarını barındıran Domain modeli.
class Exam {
  /// Yeni bir [Exam.new] oluşturur.
  const Exam({
    required this.id,
    required this.title,
    required this.templateId,
    required this.createdAt,
    required this.updatedAt,
    this.scoringMode = ExamScoringMode.hundredPointScale,
    this.customPointsPerQuestion = 5.0,
    this.wrongPenaltyRatio = 0,
    this.answerKeys = const <String, Map<int, String>>{},
    this.isSynced = false,
  });

  /// Veritabanı satırı haritasından [Exam] örneği üretir.
  factory Exam.fromMap(Map<String, Object?> map) {
    final String rawKeysJson = (map['answer_keys_json'] as String?) ?? '{}';
    return Exam(
      id: map['id'] as String,
      title: map['title'] as String,
      templateId: map['template_id'] as String,
      scoringMode: ExamScoringMode.fromWireValue(
        map['scoring_mode'] as String?,
      ),
      customPointsPerQuestion:
          ((map['custom_points_per_question'] as num?) ?? 5.0).toDouble(),
      wrongPenaltyRatio: (map['wrong_penalty_ratio'] as int?) ?? 0,
      answerKeys: decodeAnswerKeys(rawKeysJson),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(
        (map['updated_at'] as String?) ?? (map['created_at'] as String),
      ),
      isSynced: ((map['is_synced'] as int?) ?? 0) == 1,
    );
  }

  /// Kitapçıksız formlarda cevap anahtarını saklamak için kullanılan varsayılan anahtar adı.
  static const String defaultBookletKey = 'GENEL';

  /// Sınavın benzersiz kimliği.
  final String id;

  /// Öğretmenin sınava verdiği başlık (ör. `10-A Matematik 1. Yazılı`).
  final String title;

  /// Bu sınavda kullanılan optik form şablonunun kimliği.
  final String templateId;

  /// Puanlama ölçeği (100 üzerinden veya soru başına özel puan).
  final ExamScoringMode scoringMode;

  /// Özel puan modunda her net doğru soru için verilecek puan.
  final double customPointsPerQuestion;

  /// Yanlışların doğruyu götürme oranı (`0`, `3` veya `4`).
  final int wrongPenaltyRatio;

  /// Kitapçık türüne (`A`, `B`, `C`, `D` veya `GENEL`) göre `{soruNo: doğruŞık}` eşlemesi.
  final Map<String, Map<int, String>> answerKeys;

  /// Sınavın oluşturulma zamanı.
  final DateTime createdAt;

  /// Sınavın son güncellenme zamanı.
  final DateTime updatedAt;

  /// Çevrimdışı senkronizasyon durumu bayrağı.
  final bool isSynced;

  /// Etkin yanlış ceza kuralı.
  WrongPenaltyRule get penaltyRule =>
      WrongPenaltyRule.fromRatio(wrongPenaltyRatio);

  /// Belirtilen [bookletKey] için girilmiş cevap sayısını döndürür.
  int answeredKeyCountFor(String bookletKey) =>
      answerKeys[bookletKey]?.length ?? 0;

  /// Sınavda en az bir soru için cevap anahtarı tanımlanıp tanımlanmadığı.
  bool get hasAnyAnswerKey =>
      answerKeys.values.any((Map<int, String> m) => m.isNotEmpty);

  /// Seçili alanları güncelleyerek yeni bir [Exam] kopyası üretir.
  Exam copyWith({
    String? id,
    String? title,
    String? templateId,
    ExamScoringMode? scoringMode,
    double? customPointsPerQuestion,
    int? wrongPenaltyRatio,
    Map<String, Map<int, String>>? answerKeys,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSynced,
  }) {
    return Exam(
      id: id ?? this.id,
      title: title ?? this.title,
      templateId: templateId ?? this.templateId,
      scoringMode: scoringMode ?? this.scoringMode,
      customPointsPerQuestion:
          customPointsPerQuestion ?? this.customPointsPerQuestion,
      wrongPenaltyRatio: wrongPenaltyRatio ?? this.wrongPenaltyRatio,
      answerKeys: answerKeys ?? this.answerKeys,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  /// Nesneyi SQLite satır haritasına dönüştürür.
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'title': title,
    'template_id': templateId,
    'scoring_mode': scoringMode.wireValue,
    'custom_points_per_question': customPointsPerQuestion,
    'wrong_penalty_ratio': wrongPenaltyRatio,
    'answer_keys_json': encodeAnswerKeys(answerKeys),
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_synced': isSynced ? 1 : 0,
  };

  /// Cevap anahtarı haritasını JSON metnine dönüştürür.
  static String encodeAnswerKeys(Map<String, Map<int, String>> keys) {
    final Map<String, Map<String, String>> serializable =
        <String, Map<String, String>>{};
    for (final MapEntry<String, Map<int, String>> entry in keys.entries) {
      serializable[entry.key] = <String, String>{
        for (final MapEntry<int, String> q in entry.value.entries)
          '${q.key}': q.value,
      };
    }
    return jsonEncode(serializable);
  }

  /// JSON metninden kitapçık bazlı cevap anahtarı haritasını çözümler.
  static Map<String, Map<int, String>> decodeAnswerKeys(String rawJson) {
    if (rawJson.trim().isEmpty) return const <String, Map<int, String>>{};
    final Map<String, dynamic> decoded =
        jsonDecode(rawJson) as Map<String, dynamic>;
    final Map<String, Map<int, String>> result = <String, Map<int, String>>{};
    for (final MapEntry<String, dynamic> entry in decoded.entries) {
      final Map<String, dynamic> inner = entry.value as Map<String, dynamic>;
      result[entry.key] = <int, String>{
        for (final MapEntry<String, dynamic> q in inner.entries)
          int.parse(q.key): q.value as String,
      };
    }
    return result;
  }
}
