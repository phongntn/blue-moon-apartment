import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';
import 'package:blue_moon_apt/features/requests/request_list_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Từ chối requests only REJECTED service requests', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final queries = <Map<String, String>>[];
    final api = ApiClient(
      session: AuthSession(),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/service-requests');
        queries.add(request.url.queryParameters);
        return http.Response('{"data":[]}', 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RequestListScreen(apiClient: api, apartments: const []),
      ),
    );
    await tester.pumpAndSettle();

    final rejected = find.widgetWithText(ChoiceChip, 'Từ chối');
    await tester.scrollUntilVisible(rejected, 160);
    await tester.tap(rejected);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(rejected).selected, isTrue);
    expect(queries, [
      <String, String>{},
      {'status': 'REJECTED'},
    ]);
  });
}
