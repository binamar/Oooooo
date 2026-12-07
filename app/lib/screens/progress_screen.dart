import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/robin_models.dart';
import '../services/robin_api.dart';
import 'report_screen.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.query,
    required this.settings,
    required this.api,
    required this.onPivotInvestigate,
    required this.onOpenSettings,
  });

  final String query;
  final AppSettings settings;
  final RobinApiClient api;
  final void Function(String query) onPivotInvestigate;
  final VoidCallback onOpenSettings;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  static const _stageOrder = [
    'queued',
    'load_llm',
    'refine',
    'search',
    'filter',
    'scrape',
    'summarize',
    'pivots',
    'save',
  ];

  Timer? _pollTimer;
  String _currentStage = 'queued';
  String? _jobId;
  String? _errorText;
  bool _torDownError = false;
  bool _starting = true;

  @override
  void initState() {
    super.initState();
    _startAndPoll();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _startAndPoll() async {
    _pollTimer?.cancel();
    setState(() {
      _starting = true;
      _errorText = null;
      _torDownError = false;
      _currentStage = 'queued';
    });

    try {
      final health = await widget.api.checkHealth(
        widget.settings.serverUrl,
        widget.settings.apiToken,
      );
      if (!health.tor.isUp) {
        if (!mounted) return;
        setState(() {
          _starting = false;
          _torDownError = true;
          _errorText = health.tor.error ?? AppStrings.of(context).errTorDown;
        });
        return;
      }

      final job = await widget.api.startInvestigation(
        settings: widget.settings,
        query: widget.query,
      );
      if (!mounted) return;
      _jobId = job.id;
      setState(() {
        _starting = false;
        _currentStage = job.stage;
      });
      _pollTimer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => _pollOnce(),
      );
    } on RobinApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _torDownError = e.kind == RobinErrorKind.torDown;
        _errorText = _friendlyError(AppStrings.of(context), e);
      });
    }
  }

  Future<void> _pollOnce() async {
    final jobId = _jobId;
    if (jobId == null || !mounted) return;

    try {
      final job = await widget.api.getInvestigation(widget.settings, jobId);
      if (!mounted) return;

      if (job.isCompleted && job.result != null) {
        _pollTimer?.cancel();
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ReportScreen(
              report: job.result!,
              settings: widget.settings,
              api: widget.api,
              onPivotInvestigate: widget.onPivotInvestigate,
            ),
          ),
        );
        return;
      }

      if (job.isFailed) {
        _pollTimer?.cancel();
        final err = job.error ?? AppStrings.of(context).errGeneric;
        setState(() {
          _errorText = err;
          _torDownError = err.toLowerCase().contains('tor');
        });
        return;
      }

      setState(() => _currentStage = job.stage);
    } on RobinApiException catch (e) {
      if (!mounted) return;
      _pollTimer?.cancel();
      setState(() {
        _torDownError = e.kind == RobinErrorKind.torDown;
        _errorText = _friendlyError(AppStrings.of(context), e);
      });
    }
  }

  String _friendlyError(AppStrings s, RobinApiException e) {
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

  double get _progressValue {
    final idx = _stageOrder.indexOf(_currentStage);
    if (idx < 0) return 0.15;
    return (idx + 1) / _stageOrder.length;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.progressTitle),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _errorText != null
                  ? _buildErrorView(s, theme)
                  : _buildProgressView(s, theme),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgressView(AppStrings s, ThemeData theme) {
    final currentIndex = _stageOrder.indexOf(_currentStage);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.query,
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        LinearProgressIndicator(
          value: _starting ? null : _progressValue,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 16),
        Text(
          s.stageLabel(_currentStage),
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          s.pollingNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        ..._stageOrder.skip(1).map((stage) {
          final idx = _stageOrder.indexOf(stage);
          final done = currentIndex > idx;
          final active = currentIndex == idx;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  done
                      ? Icons.check_circle
                      : active
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                  size: 18,
                  color: done || active
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.stageLabel(stage),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      color: done || active
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildErrorView(AppStrings s, ThemeData theme) {
    return Card(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              _torDownError ? Icons.vpn_lock_outlined : Icons.cloud_off_outlined,
              size: 40,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(height: 12),
            Text(
              _errorText ?? s.errGeneric,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onOpenSettings();
                    },
                    child: Text(s.openSettings),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _startAndPoll,
                    child: Text(s.retryButton),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
