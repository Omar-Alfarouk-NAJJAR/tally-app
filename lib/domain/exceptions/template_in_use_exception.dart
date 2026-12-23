/// Bir optik form şablonu en az bir sınavda kullanılırken silinmeye çalışıldığında
/// veri bütünlüğünü korumak amacıyla fırlatılan Domain hatası.
class TemplateInUseException implements Exception {
  /// Bağlı sınav başlıklarıyla ([linkedExamTitles]) yeni bir [TemplateInUseException.new] oluşturur.
  const TemplateInUseException(this.linkedExamTitles);

  /// Bu optik formu kullanan sınavların başlık listesi.
  final List<String> linkedExamTitles;

  /// Kullanıcıya doğrudan gösterilebilecek anlaşılır Türkçe açıklama metni.
  String get message {
    if (linkedExamTitles.isEmpty) {
      return 'Bu optik form mevcut bir sınavda kullanıldığı için silinemez. '
          'Önce bağlı sınavları silmeniz gerekir.';
    }
    final String quoted = linkedExamTitles
        .map((String t) => '• $t')
        .join('\n');
    return 'Bu optik form aşağıdaki sınav(lar) tarafından kullanıldığı için silinemez:\n\n'
        '$quoted\n\n'
        'Formu silebilmek için önce bağlı sınavları silmeniz gerekir.';
  }

  @override
  String toString() => message;
}
