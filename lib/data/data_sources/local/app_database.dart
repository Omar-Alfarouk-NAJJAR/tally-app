import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'local_database_contract.dart';

/// Uygulamanın kalıcı yerel SQLite veritabanı bağlantısını, tablo şemalarını,
/// şema yükseltmelerini ve çevrimdışı yedekleme/geri yükleme dosya değişimini yönetir.
class AppDatabase {
  /// Uygulama dosya dizininde varsayılan veritabanı yöneticisi oluşturur.
  AppDatabase({String? customDatabasePath, DatabaseFactory? databaseFactory})
    : _customDatabasePath = customDatabasePath, // ignore: prefer_initializing_formals
      _databaseFactory = databaseFactory; // ignore: prefer_initializing_formals

  /// Birim testlerinde hazır (ör. bellek içi FFI) bir [Database] enjekte etmek için kullanılır.
  AppDatabase.fromDatabase(Database database)
    : _database = database,
      _customDatabasePath = null,
      _databaseFactory = null;

  final String? _customDatabasePath;
  final DatabaseFactory? _databaseFactory;
  Database? _database;

  DatabaseFactory get _resolvedFactory => _databaseFactory ?? databaseFactory;

  /// Açık SQLite [Database] örneğini döndürür; henüz açılmamışsa başlatır.
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Yerel veritabanı dosyasının tam dosya sistemi yolunu çözümler.
  Future<String> resolveDatabaseFilePath() async {
    if (_customDatabasePath != null) return _customDatabasePath;
    final String dbDir = await _resolvedFactory.getDatabasesPath();
    return p.join(dbDir, LocalDatabaseContract.databaseFileName);
  }

  /// Veritabanı şemasını verilen [db] üzerinde oluşturur (testlerde doğrudan çağrılabilir).
  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${LocalDatabaseContract.tableTemplates} (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        config_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        ${LocalDatabaseContract.columnIsSynced} INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${LocalDatabaseContract.tableExams} (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        template_id TEXT NOT NULL,
        scoring_mode TEXT NOT NULL,
        custom_points_per_question REAL NOT NULL DEFAULT 5.0,
        wrong_penalty_ratio INTEGER NOT NULL DEFAULT 0,
        answer_keys_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        ${LocalDatabaseContract.columnIsSynced} INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${LocalDatabaseContract.tableStudentResults} (
        id TEXT PRIMARY KEY,
        exam_id TEXT NOT NULL,
        student_number TEXT NOT NULL,
        student_name TEXT NOT NULL,
        booklet_type TEXT NOT NULL,
        answers_json TEXT NOT NULL,
        correct_count INTEGER NOT NULL,
        wrong_count INTEGER NOT NULL,
        blank_count INTEGER NOT NULL,
        net_score REAL NOT NULL,
        final_score REAL NOT NULL,
        scanned_at TEXT NOT NULL,
        ${LocalDatabaseContract.columnIsSynced} INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (exam_id) REFERENCES ${LocalDatabaseContract.tableExams}(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_student_results_exam_id
      ON ${LocalDatabaseContract.tableStudentResults}(exam_id)
    ''');
  }

  /// Mevcut bir veritabanını önceki sürümlerden güncel sürüme güvenle yükseltir.
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    await createSchema(db);
    if (oldVersion < 2) {
      await db.delete(
        LocalDatabaseContract.tableTemplates,
        where: 'id IN (?, ?)',
        whereArgs: <Object?>['tpl_a4_40q_tr', 'tpl_png_20q_quiz'],
      );
    }
    if (oldVersion < 3) {
      await _migrateTemplatesRemoveTemplateCodeColumn(db);
    }
  }

  static Future<void> _migrateTemplatesRemoveTemplateCodeColumn(
    Database db,
  ) async {
    final List<Map<String, Object?>> info = await db.rawQuery(
      'PRAGMA table_info(${LocalDatabaseContract.tableTemplates})',
    );
    final bool hasLegacyCodeCol = info.any(
      (Map<String, Object?> col) => col['name'] == 'template_code',
    );
    if (!hasLegacyCodeCol) return;

    await db.transaction((Transaction txn) async {
      await txn.execute('''
        CREATE TABLE templates_v3_new (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          config_json TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          ${LocalDatabaseContract.columnIsSynced} INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await txn.execute('''
        INSERT INTO templates_v3_new (id, name, config_json, created_at, updated_at, ${LocalDatabaseContract.columnIsSynced})
        SELECT id, name, config_json, created_at, updated_at, ${LocalDatabaseContract.columnIsSynced}
        FROM ${LocalDatabaseContract.tableTemplates}
      ''');

      await txn.execute(
        'DROP TABLE ${LocalDatabaseContract.tableTemplates}',
      );
      await txn.execute(
        'ALTER TABLE templates_v3_new RENAME TO ${LocalDatabaseContract.tableTemplates}',
      );
    });
  }

  Future<Database> _initDatabase() async {
    final String dbPath = await resolveDatabaseFilePath();

    return _resolvedFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: LocalDatabaseContract.databaseVersion,
        onConfigure: (Database db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (Database db, int version) async {
          await createSchema(db);
        },
        onUpgrade: upgradeSchema,
      ),
    );
  }

  /// Kalıcı veritabanındaki tüm bekleyen yazmaları diske işler ve ham `.db` baytlarını döndürür.
  Future<Uint8List> exportDatabaseBytes() async {
    final Database db = await database;
    try {
      await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    } catch (_) {
      // WAL modunda olmayan derlemelerde güvenle yoksayılır.
    }

    final String dbPath = await resolveDatabaseFilePath();
    final File dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      throw StateError('Yerel veritabanı dosyası bulunamadı.');
    }
    return dbFile.readAsBytes();
  }

  /// Doğrulanmış bir yedek veritabanı bayt dizisini mevcut veritabanının yerine yazar
  /// ve bağlantıyı güncel şemayla yeniden açar.
  Future<void> replaceDatabaseBytes(Uint8List validatedBytes) async {
    await close();

    final String dbPath = await resolveDatabaseFilePath();
    final File targetFile = File(dbPath);
    await targetFile.parent.create(recursive: true);

    // Eski WAL / SHM günlük dosyaları varsa kalıntı bırakmamak için temizlenir.
    final File walFile = File('$dbPath-wal');
    final File shmFile = File('$dbPath-shm');
    if (await walFile.exists()) {
      await walFile.delete();
    }
    if (await shmFile.exists()) {
      await shmFile.delete();
    }

    await targetFile.writeAsBytes(validatedBytes, flush: true);
    _database = await _initDatabase();
  }

  /// Açık olan veritabanı bağlantısını güvenli biçimde kapatır.
  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
