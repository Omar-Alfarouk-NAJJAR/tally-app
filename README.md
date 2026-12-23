# Tally — Çevrimdışı Optik Form Okuyucu Mobil Uygulaması

- **Öğrenci Adı Soyadı:** Omar Alfarouk NAJJAR
- **Öğrenci Numarası:** 225541608
- **Üniversite E-posta:** 225541608@firat.edu.tr
- **GitHub:** https://github.com/Omar-Alfarouk-NAJJAR
- **Ders Kodu:** YMH463

## 1. Proje Özeti
**Tally**, çoktan seçmeli optik formların akıllı telefon kamerası veya cihaz galerisi üzerinden **%100 çevrimdışı (offline)** okunmasını sağlayan Flutter tabanlı bir mobil Optik İşaret Tanıma (OMR) uygulamasıdır. Uygulama; dinamik optik form tasarlama, siyah-beyaz baskıya uygun PDF/PNG dışa aktarma, 4-köşe referans işaretçisi (4-corner fiducial) tabanlı perspektif düzeltme (homografi), sınavsız hızlı test okuma modu (`Sınavsız Form Okut`) ve SQLite v3 tabanlı çevrimdışı yedekleme/geri yükleme (backup/restore) özelliklerini içerir.

## 2. Veri Seti Açıklaması
Bu proje, internetten alınan hazır bir veri setiyle eğitilen bir model yerine, **bilgisayarlı görme ve 4-köşe geometrik hizalama (homografi)** tabanlı bir görüntü işleme motoru kullanmaktadır.

- **Kaynak:** Projede kullanılan test veri seti **tarafımdan oluşturulmuştur**.
- **İçerik:**
  1. **Optik Form Şablonları (PDF/PNG):** Tally ile dinamik olarak üretilmiş, 4-köşe siyah kare referans işaretçili (fiducial markers) farklı soru sayılarındaki optik formlar.
  2. **Test Tarama Görüntüleri:** Basılı formlar üzerinde işaretlenmiş, farklı kamera açıları ve ışık koşullarında çekilmiş örnek optik form fotoğrafları.
- **Teslim Konumu:** Talimatlara uygun olarak veri seti dosyaları kod arşivinin (`225541608_YMH463_Kodlar.zip`) içine **eklenmemiştir**. Veri seti ayrı olarak 4. dosya şeklinde **`225541608_YMH463_VeriSeti.zip`** adıyla yüklenmiştir.

## 3. Mimari ve Teknolojiler
Uygulama **Clean Architecture (Temiz Mimari)** prensiplerine göre geliştirilmiştir:
- **Çatı ve Dil:** Flutter & Dart
- **Görüntü İşleme (OMR):** Gri tonlama, uyarlanabilir eşikleme, 4-köşe fiducial tespiti, homografi dönüşümü ve kabarcık doluluk oranı analizi
- **Yerel Veritabanı:** SQLite (Şema v3) — Tüm veriler çevrimdışı olarak cihazda saklanır
- **Çıktı Motoru:** Dinamik PDF ve PNG optik form üretici
- **Testler:** Flutter Unit ve Widget testleri

## 4. Kurulum ve Çalıştırma
Sistemde **Flutter SDK** kurulu olmalıdır. Proje dizininde sırasıyla aşağıdaki komutlar çalıştırılır:

1. Bağımlılıkları yükleme: `flutter pub get`
2. Uygulamayı çalıştırma: `flutter run`
3. Testleri çalıştırma: `flutter test`

## 5. Temel Modüller
- **Kağıt Okuyucu:** Aktif sınav üzerinden puanlamalı/kayıtlı okuma ve sınav oluşturmadan doğrulama sağlayan `Sınavsız Form Okut` (Test Modu).
- **Formlar:** Dinamik optik form tasarımı, PDF/PNG çıktı alma ve sınava bağlı/sınavsız durum rozetleri.
- **Sınavlar:** Sınav oluşturma, cevap anahtarı tanımlama ve sonuç listeleme.
- **Ayarlar:** Çevrimdışı veritabanı yedekleme/geri yükleme (Backup/Restore) ve geliştirici bilgileri.
