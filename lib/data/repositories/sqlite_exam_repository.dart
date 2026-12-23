import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/models/exam/exam.dart';
import '../../domain/models/exam/student_exam_result.dart';
import '../../domain/repositories/exam_repository.dart';
import '../data_sources/local/app_database.dart';
import '../data_sources/local/local_database_contract.dart';

/// Sınavları ve okunan öğrenci sonuçlarını yerel SQLite `exams` ve
/// `student_results` tablolarında kalıcı olarak saklayan depo sınıfı.
class SqliteExamRepository extends ChangeNotifier implements ExamRepository {
  /// Verilen [AppDatabase] ile yeni bir [SqliteExamRepository.new] oluşturur.
  SqliteExamRepository({required AppDatabase appDatabase})
    : _appDatabase = appDatabase; // ignore: prefer_initializing_formals

  final AppDatabase _appDatabase;

  /// Yedekten geri yükleme sonrasında tüm dinleyicileri bilgilendirir.
  void notifyExternalReload() {
    notifyListeners();
  }

  @override
  Future<List<Exam>> getAllExams() async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableExams,
      orderBy: 'created_at DESC',
    );
    return rows.map(Exam.fromMap).toList(growable: false);
  }

  @override
  Future<Exam?> getExamById(String id) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableExams,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Exam.fromMap(rows.first);
  }

  @override
  Future<List<Exam>> getExamsByTemplateId(String templateId) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableExams,
      where: 'template_id = ?',
      whereArgs: <Object?>[templateId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Exam.fromMap).toList(growable: false);
  }

  @override
  Future<void> saveExam(Exam exam) async {
    final Database db = await _appDatabase.database;
    final Exam updated = exam.copyWith(
      updatedAt: DateTime.now().toUtc(),
      isSynced: false,
    );
    await db.insert(
      LocalDatabaseContract.tableExams,
      updated.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  @override
  Future<void> deleteExam(String id) async {
    final Database db = await _appDatabase.database;
    await db.delete(
      LocalDatabaseContract.tableStudentResults,
      where: 'exam_id = ?',
      whereArgs: <Object?>[id],
    );
    final int deleted = await db.delete(
      LocalDatabaseContract.tableExams,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (deleted > 0) {
      notifyListeners();
    }
  }

  @override
  Future<List<StudentExamResult>> getResultsForExam(String examId) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableStudentResults,
      where: 'exam_id = ?',
      whereArgs: <Object?>[examId],
      orderBy: 'scanned_at DESC',
    );
    return rows.map(StudentExamResult.fromMap).toList(growable: false);
  }

  @override
  Future<StudentExamResult?> findResultByStudentNumber({
    required String examId,
    required String studentNumber,
  }) async {
    final Database db = await _appDatabase.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabaseContract.tableStudentResults,
      where: 'exam_id = ? AND student_number = ?',
      whereArgs: <Object?>[examId, studentNumber],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return StudentExamResult.fromMap(rows.first);
  }

  @override
  Future<void> saveStudentResult(StudentExamResult result) async {
    final Database db = await _appDatabase.database;
    await db.insert(
      LocalDatabaseContract.tableStudentResults,
      result.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  @override
  Future<void> deleteStudentResult(String resultId) async {
    final Database db = await _appDatabase.database;
    final int deleted = await db.delete(
      LocalDatabaseContract.tableStudentResults,
      where: 'id = ?',
      whereArgs: <Object?>[resultId],
    );
    if (deleted > 0) {
      notifyListeners();
    }
  }
}
