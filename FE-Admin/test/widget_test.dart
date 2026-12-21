import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/features/utilities/utilities_view.dart';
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

  testWidgets('Admin can resolve a fire warning from the global popup', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var active = true;
    var resolved = false;
    final api = ApiClient(session: AuthSession(), httpClient: MockClient((request) async {
      final path = request.url.path;
      Object data = [];
      if (path.endsWith('/auth/login')) {
        data = {'accessToken': 'access', 'refreshToken': 'refresh', 'user': {
          'id': '1', 'username': 'admin', 'displayName': 'Admin', 'role': 'ADMIN',
        }};
      } else if (path.endsWith('/fire-alerts/active')) {
        data = active ? [{
          'id': '11', 'eventReference': 'SIM-11', 'sourceReference': 'BC-06-01',
          'location': 'Hành lang tầng 6', 'detectedAt': '2026-12-20T17:00:00Z',
          'isSimulated': true, 'title': 'Báo cháy mô phỏng', 'message': 'Cảnh báo kiểm thử', 'severity': 'CRITICAL',
        }] : [];
      } else if (path.endsWith('/fire-alerts/11/resolve')) {
        expect(request.method, 'POST');
        resolved = true;
        active = false;
        data = {'id': '11', 'resolvedAt': '2026-12-20T17:01:00Z'};
      }
      return http.Response(jsonEncode({'data': data}), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    await tester.pumpWidget(BlueMoonApp(apiClient: api));
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng'), findsOneWidget);
    await tester.tap(find.text('Tắt báo cháy'));
    await tester.pumpAndSettle();
    expect(resolved, isFalse);
    await tester.tap(find.text('Xác nhận tắt'));
    await tester.pumpAndSettle();
    expect(resolved, isTrue);
    expect(find.text('Cảnh báo cháy mô phỏng'), findsNothing);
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
                'displayName': 'Chủ nhà hiện tại',
                'username': 'chu_nha',
                'email': 'owner@example.com',
                'phoneNumber': '0901234567',
                'status': 'ACTIVE',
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
      if (path.endsWith('/accounts') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '5',
                'displayName': 'Chủ nhà mới',
                'username': 'chu_moi',
                'role': 'HOMEOWNER',
                'status': 'ACTIVE',
              },
            ],
          }),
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
    expect(find.textContaining('0901234567'), findsOneWidget);
    expect(find.textContaining('homeownerAccountId'), findsNothing);
    await tester.tap(find.text('Chuyển chủ căn hộ'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.tap(find.text('Chủ nhà mới (chu_moi)'));
    await tester.enterText(fields.at(0), 'Chuyển nhượng căn hộ');
    await tester.tap(find.text('Xác nhận chuyển chủ'));
    await tester.pumpAndSettle();

    expect(find.text('Chủ sở hữu đã thay đổi'), findsOneWidget);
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
    var residencyType = 'PERMANENT';
    String? selectedResidentId;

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
                  'residencyType': residencyType,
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
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        selectedResidentId = body['residentId'] as String?;
        hasResidency = true;
        movedOut = false;
        residencyType = body['residencyType'] as String;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '52',
              'apartmentId': '101',
              'moveInDate': '2026-12-03',
              'moveOutDate': null,
              'residencyType': residencyType,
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
      if (path.endsWith('/apartments/101/available-residents')) {
        final search = request.url.queryParameters['q'] ?? '';
        return http.Response(
          jsonEncode({
            'data': [
              if (movedOut && 'Nguyễn Minh'.contains(search))
                {'id': '18', 'fullName': 'Nguyễn Minh', 'phoneNumber': null},
              if ('Lê Văn An'.contains(search))
                {'id': '19', 'fullName': 'Lê Văn An', 'phoneNumber': '0901234567'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/residents/18') &&
          request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        residencyType = body['residencyType'] as String;
        return http.Response(jsonEncode({'data': {}}), 200);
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
    expect(find.text('Thường trú'), findsOneWidget);
    await tester.tap(find.text('Sửa'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạm trú').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Tạm trú'), findsOneWidget);

    await tester.tap(find.text('Ra ở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận ra ở'));
    await tester.pumpAndSettle();

    expect(find.text('Nguyễn Minh'), findsNothing);

    await tester.tap(find.text('Ghi nhận vào ở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã có hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first,
      'Nguyễn Minh',
    );
    await tester.tap(find.text('Tìm'));
    await tester.pumpAndSettle();
    expect(find.text('Lê Văn An'), findsNothing);
    await tester.tap(find.descendant(
      of: find.byType(ListTile),
      matching: find.text('Nguyễn Minh'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Ghi nhận vào ở'),
    ));
    await tester.pumpAndSettle();
    expect(selectedResidentId, '18');
    expect(find.text('Nguyễn Minh'), findsOneWidget);
  });

  testWidgets(
      'Admin utilities tab validates field errors, records reading and updates fee rate',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var recorded = false;
    var rateUpdated = false;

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
      if (path.endsWith('/fee-types')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '1',
                'code': 'ELECTRICITY',
                'name': 'Tiền điện',
                'description': 'Tính theo kWh',
                'status': 'ACTIVE',
                'currentRate': {
                  'id': '10',
                  'unit': 'kWh',
                  'unitPrice': rateUpdated ? '3800.0000' : '3500.0000',
                  'effectiveFrom': rateUpdated ? '2027-01-01' : '2026-01-01',
                  'effectiveUntil': null,
                },
                'rates': [
                  {
                    'id': '10',
                    'unit': 'kWh',
                    'unitPrice': rateUpdated ? '3800.0000' : '3500.0000',
                    'effectiveFrom': rateUpdated ? '2027-01-01' : '2026-01-01',
                    'effectiveUntil': null,
                  },
                ],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/fee-types/1/rates') && request.method == 'POST') {
        rateUpdated = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '11',
              'unit': 'kWh',
              'unitPrice': '3800.0000',
              'effectiveFrom': '2027-01-01',
              'effectiveUntil': null,
            },
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/utility-readings') &&
          request.method == 'GET') {
        final list = recorded
            ? [
                {
                  'id': '70',
                  'apartmentId': '101',
                  'utilityType': 'ELECTRICITY',
                  'period': '2026-12',
                  'unit': 'kWh',
                  'previousReading': '1430.500',
                  'currentReading': '1610.500',
                  'consumption': '180.000',
                  'note': null,
                  'recordedBy': {'id': '1', 'displayName': 'Admin'},
                  'recordedAt': '2026-12-08T10:00:00.000Z',
                  'locked': false,
                  'charge': {
                    'feeRateId': '10',
                    'unitPrice': '3500.0000',
                    'amount': '630000',
                  },
                },
              ]
            : <dynamic>[];
        return http.Response(
          jsonEncode({'data': list}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/utility-readings') &&
          request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['currentReading'] == '100') {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'INVALID_INPUT',
                'message': 'Utility reading details are invalid.',
                'fields': [
                  {
                    'field': 'currentReading',
                    'reason': 'BELOW_PREVIOUS_READING',
                  },
                ],
              },
            }),
            400,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        recorded = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '70',
              'apartmentId': '101',
              'utilityType': 'ELECTRICITY',
              'period': '2026-12',
              'unit': 'kWh',
              'previousReading': '1430.500',
              'currentReading': '1610.500',
              'consumption': '180.000',
              'note': null,
              'recordedBy': {'id': '1', 'displayName': 'Admin'},
              'recordedAt': '2026-12-08T10:00:00.000Z',
              'locked': false,
              'charge': {
                'feeRateId': '10',
                'unitPrice': '3500.0000',
                'amount': '630000',
              },
            },
          }),
          201,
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

    await tester.tap(find.text('Điện & Nước'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ghi chỉ số kỳ'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(2), '100');
    await tester.tap(find.text('Lưu chỉ số'));
    await tester.pumpAndSettle();

    expect(
      find.text('Chỉ số mới không được thấp hơn chỉ số cũ.'),
      findsOneWidget,
    );

    await tester.enterText(fields.at(1), '1430.5');
    await tester.enterText(fields.at(2), '1610.5');
    await tester.tap(find.text('Lưu chỉ số'));
    await tester.pumpAndSettle();

    expect(find.text('630000 đ'), findsOneWidget);

    await tester.tap(find.text('Biểu phí dịch vụ'));
    await tester.pumpAndSettle();

    expect(find.text('Tiền điện (ELECTRICITY)'), findsOneWidget);
    await tester.tap(find.text('Cập nhật đơn giá'));
    await tester.pumpAndSettle();

    final rateFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(rateFields.at(0), '3800');
    await tester.enterText(rateFields.at(1), '2027-01-01');
    await tester.tap(find.text('Lưu đơn giá'));
    await tester.pumpAndSettle();

    expect(
      find.text('Đơn giá hiện hành: 3800.0000 đ / kWh (Áp dụng từ 2027-01-01)'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Admin lists all apartments, sorts readings and edits the correct apartment',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Map<String, dynamic> reading(
        String id,
        String apartmentId,
        String period,
        String consumption,
        String amount,
      ) => {
        'id': id,
        'apartmentId': apartmentId,
        'period': period,
        'utilityType': 'ELECTRICITY',
        'unit': 'kWh',
        'previousReading': '0.000',
        'currentReading': consumption,
        'consumption': consumption,
        'recordedAt': '2026-12-20T10:00:00Z',
        'locked': false,
        'charge': {
          'feeRateId': '10',
          'unitPrice': '1000.0000',
          'amount': amount,
        },
      };
      final readings = [
        reading('71', '101', '2026-11', '9.000', '9000'),
        reading('72', '102', '2026-12', '10.000', '10000'),
      ];
      final requests = <String>[];
      http.Response data(Object value, [int status = 200]) => http.Response(
        jsonEncode({'data': value}),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      final client = MockClient((request) async {
        final path = request.url.path;
        requests.add('${request.method} $path');
        if (path.endsWith('/apartments')) {
          return data([
            for (var index = 1; index <= 3; index++)
              {
                'id': '${100 + index}',
                'apartmentNumber': 'A060$index',
                'floorNumber': 6,
                'area': '80.00',
              },
          ]);
        }
        if (path.endsWith('/fee-types')) return data([]);
        if (path == '/api/v1/utility-readings') return data(readings);
        if (path.endsWith('/apartments/102/utility-readings')) {
          return data([readings[1]]);
        }
        if (path.endsWith('/apartments/102/utility-readings/72') &&
            request.method == 'PATCH') {
          return data(readings[1]);
        }
        if (path.endsWith('/apartments/103/utility-readings') &&
            request.method == 'POST') {
          return data(reading('73', '103', '2026-12', '15.000', '15000'), 201);
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UtilitiesView(
              apiClient: ApiClient(
                session: AuthSession(),
                httpClient: client,
                baseUrl: 'http://127.0.0.1:3000/api/v1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requests, contains('GET /api/v1/utility-readings'));
      expect(find.text('Tất cả căn hộ'), findsOneWidget);
      expect(
        find.text('3 căn hộ · 2 chỉ số · 1 căn chưa có chỉ số phù hợp'),
        findsOneWidget,
      );
      expect(find.text('A0603'), findsOneWidget);
      expect(find.text('Chưa có chỉ số'), findsOneWidget);
      double rowY(String id) => tester.getTopLeft(find.byKey(ValueKey(id))).dy;
      expect(rowY('72'), lessThan(rowY('71')));

      await tester.tap(find.text('Kỳ mới nhất'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Căn hộ A–Z').last);
      await tester.pumpAndSettle();
      expect(rowY('71'), lessThan(rowY('72')));

      await tester.tap(find.text('Căn hộ A–Z'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiêu thụ giảm (theo loại)').last);
      await tester.pumpAndSettle();
      expect(rowY('72'), lessThan(rowY('71')));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('72')),
          matching: find.text('Sửa'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Căn A0602 · Kỳ 2026-12'), findsOneWidget);
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();
      expect(
        requests,
        contains('PATCH /api/v1/apartments/102/utility-readings/72'),
      );

      await tester.tap(find.text('Ghi chỉ số kỳ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Căn A0601 (T6)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Căn A0603 (T6)').last);
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(fields.at(1), '0');
      await tester.enterText(fields.at(2), '15');
      await tester.tap(find.text('Lưu chỉ số'));
      await tester.pumpAndSettle();
      expect(
        requests,
        contains('POST /api/v1/apartments/103/utility-readings'),
      );

      await tester.tap(find.text('Tất cả căn hộ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Căn A0602 (T6)').last);
      await tester.pumpAndSettle();
      expect(requests, contains('GET /api/v1/apartments/102/utility-readings'));
      expect(find.byKey(const ValueKey('71')), findsNothing);
      expect(find.byKey(const ValueKey('72')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Admin billing tabs preview/issue invoice and confirm payment',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var issued = false;
    var paymentConfirmed = false;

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
      if (path.endsWith('/apartments/101/invoice-preview')) {
        return http.Response(
          jsonEncode({
            'data': {
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'period': '2026-12',
              'invoiceNumber': 'HD-202612-A101',
              'issuedInvoiceId': null,
              'issuable': true,
              'missing': [],
              'lines': [
                {
                  'feeCode': 'ELECTRICITY',
                  'feeName': 'Tiền điện',
                  'description': 'Điện kỳ 2026-12',
                  'quantity': '180.000',
                  'unit': 'kWh',
                  'unitPrice': '3800.0000',
                  'amount': '684000',
                  'utilityReadingId': '70',
                },
              ],
              'totalAmount': '684000',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/101/invoices') &&
          request.method == 'POST') {
        issued = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '90',
              'invoiceNumber': 'HD-202612-A101',
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'period': '2026-12',
              'status': 'ISSUED',
              'issuedAt': '2026-12-09T08:00:00.000Z',
              'issuedBy': {'id': '1', 'displayName': 'Admin'},
              'dueDate': '2027-01-15',
              'totalAmount': '684000',
              'paidAmount': '0',
              'outstandingAmount': '684000',
              'pendingAmount': '0',
              'payableAmount': '684000',
              'paymentStatus': 'UNPAID',
              'lines': [],
            },
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/invoices')) {
        final list = issued
            ? [
                {
                  'id': '90',
                  'invoiceNumber': 'HD-202612-A101',
                  'apartmentId': '101',
                  'apartmentNumber': 'A101',
                  'period': '2026-12',
                  'status': 'ISSUED',
                  'issuedAt': '2026-12-09T08:00:00.000Z',
                  'issuedBy': {'id': '1', 'displayName': 'Admin'},
                  'dueDate': '2027-01-15',
                  'totalAmount': '684000',
                  'paidAmount': paymentConfirmed ? '684000' : '0',
                  'outstandingAmount': paymentConfirmed ? '0' : '684000',
                  'pendingAmount': '0',
                  'payableAmount': paymentConfirmed ? '0' : '684000',
                  'paymentStatus': paymentConfirmed ? 'PAID' : 'UNPAID',
                },
              ]
            : <dynamic>[];
        return http.Response(
          jsonEncode({'data': list}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/payments')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '50',
                'reference': 'PAY-REF-001',
                'method': 'BANK_TRANSFER',
                'status': paymentConfirmed ? 'SUCCEEDED' : 'PENDING',
                'amount': '684000',
                'initiatedBy': {'id': '4', 'displayName': 'Hùng'},
                'initiatedAt': '2026-12-09T08:10:00.000Z',
                'expiresAt': '2026-12-10T08:10:00.000Z',
                'confirmedAt':
                    paymentConfirmed ? '2026-12-09T08:15:00.000Z' : null,
                'providerReference': paymentConfirmed ? 'VCB-001' : null,
                'failureReason': null,
                'resolvedBy': paymentConfirmed
                    ? {'id': '1', 'displayName': 'Admin'}
                    : null,
                'allocations': [
                  {
                    'invoiceId': '90',
                    'invoiceNumber': 'HD-202612-A101',
                    'apartmentId': '101',
                    'apartmentNumber': 'A101',
                    'period': '2026-12',
                    'amount': '684000',
                  },
                ],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/payments/50/confirm') && request.method == 'POST') {
        paymentConfirmed = true;
        return http.Response(
          jsonEncode({
            'data': {
              'id': '50',
              'reference': 'PAY-REF-001',
              'method': 'BANK_TRANSFER',
              'status': 'SUCCEEDED',
              'amount': '684000',
              'initiatedBy': {'id': '4', 'displayName': 'Hùng'},
              'initiatedAt': '2026-12-09T08:10:00.000Z',
              'expiresAt': '2026-12-10T08:10:00.000Z',
              'confirmedAt': '2026-12-09T08:15:00.000Z',
              'providerReference': 'VCB-001',
              'failureReason': null,
              'resolvedBy': {'id': '1', 'displayName': 'Admin'},
              'allocations': [],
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

    await tester.tap(find.text('Quản lý Hóa đơn'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lập & Phát hành Hóa đơn'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Xem trước hóa đơn (Preview)'));
    await tester.pumpAndSettle();

    expect(find.text('Số HĐ dự kiến: HD-202612-A101'), findsOneWidget);
    await tester.tap(find.text('Xác nhận & Phát hành'));
    await tester.pumpAndSettle();

    expect(find.text('HD-202612-A101'), findsOneWidget);

    await tester.tap(find.text('Theo dõi Công nợ'));
    await tester.pumpAndSettle();

    expect(find.text('#50 · PAY-REF-001'), findsOneWidget);
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();

    final confirmField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(confirmField.first, 'VCB-001');
    await tester.tap(find.text('Xác nhận thu'));
    await tester.pumpAndSettle();

    expect(find.text('SUCCEEDED'), findsOneWidget);
  });

  testWidgets(
      'Admin operations tabs handle service requests, announcements, facilities, parking, and overview',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var reqStatus = 'NEW';
    final announcements = <Map<String, dynamic>>[];
    var facilityStatus = 'OPERATIONAL';
    final facilityHistory = <Map<String, dynamic>>[];
    var parkingStatus = 'PENDING';
    final parkingPasses = <Map<String, dynamic>>[];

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
      if (path.endsWith('/invoices')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/payments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/request-categories')) {
        return http.Response(
          jsonEncode({
            'data': [
              {'id': '1', 'code': 'LIGHTING', 'name': 'Chiếu sáng'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/service-requests') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '301',
                'requestNumber': 'REQ-001',
                'title': 'Hành lang tầng 2 tối',
                'status': reqStatus,
                'category': {'id': '1', 'name': 'Chiếu sáng'},
                'apartmentId': '101',
                'apartmentNumber': 'A101',
                'submittedBy': {'id': '4', 'displayName': 'Hùng'},
                'submittedAt': '2026-12-09T07:00:00.000Z',
                'lastUpdatedAt': '2026-12-09T07:00:00.000Z',
                'closedAt': null,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/service-requests/301') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '301',
              'requestNumber': 'REQ-001',
              'title': 'Hành lang tầng 2 tối',
              'description': 'Bóng đèn hành lang bị cháy từ tối qua.',
              'status': reqStatus,
              'category': {'id': '1', 'name': 'Chiếu sáng'},
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'submittedBy': {'id': '4', 'displayName': 'Hùng'},
              'submittedAt': '2026-12-09T07:00:00.000Z',
              'lastUpdatedAt': '2026-12-09T07:00:00.000Z',
              'closedAt': null,
              'history': [],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/service-requests/301/status') &&
          request.method == 'POST') {
        reqStatus = 'IN_PROGRESS';
        return http.Response(
          jsonEncode({
            'data': {
              'id': '301',
              'requestNumber': 'REQ-001',
              'title': 'Hành lang tầng 2 tối',
              'description': 'Bóng đèn hành lang bị cháy từ tối qua.',
              'status': reqStatus,
              'category': {'id': '1', 'name': 'Chiếu sáng'},
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'submittedBy': {'id': '4', 'displayName': 'Hùng'},
              'submittedAt': '2026-12-09T07:00:00.000Z',
              'lastUpdatedAt': '2026-12-09T08:00:00.000Z',
              'closedAt': null,
              'history': [
                {
                  'id': '1',
                  'action': 'STATUS_CHANGE',
                  'previousStatus': 'NEW',
                  'newStatus': 'IN_PROGRESS',
                  'content': 'Đã cử kỹ thuật kiểm tra',
                  'recordedAt': '2026-12-09T08:00:00.000Z',
                  'recordedBy': {'displayName': 'Admin', 'role': 'ADMIN'},
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/announcements') && request.method == 'GET') {
        return http.Response(
          jsonEncode({'data': announcements}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/announcements') && request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final isPub = payload['publish'] == true;
        announcements.add({
          'id': '401',
          'title': payload['title'],
          'content': payload['content'],
          'status': isPub ? 'PUBLISHED' : 'DRAFT',
          'audience': payload['audience'],
          'apartments': [],
          'createdAt': '2026-12-09T08:00:00.000Z',
          'publishedAt': isPub ? '2026-12-09T08:00:00.000Z' : null,
          'publishedBy': isPub ? {'displayName': 'Admin'} : null,
          'expiresAt': null,
        });
        return http.Response(
          jsonEncode({'data': announcements.last}),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/facilities') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '501',
                'code': 'ELEV-A1',
                'name': 'Thang máy A1',
                'type': 'ELEVATOR',
                'location': 'Tháp A',
                'status': facilityStatus,
                'installedOn': '2024-01-10',
                'statusChangedAt': '2026-12-09T07:00:00.000Z',
                'lastChange': null,
                'history': facilityHistory,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/facilities/501') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '501',
              'code': 'ELEV-A1',
              'name': 'Thang máy A1',
              'type': 'ELEVATOR',
              'location': 'Tháp A',
              'status': facilityStatus,
              'installedOn': '2024-01-10',
              'statusChangedAt': '2026-12-09T07:00:00.000Z',
              'lastChange': null,
              'history': facilityHistory,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/facilities/501/status') && request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final prev = facilityStatus;
        facilityStatus = payload['status'] as String;
        facilityHistory.add({
          'id': '1',
          'previousStatus': prev,
          'newStatus': facilityStatus,
          'changedAt': '2026-12-09T09:00:00.000Z',
          'note': payload['note'],
          'changedBy': {'displayName': 'Admin'},
        });
        return http.Response(
          jsonEncode({
            'data': {
              'id': '501',
              'code': 'ELEV-A1',
              'name': 'Thang máy A1',
              'type': 'ELEVATOR',
              'location': 'Tháp A',
              'status': facilityStatus,
              'installedOn': '2024-01-10',
              'statusChangedAt': '2026-12-09T09:00:00.000Z',
              'lastChange': facilityHistory.last,
              'history': facilityHistory,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-registrations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '601',
                'status': parkingStatus,
                'apartmentId': '101',
                'apartmentNumber': 'A101',
                'vehicle': {
                  'licensePlate': '30A-999.99',
                  'vehicleType': 'CAR',
                  'brand': 'Toyota',
                  'color': 'Đen',
                },
                'requestedStartDate': '2026-12-10',
                'submittedAt': '2026-12-08T08:00:00.000Z',
                'reviewNote': null,
                'monthlyPasses': parkingPasses,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-registrations/601/review') &&
          request.method == 'POST') {
        parkingStatus = 'APPROVED';
        return http.Response(
          jsonEncode({
            'data': {
              'id': '601',
              'status': parkingStatus,
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'vehicle': {
                'licensePlate': '30A-999.99',
                'vehicleType': 'CAR',
                'brand': 'Toyota',
                'color': 'Đen',
              },
              'requestedStartDate': '2026-12-10',
              'submittedAt': '2026-12-08T08:00:00.000Z',
              'reviewNote': null,
              'monthlyPasses': parkingPasses,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-registrations/601/monthly-passes') &&
          request.method == 'POST') {
        parkingPasses.add({
          'id': '701',
          'passNumber': 'MP-202612-01',
          'validFrom': '2026-11-30T17:00:00.000Z',
          'validUntil': '2026-12-31T17:00:00.000Z',
          'status': 'ACTIVE',
        });
        return http.Response(
          jsonEncode({
            'data': {
              'id': '601',
              'status': parkingStatus,
              'apartmentId': '101',
              'apartmentNumber': 'A101',
              'vehicle': {
                'licensePlate': '30A-999.99',
                'vehicleType': 'CAR',
                'brand': 'Toyota',
                'color': 'Đen',
              },
              'requestedStartDate': '2026-12-10',
              'submittedAt': '2026-12-08T08:00:00.000Z',
              'reviewNote': null,
              'monthlyPasses': parkingPasses,
            },
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-areas')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-sessions')) {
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

    await tester.pumpWidget(BlueMoonApp(apiClient: apiClient));
    await tester.enterText(find.byType(TextFormField).at(0), 'admin');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123456');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    // 1. Xử lý Phản ánh
    await tester.tap(find.text('Xử lý Phản ánh'));
    await tester.pumpAndSettle();
    expect(find.text('REQ-001'), findsOneWidget);
    await tester.tap(find.text('Xem & Xử lý'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp nhận (IN_PROGRESS)'));
    await tester.pumpAndSettle();
    expect(find.text('IN_PROGRESS'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    // 2. Thông báo
    await tester.tap(find.text('Thông báo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo thông báo'));
    await tester.pumpAndSettle();
    final annFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(annFields.at(0), 'Bảo trì thang máy A1');
    await tester.enterText(annFields.at(1), 'Tạm dừng từ 14h đến 16h.');
    await tester.tap(find.text('Lưu thông báo'));
    await tester.pumpAndSettle();
    expect(find.text('Bảo trì thang máy A1'), findsOneWidget);
    expect(find.text('PUBLISHED · Toàn tòa'), findsOneWidget);

    // 3. Cơ sở vật chất
    await tester.tap(find.text('Cơ sở vật chất'));
    await tester.pumpAndSettle();
    expect(find.text('ELEV-A1'), findsOneWidget);
    await tester.tap(find.text('Thang máy A1'));
    await tester.pumpAndSettle();
    final dialogDropdown = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tester.tap(dialogDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAINTENANCE').last);
    await tester.pumpAndSettle();
    final facNote = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(facNote, 'Bảo trì định kỳ');
    await tester.tap(find.text('Cập nhật trạng thái'));
    await tester.pumpAndSettle();
    expect(find.text('OPERATIONAL -> MAINTENANCE'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    // 4. Quản lý Gửi xe
    await tester.tap(find.text('Quản lý Gửi xe'));
    await tester.pumpAndSettle();
    expect(find.text('30A-999.99'), findsOneWidget);
    await tester.tap(find.text('Duyệt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận duyệt'));
    await tester.pumpAndSettle();
    expect(find.text('APPROVED'), findsOneWidget);
    await tester.tap(find.text('Cấp vé tháng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cấp vé'));
    await tester.pumpAndSettle();
    expect(find.textContaining('MP-202612-01'), findsOneWidget);
    expect(
      find.textContaining('01/12/2026 00:00 đến trước 01/01/2027 00:00'),
      findsOneWidget,
    );

    // 5. Tổng quan
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();
    expect(find.text('Tổng quan Vận hành Chung cư'), findsOneWidget);
    expect(find.text('Tổng số căn hộ'), findsOneWidget);
  });

  testWidgets('Admin parking gate handles check-in and check-out with fee',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final sessions = <Map<String, dynamic>>[];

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
      if (path.endsWith('/parking-registrations')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-areas')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '10',
                'code': 'A1',
                'name': 'Hầm B1 Ô tô',
                'floor': 'B1',
                'vehicleType': 'CAR',
                'status': 'ACTIVE',
                'capacity': 10,
                'occupied': sessions.where((s) => s['exitTime'] == null).length,
                'available':
                    10 - sessions.where((s) => s['exitTime'] == null).length,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-sessions') && request.method == 'GET') {
        return http.Response(
          jsonEncode({'data': sessions}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-sessions/check-in') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final created = {
          'id': '901',
          'licensePlate': payload['licensePlate'],
          'vehicleType': payload['vehicleType'] ?? 'CAR',
          'areaId': '10',
          'areaCode': 'A1',
          'spaceCode': payload['spaceCode'],
          'ticket': {'code': 'TRIP_CAR', 'name': 'Vé lượt ô tô'},
          'monthlyPass': null,
          'entryTime': '2026-12-09T11:00:00.000Z',
          'exitTime': null,
          'fee': null,
          'collectedAmount': null,
          'receiptNumber': null,
        };
        sessions.add(created);
        return http.Response(
          jsonEncode({'data': created}),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-sessions/901/check-out') &&
          request.method == 'POST') {
        final updated = {
          ...sessions.first,
          'exitTime': '2026-12-09T12:00:00.000Z',
          'fee': '30000',
          'collectedAmount': '30000',
          'receiptNumber': 'PX-000001',
        };
        sessions[0] = updated;
        return http.Response(
          jsonEncode({'data': updated}),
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

    await tester.tap(find.text('Quản lý Gửi xe'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Khu đỗ & Lượt xe'));
    await tester.pumpAndSettle();

    expect(find.text('A1 · Hầm B1 Ô tô'), findsOneWidget);
    expect(find.text('Đang đỗ: 0/10 · Trống: 10'), findsOneWidget);

    await tester.tap(find.text('Xe vào bãi'));
    await tester.pumpAndSettle();

    final plateField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(plateField.first, '30B-123.45');
    await tester.tap(find.text('Xác nhận vào bãi'));
    await tester.pumpAndSettle();

    expect(find.text('30B-123.45 (CAR) · Khu A1'), findsOneWidget);
    expect(find.text('Đang đỗ: 1/10 · Trống: 9'), findsOneWidget);
    expect(find.text('Xe ra bãi'), findsOneWidget);

    await tester.tap(find.text('Xe ra bãi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận ra & Thu phí'));
    await tester.pumpAndSettle();

    expect(find.text('Phí: 30000 đ · PX-000001'), findsOneWidget);
    expect(find.text('Xe ra bãi'), findsNothing);
  });

  testWidgets(
      'Admin BE-19 account lookup, BE-20 apartment status history, and parking start month guard',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var monthlyPassRequests = 0;

    var saleStatus = 'UNSOLD';
    var ownerId = null as String?;
    final statusHistory = <Map<String, dynamic>>[];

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
      if (path.endsWith('/accounts') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '5',
                'username': 'lan',
                'displayName': 'Lan',
                'role': 'HOMEOWNER',
                'status': 'ACTIVE',
              },
            ],
            'meta': {'page': 1, 'pageSize': 20, 'total': 1},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '103',
                'apartmentNumber': 'A103',
                'floorNumber': 1,
                'area': '58.00',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/103') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': {
              'id': '103',
              'apartmentNumber': 'A103',
              'floorNumber': 1,
              'area': '58.00',
              'bedroomCount': 1,
              'saleStatus': saleStatus,
              'handoverStatus': 'NOT_HANDED_OVER',
              'currentOwnership': ownerId == null
                  ? null
                  : {
                      'assignmentId': '77',
                      'homeownerAccountId': ownerId,
                      'displayName': 'Lan',
                      'username': 'lan',
                      'email': 'lan@example.com',
                      'phoneNumber': '0901234567',
                      'status': 'ACTIVE',
                    },
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/103/residencies')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/103/status-history') &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode({'data': statusHistory}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/103/status') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final prev = saleStatus;
        saleStatus = payload['saleStatus'] as String;
        final entry = {
          'id': '11',
          'changeType': 'SALE_STATUS',
          'previousStatus': prev,
          'newStatus': saleStatus,
          'changedAt': '2026-12-14T09:00:00.000Z',
        };
        statusHistory.insert(0, entry);
        return http.Response(
          jsonEncode({
            'data': {
              'id': '103',
              'saleStatus': saleStatus,
              'handoverStatus': 'NOT_HANDED_OVER',
              'change': entry,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/apartments/103/ownership-assignments') &&
          request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        ownerId = payload['homeownerAccountId'].toString();
        return http.Response(
          jsonEncode({'data': {'id': '77'}}),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-registrations') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '601',
                'status': 'APPROVED',
                'apartmentId': '103',
                'apartmentNumber': 'A103',
                'vehicle': {
                  'licensePlate': '30A-777.77',
                  'vehicleType': 'CAR',
                  'brand': 'Kia',
                  'color': 'Đen',
                },
                'requestedStartDate': '2099-01-15',
                'submittedAt': '2026-12-10T08:00:00.000Z',
                'reviewNote': null,
                'monthlyPasses': [],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/parking-registrations/601/monthly-passes') &&
          request.method == 'POST') {
        monthlyPassRequests++;
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'INVALID_INPUT',
              'message': 'Monthly pass period is invalid.',
              'fields': [
                {'field': 'period', 'reason': 'BEFORE_REQUESTED_START_MONTH'},
              ],
            },
          }),
          400,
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

    // BE-19: Directory lookup in AccountsView
    await tester.tap(find.text('Quản lý Tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Tra cứu tài khoản trong hệ thống (Tổng: 1)'),
        findsOneWidget);
    expect(find.text('lan'), findsOneWidget);

    // Go to Apartment A103 detail -> BE-19 account chip in OwnershipModal
    await tester.tap(find.text('Quản lý Căn hộ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem chi tiết →'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gán chủ lần đầu'));
    await tester.pumpAndSettle();
    expect(find.text('Lan (lan)'), findsOneWidget);
    await tester.tap(find.text('Lan (lan)'));
    await tester.pumpAndSettle();
    final reasonField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(reasonField, 'Gán chủ qua tra cứu');
    await tester.tap(find.text('Xác nhận gán chủ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Họ và tên: Lan'), findsOneWidget);

    // BE-20: Update apartment sale status and see history entry
    await tester.tap(find.text('Cập nhật trạng thái bán / bàn giao'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu trạng thái'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Mua bán: Chưa bán → Đã bán'));
    expect(find.text('Mua bán: Chưa bán → Đã bán'), findsOneWidget);

    // PR #18: Monthly pass BEFORE_REQUESTED_START_MONTH error message
    await tester.tap(find.text('Quản lý Gửi xe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cấp vé tháng'));
    await tester.pumpAndSettle();
    final periodField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(periodField).controller!.text, '2099-01');
    await tester.enterText(periodField, '2099-13');
    await tester.tap(find.text('Cấp vé'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kỳ vé phải theo định dạng YYYY-MM'), findsOneWidget);
    expect(monthlyPassRequests, 0);

    await tester.enterText(periodField, '2098-12');
    await tester.tap(find.text('Cấp vé'));
    await tester.pumpAndSettle();
    expect(
      find.text('Kỳ vé (2098-12) sớm hơn tháng bắt đầu đề nghị (2099-01-15).'),
      findsOneWidget,
    );
    expect(monthlyPassRequests, 1);
  });

  testWidgets(
      'Admin supports account pagination and multi-invoice partial payment',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    List<Map<String, dynamic>>? sentAllocations;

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
      if (path.endsWith('/accounts') && request.method == 'GET') {
        final page = int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
        final items = page == 1
            ? [
                {
                  'id': '5',
                  'username': 'lan',
                  'displayName': 'Lan',
                  'role': 'HOMEOWNER',
                  'status': 'ACTIVE',
                },
              ]
            : [
                {
                  'id': '21',
                  'username': 'nam21',
                  'displayName': 'Nam 21',
                  'role': 'HOMEOWNER',
                  'status': 'ACTIVE',
                },
              ];
        return http.Response(
          jsonEncode({
            'data': items,
            'meta': {'page': page, 'pageSize': 20, 'total': 21},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/payments') && request.method == 'GET') {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/invoices') && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '91',
                'invoiceNumber': 'HD-202611-A101',
                'apartmentId': '101',
                'apartmentNumber': 'A101',
                'period': '2026-11',
                'status': 'ISSUED',
                'issuedAt': '2026-11-01T00:00:00.000Z',
                'dueDate': '2026-12-15',
                'totalAmount': '500000',
                'paidAmount': '0',
                'outstandingAmount': '500000',
                'pendingAmount': '0',
                'payableAmount': '500000',
                'paymentStatus': 'UNPAID',
              },
              {
                'id': '92',
                'invoiceNumber': 'HD-202612-A101',
                'apartmentId': '101',
                'apartmentNumber': 'A101',
                'period': '2026-12',
                'status': 'ISSUED',
                'issuedAt': '2026-12-01T00:00:00.000Z',
                'dueDate': '2027-01-15',
                'totalAmount': '700000',
                'paidAmount': '0',
                'outstandingAmount': '700000',
                'pendingAmount': '0',
                'payableAmount': '700000',
                'paymentStatus': 'UNPAID',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path.endsWith('/payments') && request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        sentAllocations = (payload['allocations'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        return http.Response(
          jsonEncode({
            'data': {
              'id': '80',
              'reference': payload['reference'],
              'method': payload['method'],
              'status': 'PENDING',
              'amount': '800000',
              'initiatedBy': {'id': '1', 'displayName': 'Admin'},
              'initiatedAt': '2026-12-14T10:00:00.000Z',
              'expiresAt': '2026-12-15T10:00:00.000Z',
              'confirmedAt': null,
              'providerReference': null,
              'failureReason': null,
              'resolvedBy': null,
              'allocations': [],
            },
          }),
          201,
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

    // 1. Account pagination
    await tester.tap(find.text('Quản lý Tài khoản'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang sau'));
    await tester.pumpAndSettle();
    expect(find.text('nam21'), findsOneWidget);
    expect(find.text('Trang 2 / 2 (21 tài khoản)'), findsOneWidget);

    // 2. Multi-invoice & partial payment
    await tester.tap(find.text('Theo dõi Công nợ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanh toán nhiều hóa đơn'));
    await tester.pumpAndSettle();

    final checkboxes = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Checkbox),
    );
    await tester.tap(checkboxes.at(0));
    await tester.tap(checkboxes.at(1));
    await tester.pumpAndSettle();

    // Partial payment on second invoice (700000 -> 300000)
    final dialogTextFields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogTextFields.last, '300000');
    await tester.pumpAndSettle();
    expect(
      find.text('Đã chọn 2 hóa đơn · Tổng thu: 800000 đ'),
      findsOneWidget,
    );

    await tester.tap(find.text('Tạo giao dịch gộp'));
    await tester.pumpAndSettle();

    expect(sentAllocations, isNotNull);
    expect(sentAllocations!.length, 2);
    expect(sentAllocations![0]['amount'], '500000');
    expect(sentAllocations![1]['amount'], '300000');
  });

  testWidgets(
    'Admin can unlock account, send payment-due reminder, and view PARKING_MONTHLY invoice line',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? patchedStatus;
      bool reminderCalled = false;
      String accountStatus = 'LOCKED';

      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'data': {
                'accessToken': 'token-admin',
                'refreshToken': 'refresh-admin',
                'tokenType': 'Bearer',
                'expiresIn': 900,
                'user': {
                  'id': '1',
                  'username': 'admin',
                  'role': 'ADMIN',
                  'status': 'ACTIVE',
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
                  'area': '72.50',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/accounts') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '88',
                  'username': 'hung_locked',
                  'displayName': 'Hùng Bị Khóa',
                  'role': 'HOMEOWNER',
                  'status': accountStatus,
                },
              ],
              'meta': {'page': 1, 'pageSize': 20, 'total': 1},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/accounts/88/status') &&
            request.method == 'PATCH') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          patchedStatus = body['status']?.toString();
          accountStatus = patchedStatus ?? accountStatus;
          return http.Response(
            jsonEncode({
              'data': {
                'id': '88',
                'username': 'hung_locked',
                'displayName': 'Hùng Bị Khóa',
                'role': 'HOMEOWNER',
                'status': accountStatus,
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/invoices') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '101',
                  'invoiceNumber': 'HD-202612-A101',
                  'apartmentId': '101',
                  'apartmentNumber': 'A101',
                  'period': '2026-12',
                  'status': 'ISSUED',
                  'issuedAt': '2026-12-01T00:00:00.000Z',
                  'dueDate': '2026-12-25',
                  'totalAmount': '1700000',
                  'paidAmount': '0',
                  'outstandingAmount': '1700000',
                  'pendingAmount': '0',
                  'payableAmount': '1700000',
                  'paymentStatus': 'UNPAID',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/invoices/101/payment-due-reminder') &&
            request.method == 'POST') {
          reminderCalled = true;
          return http.Response(
            jsonEncode({
              'data': {'outcome': 'DELIVERED', 'alertId': '44'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.endsWith('/apartments/101/invoice-preview') &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'apartmentId': '101',
                'apartmentNumber': 'A101',
                'period': '2026-12',
                'invoiceNumber': 'HD-202612-A101',
                'issuedInvoiceId': null,
                'issuable': true,
                'missing': [],
                'lines': [
                  {
                    'feeCode': 'MANAGEMENT',
                    'feeName': 'Phí quản lý',
                    'description': '72.5 m2',
                    'quantity': '72.5',
                    'unit': 'm2',
                    'unitPrice': '10000',
                    'amount': '725000',
                  },
                  {
                    'feeCode': 'PARKING_MONTHLY',
                    'feeName': 'Phí gửi xe tháng',
                    'description': '30A-999.99',
                    'quantity': '1',
                    'unit': 'xe/tháng',
                    'unitPrice': '975000',
                    'amount': '975000',
                  },
                ],
                'totalAmount': '1700000',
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

      // 1. Unlock LOCKED homeowner account
      await tester.tap(find.text('Quản lý Tài khoản'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(find.text('hung_locked'), findsOneWidget);
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận mở khóa'));
      await tester.pumpAndSettle();
      expect(patchedStatus, 'ACTIVE');

      // 2. Send payment-due reminder & preview PARKING_MONTHLY line
      await tester.tap(find.text('Quản lý Hóa đơn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nhắc hạn'));
      await tester.pumpAndSettle();
      expect(reminderCalled, isTrue);
      expect(
        find.text('Đã gửi nhắc hạn cho HD-202612-A101 (Alert #44).'),
        findsOneWidget,
      );

      await tester.tap(find.text('Lập & Phát hành Hóa đơn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem trước hóa đơn (Preview)'));
      await tester.pumpAndSettle();
      expect(find.text('Phí gửi xe tháng (30A-999.99)'), findsOneWidget);
    },
  );
}
