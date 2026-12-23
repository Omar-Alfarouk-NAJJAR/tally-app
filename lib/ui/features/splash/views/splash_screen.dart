import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_logo_mark.dart';

/// Uygulama açılışında gösterilen sakin, düz (flat) ve minimal karşılama ekranı.
///
/// Mor/neon geçişler veya ağır animasyonlar yerine optik form referans
/// noktalarından esinlenen geometrik [TallyLogoMark] sembolünü ve ince bir
/// ilerleme çizgisini gösterir.
class SplashScreen extends StatefulWidget {
  /// Yeni bir [SplashScreen.new] oluşturur.
  const SplashScreen({
    super.key,
    required this.onInitializationComplete,
    this.displayDuration = const Duration(milliseconds: 1150),
  });

  /// Açılış süresi tamamlandığında ana kabuğa geçişi tetikleyen geri çağırma.
  final VoidCallback onInitializationComplete;

  /// Açılış ekranının ekranda kalacağı süre.
  final Duration displayDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..forward();

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );

    _navigationTimer = Timer(widget.displayDuration, () {
      if (mounted) {
        widget.onInitializationComplete();
      }
    });
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const TallyLogoMark(size: 56),
                  const SizedBox(height: 20),
                  Text(
                    AppConstants.appName,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppConstants.appTagline,
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: 120,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        minHeight: 2,
                        color: AppColors.accent,
                        backgroundColor: theme.dividerColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
