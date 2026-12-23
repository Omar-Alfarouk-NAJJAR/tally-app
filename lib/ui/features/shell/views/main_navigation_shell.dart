import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../../../core/widgets/tally_badge.dart';
import '../../../../core/widgets/tally_logo_mark.dart';
import '../../../../data/services/backup/database_backup_service.dart';
import '../../../../domain/repositories/exam_repository.dart';
import '../../../../domain/repositories/template_repository.dart';
import '../../dashboard/views/exams_dashboard_view.dart';
import '../../scanner/views/scanner_hub_view.dart';
import '../../settings/views/settings_view.dart';
import '../../templates/views/templates_overview_view.dart';
import '../view_models/navigation_view_model.dart';

/// Ekran genişliğine uyum sağlayan (mobil alt çubuk / geniş ekran yan ray)
/// minimal ve insan elinden çıkmış ana uygulama gezinme kabuğu.
class MainNavigationShell extends StatelessWidget {
  /// Yeni bir [MainNavigationShell.new] oluşturur.
  const MainNavigationShell({
    super.key,
    required this.navigationViewModel,
    required this.themeController,
    required this.templateRepository,
    required this.examRepository,
    this.backupService,
  });

  /// Sekme durumunu yöneten ViewModel.
  final NavigationViewModel navigationViewModel;

  /// Açık/Koyu tema geçişlerini yöneten denetleyici.
  final ThemeController themeController;

  /// Kalıcı optik form şablonlarına erişim sağlayan depo.
  final TemplateRepository templateRepository;

  /// Kalıcı sınav ve öğrenci sonuçlarına erişim sağlayan depo.
  final ExamRepository examRepository;

  /// Çevrimdışı SQLite veritabanı yedekleme ve geri yükleme servisi.
  final DatabaseBackupService? backupService;

  static const List<String> _sectionTitles = <String>[
    'Sınavlar',
    'Optik Formlar',
    'Kağıt Okuyucu',
    'Ayarlar',
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: navigationViewModel,
      builder: (BuildContext context, _) {
        final int currentIndex = navigationViewModel.selectedIndex;
        final ThemeData theme = Theme.of(context);
        final bool isDark = theme.brightness == Brightness.dark;

        final List<Widget> pages = <Widget>[
          ExamsDashboardView(
            examRepository: examRepository,
            templateRepository: templateRepository,
            onStartScanningForExam: navigationViewModel.jumpToScannerWithExam,
          ),
          TemplatesOverviewView(
            templateRepository: templateRepository,
            examRepository: examRepository,
          ),
          ScannerHubView(
            templateRepository: templateRepository,
            examRepository: examRepository,
            navigationViewModel: navigationViewModel,
          ),
          SettingsView(
            themeController: themeController,
            backupService: backupService,
          ),
        ];

        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool useSideRail =
                constraints.maxWidth >
                AppConstants.expandedNavigationBreakpoint;

            return Scaffold(
              appBar: AppBar(
                titleSpacing: 16,
                title: Row(
                  children: <Widget>[
                    const TallyLogoMark(size: 28),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        _sectionTitles[currentIndex],
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                actions: <Widget>[
                  const TallyBadge(
                    label: 'İnternetsiz Çalışır',
                    isAccent: true,
                    leadingDot: true,
                    compact: true,
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: isDark ? 'Açık Temaya Geç' : 'Koyu Temaya Geç',
                    onPressed: () =>
                        themeController.toggleBrightness(theme.brightness),
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              body: SafeArea(
                bottom: useSideRail,
                child: Row(
                  children: <Widget>[
                    if (useSideRail) ...<Widget>[
                      NavigationRail(
                        selectedIndex: currentIndex,
                        onDestinationSelected: navigationViewModel.selectTab,
                        labelType: NavigationRailLabelType.all,
                        minWidth: 88,
                        destinations: const <NavigationRailDestination>[
                          NavigationRailDestination(
                            icon: Icon(Icons.assignment_outlined),
                            selectedIcon: Icon(Icons.assignment),
                            label: Text('Sınavlar'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.grid_view_outlined),
                            selectedIcon: Icon(Icons.grid_view_rounded),
                            label: Text('Formlar'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.center_focus_weak_outlined),
                            selectedIcon: Icon(Icons.center_focus_strong),
                            label: Text('Okuyucu'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.tune_outlined),
                            selectedIcon: Icon(Icons.tune),
                            label: Text('Ayarlar'),
                          ),
                        ],
                      ),
                      const VerticalDivider(width: 1, thickness: 1),
                    ],
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppConstants.maxContentWidth,
                          ),
                          child: IndexedStack(
                            index: currentIndex,
                            children: pages,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              bottomNavigationBar: useSideRail
                  ? null
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: theme.dividerColor,
                            width: 1.0,
                          ),
                        ),
                      ),
                      child: NavigationBar(
                        selectedIndex: currentIndex,
                        onDestinationSelected: navigationViewModel.selectTab,
                        destinations: const <NavigationDestination>[
                          NavigationDestination(
                            icon: Icon(Icons.assignment_outlined),
                            selectedIcon: Icon(Icons.assignment),
                            label: 'Sınavlar',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.grid_view_outlined),
                            selectedIcon: Icon(Icons.grid_view_rounded),
                            label: 'Formlar',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.center_focus_weak_outlined),
                            selectedIcon: Icon(Icons.center_focus_strong),
                            label: 'Okuyucu',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.tune_outlined),
                            selectedIcon: Icon(Icons.tune),
                            label: 'Ayarlar',
                          ),
                        ],
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}
