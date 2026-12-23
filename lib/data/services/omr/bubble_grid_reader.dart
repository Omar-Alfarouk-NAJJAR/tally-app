import 'dart:math' as math;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../../domain/models/exam/exam.dart';
import '../../../domain/models/scan/bubble_read_status.dart';
import '../../../domain/models/template/booklet_type_section.dart';
import '../../../domain/models/template/bubble_coordinate.dart';
import '../../../domain/models/template/full_name_section.dart';
import '../../../domain/models/template/optical_template_map.dart';
import '../../../domain/models/template/questions_section.dart';
import '../../../domain/models/template/student_id_section.dart';

/// Taranan optik form önizlemesi üzerinde baloncukların vurgulanma tonu.
enum BubbleOverlayTone {
  /// Aktif sınav modunda cevap anahtarıyla eşleşen doğru cevap (Yeşil).
  correct,

  /// Öğrenci yanlış işaretlediğinde asıl doğru şıkkı gösteren ince referans halkası (İnce Yeşil).
  correctReference,

  /// Aktif sınav modunda yanlış şık veya geçersiz çift işaretleme (Kırmızı).
  wrong,

  /// Cevap anahtarı tanımsız soru veya kimlik alanı uyarısı (Kehribar / Turuncu).
  warning,

  /// Sınavsız Test Modunda veya kimlik alanlarında puanlama dışı nötr okuma tespiti (Mavi / Turkuaz).
  neutralDetected,
}

/// Görsel doğrulama katmanında çizilecek baloncuk vurgusu.
class BubbleOverlayMark {
  /// Yeni bir [BubbleOverlayMark.new] oluşturur.
  const BubbleOverlayMark({
    required this.centerX,
    required this.centerY,
    required this.radiusX,
    required this.radiusY,
    required this.tone,
  });

  /// Düzeltilmiş görüntü üzerindeki piksel X koordinatı.
  final int centerX;

  /// Düzeltilmiş görüntü üzerindeki piksel Y koordinatı.
  final int centerY;

  /// Çizilecek elips/çemberin yatay piksel yarıçapı.
  final int radiusX;

  /// Çizilecek elips/çemberin dikey piksel yarıçapı.
  final int radiusY;

  /// Baloncuk üzerine uygulanacak görsel değerlendirme tonu.
  final BubbleOverlayTone tone;
}

/// Düzeltilmiş görüntü üzerindeki tüm bölümlerin okunmuş ara çıktısını tutar.
class ParsedBubbleGridData {
  /// Yeni bir [ParsedBubbleGridData.new] oluşturur.
  const ParsedBubbleGridData({
    required this.studentId,
    required this.hasStudentIdWarning,
    required this.answers,
    required this.overlayMarks,
    this.bookletType,
    this.bookletStatus,
    this.fullName,
  });

  /// Çözümlenen öğrenci numarası metni.
  final String studentId;

  /// Öğrenci numarasında boş veya hatalı hane olup olmadığı.
  final bool hasStudentIdWarning;

  /// Varsa tespit edilen kitapçık türü.
  final String? bookletType;

  /// Varsa kitapçık alanının okunma durumu.
  final BubbleGroupStatus? bookletStatus;

  /// Varsa çözümlenen Türkçe Ad - Soyad metni.
  final String? fullName;

  /// Soruların okunmuş cevap listesi.
  final List<DetectedQuestionAnswer> answers;

  /// Önizleme görseli üzerine çizilecek renk kodlu baloncuk işaretleri.
  final List<BubbleOverlayMark> overlayMarks;
}

/// Kırılgan sabit eşikleme yerine her satır ve sütunun kendi kağıt arka planına
/// ve komşu boş baloncuklarına göre **bağıl koyuluk karşılaştırması** yapan okuyucu.
///
/// Bu sayede hem dijital ortamda (ör. Paint ile) doldurulmuş tam siyah baloncuklar
/// hem de gerçek kurşun kalemle gölgeli çekilmiş fotoğraflar ~%100 doğrulukla okunur.
class BubbleGridReader {
  /// Yeni bir [BubbleGridReader.new] oluşturur.
  const BubbleGridReader({
    this.minFloorDarknessScore = 0.21,
    this.minRowRelativeDelta = 0.14,
  });

  /// Bir baloncuğun dolu kabul edilebilmesi için gereken en düşük taban koyuluk skoru.
  final double minFloorDarknessScore;

  /// Satır/sütun boş baloncuk ortalamasının üzerinde gereken en düşük bağıl koyuluk farkı.
  final double minRowRelativeDelta;

  /// Düzeltilmiş gri ([warpedGray]) matris üzerindeki tüm şablon alanlarını çözümler.
  ///
  /// [answerKeys] verildiğinde (Aktif Sınav Modu), soru baloncukları doğrudan
  /// cevap anahtarıyla karşılaştırılarak doğru şıklar yeşil, yanlış ve çift
  /// işaretlemeler kırmızı olarak vurgulanır. `null` bırakıldığında (Sınavsız
  /// Test Modu veya cevap anahtarı okutma), okunan şıklar nötr mavi/turkuaz
  /// renkle işaretlenir.
  ParsedBubbleGridData readAllSections({
    required cv.Mat warpedGray,
    required OpticalTemplateMap template,
    required double warpMargin,
    required double innerWidth,
    required double innerHeight,
    Map<String, Map<int, String>>? answerKeys,
  }) {
    final List<BubbleOverlayMark> overlayMarks = <BubbleOverlayMark>[];

    // 1. İsteğe Bağlı Öğrenci Numarası Okuması
    String studentId = '';
    bool idWarning = false;
    if (template.studentIdSection != null) {
      final (String parsedId, bool parsedWarning) = _readStudentId(
        gray: warpedGray,
        section: template.studentIdSection!,
        margin: warpMargin,
        innerW: innerWidth,
        innerH: innerHeight,
        marks: overlayMarks,
      );
      studentId = parsedId;
      idWarning = parsedWarning;
    }

    // 2. İsteğe Bağlı Kitapçık Türü Okuması (1..4 seçenek destekli)
    String? bookletType;
    BubbleGroupStatus? bookletStatus;
    if (template.bookletTypeSection != null) {
      final (String? detected, BubbleGroupStatus status) = _readBooklet(
        gray: warpedGray,
        section: template.bookletTypeSection!,
        margin: warpMargin,
        innerW: innerWidth,
        innerH: innerHeight,
        marks: overlayMarks,
      );
      bookletType = detected;
      bookletStatus = status;
    }

    // 3. İsteğe Bağlı 29 Harfli Türkçe Ad - Soyad Okuması
    String? fullName;
    if (template.fullNameSection != null) {
      fullName = _readFullName(
        gray: warpedGray,
        section: template.fullNameSection!,
        margin: warpMargin,
        innerW: innerWidth,
        innerH: innerHeight,
        marks: overlayMarks,
      );
    }

    // 4. Aktif sınav cevap anahtarı varsa ilgili kitapçığın anahtar haritası çözümlenir
    final bool isExamGradingMode = answerKeys != null;
    final Map<int, String>? activeAnswerKey = isExamGradingMode
        ? _resolveActiveAnswerKey(
            template: template,
            detectedBooklet: bookletType,
            answerKeys: answerKeys,
          )
        : null;

    // 5. Çoktan Seçmeli Soruların Okuması ve Renk Kodlu İşaretlenmesi
    final List<DetectedQuestionAnswer> answers = _readQuestions(
      gray: warpedGray,
      section: template.questionsSection,
      margin: warpMargin,
      innerW: innerWidth,
      innerH: innerHeight,
      marks: overlayMarks,
      isExamGradingMode: isExamGradingMode,
      activeAnswerKey: activeAnswerKey,
    );

    return ParsedBubbleGridData(
      studentId: studentId,
      hasStudentIdWarning: idWarning,
      bookletType: bookletType,
      bookletStatus: bookletStatus,
      fullName: fullName,
      answers: List<DetectedQuestionAnswer>.unmodifiable(answers),
      overlayMarks: List<BubbleOverlayMark>.unmodifiable(overlayMarks),
    );
  }

  Map<int, String>? _resolveActiveAnswerKey({
    required OpticalTemplateMap template,
    required String? detectedBooklet,
    required Map<String, Map<int, String>> answerKeys,
  }) {
    if (!template.hasBookletType) {
      final Map<int, String>? direct = answerKeys[Exam.defaultBookletKey];
      if (direct != null && direct.isNotEmpty) {
        return direct;
      }
      if (answerKeys.length == 1) {
        return answerKeys.values.first;
      }
      return direct;
    }

    final List<String> options = template.bookletTypeSection!.options;
    if (options.length == 1) {
      return answerKeys[options.first];
    }
    if (detectedBooklet != null &&
        detectedBooklet.isNotEmpty &&
        options.contains(detectedBooklet)) {
      return answerKeys[detectedBooklet];
    }
    return null;
  }

  (String, bool) _readStudentId({
    required cv.Mat gray,
    required StudentIdSection section,
    required double margin,
    required double innerW,
    required double innerH,
    required List<BubbleOverlayMark> marks,
  }) {
    final StringBuffer buffer = StringBuffer();
    bool hasWarning = false;

    for (final StudentIdColumn col in section.columns) {
      final _GroupEvaluation eval = _evaluateBubbleGroup(
        gray: gray,
        bubbles: col.bubbles,
        margin: margin,
        innerW: innerW,
        innerH: innerH,
      );

      if (eval.status == BubbleGroupStatus.marked &&
          eval.selectedBubble != null) {
        buffer.write(eval.selectedBubble!.bubble.label);
        marks.add(
          _toOverlayMark(
            eval.selectedBubble!,
            tone: BubbleOverlayTone.neutralDetected,
          ),
        );
      } else if (eval.status == BubbleGroupStatus.multipleMarks) {
        buffer.write('?');
        hasWarning = true;
        for (final _MeasuredBubble mb in eval.markedBubbles) {
          marks.add(_toOverlayMark(mb, tone: BubbleOverlayTone.wrong));
        }
      } else {
        buffer.write('-');
        hasWarning = true;
      }
    }

    return (buffer.toString(), hasWarning);
  }

  (String?, BubbleGroupStatus) _readBooklet({
    required cv.Mat gray,
    required BookletTypeSection section,
    required double margin,
    required double innerW,
    required double innerH,
    required List<BubbleOverlayMark> marks,
  }) {
    final _GroupEvaluation eval = _evaluateBubbleGroup(
      gray: gray,
      bubbles: section.bubbles,
      margin: margin,
      innerW: innerW,
      innerH: innerH,
    );

    if (eval.status == BubbleGroupStatus.marked &&
        eval.selectedBubble != null) {
      marks.add(
        _toOverlayMark(
          eval.selectedBubble!,
          tone: BubbleOverlayTone.neutralDetected,
        ),
      );
      return (eval.selectedBubble!.bubble.label, BubbleGroupStatus.marked);
    }

    if (eval.status == BubbleGroupStatus.multipleMarks) {
      for (final _MeasuredBubble mb in eval.markedBubbles) {
        marks.add(_toOverlayMark(mb, tone: BubbleOverlayTone.wrong));
      }
    }

    return (null, eval.status);
  }

  String _readFullName({
    required cv.Mat gray,
    required FullNameSection section,
    required double margin,
    required double innerW,
    required double innerH,
    required List<BubbleOverlayMark> marks,
  }) {
    final List<String> chars = <String>[];

    for (final CharacterGridColumn col in section.columns) {
      final _GroupEvaluation eval = _evaluateBubbleGroup(
        gray: gray,
        bubbles: col.bubbles,
        margin: margin,
        innerW: innerW,
        innerH: innerH,
      );

      if (eval.status == BubbleGroupStatus.marked &&
          eval.selectedBubble != null) {
        chars.add(eval.selectedBubble!.bubble.label);
        marks.add(
          _toOverlayMark(
            eval.selectedBubble!,
            tone: BubbleOverlayTone.neutralDetected,
          ),
        );
      } else if (eval.status == BubbleGroupStatus.multipleMarks) {
        chars.add('?');
        for (final _MeasuredBubble mb in eval.markedBubbles) {
          marks.add(_toOverlayMark(mb, tone: BubbleOverlayTone.wrong));
        }
      } else {
        chars.add(' ');
      }
    }

    return chars.join().trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  List<DetectedQuestionAnswer> _readQuestions({
    required cv.Mat gray,
    required QuestionsSection section,
    required double margin,
    required double innerW,
    required double innerH,
    required List<BubbleOverlayMark> marks,
    required bool isExamGradingMode,
    required Map<int, String>? activeAnswerKey,
  }) {
    final List<DetectedQuestionAnswer> results = <DetectedQuestionAnswer>[];

    for (final QuestionRowTemplate row in section.questions) {
      final _GroupEvaluation eval = _evaluateBubbleGroup(
        gray: gray,
        bubbles: row.options,
        margin: margin,
        innerW: innerW,
        innerH: innerH,
      );

      if (isExamGradingMode) {
        final String? correctOpt = activeAnswerKey?[row.questionNumber];
        switch (eval.status) {
          case BubbleGroupStatus.marked:
            final _MeasuredBubble? chosen = eval.selectedBubble;
            if (chosen != null) {
              if (correctOpt == null) {
                // Cevap anahtarında bu soru tanımlı değilse kesinlikle yeşil çizilmez.
                marks.add(
                  _toOverlayMark(chosen, tone: BubbleOverlayTone.warning),
                );
              } else if (chosen.bubble.label == correctOpt) {
                // Doğru cevap -> Yeşil halka
                marks.add(
                  _toOverlayMark(chosen, tone: BubbleOverlayTone.correct),
                );
              } else {
                // Yanlış cevap -> Öğrencinin işaretlediği şık Kırmızı, doğru şık ince Yeşil halka
                marks.add(
                  _toOverlayMark(chosen, tone: BubbleOverlayTone.wrong),
                );
                for (final _MeasuredBubble candidate in eval.allMeasured) {
                  if (candidate.bubble.label == correctOpt) {
                    marks.add(
                      _toOverlayMark(
                        candidate,
                        tone: BubbleOverlayTone.correctReference,
                      ),
                    );
                    break;
                  }
                }
              }
            }
          case BubbleGroupStatus.multipleMarks:
            // Çift işaretleme -> İşaretlenen tüm baloncuklar Kırmızı
            for (final _MeasuredBubble mb in eval.markedBubbles) {
              marks.add(_toOverlayMark(mb, tone: BubbleOverlayTone.wrong));
            }
          case BubbleGroupStatus.blank:
            // Boş bırakılan soru -> Kesinlikle yeşil çizilmez; işaretsiz bırakılır.
            break;
        }
      } else {
        // Sınavsız Test Modu veya Cevap Anahtarı Okutma (Doğru/Yanlış puanlaması yok)
        if (eval.status == BubbleGroupStatus.marked &&
            eval.selectedBubble != null) {
          marks.add(
            _toOverlayMark(
              eval.selectedBubble!,
              tone: BubbleOverlayTone.neutralDetected,
            ),
          );
        } else if (eval.status == BubbleGroupStatus.multipleMarks) {
          for (final _MeasuredBubble mb in eval.markedBubbles) {
            marks.add(_toOverlayMark(mb, tone: BubbleOverlayTone.wrong));
          }
        }
      }

      results.add(
        DetectedQuestionAnswer(
          questionNumber: row.questionNumber,
          status: eval.status,
          selectedOption: eval.selectedBubble?.bubble.label,
          markedOptions: eval.markedBubbles
              .map((_MeasuredBubble m) => m.bubble.label)
              .toList(growable: false),
          fillRatio: eval.maxScore,
        ),
      );
    }

    return results;
  }

  _GroupEvaluation _evaluateBubbleGroup({
    required cv.Mat gray,
    required List<BubbleCoordinate> bubbles,
    required double margin,
    required double innerW,
    required double innerH,
  }) {
    if (bubbles.isEmpty) {
      return const _GroupEvaluation(
        status: BubbleGroupStatus.blank,
        allMeasured: <_MeasuredBubble>[],
        markedBubbles: <_MeasuredBubble>[],
        maxScore: 0.0,
      );
    }

    final List<_MeasuredBubble> measured = bubbles
        .map(
          (BubbleCoordinate b) => _measureSingleBubbleGrayscale(
            gray: gray,
            bubble: b,
            margin: margin,
            innerW: innerW,
            innerH: innerH,
          ),
        )
        .toList(growable: false);

    // Tek seçenekli kitapçık ("A") özel durumu: doğrudan yerel kağıt arka planıyla karşılaştırılır.
    if (measured.length == 1) {
      final _MeasuredBubble single = measured.first;
      if (single.darknessScore >= 0.23) {
        return _GroupEvaluation(
          status: BubbleGroupStatus.marked,
          selectedBubble: single,
          allMeasured: measured,
          markedBubbles: <_MeasuredBubble>[single],
          maxScore: single.darknessScore,
        );
      }
      return _GroupEvaluation(
        status: BubbleGroupStatus.blank,
        allMeasured: measured,
        markedBubbles: const <_MeasuredBubble>[],
        maxScore: single.darknessScore,
      );
    }

    // Satır/sütun içindeki en açık yarının ortalaması alınarak boş baloncuk referansı bulunur.
    final List<_MeasuredBubble> sortedAsc = List<_MeasuredBubble>.of(measured)
      ..sort(
        (_MeasuredBubble a, _MeasuredBubble b) =>
            a.darknessScore.compareTo(b.darknessScore),
      );

    final int emptyRefCount = math.max(1, sortedAsc.length ~/ 2);
    double emptySum = 0.0;
    for (int i = 0; i < emptyRefCount; i++) {
      emptySum += sortedAsc[i].darknessScore;
    }
    // Tüm şıkların karalandığı durumlarda tabanın yapay yükselmemesi için 0.18 ile sınırlandırılır.
    final double rowBaseline = math.min(0.18, emptySum / emptyRefCount);
    final double dynamicThreshold = math.max(
      minFloorDarknessScore,
      rowBaseline + minRowRelativeDelta,
    );

    final double maxScore = sortedAsc.last.darknessScore;
    final List<_MeasuredBubble> candidates = measured
        .where((_MeasuredBubble m) => m.darknessScore >= dynamicThreshold)
        .toList(growable: false);

    if (candidates.isEmpty) {
      return _GroupEvaluation(
        status: BubbleGroupStatus.blank,
        allMeasured: measured,
        markedBubbles: const <_MeasuredBubble>[],
        maxScore: maxScore,
      );
    }

    if (candidates.length == 1) {
      return _GroupEvaluation(
        status: BubbleGroupStatus.marked,
        selectedBubble: candidates.first,
        allMeasured: measured,
        markedBubbles: candidates,
        maxScore: maxScore,
      );
    }

    // En koyu baloncuk, ikinciden belirgin şekilde baskınsa (silgi izi toleransı) tekil kabul edilir.
    final List<_MeasuredBubble> sortedDesc = List<_MeasuredBubble>.of(
      candidates,
    )..sort(
      (_MeasuredBubble a, _MeasuredBubble b) =>
          b.darknessScore.compareTo(a.darknessScore),
    );

    if (sortedDesc[0].darknessScore - sortedDesc[1].darknessScore >= 0.36 &&
        sortedDesc[1].darknessScore < 0.38) {
      return _GroupEvaluation(
        status: BubbleGroupStatus.marked,
        selectedBubble: sortedDesc.first,
        allMeasured: measured,
        markedBubbles: <_MeasuredBubble>[sortedDesc.first],
        maxScore: maxScore,
      );
    }

    return _GroupEvaluation(
      status: BubbleGroupStatus.multipleMarks,
      allMeasured: measured,
      markedBubbles: candidates,
      maxScore: maxScore,
    );
  }

  _MeasuredBubble _measureSingleBubbleGrayscale({
    required cv.Mat gray,
    required BubbleCoordinate bubble,
    required double margin,
    required double innerW,
    required double innerH,
  }) {
    final int cx = (margin + (bubble.centerX * innerW)).round();
    final int cy = (margin + (bubble.centerY * innerH)).round();
    final double fullRx = bubble.radiusX * innerW;
    final double fullRy = bubble.radiusY * innerH;
    final int dispRx = math.max(4, fullRx.round());
    final int dispRy = math.max(4, fullRy.round());

    // 1. Baloncuk çevresindeki kağıt beyazlığı referansı (gölge etkisini ortadan kaldırır)
    final int bgPadX = math.max(6, (fullRx * 1.65).round());
    final int bgPadY = math.max(6, (fullRy * 1.65).round());
    final int bgL = (cx - bgPadX).clamp(0, gray.cols - 1);
    final int bgT = (cy - bgPadY).clamp(0, gray.rows - 1);
    final int bgR = (cx + bgPadX + 1).clamp(bgL + 1, gray.cols);
    final int bgB = (cy + bgPadY + 1).clamp(bgT + 1, gray.rows);

    final cv.Rect bgRect = cv.Rect(bgL, bgT, bgR - bgL, bgB - bgT);
    final cv.Mat bgRoi = gray.region(bgRect);
    final (
      _,
      double maxPaperVal,
      cv.Point minLoc,
      cv.Point maxLoc,
    ) = cv.minMaxLoc(bgRoi);
    minLoc.dispose();
    maxLoc.dispose();
    bgRoi.dispose();
    bgRect.dispose();

    final double localWhite = maxPaperVal.clamp(120.0, 255.0);

    // 2. Dış çember halkasına değmeyen %70'lik iç eliptik çekirdek örneklenir.
    final int coreRx = math.max(2, (fullRx * 0.70).round());
    final int coreRy = math.max(2, (fullRy * 0.70).round());

    final int left = (cx - coreRx).clamp(0, gray.cols - 1);
    final int top = (cy - coreRy).clamp(0, gray.rows - 1);
    final int right = (cx + coreRx + 1).clamp(left + 1, gray.cols);
    final int bottom = (cy + coreRy + 1).clamp(top + 1, gray.rows);
    final int w = right - left;
    final int h = bottom - top;

    final cv.Rect roiRect = cv.Rect(left, top, w, h);
    final cv.Mat coreRoi = gray.region(roiRect);
    final cv.Mat mask = cv.Mat.zeros(h, w, cv.MatType.CV_8UC1);
    final cv.Point localCenter = cv.Point(cx - left, cy - top);
    final cv.Point axes = cv.Point(coreRx, coreRy);
    final cv.Scalar white = cv.Scalar.all(255);

    try {
      cv.ellipse(mask, localCenter, axes, 0, 0, 360, white, thickness: -1);
      final int totalMaskPixels = cv.countNonZero(mask);
      if (totalMaskPixels <= 0) {
        return _MeasuredBubble(
          bubble: bubble,
          px: cx,
          py: cy,
          dispRx: dispRx,
          dispRy: dispRy,
          darknessScore: 0.0,
        );
      }

      // Ortalama gri koyuluk oranı hesaplanır.
      final cv.Scalar meanScalar = coreRoi.mean(mask: mask);
      final double meanCoreGray = meanScalar.val1;
      meanScalar.dispose();

      final double meanDarkness =
          ((localWhite - meanCoreGray) / localWhite).clamp(0.0, 1.0);

      // Yerel kağıt parlaklığının %72'sinden daha koyu piksellerin doluluk oranı hesaplanır.
      final (_, cv.Mat darkMat) = cv.threshold(
        coreRoi,
        localWhite * 0.72,
        255,
        cv.THRESH_BINARY_INV,
      );
      final cv.Mat maskedDark = cv.bitwiseAND(darkMat, mask);
      final double darkFillRatio = cv.countNonZero(maskedDark) / totalMaskPixels;
      maskedDark.dispose();
      darkMat.dispose();

      final double combinedScore =
          (meanDarkness * 0.55) + (darkFillRatio * 0.45);

      return _MeasuredBubble(
        bubble: bubble,
        px: cx,
        py: cy,
        dispRx: dispRx,
        dispRy: dispRy,
        darknessScore: combinedScore,
      );
    } finally {
      white.dispose();
      axes.dispose();
      localCenter.dispose();
      mask.dispose();
      coreRoi.dispose();
      roiRect.dispose();
    }
  }

  BubbleOverlayMark _toOverlayMark(
    _MeasuredBubble measured, {
    required BubbleOverlayTone tone,
  }) {
    final int pad = tone == BubbleOverlayTone.correctReference ? 3 : 2;
    return BubbleOverlayMark(
      centerX: measured.px,
      centerY: measured.py,
      radiusX: measured.dispRx + pad,
      radiusY: measured.dispRy + pad,
      tone: tone,
    );
  }
}

class _MeasuredBubble {
  const _MeasuredBubble({
    required this.bubble,
    required this.px,
    required this.py,
    required this.dispRx,
    required this.dispRy,
    required this.darknessScore,
  });

  final BubbleCoordinate bubble;
  final int px;
  final int py;
  final int dispRx;
  final int dispRy;
  final double darknessScore;
}

class _GroupEvaluation {
  const _GroupEvaluation({
    required this.status,
    required this.allMeasured,
    required this.markedBubbles,
    required this.maxScore,
    this.selectedBubble,
  });

  final BubbleGroupStatus status;
  final _MeasuredBubble? selectedBubble;
  final List<_MeasuredBubble> allMeasured;
  final List<_MeasuredBubble> markedBubbles;
  final double maxScore;
}
