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
      displayName: json['displayName'] as String,
      role: json['role'] as String,
    );
  }
}

class AuthSession {
  String? accessToken;
  AuthUser? user;

  bool get isLoggedIn => accessToken != null && user != null;

  void save({required String token, required AuthUser currentUser}) {
    accessToken = token;
    user = currentUser;
  }

  void clear() {
    accessToken = null;
    user = null;
  }
}