import 'dart:io';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../../domain/models/scan/scan_result.dart';
import '../../../domain/models/template/optical_template_map.dart';
import 'bubble_grid_reader.dart';
import 'fiducial_detector.dart';
import 'omr_exception.dart';

/// `opencv_dart` kullanarak cihaz üzerinde çevrimdışı çalışan, yalnızca 4 köşe
/// siyah referans işaretleyicisini (fiducial markers) temel alarak perspektif
/// düzeltmesi yapan ve aktif sınavın optik şablonuna göre okuyan OMR servisi.
class OmrScannerService {
  /// Yeni bir [OmrScannerService.new] oluşturur.
  const OmrScannerService({
    FiducialDetector fiducialDetector = const FiducialDetector(),
    BubbleGridReader bubbleGridReader = const BubbleGridReader(),
  }) : _fiducialDetector = fiducialDetector, // ignore: prefer_initializing_formals
       _bubbleGridReader = bubbleGridReader; // ignore: prefer_initializing_formals

  /// Perspektif düzeltmesi sonrası standart hedef genişlik (piksel).
  static const int warpWidth = 1000;

  /// Perspektif düzeltmesi sonrası standart hedef yükseklik (piksel).
  static const int warpHeight = 1400;

  /// Köşe karelerinin doğrulama görselinde tam görünmesi için bırakılan iç kenar payı.
  static const double warpMargin = 50.0;

  final FiducialDetector _fiducialDetector;
  final BubbleGridReader _bubbleGridReader;

  /// Dosya yolundaki ([imagePath]) optik form fotoğrafını verilen [template] ile okur.
  Future<ScanResult> scanImageFile({
    required String imagePath,
    required OpticalTemplateMap template,
    Map<String, Map<int, String>>? answerKeys,
  }) async {
    final File file = File(imagePath);
    if (!await file.exists()) {
      throw const OmrScanException('Seçilen görüntü dosyasına ulaşılamadı.');
    }
    final Uint8List bytes = await file.readAsBytes();
    return scanImageBytes(
      imageBytes: bytes,
      template: template,
      answerKeys: answerKeys,
    );
  }

  /// Bellekteki görüntü baytlarını ([imageBytes]) verilen [template] koordinatlarıyla çözümler.
  ///
  /// [answerKeys] sağlandığında (Aktif Sınav Modu), görsel katmandaki soru
  /// halkaları doğru cevaplarda yeşil, yanlış ve çift işaretlemelerde kırmızı
  /// çizilir; `null` olduğunda (Sınavsız Test Modu) nötr mavi/turkuaz çizilir.
  ScanResult scanImageBytes({
    required Uint8List imageBytes,
    required OpticalTemplateMap template,
    Map<String, Map<int, String>>? answerKeys,
  }) {
    if (imageBytes.isEmpty) {
      throw const OmrScanException('Boş görüntü verisi okunamadı.');
    }

    final cv.Mat sourceColor = cv.imdecode(imageBytes, cv.IMREAD_COLOR);
    if (sourceColor.isEmpty) {
      sourceColor.dispose();
      throw const OmrScanException(
        'Görsel biçimi desteklenmiyor. Lütfen standart bir fotoğraf seçin.',
      );
    }

    final cv.Mat sourceGray = cv.cvtColor(sourceColor, cv.COLOR_BGR2GRAY);

    try {
      final DetectedFiducialCorners corners = _fiducialDetector.detectCorners(
        gray: sourceGray,
        expectedAspectRatio: template.aspectRatio,
      );

      final double innerW = warpWidth - (warpMargin * 2);
      final double innerH = warpHeight - (warpMargin * 2);

      final cv.VecPoint2f srcPts = cv.VecPoint2f.fromList(<cv.Point2f>[
        cv.Point2f(corners.topLeft.$1, corners.topLeft.$2),
        cv.Point2f(corners.topRight.$1, corners.topRight.$2),
        cv.Point2f(corners.bottomRight.$1, corners.bottomRight.$2),
        cv.Point2f(corners.bottomLeft.$1, corners.bottomLeft.$2),
      ]);

      final cv.VecPoint2f dstPts = cv.VecPoint2f.fromList(<cv.Point2f>[
        cv.Point2f(warpMargin, warpMargin),
        cv.Point2f(warpWidth - warpMargin, warpMargin),
        cv.Point2f(warpWidth - warpMargin, warpHeight - warpMargin),
        cv.Point2f(warpMargin, warpHeight - warpMargin),
      ]);

      final cv.Mat homography = cv.getPerspectiveTransform2f(srcPts, dstPts);
      srcPts.dispose();
      dstPts.dispose();

      final cv.Mat warpedColor = cv.warpPerspective(
        sourceColor,
        homography,
        (warpWidth, warpHeight),
      );
      final cv.Mat warpedGray = cv.warpPerspective(
        sourceGray,
        homography,
        (warpWidth, warpHeight),
      );
      homography.dispose();

      try {
        final ParsedBubbleGridData parsed = _bubbleGridReader.readAllSections(
          warpedGray: warpedGray,
          template: template,
          warpMargin: warpMargin,
          innerWidth: innerW,
          innerHeight: innerH,
          answerKeys: answerKeys,
        );

        _drawDebugOverlay(
          canvas: warpedColor,
          marks: parsed.overlayMarks,
        );

        final (bool encoded, Uint8List overlayPng) = cv.imencode(
          '.png',
          warpedColor,
        );
        if (!encoded) {
          throw const OmrScanException(
            'Sonuç önizleme görseli oluşturulamadı.',
          );
        }

        return ScanResult(
          templateId: template.id,
          templateName: template.name,
          studentId: parsed.studentId,
          hasStudentIdWarning: parsed.hasStudentIdWarning,
          bookletType: parsed.bookletType,
          bookletStatus: parsed.bookletStatus,
          fullName: parsed.fullName,
          answers: parsed.answers,
          debugOverlayPngBytes: Uint8List.fromList(overlayPng),
          scannedAt: DateTime.now(),
        );
      } finally {
        warpedGray.dispose();
        warpedColor.dispose();
      }
    } finally {
      sourceGray.dispose();
      sourceColor.dispose();
    }
  }

  void _drawDebugOverlay({
    required cv.Mat canvas,
    required List<BubbleOverlayMark> marks,
  }) {
    final cv.Scalar emerald = cv.Scalar.fromRgb(16, 185, 129);
    final cv.Scalar crimson = cv.Scalar.fromRgb(220, 38, 38);
    final cv.Scalar amber = cv.Scalar.fromRgb(217, 119, 6);
    final cv.Scalar skyBlue = cv.Scalar.fromRgb(14, 165, 233);

    try {
      // 1. Tespit edilen 4 köşe hizalama karesi zümrüt yeşiliyle vurgulanır.
      final int m = warpMargin.round();
      final List<(int, int)> targetFiducials = <(int, int)>[
        (m, m),
        (warpWidth - m, m),
        (warpWidth - m, warpHeight - m),
        (m, warpHeight - m),
      ];

      for (final (int fx, int fy) in targetFiducials) {
        final cv.Rect box = cv.Rect(fx - 24, fy - 24, 48, 48);
        final cv.Point center = cv.Point(fx, fy);
        cv.rectangle(canvas, box, emerald, thickness: 3);
        cv.circle(canvas, center, 4, emerald, thickness: -1);
        center.dispose();
        box.dispose();
      }

      // 2. Baloncuklar değerlendirme tonuna göre (Doğru=Yeşil, Yanlış/Çift=Kırmızı,
      //    Test Modu/Kimlik=Mavi-Turkuaz, Uyarı=Kehribar) çizilir.
      for (final BubbleOverlayMark mark in marks) {
        final cv.Point pt = cv.Point(mark.centerX, mark.centerY);
        final cv.Point axes = cv.Point(mark.radiusX, mark.radiusY);
        final (cv.Scalar color, int thickness) = switch (mark.tone) {
          BubbleOverlayTone.correct => (emerald, 3),
          BubbleOverlayTone.correctReference => (emerald, 1),
          BubbleOverlayTone.wrong => (crimson, 3),
          BubbleOverlayTone.warning => (amber, 2),
          BubbleOverlayTone.neutralDetected => (skyBlue, 2),
        };
        cv.ellipse(
          canvas,
          pt,
          axes,
          0,
          0,
          360,
          color,
          thickness: thickness,
          lineType: cv.LINE_AA,
        );
        axes.dispose();
        pt.dispose();
      }
    } finally {
      skyBlue.dispose();
      amber.dispose();
      crimson.dispose();
      emerald.dispose();
    }
  }
}
