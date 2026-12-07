import 'package:material_ui/material_ui.dart';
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
      home: LoginScreen(apiClient: apiClient),
    );
  }
}