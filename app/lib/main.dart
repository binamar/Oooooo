import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_strings.dart';
import 'models/robin_models.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/progress_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/setup_screen.dart';
import 'services/robin_api.dart';
import 'services/secure_settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RobinOsintApp());
}

class RobinOsintApp extends StatefulWidget {
  const RobinOsintApp({super.key});

  @override
  State<RobinOsintApp> createState() => _RobinOsintAppState();
}

class _RobinOsintAppState extends State<RobinOsintApp> {
  final _store = SecureSettingsStore();
  final _api = RobinApiClient();

  AppSettings _settings = const AppSettings();
  bool _loaded = false;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final loaded = await _store.load();
    if (!mounted) return;
    setState(() {
      _settings = loaded;
      _loaded = true;
    });
  }

  Future<void> _updateSettings(AppSettings updated) async {
    await _store.save(updated);
    if (!mounted) return;
    setState(() => _settings = updated);
  }

  Future<void> _clearAllData() async {
    if (_settings.isConfigured) {
      try {
        final items = await _api.listInvestigations(_settings);
        for (final item in items) {
          await _api.deleteInvestigation(_settings, item.id);
        }
      } catch (_) {
        // Proceed with local wipe even if server is offline.
      }
    }
    await _store.clearAll();
    if (!mounted) return;
    setState(() {
      _settings = const AppSettings();
      _tabIndex = 0;
    });
  }

  ThemeMode get _themeMode {
    switch (_settings.themePreference) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Locale? get _locale {
    switch (_settings.localePreference) {
      case 'en':
        return const Locale('en');
      case 'ar':
        return const Locale('ar');
      default:
        return null;
    }
  }

  void _launchInvestigation(BuildContext navContext, String query) {
    Navigator.of(navContext).push(
      MaterialPageRoute(
        builder: (_) => ProgressScreen(
          query: query,
          settings: _settings,
          api: _api,
          onPivotInvestigate: (pivot) => _launchInvestigation(navContext, pivot),
          onOpenSettings: () => setState(() => _tabIndex = 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0F766E);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Robin OSINT',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      locale: _locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: (deviceLocale, supported) {
        if (deviceLocale?.languageCode == 'ar') {
          return const Locale('ar');
        }
        return const Locale('en');
      },
      home: !_loaded
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : !_settings.isConfigured
              ? SetupScreen(
                  initialSettings: _settings,
                  api: _api,
                  onCompleted: _updateSettings,
                )
              : Builder(
                  builder: (navContext) {
                    final s = AppStrings.of(navContext);
                    final pages = [
                      HomeScreen(
                        onInvestigate: (q) => _launchInvestigation(navContext, q),
                      ),
                      HistoryScreen(
                        settings: _settings,
                        api: _api,
                        onPivotInvestigate: (q) => _launchInvestigation(navContext, q),
                      ),
                      SettingsScreen(
                        settings: _settings,
                        api: _api,
                        onSettingsChanged: _updateSettings,
                        onClearAllData: _clearAllData,
                      ),
                    ];

                    return Scaffold(
                      appBar: AppBar(title: Text(s.appTitle)),
                      body: pages[_tabIndex],
                      bottomNavigationBar: NavigationBar(
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
                        destinations: [
                          NavigationDestination(
                            icon: const Icon(Icons.search_outlined),
                            selectedIcon: const Icon(Icons.search),
                            label: s.navSearch,
                          ),
                          NavigationDestination(
                            icon: const Icon(Icons.history_outlined),
                            selectedIcon: const Icon(Icons.history),
                            label: s.navHistory,
                          ),
                          NavigationDestination(
                            icon: const Icon(Icons.settings_outlined),
                            selectedIcon: const Icon(Icons.settings),
                            label: s.navSettings,
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
