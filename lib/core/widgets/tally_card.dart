import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Gölgesiz, 1 piksellik ince kenarlıklı, insan elinden çıkmış hissi veren düz yüzey kartı.
class TallyCard extends StatelessWidget {
  /// Yeni bir [TallyCard.new] bileşeni oluşturur.
  const TallyCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.backgroundColor,
    this.borderColor,
    this.onTap,
  });

  /// Kartın içereceği alt bileşen.
  final Widget child;

  /// Kartın iç boşluk değeri.
  final EdgeInsetsGeometry padding;

  /// İsteğe bağlı özel arka plan rengi.
  final Color? backgroundColor;

  /// İsteğe bağlı özel kenarlık rengi.
  final Color? borderColor;

  /// Tıklanabilir kartlar için geri çağırma fonksiyonu.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color effectiveBg = backgroundColor ?? theme.colorScheme.surface;
    final Color effectiveBorder = borderColor ?? theme.dividerColor;
    final BorderRadius radius = BorderRadius.circular(AppTheme.borderRadius);

    final Widget content = Padding(padding: padding, child: child);

    return Material(
      color: effectiveBg,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: effectiveBorder, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(borderRadius: radius, onTap: onTap, child: content)
          : content,
    );
  }
}
