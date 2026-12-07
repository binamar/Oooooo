class TorStatus {
  const TorStatus({required this.status, this.latencyMs, this.error});

  final String status;
  final int? latencyMs;
  final String? error;

  bool get isUp => status == 'up';

  factory TorStatus.fromJson(Map<String, dynamic> json) {
    return TorStatus(
      status: (json['status'] ?? 'down').toString(),
      latencyMs: json['latency_ms'] is int ? json['latency_ms'] as int : null,
      error: json['error']?.toString(),
    );
  }
}

class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.tor,
    required this.modelsAvailable,
    required this.engines,
  });

  final String status;
  final TorStatus tor;
  final int modelsAvailable;
  final List<String> engines;

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    return HealthStatus(
      status: (json['status'] ?? 'unknown').toString(),
      tor: TorStatus.fromJson(
        (json['tor'] as Map<String, dynamic>?) ?? const {},
      ),
      modelsAvailable: (json['models_available'] as num?)?.toInt() ?? 0,
      engines: (json['engines'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class ModelOption {
  const ModelOption({
    required this.id,
    required this.label,
    required this.provider,
  });

  final String id;
  final String label;
  final String provider;

  factory ModelOption.fromJson(Map<String, dynamic> json) {
    return ModelOption(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? json['id'] ?? '').toString(),
      provider: (json['provider'] ?? 'unknown').toString(),
    );
  }
}

class ModelsCatalog {
  const ModelsCatalog({required this.defaultModel, required this.models});

  final String defaultModel;
  final List<ModelOption> models;

  factory ModelsCatalog.fromJson(Map<String, dynamic> json) {
    return ModelsCatalog(
      defaultModel: (json['default_model'] ?? '').toString(),
      models: (json['models'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ModelOption.fromJson)
          .toList(),
    );
  }
}

class InvestigationSource {
  const InvestigationSource({required this.title, required this.link});

  final String title;
  final String link;

  factory InvestigationSource.fromJson(Map<String, dynamic> json) {
    return InvestigationSource(
      title: (json['title'] ?? 'Untitled').toString(),
      link: (json['link'] ?? '').toString(),
    );
  }
}

class InvestigationReport {
  const InvestigationReport({
    required this.id,
    required this.query,
    required this.refinedQuery,
    required this.model,
    required this.preset,
    required this.summary,
    required this.pivots,
    required this.sources,
    required this.timestamp,
  });

  final String id;
  final String query;
  final String refinedQuery;
  final String model;
  final String preset;
  final String summary;
  final List<String> pivots;
  final List<InvestigationSource> sources;
  final String timestamp;

  factory InvestigationReport.fromJson(Map<String, dynamic> json) {
    return InvestigationReport(
      id: (json['id'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      refinedQuery: (json['refined_query'] ?? '').toString(),
      model: (json['model'] ?? '').toString(),
      preset: (json['preset'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      pivots: (json['pivots'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      sources: (json['sources'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InvestigationSource.fromJson)
          .toList(),
      timestamp: (json['timestamp'] ?? '').toString(),
    );
  }
}

class InvestigationJob {
  const InvestigationJob({
    required this.id,
    required this.status,
    required this.stage,
    required this.stageLabel,
    required this.query,
    this.error,
    this.result,
  });

  final String id;
  final String status;
  final String stage;
  final String stageLabel;
  final String query;
  final String? error;
  final InvestigationReport? result;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  factory InvestigationJob.fromJson(Map<String, dynamic> json) {
    return InvestigationJob(
      id: (json['id'] ?? '').toString(),
      status: (json['status'] ?? 'queued').toString(),
      stage: (json['stage'] ?? 'queued').toString(),
      stageLabel: (json['stage_label'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      error: json['error']?.toString(),
      result: json['result'] is Map<String, dynamic>
          ? InvestigationReport.fromJson(json['result'] as Map<String, dynamic>)
          : null,
    );
  }
}

class InvestigationHistoryItem {
  const InvestigationHistoryItem({
    required this.id,
    required this.query,
    required this.model,
    required this.timestamp,
    required this.sourcesCount,
    required this.status,
  });

  final String id;
  final String query;
  final String model;
  final String timestamp;
  final int sourcesCount;
  final String status;

  DateTime? get parsedTimestamp => DateTime.tryParse(timestamp);

  factory InvestigationHistoryItem.fromJson(Map<String, dynamic> json) {
    return InvestigationHistoryItem(
      id: (json['id'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      model: (json['model'] ?? '').toString(),
      timestamp: (json['timestamp'] ?? '').toString(),
      sourcesCount: (json['sources_count'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'ok').toString(),
    );
  }
}

class FollowupTurn {
  const FollowupTurn({required this.role, required this.content});

  final String role;
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

class AppSettings {
  const AppSettings({
    this.serverUrl = '',
    this.apiToken = '',
    this.selectedModel = '',
    this.depth = 'standard',
    this.timeLimitSeconds = 300,
    this.autoDeleteDays = 0,
    this.selectedEngines = const [],
    this.themePreference = 'system',
    this.localePreference = 'system',
  });

  final String serverUrl;
  final String apiToken;
  final String selectedModel;
  final String depth;
  final int timeLimitSeconds;
  final int autoDeleteDays;
  final List<String> selectedEngines;
  final String themePreference;
  final String localePreference;

  bool get isConfigured => serverUrl.trim().isNotEmpty && apiToken.trim().isNotEmpty;

  AppSettings copyWith({
    String? serverUrl,
    String? apiToken,
    String? selectedModel,
    String? depth,
    int? timeLimitSeconds,
    int? autoDeleteDays,
    List<String>? selectedEngines,
    String? themePreference,
    String? localePreference,
  }) {
    return AppSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      apiToken: apiToken ?? this.apiToken,
      selectedModel: selectedModel ?? this.selectedModel,
      depth: depth ?? this.depth,
      timeLimitSeconds: timeLimitSeconds ?? this.timeLimitSeconds,
      autoDeleteDays: autoDeleteDays ?? this.autoDeleteDays,
      selectedEngines: selectedEngines ?? this.selectedEngines,
      themePreference: themePreference ?? this.themePreference,
      localePreference: localePreference ?? this.localePreference,
    );
  }
}
