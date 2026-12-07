import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/robin_models.dart';
import '../services/robin_api.dart';
import 'report_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.settings,
    required this.api,
    required this.onPivotInvestigate,
  });

  final AppSettings settings;
  final RobinApiClient api;
  final void Function(String query) onPivotInvestigate;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<InvestigationHistoryItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      var list = await widget.api.listInvestigations(widget.settings);
      final maxDays = widget.settings.autoDeleteDays;
      if (maxDays > 0) {
        final cutoff = DateTime.now().subtract(Duration(days: maxDays));
        final kept = <InvestigationHistoryItem>[];
        for (final item in list) {
          final ts = item.parsedTimestamp;
          if (ts != null && ts.isBefore(cutoff)) {
            try {
              await widget.api.deleteInvestigation(widget.settings, item.id);
              continue;
            } catch (_) {
              kept.add(item);
            }
          } else {
            kept.add(item);
          }
        }
        list = kept;
      }
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on RobinApiException catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _loading = false;
        _error = e.kind == RobinErrorKind.offline
            ? s.errOffline
            : e.kind == RobinErrorKind.unauthorized
                ? s.errUnauthorized
                : e.message;
      });
    }
  }

  Future<void> _openItem(InvestigationHistoryItem item) async {
    try {
      final job = await widget.api.getInvestigation(widget.settings, item.id);
      if (!mounted || job.result == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportScreen(
            report: job.result!,
            settings: widget.settings,
            api: widget.api,
            onPivotInvestigate: widget.onPivotInvestigate,
          ),
        ),
      );
      _loadHistory();
    } on RobinApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  Future<void> _deleteItem(InvestigationHistoryItem item) async {
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteConfirmTitle),
        content: Text(s.deleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.deleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await widget.api.deleteInvestigation(widget.settings, item.id);
    if (mounted) {
      _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _loadHistory, child: Text(s.retryButton)),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                s.historyEmpty,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final item = _items[index];
          return Card(
            child: ListTile(
              title: Text(
                item.query,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${item.timestamp.split('T').first} • ${s.sourcesCount(item.sourcesCount)}'
                '${item.model.isNotEmpty ? ' • ${item.model}' : ''}',
              ),
              onTap: () => _openItem(item),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteItem(item),
              ),
            ),
          );
        },
      ),
    );
  }
}
