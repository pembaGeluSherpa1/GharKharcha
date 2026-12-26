import 'package:http/http.dart' as http;

import '../models/household_models.dart';
import 'api_client.dart';

export 'api_client.dart' show ApiException;

class HouseholdApiException extends ApiException {
  HouseholdApiException(super.message, super.statusCode);
}

class HouseholdApiService {
  final ApiClient api;
  final http.Client httpClient;
  final String? baseUrlOverride;
  final Future<String?> Function()? tokenProvider;

  HouseholdApiService({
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

  Future<List<Household>> list() async {
    final res = await _send(method: 'GET', path: '/households');
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(Household.fromJson).toList();
    }
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<Household> create(String name) async {
    final res = await _send(
      method: 'POST',
      path: '/households',
      body: {'name': name},
    );
    if (res.statusCode == 201) return Household.fromJson(ApiClient.decodeMap(res));
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<List<HouseholdMember>> members(String householdId) async {
    final res = await _send(
      method: 'GET',
      path: '/households/$householdId/members',
    );
    if (res.statusCode == 200) {
      return ApiClient.decodeList(res).map(HouseholdMember.fromJson).toList();
    }
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<HouseholdMember> addMember(
      String householdId, String userId, String role) async {
    final res = await _send(
      method: 'POST',
      path: '/households/$householdId/members',
      body: {'user_id': userId, 'member_role': role},
    );
    if (res.statusCode == 201) {
      return HouseholdMember.fromJson(ApiClient.decodeMap(res));
    }
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<HouseholdMember> updateMemberRole(
      String householdId, String userId, String role) async {
    final res = await _send(
      method: 'PATCH',
      path: '/households/$householdId/members/$userId',
      body: {'member_role': role},
    );
    if (res.statusCode == 200) {
      return HouseholdMember.fromJson(ApiClient.decodeMap(res));
    }
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<void> removeMember(String householdId, String userId) async {
    final res = await _send(
      method: 'DELETE',
      path: '/households/$householdId/members/$userId',
    );
    if (res.statusCode == 204) return;
    throw HouseholdApiException(
        _messageFor(res.statusCode, res.body), res.statusCode);
  }

  static String _messageFor(int status, String body) {
    switch (status) {
      case 401:
        return 'Session expired. Please sign in again.';
      case 403:
        return 'Only household admins can do that.';
      case 404:
        return 'Household not found or you are not a member.';
      case 409:
        return 'That person is already a member of this household.';
      case 422:
        final validation = ApiClient.validationMessage(status, body);
        return validation.isEmpty
            ? 'Please review the highlighted fields.'
            : validation;
      default:
        return 'Something went wrong (code $status). Please try again.';
    }
  }
}
