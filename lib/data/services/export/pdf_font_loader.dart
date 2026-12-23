import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

/// Türkçe karakterleri (`Ç, Ğ, İ, I, Ö, Ş, Ü`) çevrimdışı ortamda eksiksiz
/// basabilmek için uygulama paketindeki gömülü yazı tiplerini yükler.
class PdfFontPair {
  /// Düzenli ve kalın yazı tipi çiftiyle bir [PdfFontPair.new] oluşturur.
  const PdfFontPair({required this.regular, required this.bold});

  /// Normal ağırlıktaki Unicode Türkçe destekli yazı tipi.
  final pw.Font regular;

  /// Kalın ağırlıktaki Unicode Türkçe destekli yazı tipi.
  final pw.Font bold;
}

/// PDF üretimi sırasında yazı tiplerini bellekte önbelleğe alarak yükleyen yardımcı sınıf.
class PdfFontLoader {
  PdfFontPair? _cachedFonts;

  /// Gömülü `Roboto-Regular.ttf` ve `Roboto-Bold.ttf` yazı tiplerini yükler.
  ///
  /// Birim test ortamında `rootBundle` erişilemezse doğrudan proje dizinindeki
  /// `assets/fonts/` klasöründen okur.
  Future<PdfFontPair> loadFonts() async {
    if (_cachedFonts != null) {
      return _cachedFonts!;
    }

    final ByteData regularData = await _loadFontByteData(
      'assets/fonts/Roboto-Regular.ttf',
    );
    final ByteData boldData = await _loadFontByteData(
      'assets/fonts/Roboto-Bold.ttf',
    );

    _cachedFonts = PdfFontPair(
      regular: pw.Font.ttf(regularData),
      bold: pw.Font.ttf(boldData),
    );
    return _cachedFonts!;
  }

  Future<ByteData> _loadFontByteData(String assetPath) async {
    try {
      final ByteData bundled = await rootBundle.load(assetPath);
      if (bundled.lengthInBytes > 0) {
        return bundled;
      }
    } catch (_) {
      // Birim testlerinde dosya sisteminden yedek okuma yapılır.
    }

    final File localFile = File(assetPath);
    final Uint8List bytes = await localFile.readAsBytes();
    return ByteData.sublistView(bytes);
  }
}
