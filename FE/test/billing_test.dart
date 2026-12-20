import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/billing/billing_tab.dart';
import 'package:blue_moon_apt/features/billing/payment_detail_screen.dart';
import 'package:blue_moon_apt/features/home/resident_home_screen.dart';

Map<String, dynamic> _invoiceJson({
  required String id,
  required String invoiceNumber,
  String paymentStatus = 'UNPAID',
  String totalAmount = '1500000',
  String paidAmount = '0',
  String? outstandingAmount,
  String pendingAmount = '0',
  String payableAmount = '1500000',
}) {
  return {
    'id': id,
    'invoiceNumber': invoiceNumber,
    'apartmentId': '1',
    'apartmentNumber': 'A101',
    'period': '2026-12',
    'status': 'ISSUED',
    'issuedAt': '2026-12-01T08:00:00.000Z',
    'issuedBy': {'id': '1', 'displayName': 'BQL Blue Moon'},
    'dueDate': '2026-12-15',
    'totalAmount': totalAmount,
    'paidAmount': paidAmount,
    'outstandingAmount': outstandingAmount ?? payableAmount,
    'pendingAmount': pendingAmount,
    'payableAmount': payableAmount,
    'paymentStatus': paymentStatus,
  };
}

Map<String, dynamic> _paymentJson({
  required String id,
  required String reference,
  String status = 'PENDING',
  String amount = '1500000',
}) {
  return {
    'id': id,
    'reference': reference,
    'method': 'BANK_TRANSFER',
    'status': status,
    'amount': amount,
    'initiatedBy': null,
    'initiatedAt': '2026-12-09T10:00:00.000Z',
    'expiresAt': status == 'PENDING' ? '2026-12-10T10:00:00.000Z' : null,
    'confirmedAt': status == 'SUCCEEDED' ? '2026-12-09T11:00:00.000Z' : null,
    'providerReference': status == 'SUCCEEDED' ? 'VCB-999' : null,
    'failureReason': null,
    'resolvedBy': null,
    'allocations': [
      {
        'invoiceId': '101',
        'invoiceNumber': 'HD-202612-A101',
        'apartmentId': '1',
        'apartmentNumber': 'A101',
        'period': '2026-12',
        'amount': amount,
      },
    ],
  };
}

Future<ApiClient> _loggedInClient(MockClient mockClient) async {
  final session = AuthSession();
  await session.save(
    token: 'acc-1',
    refresh: 'ref-1',
    currentUser: AuthUser(
      id: '4',
      username: 'minhanh',
      displayName: 'Trần Minh Anh',
      role: 'HOMEOWNER',
    ),
  );
  return ApiClient(
    session: session,
    httpClient: mockClient,
    baseUrl: 'http://127.0.0.1:3000/api/v1',
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Pending payment is included in debt but excluded from payable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 930));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final invoice = _invoiceJson(
      id: '101',
      invoiceNumber: 'HD-202612-A101',
      totalAmount: '9000000',
      paidAmount: '1000000',
      outstandingAmount: '8000000',
      pendingAmount: '3000000',
      payableAmount: '5000000',
    );
    final api = await _loggedInClient(
      MockClient((request) async {
        final data = switch (request.url.path) {
          '/api/v1/invoices' => [invoice],
          '/api/v1/invoices/101' => {...invoice, 'lines': []},
          '/api/v1/payments' => [],
          _ => throw StateError('Unexpected URL ${request.url}'),
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BillingTab(apiClient: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Công nợ còn lại: 8.000.000 đ'), findsOneWidget);
    expect(find.text('Chờ xác nhận: 3.000.000 đ'), findsWidgets);
    expect(find.text('Có thể thanh toán ngay: 5.000.000 đ'), findsWidgets);

    await tester.tap(find.text('HD-202612-A101'));
    await tester.pumpAndSettle();
    for (final (label, amount) in const [
      ('Công nợ còn lại', '8.000.000 đ'),
      ('Chờ xác nhận', '3.000.000 đ'),
      ('Có thể thanh toán ngay', '5.000.000 đ'),
    ]) {
      final row = find.widgetWithText(Row, label).first;
      expect(
        find.descendant(of: row, matching: find.text(amount)),
        findsOneWidget,
      );
    }
  });

  testWidgets(
    'Billing tab opens invoice detail, creates payment, and shows payment detail',
    (WidgetTester tester) async {
      Map<String, dynamic>? postedBody;

      final mockClient = MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/invoices')) {
          return http.Response(
            jsonEncode({
              'data': [
                _invoiceJson(id: '101', invoiceNumber: 'HD-202612-A101'),
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'GET' && request.url.path.endsWith('/payments')) {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/invoices/101')) {
          return http.Response(
            jsonEncode({
              'data': {
                ..._invoiceJson(id: '101', invoiceNumber: 'HD-202612-A101'),
                'lines': [
                  {
                    'id': '1',
                    'feeCode': 'MANAGEMENT',
                    'feeName': 'Phí quản lý',
                    'description': 'Phí quản lý tháng 12/2026 (75.00 m2)',
                    'quantity': '75.000',
                    'unit': 'm2',
                    'unitPrice': '12000.0000',
                    'amount': '900000',
                    'utilityReadingId': null,
                  },
                  {
                    'id': '2',
                    'feeCode': 'ELECTRICITY',
                    'feeName': 'Tiền điện',
                    'description':
                        'Tiền điện tháng 12/2026: chỉ số 100.000 → 300.000',
                    'quantity': '200.000',
                    'unit': 'kWh',
                    'unitPrice': '3000.0000',
                    'amount': '600000',
                    'utilityReadingId': '55',
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/payments')) {
          postedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': _paymentJson(
                id: '201',
                reference: postedBody!['reference'] as String,
              ),
            }),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/payments/201')) {
          return http.Response(
            jsonEncode({
              'data': _paymentJson(
                id: '201',
                reference: (postedBody?['reference'] as String?) ?? 'BM_TEST_1',
              ),
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });

      final apiClient = await _loggedInClient(mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BillingTab(apiClient: apiClient)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hóa đơn & Thanh toán'), findsOneWidget);
      expect(find.text('1.500.000 đ'), findsOneWidget);
      expect(find.text('HD-202612-A101'), findsOneWidget);

      await tester.tap(find.text('HD-202612-A101'));
      await tester.pumpAndSettle();

      expect(find.text('Chi tiết các khoản phí'), findsOneWidget);
      expect(find.text('Phí quản lý'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Tiền điện'), 120);
      expect(find.text('Tiền điện'), findsOneWidget);
      expect(find.text('Thanh toán 1.500.000 đ'), findsOneWidget);

      await tester.tap(find.text('Thanh toán 1.500.000 đ'));
      await tester.pumpAndSettle();

      expect(find.text('Tạo yêu cầu thanh toán'), findsOneWidget);
      await tester.tap(find.text('Xác nhận tạo'));
      await tester.pumpAndSettle();

      expect(postedBody, isNotNull);
      expect(postedBody!['method'], 'BANK_TRANSFER');
      expect((postedBody!['allocations'] as List).first['invoiceId'], '101');
      expect((postedBody!['allocations'] as List).first['amount'], '1500000');

      expect(find.text('Chi tiết thanh toán'), findsOneWidget);
      expect(find.text('Hướng dẫn chuyển khoản'), findsOneWidget);
      expect(find.text('Hủy yêu cầu thanh toán'), findsOneWidget);
    },
  );

  testWidgets('PaymentDetailScreen cancels a pending payment', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var cancelled = false;
    final mockClient = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path.endsWith('/payments/201')) {
        return http.Response(
          jsonEncode({
            'data': _paymentJson(
              id: '201',
              reference: 'BM_INV101_TEST',
              status: cancelled ? 'CANCELLED' : 'PENDING',
            ),
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/payments/201/cancel')) {
        cancelled = true;
        return http.Response(
          jsonEncode({
            'data': _paymentJson(
              id: '201',
              reference: 'BM_INV101_TEST',
              status: 'CANCELLED',
            ),
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
    });

    final apiClient = await _loggedInClient(mockClient);

    await tester.pumpWidget(
      MaterialApp(
        home: PaymentDetailScreen(apiClient: apiClient, paymentId: '201'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chờ xác nhận'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final cancel = find.text('Hủy yêu cầu thanh toán');
    await tester.scrollUntilVisible(cancel, 180);
    await tester.tap(cancel);
    await tester.pumpAndSettle();

    expect(find.text('Hủy yêu cầu thanh toán?'), findsOneWidget);
    await tester.tap(find.text('Hủy giao dịch'));
    await tester.pumpAndSettle();

    expect(cancelled, isTrue);
    final cancelledStatus = find.text('Đã hủy');
    await tester.scrollUntilVisible(cancelledStatus, -180);
    expect(cancelledStatus, findsOneWidget);
    expect(find.text('Hủy yêu cầu thanh toán'), findsNothing);
  });

  testWidgets('ResidentHomeScreen utility tile opens Hóa đơn tab', (
    WidgetTester tester,
  ) async {
    final mockClient = MockClient((request) async {
      if (request.url.path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/announcements') ||
          request.url.path.endsWith('/invoices') ||
          request.url.path.endsWith('/payments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
    });

    final apiClient = await _loggedInClient(mockClient);

    await tester.pumpWidget(
      MaterialApp(home: ResidentHomeScreen(apiClient: apiClient)),
    );
    await tester.pumpAndSettle();

    final billingTileFinder = find.text('Hóa đơn').first;
    await tester.scrollUntilVisible(
      billingTileFinder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(billingTileFinder);
    await tester.pumpAndSettle();

    expect(find.text('Hóa đơn & Thanh toán'), findsOneWidget);
  });
}
