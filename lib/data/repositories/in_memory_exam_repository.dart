import 'package:flutter/foundation.dart';

import '../../domain/models/exam/exam.dart';
import '../../domain/models/exam/student_exam_result.dart';
import '../../domain/repositories/exam_repository.dart';

/// Bileşen testleri için hızlı bellek içi [ExamRepository] uygulaması.
class InMemoryExamRepository extends ChangeNotifier implements ExamRepository {
  final Map<String, Exam> _exams = <String, Exam>{};
  final Map<String, StudentExamResult> _results = <String, StudentExamResult>{};

  @override
  Future<List<Exam>> getAllExams() async {
    final List<Exam> list = _exams.values.toList()
      ..sort((Exam a, Exam b) => b.createdAt.compareTo(a.createdAt));
    return List<Exam>.unmodifiable(list);
  }

  @override
  Future<Exam?> getExamById(String id) async => _exams[id];

  @override
  Future<List<Exam>> getExamsByTemplateId(String templateId) async {
    final List<Exam> list = _exams.values
        .where((Exam e) => e.templateId == templateId)
        .toList()
      ..sort((Exam a, Exam b) => b.createdAt.compareTo(a.createdAt));
    return List<Exam>.unmodifiable(list);
  }

  @override
  Future<void> saveExam(Exam exam) async {
    _exams[exam.id] = exam.copyWith(updatedAt: DateTime.now().toUtc());
    notifyListeners();
  }

  @override
  Future<void> deleteExam(String id) async {
    _results.removeWhere((_, StudentExamResult r) => r.examId == id);
    if (_exams.remove(id) != null) {
      notifyListeners();
    }
  }

  @override
  Future<List<StudentExamResult>> getResultsForExam(String examId) async {
    final List<StudentExamResult> list = _results.values
        .where((StudentExamResult r) => r.examId == examId)
        .toList()
      ..sort(
        (StudentExamResult a, StudentExamResult b) =>
            b.scannedAt.compareTo(a.scannedAt),
      );
    return List<StudentExamResult>.unmodifiable(list);
  }

  @override
  Future<StudentExamResult?> findResultByStudentNumber({
    required String examId,
    required String studentNumber,
  }) async {
    for (final StudentExamResult r in _results.values) {
      if (r.examId == examId && r.studentNumber == studentNumber) {
        return r;
      }
    }
    return null;
  }

  @override
  Future<void> saveStudentResult(StudentExamResult result) async {
    _results[result.id] = result;
    notifyListeners();
  }

  @override
  Future<void> deleteStudentResult(String resultId) async {
    if (_results.remove(resultId) != null) {
      notifyListeners();
    }
  }
}
