import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Durum bilgisi veya özellik etiketi göstermek için kullanılan minimal rozet.
class TallyBadge extends StatelessWidget {
  /// Yeni bir [TallyBadge.new] oluşturur.
  const TallyBadge({
    super.key,
    required this.label,
    this.isAccent = false,
    this.leadingDot = false,
    this.leadingIcon,
    this.compact = false,
  });

  /// Rozet üzerinde gösterilecek kısa metin.
  final String label;

  /// Vurgu rengi ([AppColors.accent]) tonunda gösterilip gösterilmeyeceği.
  final bool isAccent;

  /// Metnin solunda küçük bir durum noktası gösterilip gösterilmeyeceği.
  final bool leadingDot;

  /// Metnin solunda gösterilecek isteğe bağlı küçük simge.
  final IconData? leadingIcon;

  /// AppBar gibi dar yatay alanlar için hafifçe sıkıştırılmış rozet modu.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    final Color bgColor = isAccent
        ? (isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight)
        : theme.colorScheme.surfaceContainerHighest;

    final Color borderColor = isAccent
        ? AppColors.accent.withValues(alpha: 0.35)
        : theme.dividerColor;

    final Color textColor = isAccent
        ? (isDark ? AppColors.accent : AppColors.accentPressed)
        : theme.colorScheme.onSurfaceVariant;

    final EdgeInsets padding = compact
        ? const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 5);
    final double dotSize = compact ? 5.0 : 6.0;
    final double gap = compact ? 4.5 : 6.0;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (leadingDot) ...<Widget>[
            Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: isAccent ? AppColors.accent : textColor,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: gap),
          ] else if (leadingIcon != null) ...<Widget>[
            Icon(
              leadingIcon,
              size: compact ? 12 : 13.5,
              color: textColor,
            ),
            SizedBox(width: gap),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor,
              fontSize: compact ? 10.5 : null,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
