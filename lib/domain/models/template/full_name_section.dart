import '../../../core/constants/app_constants.dart';
import 'bubble_coordinate.dart';
import 'normalized_point.dart';

/// Ad - Soyad kodlama ızgarasındaki tek bir karakter sütununu (29 Türk harfi) temsil eder.
class CharacterGridColumn {
  /// Yeni bir [CharacterGridColumn.new] oluşturur.
  const CharacterGridColumn({
    required this.columnIndex,
    required this.bubbles,
  });

  /// JSON haritasından [CharacterGridColumn] üretir.
  factory CharacterGridColumn.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawBubbles = json['bubbles'] as List<dynamic>;
    return CharacterGridColumn(
      columnIndex: json['column_index'] as int,
      bubbles: rawBubbles
          .map(
            (dynamic item) =>
                BubbleCoordinate.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  /// Soldan sağa sıfır tabanlı karakter sütunu dizini.
  final int columnIndex;

  /// Bu karakter sütunundaki harf baloncuklarının bağıl koordinatları.
  final List<BubbleCoordinate> bubbles;

  /// Sütunun verilen alfabe uzunluğuyla tutarlı ve geçerli olup olmadığını kontrol eder.
  bool isValidForAlphabetLength(int alphabetLength) =>
      columnIndex >= 0 &&
      bubbles.length == alphabetLength &&
      bubbles.every((BubbleCoordinate b) => b.isValid);

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'column_index': columnIndex,
    'bubbles': bubbles.map((BubbleCoordinate b) => b.toJson()).toList(),
  };
}

/// Tam A4 optik formlarda isteğe bağlı açılabilen, 29 harfli Türk alfabesiyle
/// yapılandırılmış Ad - Soyad baloncuk ızgarası bölümü.
class FullNameSection {
  /// Yeni bir [FullNameSection.new] oluşturur.
  const FullNameSection({
    required this.columnCount,
    required this.boundingBox,
    required this.columns,
    this.alphabet = AppConstants.turkishAlphabet,
  });

  /// JSON haritasından [FullNameSection] üretir ve 29 harfli alfabe tutarlılığını doğrular.
  factory FullNameSection.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawAlphabet = json['alphabet'] as List<dynamic>;
    final List<dynamic> rawColumns = json['columns'] as List<dynamic>;

    final FullNameSection section = FullNameSection(
      columnCount: json['column_count'] as int,
      alphabet: rawAlphabet.cast<String>().toList(growable: false),
      boundingBox: NormalizedRect.fromJson(
        json['bounding_box'] as Map<String, dynamic>,
      ),
      columns: rawColumns
          .map(
            (dynamic item) =>
                CharacterGridColumn.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );

    if (!section.isValid) {
      throw const FormatException(
        'Ad - Soyad ızgara bölümü geçersiz: 29 harfli Türk alfabesi veya sütun koordinatları hatalı.',
      );
    }

    return section;
  }

  /// Kodlanabilir toplam harf sütunu sayısı (ör. 14 veya 18 karakter).
  final int columnCount;

  /// Kodlama satırlarında kullanılan alfabe (varsayılan: 29 harfli Türk alfabesi).
  final List<String> alphabet;

  /// Bölümün bağıl sınırlayıcı dikdörtgeni.
  final NormalizedRect boundingBox;

  /// Karakter sütunlarının ve içerdikleri harf baloncuklarının listesi.
  final List<CharacterGridColumn> columns;

  /// Izgaradaki toplam baloncuk sayısını hesaplar.
  int get totalBubbles => columns.fold<int>(
    0,
    (int sum, CharacterGridColumn col) => sum + col.bubbles.length,
  );

  /// Bölümün 29 harfli Türk alfabesi ve koordinat sınırlarıyla uyumlu olup olmadığını belirtir.
  bool get isValid =>
      columnCount > 0 &&
      alphabet.length == AppConstants.turkishAlphabet.length &&
      boundingBox.isValid &&
      columns.length == columnCount &&
      columns.every(
        (CharacterGridColumn col) =>
            col.isValidForAlphabetLength(alphabet.length),
      );

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'column_count': columnCount,
    'alphabet': alphabet,
    'bounding_box': boundingBox.toJson(),
    'columns': columns.map((CharacterGridColumn c) => c.toJson()).toList(),
  };
}
