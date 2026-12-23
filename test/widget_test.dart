import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tally/app.dart';
import 'package:tally/core/constants/app_constants.dart';
import 'package:tally/core/theme/theme_controller.dart';
import 'package:tally/data/repositories/in_memory_exam_repository.dart';
import 'package:tally/data/repositories/in_memory_template_repository.dart';

void main() {
  testWidgets(
    'Çoklu form ve ardışık 2. sınav oluşturmada Dropdown çökmez, Türkçe karakterler '
    've Cihaza Kaydet (.xlsx) düğmesi eksiksiz çalışır',
    (WidgetTester tester) async {
      final InMemoryTemplateRepository templateRepo =
          InMemoryTemplateRepository();
      final InMemoryExamRepository examRepo = InMemoryExamRepository();
      final ThemeController themeController = ThemeController(
        initialMode: ThemeMode.light,
      );

      await tester.pumpWidget(
        TallyApp(
          themeController: themeController,
          templateRepository: templateRepo,
          examRepository: examRepo,
          splashDuration: const Duration(milliseconds: 100),
        ),
      );

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      // 1. İki farklı Türkçe başlıklı optik form oluşturulur (ç, ğ, ı, İ, ö, ş, ü, Ç, Ğ, Ö, Ş, Ü)
      await tester.tap(find.text('Formlar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Yeni Form Tasarla'));
      await tester.pumpAndSettle();

      // Form adı alanı varsayılan olarak boş olmalı; boşken kaydetmeye izin verilmemeli
      final TextField formNameField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(formNameField.controller?.text, isEmpty);
      expect(
        formNameField.decoration?.hintText,
        equals('Örn: 40 Soruluk Optik Form'),
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Lütfen bir form adı girin'), findsOneWidget);
      expect(await templateRepo.getAllTemplates(), isEmpty);

      await tester.enterText(
        find.byType(TextField).first,
        'Çağdaş Türk Dili Formu (ĞÜŞİÖÇ)',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Çağdaş Türk Dili Formu (ĞÜŞİÖÇ)'), findsOneWidget);

      await tester.tap(find.text('Yeni Form Tasarla'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'İkinci Ölçme Formu (çğıöşü)',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('İkinci Ölçme Formu (çğıöşü)'), findsOneWidget);
      expect(find.text('Sınavsız'), findsNWidgets(2));

      // 2. Birinci sınav oluşturulur (boş ad engellenmeli, ön-dolulu metin olmamalı)
      await tester.tap(find.text('Sınavlar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sınav Oluştur'));
      await tester.pumpAndSettle();

      final TextField examTitleField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(examTitleField.controller?.text, isEmpty);
      expect(
        examTitleField.decoration?.hintText,
        equals('Örn: 1. Dönem Matematik Sınavı'),
      );
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Lütfen bir sınav adı girin'), findsOneWidget);
      expect(await examRepo.getAllExams(), isEmpty);

      await tester.enterText(
        find.byType(TextField).first,
        '1. Sınav: Çağdaş Edebiyat Öğretimi',
      );
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(find.text('1. Sınav: Çağdaş Edebiyat Öğretimi'), findsOneWidget);
      expect(find.text('Cihaza Kaydet / İndir (.xlsx)'), findsOneWidget);
      expect(find.text('Excel Paylaş'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // 3. İKİNCİ sınav oluşturulur (DropdownButton String ID doğrulaması - çökme olmamalı!)
      await tester.tap(find.text('Sınav Oluştur'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        '2. Sınav: İleri Fizik & Astronomi (Şube Ğ)',
      );

      // Açılır listeden ilk form seçilir
      await tester.tap(find.textContaining('İkinci Ölçme Formu'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Çağdaş Türk Dili Formu').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(
        find.text('2. Sınav: İleri Fizik & Astronomi (Şube Ğ)'),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();

      // 4. Formlar sekmesinde en yeni form üstte listelenir, sıralama butonu yoktur,
      // "Sınava Bağlı" / "Sınavsız" rozetleri doğru gösterilir
      await tester.tap(find.text('Formlar'));
      await tester.pumpAndSettle();
      expect(find.text('Eskiden Yeniye'), findsNothing);
      expect(find.text('Yeniden Eskiye'), findsNothing);
      expect(find.text('Sınava Bağlı'), findsNWidgets(2));
      expect(find.text('Sınavsız'), findsNothing);
      final double secondFormY = tester
          .getTopLeft(find.text('İkinci Ölçme Formu (çğıöşü)'))
          .dy;
      final double firstFormY = tester
          .getTopLeft(find.text('Çağdaş Türk Dili Formu (ĞÜŞİÖÇ)'))
          .dy;
      expect(secondFormY, lessThan(firstFormY));

      // 5. Okuyucu sekmesinde hem "Aktif Sınav" hem "Sınavsız Form Okut" kartları yer alır
      await tester.tap(find.text('Okuyucu'));
      await tester.pumpAndSettle();
      expect(find.text('Aktif Sınav'), findsOneWidget);
      expect(find.text('Sınavsız Form Okut'), findsOneWidget);
      expect(find.text('Optik Form'), findsOneWidget);
      expect(find.text('Kamera ile Okut'), findsNWidgets(2));
      expect(find.text('Galeriden Seç'), findsNWidgets(2));

      // 6. Ayarlar -> Hakkında geliştirici bilgileri ve GitHub ikonu doğrulaması
      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Hakkında'), 200);
      expect(find.text(AppConstants.appVersion), findsOneWidget);
      expect(find.text('OMAR ALFAROUK NAJJAR'), findsOneWidget);
      expect(find.text('o.a.najjar17@gmail.com'), findsOneWidget);
      expect(find.byTooltip('GitHub'), findsOneWidget);
      expect(find.text(AppConstants.developerGithubUrl), findsNothing);
    },
  );
}
