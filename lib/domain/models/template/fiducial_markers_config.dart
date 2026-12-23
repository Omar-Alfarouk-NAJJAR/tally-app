import '../../../core/constants/omr_constants.dart';
import 'normalized_point.dart';

/// Cevap ızgarasını çevreleyen 4 siyah köşe referans (fiducial) işaretleyicisini yapılandırır.
///
/// OpenCV perspektif düzeltme (homography) aşamasında bu 4 işaretleyicinin
/// merkez noktaları tespit edilerek form `[0.0, 1.0] x [0.0, 1.0]` birim kare
/// koordinat uzayına eşlenir.
class FiducialMarkersConfig {
  /// Yeni bir [FiducialMarkersConfig.new] oluşturur.
  const FiducialMarkersConfig({
    this.topLeft = const NormalizedPoint(x: 0.0, y: 0.0),
    this.topRight = const NormalizedPoint(x: 1.0, y: 0.0),
    this.bottomRight = const NormalizedPoint(x: 1.0, y: 1.0),
    this.bottomLeft = const NormalizedPoint(x: 0.0, y: 1.0),
    this.markerSizeRatio = OmrConstants.defaultFiducialSizeRatio,
    this.quietZoneRatio = OmrConstants.defaultQuietZoneRatio,
  });

  /// JSON haritasından [FiducialMarkersConfig] örneği üretir.
  factory FiducialMarkersConfig.fromJson(Map<String, dynamic> json) {
    final FiducialMarkersConfig config = FiducialMarkersConfig(
      topLeft: NormalizedPoint.fromJson(
        json['top_left'] as Map<String, dynamic>,
      ),
      topRight: NormalizedPoint.fromJson(
        json['top_right'] as Map<String, dynamic>,
      ),
      bottomRight: NormalizedPoint.fromJson(
        json['bottom_right'] as Map<String, dynamic>,
      ),
      bottomLeft: NormalizedPoint.fromJson(
        json['bottom_left'] as Map<String, dynamic>,
      ),
      markerSizeRatio: (json['marker_size_ratio'] as num).toDouble(),
      quietZoneRatio: (json['quiet_zone_ratio'] as num).toDouble(),
    );

    if (!config.isValid) {
      throw const FormatException(
        'Fiducial işaretleyici oranları geçersiz aralıkta.',
      );
    }

    return config;
  }

  /// Sol üst köşe referans işaretleyicisinin hedef bağıl konumu.
  final NormalizedPoint topLeft;

  /// Sağ üst köşe referans işaretleyicisinin hedef bağıl konumu.
  final NormalizedPoint topRight;

  /// Sağ alt köşe referans işaretleyicisinin hedef bağıl konumu.
  final NormalizedPoint bottomRight;

  /// Sol alt köşe referans işaretleyicisinin hedef bağıl konumu.
  final NormalizedPoint bottomLeft;

  /// Siyah referans karelerinin form genişliğine göre bağıl kenar oranı.
  final double markerSizeRatio;

  /// İşaretleyicilerin dışındaki zorunlu beyaz sessiz bölge (Quiet Zone) oranı.
  final double quietZoneRatio;

  /// Yapılandırma değerlerinin geçerli olup olmadığını kontrol eder.
  bool get isValid =>
      topLeft.isValid &&
      topRight.isValid &&
      bottomRight.isValid &&
      bottomLeft.isValid &&
      markerSizeRatio > 0.0 &&
      markerSizeRatio <= 0.15 &&
      quietZoneRatio >= 0.0 &&
      quietZoneRatio <= 0.25;

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'top_left': topLeft.toJson(),
    'top_right': topRight.toJson(),
    'bottom_right': bottomRight.toJson(),
    'bottom_left': bottomLeft.toJson(),
    'marker_size_ratio': markerSizeRatio,
    'quiet_zone_ratio': quietZoneRatio,
  };
}
