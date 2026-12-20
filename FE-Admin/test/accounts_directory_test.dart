import 'dart:convert';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/features/accounts/accounts_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _account(String id, String status) => {
  'id': id,
  'username': 'owner_$id',
  'displayName': 'Chủ nhà $id',
  'role': 'HOMEOWNER',
  'status': status,
};

http.Response _response(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  testWidgets('Unlock conflict names the requested unlock action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        expect(request.url.path, '/api/v1/accounts/21/status');
        expect(jsonDecode(request.body), {'status': 'ACTIVE'});
        return _response({
          'error': {'code': 'ACCOUNT_STATUS_CONFLICT'},
        }, status: 409);
      }
      return _response({
        'data': [_account('21', 'LOCKED')],
        'meta': {'page': 1, 'pageSize': 20, 'total': 1},
      });
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountsView(
            apiClient: ApiClient(session: AuthSession(), httpClient: client),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở khóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận mở khóa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('không thể mở khóa'), findsOneWidget);
  });

  testWidgets('Unlock reloads the filtered directory and falls back a page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final refreshedQueries = <Map<String, String>>[];
    var unlocked = false;
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        expect(request.url.path, '/api/v1/accounts/21/status');
        expect(jsonDecode(request.body), {'status': 'ACTIVE'});
        unlocked = true;
        return _response({'data': _account('21', 'ACTIVE')});
      }
      expect(request.url.path, '/api/v1/accounts');
      final query = request.url.queryParameters;
      final page = int.parse(query['page']!);
      if (unlocked) refreshedQueries.add(query);
      return _response({
        'data': page == 1
            ? [_account('01', 'LOCKED')]
            : [if (!unlocked) _account('21', 'LOCKED')],
        'meta': {'page': page, 'pageSize': 20, 'total': unlocked ? 20 : 21},
      });
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountsView(
            apiClient: ApiClient(session: AuthSession(), httpClient: client),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final search = find.widgetWithText(
      TextField,
      'Từ khóa (username, tên, email)',
    );
    await tester.enterText(search, 'owner');
    await tester.tap(find.text('Trạng thái'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LOCKED').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang sau'));
    await tester.pumpAndSettle();
    expect(find.text('Trang 2 / 2 (21 tài khoản)'), findsOneWidget);

    await tester.tap(find.text('Mở khóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận mở khóa'));
    await tester.pumpAndSettle();

    expect(refreshedQueries, [
      {
        'pageSize': '20',
        'role': 'HOMEOWNER',
        'status': 'LOCKED',
        'q': 'owner',
        'page': '2',
      },
      {
        'pageSize': '20',
        'role': 'HOMEOWNER',
        'status': 'LOCKED',
        'q': 'owner',
        'page': '1',
      },
    ]);
    expect(find.text('Trang 1 / 1 (20 tài khoản)'), findsOneWidget);
    expect(find.text('owner_01'), findsOneWidget);
    expect(find.textContaining('đang ở trạng thái ACTIVE'), findsOneWidget);
  });
}
