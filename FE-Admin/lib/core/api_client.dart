import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';

class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  ApiException(this.statusCode, this.code, this.message);
}

class ApiClient {
  static const String baseUrl = 'http://127.0.0.1:3000/api/v1';
  final AuthSession session;
  VoidCallback? onUnauthorized;

  ApiClient({required this.session, this.onUnauthorized});

  Future<AuthUser> login({
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login');
    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username.trim(),
        'password': password,
      }),
    );

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 200) {
      final data = body['data'] as Map<String, dynamic>;
      final token = data['accessToken'] as String;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
      session.save(token: token, currentUser: user);
      return user;
    }

    if (res.statusCode == 401) {
      throw ApiException(
        401,
        'INVALID_CREDENTIALS',
        'Không thể đăng nhập. Kiểm tra thông tin hoặc liên hệ ban quản lý.',
      );
    }

    final err = body['error'] as Map<String, dynamic>?;
    throw ApiException(
      res.statusCode,
      err?['code'] ?? 'UNKNOWN_ERROR',
      err?['message'] ?? 'Đã có lỗi xảy ra. Vui lòng thử lại.',
    );
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: {
        'Content-Type': 'application/json',
        if (session.accessToken != null)
          'Authorization': 'Bearer ${session.accessToken}',
      },
    );

    if (res.statusCode == 401) {
      session.clear();
      onUnauthorized?.call();
      throw ApiException(401, 'UNAUTHORIZED', 'Phiên đăng nhập đã hết hạn.');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    final err = body['error'] as Map<String, dynamic>?;
    throw ApiException(
      res.statusCode,
      err?['code'] ?? 'ERROR',
      err?['message'] ?? 'Lỗi kết nối máy chủ.',
    );
  }
}