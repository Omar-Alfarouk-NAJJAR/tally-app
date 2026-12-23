import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../../data_sources/local/app_database.dart';
import '../../data_sources/local/local_database_contract.dart';

/// Yedekleme veya geri yükleme sırasında kullanıcıya gösterilecek Türkçe hata.
class BackupException implements Exception {
  /// Yeni bir [BackupException.new] oluşturur.
  const BackupException(this.message);

  /// Kullanıcıya gösterilecek sade Türkçe hata açıklaması.
  final String message;

  @override
  String toString() => message;
}

/// Doğrulanmış bir Tally SQLite yedek dosyasının özet bilgilerini ve baytlarını tutar.
@immutable
class ValidatedBackupPayload {
  /// Yeni bir [ValidatedBackupPayload.new] oluşturur.
  const ValidatedBackupPayload({
    required this.fileName,
    required this.bytes,
    required this.templateCount,
    required this.examCount,
    required this.resultCount,
  });

  /// Seçilen yedek dosyasının adı.
  final String fileName;

  /// Doğrulanmış SQLite dosya baytları.
  final Uint8List bytes;

  /// Yedek içindeki optik form şablonu sayısı.
  final int templateCount;

  /// Yedek içindeki sınav sayısı.
  final int examCount;

  /// Yedek içindeki öğrenci sonucu sayısı.
  final int resultCount;
}

/// İnternet bağlantısı gerektirmeden yerel SQLite veritabanını zaman damgalı
/// `.db` dosyası olarak dışa aktaran, doğrulayan ve geri yükleyen servis.
class DatabaseBackupService {
  /// Yeni bir [DatabaseBackupService.new] oluşturur.
  DatabaseBackupService({
    required AppDatabase appDatabase,
    VoidCallback? onDatabaseRestored,
    DatabaseFactory? databaseFactory,
    Future<fs.XFile?> Function()? pickFileOverride,
  }) : _appDatabase = appDatabase, // ignore: prefer_initializing_formals
       _onDatabaseRestored = onDatabaseRestored, // ignore: prefer_initializing_formals
       _databaseFactory = databaseFactory, // ignore: prefer_initializing_formals
       _pickFileOverride = pickFileOverride; // ignore: prefer_initializing_formals

  static const List<int> _sqliteMagicHeader = <int>[
    0x53, // S
    0x51, // Q
    0x4C, // L
    0x69, // i
    0x74, // t
    0x65, // e
    0x20, // ' '
    0x66, // f
    0x6F, // o
    0x72, // r
    0x6D, // m
    0x61, // a
    0x74, // t
    0x20, // ' '
    0x33, // 3
    0x00, // \0
  ];

  final AppDatabase _appDatabase;
  final VoidCallback? _onDatabaseRestored;
  final DatabaseFactory? _databaseFactory;
  final Future<fs.XFile?> Function()? _pickFileOverride;

  DatabaseFactory get _resolvedFactory => _databaseFactory ?? databaseFactory;

  /// `tally_backup_YYYYMMDD_HHMM.db` biçiminde zaman damgalı yedek dosya adı üretir.
  static String buildTimestampedFileName([DateTime? timestamp]) {
    final DateTime dt = (timestamp ?? DateTime.now()).toLocal();
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return 'tally_backup_$y$m${d}_$hh$mm.db';
  }

  /// Yerel SQLite veritabanını zaman damgalı `.db` dosyası olarak cihaza kaydeder
  /// ve kaydedilen tam dosya yolunu döndürür.
  Future<String> saveBackupToDevice({
    Directory? overrideDirectory,
    DateTime? timestamp,
  }) async {
    final Uint8List dbBytes = await _exportSafeBytes();
    final String fileName = buildTimestampedFileName(timestamp);

    if (overrideDirectory != null) {
      await overrideDirectory.create(recursive: true);
      final File out = _resolveUniqueDbFile(overrideDirectory, fileName);
      await out.writeAsBytes(dbBytes, flush: true);
      return out.path;
    }

    // Masaüstü platformlarda yerel "Farklı Kaydet" diyaloğu destekleniyorsa kullanılır.
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      try {
        final fs.FileSaveLocation? saveLoc = await fs.getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const <fs.XTypeGroup>[
            fs.XTypeGroup(
              label: 'Tally Veritabanı Yedeği (.db)',
              extensions: <String>['db'],
            ),
          ],
        );
        if (saveLoc != null && saveLoc.path.isNotEmpty) {
          final File target = File(saveLoc.path);
          await target.parent.create(recursive: true);
          await target.writeAsBytes(dbBytes, flush: true);
          return target.path;
        }
      } catch (_) {
        // Diyalog desteklenmiyorsa standart İndirilenler klasörüne düşülür.
      }
    }

    final List<Directory> candidateDirs = await _resolveBackupDirectories();
    Object? lastError;
    for (final Directory dir in candidateDirs) {
      try {
        await dir.create(recursive: true);
        final File target = _resolveUniqueDbFile(dir, fileName);
        await target.writeAsBytes(dbBytes, flush: true);
        return target.path;
      } catch (e) {
        lastError = e;
      }
    }

    throw BackupException(
      'Yedek dosyası cihaza kaydedilemedi (${lastError ?? "depolama erişimi yok"}).',
    );
  }

  /// Yerel SQLite veritabanını zaman damgalı `.db` dosyası olarak sistem paylaşım menüsüyle paylaşır.
  Future<void> shareBackup({DateTime? timestamp}) async {
    final Uint8List dbBytes = await _exportSafeBytes();
    final String fileName = buildTimestampedFileName(timestamp);
    final Directory tempDir = await getTemporaryDirectory();
    final File tempFile = File(p.join(tempDir.path, fileName));
    await tempFile.writeAsBytes(dbBytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <fs.XFile>[
          fs.XFile(tempFile.path, mimeType: 'application/octet-stream'),
        ],
        subject: 'Tally Veritabanı Yedeği ($fileName)',
      ),
    );
  }

  /// Kullanıcının dosya seçiciden bir `.db` yedek dosyası seçmesini sağlar ve doğrular.
  ///
  /// Kullanıcı dosya seçmeden vazgeçerse `null` döner; dosya geçersizse [BackupException] fırlatır.
  Future<ValidatedBackupPayload?> pickAndValidateBackup() async {
    final fs.XFile? picked = _pickFileOverride != null
        ? await _pickFileOverride()
        : await fs.openFile();
    if (picked == null) return null;

    final Uint8List bytes = await picked.readAsBytes();
    return validateBackupBytes(
      bytes: bytes,
      fileName: picked.name.isEmpty ? 'tally_backup.db' : picked.name,
    );
  }

  /// Verilen [bytes] verisinin bozulmamış ve tüm Tally tablolarını (`templates`,
  /// `exams`, `student_results`) barındıran geçerli bir SQLite veritabanı olduğunu doğrular.
  Future<ValidatedBackupPayload> validateBackupBytes({
    required Uint8List bytes,
    String fileName = 'tally_backup.db',
  }) async {
    if (bytes.length < 100 || !_hasSqliteHeader(bytes)) {
      throw const BackupException(
        'Seçilen dosya geçerli bir SQLite veritabanı yedeği değil. Lütfen Tally tarafından oluşturulmuş bir .db dosyası seçin.',
      );
    }

    final Directory tempRoot = await Directory.systemTemp.createTemp(
      'tally_validate_db_',
    );
    final String tempDbPath = p.join(tempRoot.path, 'candidate.db');
    Database? candidateDb;

    try {
      await File(tempDbPath).writeAsBytes(bytes, flush: true);
      candidateDb = await _resolvedFactory.openDatabase(
        tempDbPath,
        options: OpenDatabaseOptions(readOnly: true),
      );

      final List<Map<String, Object?>> quickCheck = await candidateDb.rawQuery(
        'PRAGMA quick_check',
      );
      final String integrity =
          (quickCheck.isNotEmpty ? quickCheck.first.values.first : null)
              ?.toString()
              .toLowerCase() ??
          '';
      if (integrity != 'ok') {
        throw const BackupException(
          'Seçilen yedek dosyası bozulmuş görünüyor ve güvenliğiniz için yüklenmedi.',
        );
      }

      final List<Map<String, Object?>> tableRows = await candidateDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final Set<String> tables = tableRows
          .map((Map<String, Object?> r) => (r['name'] as String?) ?? '')
          .toSet();

      const List<String> requiredTables = <String>[
        LocalDatabaseContract.tableTemplates,
        LocalDatabaseContract.tableExams,
        LocalDatabaseContract.tableStudentResults,
      ];

      for (final String table in requiredTables) {
        if (!tables.contains(table)) {
          throw const BackupException(
            'Seçilen veritabanı Tally yedek yapısıyla uyumlu değil (gerekli tablolar eksik).',
          );
        }
      }

      final int templateCount =
          Sqflite.firstIntValue(
            await candidateDb.rawQuery(
              'SELECT COUNT(*) FROM ${LocalDatabaseContract.tableTemplates}',
            ),
          ) ??
          0;
      final int examCount =
          Sqflite.firstIntValue(
            await candidateDb.rawQuery(
              'SELECT COUNT(*) FROM ${LocalDatabaseContract.tableExams}',
            ),
          ) ??
          0;
      final int resultCount =
          Sqflite.firstIntValue(
            await candidateDb.rawQuery(
              'SELECT COUNT(*) FROM ${LocalDatabaseContract.tableStudentResults}',
            ),
          ) ??
          0;

      return ValidatedBackupPayload(
        fileName: fileName,
        bytes: bytes,
        templateCount: templateCount,
        examCount: examCount,
        resultCount: resultCount,
      );
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
        'Seçilen dosya okunamadı veya geçerli bir Tally yedeği değil.',
      );
    } finally {
      try {
        await candidateDb?.close();
      } catch (_) {}
      try {
        await tempRoot.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Doğrulanmış [payload] yedeğini aktif veritabanının üzerine yazar ve tüm
  /// bellek içi depo dinleyicilerini anında yeniler.
  Future<void> restoreValidatedBackup(ValidatedBackupPayload payload) async {
    try {
      await _appDatabase.replaceDatabaseBytes(payload.bytes);
      _onDatabaseRestored?.call();
    } catch (_) {
      throw const BackupException(
        'Yedek geri yüklenirken beklenmeyen bir hata oluştu.',
      );
    }
  }

  Future<Uint8List> _exportSafeBytes() async {
    try {
      return await _appDatabase.exportDatabaseBytes();
    } catch (_) {
      throw const BackupException(
        'Veritabanı yedeği hazırlanırken bir sorun oluştu.',
      );
    }
  }

  bool _hasSqliteHeader(Uint8List bytes) {
    if (bytes.length < _sqliteMagicHeader.length) return false;
    for (int i = 0; i < _sqliteMagicHeader.length; i++) {
      if (bytes[i] != _sqliteMagicHeader[i]) return false;
    }
    return true;
  }

  Future<List<Directory>> _resolveBackupDirectories() async {
    final List<Directory> dirs = <Directory>[];

    if (!kIsWeb && Platform.isAndroid) {
      dirs.add(Directory('/storage/emulated/0/Download'));
      dirs.add(Directory('/sdcard/Download'));
    }

    try {
      final Directory? downloads = await getDownloadsDirectory();
      if (downloads != null) {
        dirs.add(downloads);
      }
    } catch (_) {}

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final Directory? ext = await getExternalStorageDirectory();
        if (ext != null) {
          dirs.add(ext);
        }
      } catch (_) {}
    }

    final Directory docs = await getApplicationDocumentsDirectory();
    dirs.add(docs);
    return dirs;
  }

  File _resolveUniqueDbFile(Directory dir, String fileName) {
    final File direct = File(p.join(dir.path, fileName));
    if (!direct.existsSync()) return direct;

    final String stem = p.basenameWithoutExtension(fileName);
    final int sec = DateTime.now().second;
    return File(
      p.join(dir.path, '${stem}_${sec.toString().padLeft(2, '0')}.db'),
    );
  }
}
