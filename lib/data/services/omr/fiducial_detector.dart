import 'dart:math' as math;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'omr_exception.dart';

/// Görüntü üzerinde tespit edilen 4 köşe siyah işaret karesinin sıralı alt-piksel merkezlerini tutar.
class DetectedFiducialCorners {
  /// Yeni bir [DetectedFiducialCorners.new] oluşturur.
  const DetectedFiducialCorners({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Sol üst köşe referans merkezi.
  final (double x, double y) topLeft;

  /// Sağ üst köşe referans merkezi.
  final (double x, double y) topRight;

  /// Sağ alt köşe referans merkezi.
  final (double x, double y) bottomRight;

  /// Sol alt köşe referans merkezi.
  final (double x, double y) bottomLeft;
}

/// Dışarıdaki sınav metinlerini, küçük 8-bit şablon karelerini ve boş baloncukları
/// ayırt ederek optik alanı çevreleyen 4 büyük siyah köşe karesini alt-piksel
/// hassasiyetinde tespit eden sınıf.
class FiducialDetector {
  /// Yeni bir [FiducialDetector.new] oluşturur.
  const FiducialDetector();

  /// Gri tonlamalı [gray] matrisi üzerinde 4 siyah köşe referans karesini bulur.
  ///
  /// Otomatik şablon tanıma akışında [expectedAspectRatio] `null` bırakılabilir;
  /// böylece hem dikey (üst-alt) hem de yatay (sol-sağ) formlar otomatik algılanır.
  DetectedFiducialCorners detectCorners({
    required cv.Mat gray,
    double? expectedAspectRatio,
  }) {
    final int rows = gray.rows;
    final int cols = gray.cols;
    if (rows < 120 || cols < 120) {
      throw const OmrScanException(
        'Seçilen görsel çok küçük. Lütfen daha net bir fotoğraf seçin.',
      );
    }

    final int minDim = math.min(rows, cols);
    int blockSize = (minDim * 0.095).round();
    if (blockSize.isEven) blockSize += 1;
    blockSize = blockSize.clamp(35, 161);

    final cv.Mat blurred = cv.gaussianBlur(gray, (5, 5), 0);
    final cv.Mat binary = cv.adaptiveThreshold(
      blurred,
      255,
      cv.ADAPTIVE_THRESH_GAUSSIAN_C,
      cv.THRESH_BINARY_INV,
      blockSize,
      12,
    );

    try {
      final List<_MarkerCandidate> candidates = _extractCandidates(
        gray: gray,
        binary: binary,
        rows: rows,
        cols: cols,
      );

      if (candidates.length < 4) {
        throw const OmrScanException(
          'Optik formun dört köşesindeki siyah hizalama kareleri bulunamadı. '
          'Lütfen tüm köşelerin fotoğrafta net göründüğünden emin olun.',
        );
      }

      return _selectBestFourCorners(
        candidates: candidates,
        imageArea: (rows * cols).toDouble(),
        expectedAspectRatio: expectedAspectRatio,
      );
    } finally {
      binary.dispose();
      blurred.dispose();
    }
  }

  List<_MarkerCandidate> _extractCandidates({
    required cv.Mat gray,
    required cv.Mat binary,
    required int rows,
    required int cols,
  }) {
    final double imgArea = (rows * cols).toDouble();
    final double minArea = math.max(36.0, imgArea * 0.00007);
    final double maxArea = imgArea * 0.045;

    final (cv.Contours contours, cv.VecVec4i hierarchy) = cv.findContours(
      binary,
      cv.RETR_LIST,
      cv.CHAIN_APPROX_SIMPLE,
    );

    final List<_MarkerCandidate> rawCandidates = <_MarkerCandidate>[];

    try {
      for (int i = 0; i < contours.length; i++) {
        final cv.VecPoint contour = contours[i];
        try {
          final double area = cv.contourArea(contour);
          if (area < minArea || area > maxArea) continue;

          final cv.Rect rect = cv.boundingRect(contour);
          try {
            if (rect.width < 6 || rect.height < 6) continue;
            if (rect.x <= 1 ||
                rect.y <= 1 ||
                rect.right >= cols - 1 ||
                rect.bottom >= rows - 1) {
              continue;
            }

            final double aspect = rect.width / rect.height;
            if (aspect < 0.50 || aspect > 2.0) continue;

            final double boxArea = (rect.width * rect.height).toDouble();
            final double extent = area / boxArea;
            if (extent < 0.56) continue;

            final double perimeter = cv.arcLength(contour, true);
            final cv.VecPoint approx = cv.approxPolyDP(
              contour,
              0.05 * perimeter,
              true,
            );
            final int vertexCount = approx.length;
            approx.dispose();
            if (vertexCount < 4 || vertexCount > 7) continue;

            final cv.Mat binRoi = binary.region(rect);
            final double darkFillRatio = cv.countNonZero(binRoi) / boxArea;
            binRoi.dispose();
            if (darkFillRatio < 0.58) continue;

            // Yerel gri orta nokta eşiklemesiyle 0.1 piksel hassasiyetinde tam merkez bulunur.
            final (double cx, double cy) = _refineSubPixelCenter(
              gray: gray,
              rect: rect,
            );

            final double aspectScore =
                1.0 - math.min(1.0, (aspect - 1.0).abs());
            final double quality = extent * darkFillRatio * (0.5 + aspectScore);

            rawCandidates.add(
              _MarkerCandidate(
                cx: cx,
                cy: cy,
                area: area,
                avgSide: (rect.width + rect.height) / 2.0,
                quality: quality,
              ),
            );
          } finally {
            rect.dispose();
          }
        } finally {
          contour.dispose();
        }
      }
    } finally {
      contours.dispose();
      hierarchy.dispose();
    }

    // Büyük köşe referans karelerinin üstteki küçük 8-bit kod karelerinden önce
    // değerlendirilmesi için alan ve kalite çarpımına göre sıralama yapılır.
    rawCandidates.sort(
      (_MarkerCandidate a, _MarkerCandidate b) =>
          (b.area * b.quality).compareTo(a.area * a.quality),
    );

    final List<_MarkerCandidate> deduplicated = <_MarkerCandidate>[];
    for (final _MarkerCandidate cand in rawCandidates) {
      final bool isDuplicate = deduplicated.any((_MarkerCandidate existing) {
        final double dx = cand.cx - existing.cx;
        final double dy = cand.cy - existing.cy;
        final double dist = math.sqrt((dx * dx) + (dy * dy));
        return dist < math.max(cand.avgSide, existing.avgSide) * 0.75;
      });
      if (!isDuplicate) {
        deduplicated.add(cand);
      }
    }

    return deduplicated;
  }

  (double, double) _refineSubPixelCenter({
    required cv.Mat gray,
    required cv.Rect rect,
  }) {
    final int pad = math.max(2, (math.min(rect.width, rect.height) * 0.18).round());
    final int left = (rect.x - pad).clamp(0, gray.cols - 1);
    final int top = (rect.y - pad).clamp(0, gray.rows - 1);
    final int right = (rect.right + pad).clamp(left + 1, gray.cols);
    final int bottom = (rect.bottom + pad).clamp(top + 1, gray.rows);

    final cv.Rect expandedRect = cv.Rect(left, top, right - left, bottom - top);
    final cv.Mat patch = gray.region(expandedRect);
    final (
      double minVal,
      double maxVal,
      cv.Point minLoc,
      cv.Point maxLoc,
    ) = cv.minMaxLoc(patch);
    minLoc.dispose();
    maxLoc.dispose();

    final double midThresh = (minVal + maxVal) * 0.5;
    final (_, cv.Mat localBin) = cv.threshold(
      patch,
      midThresh,
      255,
      cv.THRESH_BINARY_INV,
    );
    final cv.Moments m = cv.moments(localBin, binaryImage: true);

    final double cx = m.m00 > 1e-5
        ? (left + (m.m10 / m.m00))
        : (rect.x + rect.width / 2.0);
    final double cy = m.m00 > 1e-5
        ? (top + (m.m01 / m.m00))
        : (rect.y + rect.height / 2.0);

    m.dispose();
    localBin.dispose();
    patch.dispose();
    expandedRect.dispose();
    return (cx, cy);
  }

  DetectedFiducialCorners _selectBestFourCorners({
    required List<_MarkerCandidate> candidates,
    required double imageArea,
    double? expectedAspectRatio,
  }) {
    final List<_MarkerCandidate> pool = candidates.take(16).toList();
    final int n = pool.length;

    DetectedFiducialCorners? bestCorners;
    double bestScore = -1.0;

    for (int a = 0; a < n - 3; a++) {
      for (int b = a + 1; b < n - 2; b++) {
        for (int c = b + 1; c < n - 1; c++) {
          for (int d = c + 1; d < n; d++) {
            final List<_MarkerCandidate> quad = <_MarkerCandidate>[
              pool[a],
              pool[b],
              pool[c],
              pool[d],
            ];

            final double minMarkerArea = quad
                .map((_MarkerCandidate m) => m.area)
                .reduce(math.min);
            final double maxMarkerArea = quad
                .map((_MarkerCandidate m) => m.area)
                .reduce(math.max);
            if (maxMarkerArea / minMarkerArea > 3.8) continue;

            final List<_MarkerCandidate> ordered = _orderClockwiseFromTopLeft(
              quad,
            );
            if (!_isConvexClockwise(ordered)) continue;

            final double topW = _dist(ordered[0], ordered[1]);
            final double bottomW = _dist(ordered[3], ordered[2]);
            final double leftH = _dist(ordered[0], ordered[3]);
            final double rightH = _dist(ordered[1], ordered[2]);

            if (topW < 40 || bottomW < 40 || leftH < 40 || rightH < 40) {
              continue;
            }

            final double widthSymmetry =
                math.min(topW, bottomW) / math.max(topW, bottomW);
            final double heightSymmetry =
                math.min(leftH, rightH) / math.max(leftH, rightH);
            if (widthSymmetry < 0.45 || heightSymmetry < 0.45) continue;

            final double avgW = (topW + bottomW) / 2.0;
            final double avgH = (leftH + rightH) / 2.0;
            final double quadArea = _polygonArea(ordered);
            if (quadArea < imageArea * 0.03) continue;

            final double avgMarkerSide =
                quad.fold<double>(
                  0.0,
                  (double s, _MarkerCandidate m) => s + m.avgSide,
                ) /
                4.0;
            final double markerToWidthRatio = avgMarkerSide / avgW;
            if (markerToWidthRatio < 0.016 || markerToWidthRatio > 0.11) {
              continue;
            }

            final double observedAspect = avgW / avgH;
            double aspectMatchScore = 1.0;
            if (expectedAspectRatio != null) {
              final double aspectRatioDiff =
                  (observedAspect - expectedAspectRatio).abs() /
                  expectedAspectRatio;
              if (aspectRatioDiff > 0.55) continue;
              aspectMatchScore = math.max(0.15, 1.0 - aspectRatioDiff);
            } else {
              // Hem dikey (~0.72) hem de yatay (~1.24) form oranlarını kabul eder.
              if (observedAspect < 0.42 || observedAspect > 2.15) continue;
            }

            final double areaConsistency = minMarkerArea / maxMarkerArea;
            final double qualitySum = quad.fold<double>(
              0.0,
              (double s, _MarkerCandidate m) => s + m.quality,
            );

            final double totalScore =
                qualitySum *
                widthSymmetry *
                heightSymmetry *
                (0.4 + areaConsistency) *
                aspectMatchScore *
                math.sqrt(quadArea / imageArea);

            if (totalScore > bestScore) {
              bestScore = totalScore;
              bestCorners = DetectedFiducialCorners(
                topLeft: (ordered[0].cx, ordered[0].cy),
                topRight: (ordered[1].cx, ordered[1].cy),
                bottomRight: (ordered[2].cx, ordered[2].cy),
                bottomLeft: (ordered[3].cx, ordered[3].cy),
              );
            }
          }
        }
      }
    }

    if (bestCorners == null) {
      throw const OmrScanException(
        'Optik form çerçevesi doğrulanamadı. Lütfen dört köşedeki siyah karelerin '
        'tamamının göründüğü net bir fotoğraf seçin.',
      );
    }

    return bestCorners;
  }

  List<_MarkerCandidate> _orderClockwiseFromTopLeft(
    List<_MarkerCandidate> pts,
  ) {
    final List<_MarkerCandidate> byY = List<_MarkerCandidate>.of(pts)
      ..sort((_MarkerCandidate a, _MarkerCandidate b) => a.cy.compareTo(b.cy));

    final List<_MarkerCandidate> topTwo = byY.sublist(0, 2)
      ..sort((_MarkerCandidate a, _MarkerCandidate b) => a.cx.compareTo(b.cx));
    final List<_MarkerCandidate> bottomTwo = byY.sublist(2, 4)
      ..sort((_MarkerCandidate a, _MarkerCandidate b) => a.cx.compareTo(b.cx));

    return <_MarkerCandidate>[
      topTwo[0],
      topTwo[1],
      bottomTwo[1],
      bottomTwo[0],
    ];
  }

  bool _isConvexClockwise(List<_MarkerCandidate> poly) {
    for (int i = 0; i < 4; i++) {
      final _MarkerCandidate p0 = poly[i];
      final _MarkerCandidate p1 = poly[(i + 1) % 4];
      final _MarkerCandidate p2 = poly[(i + 2) % 4];
      final double cross =
          ((p1.cx - p0.cx) * (p2.cy - p1.cy)) -
          ((p1.cy - p0.cy) * (p2.cx - p1.cx));
      if (cross <= 0) return false;
    }
    return true;
  }

  double _polygonArea(List<_MarkerCandidate> poly) {
    double sum = 0.0;
    for (int i = 0; i < 4; i++) {
      final _MarkerCandidate curr = poly[i];
      final _MarkerCandidate next = poly[(i + 1) % 4];
      sum += (curr.cx * next.cy) - (next.cx * curr.cy);
    }
    return sum.abs() * 0.5;
  }

  double _dist(_MarkerCandidate a, _MarkerCandidate b) {
    final double dx = a.cx - b.cx;
    final double dy = a.cy - b.cy;
    return math.sqrt((dx * dx) + (dy * dy));
  }
}

class _MarkerCandidate {
  const _MarkerCandidate({
    required this.cx,
    required this.cy,
    required this.area,
    required this.avgSide,
    required this.quality,
  });

  final double cx;
  final double cy;
  final double area;
  final double avgSide;
  final double quality;
}
