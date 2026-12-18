import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Mobile login validates empty fields and shows BR-AUTH-01 error',
    (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {'code': 'INVALID_CREDENTIALS', 'message': 'Invalid'},
          }),
          401,
        );
      });

      final apiClient = ApiClient(
        session: AuthSession(),
        httpClient: mockClient,
        baseUrl: 'http://127.0.0.1:3000/api/v1',
      );

      await tester.pumpWidget(BlueMoonMobileApp(apiClient: apiClient));
      expect(find.text('BLUE MOON'), findsOneWidget);
      expect(find.text('Cổng Cư dân · Đăng nhập tài khoản'), findsOneWidget);

      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      expect(find.text('Vui lòng nhập tên đăng nhập.'), findsOneWidget);
      expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), ' hung_a101 ');
      await tester.enterText(find.byType(TextFormField).at(1), 'wrong-pass');
      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Không thể đăng nhập. Kiểm tra thông tin hoặc liên hệ ban quản lý.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Homeowner login shows Empty State when no apartments assigned', (
    WidgetTester tester,
  ) async {
    final mockClient = MockClient((request) async {
      if (request.url.path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode({
            'data': {
              'accessToken': 'acc-1',
              'refreshToken': 'ref-1',
              'user': {
                'id': '4',
                'username': 'minhanh',
                'displayName': 'Trần Minh Anh',
                'role': 'HOMEOWNER',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
    });

    final apiClient = ApiClient(
      session: AuthSession(),
      httpClient: mockClient,
      baseUrl: 'http://127.0.0.1:3000/api/v1',
    );

    await tester.pumpWidget(BlueMoonMobileApp(apiClient: apiClient));
    await tester.enterText(find.byType(TextFormField).at(0), 'minhanh');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.text('Xin chào, Trần Minh Anh'), findsOneWidget);
    expect(find.text('Bạn chưa được gán căn hộ nào'), findsOneWidget);
  });
}
