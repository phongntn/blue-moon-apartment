import 'package:flutter_test/flutter_test.dart';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/main.dart';

void main() {
  testWidgets('Login screen renders desktop portal form', (WidgetTester tester) async {
    final session = AuthSession();
    final apiClient = ApiClient(session: session);

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));

    expect(find.text('BLUE MOON APARTMENT'), findsOneWidget);
    expect(find.text('Đăng nhập hệ thống'), findsOneWidget);
  });
}
