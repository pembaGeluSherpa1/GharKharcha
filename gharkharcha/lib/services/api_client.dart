import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int statusCode;

  ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();

  static const String envKey = 'API_BASE_URL';
  static const String compileTimeEnvKey = 'API_BASE_URL';
  static const String fallbackBaseUrl = 'http://10.0.2.2:8000';
  static const Duration requestTimeout = Duration(seconds: 20);

  static final ApiClient instance = ApiClient._();

  String? _baseUrlOverride;
  String? _token;
  Future<String?> Function()? _tokenProvider;

  void configure({
    String? baseUrl,
    Future<String?> Function()? tokenProvider,
  }) {
    _baseUrlOverride = baseUrl;
    _tokenProvider = tokenProvider;
  }

  void setToken(String? token) => _token = token;

  void clearToken() => _token = null;

  Future<String?> currentToken() async {
    if (_token != null && _token!.isNotEmpty) return _token;
    final provided = await _tokenProvider?.call();
    if (provided != null && provided.isNotEmpty) return provided;
    return _token;
  }

  String get baseUrl {
    final candidates = [
      _baseUrlOverride,
      dotenv.maybeGet(envKey),
      const String.fromEnvironment(compileTimeEnvKey),
    ];
    for (final candidate in candidates) {
      if (candidate != null && candidate.trim().isNotEmpty) {
        return candidate.trim().replaceAll(RegExp(r'/+$'), '');
      }
    }
    return fallbackBaseUrl;
  }

  Uri uri(
    String path, {
    Map<String, String>? query,
  }) =>
      Uri.parse('$baseUrl$path').replace(
        queryParameters: (query == null || query.isEmpty) ? null : query,
      );

  Future<Map<String, String>> headers({
    bool authenticated = false,
    String? explicitToken,
  }) async {
    final map = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (!authenticated) return map;
    final token = explicitToken ?? await currentToken();
    if (token != null && token.isNotEmpty) {
      map['Authorization'] = 'Bearer $token';
    }
    return map;
  }

  Future<http.Response> send({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool authenticated = false,
    String? explicitToken,
    String? baseUrlOverride,
    http.Client? client,
  }) async {
    final effectiveBase = (baseUrlOverride ?? baseUrl)
        .replaceAll(RegExp(r'/+$'), '');
    final target = Uri.parse('$effectiveBase$path').replace(
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
    final headerMap = await headers(
      authenticated: authenticated,
      explicitToken: explicitToken,
    );

    try {
      final request = http.Request(method, target)..headers.addAll(headerMap);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await (client ?? http.Client())
          .send(request)
          .timeout(requestTimeout);
      return await http.Response.fromStream(streamed);
    } on SocketException {
      throw ApiException(
        'Cannot reach the GharKharcha server. Check your connection.',
        0,
      );
    } on TimeoutException {
      throw ApiException(
        'The server took too long to respond. Try again.',
        0,
      );
    }
  }

  static Map<String, dynamic> decodeMap(http.Response res) =>
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;

  static List<Map<String, dynamic>> decodeList(http.Response res) =>
      (jsonDecode(utf8.decode(res.bodyBytes)) as List)
          .map((e) => e as Map<String, dynamic>)
          .toList();

  static String validationMessage(int status, String body) {
    if (status != 422) return '';
    Map<String, dynamic>? decoded;
    try {
      decoded = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      decoded = null;
    }
    final details = decoded?['detail'];
    if (details is List) {
      final parts = details
          .map<String>((d) => (d as Map<String, dynamic>)['msg'] as String? ?? '')
          .where((m) => m.isNotEmpty)
          .toList();
      if (parts.isNotEmpty) return parts.join('\n');
    }
    if (details is String && details.isNotEmpty) return details;
    return '';
  }
}
