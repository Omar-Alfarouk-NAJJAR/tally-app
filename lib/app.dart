import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'data/data_sources/local/app_database.dart';
import 'data/repositories/sqlite_exam_repository.dart';
import 'data/repositories/sqlite_template_repository.dart';
import 'data/services/backup/database_backup_service.dart';
import 'domain/repositories/exam_repository.dart';
import 'domain/repositories/template_repository.dart';
import 'ui/features/shell/view_models/navigation_view_model.dart';
import 'ui/features/shell/views/main_navigation_shell.dart';
import 'ui/features/splash/views/splash_screen.dart';

/// Tally uygulamasının kök bileşeni; tema yönetimini, sistem gezinme/durum
/// çubuğu senkronizasyonunu, açılış ekranı geçişini ve kalıcı SQLite depolarının
/// üst düzey aktarımını koordine eder.
class TallyApp extends StatefulWidget {
  /// Yeni bir [TallyApp.new] oluşturur.
  const TallyApp({
    super.key,
    this.themeController,
    this.templateRepository,
    this.examRepository,
    this.backupService,
    this.splashDuration = const Duration(milliseconds: 1150),
  });

  /// İsteğe bağlı dışarıdan enjekte edilebilen tema denetleyicisi.
  final ThemeController? themeController;

  /// İsteğe bağlı dışarıdan enjekte edilebilen şablon deposu (varsayılan: kalıcı SQLite).
  final TemplateRepository? templateRepository;

  /// İsteğe bağlı dışarıdan enjekte edilebilen sınav deposu (varsayılan: kalıcı SQLite).
  final ExamRepository? examRepository;

  /// İsteğe bağlı dışarıdan enjekte edilebilen çevrimdışı veritabanı yedekleme servisi.
  final DatabaseBackupService? backupService;

  /// Açılış ekranının gösterilme süresi.
  final Duration splashDuration;

  @override
  State<TallyApp> createState() => _TallyAppState();
}

class _TallyAppState extends State<TallyApp> {
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  AppDatabase? _ownedDatabase;
  late final TemplateRepository _templateRepository;
  late final ExamRepository _examRepository;
  DatabaseBackupService? _backupService;
  late final NavigationViewModel _navigationViewModel;

  bool _isSplashCompleted = false;

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemeController();

    SqliteTemplateRepository? ownedTemplateRepo;
    SqliteExamRepository? ownedExamRepo;

    if (widget.templateRepository == null || widget.examRepository == null) {
      _ownedDatabase = AppDatabase();
    }
    if (widget.templateRepository == null) {
      ownedTemplateRepo = SqliteTemplateRepository(
        appDatabase: _ownedDatabase!,
      );
    }
    if (widget.examRepository == null) {
      ownedExamRepo = SqliteExamRepository(appDatabase: _ownedDatabase!);
    }

    _templateRepository = widget.templateRepository ?? ownedTemplateRepo!;
    _examRepository = widget.examRepository ?? ownedExamRepo!;

    if (widget.backupService != null) {
      _backupService = widget.backupService;
    } else if (_ownedDatabase != null) {
      _backupService = DatabaseBackupService(
        appDatabase: _ownedDatabase!,
        onDatabaseRestored: () {
          ownedTemplateRepo?.notifyExternalReload();
          ownedExamRepo?.notifyExternalReload();
        },
      );
    }

    _navigationViewModel = NavigationViewModel();
  }

  @override
  void dispose() {
    _navigationViewModel.dispose();
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    _ownedDatabase?.close();
    super.dispose();
  }

  void _handleSplashCompleted() {
    if (!mounted) return;
    setState(() {
      _isSplashCompleted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (BuildContext context, _) {
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: _themeController.themeMode,
          builder: (BuildContext context, Widget? child) {
            final Brightness effectiveBrightness = Theme.of(context).brightness;
            final SystemUiOverlayStyle overlayStyle = AppTheme.overlayStyleFor(
              effectiveBrightness,
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: _isSplashCompleted
                ? MainNavigationShell(
                    key: const ValueKey<String>('main_shell'),
                    navigationViewModel: _navigationViewModel,
                    themeController: _themeController,
                    templateRepository: _templateRepository,
                    examRepository: _examRepository,
                    backupService: _backupService,
                  )
                : SplashScreen(
                    key: const ValueKey<String>('splash_screen'),
                    displayDuration: widget.splashDuration,
                    onInitializationComplete: _handleSplashCompleted,
                  ),
          ),
        );
      },
    );
  }
}
