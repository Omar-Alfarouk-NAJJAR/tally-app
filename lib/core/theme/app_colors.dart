import 'package:material_ui/material_ui.dart';

/// Notion ve Linear arayüzlerinden ilham alan, sakin ve düz (flat) renk paleti.
///
/// Mor/neon geçişler veya ağır gölgeler içermez; tek bir sakin vurgu rengi
/// olarak Orman Zümrüdü (`#10B981`) kullanır.
abstract final class AppColors {
  // --- Vurgu Rengi (Forest Emerald) ---

  /// Ana vurgu rengi: Orman Zümrüdü (`#10B981`).
  static const Color accent = Color(0xFF10B981);

  /// Basılı veya vurgu üstü koyu zümrüt tonu (`#059669`).
  static const Color accentPressed = Color(0xFF059669);

  /// Açık temada seçili öğeler için yumuşak zümrüt arka plan tonu.
  static const Color accentSubtleLight = Color(0xFFE8F8F2);

  /// Koyu temada seçili öğeler için yumuşak zümrüt arka plan tonu.
  static const Color accentSubtleDark = Color(0xFF132A24);

  // --- Açık Tema (Light Mode) Yüzey ve Metin Renkleri ---

  /// Açık tema ana sayfa arka planı (`#F8F9FA`).
  static const Color lightBackground = Color(0xFFF8F9FA);

  /// Açık tema birincil kart ve üst bar yüzeyi (`#FFFFFF`).
  static const Color lightSurface = Color(0xFFFFFFFF);

  /// Açık tema ikincil/gömülü yüzey rengi (`#F1F3F5`).
  static const Color lightSurfaceMuted = Color(0xFFF1F3F5);

  /// Açık tema 1 piksellik ince ayırıcı kenarlık rengi (`#E4E7EB`).
  static const Color lightBorder = Color(0xFFE4E7EB);

  /// Açık tema birincil mürekkep/metin rengi (`#111827`).
  static const Color lightTextPrimary = Color(0xFF111827);

  /// Açık tema ikincil açıklama metni rengi (`#5F6672`).
  static const Color lightTextSecondary = Color(0xFF5F6672);

  /// Açık tema soluk ipucu/devre dışı metin rengi (`#9AA1AC`).
  static const Color lightTextTertiary = Color(0xFF9AA1AC);

  // --- Koyu Tema (Dark Mode) Yüzey ve Metin Renkleri ---

  /// Koyu tema mat arduvaz ana arka planı (`#141619`).
  static const Color darkBackground = Color(0xFF141619);

  /// Koyu tema birincil kart ve üst bar yüzeyi (`#1B1E23`).
  static const Color darkSurface = Color(0xFF1B1E23);

  /// Koyu tema ikincil/gömülü yüzey rengi (`#22262D`).
  static const Color darkSurfaceMuted = Color(0xFF22262D);

  /// Koyu tema 1 piksellik ince ayırıcı kenarlık rengi (`#2B3039`).
  static const Color darkBorder = Color(0xFF2B3039);

  /// Koyu tema birincil metin rengi (`#F1F3F5`).
  static const Color darkTextPrimary = Color(0xFFF1F3F5);

  /// Koyu tema ikincil açıklama metni rengi (`#9AA1AC`).
  static const Color darkTextSecondary = Color(0xFF9AA1AC);

  /// Koyu tema soluk ipucu/devre dışı metin rengi (`#68707C`).
  static const Color darkTextTertiary = Color(0xFF68707C);

  // --- Anlamsal Durum Renkleri ---

  /// Uyarı durumları için sakin kehribar tonu.
  static const Color warning = Color(0xFFD97706);

  /// Hata durumları için sakin mercan kırmızısı.
  static const Color error = Color(0xFFDC2626);
}
