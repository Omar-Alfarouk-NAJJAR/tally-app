import 'package:material_ui/material_ui.dart';
import 'app.dart';
import 'data/data_sources/local/app_database.dart';
import 'data/repositories/sqlite_exam_repository.dart';
import 'data/repositories/sqlite_template_repository.dart';
import 'data/services/backup/database_backup_service.dart';

/// Tally çevrimdışı optik form okuyucu uygulamasının başlangıç noktası.
///
/// Kalıcı yerel SQLite veritabanı bağlantısını, gerçek SQLite depolarını ve
/// çevrimdışı yedekleme servisini oluşturarak uygulamaya enjekte eder.
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final AppDatabase appDatabase = AppDatabase();
  final SqliteTemplateRepository templateRepository = SqliteTemplateRepository(
    appDatabase: appDatabase,
  );
  final SqliteExamRepository examRepository = SqliteExamRepository(
    appDatabase: appDatabase,
  );
  final DatabaseBackupService backupService = DatabaseBackupService(
    appDatabase: appDatabase,
    onDatabaseRestored: () {
      templateRepository.notifyExternalReload();
      examRepository.notifyExternalReload();
    },
  );

  runApp(
    TallyApp(
      templateRepository: templateRepository,
      examRepository: examRepository,
      backupService: backupService,
    ),
  );
}
