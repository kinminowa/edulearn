import 'dart:convert';
import 'dart:io';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teacher_web/features/connected/teacher_portal.dart';

class _MemoryStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> removeItem({required String key}) async => values.remove(key);
  @override
  Future<void> setItem({required String key, required String value}) async =>
      values[key] = value;
}

void main() {
  late HttpServer server;
  final recover = <Map<String, Object?>>[];
  var status = 200;

  setUpAll(() async {
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decodeStream(request);
      if (request.uri.path == '/auth/v1/recover') {
        recover.add({
          'apikey': request.headers.value('apikey'),
          'redirect_to': request.uri.queryParameters['redirect_to'],
          ...jsonDecode(body) as Map<String, Object?>,
        });
      }
      request.response
        // No keep-alive: an idle client timer would outlive the test.
        ..persistentConnection = false
        ..statusCode = request.uri.path == '/auth/v1/recover' ? status : 200
        ..headers.contentType = ContentType.json
        ..write(status == 429 ? '{"msg":"rate limit"}' : '{}');
      await request.response.close();
    });
    EdulearnBackend.useProject('http://127.0.0.1:${server.port}', 'local-test-key');
    await Supabase.initialize(
      url: 'http://127.0.0.1:${server.port}',
      publishableKey: 'local-test-key',
      authOptions: FlutterAuthClientOptions(
        localStorage: const EmptyLocalStorage(),
        pkceAsyncStorage: _MemoryStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
  });
  tearDownAll(() => server.close(force: true));

  Future<void> pumpLogin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ConnectedTeacherPortal());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  Future<void> forgot(WidgetTester tester) async {
    await tester.tap(find.text('Forgot password?'));
    // Let the real local HTTP round trip finish, then settle the UI.
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      if (find.textContaining('reset').evaluate().isNotEmpty ||
          find.textContaining('Enter your email first').evaluate().isNotEmpty) {
        break;
      }
    }
  }

  testWidgets('teacher login offers forgot password and asks for email first', (
    tester,
  ) async {
    await pumpLogin(tester);
    expect(find.text('Forgot password?'), findsOneWidget);
    await forgot(tester);
    expect(find.textContaining('Enter your email first'), findsOneWidget);
    expect(recover, isEmpty);
  });

  testWidgets('reset link returns to the teacher portal, without revealing accounts', (
    tester,
  ) async {
    recover.clear();
    status = 200;
    await pumpLogin(tester);
    await tester.enterText(find.byType(TextField).first, ' teacher@school.edu.ph ');
    await forgot(tester);
    expect(recover, hasLength(1));
    expect(recover.single['email'], 'teacher@school.edu.ph');
    // The gateway rejects requests without the project key (seen in build 28).
    expect(recover.single['apikey'], 'local-test-key');
    expect(recover.single['redirect_to'] as String, endsWith('/teacher/'));
    // No PKCE: the emailed link must work on any device, e.g. a phone.
    expect(recover.single['code_challenge'], isNull);
    expect(
      find.textContaining('If teacher@school.edu.ph has a teacher account'),
      findsOneWidget,
    );
  });

  testWidgets('an expired reset link explains itself on the sign-in page', (
    tester,
  ) async {
    recover.clear();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The address the page opened with, captured before start-up rewrote it.
    await tester.pumpWidget(
      ConnectedTeacherPortal(
        launchUri: Uri.parse(
          'https://example.test/teacher/#error=access_denied&error_code=otp_expired',
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.text(recoveryLinkFailedMessage), findsOneWidget);
    expect(recover, isEmpty, reason: 'opening a dead link sends no new email');
  });

  testWidgets('rate-limited reset requests explain what to do', (tester) async {
    recover.clear();
    status = 429;
    await pumpLogin(tester);
    await tester.enterText(find.byType(TextField).first, 'teacher@school.edu.ph');
    await forgot(tester);
    expect(find.textContaining('Too many reset requests'), findsOneWidget);
    status = 200;
  });
}
