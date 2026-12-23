/// Ölçekten bağımsız OMR görüntü işleme hattı ve dışa aktarım sabitlerini tanımlar.
abstract final class OmrConstants {
  /// Bağıl koordinat uzayının alt sınırı.
  static const double minNormalizedCoord = 0.0;

  /// Bağıl koordinat uzayının üst sınırı.
  static const double maxNormalizedCoord = 1.0;

  /// Dışa aktarımda kullanılan varsayılan beyaz sessiz bölge (Quiet Zone) oranı.
  static const double defaultQuietZoneRatio = 0.052;

  /// Köşe referans (fiducial) karelerinin form genişliğine göre bağıl kenar boyutu.
  static const double defaultFiducialSizeRatio = 0.038;

  /// PNG çıktısı için yüksek keskinlikli varsayılan çözünürlük (DPI).
  static const double exportPngDpi = 300.0;
}
