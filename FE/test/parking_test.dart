import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/apartments/apartment_models.dart';
import 'package:blue_moon_apt/features/parking/parking_screen.dart';

Future<ApiClient> _loggedInClient(MockClient mockClient) async {
  final session = AuthSession();
  await session.save(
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
    id: '1',
    apartmentNumber: 'A101',
    floorNumber: 1,
    area: '75.5',
  ),
];

Map<String, dynamic> _parkingRegistrationJson({
  required String id,
  required String licensePlate,
  String vehicleType = 'CAR',
  String status = 'PENDING',
  String? brand,
  String? color,
  List<dynamic> monthlyPasses = const [],
}) {
  return {
    'id': id,
    'status': status,
    'apartmentId': '1',
    'apartmentNumber': 'A101',
    'vehicle': {
      'licensePlate': licensePlate,
      'vehicleType': vehicleType,
      'brand': brand,
      'color': color,
    },
    'requestedStartDate': '2026-12-15',
    'submittedAt': '2026-12-10T08:00:00.000Z',
    'reviewedAt': status == 'APPROVED' ? '2026-12-10T10:00:00.000Z' : null,
    'reviewNote': status == 'APPROVED' ? 'Đã duyệt hồ sơ xe' : null,
    'monthlyPasses': monthlyPasses,
  };
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Parking flow: displays registrations with monthly pass, parking areas, and creates registration',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final registrations = List.of([
        _parkingRegistrationJson(
          id: '1',
          licensePlate: '29A12345',
          vehicleType: 'CAR',
          status: 'APPROVED',
          brand: 'Toyota Vios',
          color: 'Trắng',
          monthlyPasses: [
            {
              'id': '50',
              'passNumber': 'VT-202612-001',
              'validFrom': '2026-11-30T17:00:00.000Z',
              'validUntil': '2026-12-30T17:00:00.000Z',
              'status': 'ACTIVE',
            },
          ],
        ),
      ]);

      Map<String, dynamic>? submittedPayload;

      final mockClient = MockClient((request) async {
        final path = request.url.path;

        if (request.method == 'GET' &&
            path.endsWith('/parking-registrations')) {
          return http.Response(
            jsonEncode({'data': registrations}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'GET' && path.endsWith('/parking-areas')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': '1',
                  'code': 'B1-CAR',
                  'name': 'Hầm B1 - ô tô',
                  'floor': 'B1',
                  'vehicleType': 'CAR',
                  'status': 'ACTIVE',
                  'capacity': 78,
                  'occupied': 73,
                  'available': 4,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (request.method == 'POST' &&
            path.endsWith('/parking-registrations')) {
          submittedPayload = jsonDecode(request.body) as Map<String, dynamic>;
          final rawPlate = submittedPayload!['licensePlate'] as String;
          final normalizedPlate = rawPlate
              .replaceAll(RegExp(r'[\s\.\-]'), '')
              .toUpperCase();
          final created = _parkingRegistrationJson(
            id: '2',
            licensePlate: normalizedPlate,
            vehicleType: submittedPayload!['vehicleType'] as String,
            status: 'PENDING',
            brand: submittedPayload!['brand'] as String?,
            color: submittedPayload!['color'] as String?,
          );
          registrations.insert(0, created);
          return http.Response(
            jsonEncode({'data': created}),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }

        return http.Response('{}', 404);
      });

      final apiClient = await _loggedInClient(mockClient);

      await tester.pumpWidget(
        MaterialApp(
          home: ParkingScreen(
            apiClient: apiClient,
            apartments: _sampleApartments(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('29A-123.45'), findsOneWidget);
      expect(find.text('Đã duyệt'), findsOneWidget);
      expect(
        find.text('VT-202612-001 (01/12/2026 → 31/12/2026)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Chỗ trống bãi đỗ (1)'));
      await tester.pumpAndSettle();
      expect(find.text('B1-CAR'), findsOneWidget);
      expect(find.text('Hầm B1 - ô tô'), findsOneWidget);
      expect(find.text('Còn trống: 4 chỗ'), findsOneWidget);

      await tester.tap(find.text('Đăng ký & Vé tháng (1)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Đăng ký vé tháng'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng ký gửi ô tô theo tháng'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Biển số xe *'),
        '30a-888.99',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Hãng xe / Dòng xe (tùy chọn)'),
        'Toyota Vios',
      );

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Gửi đăng ký vé tháng'),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(FilledButton, 'Gửi đăng ký vé tháng'),
      );
      await tester.pumpAndSettle();

      expect(submittedPayload?['licensePlate'], '30a-888.99');
      expect(submittedPayload?['vehicleType'], 'CAR');
      expect(find.text('30A-888.99 · Căn A101'), findsOneWidget);
      expect(find.text('Chờ duyệt'), findsOneWidget);
    },
  );
}
