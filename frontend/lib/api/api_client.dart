import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Error con un mensaje ya listo para mostrar al usuario.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  // Emulador Android: http://10.0.2.2:3000
  // Escritorio, iOS simulator y web: http://localhost:3000
  static const baseUrl = 'http://localhost:3000';

  String? _token;
  Map<String, dynamic>? lastLoginData;

  bool get hasToken => _token != null;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  /// Devuelve el JSON de la respuesta. Lanza [ApiException] si falla.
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
      // TODO: confirmar el nombre real del campo del token en la API.
      _token = data['token'] as String?;
      lastLoginData = data;
      return data;
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw ApiException(
        'Revisa tu usuario y tu contraseña e inténtalo otra vez.',
        statusCode: res.statusCode,
      );
    }
    throw ApiException(
      'Algo no ha ido bien. Inténtalo de nuevo en un momento.',
      statusCode: res.statusCode,
    );
  }

  void clearToken() {
    _token = null;
    lastLoginData = null;
  }

  Future<http.Response> get(String path) =>
      _send(() => http.get(Uri.parse('$baseUrl$path'), headers: _headers));

  Future<http.Response> post(String path, Map<String, dynamic> body) => _send(
        () => http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: jsonEncode(body),
    ),
  );

  /// Ejecuta la petición con un límite de 10 s y traduce los fallos
  /// de red a mensajes amables.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 10));
    } on TimeoutException catch (e) {
      debugPrint('[ApiClient] Timeout: $e');
      throw ApiException('La conexión está tardando mucho. Prueba otra vez.');
    } catch (e) {
      // Aquí verás la causa real en la consola (API apagada, CORS...).
      debugPrint('[ApiClient] Error de red: $e');
      throw ApiException(
        'No he podido conectar. Comprueba tu conexión a internet.',
      );
    }
  }
}