import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/robin_models.dart';
import '../services/robin_api.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.api,
    required this.onSettingsChanged,
    required this.onClearAllData,
  });

  final AppSettings settings;
  final RobinApiClient api;
  final Future<void> Function(AppSettings updated) onSettingsChanged;
  final Future<void> Function() onClearAllData;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;

  bool _obscureToken = true;
  late String _selectedModel;
  late String _depth;
  late int _timeLimitSeconds;
  late int _autoDeleteDays;
  late List<String> _selectedEngines;

  List<ModelOption> _models = const [];
  List<String> _availableEngines = const [];
  bool _testing = false;
  String? _connectionStatus;
  bool _connectionError = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.settings.serverUrl);
    _tokenController = TextEditingController(text: widget.settings.apiToken);
    _selectedModel = widget.settings.selectedModel;
    _depth = widget.settings.depth;
    _timeLimitSeconds = widget.settings.timeLimitSeconds;
    _autoDeleteDays = widget.settings.autoDeleteDays;
    _selectedEngines = List<String>.from(widget.settings.selectedEngines);
    _fetchServerMetadata();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _fetchServerMetadata() async {
    if (!widget.settings.isConfigured) return;
    try {
      final results = await Future.wait([
        widget.api.fetchModels(widget.settings.serverUrl, widget.settings.apiToken),
        widget.api.checkHealth(widget.settings.serverUrl, widget.settings.apiToken),
      ]);
      if (!mounted) return;
      final catalog = results[0] as ModelsCatalog;
      final health = results[1] as HealthStatus;
      setState(() {
        _models = catalog.models;
        _availableEngines = health.engines;
      });
    } catch (_) {
      // Non-blocking when server is offline.
    }
  }

  Future<void> _runConnectionTest() async {
    final s = AppStrings.of(context);
    setState(() {
      _testing = true;
      _connectionStatus = null;
    });
    try {
      final health = await widget.api.checkHealth(
        _urlController.text.trim(),
        _tokenController.text.trim(),
      );
      final catalog = await widget.api.fetchModels(
        _urlController.text.trim(),
        _tokenController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _models = catalog.models;
        _availableEngines = health.engines;
        _connectionError = !health.tor.isUp;
        _connectionStatus =
            '${s.connectionSuccess} • ${s.torStatusText(health.tor.status, health.tor.latencyMs)}';
      });
    } on RobinApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _connectionError = true;
        _connectionStatus = e.kind == RobinErrorKind.offline
            ? s.errOffline
            : e.kind == RobinErrorKind.unauthorized
                ? s.errUnauthorized
                : e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  Future<void> _saveAdvanced() async {
    final s = AppStrings.of(context);
    final updated = widget.settings.copyWith(
      serverUrl: _urlController.text.trim().replaceAll(RegExp(r'/+$'), ''),
      apiToken: _tokenController.text.trim(),
      selectedModel: _selectedModel,
      depth: _depth,
      timeLimitSeconds: _timeLimitSeconds,
      autoDeleteDays: _autoDeleteDays,
      selectedEngines: _selectedEngines,
    );
    await widget.onSettingsChanged(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.settingsSaved)),
    );
  }

  Future<void> _confirmClearAll() async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.clearAllTitle),
        content: Text(s.clearAllBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.clearAllData),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.onClearAllData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.appearanceTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'system', label: Text(s.themeSystem)),
                    ButtonSegment(value: 'light', label: Text(s.themeLight)),
                    ButtonSegment(value: 'dark', label: Text(s.themeDark)),
                  ],
                  selected: {widget.settings.themePreference},
                  onSelectionChanged: (sel) {
                    widget.onSettingsChanged(
                      widget.settings.copyWith(themePreference: sel.first),
                    );
                  },
                ),
                const SizedBox(height: 20),
                Text(s.languageTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'system', label: Text(s.langSystem)),
                    ButtonSegment(value: 'en', label: Text(s.langEnglish)),
                    ButtonSegment(value: 'ar', label: Text(s.langArabic)),
                  ],
                  selected: {widget.settings.localePreference},
                  onSelectionChanged: (sel) {
                    widget.onSettingsChanged(
                      widget.settings.copyWith(localePreference: sel.first),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ExpansionTile(
            initiallyExpanded: false,
            title: Text(s.advancedTitle),
            subtitle: Text(s.advancedSubtitle),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              TextField(
                controller: _urlController,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: s.serverUrlLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tokenController,
                obscureText: _obscureToken,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: s.apiTokenLabel,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureToken ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _obscureToken = !_obscureToken),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _models.any((m) => m.id == _selectedModel)
                    ? _selectedModel
                    : '',
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.llmModelLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: '', child: Text(s.modelAutoDefault)),
                  ..._models.map(
                    (m) => DropdownMenuItem(
                      value: m.id,
                      child: Text(m.label, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _selectedModel = val ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _depth,
                decoration: InputDecoration(
                  labelText: s.depthLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: 'quick', child: Text(s.depthQuick)),
                  DropdownMenuItem(value: 'standard', child: Text(s.depthStandard)),
                  DropdownMenuItem(value: 'deep', child: Text(s.depthDeep)),
                ],
                onChanged: (val) => setState(() => _depth = val ?? 'standard'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _timeLimitSeconds,
                decoration: InputDecoration(
                  labelText: s.timeLimitLabel,
                  border: const OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 180, child: Text('180s')),
                  DropdownMenuItem(value: 300, child: Text('300s')),
                  DropdownMenuItem(value: 600, child: Text('600s')),
                  DropdownMenuItem(value: 900, child: Text('900s')),
                ],
                onChanged: (val) => setState(() => _timeLimitSeconds = val ?? 300),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _autoDeleteDays,
                decoration: InputDecoration(
                  labelText: s.autoDeleteLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [0, 1, 7, 30, 90]
                    .map(
                      (days) => DropdownMenuItem(
                        value: days,
                        child: Text(s.autoDeleteDaysOption(days)),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _autoDeleteDays = val ?? 0),
              ),
              if (_availableEngines.isNotEmpty) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    _selectedEngines.isEmpty
                        ? '${s.enginesFilterLabel} (${s.allEnginesLabel})'
                        : s.enginesFilterLabel,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _availableEngines.map((engine) {
                    final selected = _selectedEngines.contains(engine);
                    return FilterChip(
                      label: Text(engine),
                      selected: selected,
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _selectedEngines.add(engine);
                          } else {
                            _selectedEngines.remove(engine);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
              if (_connectionStatus != null) ...[
                const SizedBox(height: 12),
                Text(
                  _connectionStatus!,
                  style: TextStyle(
                    color: _connectionError
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _testing ? null : _runConnectionTest,
                      child: _testing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(s.testConnection),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saveAdvanced,
                      child: Text(s.saveSettings),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _confirmClearAll,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(s.clearAllData),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.disclaimer,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
