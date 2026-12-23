import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_card.dart';
import '../../../../core/widgets/tally_logo_mark.dart';
import '../../../../data/services/backup/database_backup_service.dart';

/// Açık/Koyu/Sistem tema tercihinin, %100 çevrimdışı SQLite Veri Yedekleme ve
/// Geri Yükleme bölümünün, gizlilik açıklamasının ve "Hakkında" bölümünün
/// yer aldığı öğretmen dostu Ayarlar ekranı.
class SettingsView extends StatefulWidget {
  /// Yeni bir [SettingsView.new] oluşturur.
  const SettingsView({
    super.key,
    required this.themeController,
    this.backupService,
  });

  /// Tema durumu yöneticisi.
  final ThemeController themeController;

  /// Çevrimdışı yerel veritabanı yedekleme ve geri yükleme servisi.
  final DatabaseBackupService? backupService;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

enum _BackupExportChoice { saveToDevice, shareFile }

class _SettingsViewState extends State<SettingsView> {
  bool _isBackupBusy = false;

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Text(message),
        ),
      );
  }

  Future<void> _handleBackupAction() async {
    final DatabaseBackupService? service = widget.backupService;
    if (service == null || _isBackupBusy) return;

    final String previewName = DatabaseBackupService.buildTimestampedFileName();
    final _BackupExportChoice? choice =
        await showModalBottomSheet<_BackupExportChoice>(
          context: context,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
          builder: (BuildContext sheetContext) {
            final ThemeData theme = Theme.of(sheetContext);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Veritabanı Yedeği Al',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Dosya adı: $previewName',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      leading: const Icon(Icons.download_rounded),
                      title: const Text('Cihaza Kaydet (.db)'),
                      subtitle: const Text(
                        'İndirilenler veya seçtiğiniz klasöre kaydeder.',
                      ),
                      onTap: () => Navigator.of(
                        sheetContext,
                      ).pop(_BackupExportChoice.saveToDevice),
                    ),
                    ListTile(
                      leading: const Icon(Icons.ios_share_rounded),
                      title: const Text('Yedek Dosyasını Paylaş'),
                      subtitle: const Text(
                        'Dosyalar, USB, e-posta veya başka bir cihaza aktarın.',
                      ),
                      onTap: () => Navigator.of(
                        sheetContext,
                      ).pop(_BackupExportChoice.shareFile),
                    ),
                  ],
                ),
              ),
            );
          },
        );

    if (choice == null || !mounted) return;

    setState(() => _isBackupBusy = true);
    try {
      if (choice == _BackupExportChoice.saveToDevice) {
        final String savedPath = await service.saveBackupToDevice();
        _showSnack('Veritabanı yedeği kaydedildi: $savedPath');
      } else {
        await service.shareBackup();
      }
    } on BackupException catch (e) {
      _showSnack(e.message);
    } catch (_) {
      _showSnack('Yedek oluşturulurken bir sorun oluştu.');
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }

  Future<void> _handleRestoreAction() async {
    final DatabaseBackupService? service = widget.backupService;
    if (service == null || _isBackupBusy) return;

    setState(() => _isBackupBusy = true);
    ValidatedBackupPayload? payload;
    try {
      payload = await service.pickAndValidateBackup();
    } on BackupException catch (e) {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
      _showSnack(e.message);
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
      _showSnack('Yedek dosyası seçilirken bir sorun oluştu.');
      return;
    }

    if (!mounted) return;
    if (payload == null) {
      setState(() => _isBackupBusy = false);
      return;
    }

    final ValidatedBackupPayload verified = payload;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          elevation: 0,
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.dividerColor, width: 1.0),
          ),
          title: const Text('Yedekten Geri Yükle'),
          content: Text(
            'Seçilen yedek dosyası (${verified.fileName}) doğrulandı:\n'
            '• ${verified.templateCount} optik form\n'
            '• ${verified.examCount} sınav\n'
            '• ${verified.resultCount} öğrenci sonucu\n\n'
            'Bu işlem cihazdaki mevcut tüm verilerin üzerine yazacaktır. '
            'Devam etmek istediğinize emin misiniz?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Geri Yükle'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
      return;
    }

    try {
      await service.restoreValidatedBackup(verified);
      _showSnack('Veritabanı yedeği başarıyla geri yüklendi.');
    } on BackupException catch (e) {
      _showSnack(e.message);
    } catch (_) {
      _showSnack('Veritabanı geri yüklenirken bir sorun oluştu.');
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }

  Future<void> _openDeveloperGitHub() async {
    final Uri uri = Uri.parse(AppConstants.developerGithubUrl);
    try {
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        _showSnack('GitHub bağlantısı açılamadı.');
      }
    } catch (_) {
      _showSnack('GitHub bağlantısı açılamadı.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool canUseBackup = widget.backupService != null && !_isBackupBusy;

    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (BuildContext context, _) {
        final ThemeMode activeMode = widget.themeController.themeMode;

        return SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: <Widget>[
              Text('Ayarlar', style: theme.textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(
                'Uygulama görünümünü, veri yedeklerinizi ve çalışma tercihlerinizi buradan yönetebilirsiniz.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),

              // 1. Görünüm ve Tema
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Görünüm ve Tema', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      'Göz yormayan aydınlık kağıt görünümü veya loş ortamlar için koyu görünüm seçin.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        _ThemeOptionChip(
                          label: 'Açık Tema',
                          icon: Icons.light_mode_outlined,
                          isSelected: activeMode == ThemeMode.light,
                          onTap: () => widget.themeController.setThemeMode(
                            ThemeMode.light,
                          ),
                        ),
                        _ThemeOptionChip(
                          label: 'Koyu Tema',
                          icon: Icons.dark_mode_outlined,
                          isSelected: activeMode == ThemeMode.dark,
                          onTap: () => widget.themeController.setThemeMode(
                            ThemeMode.dark,
                          ),
                        ),
                        _ThemeOptionChip(
                          label: 'Sistem Varsayılanı',
                          icon: Icons.brightness_auto_outlined,
                          isSelected: activeMode == ThemeMode.system,
                          onTap: () => widget.themeController.setThemeMode(
                            ThemeMode.system,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. Veri Yedekleme ve Geri Yükleme (%100 Çevrimdışı)
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          'Veri Yedekleme ve Geri Yükleme',
                          style: theme.textTheme.titleMedium,
                        ),
                        const TallyBadge(label: 'Çevrimdışı .db'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tüm optik formlarınızı, sınavlarınızı ve okunan öğrenci sonuçlarını tek bir veritabanı dosyası (.db) olarak yedekleyebilir veya daha önce aldığınız bir yedeği geri yükleyebilirsiniz.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    if (_isBackupBusy)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            color: AppColors.accent,
                            backgroundColor: theme.dividerColor,
                          ),
                        ),
                      ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton(
                            onPressed: canUseBackup
                                ? _handleBackupAction
                                : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.backup_outlined,
                                    size: 18,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Yedek Al',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: canUseBackup
                                ? _handleRestoreAction
                                : null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.settings_backup_restore_rounded,
                                    size: 18,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Yedekten Geri Yükle',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. Çevrimdışı Çalışma ve Gizlilik
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          'Çevrimdışı Çalışma ve Gizlilik',
                          style: theme.textTheme.titleMedium,
                        ),
                        const TallyBadge(
                          label: 'İnternetsiz Kullanım',
                          isAccent: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Hazırladığınız optik formlar ve okuttuğunuz öğrenci kağıtları internet bağlantısına ihtiyaç duymadan doğrudan cihazınızda saklanır. Hiçbir veri dış sunuculara gönderilmez; sınıf ortamında güvenle ve kesintisiz kullanabilirsiniz.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Hakkında (About) Bölümü
              TallyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Hakkında', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        const TallyLogoMark(size: 42),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                AppConstants.appName,
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppConstants.appTagline,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 12),
                    const _AboutInfoRow(
                      label: 'Uygulama Sürümü',
                      value: AppConstants.appVersion,
                    ),
                    const SizedBox(height: 12),
                    _DeveloperInfoRow(onOpenGitHub: _openDeveloperGitHub),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge,
          ),
        ),
      ],
    );
  }
}

class _DeveloperInfoRow extends StatelessWidget {
  const _DeveloperInfoRow({required this.onOpenGitHub});

  final VoidCallback onOpenGitHub;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text('Geliştirici', style: theme.textTheme.bodyMedium),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                AppConstants.developerName,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      AppConstants.developerEmail,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'GitHub',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: onOpenGitHub,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: theme.dividerColor,
                            width: 1.0,
                          ),
                        ),
                        child: CustomPaint(
                          size: const Size.square(16),
                          painter: _GitHubMarkPainter(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Standart GitHub Octocat vektörel simgesi (ham URL göstermeden yalnızca ikon çizer).
class _GitHubMarkPainter extends CustomPainter {
  const _GitHubMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final Path path = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(12.0, 0.3)
      ..cubicTo(5.37, 0.3, 0.0, 5.67, 0.0, 12.3)
      ..cubicTo(0.0, 17.6, 3.438, 22.1, 8.205, 23.685)
      ..cubicTo(8.805, 23.795, 9.025, 23.425, 9.025, 23.105)
      ..cubicTo(9.025, 22.82, 9.015, 22.065, 9.01, 21.065)
      ..cubicTo(5.672, 21.79, 4.968, 19.455, 4.968, 19.455)
      ..cubicTo(4.422, 18.07, 3.633, 17.7, 3.633, 17.7)
      ..cubicTo(2.546, 16.956, 3.717, 16.971, 3.717, 16.971)
      ..cubicTo(4.922, 17.055, 5.555, 18.207, 5.555, 18.207)
      ..cubicTo(6.625, 20.042, 8.364, 19.512, 9.05, 19.205)
      ..cubicTo(9.158, 18.429, 9.467, 17.9, 9.81, 17.6)
      ..cubicTo(7.145, 17.295, 4.344, 16.268, 4.344, 11.67)
      ..cubicTo(4.344, 10.36, 4.809, 9.29, 5.579, 8.45)
      ..cubicTo(5.444, 8.147, 5.039, 6.927, 5.684, 5.274)
      ..cubicTo(5.684, 5.274, 6.689, 4.952, 8.984, 6.504)
      ..cubicTo(9.944, 6.237, 10.964, 6.105, 11.984, 6.099)
      ..cubicTo(13.004, 6.105, 14.024, 6.237, 14.984, 6.504)
      ..cubicTo(17.264, 4.952, 18.269, 5.274, 18.269, 5.274)
      ..cubicTo(18.914, 6.927, 18.509, 8.147, 18.389, 8.45)
      ..cubicTo(19.154, 9.29, 19.619, 10.36, 19.619, 11.67)
      ..cubicTo(19.619, 16.28, 16.814, 17.295, 14.144, 17.59)
      ..cubicTo(14.564, 17.95, 14.954, 18.686, 14.954, 19.81)
      ..cubicTo(14.954, 21.416, 14.939, 22.706, 14.939, 23.096)
      ..cubicTo(14.939, 23.411, 15.149, 23.786, 15.764, 23.666)
      ..cubicTo(20.565, 22.092, 24.0, 17.592, 24.0, 12.3)
      ..cubicTo(24.0, 5.67, 18.627, 0.3, 12.0, 0.3)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GitHubMarkPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _ThemeOptionChip extends StatelessWidget {
  const _ThemeOptionChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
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
    final Color contentColor = isSelected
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 17, color: contentColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: contentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
