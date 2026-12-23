import 'dart:math' as math;

import '../../core/constants/app_constants.dart';
import '../models/template/booklet_type_section.dart';
import '../models/template/bubble_coordinate.dart';
import '../models/template/fiducial_markers_config.dart';
import '../models/template/full_name_section.dart';
import '../models/template/normalized_point.dart';
import '../models/template/optical_template_map.dart';
import '../models/template/questions_section.dart';
import '../models/template/student_id_section.dart';

/// Öğretmenin seçtiği form parametrelerini tutan tek kaynaklı şablon üretim girdisi.
class TemplateGenerationParams {
  /// Yeni bir [TemplateGenerationParams.new] yapılandırması oluşturur.
  const TemplateGenerationParams({
    required this.id,
    required this.name,
    this.layoutStyle = SheetLayoutStyle.vertical,
    this.includeStudentId = true,
    this.studentIdDigits = 6,
    this.includeBookletType = true,
    this.bookletOptionCount,
    this.bookletOptions = AppConstants.defaultBookletTypes,
    this.includeFullNameGrid = false,
    this.fullNameColumns = 12,
    this.questionCount = 20,
    this.optionLabels = AppConstants.fiveChoiceLabels,
    this.showHeaderFullName = false,
    this.showHeaderClassSection = false,
    this.showHeaderDate = false,
    this.exportMode = SheetExportMode.fullA4Pdf,
  });

  /// Oluşturulacak şablonun benzersiz kimliği.
  final String id;

  /// Şablonun görünen adı.
  final String name;

  /// Öğrenci bilgileri ile soruların yerleşim düzeni (Dikey veya Yatay).
  final SheetLayoutStyle layoutStyle;

  /// Öğrenci Numarası bölümünün forma dahil edilip edilmeyeceği.
  final bool includeStudentId;

  /// Öğrenci numarası basamak sayısı (`4` - `10`).
  final int studentIdDigits;

  /// Kitapçık Türü bölümünün forma eklenip eklenmeyeceği.
  final bool includeBookletType;

  /// İsteğe bağlı kitapçık seçenek adedi (`0`: Kapalı, `1`: A, `2`: A-B, `3`: A-C, `4`: A-D).
  final int? bookletOptionCount;

  /// Kitapçık Türü seçenek havuzu (ör. A, B, C, D).
  final List<String> bookletOptions;

  /// 29 harfli Türkçe Ad - Soyad optik kodlama ızgarasının forma eklenip eklenmeyeceği.
  final bool includeFullNameGrid;

  /// Ad - Soyad ızgarasındaki harf sütunu sayısı.
  final int fullNameColumns;

  /// Toplam çoktan seçmeli soru sayısı.
  final int questionCount;

  /// Her soru için kullanılacak şık etiketleri (ör. A-D veya A-E).
  final List<String> optionLabels;

  /// Üst bilgi kutusunda "Ad-Soyad" satırının gösterilip gösterilmeyeceği.
  final bool showHeaderFullName;

  /// Üst bilgi kutusunda "Sınıf / Şube" satırının gösterilip gösterilmeyeceği.
  final bool showHeaderClassSection;

  /// Üst bilgi kutusunda "Tarih" satırının gösterilip gösterilmeyeceği.
  final bool showHeaderDate;

  /// Formun varsayılan dışa aktarım biçimi.
  final SheetExportMode exportMode;

  /// Yapılandırmaya göre etkin kitapçık seçenek listesini çözümler (`0..4` adet).
  List<String> get resolvedBookletOptions {
    if (!includeBookletType) return const <String>[];
    if (bookletOptionCount != null) {
      final int count = bookletOptionCount!.clamp(0, 4);
      if (count == 0) return const <String>[];
      return AppConstants.defaultBookletTypes.sublist(0, count);
    }
    return bookletOptions;
  }
}

/// PDF üreticisi, PNG üreticisi ve OpenCV okuyucu için **Tek Doğruluk Kaynağı**
/// (Single Source of Truth) olarak çalışan, kapalı kimlik bölümlerinin alanını
/// otomatik olarak `Cevaplar` bölümüne tahsis eden şablon koordinat hesaplayıcısı.
class GenerateTemplateMapUseCase {
  /// Sabit durumsuz [GenerateTemplateMapUseCase.new] örneği oluşturur.
  const GenerateTemplateMapUseCase();

  /// Verilen [params] yapılandırmasına göre doğrulanmış bir [OpticalTemplateMap] hesaplar.
  OpticalTemplateMap execute(
    TemplateGenerationParams params, {
    DateTime? timestamp,
  }) {
    if (params.includeStudentId &&
        (params.studentIdDigits < AppConstants.minStudentIdDigits ||
            params.studentIdDigits > AppConstants.maxStudentIdDigits)) {
      throw ArgumentError.value(
        params.studentIdDigits,
        'studentIdDigits',
        'Öğrenci numarası hane sayısı 4 ile 10 arasında olmalıdır.',
      );
    }

    if (params.questionCount < AppConstants.minQuestionCount ||
        params.questionCount > AppConstants.maxQuestionCount) {
      throw ArgumentError.value(
        params.questionCount,
        'questionCount',
        'Soru sayısı 1 ile 200 arasında olmalıdır.',
      );
    }

    final DateTime now = (timestamp ?? DateTime.now()).toUtc();
    final List<String> activeBooklets = params.resolvedBookletOptions;
    final bool hasStudentId = params.includeStudentId;
    final bool hasBooklet = activeBooklets.isNotEmpty;
    final bool hasNameGrid = params.includeFullNameGrid;

    if (params.layoutStyle == SheetLayoutStyle.horizontal) {
      return _buildHorizontalLayout(
        params: params,
        activeBooklets: activeBooklets,
        hasStudentId: hasStudentId,
        hasBooklet: hasBooklet,
        hasNameGrid: hasNameGrid,
        now: now,
      );
    }

    return _buildVerticalLayout(
      params: params,
      activeBooklets: activeBooklets,
      hasStudentId: hasStudentId,
      hasBooklet: hasBooklet,
      hasNameGrid: hasNameGrid,
      now: now,
    );
  }

  OpticalTemplateMap _buildVerticalLayout({
    required TemplateGenerationParams params,
    required List<String> activeBooklets,
    required bool hasStudentId,
    required bool hasBooklet,
    required bool hasNameGrid,
    required DateTime now,
  }) {
    final double aspectRatio = params.exportMode == SheetExportMode.fullA4Pdf
        ? 0.72
        : (hasNameGrid ? 0.72 : 0.75);

    const double contentLeft = 0.042;
    const double contentRight = 0.958;
    const double fullWidth = contentRight - contentLeft;
    const double topY = 0.042;
    const double bottomY = 0.958;

    StudentIdSection? studentIdSection;
    BookletTypeSection? bookletSection;
    FullNameSection? fullNameSection;
    late final double questionsTop;

    if (hasNameGrid) {
      if (!hasStudentId && !hasBooklet) {
        // Yalnızca Ad-Soyad ızgarası açık
        const double nameHeight = 0.425;
        final NormalizedRect nameRect = NormalizedRect(
          left: contentLeft,
          top: topY,
          width: fullWidth,
          height: nameHeight,
        );
        fullNameSection = _buildFullNameSection(
          columnCount: params.fullNameColumns,
          box: nameRect,
          aspectRatio: aspectRatio,
        );
        questionsTop = nameRect.bottom + 0.025;
      } else {
        const double leftColWidth = 0.375;
        const double headerBlockHeight = 0.435;

        if (hasStudentId && hasBooklet) {
          final NormalizedRect studentIdRect = NormalizedRect(
            left: contentLeft,
            top: topY,
            width: leftColWidth,
            height: 0.315,
          );
          studentIdSection = _buildStudentIdSection(
            digitCount: params.studentIdDigits,
            box: studentIdRect,
            aspectRatio: aspectRatio,
          );

          final NormalizedRect bookletRect = NormalizedRect(
            left: contentLeft,
            top: studentIdRect.bottom + 0.018,
            width: leftColWidth,
            height: 0.102,
          );
          bookletSection = _buildBookletSection(
            options: activeBooklets,
            box: bookletRect,
            aspectRatio: aspectRatio,
          );
        } else if (hasStudentId) {
          final NormalizedRect studentIdRect = NormalizedRect(
            left: contentLeft,
            top: topY,
            width: leftColWidth,
            height: headerBlockHeight,
          );
          studentIdSection = _buildStudentIdSection(
            digitCount: params.studentIdDigits,
            box: studentIdRect,
            aspectRatio: aspectRatio,
          );
        } else {
          final NormalizedRect bookletRect = NormalizedRect(
            left: contentLeft,
            top: topY,
            width: leftColWidth,
            height: 0.135,
          );
          bookletSection = _buildBookletSection(
            options: activeBooklets,
            box: bookletRect,
            aspectRatio: aspectRatio,
          );
        }

        const double nameLeft = 0.435;
        final NormalizedRect nameRect = NormalizedRect(
          left: nameLeft,
          top: topY,
          width: contentRight - nameLeft,
          height: headerBlockHeight,
        );
        fullNameSection = _buildFullNameSection(
          columnCount: params.fullNameColumns,
          box: nameRect,
          aspectRatio: aspectRatio,
        );

        questionsTop = topY + headerBlockHeight + 0.025;
      }
    } else {
      // 4 Modüler Kombinasyon (Öğrenci Numarası AÇIK/KAPALI × Kitapçık AÇIK/KAPALI):
      if (!hasStudentId && !hasBooklet) {
        // 1. İkisi de KAPALI: Cevaplar tüm kullanılabilir alanı doldurur.
        questionsTop = topY;
      } else if (hasStudentId && !hasBooklet) {
        // 2. Öğrenci Numarası AÇIK & Kitapçık KAPALI: Öğrenci No üstte tam genişliğe yayılır.
        const double compactHeaderHeight = 0.285;
        final NormalizedRect studentIdRect = NormalizedRect(
          left: contentLeft,
          top: topY,
          width: fullWidth,
          height: compactHeaderHeight,
        );
        studentIdSection = _buildStudentIdSection(
          digitCount: params.studentIdDigits,
          box: studentIdRect,
          aspectRatio: aspectRatio,
        );
        questionsTop = studentIdRect.bottom + 0.026;
      } else if (!hasStudentId && hasBooklet) {
        // 3. Öğrenci Numarası KAPALI & Kitapçık AÇIK: Üstte kompakt şerit, Cevaplar altta genişler.
        const double stripHeight = 0.118;
        final NormalizedRect bookletRect = NormalizedRect(
          left: contentLeft,
          top: topY,
          width: fullWidth,
          height: stripHeight,
        );
        bookletSection = _buildBookletSection(
          options: activeBooklets,
          box: bookletRect,
          aspectRatio: aspectRatio,
        );
        questionsTop = bookletRect.bottom + 0.024;
      } else {
        // 4. İkisi de AÇIK: Üstte Öğrenci Numarası + Kitapçık yan yana, Cevaplar altta.
        const double compactHeaderHeight = 0.285;
        const double studentIdWidth = 0.575;
        final NormalizedRect studentIdRect = NormalizedRect(
          left: contentLeft,
          top: topY,
          width: studentIdWidth,
          height: compactHeaderHeight,
        );
        studentIdSection = _buildStudentIdSection(
          digitCount: params.studentIdDigits,
          box: studentIdRect,
          aspectRatio: aspectRatio,
        );

        final double bookletLeft = studentIdRect.right + 0.025;
        final NormalizedRect bookletRect = NormalizedRect(
          left: bookletLeft,
          top: topY,
          width: contentRight - bookletLeft,
          height: 0.135,
        );
        bookletSection = _buildBookletSection(
          options: activeBooklets,
          box: bookletRect,
          aspectRatio: aspectRatio,
        );

        questionsTop = studentIdRect.bottom + 0.026;
      }
    }

    final NormalizedRect questionsRect = NormalizedRect(
      left: contentLeft,
      top: questionsTop,
      width: fullWidth,
      height: bottomY - questionsTop,
    );
    final QuestionsSection questionsSection = _buildQuestionsSection(
      questionCount: params.questionCount,
      optionLabels: params.optionLabels,
      box: questionsRect,
      aspectRatio: aspectRatio,
      isHorizontalLayout: false,
    );

    return OpticalTemplateMap(
      id: params.id,
      name: params.name,
      layoutStyle: SheetLayoutStyle.vertical,
      exportMode: params.exportMode,
      aspectRatio: aspectRatio,
      fiducialMarkers: const FiducialMarkersConfig(),
      studentIdSection: studentIdSection,
      bookletTypeSection: bookletSection,
      fullNameSection: fullNameSection,
      questionsSection: questionsSection,
      showHeaderFullName: params.showHeaderFullName,
      showHeaderClassSection: params.showHeaderClassSection,
      showHeaderDate: params.showHeaderDate,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
    );
  }

  OpticalTemplateMap _buildHorizontalLayout({
    required TemplateGenerationParams params,
    required List<String> activeBooklets,
    required bool hasStudentId,
    required bool hasBooklet,
    required bool hasNameGrid,
    required DateTime now,
  }) {
    final double aspectRatio = hasNameGrid ? 1.16 : 1.24;

    const double topY = 0.044;
    const double bottomY = 0.955;
    const double totalH = bottomY - topY;
    const double leftX = 0.042;
    const double rightX = 0.958;
    const double fullW = rightX - leftX;

    StudentIdSection? studentIdSection;
    BookletTypeSection? bookletSection;
    FullNameSection? fullNameSection;
    double questionsLeft = leftX;
    double questionsTop = topY;

    if (hasNameGrid) {
      if (hasStudentId) {
        const double sidWidth = 0.21;
        final double sidHeight = hasBooklet ? (totalH * 0.74) : totalH;
        final NormalizedRect sidRect = NormalizedRect(
          left: leftX,
          top: topY,
          width: sidWidth,
          height: sidHeight,
        );
        studentIdSection = _buildStudentIdSection(
          digitCount: params.studentIdDigits,
          box: sidRect,
          aspectRatio: aspectRatio,
        );

        if (hasBooklet) {
          final NormalizedRect bookletRect = NormalizedRect(
            left: leftX,
            top: sidRect.bottom + 0.025,
            width: sidWidth,
            height: bottomY - (sidRect.bottom + 0.025),
          );
          bookletSection = _buildBookletSection(
            options: activeBooklets,
            box: bookletRect,
            aspectRatio: aspectRatio,
          );
        }

        final double nameLeft = sidRect.right + 0.018;
        const double nameWidth = 0.26;
        final NormalizedRect nameRect = NormalizedRect(
          left: nameLeft,
          top: topY,
          width: nameWidth,
          height: totalH,
        );
        fullNameSection = _buildFullNameSection(
          columnCount: math.min(params.fullNameColumns, 10),
          box: nameRect,
          aspectRatio: aspectRatio,
        );
        questionsLeft = nameRect.right + 0.022;
      } else {
        const double nameWidth = 0.30;
        final double nameHeight = hasBooklet ? (totalH * 0.76) : totalH;
        final NormalizedRect nameRect = NormalizedRect(
          left: leftX,
          top: topY,
          width: nameWidth,
          height: nameHeight,
        );
        fullNameSection = _buildFullNameSection(
          columnCount: math.min(params.fullNameColumns, 10),
          box: nameRect,
          aspectRatio: aspectRatio,
        );

        if (hasBooklet) {
          final NormalizedRect bookletRect = NormalizedRect(
            left: leftX,
            top: nameRect.bottom + 0.025,
            width: nameWidth,
            height: bottomY - (nameRect.bottom + 0.025),
          );
          bookletSection = _buildBookletSection(
            options: activeBooklets,
            box: bookletRect,
            aspectRatio: aspectRatio,
          );
        }
        questionsLeft = nameRect.right + 0.024;
      }
    } else {
      if (!hasStudentId && !hasBooklet) {
        // İkisi de KAPALI: Cevaplar tüm yatay çerçeveyi kaplar.
        questionsLeft = leftX;
        questionsTop = topY;
      } else if (!hasStudentId && hasBooklet) {
        // Öğrenci No KAPALI & Kitapçık AÇIK: Üstte kompakt şerit, Cevaplar altta tam genişlikte.
        const double stripHeight = 0.145;
        final NormalizedRect bookletRect = NormalizedRect(
          left: leftX,
          top: topY,
          width: fullW,
          height: stripHeight,
        );
        bookletSection = _buildBookletSection(
          options: activeBooklets,
          box: bookletRect,
          aspectRatio: aspectRatio,
        );
        questionsLeft = leftX;
        questionsTop = bookletRect.bottom + 0.024;
      } else {
        // Öğrenci No AÇIK (Kitapçık AÇIK veya KAPALI)
        const double leftPaneWidth = 0.33;
        final double sidHeight = hasBooklet ? (totalH * 0.74) : totalH;
        final NormalizedRect sidRect = NormalizedRect(
          left: leftX,
          top: topY,
          width: leftPaneWidth,
          height: sidHeight,
        );
        studentIdSection = _buildStudentIdSection(
          digitCount: params.studentIdDigits,
          box: sidRect,
          aspectRatio: aspectRatio,
        );

        if (hasBooklet) {
          final NormalizedRect bookletRect = NormalizedRect(
            left: leftX,
            top: sidRect.bottom + 0.028,
            width: leftPaneWidth,
            height: bottomY - (sidRect.bottom + 0.028),
          );
          bookletSection = _buildBookletSection(
            options: activeBooklets,
            box: bookletRect,
            aspectRatio: aspectRatio,
          );
        }

        questionsLeft = sidRect.right + 0.028;
      }
    }

    final NormalizedRect questionsRect = NormalizedRect(
      left: questionsLeft,
      top: questionsTop,
      width: rightX - questionsLeft,
      height: bottomY - questionsTop,
    );
    final QuestionsSection questionsSection = _buildQuestionsSection(
      questionCount: params.questionCount,
      optionLabels: params.optionLabels,
      box: questionsRect,
      aspectRatio: aspectRatio,
      isHorizontalLayout: true,
    );

    return OpticalTemplateMap(
      id: params.id,
      name: params.name,
      layoutStyle: SheetLayoutStyle.horizontal,
      exportMode: params.exportMode,
      aspectRatio: aspectRatio,
      fiducialMarkers: const FiducialMarkersConfig(),
      studentIdSection: studentIdSection,
      bookletTypeSection: bookletSection,
      fullNameSection: fullNameSection,
      questionsSection: questionsSection,
      showHeaderFullName: params.showHeaderFullName,
      showHeaderClassSection: params.showHeaderClassSection,
      showHeaderDate: params.showHeaderDate,
      createdAt: now,
      updatedAt: now,
      isSynced: false,
    );
  }

  StudentIdSection _buildStudentIdSection({
    required int digitCount,
    required NormalizedRect box,
    required double aspectRatio,
  }) {
    // Tam genişliğe yayılan Öğrenci Numarası kutusunda sütunların dengeli ortalanması sağlanır.
    final double maxGridWidth = math.min(box.width * 0.85, digitCount * 0.082);
    final double minLeft = box.left + (box.width * 0.11);
    final double centeredLeft = box.left + ((box.width - maxGridWidth) * 0.54);
    final double gridLeft = math.max(minLeft, centeredLeft);
    final double gridWidth = math.min(
      maxGridWidth,
      (box.right - (box.width * 0.03)) - gridLeft,
    );

    final double gridTop = box.top + (box.height * 0.22);
    final double gridHeight = box.height * 0.75;

    final double colStep = gridWidth / digitCount;
    final double rowStep = gridHeight / 10;

    final double idealRadiusX = math.min(
      colStep * 0.40,
      (rowStep / aspectRatio) * 0.40,
    );
    final double radiusX = idealRadiusX.clamp(0.005, 0.0205);
    final double radiusY = radiusX * aspectRatio;

    final List<StudentIdColumn> columns = List<StudentIdColumn>.generate(
      digitCount,
      (int col) {
        final double cx = gridLeft + (col + 0.5) * colStep;
        final List<BubbleCoordinate> bubbles = List<BubbleCoordinate>.generate(
          10,
          (int digit) {
            final double cy = gridTop + (digit + 0.5) * rowStep;
            return BubbleCoordinate(
              id: 'sid_c${col}_d$digit',
              label: '$digit',
              centerX: _round6(cx),
              centerY: _round6(cy),
              radiusX: _round6(radiusX),
              radiusY: _round6(radiusY),
            );
          },
          growable: false,
        );
        return StudentIdColumn(columnIndex: col, bubbles: bubbles);
      },
      growable: false,
    );

    return StudentIdSection(
      digitCount: digitCount,
      boundingBox: box,
      columns: columns,
    );
  }

  BookletTypeSection _buildBookletSection({
    required List<String> options,
    required NormalizedRect box,
    required double aspectRatio,
  }) {
    // Geniş şerit modunda baloncuklar aşırı ayrık durmaması için merkeze dengeli dizilir.
    final double maxSpan = math.min(box.width * 0.80, options.length * 0.11);
    final double gridLeft = box.left + ((box.width - maxSpan) / 2.0);
    final double stepX = maxSpan / options.length;
    final double cy = box.top + (box.height * 0.65);

    final double idealRadiusX = math.min(
      stepX * 0.36,
      ((box.height * 0.52) / aspectRatio) * 0.44,
    );
    final double radiusX = idealRadiusX.clamp(0.007, 0.0205);
    final double radiusY = radiusX * aspectRatio;

    final List<BubbleCoordinate> bubbles = List<BubbleCoordinate>.generate(
      options.length,
      (int index) {
        final String label = options[index];
        final double cx = gridLeft + (index + 0.5) * stepX;
        return BubbleCoordinate(
          id: 'booklet_$label',
          label: label,
          centerX: _round6(cx),
          centerY: _round6(cy),
          radiusX: _round6(radiusX),
          radiusY: _round6(radiusY),
        );
      },
      growable: false,
    );

    return BookletTypeSection(
      options: List<String>.unmodifiable(options),
      boundingBox: box,
      bubbles: bubbles,
    );
  }

  FullNameSection _buildFullNameSection({
    required int columnCount,
    required NormalizedRect box,
    required double aspectRatio,
  }) {
    const List<String> alphabet = AppConstants.turkishAlphabet;

    final double gridLeft = box.left + (box.width * 0.09);
    final double gridWidth = box.width * 0.89;
    final double gridTop = box.top + (box.height * 0.145);
    final double gridHeight = box.height * 0.835;

    final double colStep = gridWidth / columnCount;
    final double rowStep = gridHeight / alphabet.length;

    final double idealRadiusX = math.min(
      colStep * 0.40,
      (rowStep / aspectRatio) * 0.42,
    );
    final double radiusX = idealRadiusX.clamp(0.0038, 0.018);
    final double radiusY = radiusX * aspectRatio;

    final List<CharacterGridColumn> columns =
        List<CharacterGridColumn>.generate(columnCount, (int col) {
          final double cx = gridLeft + (col + 0.5) * colStep;
          final List<BubbleCoordinate> bubbles =
              List<BubbleCoordinate>.generate(alphabet.length, (int row) {
                final String letter = alphabet[row];
                final double cy = gridTop + (row + 0.5) * rowStep;
                return BubbleCoordinate(
                  id: 'name_c${col}_r$row',
                  label: letter,
                  centerX: _round6(cx),
                  centerY: _round6(cy),
                  radiusX: _round6(radiusX),
                  radiusY: _round6(radiusY),
                );
              }, growable: false);
          return CharacterGridColumn(columnIndex: col, bubbles: bubbles);
        }, growable: false);

    return FullNameSection(
      columnCount: columnCount,
      alphabet: alphabet,
      boundingBox: box,
      columns: columns,
    );
  }

  QuestionsSection _buildQuestionsSection({
    required int questionCount,
    required List<String> optionLabels,
    required NormalizedRect box,
    required double aspectRatio,
    required bool isHorizontalLayout,
  }) {
    final int columnGroupCount;
    if (isHorizontalLayout) {
      columnGroupCount = questionCount <= 20
          ? 2
          : (questionCount <= 60 ? 3 : 4);
    } else {
      columnGroupCount = questionCount <= 15
          ? 1
          : (questionCount <= 40 ? 2 : (questionCount <= 75 ? 3 : 4));
    }

    final int rowsPerColumn = (questionCount / columnGroupCount).ceil();

    final double headerBand = math.min(0.036, box.height * 0.085);
    final double gridTop = box.top + headerBand + 0.008;
    final double gridHeight = box.height - headerBand - 0.018;

    final double groupWidth = box.width / columnGroupCount;
    final double rowStep = gridHeight / rowsPerColumn;

    const double optionsWidthRatio = 0.73;
    final double optionStep =
        (groupWidth * optionsWidthRatio) / optionLabels.length;

    final double idealRadiusX = math.min(
      optionStep * 0.41,
      (rowStep / aspectRatio) * 0.41,
    );
    // Kimlik alanları kapatıldığında büyüyen satır yüksekliğinden yararlanarak
    // baloncuklar ferah biçimde büyür; üst sınır köşe referans karelerinden (0.038)
    // her zaman küçük kalacak şekilde 0.0205 ile korunur.
    final double radiusX = idealRadiusX.clamp(0.005, 0.0205);
    final double radiusY = radiusX * aspectRatio;

    final List<QuestionRowTemplate> questions =
        List<QuestionRowTemplate>.generate(questionCount, (int qIndex) {
          final int questionNumber = qIndex + 1;
          final int groupIndex = qIndex ~/ rowsPerColumn;
          final int rowInGroup = qIndex % rowsPerColumn;

          final double groupLeft =
              box.left + (groupIndex * groupWidth) + (groupWidth * 0.23);
          final double cy = gridTop + (rowInGroup + 0.5) * rowStep;

          final List<BubbleCoordinate> options =
              List<BubbleCoordinate>.generate(optionLabels.length, (
                int optIdx,
              ) {
                final String optLabel = optionLabels[optIdx];
                final double cx = groupLeft + (optIdx + 0.5) * optionStep;
                return BubbleCoordinate(
                  id: 'q${questionNumber}_$optLabel',
                  label: optLabel,
                  centerX: _round6(cx),
                  centerY: _round6(cy),
                  radiusX: _round6(radiusX),
                  radiusY: _round6(radiusY),
                );
              }, growable: false);

          return QuestionRowTemplate(
            questionNumber: questionNumber,
            options: options,
          );
        }, growable: false);

    return QuestionsSection(
      questionCount: questionCount,
      optionLabels: List<String>.unmodifiable(optionLabels),
      columnGroupCount: columnGroupCount,
      boundingBox: box,
      questions: questions,
    );
  }

  static double _round6(double value) =>
      double.parse(value.toStringAsFixed(6));
}
