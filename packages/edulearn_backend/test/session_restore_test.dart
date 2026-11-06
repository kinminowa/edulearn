import 'dart:convert';
import 'dart:io';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = {
    'id': '00000000-0000-4000-8000-000000000001',
    'aud': 'authenticated',
    'role': 'authenticated',
    'created_at': '2026-01-01T00:00:00Z',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
  };
  Map<String, dynamic> session(int expiresAt) => {
    'access_token':
        '${base64Url.encode(utf8.encode('{"alg":"HS256"}'))}.'
        '${base64Url.encode(utf8.encode(jsonEncode({'exp': expiresAt, 'sub': user['id']})))}.test',
    'token_type': 'bearer',
    'refresh_token': 'synthetic-local-test-only',
    'expires_in': 3600,
    'expires_at': expiresAt,
    'user': user,
  };

  for (final scenario in [
    'expired',
    'retryable',
    'revoked',
    'clock-skew',
    'user-unavailable',
    'missing',
    'concurrent',
  ]) {
    test('saved session: $scenario', () async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final paths = <String>[];
      var unavailable = scenario == 'retryable';
      var refreshed = false;
      final listener = server.listen((request) async {
        paths.add(request.uri.path);
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path.endsWith('/token')) {
          refreshed = true;
          if (unavailable) {
            request.response.statusCode = 503;
            request.response.write('{"msg":"Temporarily unavailable"}');
          } else if (scenario == 'revoked') {
            request.response.statusCode = 400;
            request.response.write(
              '{"code":"refresh_token_not_found","msg":"Revoked"}',
            );
          } else {
            request.response.write(
              jsonEncode(
                session(DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600),
              ),
            );
          }
        } else if (request.uri.path.endsWith('/user')) {
          if (scenario == 'clock-skew' && !refreshed) {
            request.response.statusCode = 401;
            request.response.write('{"msg":"Expired JWT"}');
          } else if (scenario == 'user-unavailable') {
            request.response.statusCode = 503;
            request.response.write('{"msg":"Temporarily unavailable"}');
          } else {
            request.response.write(jsonEncode(user));
          }
        } else {
          request.response.statusCode = 204;
        }
        await request.response.close();
      });
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'local-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      try {
        // Seed the persisted state exactly as Flutter startup does, without an
        // automatic refresh concealing the ordering defect being tested.
        if (scenario == 'missing') {
          expect(await restoreBackendSession(client), isFalse);
          expect(paths, isEmpty);
          return;
        }
        final unexpired = ['clock-skew', 'user-unavailable'].contains(scenario);
        await client.auth.setInitialSession(
          jsonEncode(
            session(
              unexpired
                  ? DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600
                  : 1,
            ),
          ),
        );
        if (scenario == 'user-unavailable') {
          await expectLater(
            restoreBackendSession(client),
            throwsA(isA<AuthRetryableFetchException>()),
          );
          expect(client.auth.currentSession, isNotNull);
          expect(paths, isNot(contains('/auth/v1/logout')));
          return;
        }
        if (scenario == 'concurrent') {
          expect(
            await Future.wait([
              restoreBackendSession(client),
              restoreBackendSession(client),
            ]),
            [true, true],
          );
          expect(paths.where((path) => path == '/auth/v1/token').length, 1);
          return;
        }
        if (unavailable) {
          await expectLater(
            restoreBackendSession(client),
            throwsA(isA<AuthRetryableFetchException>()),
          );
          expect(client.auth.currentSession, isNotNull);
          unavailable = false;
          paths.clear();
        }
        expect(await restoreBackendSession(client), scenario != 'revoked');
        expect(
          paths.first,
          scenario == 'clock-skew' ? '/auth/v1/user' : '/auth/v1/token',
        );
        expect(paths.where((path) => path == '/auth/v1/token').length, 1);
        if (scenario == 'revoked') {
          expect(client.auth.currentSession, isNull);
          expect(paths, isNot(contains('/auth/v1/user')));
          expect(paths, isNot(contains('/auth/v1/logout')));
        } else {
          expect(paths, contains('/auth/v1/user'));
          expect(client.auth.currentSession!.isExpired, isFalse);
        }
      } finally {
        await client.dispose();
        await listener.cancel();
        await server.close(force: true);
        HttpOverrides.global = previousOverrides;
      }
    });
  }

  /// Runs [body] against a local auth server whose responses come from
  /// [respond]; returning null drops the connection, like a phone offline.
  Future<void> withAuthServer(
    Future<(int, Object)?> Function(String path) respond,
    Future<void> Function(SupabaseClient client, List<String> paths) body,
  ) async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final paths = <String>[];
    final listener = server.listen((request) async {
      paths.add(request.uri.path);
      final reply = await respond(request.uri.path);
      if (reply == null) {
        (await request.response.detachSocket()).destroy();
        return;
      }
      request.response
        ..statusCode = reply.$1
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(reply.$2));
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      await body(client, paths);
    } finally {
      await client.dispose();
      await listener.cancel();
      await server.close(force: true);
      HttpOverrides.global = previousOverrides;
    }
  }

  int inAnHour() => DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;

  test('saved session: offline at launch, then reconnected', () async {
    var offline = true;
    await withAuthServer(
      (path) async {
        if (offline) return null;
        if (path.endsWith('/token')) return (200, session(inAnHour()));
        if (path.endsWith('/user')) return (200, user);
        return (204, {});
      },
      (client, paths) async {
        await client.auth.setInitialSession(jsonEncode(session(1)));
        final clock = Stopwatch()..start();
        await expectLater(
          restoreBackendSession(client),
          throwsA(isA<AuthRetryableFetchException>()),
        );
        // Retry is offered within the budget, not after the SDK's ~10 s of
        // background retries (measured 12 s before the budget existed).
        expect(
          clock.elapsed,
          lessThan(restoreRefreshBudget + const Duration(seconds: 2)),
        );
        // Offline must never cost the student their saved sign-in.
        expect(client.auth.currentSession, isNotNull);
        expect(paths, isNot(contains('/auth/v1/logout')));
        offline = false;
        expect(await restoreBackendSession(client), isTrue);
        expect(client.auth.currentSession!.isExpired, isFalse);
      },
    );
  });

  test('saved session: account deleted after a successful refresh', () async {
    await withAuthServer(
      (path) async {
        if (path.endsWith('/token')) return (200, session(inAnHour()));
        // A deleted account is rejected everywhere, including sign-out.
        return (403, {'code': 'user_not_found', 'msg': 'User not found'});
      },
      (client, paths) async {
        await client.auth.setInitialSession(jsonEncode(session(1)));
        expect(await restoreBackendSession(client), isFalse);
        expect(client.auth.currentSession, isNull);
        // Refreshed once; no second refresh loop for a missing account.
        expect(paths.where((p) => p == '/auth/v1/token').length, 1);
      },
    );
  });

  test('saved session: clock-skew retry finds a revoked refresh token', () async {
    await withAuthServer(
      (path) async {
        if (path.endsWith('/user')) return (401, {'msg': 'Expired JWT'});
        if (path.endsWith('/token')) {
          return (400, {'code': 'refresh_token_not_found', 'msg': 'Revoked'});
        }
        return (204, {});
      },
      (client, paths) async {
        await client.auth.setInitialSession(jsonEncode(session(inAnHour())));
        expect(await restoreBackendSession(client), isFalse);
        expect(client.auth.currentSession, isNull);
        expect(paths, ['/auth/v1/user', '/auth/v1/token']);
      },
    );
  });
}
