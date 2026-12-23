import 'dart:io';
import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../domain/models/exam/exam.dart';
import '../../../domain/models/exam/student_exam_result.dart';

/// Sınav sonuçlarını tamamen çevrimdışı olarak düzenli bir Türkçe `.xlsx`
/// Excel çalışma kitabına dönüştüren, doğrudan cihaza indiren ve paylaşan servis.
class ExamExcelExportService {
  /// Yeni bir [ExamExcelExportService.new] oluşturur.
  const ExamExcelExportService();

  /// Standart Türkçe Excel sonuç tablosu sütun başlıkları.
  static const List<String> columnHeaders = <String>[
    'Öğrenci No',
    'Ad - Soyad',
    'Kitapçık',
    'Doğru',
    'Yanlış',
    'Boş',
    'Net',
    'Puan',
  ];

  /// Verilen [exam] ve [results] listesi için `.xlsx` dosya baytlarını üretir.
  Uint8List generateExcelBytes({
    required Exam exam,
    required List<StudentExamResult> results,
  }) {
    final Excel workbook = Excel.createExcel();
    const String targetSheetName = 'Sonuçlar';
    final String defaultSheet = workbook.getDefaultSheet() ?? 'Sheet1';
    if (defaultSheet != targetSheetName) {
      workbook.rename(defaultSheet, targetSheetName);
    }
    workbook.setDefaultSheet(targetSheetName);

    final Sheet sheet = workbook[targetSheetName];

    final CellStyle headerStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
    );

    for (int col = 0; col < columnHeaders.length; col++) {
      final CellIndex idx = CellIndex.indexByColumnRow(
        columnIndex: col,
        rowIndex: 0,
      );
      sheet.updateCell(
        idx,
        TextCellValue(columnHeaders[col]),
        cellStyle: headerStyle,
      );
    }

    final List<StudentExamResult> sorted = List<StudentExamResult>.of(results)
      ..sort(
        (StudentExamResult a, StudentExamResult b) =>
            b.finalScore.compareTo(a.finalScore),
      );

    for (int i = 0; i < sorted.length; i++) {
      final StudentExamResult r = sorted[i];
      final int rowIdx = i + 1;

      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx),
        TextCellValue(r.studentNumber),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx),
        TextCellValue(r.studentName.isEmpty ? '-' : r.studentName),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx),
        TextCellValue(r.bookletType),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx),
        IntCellValue(r.correctCount),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIdx),
        IntCellValue(r.wrongCount),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx),
        IntCellValue(r.blankCount),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx),
        DoubleCellValue(r.netScore),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx),
        DoubleCellValue(r.finalScore),
      );
    }

    final List<int>? encoded = workbook.encode();
    if (encoded == null || encoded.isEmpty) {
      throw StateError('Excel çalışma kitabı bayt dizisine dönüştürülemedi.');
    }
    return Uint8List.fromList(encoded);
  }

  /// `.xlsx` dosyasını doğrudan cihazın İndirilenler / Belgeler klasörüne kaydeder
  /// ve kaydedilen tam dosya yolunu döndürür.
  Future<String> saveExcelToDevice({
    required Exam exam,
    required List<StudentExamResult> results,
    Directory? overrideDirectory,
  }) async {
    final Uint8List bytes = generateExcelBytes(exam: exam, results: results);
    final String baseName = '${_sanitizeFileName(exam.title)}_sonuclar';

    if (overrideDirectory != null) {
      await overrideDirectory.create(recursive: true);
      final File target = _resolveUniqueFile(overrideDirectory, baseName);
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    }

    final List<Directory> candidateDirs = await _resolveDownloadDirectories();
    Object? lastError;

    for (final Directory dir in candidateDirs) {
      try {
        await dir.create(recursive: true);
        final File target = _resolveUniqueFile(dir, baseName);
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      } catch (e) {
        lastError = e;
      }
    }

    throw StateError('Excel dosyası cihaza kaydedilemedi: $lastError');
  }

  /// `.xlsx` dosyasını geçici dizine yazar ve sistem paylaşım menüsünü açar.
  Future<void> exportAndShareExcel({
    required Exam exam,
    required List<StudentExamResult> results,
  }) async {
    final Uint8List bytes = generateExcelBytes(exam: exam, results: results);
    final Directory tempDir = await getTemporaryDirectory();
    final String fileName = '${_sanitizeFileName(exam.title)}_sonuclar.xlsx';
    final String filePath = p.join(tempDir.path, fileName);

    final File outFile = File(filePath);
    await outFile.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile(
            filePath,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: '${exam.title} - Sınav Sonuçları',
      ),
    );
  }

  Future<List<Directory>> _resolveDownloadDirectories() async {
    final List<Directory> dirs = <Directory>[];

    // Android cihazlarda kullanıcının Dosyalar -> İndirilenler klasörüne doğrudan erişebilmesi için
    // genel Download dizini ilk sırada denenir.
    if (Platform.isAndroid) {
      dirs.add(Directory('/storage/emulated/0/Download'));
      dirs.add(Directory('/sdcard/Download'));
    }

    try {
      final Directory? downloads = await getDownloadsDirectory();
      if (downloads != null) {
        dirs.add(downloads);
      }
    } catch (_) {
      // Desteklenmeyen platformlarda sonraki dizine geçilir.
    }

    if (Platform.isAndroid) {
      try {
        final Directory? ext = await getExternalStorageDirectory();
        if (ext != null) {
          dirs.add(ext);
        }
      } catch (_) {}
    }

    final Directory docs = await getApplicationDocumentsDirectory();
    dirs.add(docs);
    return dirs;
  }

  File _resolveUniqueFile(Directory dir, String baseName) {
    File candidate = File(p.join(dir.path, '$baseName.xlsx'));
    if (!candidate.existsSync()) {
      return candidate;
    }
    final int stamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return File(p.join(dir.path, '${baseName}_$stamp.xlsx'));
  }

  String _sanitizeFileName(String raw) {
    final String normalized = raw
        .trim()
        .replaceAll('ç', 'c')
        .replaceAll('Ç', 'C')
        .replaceAll('ğ', 'g')
        .replaceAll('Ğ', 'G')
        .replaceAll('ı', 'i')
        .replaceAll('İ', 'I')
        .replaceAll('ö', 'o')
        .replaceAll('Ö', 'O')
        .replaceAll('ş', 's')
        .replaceAll('Ş', 'S')
        .replaceAll('ü', 'u')
        .replaceAll('Ü', 'U')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    return normalized.isEmpty ? 'sinav' : normalized;
  }
}
