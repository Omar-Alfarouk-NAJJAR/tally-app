/// Türkçe karakterlerin (`ç, ğ, ı, İ, ö, ş, ü, Ç, Ğ, I, Ö, Ş, Ü`) büyük/küçük harf
/// dönüşümlerini ve arama eşleştirmelerini doğru şekilde yapan yardımcı sınıf.
abstract final class TurkishStringUtils {
  /// Metni Türkçe kurallarına uygun olarak (`i -> İ`, `ı -> I`) büyük harfe çevirir.
  static String toUpperCaseTr(String input) {
    return input
        .replaceAll('i', 'İ')
        .replaceAll('ı', 'I')
        .replaceAll('ç', 'Ç')
        .replaceAll('ğ', 'Ğ')
        .replaceAll('ö', 'Ö')
        .replaceAll('ş', 'Ş')
        .replaceAll('ü', 'Ü')
        .toUpperCase();
  }

  /// Metni Türkçe kurallarına uygun olarak (`İ -> i`, `I -> ı`) küçük harfe çevirir.
  static String toLowerCaseTr(String input) {
    return input
        .replaceAll('\u0307', '')
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .replaceAll('Ç', 'ç')
        .replaceAll('Ğ', 'ğ')
        .replaceAll('Ö', 'ö')
        .replaceAll('Ş', 'ş')
        .replaceAll('Ü', 'ü')
        .toLowerCase();
  }
}
