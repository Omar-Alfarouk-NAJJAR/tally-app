import 'package:flutter/foundation.dart';

import '../models/exam/exam.dart';
import '../models/exam/student_exam_result.dart';

/// Sınavların, cevap anahtarlarının ve okunan öğrenci sonuçlarının kalıcı
/// olarak yönetilmesi için Domain depo sözleşmesi.
abstract interface class ExamRepository implements Listenable {
  /// Kayıtlı tüm sınavları döndürür.
  Future<List<Exam>> getAllExams();

  /// Belirtilen [id] değerine sahip sınavı döndürür; yoksa `null` döner.
  Future<Exam?> getExamById(String id);

  /// Belirtilen [templateId] optik formunu kullanan tüm sınavları döndürür.
  Future<List<Exam>> getExamsByTemplateId(String templateId);

  /// Yeni bir sınav kaydeder veya mevcut sınavı (ve cevap anahtarını) günceller.
  Future<void> saveExam(Exam exam);

  /// Belirtilen [id] değerine sahip sınavı ve ilişkili öğrenci sonuçlarını siler.
  Future<void> deleteExam(String id);

  /// Belirtilen [examId] sınavına ait tüm öğrenci okuma sonuçlarını getirir.
  Future<List<StudentExamResult>> getResultsForExam(String examId);

  /// Aynı sınav içinde verilen [studentNumber] daha önce okutulmuşsa kaydını döndürür.
  Future<StudentExamResult?> findResultByStudentNumber({
    required String examId,
    required String studentNumber,
  });

  /// Öğrencinin puanlanmış sınav sonucunu kaydeder veya günceller.
  Future<void> saveStudentResult(StudentExamResult result);

  /// Tek bir öğrenci sonuç kaydını siler.
  Future<void> deleteStudentResult(String resultId);
}
