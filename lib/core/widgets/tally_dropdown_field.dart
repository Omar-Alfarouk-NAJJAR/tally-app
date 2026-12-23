import 'package:material_ui/material_ui.dart';

/// Tekil `String` kimliği ve görünen metni tutan açılır liste öğesi modeli.
class TallyDropdownOption {
  /// Yeni bir [TallyDropdownOption.new] oluşturur.
  const TallyDropdownOption({required this.id, required this.label});

  /// Seçeneğin benzersiz metin kimliği.
  final String id;

  /// Kullanıcıya gösterilecek Türkçe etiket.
  final String label;
}

/// Nesne referansı veya bayatlamış (stale) kimlik nedeniyle oluşan `DropdownButton`
/// çökmelerini kesin olarak önleyen, `String` kimlik tabanlı düz açılır seçim alanı.
class TallyDropdownField extends StatelessWidget {
  /// Yeni bir [TallyDropdownField.new] oluşturur.
  const TallyDropdownField({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onChanged,
    this.hintText,
    this.enabled = true,
  });

  /// Gösterilecek seçenekler listesi.
  final List<TallyDropdownOption> options;

  /// Seçili olan öğenin `String` kimliği.
  final String? selectedId;

  /// Kullanıcı yeni bir kimlik seçtiğinde tetiklenen geri çağırma.
  final ValueChanged<String?>? onChanged;

  /// Seçili öğe yokken gösterilecek ipucu metni.
  final String? hintText;

  /// Seçim alanının etkin olup olmadığı.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Aynı kimliğe sahip mükerrer kayıtlar varsa tekilleştirilir.
    final Set<String> seenIds = <String>{};
    final List<TallyDropdownOption> uniqueOptions = <TallyDropdownOption>[];
    for (final TallyDropdownOption opt in options) {
      if (seenIds.add(opt.id)) {
        uniqueOptions.add(opt);
      }
    }

    // Seçili kimlik listede mevcut değilse güvenli biçimde null değerine düşülür.
    final String? safeValue =
        (selectedId != null && seenIds.contains(selectedId))
        ? selectedId
        : null;

    return InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          borderRadius: BorderRadius.circular(10),
          dropdownColor: theme.colorScheme.surface,
          hint: hintText != null
              ? Text(
                  hintText!,
                  style: theme.textTheme.bodyMedium,
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          items: uniqueOptions
              .map(
                (TallyDropdownOption opt) => DropdownMenuItem<String>(
                  value: opt.id,
                  child: Text(
                    opt.label,
                    style: theme.textTheme.bodyLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(growable: false),
          onChanged: enabled ? onChanged : null,
        ),
      ),
    );
  }
}
