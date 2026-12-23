import 'bubble_coordinate.dart';
import 'normalized_point.dart';

/// Optik form üzerindeki isteğe bağlı Kitapçık Türü (1 ile 4 seçenek arası: A .. A-D) bölümü.
class BookletTypeSection {
  /// Yeni bir [BookletTypeSection.new] oluşturur.
  const BookletTypeSection({
    required this.options,
    required this.boundingBox,
    required this.bubbles,
  });

  /// JSON haritasından [BookletTypeSection] üretir.
  factory BookletTypeSection.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawOptions = json['options'] as List<dynamic>;
    final List<dynamic> rawBubbles = json['bubbles'] as List<dynamic>;

    final BookletTypeSection section = BookletTypeSection(
      options: rawOptions.cast<String>().toList(growable: false),
      boundingBox: NormalizedRect.fromJson(
        json['bounding_box'] as Map<String, dynamic>,
      ),
      bubbles: rawBubbles
          .map(
            (dynamic item) =>
                BubbleCoordinate.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );

    if (!section.isValid) {
      throw const FormatException(
        'Kitapçık Türü bölümü geçersiz seçenek veya baloncuk koordinatı içeriyor.',
      );
    }

    return section;
  }

  /// Etkin kitapçık harfleri (`['A']` ile `['A', 'B', 'C', 'D']` arası).
  final List<String> options;

  /// Bölümün bağıl sınırlayıcı dikdörtgeni.
  final NormalizedRect boundingBox;

  /// Her bir kitapçık seçeneğine karşılık gelen baloncuk koordinatları.
  final List<BubbleCoordinate> bubbles;

  /// Bölümün tutarlı (1-4 seçenek) ve geçerli koordinatlara sahip olup olmadığını belirtir.
  bool get isValid =>
      options.isNotEmpty &&
      options.length <= 4 &&
      options.length == bubbles.length &&
      boundingBox.isValid &&
      bubbles.every((BubbleCoordinate b) => b.isValid);

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'options': options,
    'bounding_box': boundingBox.toJson(),
    'bubbles': bubbles.map((BubbleCoordinate b) => b.toJson()).toList(),
  };
}
