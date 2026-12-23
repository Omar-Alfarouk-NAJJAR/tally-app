import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/omr_constants.dart';
import '../../../domain/models/template/optical_template_map.dart';
import 'optical_sheet_pdf_builder.dart';
import 'pdf_font_loader.dart';

/// Tam sayfa A4 PDF ve Word uyumlu 300 DPI yüksek keskinlikli beyaz sessiz bölgeli
/// PNG üretme, yazdırma, galeriye kaydetme ve paylaşma işlemlerini yürüten servis.
class OpticalSheetExportService {
  /// Yeni bir [OpticalSheetExportService.new] oluşturur.
  OpticalSheetExportService({
    PdfFontLoader? fontLoader,
    OpticalSheetPdfBuilder? pdfBuilder,
  }) : _fontLoader = fontLoader ?? PdfFontLoader(),
       _pdfBuilder = pdfBuilder ?? const OpticalSheetPdfBuilder();

  final PdfFontLoader _fontLoader;
  final OpticalSheetPdfBuilder _pdfBuilder;

  /// Verilen [template] için yazdırılabilir Tam A4 PDF baytlarını üretir.
  Future<Uint8List> generateFullA4PdfBytes(OpticalTemplateMap template) async {
    final PdfFontPair fonts = await _fontLoader.loadFonts();
    final pw.Document document = _pdfBuilder.buildFullA4Document(
      template: template,
      fonts: fonts,
    );
    return document.save();
  }

  /// Verilen [template] için 300 DPI çözünürlüğünde, çevresinde beyaz boşluk
  /// bırakılmış keskin PNG baytlarını üretir.
  Future<Uint8List> generateCroppedPngBytes(
    OpticalTemplateMap template, {
    double dpi = OmrConstants.exportPngDpi,
  }) async {
    final PdfFontPair fonts = await _fontLoader.loadFonts();
    final pw.Document croppedDoc = _pdfBuilder.buildCroppedQuietZoneDocument(
      template: template,
      fonts: fonts,
    );
    final Uint8List pdfBytes = await croppedDoc.save();

    final PdfRaster firstPage = await Printing.raster(
      pdfBytes,
      pages: const <int>[0],
      dpi: dpi,
    ).first;
    return firstPage.toPng();
  }

  /// Sistem yazdırma / PDF olarak kaydetme önizlemesini açar.
  Future<void> printOrSaveA4Pdf(OpticalTemplateMap template) async {
    final Uint8List pdfBytes = await generateFullA4PdfBytes(template);
    final String safeName = _sanitizeFileName(template.name);
    final PdfPageFormat format =
        template.layoutStyle == SheetLayoutStyle.horizontal
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;
    await Printing.layoutPdf(
      name: '$safeName.pdf',
      format: format,
      onLayout: (PdfPageFormat _) async => pdfBytes,
    );
  }

  /// Üretilen Tam A4 PDF belgesini sistem paylaşım menüsüyle paylaşır.
  Future<void> shareA4Pdf(OpticalTemplateMap template) async {
    final Uint8List pdfBytes = await generateFullA4PdfBytes(template);
    final String safeName = _sanitizeFileName(template.name);
    await Printing.sharePdf(bytes: pdfBytes, filename: '$safeName.pdf');
  }

  /// Yüksek çözünürlüklü PNG optik form görselini cihazın Galeri uygulamasına kaydeder.
  Future<void> savePngToGallery({
    required Uint8List pngBytes,
    required String templateName,
  }) async {
    final String safeName = _sanitizeFileName(templateName);
    await Gal.putImageBytes(pngBytes, album: 'Tally', name: safeName);
  }

  /// PNG optik form görselini sistem paylaşım penceresiyle diğer uygulamalara aktarır.
  Future<void> sharePng({
    required Uint8List pngBytes,
    required String templateName,
  }) async {
    final String safeName = _sanitizeFileName(templateName);
    final Directory tempDir = await getTemporaryDirectory();
    final File file = File('${tempDir.path}/$safeName.png');
    await file.writeAsBytes(pngBytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'image/png')],
        subject: templateName,
      ),
    );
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
    return normalized.isEmpty ? 'optik_form' : normalized;
  }
}
