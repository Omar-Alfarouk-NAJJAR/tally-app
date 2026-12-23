import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../data/services/export/optical_sheet_export_service.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../../../domain/use_cases/generate_template_map_use_case.dart';

/// Dinamik Optik Form Tasarımcısı ekranının modüler kimlik alanlarını
/// (`Öğrenci Numarası`, `Kitapçık`), üst bilgi alanlarını (`Ad-Soyad`,
/// `Sınıf / Şube`, `Tarih`) ve dışa aktarım öncesi zorunlu manuel adlandırmalı
/// SQLite kaydını yöneten ViewModel.
class SheetDesignerViewModel extends ChangeNotifier {
  /// Yeni bir [SheetDesignerViewModel.new] oluşturur.
  SheetDesignerViewModel({
    required TemplateRepository templateRepository,
    OpticalSheetExportService? exportService,
    GenerateTemplateMapUseCase generator = const GenerateTemplateMapUseCase(),
  }) : _templateRepository = templateRepository, // ignore: prefer_initializing_formals
       _exportService = exportService ?? OpticalSheetExportService(),
       _generator = generator { // ignore: prefer_initializing_formals
    _rebuildPreview();
  }

  final TemplateRepository _templateRepository;
  final OpticalSheetExportService _exportService;
  final GenerateTemplateMapUseCase _generator;

  String _templateName = '';
  SheetLayoutStyle _layoutStyle = SheetLayoutStyle.vertical;

  bool _includeStudentId = true;
  int _studentIdDigits = 6;

  bool _includeBookletType = true;
  int _bookletOptionCount = 4;

  bool _includeFullNameGrid = false;

  bool _showHeaderFullName = false;
  bool _showHeaderClassSection = false;
  bool _showHeaderDate = false;

  int _questionCount = 20;
  bool _useFiveChoices = true;
  bool _isBusy = false;

  String? _savedId;
  DateTime? _createdAt;
  late OpticalTemplateMap _previewTemplate;

  /// Öğretmenin forma elle verdiği ad (varsayılan olarak boştur).
  String get templateName => _templateName;

  /// Geçerli, boş olmayan bir form adı girilip girilmediği.
  bool get hasValidTemplateName => _templateName.trim().isNotEmpty;

  /// Seçili yerleşim düzeni (Dikey: Üst-Alt veya Yatay: Sol-Sağ).
  SheetLayoutStyle get layoutStyle => _layoutStyle;

  /// Öğrenci Numarası kodlama bölümünün açık olup olmadığı.
  bool get includeStudentId => _includeStudentId;

  /// Öğrenci numarası basamak sayısı (`4` - `10`).
  int get studentIdDigits => _studentIdDigits;

  /// Kitapçık Türü kodlama bölümünün açık olup olmadığı.
  bool get includeBookletType => _includeBookletType;

  /// Kitapçık açıkken seçenek sayısı (`1`: A, `2`: A-B, `3`: A-C, `4`: A-D).
  int get bookletOptionCount => _bookletOptionCount;

  /// 29 harfli Türkçe Ad - Soyad optik ızgarasının açık olup olmadığı.
  bool get includeFullNameGrid => _includeFullNameGrid;

  /// Üst bilgi kutusunda `Ad-Soyad` satırının açık olup olmadığı.
  bool get showHeaderFullName => _showHeaderFullName;

  /// Üst bilgi kutusunda `Sınıf / Şube` satırının açık olup olmadığı.
  bool get showHeaderClassSection => _showHeaderClassSection;

  /// Üst bilgi kutusunda `Tarih` satırının açık olup olmadığı.
  bool get showHeaderDate => _showHeaderDate;

  /// Toplam soru sayısı (`10` - `100`).
  int get questionCount => _questionCount;

  /// 5 seçenek (`A-E`) mi yoksa 4 seçenek (`A-D`) mi kullanıldığı.
  bool get useFiveChoices => _useFiveChoices;

  /// Dışa aktarım veya kaydetme işlemi devam ederken `true` döner.
  bool get isBusy => _isBusy;

  /// Anlık ayarlara göre üretilmiş canlı şablon önizlemesi.
  OpticalTemplateMap get previewTemplate => _previewTemplate;

  /// Form adını günceller (otomatik varsayılan ad atamaz).
  void setTemplateName(String value) {
    _templateName = value.trim();
    _rebuildPreview();
  }

  /// Yerleşim düzenini ([SheetLayoutStyle.vertical] veya [SheetLayoutStyle.horizontal]) günceller.
  void setLayoutStyle(SheetLayoutStyle style) {
    if (_layoutStyle == style) return;
    _layoutStyle = style;
    _rebuildPreview();
  }

  /// Öğrenci Numarası kodlama bölümünü açar veya kapatır.
  void setIncludeStudentId(bool enabled) {
    if (_includeStudentId == enabled) return;
    _includeStudentId = enabled;
    _rebuildPreview();
  }

  /// Öğrenci numarası hane sayısını (`4` - `10`) günceller.
  void setStudentIdDigits(int digits) {
    final int clamped = digits.clamp(
      AppConstants.minStudentIdDigits,
      AppConstants.maxStudentIdDigits,
    );
    if (_studentIdDigits == clamped) return;
    _studentIdDigits = clamped;
    _rebuildPreview();
  }

  /// Kitapçık Türü kodlama bölümünü açar veya kapatır.
  void setIncludeBookletType(bool enabled) {
    if (_includeBookletType == enabled) return;
    _includeBookletType = enabled;
    if (_includeBookletType && _bookletOptionCount < 1) {
      _bookletOptionCount = 2;
    }
    _rebuildPreview();
  }

  /// Kitapçık türü seçenek sayısını (`1` ile `4` arası; `0` verilirse kapatır) günceller.
  void setBookletOptionCount(int count) {
    if (count <= 0) {
      setIncludeBookletType(false);
      return;
    }
    final int clamped = count.clamp(1, 4);
    if (_bookletOptionCount == clamped && _includeBookletType) return;
    _includeBookletType = true;
    _bookletOptionCount = clamped;
    _rebuildPreview();
  }

  /// 29 harfli Türkçe Ad - Soyad optik kodlama ızgarasını açar veya kapatır.
  void setIncludeFullNameGrid(bool enabled) {
    if (_includeFullNameGrid == enabled) return;
    _includeFullNameGrid = enabled;
    _rebuildPreview();
  }

  /// Üst bilgi kutusunda `Ad-Soyad` satırını açar veya kapatır.
  void setShowHeaderFullName(bool enabled) {
    if (_showHeaderFullName == enabled) return;
    _showHeaderFullName = enabled;
    _rebuildPreview();
  }

  /// Üst bilgi kutusunda `Sınıf / Şube` satırını açar veya kapatır.
  void setShowHeaderClassSection(bool enabled) {
    if (_showHeaderClassSection == enabled) return;
    _showHeaderClassSection = enabled;
    _rebuildPreview();
  }

  /// Üst bilgi kutusunda `Tarih` satırını açar veya kapatır.
  void setShowHeaderDate(bool enabled) {
    if (_showHeaderDate == enabled) return;
    _showHeaderDate = enabled;
    _rebuildPreview();
  }

  /// Soru sayısını (`10` - `100`) günceller.
  void setQuestionCount(int count) {
    final int clamped = count.clamp(
      AppConstants.designerMinQuestions,
      AppConstants.designerMaxQuestions,
    );
    if (_questionCount == clamped) return;
    _questionCount = clamped;
    _rebuildPreview();
  }

  /// Seçenek aralığını `A-E` (`true`) veya `A-D` (`false`) olarak günceller.
  void setUseFiveChoices(bool fiveChoices) {
    if (_useFiveChoices == fiveChoices) return;
    _useFiveChoices = fiveChoices;
    _rebuildPreview();
  }

  /// Yapılandırılan formu yerel SQLite veritabanına kaydeder.
  ///
  /// Form adı boş bırakılmışsa otomatik ad üretmez ve hata fırlatır.
  Future<OpticalTemplateMap> saveCurrentTemplate() async {
    final String cleanName = _templateName.trim();
    if (cleanName.isEmpty) {
      throw StateError('Lütfen bir form adı girin');
    }

    _setBusy(true);
    try {
      _savedId ??= 'tpl_${DateTime.now().microsecondsSinceEpoch}';
      _createdAt ??= DateTime.now().toUtc();

      final OpticalTemplateMap toSave = _buildTemplate(
        id: _savedId!,
        name: cleanName,
        timestamp: _createdAt,
      );
      await _templateRepository.saveTemplate(toSave);
      _previewTemplate = toSave;
      return toSave;
    } finally {
      _setBusy(false);
    }
  }

  /// Önce şablonu kalıcı veritabanına kaydeder, ardından Tam Sayfa A4 PDF üretir.
  Future<void> saveAndExportA4Pdf() async {
    final OpticalTemplateMap saved = await saveCurrentTemplate();
    _setBusy(true);
    try {
      await _exportService.printOrSaveA4Pdf(saved);
    } finally {
      _setBusy(false);
    }
  }

  /// Önce şablonu kalıcı veritabanına kaydeder, ardından 300 DPI kırpılmış PNG üretir.
  Future<Uint8List> saveAndGenerateCroppedPng() async {
    final OpticalTemplateMap saved = await saveCurrentTemplate();
    _setBusy(true);
    try {
      return await _exportService.generateCroppedPngBytes(saved);
    } finally {
      _setBusy(false);
    }
  }

  void _rebuildPreview() {
    _previewTemplate = _buildTemplate(
      id: _savedId ?? 'preview_draft',
      name: hasValidTemplateName ? _templateName : 'Önizleme Taslağı',
      timestamp: _createdAt,
    );
    notifyListeners();
  }

  OpticalTemplateMap _buildTemplate({
    required String id,
    required String name,
    DateTime? timestamp,
  }) {
    return _generator.execute(
      TemplateGenerationParams(
        id: id,
        name: name,
        layoutStyle: _layoutStyle,
        includeStudentId: _includeStudentId,
        studentIdDigits: _studentIdDigits,
        includeBookletType: _includeBookletType,
        bookletOptionCount: _includeBookletType ? _bookletOptionCount : 0,
        includeFullNameGrid: _includeFullNameGrid,
        fullNameColumns: 12,
        questionCount: _questionCount,
        optionLabels: _useFiveChoices
            ? AppConstants.fiveChoiceLabels
            : AppConstants.fourChoiceLabels,
        showHeaderFullName: _showHeaderFullName,
        showHeaderClassSection: _showHeaderClassSection,
        showHeaderDate: _showHeaderDate,
        exportMode: _includeFullNameGrid
            ? SheetExportMode.fullA4Pdf
            : SheetExportMode.croppedPng,
      ),
      timestamp: timestamp,
    );
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }
}
