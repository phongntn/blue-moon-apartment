import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AuthUser {
  final String id;
  final String username;
  final String displayName;
  final String role;

  AuthUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'].toString(),
      username: json['username'] as String,
      displayName:
          (json['displayName'] as String?) ?? (json['username'] as String),
      role: json['role'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'role': role,
  };
}

class AuthSession {
  static const _kAccessToken = 'bm_access_token';
  static const _kRefreshToken = 'bm_refresh_token';
  static const _kUserJson = 'bm_user_json';

  String? accessToken;
  String? refreshToken;
  AuthUser? user;

  bool get isLoggedIn =>
      accessToken != null &&
      accessToken!.isNotEmpty &&
      user != null &&
      user!.role == 'HOMEOWNER';

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedAccess = prefs.getString(_kAccessToken);
      final savedRefresh = prefs.getString(_kRefreshToken);
      final savedUserRaw = prefs.getString(_kUserJson);

      if (savedAccess == null || savedUserRaw == null) {
        await clear();
        return;
      }

      final decoded = jsonDecode(savedUserRaw) as Map<String, dynamic>;
      final parsedUser = AuthUser.fromJson(decoded);
      if (parsedUser.role != 'HOMEOWNER') {
        await clear();
        return;
      }
      accessToken = savedAccess;
      refreshToken = savedRefresh;
      user = parsedUser;
    } catch (_) {
      await clear();
    }
  }

  Future<void> save({
    required String token,
    String? refresh,
    required AuthUser currentUser,
  }) async {
    accessToken = token;
    refreshToken = refresh;
    user = currentUser;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAccessToken, token);
      if (refresh != null && refresh.isNotEmpty) {
        await prefs.setString(_kRefreshToken, refresh);
      } else {
        await prefs.remove(_kRefreshToken);
      }
      await prefs.setString(_kUserJson, jsonEncode(currentUser.toJson()));
    } catch (_) {
      // Fallback giữ session trên bộ nhớ (in-memory) nếu SharedPreferences chưa được khởi tạo (VD: môi trường test).
    }
  }

  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
    user = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kAccessToken);
      await prefs.remove(_kRefreshToken);
      await prefs.remove(_kUserJson);
    } catch (_) {
      // Bỏ qua lỗi plugin trong môi trường test.
    }
  }
}
