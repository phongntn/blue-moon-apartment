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
      if (path.endsWith('/apartments/101/utility-readings') &&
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
}
