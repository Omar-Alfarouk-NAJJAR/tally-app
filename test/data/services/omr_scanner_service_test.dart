import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/data/services/omr/omr_scanner_service.dart';
import 'package:tally/domain/models/scan/bubble_read_status.dart';
import 'package:tally/domain/models/scan/scan_result.dart';
import 'package:tally/domain/models/template/bubble_coordinate.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';

/// 300 DPI yüksek çözünürlüklü optik formu (8-bit kod olmadan, alt satırda güvenli
/// sessiz bölgeli "Tally" filigranı ve isteğe bağlı üst bilgi kutusuyla) sentetik çizer.
Uint8List _renderHighDpiOpticalSheetPng({
  required OpticalTemplateMap template,
  String? studentId,
  String? bookletChoice,
  String? fullName,
  required Map<int, List<String>> markedByQuestion,
  bool applyCameraTilt = true,
}) {
  final bool isHoriz = template.layoutStyle == SheetLayoutStyle.horizontal;
  final int canvasW = isHoriz ? 2400 : 1900;
  final int canvasH = isHoriz ? 1950 : 2650;

  final cv.Mat sheet = cv.Mat.ones(canvasH, canvasW, cv.MatType.CV_8UC3);
  final cv.Scalar paperWhite = cv.Scalar.fromRgb(252, 252, 252);
  final cv.Scalar pureBlack = cv.Scalar.fromRgb(12, 12, 12);
  final cv.Scalar ringGray = cv.Scalar.fromRgb(71, 85, 105);
  final cv.Scalar innerLetterGray = cv.Scalar.fromRgb(135, 145, 158);
  final cv.Scalar watermarkGray = cv.Scalar.fromRgb(173, 181, 194);
  final cv.Scalar paintBlack = cv.Scalar.fromRgb(10, 10, 10);
  final cv.Scalar pencilMedium = cv.Scalar.fromRgb(75, 80, 88);

  sheet.setTo(paperWhite);

  final double frameW = canvasW * 0.76;
  final double frameH = frameW / template.aspectRatio;
  final double originX = (canvasW - frameW) / 2.0;
  final double originY = 230.0;
  final int markerHalf =
      ((frameW * template.fiducialMarkers.markerSizeRatio) / 2.0).round();
  final int markerSize = markerHalf * 2;

  // Üst bilgi kutusu açıksa üst referans karelerinin üzerinde sessiz bölge dışında çizilir
  if (template.hasAnyHeaderField) {
    final cv.Rect headerBox = cv.Rect(
      (originX - markerHalf).round(),
      70,
      (frameW + markerSize).round(),
      80,
    );
    cv.rectangle(sheet, headerBox, ringGray, thickness: 2);
    headerBox.dispose();
  }

  // 1. Dört köşe siyah hizalama kareleri
  final List<(double, double)> corners = <(double, double)>[
    (originX, originY),
    (originX + frameW, originY),
    (originX + frameW, originY + frameH),
    (originX, originY + frameH),
  ];
  for (final (double cx, double cy) in corners) {
    final cv.Rect rect = cv.Rect(
      cx.round() - markerHalf,
      cy.round() - markerHalf,
      markerSize,
      markerSize,
    );
    cv.rectangle(sheet, rect, pureBlack, thickness: -1);
    rect.dispose();
  }

  // 2. Alt satır kalın tam siyah (#000000) "Tally" marka yazısı (alt sol kareden 1.65x sessiz bölge uzakta)
  final cv.Point wmPos = cv.Point(
    (originX + markerHalf + (markerSize * 1.65)).round(),
    (originY + frameH + (markerHalf * 0.40)).round(),
  );
  cv.putText(
    sheet,
    'Tally',
    wmPos,
    cv.FONT_HERSHEY_SIMPLEX,
    1.35,
    pureBlack,
    thickness: 3,
  );
  wmPos.dispose();

  void drawBubble(
    BubbleCoordinate b, {
    required bool filled,
    bool usePaintSolid = false,
  }) {
    final int bx = (originX + (b.centerX * frameW)).round();
    final int by = (originY + (b.centerY * frameH)).round();
    final int r = (b.radiusX * frameW).round();
    final cv.Point center = cv.Point(bx, by);

    cv.circle(sheet, center, r, ringGray, thickness: 2);
    final cv.Point letterP1 = cv.Point(bx - math.max(1, r ~/ 4), by);
    final cv.Point letterP2 = cv.Point(bx + math.max(1, r ~/ 4), by);
    cv.line(sheet, letterP1, letterP2, innerLetterGray, thickness: 1);
    letterP1.dispose();
    letterP2.dispose();

    if (filled) {
      cv.circle(
        sheet,
        center,
        math.max(3, (r * 0.86).round()),
        usePaintSolid ? paintBlack : pencilMedium,
        thickness: -1,
      );
    }
    center.dispose();
  }

  // 3. İsteğe bağlı Öğrenci Numarası
  if (template.studentIdSection != null && studentId != null) {
    for (int c = 0; c < template.studentIdSection!.columns.length; c++) {
      final String target = studentId[c];
      for (final BubbleCoordinate b
          in template.studentIdSection!.columns[c].bubbles) {
        drawBubble(b, filled: b.label == target, usePaintSolid: true);
      }
    }
  }

  // 4. İsteğe bağlı Kitapçık Türü
  if (template.bookletTypeSection != null) {
    for (final BubbleCoordinate b in template.bookletTypeSection!.bubbles) {
      drawBubble(b, filled: b.label == bookletChoice);
    }
  }

  // 5. İsteğe bağlı Türkçe Ad - Soyad
  if (template.fullNameSection != null && fullName != null) {
    final List<String> chars = fullName.split('');
    for (int c = 0; c < template.fullNameSection!.columns.length; c++) {
      final String? ch = (c < chars.length && chars[c] != ' ')
          ? chars[c]
          : null;
      for (final BubbleCoordinate b
          in template.fullNameSection!.columns[c].bubbles) {
        drawBubble(b, filled: b.label == ch);
      }
    }
  }

  // 6. Sorular (Cevaplar)
  for (final qRow in template.questionsSection.questions) {
    final List<String> targets =
        markedByQuestion[qRow.questionNumber] ?? const <String>[];
    final bool usePaint = qRow.questionNumber.isEven;
    for (final BubbleCoordinate b in qRow.options) {
      drawBubble(
        b,
        filled: targets.contains(b.label),
        usePaintSolid: usePaint,
      );
    }
  }

  cv.Mat finalMat = sheet;
  if (applyCameraTilt) {
    final cv.VecPoint2f srcQuad = cv.VecPoint2f.fromList(<cv.Point2f>[
      cv.Point2f(0, 0),
      cv.Point2f(canvasW.toDouble(), 0),
      cv.Point2f(canvasW.toDouble(), canvasH.toDouble()),
      cv.Point2f(0, canvasH.toDouble()),
    ]);
    final cv.VecPoint2f dstQuad = cv.VecPoint2f.fromList(<cv.Point2f>[
      cv.Point2f(48, 36),
      cv.Point2f(canvasW - 35.0, 68),
      cv.Point2f(canvasW - 60.0, canvasH - 42.0),
      cv.Point2f(22, canvasH - 25.0),
    ]);
    final cv.Mat tiltM = cv.getPerspectiveTransform2f(srcQuad, dstQuad);
    finalMat = cv.warpPerspective(
      sheet,
      tiltM,
      (canvasW, canvasH),
      borderValue: paperWhite,
    );
    tiltM.dispose();
    dstQuad.dispose();
    srcQuad.dispose();
  }

  final (bool ok, Uint8List pngBytes) = cv.imencode('.png', finalMat);
  assert(ok);

  if (applyCameraTilt) {
    finalMat.dispose();
  }
  pencilMedium.dispose();
  paintBlack.dispose();
  watermarkGray.dispose();
  innerLetterGray.dispose();
  ringGray.dispose();
  pureBlack.dispose();
  paperWhite.dispose();
  sheet.dispose();

  return pngBytes;
}

void main() {
  group('4 Köşe Fiducial Tabanlı Modüler OMR Okuma ve Filigran Güvenliği Testleri', () {
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();
    const OmrScannerService scanner = OmrScannerService();

    test(
      'Tam kimlikli dikey form ile Öğrenci No ve Kitapçık kapalı (tam genişleyen Cevaplar) '
      'formları "Tally" filigranı varken %100 doğrulukla okur',
      () {
        // 1. İkisi de KAPALI (Cevaplar tam alanı doldurur + Üst bilgi açık)
        final OpticalTemplateMap answersOnlyTpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_answers_only',
            name: '20 Soruluk Sade Cevap Kağıdı',
            includeStudentId: false,
            includeBookletType: false,
            showHeaderFullName: true,
            showHeaderClassSection: true,
            showHeaderDate: true,
            questionCount: 20,
            optionLabels: AppConstants.fourChoiceLabels,
          ),
        );

        final Map<int, List<String>> expected20 = <int, List<String>>{
          for (int q = 1; q <= 20; q++)
            q: q == 7
                ? const <String>[]
                : (q == 14
                      ? const <String>['A', 'C']
                      : <String>[AppConstants.fourChoiceLabels[(q - 1) % 4]]),
        };

        final Uint8List cleanPng = _renderHighDpiOpticalSheetPng(
          template: answersOnlyTpl,
          markedByQuestion: expected20,
        );

        final ScanResult cleanResult = scanner.scanImageBytes(
          imageBytes: cleanPng,
          template: answersOnlyTpl,
        );

        expect(cleanResult.studentId, isEmpty);
        expect(cleanResult.hasStudentIdWarning, isFalse);
        expect(cleanResult.bookletType, isNull);
        expect(cleanResult.answeredCount, equals(18));
        expect(cleanResult.blankCount, equals(1));
        expect(cleanResult.multipleCount, equals(1));

        // 2. Dikey Tam Form (40 Soru + Türkçe Ad-Soyad + 8 Hane Öğrenci No + 4 Kitapçık)
        final OpticalTemplateMap fullTpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_full_40',
            name: '40 Soruluk Genel Sınav',
            layoutStyle: SheetLayoutStyle.vertical,
            includeStudentId: true,
            studentIdDigits: 8,
            includeBookletType: true,
            bookletOptionCount: 4,
            includeFullNameGrid: true,
            fullNameColumns: 11,
            questionCount: 40,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
        );

        final Map<int, List<String>> vertAnswers = <int, List<String>>{
          for (int q = 1; q <= 40; q++)
            q: <String>[AppConstants.fiveChoiceLabels[(q * 3) % 5]],
        };

        final Uint8List vertPng = _renderHighDpiOpticalSheetPng(
          template: fullTpl,
          studentId: '20261084',
          bookletChoice: 'D',
          fullName: 'ÖZGÜR ŞEN',
          markedByQuestion: vertAnswers,
        );

        final ScanResult vertResult = scanner.scanImageBytes(
          imageBytes: vertPng,
          template: fullTpl,
        );

        expect(vertResult.studentId, equals('20261084'));
        expect(vertResult.bookletType, equals('D'));
        expect(vertResult.fullName, equals('ÖZGÜR ŞEN'));
        expect(vertResult.answeredCount, equals(40));
        for (int q = 1; q <= 40; q++) {
          expect(
            vertResult.answers[q - 1].selectedOption,
            equals(AppConstants.fiveChoiceLabels[(q * 3) % 5]),
          );
        }
        expect(
          vertResult.answers[0].status,
          equals(BubbleGroupStatus.marked),
        );
      },
    );

    test(
      'Aktif Sınav modunda doğru şıklar yeşil, yanlış ve çift işaretlemeler kırmızı; '
      'Sınavsız Test modunda ise okunan şıklar nötr mavi halkayla çizilir',
      () {
        final OpticalTemplateMap tpl = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_overlay_colors',
            name: '10 Soruluk Renk Katmanı Testi',
            includeStudentId: false,
            includeBookletType: false,
            questionCount: 10,
            optionLabels: AppConstants.fourChoiceLabels,
          ),
        );

        // Soru 1: A (Doğru), Soru 2: C (Yanlış - anahtar A), Soru 3: Boş, Soru 4: A+B (Çift)
        final Uint8List sheetPng = _renderHighDpiOpticalSheetPng(
          template: tpl,
          applyCameraTilt: false,
          markedByQuestion: <int, List<String>>{
            1: const <String>['A'],
            2: const <String>['C'],
            3: const <String>[],
            4: const <String>['A', 'B'],
          },
        );

        final Map<String, Map<int, String>> answerKeys =
            <String, Map<int, String>>{
              'DEFAULT': <int, String>{
                for (int q = 1; q <= 10; q++) q: 'A',
              },
            };

        final ScanResult examScan = scanner.scanImageBytes(
          imageBytes: sheetPng,
          template: tpl,
          answerKeys: answerKeys,
        );
        final ScanResult testScan = scanner.scanImageBytes(
          imageBytes: sheetPng,
          template: tpl,
        );

        final cv.Mat examMat = cv.imdecode(
          examScan.debugOverlayPngBytes,
          cv.IMREAD_COLOR,
        );
        final cv.Mat testMat = cv.imdecode(
          testScan.debugOverlayPngBytes,
          cv.IMREAD_COLOR,
        );

        try {
          const double margin = OmrScannerService.warpMargin;
          const double innerW = OmrScannerService.warpWidth - (margin * 2);
          const double innerH = OmrScannerService.warpHeight - (margin * 2);

          // Verilen baloncuğun halka çevresindeki en baskın (R, G, B) pikselini örnekler.
          (int r, int g, int b) sampleRingColor(
            cv.Mat mat,
            BubbleCoordinate bubble,
          ) {
            final int cx = (margin + (bubble.centerX * innerW)).round();
            final int cy = (margin + (bubble.centerY * innerH)).round();
            final int rx = math.max(4, (bubble.radiusX * innerW).round()) + 2;

            int bestChroma = -1;
            (int, int, int) bestRgb = (0, 0, 0);
            for (int dx = rx - 2; dx <= rx + 2; dx++) {
              final cv.Vec3b px = mat.at<cv.Vec3b>(cy, cx + dx);
              final int blue = px.val1;
              final int green = px.val2;
              final int red = px.val3;
              final int maxC = math.max(red, math.max(green, blue));
              final int minC = math.min(red, math.min(green, blue));
              final int chroma = maxC - minC;
              if (chroma > bestChroma) {
                bestChroma = chroma;
                bestRgb = (red, green, blue);
              }
            }
            return bestRgb;
          }

          final BubbleCoordinate q1OptA =
              tpl.questionsSection.questions[0].options[0];
          final BubbleCoordinate q2OptC =
              tpl.questionsSection.questions[1].options[2];
          final BubbleCoordinate q3OptA =
              tpl.questionsSection.questions[2].options[0];
          final BubbleCoordinate q4OptB =
              tpl.questionsSection.questions[3].options[1];

          // 1. Aktif Sınav Modu:
          // - Soru 1 (Doğru 'A') -> Yeşil baskın (G > R + 60)
          final (int r1, int g1, _) = sampleRingColor(examMat, q1OptA);
          expect(g1, greaterThan(r1 + 60));

          // - Soru 2 (Yanlış 'C') -> Kırmızı baskın (R > G + 80), yeşil değil!
          final (int r2, int g2, _) = sampleRingColor(examMat, q2OptC);
          expect(r2, greaterThan(g2 + 80));

          // - Soru 3 (Boş) -> Renkli vurgu halkası çizilmez (nötr gri/beyaz: |R - G| < 25)
          final (int r3, int g3, int b3) = sampleRingColor(examMat, q3OptA);
          expect((r3 - g3).abs(), lessThan(25));
          expect((g3 - b3).abs(), lessThan(25));

          // - Soru 4 (Çift işaretleme) -> Kırmızı baskın (R > G + 80)
          final (int r4, int g4, _) = sampleRingColor(examMat, q4OptB);
          expect(r4, greaterThan(g4 + 80));

          // 2. Sınavsız Test Modu:
          // - Hem Soru 1 ('A') hem Soru 2 ('C') nötr Mavi/Turkuaz (B > R + 80)
          final (int tr1, _, int tb1) = sampleRingColor(testMat, q1OptA);
          final (int tr2, _, int tb2) = sampleRingColor(testMat, q2OptC);
          expect(tb1, greaterThan(tr1 + 80));
          expect(tb2, greaterThan(tr2 + 80));
        } finally {
          testMat.dispose();
          examMat.dispose();
        }
      },
    );
  });
}
