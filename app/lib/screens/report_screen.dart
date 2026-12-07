import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../l10n/app_strings.dart';
import '../models/robin_models.dart';
import '../services/robin_api.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.report,
    required this.settings,
    required this.api,
    required this.onPivotInvestigate,
  });

  final InvestigationReport report;
  final AppSettings settings;
  final RobinApiClient api;
  final void Function(String query) onPivotInvestigate;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _shareChannel = MethodChannel('com.robin.osint/share');

  final _followupController = TextEditingController();
  final _scrollController = ScrollController();
  final List<FollowupTurn> _chatHistory = [];

  late List<String> _pivots;
  bool _sendingFollowup = false;
  String? _followupError;

  @override
  void initState() {
    super.initState();
    _pivots = List<String>.from(widget.report.pivots);
    if (_pivots.isEmpty && widget.report.id.isNotEmpty) {
      _loadPivots();
    }
  }

  @override
  void dispose() {
    _followupController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPivots() async {
    try {
      final loaded = await widget.api.fetchPivots(widget.settings, widget.report.id);
      if (mounted && loaded.isNotEmpty) {
        setState(() => _pivots = loaded);
      }
    } catch (_) {
      // Pivots are optional suggestions.
    }
  }

  String _fullShareText(AppStrings s) {
    final buffer = StringBuffer()
      ..writeln('# ${widget.report.query}')
      ..writeln()
      ..writeln(widget.report.summary)
      ..writeln()
      ..writeln(s.disclaimer);
    return buffer.toString().trim();
  }

  Future<void> _copyReport(AppStrings s) async {
    await Clipboard.setData(ClipboardData(text: _fullShareText(s)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.copiedSnackbar)),
    );
  }

  Future<void> _shareReport(AppStrings s) async {
    try {
      await _shareChannel.invokeMethod('shareText', {
        'subject': widget.report.query,
        'text': _fullShareText(s),
      });
    } on PlatformException {
      await _copyReport(s);
    }
  }

  Future<void> _sendFollowup() async {
    final question = _followupController.text.trim();
    if (question.isEmpty || _sendingFollowup) return;

    final s = AppStrings.of(context);
    setState(() {
      _sendingFollowup = true;
      _followupError = null;
      _chatHistory.add(FollowupTurn(role: 'user', content: question));
      _followupController.clear();
    });

    try {
      final prior = _chatHistory.sublist(0, _chatHistory.length - 1);
      final answer = await widget.api.askFollowup(
        settings: widget.settings,
        id: widget.report.id,
        question: question,
        history: prior,
      );
      if (!mounted) return;
      setState(() {
        _chatHistory.add(FollowupTurn(role: 'assistant', content: answer));
      });
      await Future.delayed(const Duration(milliseconds: 80));
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } on RobinApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _followupError = e.kind == RobinErrorKind.offline
            ? s.errOffline
            : e.kind == RobinErrorKind.unauthorized
                ? s.errUnauthorized
                : e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _sendingFollowup = false);
      }
    }
  }

  List<String> _splitSections(String markdown) {
    final trimmed = markdown.trim();
    if (trimmed.isEmpty) return const [];
    final sections = trimmed.split(RegExp(r'\n(?=##\s+)'));
    return sections.where((sec) => sec.trim().isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final sections = _splitSections(widget.report.summary);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.reportTitle),
        actions: [
          IconButton(
            tooltip: s.copyReport,
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => _copyReport(s),
          ),
          IconButton(
            tooltip: s.shareReport,
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _shareReport(s),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.report.query,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.report.refinedQuery.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${s.refinedQueryLabel}: ${widget.report.refinedQuery}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (widget.report.model.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${s.modelLabel}: ${widget.report.model}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (sections.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(s.noReportContent),
              )
            else
              ...sections.map(
                (section) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: MarkdownBody(
                      data: section,
                      selectable: true,
                    ),
                  ),
                ),
              ),
            if (_pivots.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                s.suggestedPivots,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _pivots
                    .map(
                      (pivot) => ActionChip(
                        avatar: const Icon(Icons.subdirectory_arrow_right, size: 18),
                        label: Text(pivot),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onPivotInvestigate(pivot);
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
            if (widget.report.sources.isNotEmpty) ...[
              const SizedBox(height: 16),
              ExpansionTile(
                title: Text(
                  '${s.sourcesTitle} (${widget.report.sources.length})',
                  style: theme.textTheme.titleMedium,
                ),
                children: widget.report.sources
                    .map(
                      (src) => ListTile(
                        dense: true,
                        title: Text(src.title),
                        subtitle: Text(
                          src.link,
                          textDirection: TextDirection.ltr,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: src.link));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.copiedSnackbar)),
                            );
                          },
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            Text(
              s.followupTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ..._chatHistory.map(
              (turn) {
                final isUser = turn.role == 'user';
                return Align(
                  alignment: isUser
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 460),
                    decoration: BoxDecoration(
                      color: isUser
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: isUser
                        ? Text(
                            turn.content,
                            style: TextStyle(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          )
                        : MarkdownBody(
                            data: turn.content,
                            selectable: true,
                          ),
                  ),
                );
              },
            ),
            if (_followupError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  _followupError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _followupController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendFollowup(),
                    decoration: InputDecoration(
                      hintText: s.followupHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: s.sendButton,
                  onPressed: _sendingFollowup ? null : _sendFollowup,
                  icon: _sendingFollowup
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                ),
              ],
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
        ),
      ),
    );
  }
}
