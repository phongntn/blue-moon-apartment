import 'package:material_ui/material_ui.dart';
import 'package:fire_alert_ui/fire_alert_ui.dart';

import 'core/api_client.dart';
import 'core/auth_session.dart';
import 'features/auth/login_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  final session = AuthSession();
  late final ApiClient apiClient;
  apiClient = ApiClient(
    session: session,
    onUnauthorized: () {
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => LoginScreen(apiClient: apiClient)),
        (_) => false,
      );
    },
  );

  runApp(BlueMoonApp(apiClient: apiClient));
}

class BlueMoonApp extends StatelessWidget {
  final ApiClient apiClient;
  const BlueMoonApp({super.key, required this.apiClient});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Blue Moon Management',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF263852)),
        useMaterial3: true,
      ),
      builder: (context, child) => FireAlertOverlay(
        sessionChanges: apiClient.session,
        sessionKey: () =>
            apiClient.session.isLoggedIn &&
                apiClient.session.user?.role == 'ADMIN'
            ? apiClient.session.user?.id
            : null,
        loadAlerts: () async {
          final response = await apiClient.get('/fire-alerts/active');
          return (response['data'] as List)
              .cast<Map<String, dynamic>>()
              .map(FireAlert.fromJson)
              .toList();
        },
        resolveAlert: (id) async {
          await apiClient.post('/fire-alerts/$id/resolve', body: {});
        },
        child: child ?? const SizedBox.shrink(),
      ),
      home: LoginScreen(apiClient: apiClient),
    );
  }
}
