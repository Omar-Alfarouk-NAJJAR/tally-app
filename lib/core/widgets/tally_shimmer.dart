import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Veri yüklenirken gösterilen sakin ve pürüzsüz iskelet (shimmer) bileşeni.
///
/// Parlak neon efektler yerine temanın yüzey tonları arasında yumuşak bir
/// opaklık dalgası kullanarak gözü yormayan bir yükleme durumu sunar.
class TallyShimmer extends StatefulWidget {
  /// Belirtilen boyutlarda bir [TallyShimmer.new] yükleme bloğu oluşturur.
  const TallyShimmer({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = AppTheme.borderRadius,
  });

  /// İskelet bloğunun genişliği.
  final double width;

  /// İskelet bloğunun yüksekliği.
  final double height;

  /// Köşe yuvarlaklığı yarıçapı.
  final double borderRadius;

  @override
  State<TallyShimmer> createState() => _TallyShimmerState();
}

class _TallyShimmerState extends State<TallyShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    // Göz yormayan sakin nefes alma (pulse) animasyonu tanımlanır.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _opacityAnimation = Tween<double>(
      begin: 0.42,
      end: 0.92,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color baseColor = Theme.of(
      context,
    ).colorScheme.surfaceContainerHighest;

    return FadeTransition(
      opacity: _opacityAnimation,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}
