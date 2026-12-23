import 'dart:convert';

import '../../../core/constants/app_constants.dart';
import 'booklet_type_section.dart';
import 'fiducial_markers_config.dart';
import 'full_name_section.dart';
import 'questions_section.dart';
import 'student_id_section.dart';

/// Öğretmenin seçebileceği optik form dışa aktarım modları.
enum SheetExportMode {
  /// Tam sayfa A4 PDF çıktısı.
  fullA4Pdf('full_a4_pdf'),

  /// Beyaz sessiz bölgeli (Quiet Zone) kırpılmış yüksek çözünürlüklü PNG çıktısı.
  croppedPng('cropped_png');

  const SheetExportMode(this.wireValue);

  /// JSON ve yerel depolamada kullanılan sabit dize karşılığı.
  final String wireValue;

  /// Dize karşılığından ilgili [SheetExportMode] değerini çözümler.
  static SheetExportMode fromWireValue(String value) {
    for (final SheetExportMode mode in SheetExportMode.values) {
      if (mode.wireValue == value) return mode;
    }
    throw FormatException('Bilinmeyen dışa aktarım modu: $value');
  }
}

/// Optik form üzerindeki öğrenci bilgileri ve soru bloklarının yerleşim düzeni.
enum SheetLayoutStyle {
  /// Dikey (Üst-Alt): Öğrenci bilgileri üstte, soru blokları altta.
  vertical('vertical'),

  /// Yatay (Sol-Sağ): Öğrenci bilgileri sol sütunda, soru blokları sağda.
  horizontal('horizontal');

  const SheetLayoutStyle(this.wireValue);

  /// JSON depolamada kullanılan sabit dize karşılığı.
  final String wireValue;

  /// Dize karşılığından ilgili [SheetLayoutStyle] değerini çözümler.
  static SheetLayoutStyle fromWireValue(String? value) {
    if (value == SheetLayoutStyle.horizontal.wireValue) {
      return SheetLayoutStyle.horizontal;
    }
    return SheetLayoutStyle.vertical;
  }
}

/// Ölçekten bağımsız OMR hattının temelini oluşturan Ana Şablon Haritası modeli.
///
/// Form üzerindeki 4 siyah köşe referans işaretleyicisinin merkezlerini
/// `[0.0, 1.0] x [0.0, 1.0]` birim düzlemi kabul ederek tüm baloncukları bağıl
/// yüzdeler halinde saklar. PDF üreticisi, PNG üreticisi ve OpenCV okuyucu
/// birebir aynı koordinat haritasını tek doğruluk kaynağı olarak kullanır.
class OpticalTemplateMap {
  /// Yeni bir [OpticalTemplateMap.new] örneği oluşturur.
  const OpticalTemplateMap({
    required this.id,
    required this.name,
    required this.exportMode,
    required this.aspectRatio,
    required this.fiducialMarkers,
    required this.questionsSection,
    required this.createdAt,
    required this.updatedAt,
    this.layoutStyle = SheetLayoutStyle.vertical,
    this.studentIdSection,
    this.bookletTypeSection,
    this.fullNameSection,
    this.showHeaderFullName = false,
    this.showHeaderClassSection = false,
    this.showHeaderDate = false,
    this.schemaVersion = AppConstants.templateSchemaVersion,
    this.isSynced = false,
  });

  /// JSON anahtar-değer haritasından [OpticalTemplateMap] örneği oluşturur.
  factory OpticalTemplateMap.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? rawStudentId =
        json['student_id_section'] as Map<String, dynamic>?;
    final Map<String, dynamic>? rawBooklet =
        json['booklet_type_section'] as Map<String, dynamic>?;
    final Map<String, dynamic>? rawFullName =
        json['full_name_section'] as Map<String, dynamic>?;

    final dynamic rawIsSynced = json['is_synced'];
    final bool parsedIsSynced = switch (rawIsSynced) {
      final bool b => b,
      final int i => i == 1,
      _ => false,
    };

    final OpticalTemplateMap template = OpticalTemplateMap(
      id: json['id'] as String,
      name: json['name'] as String,
      layoutStyle: SheetLayoutStyle.fromWireValue(
        json['layout_style'] as String?,
      ),
      schemaVersion:
          (json['schema_version'] as int?) ??
          AppConstants.templateSchemaVersion,
      exportMode: SheetExportMode.fromWireValue(
        (json['export_mode'] as String?) ?? SheetExportMode.fullA4Pdf.wireValue,
      ),
      aspectRatio: (json['aspect_ratio'] as num).toDouble(),
      fiducialMarkers: FiducialMarkersConfig.fromJson(
        json['fiducial_markers'] as Map<String, dynamic>,
      ),
      studentIdSection: rawStudentId != null
          ? StudentIdSection.fromJson(rawStudentId)
          : null,
      bookletTypeSection: rawBooklet != null
          ? BookletTypeSection.fromJson(rawBooklet)
          : null,
      fullNameSection: rawFullName != null
          ? FullNameSection.fromJson(rawFullName)
          : null,
      questionsSection: QuestionsSection.fromJson(
        json['questions_section'] as Map<String, dynamic>,
      ),
      showHeaderFullName: (json['show_header_full_name'] as bool?) ?? false,
      showHeaderClassSection:
          (json['show_header_class_section'] as bool?) ?? false,
      showHeaderDate: (json['show_header_date'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      isSynced: parsedIsSynced,
    );

    if (!template.isValid) {
      throw FormatException(
        'Optik şablon haritası doğrulamadan geçemedi: ${template.id}',
      );
    }

    return template;
  }

  /// Ham JSON metninden [OpticalTemplateMap] çözümler.
  factory OpticalTemplateMap.fromJsonString(String jsonString) {
    final Map<String, dynamic> decoded =
        jsonDecode(jsonString) as Map<String, dynamic>;
    return OpticalTemplateMap.fromJson(decoded);
  }

  /// Şablonun benzersiz metin kimliği.
  final String id;

  /// Öğretmenin şablona verdiği açıklayıcı ad.
  final String name;

  /// Formun dikey (üst-alt) veya yatay (sol-sağ) yerleşim düzeni.
  final SheetLayoutStyle layoutStyle;

  /// JSON şablon şema sürümü.
  final int schemaVersion;

  /// Hedeflenen dışa aktarım biçimi.
  final SheetExportMode exportMode;

  /// 4 köşe işaretleyicisi arasındaki bölgenin `genişlik / yükseklik` oranı.
  final double aspectRatio;

  /// 4 köşe siyah referans işaretleyicisinin yapılandırması.
  final FiducialMarkersConfig fiducialMarkers;

  /// İsteğe bağlı ve esnek haneli (`4` - `10` basamak) Öğrenci Numarası bölümü.
  final StudentIdSection? studentIdSection;

  /// İsteğe bağlı Kitapçık Türü (`1` - `4` seçenek) bölümü.
  final BookletTypeSection? bookletTypeSection;

  /// İsteğe bağlı 29 harfli Türk alfabesi Ad - Soyad kodlama bölümü.
  final FullNameSection? fullNameSection;

  /// Zorunlu, esnek soru ve şık sayısına sahip Cevaplar bölümü.
  final QuestionsSection questionsSection;

  /// Üst bilgi kutusunda "Ad-Soyad" el yazısı satırının gösterilip gösterilmeyeceği.
  final bool showHeaderFullName;

  /// Üst bilgi kutusunda "Sınıf / Şube" el yazısı satırının gösterilip gösterilmeyeceği.
  final bool showHeaderClassSection;

  /// Üst bilgi kutusunda "Tarih" el yazısı satırının gösterilip gösterilmeyeceği.
  final bool showHeaderDate;

  /// Şablonun ilk oluşturulma tarihi.
  final DateTime createdAt;

  /// Şablonun son güncellenme tarihi.
  final DateTime updatedAt;

  /// Kaydın uzak sunucu ile eşitlenip eşitlenmediğini belirten bayrak (`is_synced`).
  final bool isSynced;

  /// Şablonda Öğrenci Numarası kodlama bölümünün etkin olup olmadığı.
  bool get hasStudentId => studentIdSection != null;

  /// Şablonda Kitapçık Türü kodlamasının etkin olup olmadığı.
  bool get hasBookletType => bookletTypeSection != null;

  /// Şablonda Türkçe Ad - Soyad optik kodlama ızgarasının etkin olup olmadığı.
  bool get hasFullNameGrid => fullNameSection != null;

  /// Üst köşe referans karelerinin üzerinde başlık kutusu çizilip çizilmeyeceği.
  bool get hasAnyHeaderField =>
      showHeaderFullName || showHeaderClassSection || showHeaderDate;

  /// Şablondaki tüm bölümlerde yer alan toplam optik baloncuk sayısı.
  int get totalBubbleCount =>
      (studentIdSection?.totalBubbles ?? 0) +
      (bookletTypeSection?.bubbles.length ?? 0) +
      (fullNameSection?.totalBubbles ?? 0) +
      questionsSection.totalBubbles;

  /// Şablondaki tüm bölümlerin ve bağıl koordinatların (`0.0` - `1.0`) geçerli olup olmadığı.
  bool get isValid =>
      id.trim().isNotEmpty &&
      name.trim().isNotEmpty &&
      schemaVersion >= 1 &&
      aspectRatio > 0.1 &&
      aspectRatio < 10.0 &&
      fiducialMarkers.isValid &&
      (studentIdSection?.isValid ?? true) &&
      (bookletTypeSection?.isValid ?? true) &&
      (fullNameSection?.isValid ?? true) &&
      questionsSection.isValid;

  /// Belirtilen alanları güncelleyerek yeni bir [OpticalTemplateMap] kopyası döndürür.
  OpticalTemplateMap copyWith({
    String? id,
    String? name,
    SheetLayoutStyle? layoutStyle,
    int? schemaVersion,
    SheetExportMode? exportMode,
    double? aspectRatio,
    FiducialMarkersConfig? fiducialMarkers,
    StudentIdSection? studentIdSection,
    bool clearStudentId = false,
    BookletTypeSection? bookletTypeSection,
    bool clearBookletType = false,
    FullNameSection? fullNameSection,
    bool clearFullName = false,
    QuestionsSection? questionsSection,
    bool? showHeaderFullName,
    bool? showHeaderClassSection,
    bool? showHeaderDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSynced,
  }) {
    return OpticalTemplateMap(
      id: id ?? this.id,
      name: name ?? this.name,
      layoutStyle: layoutStyle ?? this.layoutStyle,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      exportMode: exportMode ?? this.exportMode,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      fiducialMarkers: fiducialMarkers ?? this.fiducialMarkers,
      studentIdSection: clearStudentId
          ? null
          : (studentIdSection ?? this.studentIdSection),
      bookletTypeSection: clearBookletType
          ? null
          : (bookletTypeSection ?? this.bookletTypeSection),
      fullNameSection: clearFullName
          ? null
          : (fullNameSection ?? this.fullNameSection),
      questionsSection: questionsSection ?? this.questionsSection,
      showHeaderFullName: showHeaderFullName ?? this.showHeaderFullName,
      showHeaderClassSection:
          showHeaderClassSection ?? this.showHeaderClassSection,
      showHeaderDate: showHeaderDate ?? this.showHeaderDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  /// Şablonu JSON uyumlu anahtar-değer haritasına dönüştürür.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'layout_style': layoutStyle.wireValue,
    'schema_version': schemaVersion,
    'export_mode': exportMode.wireValue,
    'aspect_ratio': aspectRatio,
    'fiducial_markers': fiducialMarkers.toJson(),
    'student_id_section': studentIdSection?.toJson(),
    'booklet_type_section': bookletTypeSection?.toJson(),
    'full_name_section': fullNameSection?.toJson(),
    'questions_section': questionsSection.toJson(),
    'show_header_full_name': showHeaderFullName,
    'show_header_class_section': showHeaderClassSection,
    'show_header_date': showHeaderDate,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_synced': isSynced,
  };

  /// Şablonu biçimlendirilmiş veya sıkıştırılmış JSON metnine dönüştürür.
  String toJsonString({bool pretty = false}) {
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(toJson());
    }
    return jsonEncode(toJson());
  }
}
