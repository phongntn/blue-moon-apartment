import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/apartments/apartment_models.dart';
import 'package:blue_moon_apt/features/billing/fee_and_meter_screen.dart';

void main() {
  testWidgets('readings fit narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(
      session: AuthSession(),
      httpClient: MockClient((request) async {
        final data = request.url.path.endsWith('/utility-readings')
            ? [
                {
                  'id': '1',
                  'utilityType': 'ELECTRICITY',
                  'period': '2026-12',
                  'previousReading': '12450',
                  'currentReading': '13025',
                  'consumption': '575',
                  'charge': {'amount': '1257999', 'unitPrice': '2188'},
                },
              ]
            : [];
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FeeAndMeterScreen(
          apiClient: api,
          apartments: [ApartmentSummary(id: '1', apartmentNumber: 'A101')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Điện sinh hoạt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
