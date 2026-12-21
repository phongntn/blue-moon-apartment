import 'package:flutter/foundation.dart';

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
}

class AuthSession extends ChangeNotifier {
  String? accessToken;
  String? refreshToken;
  AuthUser? user;

  bool get isLoggedIn => accessToken != null && user != null;

  void save({
    required String token,
    String? refresh,
    required AuthUser currentUser,
  }) {
    accessToken = token;
    refreshToken = refresh;
    user = currentUser;
    notifyListeners();
  }

  void clear() {
    accessToken = null;
    refreshToken = null;
    user = null;
    notifyListeners();
  }
}
