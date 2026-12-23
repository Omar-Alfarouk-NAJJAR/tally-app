import 'package:flutter/foundation.dart';

import '../../../../core/utils/turkish_string_utils.dart';
import '../../../../data/services/export/exam_excel_export_service.dart';
import '../../../../domain/models/exam/exam.dart';
import '../../../../domain/models/exam/student_exam_result.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';

/// Tek bir sınavın sınıf istatistiklerini, Türkçe duyarlı aranabilir öğrenci
/// listesini ve Excel (cihaza indirme + paylaşma) işlemlerini yöneten ViewModel.
class ExamDetailViewModel extends ChangeNotifier {
  /// Yeni bir [ExamDetailViewModel.new] oluşturur.
  ExamDetailViewModel({
    required this.examId,
    required ExamRepository examRepository,
    required TemplateRepository templateRepository,
    ExamExcelExportService excelService = const ExamExcelExportService(),
  }) : _examRepository = examRepository, // ignore: prefer_initializing_formals
       _templateRepository = templateRepository, // ignore: prefer_initializing_formals
       _excelService = excelService { // ignore: prefer_initializing_formals
    _examRepository.addListener(load);
    load();
  }

  /// Görüntülenen sınavın kimliği.
  final String examId;

  final ExamRepository _examRepository;
  final TemplateRepository _templateRepository;
  final ExamExcelExportService _excelService;

  Exam? _exam;
  OpticalTemplateMap? _template;
  List<StudentExamResult> _results = <StudentExamResult>[];
  String _query = '';
  bool _isLoading = true;
  bool _isExporting = false;
  bool _disposed = false;

  /// Güncel sınav verisi (silinmişse `null`).
  Exam? get exam => _exam;

  /// Sınavın bağlı olduğu optik form (silinmişse `null`).
  OpticalTemplateMap? get template => _template;

  /// Veriler yüklenirken `true` döner.
  bool get isLoading => _isLoading;

  /// Excel dosyası hazırlanırken `true` döner.
  bool get isExporting => _isExporting;

  /// Türkçe karakter duyarlı arama metnine göre süzülmüş öğrenci sonuçları.
  List<StudentExamResult> get filteredResults {
    final String q = TurkishStringUtils.toLowerCaseTr(_query.trim());
    if (q.isEmpty) return _results;
    return _results
        .where(
          (StudentExamResult r) =>
              TurkishStringUtils.toLowerCaseTr(r.studentNumber).contains(q) ||
              TurkishStringUtils.toLowerCaseTr(r.studentName).contains(q),
        )
        .toList(growable: false);
  }

  /// Tüm sonuçlardan hesaplanan sınıf özeti.
  ExamSummaryStats get stats => ExamSummaryStats.fromResults(_results);

  /// Okunan toplam öğrenci kağıdı sayısı.
  int get totalResultCount => _results.length;

  /// Sınav ve sonuç verilerini depodan yeniden yükler.
  Future<void> load() async {
    final Exam? exam = await _examRepository.getExamById(examId);
    OpticalTemplateMap? tpl;
    List<StudentExamResult> results = <StudentExamResult>[];
    if (exam != null) {
      tpl = await _templateRepository.getTemplateById(exam.templateId);
      results = await _examRepository.getResultsForExam(examId);
    }
    if (_disposed) return;
    _exam = exam;
    _template = tpl;
    _results = results;
    _isLoading = false;
    notifyListeners();
  }

  /// Öğrenci arama metnini günceller.
  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  /// Seçilen öğrenci sonucunu siler.
  Future<void> deleteResult(String resultId) =>
      _examRepository.deleteStudentResult(resultId);

  /// Sınavı ve tüm öğrenci sonuçlarını siler.
  Future<void> deleteExam() => _examRepository.deleteExam(examId);

  /// Sonuçları doğrudan cihazın İndirilenler / Belgeler klasörüne `.xlsx` olarak kaydeder
  /// ve kaydedilen dosya yolunu döndürür.
  Future<String> downloadExcelToDevice() async {
    final Exam? current = _exam;
    if (current == null) {
      throw StateError('Sınav bulunamadı.');
    }
    _isExporting = true;
    notifyListeners();
    try {
      return await _excelService.saveExcelToDevice(
        exam: current,
        results: _results,
      );
    } finally {
      _isExporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Sonuçları `.xlsx` dosyasına dönüştürüp sistem paylaşım menüsünü açar.
  Future<void> shareExcel() async {
    final Exam? current = _exam;
    if (current == null) return;
    _isExporting = true;
    notifyListeners();
    try {
      await _excelService.exportAndShareExcel(
        exam: current,
        results: _results,
      );
    } finally {
      _isExporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _examRepository.removeListener(load);
    super.dispose();
  }
}
