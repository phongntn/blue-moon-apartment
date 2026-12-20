import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';

class ApiFieldError {
  final String field;
  final String message;

  const ApiFieldError({required this.field, required this.message});
}

class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;
  final List<ApiFieldError> fields;

  ApiException(
    this.statusCode,
    this.code,
    this.message, {
    this.fields = const [],
  });

  String? fieldError(String fieldName) {
    for (final item in fields) {
      if (item.field == fieldName) return item.message;
    }
    return null;
  }

  String get detailedMessage {
    if (fields.isEmpty) return message;
    final lines = fields.map((f) => '• ${f.field}: ${f.message}').join('\n');
    return '$message\n$lines';
  }
}

class ApiClient {
  static String get defaultBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api/v1';
    }
    return 'http://127.0.0.1:3000/api/v1';
  }

  final String baseUrl;
  final AuthSession session;
  final http.Client _http;
  VoidCallback? onUnauthorized;

  int _sessionGeneration = 0;
  Future<bool>? _refreshInFlight;

  ({String? access, String? refresh}) get _tokens =>
      (access: session.accessToken, refresh: session.refreshToken);

  int _invalidatePendingRequests() {
    _refreshInFlight = null;
    return ++_sessionGeneration;
  }

  ApiException _sessionExpired() =>
      ApiException(401, 'UNAUTHORIZED', 'Phiên đăng nhập đã hết hạn.');

  ApiClient({
    required this.session,
    this.onUnauthorized,
    String? baseUrl,
    http.Client? httpClient,
  }) : baseUrl = baseUrl ?? defaultBaseUrl,
       _http = httpClient ?? http.Client();

  Future<AuthUser> login({
    required String username,
    required String password,
  }) async {
    final generation = _sessionGeneration;
    final res = await _http
        .post(
          Uri.parse('$baseUrl/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 15));

    if (generation != _sessionGeneration) throw _sessionExpired();
    final body = _decodeBody(res.body);
    if (res.statusCode == 200) {
      final data = body['data'] as Map<String, dynamic>;
      final token = data['accessToken'] as String;
      final refresh = data['refreshToken'] as String?;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
      final loginGeneration = _invalidatePendingRequests();
      await session.save(token: token, refresh: refresh, currentUser: user);
      if (_sessionGeneration != loginGeneration) throw _sessionExpired();
      return user;
    }

    if (res.statusCode == 401) {
      throw ApiException(
        401,
        'INVALID_CREDENTIALS',
        'Không thể đăng nhập. Kiểm tra thông tin hoặc liên hệ ban quản lý.',
      );
    }

    throw _toApiException(res.statusCode, body);
  }

  Future<void> logout() async {
    final refresh = session.refreshToken;
    _invalidatePendingRequests();
    await session.clear();
    try {
      if (refresh != null && refresh.isNotEmpty) {
        await _http
            .post(
              Uri.parse('$baseUrl/auth/logout'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refreshToken': refresh}),
            )
            .timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      // Phiên cục bộ đã kết thúc kể cả khi không liên lạc được với máy chủ.
    }
  }

  Future<Map<String, dynamic>> get(String path) {
    return _authorizedRequest(
      (headers) => _http.get(Uri.parse('$baseUrl$path'), headers: headers),
    );
  }

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? body}) {
    return _authorizedRequest(
      (headers) => _http.post(
        Uri.parse('$baseUrl$path'),
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    required Map<String, dynamic> body,
  }) {
    return _authorizedRequest(
      (headers) => _http.patch(
        Uri.parse('$baseUrl$path'),
        headers: headers,
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> _authorizedRequest(
    Future<http.Response> Function(Map<String, String> headers) send, {
    bool isRetry = false,
  }) async {
    final generation = _sessionGeneration;
    final tokens = _tokens;
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (tokens.access != null) 'Authorization': 'Bearer ${tokens.access}',
    };

    final res = await send(headers).timeout(const Duration(seconds: 15));

    if (generation != _sessionGeneration) throw _sessionExpired();
    if (res.statusCode == 401) {
      if (!isRetry) {
        final refreshed = tokens != _tokens || await _refreshTokens(generation);
        if (generation != _sessionGeneration) throw _sessionExpired();
        if (refreshed) return _authorizedRequest(send, isRetry: true);
      }
      if (tokens == _tokens) {
        final expiredGeneration = _invalidatePendingRequests();
        await session.clear();
        if (expiredGeneration == _sessionGeneration) onUnauthorized?.call();
      }
      throw _sessionExpired();
    }

    final decoded = _decodeBody(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }

    throw _toApiException(res.statusCode, decoded);
  }

  Future<bool> _refreshTokens(int generation) async {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final future = _performRefresh(generation);
    _refreshInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    }
  }

  Future<bool> _performRefresh(int generation) async {
    final refresh = session.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;

    final res = await _http
        .post(
          Uri.parse('$baseUrl/auth/refresh'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refreshToken': refresh}),
        )
        .timeout(const Duration(seconds: 10));

    if (generation != _sessionGeneration || refresh != session.refreshToken) {
      return false;
    }
    if (res.statusCode == 200) {
      final body = _decodeBody(res.body);
      final data = body['data'] as Map<String, dynamic>;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
      await session.save(
        token: data['accessToken'] as String,
        refresh: data['refreshToken'] as String?,
        currentUser: user,
      );
      return true;
    }

    if (res.statusCode < 500) return false;

    throw ApiException(res.statusCode, 'REFRESH_ERROR', 'Lỗi làm mới phiên.');
  }

  Map<String, dynamic> _decodeBody(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  ApiException _toApiException(int statusCode, Map<String, dynamic> body) {
    final err = body['error'] as Map<String, dynamic>?;
    final rawFields = err?['fields'];
    final parsedFields = <ApiFieldError>[];
    if (rawFields is List) {
      for (final item in rawFields) {
        if (item is Map<String, dynamic>) {
          parsedFields.add(
            ApiFieldError(
              field: item['field']?.toString() ?? '',
              message: (item['reason'] ?? item['message'])?.toString() ?? '',
            ),
          );
        }
      }
    }

    return ApiException(
      statusCode,
      (err?['code'] as String?) ?? 'ERROR',
      (err?['message'] as String?) ?? 'Đã có lỗi xảy ra. Vui lòng thử lại.',
      fields: parsedFields,
    );
  }
}
