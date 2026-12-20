import 'dart:convert';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/apartments/apartment_detail_screen.dart';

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
    'ApartmentDetailScreen loads and renders apartment status history tab',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final scopes = <String?>[];
      final mockClient = MockClient((request) async {
        final path = request.url.path;

        if (request.method == 'GET' && path.endsWith('/apartments/1')) {
          return http.Response(
            jsonEncode({
              'data': {
                'id': '1',
                'apartmentNumber': 'A101',
                'floorNumber': 1,
                'area': '75.5',
                'bedroomCount': 2,
                'saleStatus': 'SOLD',
                'handoverStatus': 'HANDED_OVER',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' &&
            path.endsWith('/apartments/1/residencies')) {
          scopes.add(request.url.queryParameters['scope']);
          return http.Response(
            jsonEncode({'data': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' &&
            path.endsWith('/apartments/1/status-history')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '9',
                  'changeType': 'HANDOVER',
                  'previousStatus': 'NOT_HANDED_OVER',
                  'newStatus': 'HANDED_OVER',
                  'changedAt': '2026-12-05T03:00:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ApartmentDetailScreen(
            apiClient: _loggedInClient(mockClient),
            apartmentId: '1',
            apartmentTitle: 'A101',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final historyTab = find.text('Lịch sử cư trú');
      final paragraph = tester.renderObject<RenderParagraph>(historyTab);
      expect(paragraph.didExceedMaxLines, isFalse);
      await tester.tap(historyTab);
      await tester.pumpAndSettle();
      expect(scopes, ['current', 'all']);
      expect(tester.takeException(), isNull);

      expect(find.text('Trạng thái'), findsOneWidget);
      await tester.tap(find.text('Trạng thái'));
      await tester.pumpAndSettle();

      expect(find.text('Trạng thái bàn giao'), findsOneWidget);
      expect(
        find.textContaining('Chưa bàn giao → Đã bàn giao'),
        findsOneWidget,
      );
    },
  );
}
