import 'dart:async';
import 'dart:convert';

import 'package:blue_moon_admin/core/api_client.dart';
import 'package:blue_moon_admin/core/auth_session.dart';
import 'package:blue_moon_admin/features/billing/debt_payments_view.dart';
import 'package:blue_moon_admin/features/operations/announcements_view.dart';
import 'package:blue_moon_admin/features/operations/service_requests_view.dart';
import 'package:blue_moon_admin/features/utilities/utility_modals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ApiClient _api(Future<http.Response> Function(http.Request) request) =>
    ApiClient(session: AuthSession(), httpClient: MockClient(request));

Future<void> _open(WidgetTester tester, Widget view) async {
  await tester.binding.setSurfaceSize(const Size(1440, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
  await tester.pumpAndSettle();
}

void main() {
  for (final (action, initialStatus, nextStatus, label, button) in const [
    ('publish', 'DRAFT', 'PUBLISHED', 'đăng', 'Đăng thông báo'),
    ('archive', 'PUBLISHED', 'ARCHIVED', 'lưu trữ', 'Lưu trữ'),
  ]) {
    testWidgets('$action announcement restores the action after a timeout', (
      tester,
    ) async {
      var status = initialStatus;
      var attempts = 0;
      final first = Completer<http.Response>();
      final api = _api((request) async {
        switch (request.url.path) {
          case '/api/v1/apartments':
            return _json({'data': []});
          case '/api/v1/announcements':
            return _json({
              'data': [
                {
                  'id': '1',
                  'title': 'Thông báo thử',
                  'content': 'Nội dung đã lưu',
                  'status': status,
                  'audience': 'ALL',
                  'createdAt': '2026-12-01T08:00:00Z',
                },
              ],
            });
        }
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/announcements/1/$action');
        if (++attempts == 1) return first.future;
        status = nextStatus;
        return _json({'data': {}});
      });
      await _open(tester, AnnouncementsView(apiClient: api));

      final control = action == 'publish'
          ? find.widgetWithText(FilledButton, button)
          : find.widgetWithText(TextButton, button);
      await tester.tap(control);
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(control).onPressed, isNull);
      first.completeError(TimeoutException('mock timeout'));
      await tester.pumpAndSettle();
      expect(
        find.text('Không thể $label thông báo. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.text('Nội dung đã lưu'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(control).onPressed, isNotNull);

      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('$nextStatus · Toàn tòa'), findsOneWidget);
    });
  }

  for (final changeStatus in [true, false]) {
    testWidgets(
      'Service request ${changeStatus ? 'status' : 'reply'} retains input for retry',
      (tester) async {
        const input = 'Đã kiểm tra tại căn hộ';
        final action = changeStatus ? 'status' : 'replies';
        final requests = <Object?>[];
        final detail = <String, Object>{
          'id': '1',
          'requestNumber': 'PA-001',
          'title': 'Kiểm tra thiết bị',
          'status': 'NEW',
          'description': 'Thiết bị không hoạt động',
          'submittedAt': '2026-12-01T08:00:00Z',
          'lastUpdatedAt': '2026-12-01T08:00:00Z',
        };
        final api = _api((request) async {
          switch (request.url.path) {
            case '/api/v1/request-categories':
              return _json({'data': []});
            case '/api/v1/service-requests':
              return _json({
                'data': [detail],
              });
            case '/api/v1/service-requests/1':
              return _json({'data': detail});
          }
          expect(request.method, 'POST');
          expect(request.url.path, '/api/v1/service-requests/1/$action');
          requests.add(jsonDecode(request.body));
          if (requests.length == 1) {
            throw http.ClientException('mock disconnect');
          }
          if (changeStatus && requests.length == 2) {
            return _json({
              'error': {'code': 'STATUS_CHANGED', 'message': 'Status changed'},
            }, status: 409);
          }
          if (changeStatus) detail['status'] = 'IN_PROGRESS';
          return _json({'data': detail});
        });
        await _open(tester, ServiceRequestsView(apiClient: api));
        await tester.tap(find.text('Xem & Xử lý'));
        await tester.pumpAndSettle();

        final field = changeStatus
            ? find.widgetWithText(
                TextField,
                'Ghi chú xử lý (bắt buộc khi Hoàn thành / Từ chối)',
              )
            : find.widgetWithText(
                TextField,
                'Gửi câu trả lời (giữ trạng thái)',
              );
        final control = changeStatus
            ? find.widgetWithText(FilledButton, 'Tiếp nhận (IN_PROGRESS)')
            : find.widgetWithText(OutlinedButton, 'Gửi trả lời');
        await tester.enterText(field, input);
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(
          find.text(
            changeStatus
                ? 'Không thể đổi trạng thái phản ánh. Vui lòng thử lại.'
                : 'Không thể gửi trả lời. Tải lại để kiểm tra trước khi thử lại.',
          ),
          findsOneWidget,
        );
        expect(tester.widget<TextField>(field).controller!.text, input);
        expect(tester.widget<ButtonStyleButton>(control).onPressed, isNotNull);

        await tester.tap(control);
        await tester.pumpAndSettle();
        if (changeStatus) {
          expect(
            find.textContaining('đã bị thay đổi bởi người khác'),
            findsOneWidget,
          );
          expect(tester.widget<TextField>(field).controller!.text, input);
          await tester.tap(find.text('Tải lại'));
          await tester.pumpAndSettle();
          await tester.tap(control);
          await tester.pumpAndSettle();
        }
        final expected = changeStatus
            ? {'status': 'IN_PROGRESS', 'expectedStatus': 'NEW', 'note': input}
            : {'content': input};
        expect(requests, [expected, expected, if (changeStatus) expected]);
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      },
    );
  }

  testWidgets('Payment cancel recovers and the balances distinguish pending', (
    tester,
  ) async {
    var status = 'PENDING';
    var attempts = 0;
    final first = Completer<http.Response>();
    final api = _api((request) async {
      switch (request.url.path) {
        case '/api/v1/invoices':
          return _json({
            'data': [
              {
                'id': '1',
                'invoiceNumber': 'HD-001',
                'apartmentNumber': 'A101',
                'period': '2026-12',
                'status': 'ISSUED',
                'dueDate': '2026-12-30',
                'totalAmount': '9000',
                'paidAmount': '1000',
                'outstandingAmount': '8000',
                'pendingAmount': status == 'PENDING' ? '3000' : '0',
                'payableAmount': status == 'PENDING' ? '5000' : '8000',
                'paymentStatus': 'PARTIAL',
              },
            ],
          });
        case '/api/v1/payments':
          return _json({
            'data': [
              {
                'id': '12',
                'reference': 'TEST-PAYMENT-12',
                'method': 'CASH',
                'status': status,
                'amount': '3000',
                'initiatedAt': '2026-12-01T08:00:00Z',
              },
            ],
          });
      }
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/payments/12/cancel');
      if (++attempts == 1) return first.future;
      status = 'CANCELLED';
      return _json({'data': {}});
    });
    await _open(tester, DebtPaymentsView(apiClient: api));

    Finder summary(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is Column &&
          widget.children.whereType<Text>().any((text) => text.data == label),
    );

    for (final (label, amount) in const [
      ('Công nợ còn lại', '8000 đ'),
      ('Chờ xác nhận', '3000 đ'),
      ('Có thể thu ngay', '5000 đ'),
    ]) {
      expect(
        find.descendant(of: summary(label), matching: find.text(amount)),
        findsOneWidget,
      );
    }

    final cancel = find.widgetWithText(TextButton, 'Hủy');
    Future<void> confirmCancel() async {
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận hủy'));
      await tester.pumpAndSettle();
    }

    await confirmCancel();
    expect(tester.widget<TextButton>(cancel).onPressed, isNull);
    first.completeError(TimeoutException('mock timeout'));
    await tester.pumpAndSettle();
    expect(
      find.text('Không thể hủy giao dịch. Vui lòng thử lại.'),
      findsOneWidget,
    );
    expect(tester.widget<TextButton>(cancel).onPressed, isNotNull);

    await confirmCancel();
    expect(attempts, 2);
    expect(find.text('CANCELLED'), findsWidgets);
    expect(
      find.descendant(
        of: summary('Có thể thu ngay'),
        matching: find.text('8000 đ'),
      ),
      findsOneWidget,
    );
  });

  test('Fee unit validation describes the two contract reasons', () {
    expect(
      describeFieldReason('REQUIRED_FOR_FIRST_RATE'),
      'Cần nhập đơn vị tính khi tạo đơn giá đầu tiên.',
    );
    expect(
      describeFieldReason('DIFFERENT_FROM_CURRENT_RATE'),
      'Đơn vị tính phải khớp với đơn giá hiện tại.',
    );
  });
}
