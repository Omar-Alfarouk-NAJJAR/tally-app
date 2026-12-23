/// Optik form okuma sürecinde karşılaşılan kullanıcı dostu hataları temsil eder.
class OmrScanException implements Exception {
  /// Öğretmene doğrudan gösterilebilecek anlaşılır Türkçe [message] ile hata oluşturur.
  const OmrScanException(this.message);

  /// Kullanıcıya gösterilecek sade Türkçe açıklama.
  final String message;

  @override
  String toString() => message;
}
