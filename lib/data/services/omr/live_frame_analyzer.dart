import 'dart:isolate';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'fiducial_detector.dart';
import 'omr_exception.dart';

/// Canlı kamera önizlemesinden örneklenen, arka plan Isolate'ine sıfır kopya yüküyle
/// aktarılmaya uygun küçültülmüş tek kanallı (gri tonlamalı) kare verisi.
@immutable
class DownsampledGrayFrame {
  /// Yeni bir [DownsampledGrayFrame.new] oluşturur.
  const DownsampledGrayFrame({
    required this.width,
    required this.height,
    required this.lumaBytes,
    this.encodedBytes,
  });

  /// Sıkıştırılmış (PNG/JPEG) baytlardan doğrudan Isolate içinde çözümlenecek kare oluşturur.
  const DownsampledGrayFrame.fromEncoded(Uint8List bytes)
    : width = 0,
      height = 0,
      lumaBytes = bytes,
      encodedBytes = bytes;

  /// Küçültülmüş karenin piksel genişliği.
  final int width;

  /// Küçültülmüş karenin piksel yüksekliği.
  final int height;

  /// `width * height` uzunluğunda satır bazlı gri parlaklık (Y) değerleri.
  final Uint8List lumaBytes;

  /// Platform JPEG akışı gönderdiyse ham sıkıştırılmış görüntü baytları.
  final Uint8List? encodedBytes;

  /// Bir [CameraImage] karesini ana UI iş parçacığını yormadan [maxDimension]
  /// boyutuna küçülterek gri tonlamalı [DownsampledGrayFrame] nesnesine dönüştürür.
  static DownsampledGrayFrame? fromCameraImage(
    CameraImage image, {
    int maxDimension = 540,
  }) {
    if (image.planes.isEmpty || image.width <= 0 || image.height <= 0) {
      return null;
    }

    if (image.format.group == ImageFormatGroup.jpeg) {
      final Uint8List raw = Uint8List.fromList(image.planes.first.bytes);
      if (raw.isEmpty) return null;
      return DownsampledGrayFrame.fromEncoded(raw);
    }

    final int srcW = image.width;
    final int srcH = image.height;
    final int maxSrc = math.max(srcW, srcH);
    final int step = maxSrc > maxDimension
        ? math.max(1, (maxSrc / maxDimension).floor())
        : 1;

    final int dstW = srcW ~/ step;
    final int dstH = srcH ~/ step;
    if (dstW < 120 || dstH < 120) {
      return null;
    }

    final Plane firstPlane = image.planes.first;
    final Uint8List srcBytes = firstPlane.bytes;
    final int rowStride = firstPlane.bytesPerRow;

    // iOS BGRA8888 tek düzlemli renkli akış desteği
    final bool isBgra =
        image.format.group == ImageFormatGroup.bgra8888 ||
        (image.planes.length == 1 && rowStride >= srcW * 4);

    final Uint8List out = Uint8List(dstW * dstH);

    if (isBgra) {
      int outIdx = 0;
      for (int y = 0; y < dstH; y++) {
        final int rowOffset = (y * step) * rowStride;
        for (int x = 0; x < dstW; x++) {
          final int px = rowOffset + ((x * step) * 4);
          if (px + 2 < srcBytes.length) {
            final int b = srcBytes[px];
            final int g = srcBytes[px + 1];
            final int r = srcBytes[px + 2];
            out[outIdx] = ((29 * b) + (150 * g) + (77 * r)) >> 8;
          }
          outIdx++;
        }
      }
      return DownsampledGrayFrame(width: dstW, height: dstH, lumaBytes: out);
    }

    // Android YUV420 / NV21 veya iOS Bi-Planar YUV420: ilk düzlem doğrudan Y (parlaklık) kanalıdır.
    final int pixelStride = firstPlane.bytesPerPixel ?? 1;
    int outIdx = 0;
    for (int y = 0; y < dstH; y++) {
      final int rowOffset = (y * step) * rowStride;
      for (int x = 0; x < dstW; x++) {
        final int idx = rowOffset + ((x * step) * pixelStride);
        if (idx < srcBytes.length) {
          out[outIdx] = srcBytes[idx];
        }
        outIdx++;
      }
    }

    return DownsampledGrayFrame(width: dstW, height: dstH, lumaBytes: out);
  }
}

/// Tek bir kamera karesindeki 4 köşe hizalama karesinin tespit ve kadraj raporu.
@immutable
class FrameAlignmentReport {
  /// Yeni bir [FrameAlignmentReport.new] oluşturur.
  const FrameAlignmentReport({
    required this.hasFourCorners,
    required this.isWellFramed,
    this.normalizedCorners,
    this.quadAreaRatio = 0.0,
  });

  /// Köşelerin henüz tespit edilemediği durum.
  const FrameAlignmentReport.notAligned()
    : hasFourCorners = false,
      isWellFramed = false,
      normalizedCorners = null,
      quadAreaRatio = 0.0;

  /// Görüntüde 4 siyah köşe hizalama karesinin bulunup bulunmadığı.
  final bool hasFourCorners;

  /// Kağıdın kenarlardan taşmadan ve yeterli büyüklükte kadraja oturup oturmadığı.
  final bool isWellFramed;

  /// `[0.0, 1.0]` aralığında normalize edilmiş `(solÜst, sağÜst, sağAlt, solAlt)` köşeleri.
  final List<(double x, double y)>? normalizedCorners;

  /// Tespit edilen optik form dörtgeninin tüm kare alanına oranı.
  final double quadAreaRatio;

  /// Kağıt otomatik çekim kararlılık takibine uygun biçimde hizalanmışsa `true`.
  bool get isAligned =>
      hasFourCorners && isWellFramed && normalizedCorners != null;
}

/// Canlı kamera ekranında öğretmene gösterilen anlık yönlendirme aşamaları.
enum LiveScannerGuidanceState {
  /// Dört köşe karesi aranıyor veya kağıt çerçeveye oturtulmalı.
  alignSheet,

  /// Köşeler bulundu; otomatik net çekim için kağıt sabit tutulmalı.
  holdSteady,

  /// Fotoğraf çekildi ve OMR + puanlama hattında işleniyor.
  reading,
}

/// Canlı kare analizlerini arka plan Isolate'inde çalıştıran servis.
class LiveFrameAnalyzer {
  /// Yeni bir [LiveFrameAnalyzer.new] oluşturur.
  const LiveFrameAnalyzer();

  /// Küçültülmüş [frame] verisini ayrı bir Isolate üzerinde analiz ederek
  /// optik formun 4 köşe hizalamasını kontrol eder.
  Future<FrameAlignmentReport> analyzeFrame(DownsampledGrayFrame frame) {
    return Isolate.run<FrameAlignmentReport>(
      () => analyzeFrameSync(frame),
    );
  }

  /// Senkron kare analizi (Isolate içinden veya birim testlerden doğrudan çağrılabilir).
  static FrameAlignmentReport analyzeFrameSync(DownsampledGrayFrame frame) {
    late final cv.Mat gray;
    if (frame.encodedBytes != null) {
      gray = cv.imdecode(frame.encodedBytes!, cv.IMREAD_GRAYSCALE);
      if (gray.isEmpty) {
        gray.dispose();
        return const FrameAlignmentReport.notAligned();
      }
    } else {
      if (frame.width < 120 ||
          frame.height < 120 ||
          frame.lumaBytes.length != frame.width * frame.height) {
        return const FrameAlignmentReport.notAligned();
      }
      gray = cv.Mat.fromList(
        frame.height,
        frame.width,
        cv.MatType.CV_8UC1,
        frame.lumaBytes,
      );
    }

    try {
      final int cols = gray.cols;
      final int rows = gray.rows;
      if (cols < 120 || rows < 120) {
        return const FrameAlignmentReport.notAligned();
      }

      final DetectedFiducialCorners corners =
          const FiducialDetector().detectCorners(gray: gray);

      final List<(double x, double y)> norm = <(double x, double y)>[
        (corners.topLeft.$1 / cols, corners.topLeft.$2 / rows),
        (corners.topRight.$1 / cols, corners.topRight.$2 / rows),
        (corners.bottomRight.$1 / cols, corners.bottomRight.$2 / rows),
        (corners.bottomLeft.$1 / cols, corners.bottomLeft.$2 / rows),
      ];

      // Köşelerin kadraj kenarına aşırı yapışık olmaması kontrol edilir.
      const double edgeMargin = 0.025;
      final bool insideSafeMargins = norm.every(
        ((double x, double y) p) =>
            p.$1 >= edgeMargin &&
            p.$1 <= (1.0 - edgeMargin) &&
            p.$2 >= edgeMargin &&
            p.$2 <= (1.0 - edgeMargin),
      );

      final double areaRatio = _normalizedPolygonArea(norm);
      final bool largeEnough = areaRatio >= 0.12;

      return FrameAlignmentReport(
        hasFourCorners: true,
        isWellFramed: insideSafeMargins && largeEnough,
        normalizedCorners: norm,
        quadAreaRatio: areaRatio,
      );
    } on OmrScanException {
      return const FrameAlignmentReport.notAligned();
    } catch (_) {
      return const FrameAlignmentReport.notAligned();
    } finally {
      gray.dispose();
    }
  }

  static double _normalizedPolygonArea(List<(double x, double y)> poly) {
    double sum = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final (double cx, double cy) = poly[i];
      final (double nx, double ny) = poly[(i + 1) % poly.length];
      sum += (cx * ny) - (nx * cy);
    }
    return sum.abs() * 0.5;
  }
}

/// Ardışık kamera karelerindeki köşe koordinatlarının hareket miktarını izleyerek
/// kağıdın ne zaman sabitlendiğine ve otomatik çekime hazır olduğuna karar verir.
class FrameStabilityTracker {
  /// Yeni bir [FrameStabilityTracker.new] oluşturur.
  FrameStabilityTracker({
    this.requiredStableFrames = 3,
    this.maxNormalizedCornerDrift = 0.032,
  }) : assert(requiredStableFrames >= 2);

  /// Otomatik çekimi tetiklemek için gereken ardışık sabit kare sayısı.
  final int requiredStableFrames;

  /// İki kare arasında izin verilen maksimum normalize köşe kayması (`[0.0, 1.0]`).
  final double maxNormalizedCornerDrift;

  List<(double x, double y)>? _previousCorners;
  int _stableCount = 0;

  /// Mevcut ardışık sabit kare sayısı.
  int get stableFrameCount => _stableCount;

  /// `[0.0, 1.0]` aralığında kararlılık ilerleme oranı.
  double get stabilityProgress =>
      (_stableCount / requiredStableFrames).clamp(0.0, 1.0);

  /// Mevcut yönlendirme durumu (`alignSheet` veya `holdSteady`).
  LiveScannerGuidanceState get guidanceState => _stableCount > 0
      ? LiveScannerGuidanceState.holdSteady
      : LiveScannerGuidanceState.alignSheet;

  /// Otomatik çekim koşulu sağlandıysa `true`.
  bool get isReadyForAutoCapture => _stableCount >= requiredStableFrames;

  /// Yeni bir [report] sonucunu işler ve otomatik çekim tetiklenmeliyse `true` döner.
  bool recordReport(FrameAlignmentReport report) {
    if (!report.isAligned || report.normalizedCorners == null) {
      reset();
      return false;
    }

    final List<(double x, double y)> current = report.normalizedCorners!;
    final List<(double x, double y)>? prev = _previousCorners;

    if (prev == null || prev.length != current.length) {
      _previousCorners = current;
      _stableCount = 1;
      return false;
    }

    double maxDrift = 0.0;
    for (int i = 0; i < current.length; i++) {
      final double dx = current[i].$1 - prev[i].$1;
      final double dy = current[i].$2 - prev[i].$2;
      final double dist = math.sqrt((dx * dx) + (dy * dy));
      if (dist > maxDrift) {
        maxDrift = dist;
      }
    }

    _previousCorners = current;
    if (maxDrift <= maxNormalizedCornerDrift) {
      _stableCount += 1;
    } else {
      // Kağıt hâlâ kadrajda ancak el hareket etti; kararlılık sayacı 1'den yeniden başlar.
      _stableCount = 1;
    }

    return _stableCount >= requiredStableFrames;
  }

  /// Sonraki öğrenci kağıdına geçildiğinde veya hizalama bozulduğunda sayacı sıfırlar.
  void reset() {
    _previousCorners = null;
    _stableCount = 0;
  }
}
