import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Error con un mensaje ya listo para mostrar al usuario.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, {this.statusCode});

  /// La sesión ya no vale (token caducado o inválido).
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

class ApiClient {
  // Emulador Android: http://10.0.2.2:3000
  // Móvil físico: http://IP-DE-TU-PC:3000
  // Escritorio, iOS simulator y web: http://localhost:3000
  static const baseUrl = 'http://localhost:3000';

  String? _token;

  bool get hasToken => _token != null;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // region Autenticación

  /// POST /auth/login. Guarda el token y devuelve la respuesta.
  Future<Map<String, dynamic>> login(String username, String password) async {
    final res = await _send(
          () => http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: _headers,
        body: jsonEncode({'username': username, 'password': password}),
      ),
    );

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      _token = data['token'] as String?;
      return data;
    }
    if (res.statusCode == 401) {
      throw ApiException(
        'Revisa tu usuario y tu contraseña e inténtalo otra vez.',
        statusCode: 401,
      );
    }
    throw _genericError(res);
  }

  /// GET /auth/me -> { id, username, isAdmin }
  Future<Map<String, dynamic>> me() => _getJson('/auth/me');

  /// POST /auth/logout. Limpia el token aunque falle la llamada.
  Future<void> logout() async {
    try {
      await _send(
            () => http.post(Uri.parse('$baseUrl/auth/logout'), headers: _headers),
      );
    } on ApiException {
      // Si no hay conexión, igualmente cerramos la sesión en la app.
    } finally {
      _token = null;
    }
  }

  void clearToken() => _token = null;

  // endregion

  // region Usuarios

  /// GET /users (solo administradora).
  Future<List<Map<String, dynamic>>> getUsers() async {
    final res = await _send(
          () => http.get(Uri.parse('$baseUrl/users'), headers: _headers),
    );
    _check(res);
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  /// GET /users/{id} -> { id, username, role, class, foto }
  Future<Map<String, dynamic>> getUser(String id) => _getJson('/users/$id');

  // endregion

  // region Utilidades internas

  Future<Map<String, dynamic>> _getJson(String path) async {
    final res = await _send(
          () => http.get(Uri.parse('$baseUrl$path'), headers: _headers),
    );
    _check(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    if (res.statusCode == 401) {
      throw ApiException(
        'Tu sesión ha caducado. Vuelve a entrar.',
        statusCode: 401,
      );
    }
    if (res.statusCode == 403) {
      throw ApiException(
        'No tienes permiso para hacer esto.',
        statusCode: 403,
      );
    }
    throw _genericError(res);
  }

  ApiException _genericError(http.Response res) {
    debugPrint('Error ${res.statusCode}: ${res.body}');
    return ApiException(
      'Algo no ha ido bien. Inténtalo de nuevo en un momento.',
      statusCode: res.statusCode,
    );
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw ApiException('La conexión está tardando mucho. Prueba otra vez.');
    } catch (e) {
      debugPrint('Error de red: $e');
      throw ApiException(
        'No he podido conectar. Comprueba tu conexión a internet.',
      );
    }
  }

// endregion
}