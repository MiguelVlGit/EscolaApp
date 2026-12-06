import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';

class ApiClient {
  final http.Client _http;

  /// Bearer token sent on every request while the user is logged in.
  String? token;

  /// Called when an authenticated request comes back with 401.
  void Function()? onSessionExpired;

  ApiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  /// Raw POST for callers that interpret the status code themselves (login).
  Future<http.Response> post(String path, {Map<String, dynamic>? body}) {
    return _send('POST', path, body: body);
  }

  Future<dynamic> getJson(String path, {Map<String, String>? query}) async {
    return _decode(await _send('GET', path, query: query));
  }

  Future<dynamic> postJson(String path, Map<String, dynamic> body) async {
    return _decode(await _send('POST', path, body: body));
  }

  Future<dynamic> putJson(String path, Map<String, dynamic> body) async {
    return _decode(await _send('PUT', path, body: body));
  }

  Future<void> delete(String path) async {
    _decode(await _send('DELETE', path));
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    try {
      final streamed = await _http
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(
        'O servidor demorou para responder. Tente novamente.',
      );
    } catch (_) {
      throw const ApiException(
        'Não foi possível conectar ao servidor. Verifique sua conexão.',
      );
    }
  }

  dynamic _decode(http.Response response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      // FastAPI sends JSON without a charset, and the http package would fall
      // back to latin1 and garble accented names.
      final text = utf8.decode(response.bodyBytes);
      return text.isEmpty ? null : jsonDecode(text);
    }
    if (status == 401) {
      onSessionExpired?.call();
      throw const SessionExpiredException();
    }
    throw ApiException(switch (status) {
      404 => 'Este registro não existe mais. Atualize a tela.',
      400 || 422 => 'Verifique os dados informados e tente novamente.',
      409 => 'Este registro está em uso e não pode ser alterado.',
      _ => 'Erro no servidor (código $status). Tente novamente.',
    });
  }
}
