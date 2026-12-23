import '../../../core/constants/omr_constants.dart';

/// Tek bir optik kodlama baloncuğunun (kabarcığının) ölçekten bağımsız konumunu tanımlar.
///
/// Tüm koordinatlar ve yarıçaplar, 4 siyah köşe referans işaretleyicisinin
/// sınırladığı düzeltilmiş (homography-warped) alan içinde `0.0` ile `1.0`
/// arasında bağıl yüzdeler olarak saklanır.
class BubbleCoordinate {
  /// Yeni bir [BubbleCoordinate.new] örneği oluşturur.
  const BubbleCoordinate({
    required this.id,
    required this.label,
    required this.centerX,
    required this.centerY,
    required this.radiusX,
    required this.radiusY,
  });

  /// JSON haritasından [BubbleCoordinate] örneği üretir ve koordinat sınırlarını doğrular.
  factory BubbleCoordinate.fromJson(Map<String, dynamic> json) {
    final String id = json['id'] as String;
    final String label = json['label'] as String;
    final double centerX = (json['center_x'] as num).toDouble();
    final double centerY = (json['center_y'] as num).toDouble();
    final double radiusX = (json['radius_x'] as num).toDouble();
    final double radiusY = (json['radius_y'] as num).toDouble();

    final BubbleCoordinate bubble = BubbleCoordinate(
      id: id,
      label: label,
      centerX: centerX,
      centerY: centerY,
      radiusX: radiusX,
      radiusY: radiusY,
    );

    if (!bubble.isValid) {
      throw FormatException(
        'Baloncuk koordinatları geçerli (0.0 - 1.0) sınırların dışında: $id',
      );
    }

    return bubble;
  }

  /// Şablon içinde baloncuğu tekil olarak tanımlayan kimlik (ör. `q1_A`, `sid_0_5`).
  final String id;

  /// Baloncuğun temsil ettiği karakter veya seçenek değeri (ör. `A`, `7`, `Ç`).
  final String label;

  /// Baloncuk merkezinin bağıl yatay konumu (`0.0` - `1.0`).
  final double centerX;

  /// Baloncuk merkezinin bağıl dikey konumu (`0.0` - `1.0`).
  final double centerY;

  /// Baloncuğun bağıl yatay örnekleme yarıçapı (`0.0` - `1.0`).
  final double radiusX;

  /// Baloncuğun bağıl dikey örnekleme yarıçapı (`0.0` - `1.0`).
  final double radiusY;

  /// Baloncuğun referans kutusu sınırları içinde geçerli olup olmadığını belirtir.
  bool get isValid {
    const double min = OmrConstants.minNormalizedCoord;
    const double max = OmrConstants.maxNormalizedCoord;
    return id.isNotEmpty &&
        label.isNotEmpty &&
        centerX >= min &&
        centerX <= max &&
        centerY >= min &&
        centerY <= max &&
        radiusX > 0.0 &&
        radiusX <= 0.5 &&
        radiusY > 0.0 &&
        radiusY <= 0.5;
  }

  /// Nesneyi JSON uyumlu anahtar-değer haritasına dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'center_x': centerX,
    'center_y': centerY,
    'radius_x': radiusX,
    'radius_y': radiusY,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BubbleCoordinate &&
          other.id == id &&
          other.label == label &&
          other.centerX == centerX &&
          other.centerY == centerY &&
          other.radiusX == radiusX &&
          other.radiusY == radiusY;

  @override
  int get hashCode =>
      Object.hash(id, label, centerX, centerY, radiusX, radiusY);
}
