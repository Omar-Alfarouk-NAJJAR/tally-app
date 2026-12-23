import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../data/services/export/optical_sheet_export_service.dart';
import '../../../../domain/models/template/optical_template_map.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../view_models/sheet_designer_view_model.dart';
import '../widgets/cropped_png_export_dialog.dart';
import '../widgets/optical_sheet_live_preview.dart';

/// Öğretmenin yerleşim düzenini (Dikey / Yatay), isteğe bağlı Öğrenci Numarası
/// ve Kitapçık bölümlerini, modüler üst bilgi satırlarını (`Ad-Soyad`,
/// `Sınıf / Şube`, `Tarih`) ve zorunlu Cevaplar bölümünü tasarlayarak
/// birebir aynı görünümde A4 PDF veya 300 DPI PNG ürettiği ekran.
class SheetDesignerView extends StatefulWidget {
  /// Yeni bir [SheetDesignerView.new] oluşturur.
  const SheetDesignerView({super.key, required this.templateRepository});

  /// Tasarlanan şablonun kaydedileceği depo.
  final TemplateRepository templateRepository;

  @override
  State<SheetDesignerView> createState() => _SheetDesignerViewState();
}

class _SheetDesignerViewState extends State<SheetDesignerView> {
  late final OpticalSheetExportService _exportService;
  late final SheetDesignerViewModel _viewModel;
  late final TextEditingController _nameController;

  static const List<(int, String)> _bookletPresets = <(int, String)>[
    (1, 'A'),
    (2, 'A - B'),
    (3, 'A - B - C'),
    (4, 'A - B - C - D'),
  ];

  @override
  void initState() {
    super.initState();
    _exportService = OpticalSheetExportService();
    _viewModel = SheetDesignerViewModel(
      templateRepository: widget.templateRepository,
      exportService: _exportService,
    );
    _nameController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  bool _validateFormNameOrShowError() {
    final String trimmed = _nameController.text.trim();
    _viewModel.setTemplateName(trimmed);
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Lütfen bir form adı girin'),
          ),
        );
      return false;
    }
    return true;
  }

  Future<void> _handleSaveOnly() async {
    if (!_validateFormNameOrShowError()) return;
    await _viewModel.saveCurrentTemplate();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
          content: Text('Optik form kaydedildi.'),
        ),
      );
    Navigator.of(context).pop();
  }

  Future<void> _handleExportA4Pdf() async {
    if (!_validateFormNameOrShowError()) return;
    try {
      await _viewModel.saveAndExportA4Pdf();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('A4 PDF hazırlanırken bir sorun oluştu.'),
        ),
      );
    }
  }

  Future<void> _handleExportCroppedPng() async {
    if (!_validateFormNameOrShowError()) return;
    try {
      final Uint8List pngBytes = await _viewModel.saveAndGenerateCroppedPng();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => CroppedPngExportDialog(
          pngBytes: pngBytes,
          templateName: _viewModel.templateName,
          exportService: _exportService,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Görsel oluşturulurken bir sorun oluştu.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Optik Form Tasarımcısı'),
        actions: <Widget>[
          ListenableBuilder(
            listenable: _viewModel,
            builder: (BuildContext context, _) {
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: TextButton(
                  onPressed: _viewModel.isBusy ? null : _handleSaveOnly,
                  child: Text(
                    'Kaydet',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (BuildContext context, _) {
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isWide = constraints.maxWidth >= 760;

                final Widget controlsColumn = _buildControlsColumn(theme);
                final Widget previewColumn = _buildPreviewCard(theme);

                if (isWide) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppConstants.maxContentWidth,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              flex: 6,
                              child: SingleChildScrollView(
                                child: controlsColumn,
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 5,
                              child: SingleChildScrollView(
                                child: previewColumn,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: <Widget>[
                    previewColumn,
                    const SizedBox(height: 16),
                    controlsColumn,
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildPreviewCard(ThemeData theme) {
    final bool isHorizontal =
        _viewModel.layoutStyle == SheetLayoutStyle.horizontal;

    return TallyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text('Canlı Form Önizlemesi', style: theme.textTheme.titleMedium),
              TallyBadge(
                label: isHorizontal ? 'Yatay (Sol-Sağ)' : 'Dikey (Üst-Alt)',
                isAccent: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isHorizontal ? 400 : 300),
              child: OpticalSheetLivePreview(
                template: _viewModel.previewTemplate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsColumn(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 1. Form Başlığı ve Yerleşim Düzeni
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Form Bilgileri ve Düzen',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text('Form Başlığı', style: theme.textTheme.labelMedium),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                keyboardType: TextInputType.text,
                enableSuggestions: true,
                autocorrect: true,
                onChanged: _viewModel.setTemplateName,
                decoration: const InputDecoration(
                  hintText: 'Örn: 40 Soruluk Optik Form',
                ),
              ),
              const SizedBox(height: 18),
              Text('Yerleşim Düzeni', style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  _OptionChipButton(
                    label: 'Dikey (Üst-Alt)',
                    icon: Icons.view_agenda_outlined,
                    isSelected:
                        _viewModel.layoutStyle == SheetLayoutStyle.vertical,
                    onTap: () =>
                        _viewModel.setLayoutStyle(SheetLayoutStyle.vertical),
                  ),
                  _OptionChipButton(
                    label: 'Yatay (Sol-Sağ)',
                    icon: Icons.view_sidebar_outlined,
                    isSelected:
                        _viewModel.layoutStyle == SheetLayoutStyle.horizontal,
                    onTap: () =>
                        _viewModel.setLayoutStyle(SheetLayoutStyle.horizontal),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. İsteğe Bağlı Optik Bölümler: Öğrenci Numarası, Kitapçık ve Ad-Soyad Izgarası
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Optik Kodlama Bölümleri',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Kapattığınız bölümlerin alanı otomatik olarak Cevaplar bölümüne aktarılır ve baloncuklar büyür.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),

              // Bağımsız Öğrenci Numarası Anahtarı
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Öğrenci Numarası',
                  style: theme.textTheme.titleSmall,
                ),
                subtitle: Text(
                  _viewModel.includeStudentId
                      ? '${_viewModel.studentIdDigits} haneli öğrenci numarası kodlama alanı aktif.'
                      : 'Kapalı — okuma sırasında otomatik sıra etiketi atanır.',
                  style: theme.textTheme.bodySmall,
                ),
                value: _viewModel.includeStudentId,
                onChanged: _viewModel.setIncludeStudentId,
              ),
              if (_viewModel.includeStudentId) ...<Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'Öğrenci Numarası Uzunluğu',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    TallyBadge(
                      label: '${_viewModel.studentIdDigits} Hane',
                      isAccent: true,
                    ),
                  ],
                ),
                Slider(
                  value: _viewModel.studentIdDigits.toDouble(),
                  min: AppConstants.minStudentIdDigits.toDouble(),
                  max: AppConstants.maxStudentIdDigits.toDouble(),
                  divisions:
                      AppConstants.maxStudentIdDigits -
                      AppConstants.minStudentIdDigits,
                  activeColor: AppColors.accent,
                  onChanged: (double val) =>
                      _viewModel.setStudentIdDigits(val.round()),
                ),
              ],

              const Divider(),

              // Bağımsız Kitapçık Anahtarı
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Kitapçık', style: theme.textTheme.titleSmall),
                subtitle: Text(
                  _viewModel.includeBookletType
                      ? 'Öğrenci kağıdındaki kitapçık türüne göre puanlanır.'
                      : 'Kapalı — tüm kağıtlar doğrudan tek cevap anahtarıyla puanlanır.',
                  style: theme.textTheme.bodySmall,
                ),
                value: _viewModel.includeBookletType,
                onChanged: _viewModel.setIncludeBookletType,
              ),
              if (_viewModel.includeBookletType) ...<Widget>[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _bookletPresets
                      .map(
                        ((int, String) item) => _OptionChipButton(
                          label: item.$2,
                          isSelected:
                              _viewModel.bookletOptionCount == item.$1,
                          onTap: () =>
                              _viewModel.setBookletOptionCount(item.$1),
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: 10),
              ],

              const Divider(),

              // İsteğe bağlı 29 harfli Ad - Soyad optik kodlama ızgarası
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Optik Ad - Soyad Izgarası (29 Harf)',
                  style: theme.textTheme.titleSmall,
                ),
                subtitle: Text(
                  'Öğrencilerin adını baloncuklarla optik olarak kodlamasını sağlar.',
                  style: theme.textTheme.bodySmall,
                ),
                value: _viewModel.includeFullNameGrid,
                onChanged: _viewModel.setIncludeFullNameGrid,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Modüler Üst Bilgi Kutusu Anahtarları (PDF & PNG Birebir Aynı)
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Üst Bilgi Kutusu (PDF ve PNG)',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Tümü kapalıyken üstte hiçbir çerçeve çizilmez (Word sınav belgesine yapıştırmaya hazır temiz çıktı).',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('Ad-Soyad', style: theme.textTheme.titleSmall),
                value: _viewModel.showHeaderFullName,
                onChanged: _viewModel.setShowHeaderFullName,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('Sınıf / Şube', style: theme.textTheme.titleSmall),
                value: _viewModel.showHeaderClassSection,
                onChanged: _viewModel.setShowHeaderClassSection,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('Tarih', style: theme.textTheme.titleSmall),
                value: _viewModel.showHeaderDate,
                onChanged: _viewModel.setShowHeaderDate,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Zorunlu Cevaplar Bölümü (Sorular ve Seçenekler)
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      'Cevaplar (Soru Sayısı)',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TallyBadge(
                    label: '${_viewModel.questionCount} Soru',
                    isAccent: true,
                  ),
                ],
              ),
              Slider(
                value: _viewModel.questionCount.toDouble(),
                min: AppConstants.designerMinQuestions.toDouble(),
                max: AppConstants.designerMaxQuestions.toDouble(),
                divisions: 18,
                activeColor: AppColors.accent,
                onChanged: (double val) =>
                    _viewModel.setQuestionCount((val / 5).round() * 5),
              ),
              const SizedBox(height: 8),
              Text('Seçenek Sayısı', style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  _OptionChipButton(
                    label: '4 Seçenek (A - D)',
                    isSelected: !_viewModel.useFiveChoices,
                    onTap: () => _viewModel.setUseFiveChoices(false),
                  ),
                  _OptionChipButton(
                    label: '5 Seçenek (A - E)',
                    isSelected: _viewModel.useFiveChoices,
                    onTap: () => _viewModel.setUseFiveChoices(true),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 5. Dışa Aktarım Seçenekleri (A4 PDF ve 300 DPI PNG)
        TallyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Formu Dışa Aktar', style: theme.textTheme.titleMedium),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _viewModel.isBusy ? null : _handleExportA4Pdf,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Tam Sayfa A4 PDF Yazdır / İndir'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _viewModel.isBusy ? null : _handleExportCroppedPng,
                icon: const Icon(Icons.image_outlined, size: 18),
                label: const Text('Word Uyumlu Net Görsel (PNG) İndir'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OptionChipButton extends StatelessWidget {
  const _OptionChipButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;

    final Color bgColor = isSelected
        ? (isDark ? AppColors.accentSubtleDark : AppColors.accentSubtleLight)
        : theme.colorScheme.surface;
    final Color borderColor = isSelected
        ? AppColors.accent
        : theme.dividerColor;
    final Color textColor = isSelected
        ? (isDark ? AppColors.accent : AppColors.accentPressed)
        : theme.colorScheme.onSurface;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 16, color: textColor),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(color: textColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
