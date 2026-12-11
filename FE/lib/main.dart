import 'package:material_ui/material_ui.dart';
import 'core/api_client.dart';
import 'core/auth_session.dart';
import 'features/auth/login_screen.dart';
import 'features/home/resident_home_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final session = AuthSession();
  await session.restore();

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
    final initialScreen = apiClient.session.isLoggedIn
        ? ResidentHomeScreen(apiClient: apiClient)
        : LoginScreen(apiClient: apiClient);

    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Blue Moon Resident',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF263852)),
        useMaterial3: true,
      ),
      home: initialScreen,
    );
  }
}
