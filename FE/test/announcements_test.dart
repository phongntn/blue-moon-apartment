import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/announcements/announcements_tab.dart';
import 'package:blue_moon_apt/features/home/resident_home_screen.dart';

Map<String, dynamic> _announcementJson({
  required String id,
  required String title,
  required String content,
  String audience = 'ALL',
  String? readAt,
}) {
  return {
    'id': id,
    'title': title,
    'content': content,
    'status': 'PUBLISHED',
    'audience': audience,
    'apartments': null,
    'createdAt': '2026-12-08T08:00:00.000Z',
    'publishedAt': '2026-12-08T08:30:00.000Z',
    'publishedBy': {'id': '1', 'displayName': 'Ban quản lý Blue Moon'},
    'expiresAt': null,
    'readAt': readAt,
  };
}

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
      'Announcements tab lists items, filters unread, and marks read on detail open',
      (WidgetTester tester) async {
    var readCalled = false;
    int? latestUnreadCount;

    final unreadItem = _announcementJson(
      id: '10',
      title: 'Bảo trì thang máy sảnh A',
      content: 'Thang máy số 2 sẽ tạm dừng bảo trì từ 9h đến 11h sáng mai.',
      audience: 'ALL',
      readAt: null,
    );
    final readItem = _announcementJson(
      id: '11',
      title: 'Thông báo thu phí tháng 12',
      content: 'Quý cư dân vui lòng kiểm tra hóa đơn căn hộ.',
      audience: 'APARTMENTS',
      readAt: '2026-12-08T10:00:00.000Z',
    );

    final mockClient = MockClient((request) async {
      if (request.method == 'GET' && request.url.path.endsWith('/alerts')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '50',
                'type': 'PAYMENT_DUE',
                'invoiceId': '101',
                'title': 'Nhắc hạn thanh toán',
                'message': 'Mở hóa đơn để xem số tiền còn phải thanh toán.',
                'severity': 'INFO',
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
      if (request.method == 'GET' && request.url.path.endsWith('/announcements')) {
        return http.Response(
          jsonEncode({'data': [unreadItem, readItem]}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'GET' &&
          request.url.path.endsWith('/announcements/10')) {
        return http.Response(
          jsonEncode({'data': unreadItem}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/announcements/10/read')) {
        readCalled = true;
        return http.Response(
          jsonEncode({
            'data': _announcementJson(
              id: '10',
              title: 'Bảo trì thang máy sảnh A',
              content:
                  'Thang máy số 2 sẽ tạm dừng bảo trì từ 9h đến 11h sáng mai.',
              audience: 'ALL',
              readAt: '2026-12-09T14:45:00.000Z',
            ),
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

    expect(find.text('Bảo trì thang máy sảnh A'), findsOneWidget);
    expect(find.text('Thông báo thu phí tháng 12'), findsOneWidget);
    expect(find.text('Tất cả (2)'), findsOneWidget);
    expect(find.text('Chưa đọc (1)'), findsOneWidget);
    expect(find.text('Mới'), findsOneWidget);
    expect(latestUnreadCount, 2);

    await tester.tap(find.text('Chưa đọc (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Bảo trì thang máy sảnh A'), findsOneWidget);
    expect(find.text('Thông báo thu phí tháng 12'), findsNothing);

    await tester.tap(find.text('Bảo trì thang máy sảnh A'));
    await tester.pumpAndSettle();

    expect(readCalled, isTrue);
    expect(find.text('Chi tiết thông báo'), findsOneWidget);
    expect(
      find.text('Thang máy số 2 sẽ tạm dừng bảo trì từ 9h đến 11h sáng mai.'),
      findsOneWidget,
    );
    expect(find.text('Đã đọc'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(latestUnreadCount, 1);
    expect(find.text('Chưa đọc (0)'), findsOneWidget);
    expect(find.text('Không có thông báo chưa đọc'), findsOneWidget);
  });

  testWidgets('ResidentHomeScreen opens Thông báo tab and shows empty state',
      (WidgetTester tester) async {
    final mockClient = MockClient((request) async {
      if (request.url.path.endsWith('/apartments')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/announcements')) {
        return http.Response(
          jsonEncode({'data': []}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ResidentHomeScreen(apiClient: _loggedInClient(mockClient)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thông báo'));
    await tester.pumpAndSettle();

    expect(find.text('Thông báo tòa nhà'), findsOneWidget);
    expect(find.text('Chưa có thông báo nào'), findsOneWidget);
  });
}
