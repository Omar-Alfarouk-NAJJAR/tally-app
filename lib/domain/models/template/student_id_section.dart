import '../../../core/constants/app_constants.dart';
import 'bubble_coordinate.dart';
import 'normalized_point.dart';

/// Öğrenci numarasındaki tek bir basamak sütununu (0-9 arası baloncuklar) temsil eder.
class StudentIdColumn {
  /// Yeni bir [StudentIdColumn.new] oluşturur.
  const StudentIdColumn({required this.columnIndex, required this.bubbles});

  /// JSON haritasından [StudentIdColumn] üretir.
  factory StudentIdColumn.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawBubbles = json['bubbles'] as List<dynamic>;
    return StudentIdColumn(
      columnIndex: json['column_index'] as int,
      bubbles: rawBubbles
          .map(
            (dynamic item) =>
                BubbleCoordinate.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  /// Soldan sağa sıfır tabanlı basamak sütun dizini.
  final int columnIndex;

  /// Bu basamaktaki `0` - `9` rakamlarına ait baloncuk koordinatları.
  final List<BubbleCoordinate> bubbles;

  /// Sütunun tam olarak 10 rakam baloncuğu içerip içermediğini doğrular.
  bool get isValid =>
      columnIndex >= 0 &&
      bubbles.length == 10 &&
      bubbles.every((BubbleCoordinate b) => b.isValid);

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'column_index': columnIndex,
    'bubbles': bubbles.map((BubbleCoordinate b) => b.toJson()).toList(),
  };
}

/// Öğretmen tarafından hane sayısı (4 - 10 basamak) yapılandırılabilen Öğrenci Numarası bölümü.
class StudentIdSection {
  /// Yeni bir [StudentIdSection.new] oluşturur.
  const StudentIdSection({
    required this.digitCount,
    required this.boundingBox,
    required this.columns,
  });

  /// JSON haritasından [StudentIdSection] üretir ve hane sınırlarını doğrular.
  factory StudentIdSection.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawColumns = json['columns'] as List<dynamic>;
    final StudentIdSection section = StudentIdSection(
      digitCount: json['digit_count'] as int,
      boundingBox: NormalizedRect.fromJson(
        json['bounding_box'] as Map<String, dynamic>,
      ),
      columns: rawColumns
          .map(
            (dynamic item) =>
                StudentIdColumn.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );

    if (!section.isValid) {
      throw FormatException(
        'Öğrenci numarası bölümü geçersiz: digitCount=${section.digitCount} '
        '(${AppConstants.minStudentIdDigits}-${AppConstants.maxStudentIdDigits} aralığında olmalıdır).',
      );
    }

    return section;
  }

  /// Öğrenci numarasının toplam basamak sayısı (4 ile 10 arası).
  final int digitCount;

  /// Bölümün form üzerindeki bağıl sınırlayıcı dikdörtgeni.
  final NormalizedRect boundingBox;

  /// Her bir basamağa karşılık gelen rakam sütunları.
  final List<StudentIdColumn> columns;

  /// Bölümdeki toplam baloncuk sayısını hesaplar.
  int get totalBubbles =>
      columns.fold<int>(0, (int sum, StudentIdColumn c) => sum + c.bubbles.length);

  /// Bölümün geçerli yapılandırma sınırları içinde olup olmadığını belirtir.
  bool get isValid =>
      digitCount >= AppConstants.minStudentIdDigits &&
      digitCount <= AppConstants.maxStudentIdDigits &&
      boundingBox.isValid &&
      columns.length == digitCount &&
      columns.every((StudentIdColumn col) => col.isValid);

  /// Nesneyi JSON uyumlu haritaya dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'digit_count': digitCount,
    'bounding_box': boundingBox.toJson(),
    'columns': columns.map((StudentIdColumn c) => c.toJson()).toList(),
  };
}
