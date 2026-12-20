import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_moon_apt/core/api_client.dart';
import 'package:blue_moon_apt/core/auth_session.dart';

http.Response _response(int status, [Object data = const {}]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'Content-Type': 'application/json; charset=utf-8'},
);

http.Response _tokens(String label) => _response(200, {
  'data': {
    'accessToken': '$label-access',
    'refreshToken': '$label-refresh',
    'user': {'id': label, 'username': label, 'role': 'HOMEOWNER'},
  },
});

AuthSession _session() => AuthSession()
  ..accessToken = 'old-access'
  ..refreshToken = 'old-refresh';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('field errors display the contract reason', () async {
    final api = ApiClient(
      session: _session(),
      httpClient: MockClient(
        (_) async => _response(400, {
          'error': {
            'code': 'INVALID_INPUT',
            'message': 'Payment details are invalid.',
            'fields': [
              {'field': 'amount', 'reason': 'INVALID_AMOUNT'},
            ],
          },
        }),
      ),
    );
    await expectLater(
      api.post('/payments'),
      throwsA(
        isA<ApiException>()
            .having(
              (error) => error.fieldError('amount'),
              'field reason',
              'INVALID_AMOUNT',
            )
            .having(
              (error) => error.detailedMessage,
              'details',
              contains('amount: INVALID_AMOUNT'),
            ),
      ),
    );
  });

  test(
    'refresh 503 leaves the session available for another refresh',
    () async {
      final session = _session();
      var unauthorized = 0;
      var refreshes = 0;
      final api = ApiClient(
        session: session,
        onUnauthorized: () => unauthorized++,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            return ++refreshes == 1 ? _response(503) : _tokens('refreshed');
          }
          return _response(
            request.headers['Authorization'] == 'Bearer refreshed-access'
                ? 200
                : 401,
          );
        }),
      );

      await expectLater(
        api.get('/reports'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'refresh status',
            503,
          ),
        ),
      );
      expect(session.accessToken, 'old-access');
      expect(session.refreshToken, 'old-refresh');
      expect(unauthorized, 0);
      await api.get('/reports');
      expect(session.accessToken, 'refreshed-access');
    },
  );

  test('refresh 401 clears the current session once', () async {
    final session = _session();
    var unauthorized = 0;
    var refreshes = 0;
    final api = ApiClient(
      session: session,
      onUnauthorized: () => unauthorized++,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/auth/refresh')) refreshes++;
        return _response(401);
      }),
    );

    await Future.wait([
      expectLater(api.get('/reports'), throwsA(isA<ApiException>())),
      expectLater(api.get('/apartments'), throwsA(isA<ApiException>())),
    ]);
    expect(session.accessToken, isNull);
    expect(session.refreshToken, isNull);
    expect(unauthorized, 1);
    expect(refreshes, 1);
  });

  test(
    'refresh completing after logout cannot restore the old session',
    () async {
      final session = _session();
      final refreshStarted = Completer<void>();
      final refreshResponse = Completer<http.Response>();
      final logoutStarted = Completer<void>();
      final logoutResponse = Completer<http.Response>();
      final api = ApiClient(
        session: session,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            refreshStarted.complete();
            return refreshResponse.future;
          }
          if (request.url.path.endsWith('/auth/logout')) {
            expect(jsonDecode(request.body), {'refreshToken': 'old-refresh'});
            logoutStarted.complete();
            return logoutResponse.future;
          }
          return _response(401);
        }),
      );

      final failedRequest = expectLater(
        api.get('/reports'),
        throwsA(isA<ApiException>()),
      );
      await refreshStarted.future;
      final loggingOut = api.logout();
      await logoutStarted.future;
      expect(session.accessToken, isNull);
      refreshResponse.complete(_tokens('stale'));
      await failedRequest;
      logoutResponse.complete(http.Response('', 204));
      await loggingOut;
      expect(session.accessToken, isNull);
      expect(session.refreshToken, isNull);
      final restored = AuthSession();
      await restored.restore();
      expect(restored.accessToken, isNull);
    },
  );

  test('late 401 from a previous login leaves the new login alone', () async {
    final session = _session();
    final oldRequest = Completer<http.Response>();
    var refreshes = 0;
    var unauthorized = 0;
    final api = ApiClient(
      session: session,
      onUnauthorized: () => unauthorized++,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) return _tokens('new');
        if (request.url.path.endsWith('/auth/refresh')) refreshes++;
        return oldRequest.future;
      }),
    );

    final failedRequest = expectLater(
      api.get('/reports'),
      throwsA(isA<ApiException>()),
    );
    await api.login(username: 'new', password: 'test');
    oldRequest.complete(_response(401));
    await failedRequest;
    expect(session.accessToken, 'new-access');
    expect(session.refreshToken, 'new-refresh');
    expect(unauthorized, 0);
    expect(refreshes, 0);
  });

  test(
    'a late 401 in the same session retries with the rotated token',
    () async {
      final session = _session();
      final delayed = Completer<http.Response>();
      var refreshes = 0;
      final api = ApiClient(
        session: session,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            refreshes++;
            return _tokens('refreshed');
          }
          if (request.headers['Authorization'] == 'Bearer refreshed-access') {
            return _response(200);
          }
          if (request.url.path.endsWith('/slow')) return delayed.future;
          return _response(401);
        }),
      );

      final slowRequest = api.get('/slow');
      await api.get('/fast');
      delayed.complete(_response(401));
      await slowRequest;
      expect(session.accessToken, 'refreshed-access');
      expect(refreshes, 1);
    },
  );

  test('old refresh finishing does not detach the new login refresh', () async {
    final session = _session();
    final oldRefreshStarted = Completer<void>();
    final oldRefresh = Completer<http.Response>();
    final newRefreshStarted = Completer<void>();
    final newRefresh = Completer<http.Response>();
    var newRefreshCalls = 0;
    final api = ApiClient(
      session: session,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) return _tokens('new');
        if (request.url.path.endsWith('/auth/refresh')) {
          if (jsonDecode(request.body)['refreshToken'] == 'old-refresh') {
            oldRefreshStarted.complete();
            return oldRefresh.future;
          }
          newRefreshCalls++;
          if (!newRefreshStarted.isCompleted) newRefreshStarted.complete();
          return newRefresh.future;
        }
        return _response(
          request.headers['Authorization'] == 'Bearer refreshed-access'
              ? 200
              : 401,
        );
      }),
    );

    final failedRequest = expectLater(
      api.get('/old'),
      throwsA(isA<ApiException>()),
    );
    await oldRefreshStarted.future;
    await api.login(username: 'new', password: 'test');
    final firstRequest = api.get('/new');
    await newRefreshStarted.future;
    oldRefresh.complete(_tokens('stale'));
    await failedRequest;
    expect(session.accessToken, 'new-access');
    final secondRequest = api.get('/newer');
    await Future<void>.delayed(Duration.zero);
    newRefresh.complete(_tokens('refreshed'));
    await Future.wait([firstRequest, secondRequest]);
    expect(session.accessToken, 'refreshed-access');
    expect(newRefreshCalls, 1);
  });
}
