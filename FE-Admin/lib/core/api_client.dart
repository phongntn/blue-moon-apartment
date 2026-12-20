import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_session.dart';

class ApiFieldError {
  final String field;
  final String reason;

  ApiFieldError({required this.field, required this.reason});

  factory ApiFieldError.fromJson(Map<String, dynamic> json) {
    return ApiFieldError(
      field: (json['field'] ?? '').toString(),
      reason: (json['reason'] ?? '').toString(),
    );
  }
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

  String? reasonFor(String fieldName) {
    for (final f in fields) {
      if (f.field == fieldName) return f.reason;
    }
    return null;
  }
}

class ApiClient {
  static String get defaultBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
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
  })  : baseUrl = baseUrl ?? defaultBaseUrl,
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
          body: jsonEncode({
            'username': username.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (generation != _sessionGeneration) throw _sessionExpired();
    final body = _decodeBody(res.body);
    if (res.statusCode == 200) {
      final data = body['data'] as Map<String, dynamic>;
      final token = data['accessToken'] as String;
      final refresh = data['refreshToken'] as String?;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
      _invalidatePendingRequests();
      session.save(token: token, refresh: refresh, currentUser: user);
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
    session.clear();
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

  Future<Map<String, dynamic>> post(
    String path, {
    required Map<String, dynamic> body,
  }) {
    return _authorizedRequest(
      (headers) => _http.post(
        Uri.parse('$baseUrl$path'),
        headers: headers,
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> put(
    String path, {
    required Map<String, dynamic> body,
  }) {
    return _authorizedRequest(
      (headers) => _http.put(
        Uri.parse('$baseUrl$path'),
        headers: headers,
        body: jsonEncode(body),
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
        _invalidatePendingRequests();
        session.clear();
        onUnauthorized?.call();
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
      session.save(
        token: data['accessToken'] as String,
        refresh: data['refreshToken'] as String?,
        currentUser: user,
      );
      return true;
    }

    if (res.statusCode == 401) return false;

    throw ApiException(res.statusCode, 'REFRESH_ERROR', 'Lỗi làm mới phiên.');
  }

  Map<String, dynamic> _decodeBody(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  ApiException _toApiException(int statusCode, Map<String, dynamic> body) {
    final err = body['error'] as Map<String, dynamic>?;
    final rawFields = err?['fields'] as List<dynamic>?;
    final parsedFields = rawFields == null
        ? const <ApiFieldError>[]
        : rawFields
            .whereType<Map<String, dynamic>>()
            .map(ApiFieldError.fromJson)
            .toList();
    return ApiException(
      statusCode,
      (err?['code'] as String?) ?? 'ERROR',
      (err?['message'] as String?) ?? 'Lỗi kết nối máy chủ.',
      fields: parsedFields,
    );
  }
}
