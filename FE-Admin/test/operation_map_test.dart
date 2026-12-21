import 'dart:convert';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/features/admin/admin_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('parking management owns the interactive basement map', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var requests = 0;
    final httpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/operation-map/floors/6/layout')) {
        return http.Response('{"data":{"apartments":[],"devices":[]}}', 200);
      }
      if (!path.endsWith('/operation-map/basements')) {
        return http.Response('{"data":[]}', 200);
      }
      requests++;
      final data = [
        for (final (floor, capacity) in [('B1', 78), ('B2', 78), ('B3', 75)])
          {
            'floor': floor,
            'capacity': capacity,
            'status': 'ACTIVE',
            'occupied': requests == 1 ? 4 : 0,
            'unassigned': requests == 1 ? 1 : 0,
            'spaces': [
              for (var i = 1; i <= capacity; i++)
                {
                  'code': 'C${i.toString().padLeft(2, '0')}',
                  'x': 111,
                  'y': 48,
                  'status': switch (i) {
                    1 || 3 when requests == 1 => 'OCCUPIED',
                    2 => 'OUT_OF_SERVICE',
                    _ => 'UNRECORDED',
                  },
                  'licensePlate': switch (i) {
                    1 when requests == 1 => '30A12345',
                    3 when requests == 1 => '30A54321',
                    _ => null,
                  },
                  'session': switch (i) {
                    1 when requests == 1 => {
                      'id': '201',
                      'vehicleType': 'CAR',
                      'brand': 'Toyota',
                      'color': 'Trắng',
                      'entryTime': '2026-11-30T23:30:00Z',
                      'checkedInBy': 'Bảo vệ ca sáng',
                      'ticket': {'code': 'MONTHLY', 'name': 'Vé tháng'},
                      'registration': {
                        'apartmentNumber': 'A0601',
                        'registeredBy': 'Nguyễn Minh Hùng',
                      },
                      'monthlyPass': {
                        'passNumber': 'VT-202612-000001',
                        'validFrom': '2026-11-30T17:00:00Z',
                        'validUntil': '2026-12-31T17:00:00Z',
                        'status': 'ACTIVE',
                      },
                    },
                    3 when requests == 1 => {
                      'id': '202',
                      'vehicleType': 'CAR',
                      'brand': null,
                      'color': null,
                      'entryTime': '2026-11-30T23:40:00Z',
                      'checkedInBy': 'Bảo vệ ca sáng',
                      'ticket': {'code': 'TRIP_CAR', 'name': 'Vé lượt ô tô'},
                      'registration': null,
                      'monthlyPass': null,
                    },
                    _ => null,
                  },
                },
            ],
          },
      ];
      return http.Response(
        jsonEncode({'data': data}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AdminShell(
          apiClient: ApiClient(session: AuthSession(), httpClient: httpClient),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bản đồ vận hành'));
    await tester.pumpAndSettle();
    expect(find.text('Mặt bằng chung cư'), findsOneWidget);
    expect(find.text('Tầng 06'), findsWidgets);
    expect(find.text('Hầm B1'), findsNothing);
    expect(find.text('Bản đồ hầm xe'), findsNothing);

    await tester.tap(find.text('Quản lý Gửi xe'));
    await tester.pumpAndSettle();
    expect(requests, 0);
    await tester.tap(find.text('Bản đồ hầm xe'));
    await tester.pumpAndSettle();
    expect(find.text('Ô trên sơ đồ B1'), findsOneWidget);
    expect(find.text('78 ô tô'), findsOneWidget);
    expect(find.text('Sảnh thang máy'), findsOneWidget);
    expect(find.text('Xe đạp'), findsWidgets);
    expect(find.text('C78'), findsOneWidget);
    expect(find.text('C79'), findsNothing);
    expect(
      tester.getCenter(find.text('C02')).dy,
      greaterThan(tester.getCenter(find.text('C01')).dy),
    );
    expect(
      tester.getCenter(find.text('C58')).dy,
      greaterThan(tester.getCenter(find.text('Sảnh thang máy')).dy),
    );
    expect(find.text('Sơ đồ quy ước'), findsNothing);
    expect(find.text('Chỉ dẫn'), findsNothing);
    expect(find.text('Tổng quan mặt bằng'), findsNothing);
    expect(find.text('Hầm B2'), findsOneWidget);
    await tester.tap(find.text('Hầm B2'));
    await tester.pumpAndSettle();
    expect(find.text('Ô trên sơ đồ B2'), findsOneWidget);
    expect(find.text('78 ô tô'), findsOneWidget);
    expect(find.text('Xe đạp'), findsNothing);
    tester.view.physicalSize = const Size(900, 880);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hầm B3'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('Ô trên sơ đồ B3'), findsOneWidget);
    expect(find.text('75 ô tô'), findsOneWidget);
    expect(find.text('C75'), findsOneWidget);
    expect(find.text('C76'), findsNothing);
    expect(find.textContaining('Sức chứa trong hệ thống'), findsNothing);
    expect(find.text('1 xe ở ô ngoài sơ đồ'), findsOneWidget);
    expect(find.text('1 xe chưa gán ô'), findsOneWidget);

    await tester.tap(find.text('C01'));
    await tester.pumpAndSettle();
    expect(find.text('Ô C01 · Hầm B3'), findsOneWidget);
    expect(find.text('Ô tô biển số 30A-123.45'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('Trắng'), findsOneWidget);
    expect(find.text('A0601'), findsOneWidget);
    expect(find.text('Nguyễn Minh Hùng'), findsOneWidget);
    expect(find.text('Vé tháng'), findsOneWidget);
    expect(find.text('#201'), findsOneWidget);
    expect(find.text('06:30 · 01/12/2026'), findsOneWidget);
    expect(find.text('Thời gian đã đỗ'), findsOneWidget);
    expect(find.text('Bảo vệ ca sáng'), findsOneWidget);
    expect(find.text('VT-202612-000001'), findsOneWidget);
    expect(find.text('00:00 · 01/01/2027'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('C03'));
    await tester.pumpAndSettle();
    expect(find.text('Ô tô biển số 30A-543.21'), findsOneWidget);
    expect(find.text('Vé lượt ô tô'), findsOneWidget);
    expect(find.text('Chưa có thông tin'), findsWidgets);
    expect(find.text('Mã vé tháng'), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Làm mới trạng thái ô đỗ'));
    await tester.pumpAndSettle();
    expect(requests, 2);
    await tester.tap(find.text('C01'));
    await tester.pumpAndSettle();
    expect(find.text('Ô tô biển số 30A-123.45'), findsNothing);
    expect(find.text('Toyota'), findsNothing);
    expect(find.text('Mã vé tháng'), findsNothing);
    expect(find.text('Ô C01 · Hầm B3'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Khu đỗ & Lượt xe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bản đồ hầm xe'));
    await tester.pumpAndSettle();
    expect(requests, 3);
    expect(find.text('Ô trên sơ đồ B3'), findsOneWidget);
    expect(find.text('1 xe ở ô ngoài sơ đồ'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
