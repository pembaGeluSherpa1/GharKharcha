import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/auth_models.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthApiService api;
  final FlutterSecureStorage storage;

  AuthTokens? _tokens;
  UserProfile? _profile;
  bool _loading = false;
  String? _error;

  AuthProvider({AuthApiService? api, FlutterSecureStorage? storage})
      : api = api ?? AuthApiService(),
        storage = storage ?? const FlutterSecureStorage();

  bool get isAuthenticated => _tokens != null;
  bool get isLoading => _loading;
  String? get error => _error;
  String? get accessToken => _tokens?.accessToken;
  UserProfile? get profile => _profile;

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<void> restoreSession() async {
    try {
      final token = await storage.read(key: 'access_token');
      final refresh = await storage.read(key: 'refresh_token');
      if (token == null || token.isEmpty) return;
      _tokens = AuthTokens(accessToken: token, refreshToken: refresh ?? '');
      ApiClient.instance.setToken(token);
      try {
        _profile = await api.me(token);
      } catch (_) {
        await _clearStored();
        _tokens = null;
        ApiClient.instance.clearToken();
      }
    } catch (_) {
      _tokens = null;
      ApiClient.instance.clearToken();
    }
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    return _run(() async {
      final tokens = await api.login(LoginRequest(email: email, password: password));
      await _persist(tokens);
      _tokens = tokens;
      ApiClient.instance.setToken(tokens.accessToken);
      _profile = await api.me(tokens.accessToken);
    });
  }

  Future<bool> register(RegisterRequest request) async {
    return _run(() async {
      final profile = await api.register(request);
      final tokens = await api.login(
        LoginRequest(email: request.email, password: request.password),
      );
      await _persist(tokens);
      _tokens = tokens;
      ApiClient.instance.setToken(tokens.accessToken);
      _profile = profile;
    });
  }

  Future<void> logout() async {
    await _clearStored();
    _tokens = null;
    _profile = null;
    ApiClient.instance.clearToken();
    notifyListeners();
  }

  Future<bool> _run(Future<void> Function() action) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } catch (_) {
      _error = 'Unexpected error. Please try again.';
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _persist(AuthTokens tokens) async {
    await storage.write(key: 'access_token', value: tokens.accessToken);
    await storage.write(key: 'refresh_token', value: tokens.refreshToken);
  }

  Future<void> _clearStored() async {
    try {
      await storage.delete(key: 'access_token');
      await storage.delete(key: 'refresh_token');
    } catch (_) {}
  }
}
