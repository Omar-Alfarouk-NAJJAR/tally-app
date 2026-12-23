/// Bir soru veya kodlama satırındaki baloncuk grubunun okunma durumunu belirtir.
enum BubbleGroupStatus {
  /// Tek bir baloncuk net biçimde işaretlenmiş.
  marked,

  /// Hiçbir baloncuk işaretlenmemiş (Boş bırakılmış).
  blank,

  /// Aynı satır/sütunda birden fazla baloncuk işaretlenmiş (Geçersiz / Çift işaretleme).
  multipleMarks,
}

/// Tek bir soruya ait tespit edilen optik cevap sonucunu temsil eder.
class DetectedQuestionAnswer {
  /// Yeni bir [DetectedQuestionAnswer.new] oluşturur.
  const DetectedQuestionAnswer({
    required this.questionNumber,
    required this.status,
    required this.fillRatio,
    this.selectedOption,
    this.markedOptions = const <String>[],
  });

  /// 1 tabanlı soru numarası.
  final int questionNumber;

  /// Sorunun işaretleme durumu ([BubbleGroupStatus.marked], boş veya çift).
  final BubbleGroupStatus status;

  /// Geçerli tekil seçim varsa seçilen şık etiketi (ör. `A`, `D`); boş veya çift ise `null`.
  final String? selectedOption;

  /// Eşik değerini aşan tüm şık etiketleri (çift işaretlemelerde ör. `['B', 'C']`).
  final List<String> markedOptions;

  /// En yoğun baloncuğun ölçülen doluluk oranı (`0.0` - `1.0`).
  final double fillRatio;

  /// Sorunun geçerli tek bir cevaba sahip olup olmadığı.
  bool get isAnswered =>
      status == BubbleGroupStatus.marked && selectedOption != null;
}
