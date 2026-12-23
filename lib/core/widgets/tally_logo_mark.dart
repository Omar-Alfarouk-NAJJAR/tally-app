import 'package:material_ui/material_ui.dart';

/// Uygulama genelinde (Açılış ekranı, üst çubuk ve Hakkında kartı) kullanılan
/// stilize yeşil-siyah `"T"` Tally marka sembolü.
class TallyLogoMark extends StatelessWidget {
  /// Belirtilen boyutta bir [TallyLogoMark.new] oluşturur.
  const TallyLogoMark({super.key, this.size = 44});

  /// Sembolün kare kenar uzunluğu (piksel).
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(color: theme.dividerColor, width: 1.0),
      ),
      child: Image.asset(
        'assets/images/tally_logo_mark.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
