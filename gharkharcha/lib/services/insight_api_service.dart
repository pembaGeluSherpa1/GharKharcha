import 'package:http/http.dart' as http;

import '../models/insight_models.dart';
import 'api_client.dart';

export 'api_client.dart' show ApiException;

class InsightApiException extends ApiException {
  InsightApiException(super.message, super.statusCode);
}

class InsightApiService {
  final ApiClient api;
  final http.Client httpClient;
  final String? baseUrlOverride;
  final Future<String?> Function()? tokenProvider;

  InsightApiService({
    ApiClient? apiClient,
    String? baseUrl,
    http.Client? client,
    this.tokenProvider,
  })  : api = apiClient ?? ApiClient.instance,
        httpClient = client ?? http.Client(),
        baseUrlOverride = baseUrl;

  Future<String?> _token() async =>
      (await tokenProvider?.call()) ?? await api.currentToken();

  Future<http.Response> _send({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    return api.send(
      method: method,
      path: path,
      body: body,
      authenticated: true,
      explicitToken: token,
      baseUrlOverride: baseUrlOverride,
      client: httpClient,
    );
  }

  Future<ForecastSummary> forecastPersonal(ForecastPeriod period) async {
    final res = await _send(
      method: 'POST',
      path: '/insights/forecast/personal',
      body: {'period_start': period.startIso, 'period_end': period.endIso},
    );
    if (res.statusCode == 201) {
      return ForecastSummary.fromJson(ApiClient.decodeMap(res));
    }
    throw InsightApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<List<Insight>> listPersonal() async {
    final res = await _send(method: 'GET', path: '/insights/personal');
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Insight.fromJson).toList();
    }
    throw InsightApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<ForecastSummary> forecastShared(
      String householdId, ForecastPeriod period) async {
    final res = await _send(
      method: 'POST',
      path: '/households/$householdId/insights/forecast',
      body: {'period_start': period.startIso, 'period_end': period.endIso},
    );
    if (res.statusCode == 201) {
      return ForecastSummary.fromJson(ApiClient.decodeMap(res));
    }
    throw InsightApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<List<Insight>> listShared(String householdId) async {
    final res = await _send(
      method: 'GET',
      path: '/households/$householdId/insights',
    );
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Insight.fromJson).toList();
    }
    throw InsightApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  static String _messageFor(int status, String body) {
    switch (status) {
      case 401:
        return 'Session expired. Please sign in again.';
      case 404:
        return 'Insights not found or you are not a member of this household.';
      case 422:
        final validation = ApiClient.validationMessage(status, body);
        return validation.isEmpty
            ? 'The selected period is invalid. Choose an end date after the start date.'
            : validation;
      default:
        return 'Something went wrong (code $status). Please try again.';
    }
  }
}
