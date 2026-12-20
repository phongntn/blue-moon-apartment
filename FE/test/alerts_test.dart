import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/announcements/announcements_tab.dart';
import 'package:blue_moon_apt/features/home/resident_home_screen.dart';

Map<String, dynamic> _paymentAlertJson({String? readAt}) => {
  'id': '50',
  'type': 'PAYMENT_DUE',
  'title': 'Nhắc hạn thanh toán',
  'message': 'Mở hóa đơn để xem số tiền còn phải thanh toán.',
  'severity': 'INFO',
  'invoiceId': '101',
  'dueDate': '2026-12-15',
  'deliveredAt': '2026-12-16T01:00:00.000Z',
  'readAt': readAt,
};

http.Response _jsonResponse(Map<String, dynamic> data, [int status = 200]) =>
    http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

ApiClient _loggedInClient(MockClient mockClient) {
  final session = AuthSession()
    ..save(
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
  testWidgets(
    'Resident inbox shares its unread badge and opens an invoice only once',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, dynamic>? patchBody;
      var listCalls = 0;
      var patchCalls = 0;
      var invoiceCalls = 0;
      final receipt = Completer<void>();

      final mockClient = MockClient((request) async {
        final path = request.url.path;

        if (request.method == 'GET' && path.endsWith('/announcements')) {
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/alerts')) {
          listCalls++;
          return _jsonResponse({
            'data': [_paymentAlertJson()],
          });
        }

        if (request.method == 'PATCH' && path.endsWith('/alerts/50/receipt')) {
          patchCalls++;
          patchBody = jsonDecode(request.body) as Map<String, dynamic>;
          await receipt.future;
          return http.Response(
            jsonEncode({
              'data': {'id': '50', 'readAt': '2026-12-18T02:30:00.000Z'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/invoices/101')) {
          invoiceCalls++;
          return http.Response(
            jsonEncode({
              'data': {
                'id': '101',
                'invoiceNumber': 'HD-202612-A101',
                'apartmentId': '1',
                'apartmentNumber': 'A101',
                'period': '2026-12',
                'status': 'ISSUED',
                'issuedAt': '2026-12-01T08:00:00.000Z',
                'issuedBy': {'id': '1', 'displayName': 'BQL Blue Moon'},
                'dueDate': '2026-12-15',
                'totalAmount': '1500000',
                'paidAmount': '0',
                'outstandingAmount': '1500000',
                'pendingAmount': '0',
                'payableAmount': '1500000',
                'paymentStatus': 'UNPAID',
                'lines': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/apartments')) {
          return _jsonResponse({'data': []});
        }
        return _jsonResponse({}, 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ResidentHomeScreen(apiClient: _loggedInClient(mockClient)),
        ),
      );
      await tester.pumpAndSettle();

      expect(listCalls, 1);
      expect(
        tester
            .widgetList<Badge>(find.byType(Badge))
            .any((badge) => badge.isLabelVisible),
        isTrue,
      );

      await tester.tap(find.text('Thông báo'));
      await tester.pumpAndSettle();
      expect(listCalls, 1);
      await tester.tap(find.text('Nhắc hạn (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Nhắc hạn thanh toán'), findsOneWidget);
      expect(find.text('Chưa đọc'), findsOneWidget);

      await tester.tap(find.text('Nhắc hạn thanh toán'));
      await tester.pump();
      await tester.tap(find.text('Nhắc hạn thanh toán'));
      await tester.pump();
      expect(patchCalls, 1);
      receipt.complete();
      await tester.pumpAndSettle();

      expect(patchBody, {'read': true});
      expect(invoiceCalls, 1);
      expect(find.text('HD-202612-A101'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final home = find.byType(ResidentHomeScreen, skipOffstage: false);
      expect(
        tester
            .widgetList<Badge>(
              find.descendant(
                of: home,
                matching: find.byType(Badge, skipOffstage: false),
                skipOffstage: false,
              ),
            )
            .every((badge) => !badge.isLabelVisible),
        isTrue,
      );
    },
  );

  testWidgets('A withdrawn alert disappears without opening its invoice', (
    WidgetTester tester,
  ) async {
    int? unreadCount;
    var invoiceCalls = 0;
    final mockClient = MockClient((request) async {
      switch (request.url.path) {
        case '/api/v1/announcements':
          return _jsonResponse({'data': []});
        case '/api/v1/alerts':
          return _jsonResponse({
            'data': [_paymentAlertJson()],
          });
        case '/api/v1/alerts/50/receipt':
          return _jsonResponse({
            'error': {
              'code': 'ALERT_NOT_FOUND',
              'message': 'Alert was not found.',
            },
          }, 404);
        case '/api/v1/invoices/101':
          invoiceCalls++;
      }
      return _jsonResponse({}, 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnnouncementsTab(
            apiClient: _loggedInClient(mockClient),
            onUnreadCountChanged: (count) => unreadCount = count,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(unreadCount, 1);
    await tester.tap(find.text('Nhắc hạn (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhắc hạn thanh toán'));
    await tester.pumpAndSettle();
    expect(find.text('Lời nhắc này không còn khả dụng.'), findsOneWidget);
    expect(find.text('Không có nhắc hạn thanh toán'), findsOneWidget);
    expect(unreadCount, 0);
    expect(invoiceCalls, 0);
  });
}
