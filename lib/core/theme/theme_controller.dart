import 'package:material_ui/material_ui.dart';

/// Uygulamanın Açık, Koyu ve Sistem tema modlarını yöneten denetleyici.
class ThemeController extends ChangeNotifier {
  /// Varsayılan tema moduyla yeni bir [ThemeController.new] oluşturur.
  ThemeController({ThemeMode initialMode = ThemeMode.light})
    : _themeMode = initialMode;

  ThemeMode _themeMode;

  /// Etkin olan tema modu.
  ThemeMode get themeMode => _themeMode;

  /// Tema modunu [mode] olarak günceller ve dinleyicileri bilgilendirir.
  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  /// Mevcut ekran parlaklığına ([currentBrightness]) göre Açık ve Koyu tema arasında geçiş yapar.
  void toggleBrightness(Brightness currentBrightness) {
    final ThemeMode nextMode = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    setThemeMode(nextMode);
  }
}
