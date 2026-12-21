import 'package:fire_alert_ui/fire_alert_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

FireAlert simulatedAlert(String id, String location) => FireAlert(
  id: id,
  eventReference: 'SIM-$id',
  sourceReference: 'BC-06-$id',
  location: location,
  detectedAt: DateTime.utc(2026, 12, 20, 17),
  isSimulated: true,
  title: 'Báo cháy mô phỏng',
  message: 'Sự kiện mô phỏng cảnh báo cháy.',
);

void main() {
  testWidgets('resident sees new alerts and keeps a banner until resolved', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = ChangeNotifier();
    var active = [simulatedAlert('1', 'Hành lang tầng 6')];
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => FireAlertOverlay(
          child: child!,
          sessionChanges: session,
          sessionKey: () => 'resident',
          loadAlerts: () async => active,
          refreshInterval: const Duration(seconds: 1),
        ),
        home: const Scaffold(body: Text('Cư dân')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng'), findsOneWidget);
    expect(find.text('Vị trí: Hành lang tầng 6'), findsOneWidget);
    expect(find.text('Tắt báo cháy'), findsNothing);

    await tester.tap(find.text('Đã xem'));
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng · 1 sự kiện'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Đã xem'), findsNothing);

    active = [...active, simulatedAlert('2', 'Sảnh tầng 7')];
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Vị trí: Sảnh tầng 7'), findsOneWidget);
    active = [];
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng'), findsNothing);
    expect(find.text('Xem'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });

  testWidgets('admin confirms resolution and logout clears warning UI', (
    tester,
  ) async {
    final session = ChangeNotifier();
    String? user = 'admin';
    var active = [simulatedAlert('1', 'Hành lang tầng 6')];
    final resolved = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => FireAlertOverlay(
          child: child!,
          sessionChanges: session,
          sessionKey: () => user,
          loadAlerts: () async => active,
          resolveAlert: (id) async {
            resolved.add(id);
            active = active.where((alert) => alert.id != id).toList();
          },
          refreshInterval: const Duration(seconds: 1),
        ),
        home: const Scaffold(body: Text('BQL')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tắt báo cháy'));
    await tester.pumpAndSettle();
    expect(resolved, isEmpty);
    await tester.tap(find.text('Xác nhận tắt'));
    await tester.pumpAndSettle();
    expect(resolved, ['1']);
    expect(find.text('Cảnh báo cháy mô phỏng'), findsNothing);

    active = [simulatedAlert('2', 'Hành lang tầng 7')];
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Vị trí: Hành lang tầng 7'), findsOneWidget);
    user = null;
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Cảnh báo cháy mô phỏng'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });
}
