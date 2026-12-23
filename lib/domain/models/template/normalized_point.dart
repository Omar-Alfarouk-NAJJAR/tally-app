import '../../../core/constants/omr_constants.dart';

/// 4 köşe referans (fiducial) işaretleyicisinin sınırlayıcı kutusu içindeki
/// ölçekten bağımsız (0.0 ile 1.0 arası) iki boyutlu noktayı temsil eder.
class NormalizedPoint {
  /// Verilen bağıl [x] ve [y] koordinatlarıyla yeni bir [NormalizedPoint.new] oluşturur.
  const NormalizedPoint({required this.x, required this.y})
    : assert(
        x >= OmrConstants.minNormalizedCoord &&
            x <= OmrConstants.maxNormalizedCoord,
        'x koordinatı 0.0 ile 1.0 arasında olmalıdır.',
      ),
      assert(
        y >= OmrConstants.minNormalizedCoord &&
            y <= OmrConstants.maxNormalizedCoord,
        'y koordinatı 0.0 ile 1.0 arasında olmalıdır.',
      );

  /// JSON haritasından [NormalizedPoint] örneği üretir.
  factory NormalizedPoint.fromJson(Map<String, dynamic> json) {
    final double x = (json['x'] as num).toDouble();
    final double y = (json['y'] as num).toDouble();
    _validateRange(x, 'x');
    _validateRange(y, 'y');
    return NormalizedPoint(x: x, y: y);
  }

  /// Yatay eksendeki bağıl konum (`0.0` sol kenar, `1.0` sağ kenar).
  final double x;

  /// Dikey eksendeki bağıl konum (`0.0` üst kenar, `1.0` alt kenar).
  final double y;

  /// Koordinatların `0.0` ile `1.0` aralığında geçerli olup olmadığını doğrular.
  bool get isValid =>
      x >= OmrConstants.minNormalizedCoord &&
      x <= OmrConstants.maxNormalizedCoord &&
      y >= OmrConstants.minNormalizedCoord &&
      y <= OmrConstants.maxNormalizedCoord;

  /// Nesneyi JSON uyumlu anahtar-değer haritasına dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{'x': x, 'y': y};

  static void _validateRange(double value, String fieldName) {
    if (value < OmrConstants.minNormalizedCoord ||
        value > OmrConstants.maxNormalizedCoord) {
      throw FormatException(
        'Geçersiz bağıl koordinat ($fieldName: $value). Değer 0.0 ile 1.0 arasında olmalıdır.',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NormalizedPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

/// Fiducial sınırlayıcı kutusu içindeki bağıl (0.0 - 1.0) dikdörtgen bölgeyi tanımlar.
class NormalizedRect {
  /// Bağıl konum ve boyut değerleriyle yeni bir [NormalizedRect.new] oluşturur.
  const NormalizedRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  }) : assert(
         left >= 0.0 && left <= 1.0,
         'Sol kenar 0.0-1.0 aralığında olmalıdır.',
       ),
       assert(
         top >= 0.0 && top <= 1.0,
         'Üst kenar 0.0-1.0 aralığında olmalıdır.',
       ),
       assert(
         width >= 0.0 && width <= 1.0,
         'Genişlik 0.0-1.0 aralığında olmalıdır.',
       ),
       assert(
         height >= 0.0 && height <= 1.0,
         'Yükseklik 0.0-1.0 aralığında olmalıdır.',
       );

  /// JSON haritasından [NormalizedRect] örneği üretir.
  factory NormalizedRect.fromJson(Map<String, dynamic> json) {
    final double left = (json['left'] as num).toDouble();
    final double top = (json['top'] as num).toDouble();
    final double width = (json['width'] as num).toDouble();
    final double height = (json['height'] as num).toDouble();

    const double epsilon = 1e-6;
    if (left < 0.0 ||
        top < 0.0 ||
        width < 0.0 ||
        height < 0.0 ||
        left + width > 1.0 + epsilon ||
        top + height > 1.0 + epsilon) {
      throw const FormatException(
        'NormalizedRect sınırları 0.0 ile 1.0 referans alanının dışına taşıyor.',
      );
    }

    return NormalizedRect(left: left, top: top, width: width, height: height);
  }

  /// Bölgenin sol kenar bağıl koordinatı.
  final double left;

  /// Bölgenin üst kenar bağıl koordinatı.
  final double top;

  /// Bölgenin bağıl genişliği.
  final double width;

  /// Bölgenin bağıl yüksekliği.
  final double height;

  /// Bölgenin sağ kenar bağıl koordinatı.
  double get right => left + width;

  /// Bölgenin alt kenar bağıl koordinatı.
  double get bottom => top + height;

  /// Dikdörtgenin sınırlar içinde geçerli olup olmadığını kontrol eder.
  bool get isValid {
    const double epsilon = 1e-6;
    return left >= 0.0 &&
        top >= 0.0 &&
        width >= 0.0 &&
        height >= 0.0 &&
        right <= 1.0 + epsilon &&
        bottom <= 1.0 + epsilon;
  }

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'left': left,
    'top': top,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NormalizedRect &&
          other.left == left &&
          other.top == top &&
          other.width == width &&
          other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);
}
