import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiClient {
  // Emulador Android: http://10.0.2.2:3000
  // Escritorio / iOS simulator: http://localhost:3000
  static const baseUrl = 'http://localhost:3000';

  String? _token;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  Future<bool> login(String username, String password) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: _headers,
      body: jsonEncode({
        'username': username,
        'password': password,
      }),
    );

    debugPrint('status: ${res.statusCode}');
    debugPrint('body: ${res.body}');

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      _token = data['token']; // ajusta al nombre real del campo
      return true;
    }
    return false;
  }

  Future<http.Response> get(String path) {
    return http.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
    );
  }

  Future<http.Response> post(String path, Map<String, dynamic> body) {
    return http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: jsonEncode(body),
    );
  }
}