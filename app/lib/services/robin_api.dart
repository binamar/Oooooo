import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/robin_models.dart';

enum RobinErrorKind {
  offline,
  torDown,
  unauthorized,
  rateLimited,
  badRequest,
  serverError,
}

class RobinApiException implements Exception {
  const RobinApiException(this.kind, this.message);

  final RobinErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

class RobinApiClient {
  RobinApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri _uri(String baseUrl, String path) {
    final normalized = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$normalized$path');
  }

  Map<String, String> _headers(String token, {bool jsonBody = false}) {
    return {
      'Authorization': 'Bearer ${token.trim()}',
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
    };
  }

  Future<dynamic> _send(Future<http.Response> Function() requestFn) async {
    try {
      final response = await requestFn().timeout(const Duration(seconds: 45));
      final bodyText = utf8.decode(response.bodyBytes);
      dynamic decoded;
      if (bodyText.isNotEmpty) {
        try {
          decoded = jsonDecode(bodyText);
        } catch (_) {
          decoded = {'detail': bodyText};
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      final detail = decoded is Map && decoded['detail'] != null
          ? decoded['detail'].toString()
          : 'HTTP ${response.statusCode}';

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw RobinApiException(RobinErrorKind.unauthorized, detail);
      }
      if (response.statusCode == 429) {
        throw RobinApiException(RobinErrorKind.rateLimited, detail);
      }
      if (response.statusCode == 400 || response.statusCode == 404) {
        throw RobinApiException(RobinErrorKind.badRequest, detail);
      }
      if (response.statusCode == 503 && detail.toLowerCase().contains('tor')) {
        throw RobinApiException(RobinErrorKind.torDown, detail);
      }
      throw RobinApiException(RobinErrorKind.serverError, detail);
    } on RobinApiException {
      rethrow;
    } on SocketException catch (e) {
      throw RobinApiException(RobinErrorKind.offline, e.message);
    } on TimeoutException {
      throw const RobinApiException(RobinErrorKind.offline, 'Connection timed out.');
    } on http.ClientException catch (e) {
      throw RobinApiException(RobinErrorKind.offline, e.message);
    } on FormatException catch (e) {
      throw RobinApiException(RobinErrorKind.badRequest, e.message);
    }
  }

  Future<HealthStatus> checkHealth(String serverUrl, String apiToken) async {
    final json = await _send(
      () => _client.get(
        _uri(serverUrl, '/health'),
        headers: _headers(apiToken),
      ),
    );
    return HealthStatus.fromJson(json as Map<String, dynamic>);
  }

  Future<ModelsCatalog> fetchModels(String serverUrl, String apiToken) async {
    final json = await _send(
      () => _client.get(
        _uri(serverUrl, '/models'),
        headers: _headers(apiToken),
      ),
    );
    return ModelsCatalog.fromJson(json as Map<String, dynamic>);
  }

  Future<InvestigationJob> startInvestigation({
    required AppSettings settings,
    required String query,
  }) async {
    final payload = <String, dynamic>{
      'query': query,
      'depth': settings.depth,
      'time_limit_seconds': settings.timeLimitSeconds,
      if (settings.selectedModel.isNotEmpty) 'model': settings.selectedModel,
      if (settings.selectedEngines.isNotEmpty) 'engines': settings.selectedEngines,
    };
    final json = await _send(
      () => _client.post(
        _uri(settings.serverUrl, '/investigations'),
        headers: _headers(settings.apiToken, jsonBody: true),
        body: jsonEncode(payload),
      ),
    );
    return InvestigationJob.fromJson(json as Map<String, dynamic>);
  }

  Future<InvestigationJob> getInvestigation(
    AppSettings settings,
    String id,
  ) async {
    final json = await _send(
      () => _client.get(
        _uri(settings.serverUrl, '/investigations/${Uri.encodeComponent(id)}'),
        headers: _headers(settings.apiToken),
      ),
    );
    return InvestigationJob.fromJson(json as Map<String, dynamic>);
  }

  Future<List<InvestigationHistoryItem>> listInvestigations(
    AppSettings settings,
  ) async {
    final json = await _send(
      () => _client.get(
        _uri(settings.serverUrl, '/investigations'),
        headers: _headers(settings.apiToken),
      ),
    );
    final rawList = (json as Map<String, dynamic>)['investigations'] as List<dynamic>? ?? const [];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(InvestigationHistoryItem.fromJson)
        .toList();
  }

  Future<void> deleteInvestigation(AppSettings settings, String id) async {
    await _send(
      () => _client.delete(
        _uri(settings.serverUrl, '/investigations/${Uri.encodeComponent(id)}'),
        headers: _headers(settings.apiToken),
      ),
    );
  }

  Future<List<String>> fetchPivots(AppSettings settings, String id) async {
    final json = await _send(
      () => _client.get(
        _uri(settings.serverUrl, '/pivots/${Uri.encodeComponent(id)}'),
        headers: _headers(settings.apiToken),
      ),
    );
    final rawPivots = (json as Map<String, dynamic>)['pivots'] as List<dynamic>? ?? const [];
    return rawPivots.map((e) => e.toString()).toList();
  }

  Future<String> askFollowup({
    required AppSettings settings,
    required String id,
    required String question,
    required List<FollowupTurn> history,
  }) async {
    final payload = <String, dynamic>{
      'question': question,
      'history': history.map((t) => t.toJson()).toList(),
      if (settings.selectedModel.isNotEmpty) 'model': settings.selectedModel,
    };
    final json = await _send(
      () => _client.post(
        _uri(settings.serverUrl, '/investigations/${Uri.encodeComponent(id)}/followup'),
        headers: _headers(settings.apiToken, jsonBody: true),
        body: jsonEncode(payload),
      ),
    );
    return ((json as Map<String, dynamic>)['answer'] ?? '').toString();
  }
}
