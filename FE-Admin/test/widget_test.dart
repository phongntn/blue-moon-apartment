import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/main.dart';

void main() {
  testWidgets('Login screen renders desktop portal form',
      (WidgetTester tester) async {
    final session = AuthSession();
    final apiClient = ApiClient(session: session);

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));

    expect(find.text('BLUE MOON APARTMENT'), findsOneWidget);
    expect(find.text('Đăng nhập hệ thống'), findsOneWidget);
  });

  testWidgets('Admin apartments flow handles 409 OWNERSHIP_CHANGED conflict',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode({
            'data': {
              'accessToken': 'acc-1',
              'refreshToken': 'ref-1',
              'user': {
                'id': '1',
                'username': 'admin',
                'displayName': 'Quản trị viên',
                'role': 'ADMIN',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '101',
                'apartmentNumber': 'A101',
                'floorNumber': 1,
                'area': '72.00',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101')) {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '101',
              'apartmentNumber': 'A101',
              'floorNumber': 1,
              'area': '72.00',
              'bedroomCount': 2,
              'saleStatus': 'SOLD',
              'handoverStatus': 'HANDED_OVER',
              'currentOwnership': {
                'assignmentId': '17',
                'homeownerAccountId': '4',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/residencies')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/ownership-transfers')) {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'OWNERSHIP_CHANGED',
              'message': 'Ownership changed',
            },
          }),
          409,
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

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.text('A101'), findsOneWidget);
    await tester.tap(find.text('Xem chi tiết →'));
    await tester.pumpAndSettle();

    expect(find.text('Chuyển chủ căn hộ'), findsOneWidget);
    await tester.tap(find.text('Chuyển chủ căn hộ'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), '5');
    await tester.enterText(fields.at(1), 'Chuyển nhượng căn hộ');
    await tester.tap(find.text('Xác nhận chuyển chủ'));
    await tester.pumpAndSettle();

    expect(find.text('409 OWNERSHIP_CHANGED (BR-OWN-01):'), findsOneWidget);
    expect(find.text('Tải lại chi tiết căn hộ'), findsOneWidget);
  });

  testWidgets('Admin accounts tab creates and locks HOMEOWNER account',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode({
            'data': {
              'accessToken': 'acc-1',
              'refreshToken': 'ref-1',
              'user': {
                'id': '1',
                'username': 'admin',
                'displayName': 'Quản trị viên',
                'role': 'ADMIN',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/accounts') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '12',
              'username': 'linh',
              'displayName': 'Linh mẫu',
              'role': 'HOMEOWNER',
              'status': 'ACTIVE',
            },
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/accounts/12/status') && request.method == 'PATCH') {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '12',
              'username': 'linh',
              'displayName': 'Linh mẫu',
              'role': 'HOMEOWNER',
              'status': 'LOCKED',
            },
          }),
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

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Quản lý Tài khoản'));
    await tester.pumpAndSettle();

    expect(find.text('Quản lý Tài khoản Chủ nhà'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'linh');
    await tester.enterText(find.byType(TextFormField).at(1), 'Linh mẫu');
    await tester.enterText(
        find.byType(TextFormField).at(2), 'linh@example.com');
    await tester.enterText(find.byType(TextFormField).at(4), 'ExamplePass123!');
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();

    expect(find.text('#12'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);

    await tester.tap(find.text('Khóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận khóa'));
    await tester.pumpAndSettle();

    expect(find.text('LOCKED'), findsOneWidget);
  });

  testWidgets('Admin apartment detail creates residency and marks move-out',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var hasResidency = false;
    var movedOut = false;

    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/login')) {
        return http.Response(
          jsonEncode({
            'data': {
              'accessToken': 'acc-1',
              'refreshToken': 'ref-1',
              'user': {
                'id': '1',
                'username': 'admin',
                'displayName': 'Quản trị viên',
                'role': 'ADMIN',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '101',
                'apartmentNumber': 'A101',
                'floorNumber': 1,
                'area': '72.00',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101')) {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '101',
              'apartmentNumber': 'A101',
              'floorNumber': 1,
              'area': '72.00',
              'bedroomCount': 2,
              'saleStatus': 'SOLD',
              'handoverStatus': 'HANDED_OVER',
              'currentOwnership': null,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/residencies') &&
          request.method == 'GET') {
        final list = !hasResidency || movedOut
            ? <dynamic>[]
            : [
                {
                  'id': '52',
                  'apartmentId': '101',
                  'moveInDate': '2026-12-03',
                  'moveOutDate': null,
                  'residencyType': 'PERMANENT',
                  'resident': {
                    'id': '18',
                    'fullName': 'Nguyễn Minh',
                    'phoneNumber': null,
                  },
                },
              ];
        return http.Response(
          jsonEncode({'data': list}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/residencies') &&
          request.method == 'POST') {
        hasResidency = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '52',
              'apartmentId': '101',
              'moveInDate': '2026-12-03',
              'moveOutDate': null,
              'residencyType': 'PERMANENT',
              'resident': {
                'id': '18',
                'fullName': 'Nguyễn Minh',
                'phoneNumber': null,
              },
            },
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/residencies/52/move-out') &&
          request.method == 'PATCH') {
        movedOut = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '52',
              'apartmentId': '101',
              'moveInDate': '2026-12-03',
              'moveOutDate': '2026-12-08',
              'residencyType': 'PERMANENT',
              'resident': {
                'id': '18',
                'fullName': 'Nguyễn Minh',
                'phoneNumber': null,
              },
            },
          }),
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

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Xem chi tiết →'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ghi nhận vào ở'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Nguyễn Minh');
    await tester.enterText(fields.at(2), '2026-12-03');
    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Ghi nhận vào ở'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Nguyễn Minh'), findsOneWidget);

    await tester.tap(find.text('Ra ở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận ra ở'));
    await tester.pumpAndSettle();

    expect(find.text('Nguyễn Minh'), findsNothing);
  });
}
