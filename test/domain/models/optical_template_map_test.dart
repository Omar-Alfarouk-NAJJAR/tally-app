import 'package:flutter_test/flutter_test.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/domain/models/template/bubble_coordinate.dart';
import 'package:tally/domain/models/template/optical_template_map.dart';
import 'package:tally/domain/use_cases/generate_template_map_use_case.dart';

void main() {
  group('OpticalTemplateMap ve Tek Kaynaklı Modüler Yerleşim Hesaplayıcı Testleri', () {
    const GenerateTemplateMapUseCase generator = GenerateTemplateMapUseCase();

    test(
      '4 modüler kombinasyonda (Öğrenci No AÇIK/KAPALI × Kitapçık AÇIK/KAPALI) '
      'Cevaplar otomatik genişler ve baloncuklar büyür',
      () {
        final OpticalTemplateMap bothOn = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_both_on',
            name: 'Tam Kimlikli Form',
            includeStudentId: true,
            studentIdDigits: 6,
            includeBookletType: true,
            bookletOptionCount: 4,
            questionCount: 40,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
          timestamp: DateTime.utc(2026, 12, 22),
        );

        final OpticalTemplateMap sidOnly = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_sid_only',
            name: 'Yalnız Öğrenci No',
            includeStudentId: true,
            studentIdDigits: 6,
            includeBookletType: false,
            questionCount: 40,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
        );

        final OpticalTemplateMap bookletOnly = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_booklet_only',
            name: 'Yalnız Kitapçık Şeridi',
            includeStudentId: false,
            includeBookletType: true,
            bookletOptionCount: 2,
            questionCount: 40,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
        );

        final OpticalTemplateMap bothOff = generator.execute(
          const TemplateGenerationParams(
            id: 'tpl_both_off',
            name: 'Tam Genişleyen Cevaplar',
            includeStudentId: false,
            includeBookletType: false,
            questionCount: 40,
            optionLabels: AppConstants.fiveChoiceLabels,
          ),
        );

        expect(bothOn.isValid, isTrue);
        expect(bothOn.hasStudentId, isTrue);
        expect(bothOn.hasBookletType, isTrue);
        expect(bothOn.hasAnyHeaderField, isFalse);

        // Öğrenci No AÇIK & Kitapçık KAPALI -> Öğrenci No tam genişliğe yayılır
        expect(sidOnly.hasStudentId, isTrue);
        expect(sidOnly.hasBookletType, isFalse);
        expect(
          sidOnly.studentIdSection!.boundingBox.width,
          greaterThan(bothOn.studentIdSection!.boundingBox.width),
        );

        // Öğrenci No KAPALI & Kitapçık AÇIK -> Üstte kompakt şerit, Cevaplar büyür
        expect(bookletOnly.hasStudentId, isFalse);
        expect(bookletOnly.hasBookletType, isTrue);
        expect(
          bookletOnly.questionsSection.boundingBox.height,
          greaterThan(bothOn.questionsSection.boundingBox.height),
        );

        // İkisi de KAPALI -> Cevaplar tüm alanı kaplar ve baloncuk yarıçapı büyür
        expect(bothOff.hasStudentId, isFalse);
        expect(bothOff.hasBookletType, isFalse);
        expect(
          bothOff.questionsSection.boundingBox.height,
          greaterThan(bookletOnly.questionsSection.boundingBox.height),
        );
        expect(
          bothOff.questionsSection.questions.first.options.first.radiusX,
          greaterThan(
            bothOn.questionsSection.questions.first.options.first.radiusX,
          ),
        );

        // Fiziksel düzlemde tam daire şartı: radiusY == radiusX * aspectRatio
        final BubbleCoordinate sample =
            bothOff.questionsSection.questions.first.options.first;
        expect(
          sample.radiusY,
          closeTo(sample.radiusX * bothOff.aspectRatio, 1e-4),
        );

        // JSON serileştirme / geri yükleme (modüler başlık bayrakları dahil)
        final OpticalTemplateMap withHeaders = bothOff.copyWith(
          showHeaderFullName: true,
          showHeaderDate: true,
        );
        final OpticalTemplateMap restored = OpticalTemplateMap.fromJsonString(
          withHeaders.toJsonString(),
        );
        expect(restored.hasStudentId, isFalse);
        expect(restored.hasBookletType, isFalse);
        expect(restored.showHeaderFullName, isTrue);
        expect(restored.showHeaderClassSection, isFalse);
        expect(restored.showHeaderDate, isTrue);
      },
    );

    test(
      'Yatay (Sol-Sağ) düzende tüm kimlik kombinasyonları geçerli koordinatlarla üretilir',
      () {
        for (final bool sid in <bool>[true, false]) {
          for (int count = 0; count <= 4; count++) {
            final OpticalTemplateMap tpl = generator.execute(
              TemplateGenerationParams(
                id: 'test_horiz_${sid}_$count',
                name: 'Yatay Form $sid $count',
                layoutStyle: SheetLayoutStyle.horizontal,
                includeStudentId: sid,
                studentIdDigits: 6,
                includeBookletType: count > 0,
                bookletOptionCount: count,
                questionCount: 25,
                optionLabels: AppConstants.fourChoiceLabels,
              ),
            );

            expect(tpl.isValid, isTrue);
            expect(tpl.layoutStyle, equals(SheetLayoutStyle.horizontal));
            expect(tpl.hasStudentId, equals(sid));
            expect(tpl.hasBookletType, equals(count > 0));
          }
        }
      },
    );

    test(
      '0.0 - 1.0 bağıl sınırlarının dışındaki baloncuk koordinatı FormatException fırlatır',
      () {
        final Map<String, dynamic> invalidBubbleJson = <String, dynamic>{
          'id': 'q1_A',
          'label': 'A',
          'center_x': 1.25,
          'center_y': 0.5,
          'radius_x': 0.02,
          'radius_y': 0.02,
        };

        expect(
          () => BubbleCoordinate.fromJson(invalidBubbleJson),
          throwsFormatException,
        );
      },
    );
  });
}
