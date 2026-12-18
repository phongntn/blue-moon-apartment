import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/announcements/announcements_tab.dart';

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
    'AnnouncementsTab displays payment due alerts, marks read on tap, and opens invoice detail',
    (WidgetTester tester) async {
      Map<String, dynamic>? patchBody;
      int? latestUnreadCount;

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
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '50',
                  'type': 'PAYMENT_DUE',
                  'title': 'Nhắc hạn thanh toán',
                  'message': 'Mở hóa đơn để xem số tiền còn phải thanh toán.',
                  'severity': 'INFO',
                  'invoiceId': '101',
                  'dueDate': '2026-12-15',
                  'deliveredAt': '2026-12-16T01:00:00.000Z',
                  'readAt': null,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'PATCH' && path.endsWith('/alerts/50/receipt')) {
          patchBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'id': '50',
                'readAt': '2026-12-18T02:30:00.000Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/invoices/101')) {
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

        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnnouncementsTab(
              apiClient: _loggedInClient(mockClient),
              onUnreadCountChanged: (count) => latestUnreadCount = count,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nhắc hạn (1)'), findsOneWidget);
      expect(latestUnreadCount, 1);

      await tester.tap(find.text('Nhắc hạn (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Nhắc hạn thanh toán'), findsOneWidget);
      expect(find.text('Chưa đọc'), findsOneWidget);

      await tester.tap(find.text('Nhắc hạn thanh toán'));
      await tester.pumpAndSettle();

      expect(patchBody, {'read': true});
      expect(latestUnreadCount, 0);
      expect(find.text('HD-202612-A101'), findsOneWidget);
    },
  );
}
