import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/apartments/apartment_detail_screen.dart';
import 'package:blue_moon_apt/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Mobile displays active fire warnings and removes them after resolution', (tester) async {
    var active = true;
    final session = AuthSession();
    await session.save(token: 'access', currentUser: AuthUser(
      id: '4', username: 'hung', displayName: 'Hùng', role: 'HOMEOWNER',
    ));
    final api = ApiClient(session: session, httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/fire-alerts/active')) {
        return http.Response(jsonEncode({'data': active ? [{
          'id': '11', 'eventReference': 'SIM-11', 'sourceReference': 'BC-06-01',
          'location': 'Hành lang tầng 6', 'detectedAt': '2026-12-20T17:00:00Z',
          'isSimulated': true, 'title': 'Báo cháy mô phỏng', 'message': 'Cảnh báo kiểm thử', 'severity': 'CRITICAL',
        }] : []}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (request.url.path.endsWith('/apartments')) return http.Response('{"data":[]}', 200);
      return http.Response('{}', 404);
    }));
    await tester.pumpWidget(BlueMoonMobileApp(apiClient: api));
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng'), findsOneWidget);
    expect(find.text('Vị trí: Hành lang tầng 6'), findsOneWidget);
    expect(find.text('Tắt báo cháy'), findsNothing);
    await tester.tap(find.text('Đã xem'));
    await tester.pumpAndSettle();
    active = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng · 1 sự kiện'), findsNothing);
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

  testWidgets('Home keeps utilities visible with 243 assigned apartments', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apartments = List.generate(
      243,
      (index) => {
        'id': '${index + 1}',
        'apartmentNumber': 'A${601 + index}',
        'floorNumber': 6,
        'area': '75.5',
      },
    );
    final user = AuthUser(
      id: '4',
      username: 'hung',
      displayName: 'Hùng',
      role: 'HOMEOWNER',
    );
    final session = AuthSession();
    await session.save(token: 'acc-1', currentUser: user);

    Uri? residencyRequest;
    final apiClient = ApiClient(
      session: session,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/residencies')) {
          residencyRequest = request.url;
        }
        final data = switch (request.url.path) {
          '/api/v1/apartments' => apartments,
          '/api/v1/apartments/243' => apartments.last,
          '/api/v1/me' => user.toJson(),
          _ => const [],
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      baseUrl: 'http://127.0.0.1:3000/api/v1',
    );
    await tester.pumpWidget(BlueMoonMobileApp(apiClient: apiClient));
    await tester.pumpAndSettle();
    expect(find.text('Căn hộ được gán (243)'), findsOneWidget);
    expect(find.text('Căn A603').hitTestable(), findsOneWidget);
    expect(find.text('Căn A604'), findsNothing);
    expect(find.text('Nhân khẩu').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Nhân khẩu'));
    await tester.pumpAndSettle();
    expect(
      find.text('Chọn căn hộ để xem nhân khẩu').hitTestable(),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Xem tất cả 243 căn hộ'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    final lastApartment = find.descendant(
      of: sheet,
      matching: find.text('Căn A843'),
    );
    expect(lastApartment.hitTestable(), findsNothing);
    await tester.scrollUntilVisible(
      lastApartment,
      360,
      maxScrolls: 90,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    expect(
      find.text('Căn hộ được gán').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(lastApartment);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ApartmentDetailScreen>(find.byType(ApartmentDetailScreen))
          .apartmentId,
      '243',
    );
    expect(residencyRequest?.path, '/api/v1/apartments/243/residencies');
    expect(residencyRequest?.queryParameters['scope'], 'current');
  });
}
