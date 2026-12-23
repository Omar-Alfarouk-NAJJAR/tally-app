import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/core/constants/omr_constants.dart';
import 'package:tally/data/services/export/optical_sheet_export_service.dart';
import 'package:tally/data/services/export/optical_sheet_pdf_builder.dart';
import 'package:tally/data/services/export/pdf_font_loader.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Birleşik Modüler Üst Bilgili ve Tally Filigranlı PDF/PNG Üretim Testleri', () {
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();
    final OpticalSheetExportService exportService = OpticalSheetExportService();

    test(
      'Varsayılan PNG dışa aktarım çözünürlüğü 300 DPI olarak yapılandırılmıştır',
      () {
        expect(OmrConstants.exportPngDpi, equals(300.0));
      },
    );

    test(
      'Üst bilgi anahtarları kapalıyken ve açıkken hem Tam A4 hem Kırpılmış belgeler sorunsuz üretilir',
      () async {
        final PdfFontPair fonts = await PdfFontLoader().loadFonts();

        for (final bool withHeaders in <bool>[false, true]) {
          final OpticalTemplateMap template = generator.execute(
            TemplateGenerationParams(
              id: 'pdf_mod_$withHeaders',
              name: 'Türkçe Sınavı ($withHeaders)',
              includeStudentId: !withHeaders,
              includeBookletType: withHeaders,
              bookletOptionCount: 2,
              showHeaderFullName: withHeaders,
              showHeaderClassSection: withHeaders,
              showHeaderDate: withHeaders,
              questionCount: 25,
              optionLabels: AppConstants.fiveChoiceLabels,
            ),
          );

          final Uint8List a4Bytes = await exportService.generateFullA4PdfBytes(
            template,
          );
          expect(a4Bytes.length, greaterThan(2000));
          expect(ascii.decode(a4Bytes.sublist(0, 5)), equals('%PDF-'));

          final Uint8List croppedPdfBytes = await const OpticalSheetPdfBuilder()
              .buildCroppedQuietZoneDocument(template: template, fonts: fonts)
              .save();
          expect(croppedPdfBytes.length, greaterThan(2000));
          expect(ascii.decode(croppedPdfBytes.sublist(0, 5)), equals('%PDF-'));
        }
      },
    );
  });
}
