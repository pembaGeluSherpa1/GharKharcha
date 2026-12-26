import 'package:http/http.dart' as http;

import '../models/auth_models.dart';
import 'api_client.dart';

export 'api_client.dart' show ApiException;

class AuthApiService {
  final ApiClient api;
  final http.Client _client;
  final String? _baseUrlOverride;

  AuthApiService({
    ApiClient? apiClient,
    String? baseUrl,
    http.Client? client,
  })  : api = apiClient ?? ApiClient.instance,
        _client = client ?? http.Client(),
        _baseUrlOverride = baseUrl;

  Future<UserProfile> register(RegisterRequest request) async {
    final res = await api.send(
      method: 'POST',
      path: '/auth/register',
      body: request.toJson(),
      client: _client,
      baseUrlOverride: _baseUrlOverride,
    );
    if (res.statusCode == 201) {
      return UserProfile.fromJson(ApiClient.decodeMap(res));
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<AuthTokens> login(LoginRequest request) async {
    final res = await api.send(
      method: 'POST',
      path: '/auth/login',
      body: request.toJson(),
      client: _client,
      baseUrlOverride: _baseUrlOverride,
    );
    if (res.statusCode == 200) {
      return AuthTokens.fromJson(ApiClient.decodeMap(res));
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  Future<UserProfile> me(String accessToken) async {
    final res = await api.send(
      method: 'GET',
      path: '/auth/me',
      authenticated: true,
      explicitToken: accessToken,
      client: _client,
      baseUrlOverride: _baseUrlOverride,
    );
    if (res.statusCode == 200) {
      return UserProfile.fromJson(ApiClient.decodeMap(res));
    }
    throw ApiException(_messageFor(res.statusCode, res.body), res.statusCode);
  }

  static String _messageFor(int status, String body) {
    switch (status) {
      case 401:
        return 'Invalid email or password.';
      case 409:
        return 'That email is already registered. Try logging in instead.';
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
