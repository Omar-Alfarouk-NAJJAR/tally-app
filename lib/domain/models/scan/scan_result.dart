import 'dart:typed_data';

import 'bubble_read_status.dart';

/// Taranan bir optik formdan elde edilen yapılandırılmış okuma sonucu.
///
/// Öğrenci numarası, varsa kitapçık türü, varsa Türkçe ad-soyad metni,
/// tüm soruların cevap listesi ve işaretlenen baloncukları yeşil/kırmızı
/// halkalarla gösteren görsel doğrulama katmanını ([debugOverlayPngBytes]) barındırır.
class ScanResult {
  /// Yeni bir [ScanResult.new] oluşturur.
  const ScanResult({
    required this.templateId,
    required this.templateName,
    required this.studentId,
    required this.hasStudentIdWarning,
    required this.answers,
    required this.debugOverlayPngBytes,
    required this.scannedAt,
    this.bookletType,
    this.bookletStatus,
    this.fullName,
  });

  /// Okumada kullanılan optik şablonun kimliği.
  final String templateId;

  /// Okumada kullanılan optik şablonun adı.
  final String templateName;

  /// Tespit edilen öğrenci numarası (boş haneler `-`, çift işaretli haneler `?` ile gösterilir).
  final String studentId;

  /// Öğrenci numarasında boş veya çift işaretlenmiş hane bulunup bulunmadığı.
  final bool hasStudentIdWarning;

  /// Şablonda kitapçık bölümü açıksa tespit edilen kitapçık türü (`A`, `B` vb.).
  final String? bookletType;

  /// Kitapçık bölümünün okunma durumu.
  final BubbleGroupStatus? bookletStatus;

  /// Şablonda Ad - Soyad ızgarası açıksa çözümlenen Türkçe isim metni.
  final String? fullName;

  /// Tüm sorular için tespit edilen sıralı cevap listesi.
  final List<DetectedQuestionAnswer> answers;

  /// Köşe referanslarını ve baloncuk tespitlerini (yeşil/kırmızı) gösteren PNG baytları.
  final Uint8List debugOverlayPngBytes;

  /// Okumanın gerçekleştirildiği zaman damgası.
  final DateTime scannedAt;

  /// Geçerli tek şık işaretlenmiş soru sayısı.
  int get answeredCount =>
      answers.where((DetectedQuestionAnswer a) => a.isAnswered).length;

  /// Boş bırakılmış soru sayısı.
  int get blankCount => answers
      .where((DetectedQuestionAnswer a) => a.status == BubbleGroupStatus.blank)
      .length;

  /// Birden fazla şık işaretlenmiş (geçersiz) soru sayısı.
  int get multipleCount => answers
      .where(
        (DetectedQuestionAnswer a) =>
            a.status == BubbleGroupStatus.multipleMarks,
      )
      .length;
}
