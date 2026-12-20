import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/apartments/apartment_models.dart';
import 'package:blue_moon_apt/features/requests/request_list_screen.dart';

ApiClient _loggedInClient(MockClient mockClient) {
  final session = AuthSession()
    ..save(
      token: 'acc-1',
      refresh: 'ref-1',
      currentUser: AuthUser(
        id: '2',
        username: 'hung',
        displayName: 'Nguyễn Văn Hùng',
        role: 'HOMEOWNER',
      ),
    );
  return ApiClient(
    session: session,
    httpClient: mockClient,
    baseUrl: 'http://127.0.0.1:3000/api/v1',
  );
}

List<ApartmentSummary> _sampleApartments() => [
  ApartmentSummary(
    id: '301',
    apartmentNumber: 'A101',
    floorNumber: 1,
    area: '75.5',
  ),
];

Map<String, dynamic> _requestJson({
  required String id,
  required String requestNumber,
  required String title,
  String status = 'NEW',
  String? description,
  List<dynamic> history = const [],
}) {
  return {
    'id': id,
    'requestNumber': requestNumber,
    'title': title,
    'status': status,
    'category': {
      'id': '1',
      'code': 'MAINTENANCE',
      'name': 'Bảo trì & Sửa chữa',
      'description': 'Sự cố kỹ thuật trong tòa nhà',
    },
    'apartmentId': '301',
    'apartmentNumber': 'A101',
    'submittedBy': {
      'id': '2',
      'displayName': 'Nguyễn Văn Hùng',
      'role': 'HOMEOWNER',
    },
    'submittedAt': '2026-12-10T08:00:00.000Z',
    'lastUpdatedAt': '2026-12-10T08:00:00.000Z',
    'closedAt': status == 'CANCELLED' ? '2026-12-10T09:00:00.000Z' : null,
    if (description != null) 'description': description,
    if (history.isNotEmpty) 'history': history,
  };
}

void main() {
  testWidgets(
    'Requests flow: list, create new request, view detail, and cancel NEW request',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final requests = List.of([
        _requestJson(
          id: '10',
          requestNumber: 'PA-000010',
          title: 'Hỏng khóa cửa sảnh B',
          status: 'IN_PROGRESS',
        ),
      ]);

      var cancelBody = <String, dynamic>{};

      final mockClient = MockClient((request) async {
        final path = request.url.path;

        if (request.method == 'GET' && path.endsWith('/service-requests')) {
          final statusFilter = request.url.queryParameters['status'];
          final filtered = statusFilter == null
              ? requests
              : requests.where((r) => r['status'] == statusFilter).toList();
          return http.Response(
            jsonEncode({'data': filtered}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/request-categories')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '1',
                  'code': 'MAINTENANCE',
                  'name': 'Bảo trì & Sửa chữa',
                  'description': 'Sự cố kỹ thuật',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'POST' && path.endsWith('/service-requests')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['apartmentId'], '301');
          expect(body['categoryId'], '1');
          final created = _requestJson(
            id: '11',
            requestNumber: 'PA-000011',
            title: body['title'] as String,
            status: 'NEW',
            description: body['description'] as String,
            history: [
              {
                'id': '101',
                'action': 'SUBMITTED',
                'previousStatus': null,
                'newStatus': 'NEW',
                'content': null,
                'recordedAt': '2026-12-10T08:30:00.000Z',
                'recordedBy': {
                  'id': '2',
                  'displayName': 'Nguyễn Văn Hùng',
                  'role': 'HOMEOWNER',
                },
              },
            ],
          );
          requests.insert(0, created);
          return http.Response(
            jsonEncode({'data': created}),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/service-requests/11')) {
          final found = requests.firstWhere((r) => r['id'] == '11');
          return http.Response(
            jsonEncode({'data': found}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'POST' &&
            path.endsWith('/service-requests/11/status')) {
          cancelBody = jsonDecode(request.body) as Map<String, dynamic>;
          final idx = requests.indexWhere((r) => r['id'] == '11');
          final existingHistory = List.of(
            (requests[idx]['history'] as List<dynamic>?) ?? const [],
          );
          final updated = _requestJson(
            id: '11',
            requestNumber: 'PA-000011',
            title: requests[idx]['title'] as String,
            status: 'CANCELLED',
            description: requests[idx]['description'] as String?,
            history: [
              ...existingHistory,
              {
                'id': '102',
                'action': 'STATUS_CHANGED',
                'previousStatus': 'NEW',
                'newStatus': 'CANCELLED',
                'content': null,
                'recordedAt': '2026-12-10T09:00:00.000Z',
                'recordedBy': {
                  'id': '2',
                  'displayName': 'Nguyễn Văn Hùng',
                  'role': 'HOMEOWNER',
                },
              },
            ],
          );
          requests[idx] = updated;
          return http.Response(
            jsonEncode({'data': updated}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: RequestListScreen(
            apiClient: _loggedInClient(mockClient),
            apartments: _sampleApartments(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hỏng khóa cửa sảnh B'), findsOneWidget);

      await tester.tap(find.text('Gửi phản ánh'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tiêu đề phản ánh *'),
        'Đèn hành lang tầng 1 nhấp nháy',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nội dung chi tiết *'),
        'Đèn trước cửa căn A101 nhấp nháy từ tối qua.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi phản ánh'));
      await tester.pumpAndSettle();

      expect(find.text('Đèn hành lang tầng 1 nhấp nháy'), findsOneWidget);
      expect(find.textContaining('PA-000011 ·'), findsOneWidget);

      await tester.tap(find.text('Đèn hành lang tầng 1 nhấp nháy'));
      await tester.pumpAndSettle();

      expect(
        find.text('Đèn trước cửa căn A101 nhấp nháy từ tối qua.'),
        findsOneWidget,
      );
      expect(find.text('Hủy phản ánh này'), findsOneWidget);

      await tester.ensureVisible(find.text('Hủy phản ánh này'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy phản ánh này'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận hủy'));
      await tester.pumpAndSettle();

      expect(cancelBody['status'], 'CANCELLED');
      expect(cancelBody['expectedStatus'], 'NEW');
      expect(find.text('Đã hủy'), findsOneWidget);
      expect(find.text('Hủy phản ánh này'), findsNothing);
    },
  );
}
