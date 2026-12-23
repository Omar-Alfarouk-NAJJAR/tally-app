import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/exceptions/template_in_use_exception.dart';
import '../../domain/models/template/optical_template_map.dart';
import '../../domain/repositories/template_repository.dart';
import '../data_sources/local/app_database.dart';
import '../data_sources/local/local_database_contract.dart';

/// Optik form şablonlarını yerel SQLite `templates` tablosunda kalıcı olarak
/// saklayan [TemplateRepository] uygulaması.
class SqliteTemplateRepository extends ChangeNotifier
    implements TemplateRepository {
  /// Verilen [AppDatabase] üzerinden yeni bir [SqliteTemplateRepository.new] oluşturur.
  SqliteTemplateRepository({required AppDatabase appDatabase})
    : _appDatabase = appDatabase; // ignore: prefer_initializing_formals

  final AppDatabase _appDatabase;

  /// Yedekten geri yükleme sonrasında tüm dinleyicileri bilgilendirir.
  void notifyExternalReload() {
    notifyListeners();
  }

  @override
  Future<List<OpticalTemplateMap>> getAllTemplates({
    bool oldestFirst = false,
  }) async {
    final Database db = await _appDatabase.database;
    final String order = oldestFirst ? 'created_at ASC' : 'created_at DESC';
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableTemplates,
      orderBy: order,
    );

    return rows.map(_rowToTemplate).toList(growable: false);
  }

  @override
  Future<OpticalTemplateMap?> getTemplateById(String id) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableTemplates,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _rowToTemplate(rows.first);
  }

  @override
  Future<void> saveTemplate(OpticalTemplateMap template) async {
    final Database db = await _appDatabase.database;

    final DateTime now = DateTime.now().toUtc();
    final OpticalTemplateMap updated = template.copyWith(
      updatedAt: now,
      isSynced: false,
    );

    await db.insert(
      LocalDatabaseContract.tableTemplates,
      <String, Object?>{
        'id': updated.id,
        'name': updated.name,
        'config_json': updated.toJsonString(),
        'created_at': updated.createdAt.toUtc().toIso8601String(),
        'updated_at': updated.updatedAt.toUtc().toIso8601String(),
        LocalDatabaseContract.columnIsSynced: 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  @override
  Future<void> deleteTemplate(String id) async {
    final Database db = await _appDatabase.database;

    // Bu şablona bağlı en az bir sınav varsa veri bütünlüğünü korumak için silmeyi engelle.
    final List<Map<String, Object?>> linkedExams = await db.query(
      LocalDatabaseContract.tableExams,
      columns: <String>['title'],
      where: 'template_id = ?',
      whereArgs: <Object?>[id],
      orderBy: 'created_at DESC',
    );
    if (linkedExams.isNotEmpty) {
      final List<String> titles = linkedExams
          .map((Map<String, Object?> r) => r['title'] as String)
          .toList(growable: false);
      throw TemplateInUseException(titles);
    }

    final int count = await db.delete(
      LocalDatabaseContract.tableTemplates,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (count > 0) {
      notifyListeners();
    }
  }

  @override
  Future<List<OpticalTemplateMap>> getUnsyncedTemplates() async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableTemplates,
      where: '${LocalDatabaseContract.columnIsSynced} = 0',
      orderBy: 'created_at ASC',
    );
    return rows.map(_rowToTemplate).toList(growable: false);
  }

  OpticalTemplateMap _rowToTemplate(Map<String, Object?> row) {
    final OpticalTemplateMap parsed = OpticalTemplateMap.fromJsonString(
      row['config_json'] as String,
    );
    return parsed.copyWith(
      id: row['id'] as String,
      name: row['name'] as String,
      isSynced: ((row[LocalDatabaseContract.columnIsSynced] as int?) ?? 0) == 1,
    );
  }
}
