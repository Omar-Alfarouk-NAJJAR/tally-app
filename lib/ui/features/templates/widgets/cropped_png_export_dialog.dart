import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../data/services/export/optical_sheet_export_service.dart';

/// Üretilen beyaz kenar boşluklu (Word uyumlu) PNG optik form görselini
/// önizleyen, galeriye kaydeden ve paylaşan diyalog penceresi.
class CroppedPngExportDialog extends StatefulWidget {
  /// Yeni bir [CroppedPngExportDialog.new] oluşturur.
  const CroppedPngExportDialog({
    super.key,
    required this.pngBytes,
    required this.templateName,
    required this.exportService,
  });

  /// Üretilmiş PNG görselinin bayt verisi.
  final Uint8List pngBytes;

  /// Dosya adlandırmasında ve başlıkta kullanılacak şablon adı.
  final String templateName;

  /// Kaydetme ve paylaşma işlemlerini yürüten dışa aktarım servisi.
  final OpticalSheetExportService exportService;

  @override
  State<CroppedPngExportDialog> createState() => _CroppedPngExportDialogState();
}

class _CroppedPngExportDialogState extends State<CroppedPngExportDialog> {
  bool _isSaving = false;

  Future<void> _handleSaveToGallery() async {
    setState(() => _isSaving = true);
    try {
      await widget.exportService.savePngToGallery(
        pngBytes: widget.pngBytes,
        templateName: widget.templateName,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Optik form görseli cihaz galerisine kaydedildi.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Galeriye kaydedilemedi. Paylaş düğmesini kullanabilirsiniz.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _handleShare() async {
    setState(() => _isSaving = true);
    try {
      await widget.exportService.sharePng(
        pngBytes: widget.pngBytes,
        templateName: widget.templateName,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Dialog(
      elevation: 0,
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor, width: 1.0),
      ),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Sınav Köşesi Görseli Hazır',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Çevresindeki beyaz koruma boşluğu sayesinde bu görseli Word sınav kağıdınızın köşesine küçülterek yapıştırabilirsiniz.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.dividerColor,
                        width: 1.0,
                      ),
                    ),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Center(
                        child: Image.memory(
                          widget.pngBytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.end,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _handleShare,
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: const Text('Paylaş'),
                    ),
                    FilledButton.icon(
                      onPressed: _isSaving ? null : _handleSaveToGallery,
                      icon: const Icon(
                        Icons.download_done_rounded,
                        size: 18,
                      ),
                      label: const Text('Galeriye Kaydet'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
