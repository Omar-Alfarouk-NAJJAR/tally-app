import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../data/services/omr/live_frame_analyzer.dart';

/// Kamera önizlemesi üzerinde 4 köşe kılavuz braketini, karartılmış dış maskeyi
/// ve canlı Türkçe durum ipuçlarını (`"Kağıdı çerçeveye hizalayın"`,
/// `"Sabit tutun..."`, `"Okunuyor..."`) çizen hizalama katmanı.
class CameraAlignmentOverlay extends StatelessWidget {
  /// Yeni bir [CameraAlignmentOverlay.new] oluşturur.
  const CameraAlignmentOverlay({
    super.key,
    required this.guidanceState,
    required this.statusText,
    required this.stabilityProgress,
    this.errorMessage,
    this.isWarningError = false,
  });

  /// Mevcut yönlendirme aşaması (`alignSheet`, `holdSteady`, `reading`).
  final LiveScannerGuidanceState guidanceState;

  /// Gösterilecek canlı Türkçe yönlendirme metni.
  final String statusText;

  /// `[0.0, 1.0]` aralığında otomatik yakalama kararlılık ilerlemesi.
  final double stabilityProgress;

  /// Son okuma denemesinde oluşan geçici uyarı veya hata mesajı.
  final String? errorMessage;

  /// Hatanın uyarı tonunda (tanınmayan şablon vb.) gösterilip gösterilmeyeceği.
  final bool isWarningError;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isActive = guidanceState != LiveScannerGuidanceState.alignSheet;
    final Color bracketColor = isActive ? AppColors.accent : Colors.white;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Rect guideRect = _computeGuideRect(
          Size(constraints.maxWidth, constraints.maxHeight),
        );

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            IgnorePointer(
              child: CustomPaint(
                painter: _CornerBracketsOverlayPainter(
                  guideRect: guideRect,
                  bracketColor: bracketColor,
                  isHighlighted: isActive,
                ),
              ),
            ),

            // Canlı Türkçe Durum İpucu Hapı
            Positioned(
              left: 24,
              right: 24,
              top: math.max(12.0, guideRect.top - 54.0),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.darkSurface.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive
                          ? AppColors.accent.withValues(alpha: 0.85)
                          : AppColors.darkBorder,
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (guidanceState == LiveScannerGuidanceState.reading)
                            const Padding(
                              padding: EdgeInsets.only(right: 10),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.accent,
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isActive
                                      ? AppColors.accent
                                      : AppColors.darkTextSecondary,
                                ),
                              ),
                            ),
                          Flexible(
                            child: Text(
                              statusText,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: AppColors.darkTextPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (guidanceState ==
                          LiveScannerGuidanceState.holdSteady) ...<Widget>[
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 120,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: stabilityProgress,
                              minHeight: 3,
                              color: AppColors.accent,
                              backgroundColor: AppColors.darkBorder,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            // Geçici Okuma Hatası / Uyarı Bandı
            if (errorMessage != null)
              Positioned(
                left: 20,
                right: 20,
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.darkSurface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isWarningError
                          ? AppColors.warning.withValues(alpha: 0.75)
                          : AppColors.error.withValues(alpha: 0.75),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        isWarningError
                            ? Icons.info_outline_rounded
                            : Icons.error_outline_rounded,
                        size: 19,
                        color: isWarningError
                            ? AppColors.warning
                            : AppColors.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.darkTextPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Rect _computeGuideRect(Size viewport) {
    // A4 dikey optik çerçeveye uygun (~0.73 en/boy) dengeli kılavuz penceresi
    const double targetAspect = 0.73;
    final double availW = math.max(120.0, viewport.width - 44.0);
    final double availH = math.max(140.0, viewport.height - 96.0);

    double rectW = availW;
    double rectH = rectW / targetAspect;
    if (rectH > availH) {
      rectH = availH;
      rectW = rectH * targetAspect;
    }

    final double left = (viewport.width - rectW) / 2.0;
    final double top = ((viewport.height - rectH) / 2.0) + 16.0;
    return Rect.fromLTWH(left, top, rectW, rectH);
  }
}

class _CornerBracketsOverlayPainter extends CustomPainter {
  const _CornerBracketsOverlayPainter({
    required this.guideRect,
    required this.bracketColor,
    required this.isHighlighted,
  });

  final Rect guideRect;
  final Color bracketColor;
  final bool isHighlighted;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect fullRect = Offset.zero & size;
    final RRect cutout = RRect.fromRectAndRadius(
      guideRect,
      const Radius.circular(12),
    );

    // Dış karartma maskesi
    final Path maskPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(fullRect)
      ..addRRect(cutout);

    canvas.drawPath(
      maskPath,
      Paint()..color = Colors.black.withValues(alpha: 0.46),
    );

    // İnce iç çerçeve konturu
    canvas.drawRRect(
      cutout,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = bracketColor.withValues(alpha: isHighlighted ? 0.45 : 0.22),
    );

    // 4 köşe hizalama braketleri
    final double arm = math.min(guideRect.width, guideRect.height) * 0.11;
    const double radius = 12.0;
    final Paint bracketPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isHighlighted ? 4.0 : 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = bracketColor;

    final double l = guideRect.left;
    final double t = guideRect.top;
    final double r = guideRect.right;
    final double b = guideRect.bottom;

    // Sol Üst
    final Path tl = Path()
      ..moveTo(l, t + arm)
      ..lineTo(l, t + radius)
      ..arcToPoint(
        Offset(l + radius, t),
        radius: const Radius.circular(radius),
      )
      ..lineTo(l + arm, t);

    // Sağ Üst
    final Path tr = Path()
      ..moveTo(r - arm, t)
      ..lineTo(r - radius, t)
      ..arcToPoint(
        Offset(r, t + radius),
        radius: const Radius.circular(radius),
      )
      ..lineTo(r, t + arm);

    // Sağ Alt
    final Path br = Path()
      ..moveTo(r, b - arm)
      ..lineTo(r, b - radius)
      ..arcToPoint(
        Offset(r - radius, b),
        radius: const Radius.circular(radius),
      )
      ..lineTo(r - arm, b);

    // Sol Alt
    final Path bl = Path()
      ..moveTo(l + arm, b)
      ..lineTo(l + radius, b)
      ..arcToPoint(
        Offset(l, b - radius),
        radius: const Radius.circular(radius),
      )
      ..lineTo(l, b - arm);

    canvas
      ..drawPath(tl, bracketPaint)
      ..drawPath(tr, bracketPaint)
      ..drawPath(br, bracketPaint)
      ..drawPath(bl, bracketPaint);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsOverlayPainter oldDelegate) {
    return oldDelegate.guideRect != guideRect ||
        oldDelegate.bracketColor != bracketColor ||
        oldDelegate.isHighlighted != isHighlighted;
  }
}
