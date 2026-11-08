import 'package:admin_web/app/router.dart';
import 'package:admin_web/data/admin_session.dart';
import 'package:admin_web/features/auth/login_screen.dart';
import 'package:admin_web/features/auth/set_password_screen.dart';
import 'package:admin_web/providers/core_providers.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SilentAuth implements FirebaseAuth {
  @override
  Stream<User?> idTokenChanges() => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AdminSession> pumpRouter(WidgetTester tester, {required bool recovering}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = AdminSession(_SilentAuth())
    ..user = const BackendAccount(uid: 'a1', email: 'admin@school.edu.ph')
    ..access = AdminAccess.signedOut
    ..recovering = recovering;
  final container = ProviderContainer(
    overrides: [adminSessionProvider.overrideWithValue(session)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: container.read(routerProvider)),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

void main() {
  testWidgets('a reset link opens only the new-password screen', (tester) async {
    await pumpRouter(tester, recovering: true);
    expect(find.byType(SetPasswordScreen), findsOneWidget);
    expect(find.text('Choose a new password'), findsOneWidget);
  });

  testWidgets('without a reset link, set-password is not reachable', (tester) async {
    await pumpRouter(tester, recovering: false);
    expect(find.byType(SetPasswordScreen), findsNothing);
    expect(find.byType(AdminLoginScreen), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });

  testWidgets('new password must be long enough and confirmed', (tester) async {
    await pumpRouter(tester, recovering: true);
    await tester.enterText(find.byKey(const Key('new-password')), 'short');
    await tester.tap(find.text('Save password'));
    await tester.pump();
    expect(find.text('Use at least 8 characters.'), findsWidgets);
    await tester.enterText(find.byKey(const Key('new-password')), 'long enough 1');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'different 1');
    await tester.tap(find.text('Save password'));
    await tester.pump();
    expect(find.text('The passwords do not match.'), findsOneWidget);
  });

  testWidgets('forgot password asks for the email first', (tester) async {
    await pumpRouter(tester, recovering: false);
    await tester.tap(find.text('Forgot password?'));
    await tester.pump();
    expect(find.textContaining('Enter your email first'), findsOneWidget);
  });

  testWidgets('an unusable reset link explains what to do next', (tester) async {
    final session = await pumpRouter(tester, recovering: false);
    session.recoveryLinkError = recoveryLinkFailedMessage;
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.textContaining("This reset link can't be used"), findsOneWidget);
  });

  testWidgets('sign-in and new-password fields have accessible names', (tester) async {
    final semantics = tester.ensureSemantics();
    // axe "label": the password input had no name on the live admin portal.
    await pumpRouter(tester, recovering: false);
    for (final name in ['Email', 'Password']) {
      final node = tester.getSemantics(
        find.byType(TextFormField).at(name == 'Email' ? 0 : 1),
      );
      expect(node.label, startsWith(name), reason: name);
      expect(node.flagsCollection.isTextField, isTrue, reason: name);
    }
    semantics.dispose();
  });
}
