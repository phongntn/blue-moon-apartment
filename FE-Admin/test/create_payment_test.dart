import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/features/billing/billing_modals.dart';
import 'package:blue_moon_admin/features/billing/billing_models.dart';

void main() {
  testWidgets('single payment rejects amounts over payableAmount locally', (
    tester,
  ) async {
    final amounts = <String>[];
    final api = ApiClient(
      session: AuthSession(),
      httpClient: MockClient((req) async {
        expect(req.url.path, '/api/v1/payments');
        amounts.add(jsonDecode(req.body)['allocations'][0]['amount'] as String);
        return http.Response('{}', 400);
      }),
    );
    final invoice = InvoiceSummary.fromJson({
      'id': '1',
      'invoiceNumber': 'HD-1',
      'period': '2026-12',
      'status': 'ISSUED',
      'dueDate': '2026-12-30',
      'totalAmount': '30000',
      'paidAmount': '0',
      'outstandingAmount': '30000',
      'pendingAmount': '20000',
      'payableAmount': '10000',
      'paymentStatus': 'UNPAID',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CreatePaymentModal(apiClient: api, invoice: invoice),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, '10001');
    await tester.tap(find.text('Tạo giao dịch'));
    await tester.pumpAndSettle();
    expect(amounts, isEmpty);
    expect(find.textContaining('vượt mức còn có thể thu'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '10000');
    await tester.tap(find.text('Tạo giao dịch'));
    await tester.pumpAndSettle();
    expect(amounts, ['10000']);
  });
}
