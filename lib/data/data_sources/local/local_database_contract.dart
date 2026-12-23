/// Çevrimdışı öncelikli (Offline-First) SQLite tablolarının ve sütunlarının sabit tanımları.
abstract final class LocalDatabaseContract {
  /// Yerel SQLite veritabanı dosya adı.
  static const String databaseFileName = 'tally_offline.db';

  /// Yerel SQLite şema sürümü.
  static const int databaseVersion = 3;

  /// Optik form şablonları tablosu adı.
  static const String tableTemplates = 'templates';

  /// Sınavlar ve cevap anahtarları tablosu adı.
  static const String tableExams = 'exams';

  /// Puanlanmış öğrenci sınav sonuçları tablosu adı.
  static const String tableStudentResults = 'student_results';

  /// Tüm tablolarda ortak çevrimdışı senkronizasyon durumu sütunu (`0` veya `1`).
  static const String columnIsSynced = 'is_synced';
}
