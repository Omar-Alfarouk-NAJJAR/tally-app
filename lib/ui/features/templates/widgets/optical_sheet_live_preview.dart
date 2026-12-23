import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/template/bubble_coordinate.dart';
import '../../../../../domain/models/template/normalized_point.dart';
import '../../../../../domain/models/template/optical_template_map.dart';

/// Öğretmen form ayarlarını değiştirirken modüler üst bilgi kutusunu,
/// isteğe bağlı kimlik bölümlerini, 4 köşe hizalama karelerini, alt `"Tally"`
/// filigranını ve dairesel baloncukları anlık çizen vektörel önizleme bileşeni.
class OpticalSheetLivePreview extends StatelessWidget {
  /// Yeni bir [OpticalSheetLivePreview.new] oluşturur.
  const OpticalSheetLivePreview({super.key, required this.template});

  /// Görselleştirilecek optik form şablonu.
  final OpticalTemplateMap template;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double headerRatio = template.hasAnyHeaderField
        ? ((template.showHeaderFullName &&
                  (template.showHeaderClassSection || template.showHeaderDate))
              ? 0.13
              : 0.085)
        : 0.0;
    final double previewAspect =
        template.aspectRatio / (1.0 + (headerRatio * template.aspectRatio));

    return AspectRatio(
      aspectRatio: previewAspect,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.dividerColor, width: 1.0),
        ),
        padding: const EdgeInsets.all(10),
        child: CustomPaint(painter: _SheetPreviewPainter(template: template)),
      ),
    );
  }
}

class _SheetPreviewPainter extends CustomPainter {
  const _SheetPreviewPainter({required this.template});

  final OpticalTemplateMap template;

  @override
  void paint(Canvas canvas, Size size) {
    final double markerRatio = template.fiducialMarkers.markerSizeRatio;
    final double padFactor =
        template.fiducialMarkers.quietZoneRatio + (markerRatio / 2);

    final bool hasHeader = template.hasAnyHeaderField;
    final bool twoHeaderRows =
        template.showHeaderFullName &&
        (template.showHeaderClassSection || template.showHeaderDate);
    final double headerFactor = hasHeader
        ? (twoHeaderRows ? 0.115 : 0.075)
        : 0.0;
    final double headerGapFactor = hasHeader ? 0.035 : 0.0;

    final double frameWByW = size.width / (1 + 2 * padFactor);
    final double frameWByH =
        size.height /
        ((1 / template.aspectRatio) +
            (2 * padFactor) +
            headerFactor +
            headerGapFactor);
    final double frameW = math.min(frameWByW, frameWByH);
    final double frameH = frameW / template.aspectRatio;
    final double markerSize = frameW * markerRatio;

    final double headerH = frameW * headerFactor;
    final double headerGap = frameW * headerGapFactor;
    final double totalContentH = frameH + headerH + headerGap;

    final double offsetX = (size.width - frameW) / 2;
    final double topStart = (size.height - totalContentH) / 2;
    final double offsetY = topStart + headerH + headerGap;

    final Paint headerFillPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.fill;
    final Paint boxBorderPaint = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;
    final Paint linePaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 0.7;

    // 0. İsteğe bağlı modüler üst bilgi kutusu (tüm anahtarlar kapalıysa hiç çizilmez)
    if (hasHeader) {
      final Rect headerRect = Rect.fromLTWH(
        offsetX - (markerSize / 2),
        topStart,
        frameW + markerSize,
        headerH,
      );
      canvas.drawRect(
        Rect.fromLTWH(headerRect.left, headerRect.top, 3.5, headerRect.height),
        headerFillPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(headerRect, const Radius.circular(2)),
        boxBorderPaint,
      );

      final double innerLeft = headerRect.left + 8;
      final double innerRight = headerRect.right - 8;
      if (twoHeaderRows) {
        final double y1 = headerRect.top + (headerRect.height * 0.42);
        final double y2 = headerRect.top + (headerRect.height * 0.82);
        canvas.drawLine(Offset(innerLeft, y1), Offset(innerRight, y1), linePaint);
        if (template.showHeaderClassSection && template.showHeaderDate) {
          final double mid = (innerLeft + innerRight) / 2;
          canvas.drawLine(Offset(innerLeft, y2), Offset(mid - 4, y2), linePaint);
          canvas.drawLine(Offset(mid + 4, y2), Offset(innerRight, y2), linePaint);
        } else {
          canvas.drawLine(
            Offset(innerLeft, y2),
            Offset(innerRight, y2),
            linePaint,
          );
        }
      } else {
        final double y = headerRect.top + (headerRect.height * 0.72);
        if (template.showHeaderClassSection && template.showHeaderDate) {
          final double mid = (innerLeft + innerRight) / 2;
          canvas.drawLine(Offset(innerLeft, y), Offset(mid - 4, y), linePaint);
          canvas.drawLine(Offset(mid + 4, y), Offset(innerRight, y), linePaint);
        } else {
          canvas.drawLine(Offset(innerLeft, y), Offset(innerRight, y), linePaint);
        }
      }
    }

    // 1. Dört köşe siyah referans kareleri
    final Paint fiducialPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    final List<NormalizedPoint> corners = <NormalizedPoint>[
      template.fiducialMarkers.topLeft,
      template.fiducialMarkers.topRight,
      template.fiducialMarkers.bottomRight,
      template.fiducialMarkers.bottomLeft,
    ];

    for (final NormalizedPoint c in corners) {
      final double cx = offsetX + (c.x * frameW);
      final double cy = offsetY + (c.y * frameH);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(cx, cy),
          width: markerSize,
          height: markerSize,
        ),
        fiducialPaint,
      );
    }

    // 2. Gri başlıklı ÖSYM / MEB tarzı bölüm çerçeveleri
    void drawSectionBox(NormalizedRect rect) {
      final Rect r = Rect.fromLTWH(
        offsetX + rect.left * frameW,
        offsetY + rect.top * frameH,
        rect.width * frameW,
        rect.height * frameH,
      );
      final double secHeaderH = math.min(7.5, r.height * 0.14);
      canvas.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, secHeaderH),
        headerFillPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(2)),
        boxBorderPaint,
      );
    }

    if (template.studentIdSection != null) {
      drawSectionBox(template.studentIdSection!.boundingBox);
    }
    if (template.bookletTypeSection != null) {
      drawSectionBox(template.bookletTypeSection!.boundingBox);
    }
    if (template.fullNameSection != null) {
      drawSectionBox(template.fullNameSection!.boundingBox);
    }
    drawSectionBox(template.questionsSection.boundingBox);

    // 3. Tam dairesel baloncuk halkaları
    final Paint bubblePaint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 0.85
      ..style = PaintingStyle.stroke;

    void drawBubble(BubbleCoordinate b) {
      final double r = b.radiusX * frameW;
      canvas.drawCircle(
        Offset(offsetX + b.centerX * frameW, offsetY + b.centerY * frameH),
        r,
        bubblePaint,
      );
    }

    if (template.studentIdSection != null) {
      for (final col in template.studentIdSection!.columns) {
        for (final BubbleCoordinate b in col.bubbles) {
          drawBubble(b);
        }
      }
    }
    if (template.bookletTypeSection != null) {
      for (final BubbleCoordinate b in template.bookletTypeSection!.bubbles) {
        drawBubble(b);
      }
    }
    if (template.fullNameSection != null) {
      for (final col in template.fullNameSection!.columns) {
        for (final BubbleCoordinate b in col.bubbles) {
          drawBubble(b);
        }
      }
    }
    for (final q in template.questionsSection.questions) {
      for (final BubbleCoordinate b in q.options) {
        drawBubble(b);
      }
    }

    // 4. Alt sol referans karesinin sağında güvenli sessiz bölgeli belirgin siyah "Tally" imzası
    final TextPainter watermarkPainter = TextPainter(
      text: TextSpan(
        text: 'Tally',
        style: TextStyle(
          color: Colors.black,
          fontSize: math.max(7.5, markerSize * 0.74),
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final double watermarkX =
        offsetX + (markerSize * 0.5) + (markerSize * 1.65);
    final double watermarkY =
        (offsetY + frameH) - (watermarkPainter.height / 2);
    watermarkPainter.paint(canvas, Offset(watermarkX, watermarkY));
  }

  @override
  bool shouldRepaint(covariant _SheetPreviewPainter oldDelegate) {
    return oldDelegate.template != template;
  }
}
