import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../models/user.dart';

/// Holds the logged-in user. The session lives in memory only, so reopening
/// the app asks for the login again.
class AuthService extends ChangeNotifier {
  final ApiClient _client;
  final AuthApi _authApi;

  User? _user;
  bool _sessionExpired = false;

  AuthService(this._client) : _authApi = AuthApi(apiClient: _client) {
    _client.onSessionExpired = _handleSessionExpired;
  }

  User? get user => _user;

  /// True when the user was logged out because the token stopped being valid.
  bool get sessionExpired => _sessionExpired;

  Future<void> login({
    required String registration,
    required String password,
  }) async {
    final response = await _authApi.login(
      registration: registration,
      password: password,
    );

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ApiException('Matrícula ou senha inválidos.');
    }
    if (response.statusCode == 422) {
      throw const ApiException(
        'Verifique os dados informados e tente novamente.',
      );
    }
    if (response.statusCode != 200) {
      throw ApiException(
        'Erro ao entrar (código ${response.statusCode}). Tente novamente.',
      );
    }

    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final user = User.fromJson(data['user'] as Map<String, dynamic>);

    // The login route accepts inactive users, but every other route rejects
    // their token, which would look like an instantly expired session.
    if (!user.status) {
      throw const ApiException(
        'Sua conta está inativa. Procure a coordenação.',
      );
    }

    _client.token = data['access_token'] as String;
    _user = user;
    _sessionExpired = false;
    notifyListeners();
  }

  void logout() {
    _client.token = null;
    _user = null;
    _sessionExpired = false;
    notifyListeners();
  }

  void _handleSessionExpired() {
    if (_user == null) return;
    _client.token = null;
    _user = null;
    _sessionExpired = true;
    notifyListeners();
  }
}
