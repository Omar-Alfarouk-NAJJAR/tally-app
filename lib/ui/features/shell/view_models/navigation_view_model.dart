import 'package:flutter/foundation.dart';

/// Ana gezinme çubuğundaki aktif sekmeyi ve Okuyucu sekmesine yönlendirilen
/// seçili sınav kimliğini yöneten ViewModel sınıfı.
class NavigationViewModel extends ChangeNotifier {
  /// Varsayılan sekme diziniyle bir [NavigationViewModel.new] oluşturur.
  NavigationViewModel({int initialIndex = 0}) : _selectedIndex = initialIndex;

  int _selectedIndex;
  String? _requestedExamIdForScanner;

  /// Şu anda seçili olan sekmenin sıfır tabanlı dizini.
  int get selectedIndex => _selectedIndex;

  /// Sınav detayından "Kağıt Okut" tıklandığında Okuyucu'da seçilecek sınav kimliği.
  String? get requestedExamIdForScanner => _requestedExamIdForScanner;

  /// Aktif sekmeyi [index] olarak değiştirir ve arayüzü günceller.
  void selectTab(int index) {
    if (_selectedIndex == index || index < 0 || index > 3) return;
    _selectedIndex = index;
    notifyListeners();
  }

  /// Belirtilen [examId] sınavını aktif seçerek doğrudan Okuyucu sekmesine (`2`) geçer.
  void jumpToScannerWithExam(String examId) {
    _requestedExamIdForScanner = examId;
    _selectedIndex = 2;
    notifyListeners();
  }
}
