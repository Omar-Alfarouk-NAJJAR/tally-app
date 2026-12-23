import 'package:flutter/foundation.dart';

import '../models/template/optical_template_map.dart';

/// Optik form şablonlarının kalıcı depolanması ve yönetilmesi için Domain sözleşmesi.
abstract interface class TemplateRepository implements Listenable {
  /// Kayıtlı tüm optik form şablonlarını döndürür.
  Future<List<OpticalTemplateMap>> getAllTemplates({bool oldestFirst = false});

  /// Belirtilen [id] değerine sahip şablonu döndürür; bulunamazsa `null` döner.
  Future<OpticalTemplateMap?> getTemplateById(String id);

  /// Yeni bir şablonu kaydeder veya mevcut şablonu günceller.
  Future<void> saveTemplate(OpticalTemplateMap template);

  /// Belirtilen [id] değerine sahip şablonu kalıcı olarak siler.
  Future<void> deleteTemplate(String id);

  /// Sunucu ile henüz eşitlenmemiş şablonları listeler.
  Future<List<OpticalTemplateMap>> getUnsyncedTemplates();
}
