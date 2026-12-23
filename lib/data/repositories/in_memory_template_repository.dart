import 'package:flutter/foundation.dart';

import '../../domain/models/template/optical_template_map.dart';
import '../../domain/repositories/template_repository.dart';

/// Bileşen testlerinde dışsal veritabanı kurulumu olmadan hızlı test koşmak için
/// kullanılan yalın bellek içi şablon deposu (sahte başlangıç verisi içermez).
class InMemoryTemplateRepository extends ChangeNotifier
    implements TemplateRepository {
  /// Boş veya isteğe bağlı [initialTemplates] listesiyle yeni bir [InMemoryTemplateRepository.new] başlatır.
  InMemoryTemplateRepository({
    List<OpticalTemplateMap> initialTemplates = const <OpticalTemplateMap>[],
    this.simulatedDelay = Duration.zero,
  }) {
    for (final OpticalTemplateMap tpl in initialTemplates) {
      _storage[tpl.id] = tpl;
    }
  }

  /// İsteğe bağlı yapay yükleme gecikmesi.
  final Duration simulatedDelay;

  final Map<String, OpticalTemplateMap> _storage =
      <String, OpticalTemplateMap>{};

  @override
  Future<List<OpticalTemplateMap>> getAllTemplates({
    bool oldestFirst = false,
  }) async {
    if (simulatedDelay > Duration.zero) {
      await Future<void>.delayed(simulatedDelay);
    }
    final List<OpticalTemplateMap> items = _storage.values.toList()
      ..sort(
        (OpticalTemplateMap a, OpticalTemplateMap b) => oldestFirst
            ? a.createdAt.compareTo(b.createdAt)
            : b.createdAt.compareTo(a.createdAt),
      );
    return List<OpticalTemplateMap>.unmodifiable(items);
  }

  @override
  Future<OpticalTemplateMap?> getTemplateById(String id) async => _storage[id];

  @override
  Future<void> saveTemplate(OpticalTemplateMap template) async {
    _storage[template.id] = template.copyWith(
      updatedAt: DateTime.now().toUtc(),
      isSynced: false,
    );
    notifyListeners();
  }

  @override
  Future<void> deleteTemplate(String id) async {
    if (_storage.remove(id) != null) {
      notifyListeners();
    }
  }

  @override
  Future<List<OpticalTemplateMap>> getUnsyncedTemplates() async {
    return _storage.values
        .where((OpticalTemplateMap item) => !item.isSynced)
        .toList(growable: false);
  }
}
