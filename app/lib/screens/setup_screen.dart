import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/robin_models.dart';
import '../services/robin_api.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    required this.initialSettings,
    required this.api,
    required this.onCompleted,
  });

  final AppSettings initialSettings;
  final RobinApiClient api;
  final Future<void> Function(AppSettings settings) onCompleted;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;

  bool _obscureToken = true;
  bool _testing = false;
  bool _saving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialSettings.serverUrl);
    _tokenController = TextEditingController(text: widget.initialSettings.apiToken);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  String _mapApiError(AppStrings s, RobinApiException e) {
    switch (e.kind) {
      case RobinErrorKind.offline:
        return s.errOffline;
      case RobinErrorKind.torDown:
        return s.errTorDown;
      case RobinErrorKind.unauthorized:
        return s.errUnauthorized;
      case RobinErrorKind.rateLimited:
        return s.errRateLimited;
      default:
        return e.message;
    }
  }

  Future<void> _testConnection() async {
    final s = AppStrings.of(context);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _testing = true;
      _statusMessage = null;
    });

    try {
      final health = await widget.api.checkHealth(
        _urlController.text.trim(),
        _tokenController.text.trim(),
      );
      if (!mounted) return;
      final torLabel = s.torStatusText(health.tor.status, health.tor.latencyMs);
      setState(() {
        _statusIsError = !health.tor.isUp;
        _statusMessage = '${s.connectionSuccess} • $torLabel';
      });
    } on RobinApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = _mapApiError(s, e);
      });
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final updated = widget.initialSettings.copyWith(
        serverUrl: _urlController.text.trim().replaceAll(RegExp(r'/+$'), ''),
        apiToken: _tokenController.text.trim(),
      );
      await widget.onCompleted(updated);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.setupTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.setupSubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _urlController,
                      keyboardType: TextInputType.url,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: s.serverUrlLabel,
                        hintText: s.serverUrlHint,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.dns_outlined),
                      ),
                      validator: (value) {
                        final v = (value ?? '').trim();
                        final uri = Uri.tryParse(v);
                        if (uri == null ||
                            (uri.scheme != 'http' && uri.scheme != 'https') ||
                            uri.host.isEmpty) {
                          return s.invalidUrlError;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _tokenController,
                      obscureText: _obscureToken,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: s.apiTokenLabel,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.key_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureToken ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setState(() => _obscureToken = !_obscureToken),
                        ),
                      ),
                      validator: (value) {
                        if ((value ?? '').trim().isEmpty) {
                          return s.emptyTokenError;
                        }
                        return null;
                      },
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _statusIsError
                              ? theme.colorScheme.errorContainer
                              : theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: TextStyle(
                            color: _statusIsError
                                ? theme.colorScheme.onErrorContainer
                                : theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _testing || _saving ? null : _testConnection,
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
                            onPressed: _testing || _saving ? null : _save,
                            child: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(s.saveAndContinue),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      s.disclaimer,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
