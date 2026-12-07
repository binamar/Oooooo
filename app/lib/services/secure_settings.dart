import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/robin_models.dart';

class SecureSettingsStore {
  static const _storage = FlutterSecureStorage();

  static const _kServerUrl = 'robin_server_url';
  static const _kApiToken = 'robin_api_token';
  static const _kSelectedModel = 'robin_selected_model';
  static const _kDepth = 'robin_depth';
  static const _kTimeLimit = 'robin_time_limit_seconds';
  static const _kAutoDeleteDays = 'robin_auto_delete_days';
  static const _kEngines = 'robin_selected_engines';
  static const _kTheme = 'robin_theme_pref';
  static const _kLocale = 'robin_locale_pref';

  Future<AppSettings> load() async {
    final values = await _storage.readAll();
    List<String> engines = const [];
    final rawEngines = values[_kEngines];
    if (rawEngines != null && rawEngines.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawEngines);
        if (decoded is List) {
          engines = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {
        engines = const [];
      }
    }

    return AppSettings(
      serverUrl: (values[_kServerUrl] ?? '').trim(),
      apiToken: (values[_kApiToken] ?? '').trim(),
      selectedModel: (values[_kSelectedModel] ?? '').trim(),
      depth: values[_kDepth] ?? 'standard',
      timeLimitSeconds: int.tryParse(values[_kTimeLimit] ?? '') ?? 300,
      autoDeleteDays: int.tryParse(values[_kAutoDeleteDays] ?? '') ?? 0,
      selectedEngines: engines,
      themePreference: values[_kTheme] ?? 'system',
      localePreference: values[_kLocale] ?? 'system',
    );
  }

  Future<void> save(AppSettings settings) async {
    await Future.wait([
      _storage.write(key: _kServerUrl, value: settings.serverUrl.trim()),
      _storage.write(key: _kApiToken, value: settings.apiToken.trim()),
      _storage.write(key: _kSelectedModel, value: settings.selectedModel.trim()),
      _storage.write(key: _kDepth, value: settings.depth),
      _storage.write(key: _kTimeLimit, value: settings.timeLimitSeconds.toString()),
      _storage.write(key: _kAutoDeleteDays, value: settings.autoDeleteDays.toString()),
      _storage.write(key: _kEngines, value: jsonEncode(settings.selectedEngines)),
      _storage.write(key: _kTheme, value: settings.themePreference),
      _storage.write(key: _kLocale, value: settings.localePreference),
    ]);
  }

  Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
