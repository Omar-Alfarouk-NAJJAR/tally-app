/// Uygulama genelinde kullanılan temel sabitleri ve yapılandırma sınırlarını barındırır.
abstract final class AppConstants {
  /// Uygulamanın görünen adı.
  static const String appName = 'Tally';

  /// Uygulamanın kullanıcı dostu kısa açıklaması.
  static const String appTagline = 'Optik Form Oluşturucu ve Okuyucu';

  /// Uygulamanın mevcut sürüm numarası.
  static const String appVersion = '1.0.0';

  /// Hakkında ekranında gösterilen geliştirici adı.
  static const String developerName = 'OMAR ALFAROUK NAJJAR';

  /// Hakkında ekranında gösterilen geliştirici e-posta adresi.
  static const String developerEmail = 'o.a.najjar17@gmail.com';

  /// Hakkında ekranındaki GitHub simgesinin açtığı profil bağlantısı.
  static const String developerGithubUrl =
      'https://github.com/Omar-Alfarouk-NAJJAR';

  /// Şablon haritası şema sürümü.
  static const int templateSchemaVersion = 1;

  /// Öğrenci numarası için izin verilen en az hane sayısı.
  static const int minStudentIdDigits = 4;

  /// Öğrenci numarası için izin verilen en fazla hane sayısı.
  static const int maxStudentIdDigits = 10;

  /// Bir optik formdaki genel en az soru sayısı sınırı.
  static const int minQuestionCount = 1;

  /// Bir optik formdaki genel en fazla soru sayısı sınırı.
  static const int maxQuestionCount = 200;

  /// Form tasarımcısında öğretmenin seçebileceği en az soru sayısı.
  static const int designerMinQuestions = 10;

  /// Form tasarımcısında öğretmenin seçebileceği en fazla soru sayısı.
  static const int designerMaxQuestions = 100;

  /// Geniş ekran (tablet / masaüstü yan gezinme rayı) kırılma noktası (piksel).
  static const double expandedNavigationBreakpoint = 720.0;

  /// İçerik alanları için maksimum okunabilir genişlik sınırı.
  static const double maxContentWidth = 1040.0;

  /// Ad - Soyad kodlama ızgarasında kullanılan 29 harfli standart Türk alfabesi.
  static const List<String> turkishAlphabet = <String>[
    'A',
    'B',
    'C',
    'Ç',
    'D',
    'E',
    'F',
    'G',
    'Ğ',
    'H',
    'I',
    'İ',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'Ö',
    'P',
    'R',
    'S',
    'Ş',
    'T',
    'U',
    'Ü',
    'V',
    'Y',
    'Z',
  ];

  /// Varsayılan 4 seçenekli çoktan seçmeli soru etiketleri.
  static const List<String> fourChoiceLabels = <String>['A', 'B', 'C', 'D'];

  /// Varsayılan 5 seçenekli çoktan seçmeli soru etiketleri.
  static const List<String> fiveChoiceLabels = <String>[
    'A',
    'B',
    'C',
    'D',
    'E',
  ];

  /// Varsayılan kitapçık türü seçenekleri.
  static const List<String> defaultBookletTypes = <String>['A', 'B', 'C', 'D'];
}
