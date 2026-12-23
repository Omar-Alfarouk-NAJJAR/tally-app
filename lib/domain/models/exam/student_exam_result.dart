import 'dart:convert';
import 'dart:math' as math;

/// Öğrencinin tek bir sorudaki değerlendirme durumunu belirtir.
enum QuestionEvaluationStatus {
  /// Öğrenci doğru şıkkı işaretlemiş.
  correct('correct'),

  /// Öğrenci yanlış şıkkı işaretlemiş.
  wrong('wrong'),

  /// Öğrenci soruyu boş bırakmış.
  blank('blank'),

  /// Öğrenci birden fazla şık işaretlediği için soru yanlış sayılmış.
  invalidMultiple('invalid_multiple');

  const QuestionEvaluationStatus(this.wireValue);

  /// Serileştirmede kullanılan sabit dize değeri.
  final String wireValue;

  /// Sabit dize değerinden [QuestionEvaluationStatus] çözümler.
  static QuestionEvaluationStatus fromWireValue(String raw) {
    for (final QuestionEvaluationStatus s in QuestionEvaluationStatus.values) {
      if (s.wireValue == raw) return s;
    }
    return QuestionEvaluationStatus.blank;
  }
}

/// Tek bir sorunun öğrenci cevabı, doğru cevap ve değerlendirme sonucunu tutar.
class GradedQuestionItem {
  /// Yeni bir [GradedQuestionItem.new] oluşturur.
  const GradedQuestionItem({
    required this.questionNumber,
    required this.evaluationStatus,
    this.studentOption,
    this.correctOption,
  });

  /// JSON haritasından [GradedQuestionItem] oluşturur.
  factory GradedQuestionItem.fromJson(Map<String, dynamic> json) {
    return GradedQuestionItem(
      questionNumber: json['q'] as int,
      studentOption: json['s'] as String?,
      correctOption: json['c'] as String?,
      evaluationStatus: QuestionEvaluationStatus.fromWireValue(
        json['status'] as String,
      ),
    );
  }

  /// 1 tabanlı soru numarası.
  final int questionNumber;

  /// Öğrencinin işaretlediği şık (boşsa `null`, çift işaretlemede ör. `B,C`).
  final String? studentOption;

  /// Cevap anahtarındaki doğru şık.
  final String? correctOption;

  /// Sorunun değerlendirme durumu (Doğru, Yanlış, Boş, Çift İşaret).
  final QuestionEvaluationStatus evaluationStatus;

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'q': questionNumber,
    's': studentOption,
    'c': correctOption,
    'status': evaluationStatus.wireValue,
  };
}

/// Bir öğrencinin sınava ait puanlanmış ve kalıcı olarak saklanan optik okuma kaydı.
class StudentExamResult {
  /// Yeni bir [StudentExamResult.new] oluşturur.
  const StudentExamResult({
    required this.id,
    required this.examId,
    required this.studentNumber,
    required this.studentName,
    required this.bookletType,
    required this.gradedAnswers,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.netScore,
    required this.finalScore,
    required this.scannedAt,
    this.isSynced = false,
  });

  /// SQLite satır haritasından [StudentExamResult] üretir.
  factory StudentExamResult.fromMap(Map<String, Object?> map) {
    final String rawAnswers = (map['answers_json'] as String?) ?? '[]';
    final List<dynamic> decodedList = jsonDecode(rawAnswers) as List<dynamic>;

    return StudentExamResult(
      id: map['id'] as String,
      examId: map['exam_id'] as String,
      studentNumber: map['student_number'] as String,
      studentName: (map['student_name'] as String?) ?? '',
      bookletType: (map['booklet_type'] as String?) ?? '-',
      gradedAnswers: decodedList
          .map(
            (dynamic e) =>
                GradedQuestionItem.fromJson(e as Map<String, dynamic>),
          )
          .toList(growable: false),
      correctCount: map['correct_count'] as int,
      wrongCount: map['wrong_count'] as int,
      blankCount: map['blank_count'] as int,
      netScore: (map['net_score'] as num).toDouble(),
      finalScore: (map['final_score'] as num).toDouble(),
      scannedAt: DateTime.parse(map['scanned_at'] as String),
      isSynced: ((map['is_synced'] as int?) ?? 0) == 1,
    );
  }

  /// Sonuç kaydının benzersiz kimliği.
  final String id;

  /// Ait olduğu sınavın kimliği.
  final String examId;

  /// Öğrencinin optik formdan okunan numarası.
  final String studentNumber;

  /// Öğrencinin optik formdan okunan adı soyadı (yoksa boş dize).
  final String studentName;

  /// Değerlendirmede kullanılan kitapçık türü (`A`, `B`, `C`, `D` veya `-`).
  final String bookletType;

  /// Soru bazlı detaylı değerlendirme listesi.
  final List<GradedQuestionItem> gradedAnswers;

  /// Toplam doğru cevap sayısı.
  final int correctCount;

  /// Toplam yanlış cevap sayısı (çift işaretlemeler dahil).
  final int wrongCount;

  /// Toplam boş bırakılan soru sayısı.
  final int blankCount;

  /// Yanlış ceza kuralı uygulandıktan sonraki net doğru sayısı.
  final double netScore;

  /// Sınav puanlama ölçeğine göre hesaplanan nihai sınav puanı.
  final double finalScore;

  /// Kağıdın okunduğu zaman damgası.
  final DateTime scannedAt;

  /// Çevrimdışı senkronizasyon durumu bayrağı.
  final bool isSynced;

  /// Belirtilen alanları güncelleyerek yeni bir [StudentExamResult] kopyası üretir.
  StudentExamResult copyWith({
    String? id,
    String? examId,
    String? studentNumber,
    String? studentName,
    String? bookletType,
    List<GradedQuestionItem>? gradedAnswers,
    int? correctCount,
    int? wrongCount,
    int? blankCount,
    double? netScore,
    double? finalScore,
    DateTime? scannedAt,
    bool? isSynced,
  }) {
    return StudentExamResult(
      id: id ?? this.id,
      examId: examId ?? this.examId,
      studentNumber: studentNumber ?? this.studentNumber,
      studentName: studentName ?? this.studentName,
      bookletType: bookletType ?? this.bookletType,
      gradedAnswers: gradedAnswers ?? this.gradedAnswers,
      correctCount: correctCount ?? this.correctCount,
      wrongCount: wrongCount ?? this.wrongCount,
      blankCount: blankCount ?? this.blankCount,
      netScore: netScore ?? this.netScore,
      finalScore: finalScore ?? this.finalScore,
      scannedAt: scannedAt ?? this.scannedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  /// Nesneyi SQLite satır haritasına dönüştürür.
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'exam_id': examId,
    'student_number': studentNumber,
    'student_name': studentName,
    'booklet_type': bookletType,
    'answers_json': jsonEncode(
      gradedAnswers.map((GradedQuestionItem a) => a.toJson()).toList(),
    ),
    'correct_count': correctCount,
    'wrong_count': wrongCount,
    'blank_count': blankCount,
    'net_score': netScore,
    'final_score': finalScore,
    'scanned_at': scannedAt.toUtc().toIso8601String(),
    'is_synced': isSynced ? 1 : 0,
  };
}

/// Bir sınavdaki tüm öğrenci sonuçlarından hesaplanan sınıf özet istatistikleri.
class ExamSummaryStats {
  /// Yeni bir [ExamSummaryStats.new] oluşturur.
  const ExamSummaryStats({
    required this.scannedCount,
    required this.averageScore,
    required this.highestScore,
    required this.lowestScore,
    required this.averageNet,
  });

  /// Öğrenci sonuç listesinden sınıf istatistiklerini hesaplar.
  factory ExamSummaryStats.fromResults(List<StudentExamResult> results) {
    if (results.isEmpty) {
      return const ExamSummaryStats(
        scannedCount: 0,
        averageScore: 0.0,
        highestScore: 0.0,
        lowestScore: 0.0,
        averageNet: 0.0,
      );
    }

    double sumScore = 0.0;
    double sumNet = 0.0;
    double high = results.first.finalScore;
    double low = results.first.finalScore;

    for (final StudentExamResult r in results) {
      sumScore += r.finalScore;
      sumNet += r.netScore;
      high = math.max(high, r.finalScore);
      low = math.min(low, r.finalScore);
    }

    return ExamSummaryStats(
      scannedCount: results.length,
      averageScore: sumScore / results.length,
      highestScore: high,
      lowestScore: low,
      averageNet: sumNet / results.length,
    );
  }

  /// Okunan toplam öğrenci kağıdı sayısı.
  final int scannedCount;

  /// Sınıfın ortalama sınav puanı.
  final double averageScore;

  /// Sınıftaki en yüksek puan.
  final double highestScore;

  /// Sınıftaki en düşük puan.
  final double lowestScore;

  /// Sınıfın ortalama net sayısı.
  final double averageNet;
}
