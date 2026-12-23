import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../domain/models/template/booklet_type_section.dart';
import '../../../domain/models/template/bubble_coordinate.dart';
import '../../../domain/models/template/full_name_section.dart';
import '../../../domain/models/template/normalized_point.dart';
import '../../../domain/models/template/optical_template_map.dart';
import '../../../domain/models/template/questions_section.dart';
import '../../../domain/models/template/student_id_section.dart';
import 'pdf_font_loader.dart';

/// ÖSYM ve MEB optik formlarından ilham alan, PDF ve PNG çıktıları arasında
/// %100 görsel ve koordinat eşliği sağlayan vektörel optik form üreticisi.
class OpticalSheetPdfBuilder {
  /// Yeni bir [OpticalSheetPdfBuilder.new] oluşturur.
  const OpticalSheetPdfBuilder();

  static const PdfColor _frameBorderColor = PdfColor.fromInt(0xFF475569);
  static const PdfColor _headerBandFill = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _zebraRowFill = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _columnDividerColor = PdfColor.fromInt(0xFFCBD5E1);
  static const PdfColor _writeBoxBorderColor = PdfColor.fromInt(0xFF94A3B8);
  static const PdfColor _bubbleRingColor = PdfColor.fromInt(0xFF475569);
  static const PdfColor _bubbleLabelColor = PdfColor.fromInt(0xFF7B8494);
  static const PdfColor _titleColor = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _indexTextColor = PdfColor.fromInt(0xFF1E293B);

  /// Tam sayfa yazdırılabilir A4 PDF belgesini oluşturur.
  pw.Document buildFullA4Document({
    required OpticalTemplateMap template,
    required PdfFontPair fonts,
  }) {
    final pw.Document doc = pw.Document(title: template.name);

    final PdfPageFormat pageFormat =
        template.layoutStyle == SheetLayoutStyle.horizontal
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;
    const double outerMargin = 22.0;
    final double headerHeight = _modularHeaderHeight(template);
    final double headerGap = headerHeight > 0 ? 4.0 : 0.0;

    final double availWidth = pageFormat.width - (outerMargin * 2);
    final double availHeight =
        pageFormat.height - (outerMargin * 2) - headerHeight - headerGap;

    final _GridCanvasGeometry geometry = _computeGeometry(
      template: template,
      maxWidth: availWidth,
      maxHeight: availHeight,
    );

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(outerMargin),
        build: (pw.Context context) {
          return pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: <pw.Widget>[
                if (headerHeight > 0) ...<pw.Widget>[
                  _buildModularHeaderBox(
                    template: template,
                    fonts: fonts,
                    width: geometry.frameWidth + geometry.markerSize,
                    height: headerHeight,
                  ),
                  pw.SizedBox(height: headerGap),
                ],
                _buildOpticalGridCanvas(
                  template: template,
                  fonts: fonts,
                  geometry: geometry,
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc;
  }

  /// Word sınav kağıtlarına yapıştırılmak veya 300 DPI PNG üretmek üzere çevresinde
  /// temiz beyaz sessiz bölge (Quiet Zone) bulunan kırpılmış belgeyi oluşturur.
  pw.Document buildCroppedQuietZoneDocument({
    required OpticalTemplateMap template,
    required PdfFontPair fonts,
  }) {
    final pw.Document doc = pw.Document(title: template.name);

    final double baseFrameWidth =
        template.layoutStyle == SheetLayoutStyle.horizontal ? 560.0 : 460.0;
    final double baseFrameHeight = baseFrameWidth / template.aspectRatio;
    final double markerSize =
        baseFrameWidth * template.fiducialMarkers.markerSizeRatio;
    final double quietZone = math.max(
      baseFrameWidth * template.fiducialMarkers.quietZoneRatio,
      markerSize * 1.2,
    );
    final double pad = quietZone + (markerSize / 2);

    final double totalWidth = baseFrameWidth + (pad * 2);
    final double gridTotalHeight = baseFrameHeight + (pad * 2);

    final _GridCanvasGeometry geometry = _GridCanvasGeometry(
      totalWidth: totalWidth,
      totalHeight: gridTotalHeight,
      frameWidth: baseFrameWidth,
      frameHeight: baseFrameHeight,
      pad: pad,
      markerSize: markerSize,
    );

    final double headerHeight = _modularHeaderHeight(template);
    final double headerTopMargin = headerHeight > 0 ? quietZone * 0.75 : 0.0;
    final double headerGap = headerHeight > 0 ? 4.0 : 0.0;
    final double pageHeight =
        gridTotalHeight + headerTopMargin + headerHeight + headerGap;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(totalWidth, pageHeight),
        margin: pw.EdgeInsets.zero,
        build: (pw.Context context) {
          return pw.Container(
            width: totalWidth,
            height: pageHeight,
            color: PdfColors.white,
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: <pw.Widget>[
                if (headerHeight > 0) ...<pw.Widget>[
                  pw.SizedBox(height: headerTopMargin),
                  _buildModularHeaderBox(
                    template: template,
                    fonts: fonts,
                    width: geometry.frameWidth + geometry.markerSize,
                    height: headerHeight,
                  ),
                  pw.SizedBox(height: headerGap),
                ],
                _buildOpticalGridCanvas(
                  template: template,
                  fonts: fonts,
                  geometry: geometry,
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc;
  }

  double _modularHeaderHeight(OpticalTemplateMap template) {
    if (!template.hasAnyHeaderField) return 0.0;
    final bool needsTwoRows =
        template.showHeaderFullName &&
        (template.showHeaderClassSection || template.showHeaderDate);
    return needsTwoRows ? 48.0 : 30.0;
  }

  _GridCanvasGeometry _computeGeometry({
    required OpticalTemplateMap template,
    required double maxWidth,
    required double maxHeight,
  }) {
    final double markerRatio = template.fiducialMarkers.markerSizeRatio;
    final double quietRatio = math.max(
      template.fiducialMarkers.quietZoneRatio,
      markerRatio * 1.1,
    );
    final double padFactor = quietRatio + (markerRatio / 2);

    final double frameWByWidth = maxWidth / (1.0 + (2.0 * padFactor));
    final double frameWByHeight =
        maxHeight / ((1.0 / template.aspectRatio) + (2.0 * padFactor));
    final double frameWidth = math.min(frameWByWidth, frameWByHeight);
    final double frameHeight = frameWidth / template.aspectRatio;
    final double markerSize = frameWidth * markerRatio;
    final double pad = frameWidth * padFactor;

    return _GridCanvasGeometry(
      totalWidth: frameWidth + (2 * pad),
      totalHeight: frameHeight + (2 * pad),
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      pad: pad,
      markerSize: markerSize,
    );
  }

  /// Yalnızca öğretmenin açtığı üst bilgi alanlarını (`Ad-Soyad`, `Sınıf / Şube`, `Tarih`)
  /// içeren ve hem PDF hem PNG çıktılarında birebir aynı görünen modüler üst kutu.
  pw.Widget _buildModularHeaderBox({
    required OpticalTemplateMap template,
    required PdfFontPair fonts,
    required double width,
    required double height,
  }) {
    final bool hasName = template.showHeaderFullName;
    final bool hasClass = template.showHeaderClassSection;
    final bool hasDate = template.showHeaderDate;
    final bool twoRows = hasName && (hasClass || hasDate);

    return pw.Container(
      width: width,
      height: height,
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _frameBorderColor, width: 0.75),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Row(
        children: <pw.Widget>[
          pw.Container(
            width: 5,
            height: height,
            color: _headerBandFill,
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              child: twoRows
                  ? pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                      children: <pw.Widget>[
                        _buildExpandedHeaderField('AD - SOYAD:', fonts),
                        pw.Row(
                          children: <pw.Widget>[
                            if (hasClass)
                              pw.Expanded(
                                child: _buildExpandedHeaderField(
                                  'SINIF / ŞUBE:',
                                  fonts,
                                ),
                              ),
                            if (hasClass && hasDate) pw.SizedBox(width: 14),
                            if (hasDate)
                              pw.Expanded(
                                child: _buildExpandedHeaderField(
                                  'TARİH:',
                                  fonts,
                                ),
                              ),
                          ],
                        ),
                      ],
                    )
                  : pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: <pw.Widget>[
                        if (hasName)
                          pw.Expanded(
                            child: _buildExpandedHeaderField(
                              'AD - SOYAD:',
                              fonts,
                            ),
                          ),
                        if (hasClass)
                          pw.Expanded(
                            child: _buildExpandedHeaderField(
                              'SINIF / ŞUBE:',
                              fonts,
                            ),
                          ),
                        if (hasClass && hasDate) pw.SizedBox(width: 14),
                        if (hasDate)
                          pw.Expanded(
                            child: _buildExpandedHeaderField('TARİH:', fonts),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildExpandedHeaderField(String label, PdfFontPair fonts) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Text(
          label,
          style: pw.TextStyle(
            font: fonts.bold,
            fontSize: 7.8,
            color: _indexTextColor,
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: pw.Container(
            height: 12,
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _writeBoxBorderColor, width: 0.7),
              ),
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildOpticalGridCanvas({
    required OpticalTemplateMap template,
    required PdfFontPair fonts,
    required _GridCanvasGeometry geometry,
  }) {
    final List<pw.Widget> layers = <pw.Widget>[];

    // 1. Dört köşe siyah hizalama kareleri (Merkezleri tam olarak 0.0 ve 1.0 noktalarındadır)
    final List<NormalizedPoint> corners = <NormalizedPoint>[
      template.fiducialMarkers.topLeft,
      template.fiducialMarkers.topRight,
      template.fiducialMarkers.bottomRight,
      template.fiducialMarkers.bottomLeft,
    ];

    for (final NormalizedPoint corner in corners) {
      final double cx = geometry.toX(corner.x);
      final double cy = geometry.toY(corner.y);
      layers.add(
        pw.Positioned(
          left: cx - (geometry.markerSize / 2),
          top: cy - (geometry.markerSize / 2),
          child: pw.Container(
            width: geometry.markerSize,
            height: geometry.markerSize,
            color: PdfColors.black,
          ),
        ),
      );
    }

    // 2. İsteğe Bağlı Öğrenci Numarası Bölümü
    if (template.studentIdSection != null) {
      layers.addAll(
        _buildStudentIdWidgets(
          section: template.studentIdSection!,
          geometry: geometry,
          fonts: fonts,
        ),
      );
    }

    // 3. İsteğe Bağlı Kitapçık Türü Bölümü (1..4 seçenek)
    if (template.bookletTypeSection != null) {
      layers.addAll(
        _buildBookletWidgets(
          section: template.bookletTypeSection!,
          geometry: geometry,
          fonts: fonts,
        ),
      );
    }

    // 4. İsteğe Bağlı 29 Harfli Türkçe Ad - Soyad Bölümü
    if (template.fullNameSection != null) {
      layers.addAll(
        _buildFullNameWidgets(
          section: template.fullNameSection!,
          geometry: geometry,
          fonts: fonts,
        ),
      );
    }

    // 5. Zorunlu Çoktan Seçmeli Sorular (CEVAPLAR) Bölümü
    layers.addAll(
      _buildQuestionsWidgets(
        section: template.questionsSection,
        geometry: geometry,
        fonts: fonts,
      ),
    );

    // 6. Zarif "Tally" Marka Filigranı (Alt sol ve alt sağ köşe kareleri arasında,
    // alt sol karenin sağında en az 1.4x kare genişliği beyaz sessiz bölge bırakılarak)
    layers.add(
      _buildSubtleTallyWatermark(
        template: template,
        geometry: geometry,
        fonts: fonts,
      ),
    );

    return pw.Container(
      width: geometry.totalWidth,
      height: geometry.totalHeight,
      color: PdfColors.white,
      child: pw.Stack(children: layers),
    );
  }

  pw.Widget _buildSubtleTallyWatermark({
    required OpticalTemplateMap template,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final NormalizedPoint bottomLeft = template.fiducialMarkers.bottomLeft;
    final double blRightEdge =
        geometry.toX(bottomLeft.x) + (geometry.markerSize / 2.0);
    // Alt sol siyah referans karesinden güvenli yatay mesafe (1.65x kare genişliği beyaz sessiz bölge).
    final double quietOffset = geometry.markerSize * 1.65;
    final double watermarkLeft = blRightEdge + quietOffset;
    final double bottomCenterY = geometry.toY(bottomLeft.y);
    final double boxHeight = math.max(geometry.markerSize, 18.0);
    final double fontSize = (geometry.markerSize * 0.72).clamp(11.5, 14.5);

    return pw.Positioned(
      left: watermarkLeft,
      top: bottomCenterY - (boxHeight / 2.0),
      child: pw.Container(
        height: boxHeight,
        alignment: pw.Alignment.centerLeft,
        child: pw.Text(
          'Tally',
          style: pw.TextStyle(
            font: fonts.bold,
            fontSize: fontSize,
            color: PdfColors.black,
          ),
        ),
      ),
    );
  }

  List<pw.Widget> _buildStudentIdWidgets({
    required StudentIdSection section,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final double headerH = math.min(
      14.5,
      geometry.scaleH(section.boundingBox.height * 0.105),
    );

    final List<pw.Widget> widgets = <pw.Widget>[
      _buildSectionFrame(
        box: section.boundingBox,
        title: 'ÖĞRENCİ NUMARASI',
        headerHeight: headerH,
        geometry: geometry,
        fonts: fonts,
      ),
    ];

    if (section.columns.isEmpty) return widgets;

    final double boxLeft = geometry.toX(section.boundingBox.left) + 1.0;
    final double boxInnerW = geometry.scaleW(section.boundingBox.width) - 2.0;
    for (int digit = 0; digit < 10; digit++) {
      if (digit.isOdd) {
        final BubbleCoordinate rowSample = section.columns.first.bubbles[digit];
        final double bandH = geometry.scaleH(rowSample.radiusY * 2.15);
        widgets.add(
          pw.Positioned(
            left: boxLeft,
            top: geometry.toY(rowSample.centerY) - (bandH / 2),
            child: pw.Container(
              width: boxInnerW,
              height: bandH,
              color: _zebraRowFill,
            ),
          ),
        );
      }
    }

    final BubbleCoordinate firstBubble = section.columns.first.bubbles.first;
    final double firstBubbleTop =
        geometry.toY(firstBubble.centerY) -
        geometry.scaleH(firstBubble.radiusY);
    final double headerBottom =
        geometry.toY(section.boundingBox.top) + headerH;
    final double availWriteArea = math.max(8.0, firstBubbleTop - headerBottom);
    final double writeBoxSize = math.min(
      geometry.scaleW(firstBubble.radiusX * 1.95),
      availWriteArea * 0.76,
    );
    final double writeBoxTop =
        headerBottom + ((availWriteArea - writeBoxSize) / 2);

    for (final StudentIdColumn col in section.columns) {
      final double colCenterX = geometry.toX(col.bubbles.first.centerX);
      widgets.add(
        pw.Positioned(
          left: colCenterX - (writeBoxSize / 2),
          top: writeBoxTop,
          child: pw.Container(
            width: writeBoxSize,
            height: writeBoxSize,
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _writeBoxBorderColor, width: 0.6),
            ),
          ),
        ),
      );

      for (final BubbleCoordinate bubble in col.bubbles) {
        widgets.add(_buildBubbleWidget(bubble, geometry, fonts));
      }
    }

    // 0-9 satır etiketleri ilk sütunun hemen soluna konumlandırılır.
    final double firstColLeftEdge =
        geometry.toX(firstBubble.centerX) - geometry.scaleW(firstBubble.radiusX);
    final double minLabelLeft =
        geometry.toX(section.boundingBox.left) +
        geometry.scaleW(section.boundingBox.width * 0.022);
    for (int digit = 0; digit < 10; digit++) {
      final BubbleCoordinate rowBubble = section.columns.first.bubbles[digit];
      final double diameter = geometry.scaleH(rowBubble.radiusY * 2);
      final double labelWidth = diameter * 1.05;
      final double labelLeft = math.max(
        minLabelLeft,
        firstColLeftEdge - labelWidth - 4.0,
      );
      widgets.add(
        pw.Positioned(
          left: labelLeft,
          top: geometry.toY(rowBubble.centerY) - (diameter / 2),
          child: pw.Container(
            width: labelWidth,
            height: diameter,
            alignment: pw.Alignment.center,
            child: pw.Text(
              '$digit',
              style: pw.TextStyle(
                font: fonts.bold,
                fontSize: math.max(5.5, diameter * 0.56),
                color: _indexTextColor,
              ),
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  List<pw.Widget> _buildBookletWidgets({
    required BookletTypeSection section,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final double headerH = math.min(
      14.0,
      geometry.scaleH(section.boundingBox.height * 0.28),
    );

    final List<pw.Widget> widgets = <pw.Widget>[
      _buildSectionFrame(
        box: section.boundingBox,
        title: 'KİTAPÇIK',
        headerHeight: headerH,
        geometry: geometry,
        fonts: fonts,
      ),
    ];

    for (final BubbleCoordinate bubble in section.bubbles) {
      widgets.add(_buildBubbleWidget(bubble, geometry, fonts));
    }

    return widgets;
  }

  List<pw.Widget> _buildFullNameWidgets({
    required FullNameSection section,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final double headerH = math.min(
      14.5,
      geometry.scaleH(section.boundingBox.height * 0.065),
    );

    final List<pw.Widget> widgets = <pw.Widget>[
      _buildSectionFrame(
        box: section.boundingBox,
        title: 'AD - SOYAD',
        headerHeight: headerH,
        geometry: geometry,
        fonts: fonts,
      ),
    ];

    if (section.columns.isEmpty) return widgets;

    final double boxLeft = geometry.toX(section.boundingBox.left) + 1.0;
    final double boxInnerW = geometry.scaleW(section.boundingBox.width) - 2.0;
    for (int row = 0; row < section.alphabet.length; row++) {
      if (row.isOdd) {
        final BubbleCoordinate rowSample = section.columns.first.bubbles[row];
        final double bandH = geometry.scaleH(rowSample.radiusY * 2.1);
        widgets.add(
          pw.Positioned(
            left: boxLeft,
            top: geometry.toY(rowSample.centerY) - (bandH / 2),
            child: pw.Container(
              width: boxInnerW,
              height: bandH,
              color: _zebraRowFill,
            ),
          ),
        );
      }
    }

    final BubbleCoordinate sample = section.columns.first.bubbles.first;
    final double firstBubbleTop =
        geometry.toY(sample.centerY) - geometry.scaleH(sample.radiusY);
    final double headerBottom =
        geometry.toY(section.boundingBox.top) + headerH;
    final double availWriteH = math.max(7.0, firstBubbleTop - headerBottom);
    final double writeBoxW = geometry.scaleW(sample.radiusX * 1.95);
    final double writeBoxH = math.min(writeBoxW * 1.15, availWriteH * 0.78);
    final double writeBoxTop = headerBottom + ((availWriteH - writeBoxH) / 2);

    for (final CharacterGridColumn col in section.columns) {
      final double cx = geometry.toX(col.bubbles.first.centerX);
      widgets.add(
        pw.Positioned(
          left: cx - (writeBoxW / 2),
          top: writeBoxTop,
          child: pw.Container(
            width: writeBoxW,
            height: writeBoxH,
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _writeBoxBorderColor, width: 0.5),
            ),
          ),
        ),
      );

      for (final BubbleCoordinate bubble in col.bubbles) {
        widgets.add(_buildBubbleWidget(bubble, geometry, fonts));
      }
    }

    final double labelLeft =
        geometry.toX(section.boundingBox.left) +
        geometry.scaleW(section.boundingBox.width * 0.018);
    for (int row = 0; row < section.alphabet.length; row++) {
      final BubbleCoordinate rowBubble = section.columns.first.bubbles[row];
      final double diameter = geometry.scaleH(rowBubble.radiusY * 2);
      widgets.add(
        pw.Positioned(
          left: labelLeft,
          top: geometry.toY(rowBubble.centerY) - (diameter / 2),
          child: pw.Container(
            width: diameter * 1.2,
            height: diameter,
            alignment: pw.Alignment.center,
            child: pw.Text(
              section.alphabet[row],
              style: pw.TextStyle(
                font: fonts.bold,
                fontSize: math.max(4.5, diameter * 0.58),
                color: _indexTextColor,
              ),
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  List<pw.Widget> _buildQuestionsWidgets({
    required QuestionsSection section,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final double headerH = math.min(
      15.0,
      geometry.scaleH(section.boundingBox.height * 0.075),
    );

    final List<pw.Widget> widgets = <pw.Widget>[
      _buildSectionFrame(
        box: section.boundingBox,
        title: 'CEVAPLAR',
        headerHeight: headerH,
        geometry: geometry,
        fonts: fonts,
      ),
    ];

    final int groupCount = section.columnGroupCount;
    final int rowsPerCol = (section.questionCount / groupCount).ceil();
    final double boxLeft = geometry.toX(section.boundingBox.left);
    final double boxTop = geometry.toY(section.boundingBox.top);
    final double boxW = geometry.scaleW(section.boundingBox.width);
    final double boxH = geometry.scaleH(section.boundingBox.height);
    final double groupW = boxW / groupCount;

    for (final QuestionRowTemplate row in section.questions) {
      if (row.options.isEmpty) continue;
      final int qIdx = row.questionNumber - 1;
      final int gIdx = qIdx ~/ rowsPerCol;
      final int rowInGroup = qIdx % rowsPerCol;
      if (rowInGroup.isOdd) {
        final BubbleCoordinate firstOpt = row.options.first;
        final double bandH = geometry.scaleH(firstOpt.radiusY * 2.18);
        widgets.add(
          pw.Positioned(
            left: boxLeft + (gIdx * groupW) + 1.5,
            top: geometry.toY(firstOpt.centerY) - (bandH / 2),
            child: pw.Container(
              width: groupW - 3.0,
              height: bandH,
              color: _zebraRowFill,
            ),
          ),
        );
      }
    }

    for (int g = 1; g < groupCount; g++) {
      widgets.add(
        pw.Positioned(
          left: boxLeft + (g * groupW),
          top: boxTop + headerH,
          child: pw.Container(
            width: 0.55,
            height: boxH - headerH - 1.0,
            color: _columnDividerColor,
          ),
        ),
      );
    }

    for (final QuestionRowTemplate row in section.questions) {
      if (row.options.isEmpty) continue;
      final BubbleCoordinate firstOpt = row.options.first;
      final double diameter = geometry.scaleW(firstOpt.radiusX * 2);
      final double numberRight =
          geometry.toX(firstOpt.centerX) - (diameter * 0.65);
      final double numberWidth = diameter * 1.65;

      widgets.add(
        pw.Positioned(
          left: numberRight - numberWidth,
          top: geometry.toY(firstOpt.centerY) - (diameter / 2),
          child: pw.Container(
            width: numberWidth,
            height: diameter,
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              '${row.questionNumber}.',
              style: pw.TextStyle(
                font: fonts.bold,
                fontSize: math.max(5.4, diameter * 0.52),
                color: _indexTextColor,
              ),
            ),
          ),
        ),
      );

      for (final BubbleCoordinate bubble in row.options) {
        widgets.add(_buildBubbleWidget(bubble, geometry, fonts));
      }
    }

    return widgets;
  }

  pw.Widget _buildSectionFrame({
    required NormalizedRect box,
    required String title,
    required double headerHeight,
    required _GridCanvasGeometry geometry,
    required PdfFontPair fonts,
  }) {
    final double left = geometry.toX(box.left);
    final double top = geometry.toY(box.top);
    final double width = geometry.scaleW(box.width);
    final double height = geometry.scaleH(box.height);

    return pw.Positioned(
      left: left,
      top: top,
      child: pw.Container(
        width: width,
        height: height,
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          border: pw.Border.all(color: _frameBorderColor, width: 0.75),
          borderRadius: pw.BorderRadius.circular(2.5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Container(
              height: headerHeight,
              alignment: pw.Alignment.center,
              decoration: const pw.BoxDecoration(
                color: _headerBandFill,
                border: pw.Border(
                  bottom: pw.BorderSide(color: _frameBorderColor, width: 0.6),
                ),
              ),
              child: pw.Text(
                title,
                style: pw.TextStyle(
                  font: fonts.bold,
                  fontSize: math.min(7.5, headerHeight * 0.58),
                  color: _titleColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _buildBubbleWidget(
    BubbleCoordinate bubble,
    _GridCanvasGeometry geometry,
    PdfFontPair fonts,
  ) {
    final double diameterX = geometry.scaleW(bubble.radiusX * 2);
    final double diameterY = geometry.scaleH(bubble.radiusY * 2);
    final double diameter = (diameterX + diameterY) * 0.5;
    final double left = geometry.toX(bubble.centerX) - (diameter / 2);
    final double top = geometry.toY(bubble.centerY) - (diameter / 2);

    return pw.Positioned(
      left: left,
      top: top,
      child: pw.Container(
        width: diameter,
        height: diameter,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: _bubbleRingColor, width: 0.68),
        ),
        child: pw.Text(
          bubble.label,
          style: pw.TextStyle(
            font: fonts.regular,
            fontSize: (diameter * 0.54).clamp(4.0, 10.5),
            color: _bubbleLabelColor,
          ),
        ),
      ),
    );
  }
}

class _GridCanvasGeometry {
  const _GridCanvasGeometry({
    required this.totalWidth,
    required this.totalHeight,
    required this.frameWidth,
    required this.frameHeight,
    required this.pad,
    required this.markerSize,
  });

  final double totalWidth;
  final double totalHeight;
  final double frameWidth;
  final double frameHeight;
  final double pad;
  final double markerSize;

  double toX(double normalizedX) => pad + (normalizedX * frameWidth);

  double toY(double normalizedY) => pad + (normalizedY * frameHeight);

  double scaleW(double normalizedW) => normalizedW * frameWidth;

  double scaleH(double normalizedH) => normalizedH * frameHeight;
}
