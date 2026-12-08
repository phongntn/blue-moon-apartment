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

  runApp(BlueMoonMobileApp(apiClient: apiClient));
}

class BlueMoonMobileApp extends StatelessWidget {
  final ApiClient apiClient;
  const BlueMoonMobileApp({super.key, required this.apiClient});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Blue Moon Resident',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF263852)),
        useMaterial3: true,
      ),
      home: LoginScreen(apiClient: apiClient),
    );
  }
}
