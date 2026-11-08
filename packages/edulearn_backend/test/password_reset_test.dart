import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reset links return to the requesting portal on the same site', () {
    expect(
      passwordResetRedirect(
        Uri.parse('https://edulearn-students-6f82.web.app/admin/login?from=%2F'),
        '/admin/',
      ),
      'https://edulearn-students-6f82.web.app/admin/',
    );
    expect(
      passwordResetRedirect(Uri.parse('http://localhost:5050/teacher/#x'), '/teacher/'),
      'http://localhost:5050/teacher/',
    );
  });

  test('a reset session stays in recovery until a new password is saved', () {
    bool fold(List<AuthChangeEvent> events) =>
        events.fold(false, passwordRecoveryAfter);
    // The link may be handled before the portal listens; replay keeps order.
    expect(
      fold([AuthChangeEvent.initialSession, AuthChangeEvent.passwordRecovery]),
      isTrue,
    );
    expect(
      fold([
        AuthChangeEvent.passwordRecovery,
        AuthChangeEvent.tokenRefreshed,
        AuthChangeEvent.signedIn,
      ]),
      isTrue,
      reason: 'a refresh must not skip the new-password step',
    );
    expect(
      fold([AuthChangeEvent.passwordRecovery, AuthChangeEvent.userUpdated]),
      isFalse,
    );
    expect(
      fold([AuthChangeEvent.passwordRecovery, AuthChangeEvent.signedOut]),
      isFalse,
    );
    expect(fold([AuthChangeEvent.signedIn]), isFalse);
  });

  test('reset links are recognised on any device', () {
    final site = 'https://edulearn-students-6f82.web.app/teacher/';
    expect(
      recoveryLinkKind(Uri.parse('$site?token_hash=pkce_abc&type=recovery'), hasSession: false),
      RecoveryLinkKind.tokenHash,
    );
    expect(
      recoveryLinkNeedsStartupGate(
        Uri.parse('$site?token_hash=invite_abc&type=recovery'),
        hasSession: true,
      ),
      isTrue,
      reason: 'a persisted administrator session must not render while the invitation is exchanged',
    );
    expect(
      recoveryLinkNeedsStartupGate(
        Uri.parse('$site#error=access_denied&error_code=otp_expired'),
        hasSession: true,
      ),
      isTrue,
    );
    expect(recoveryLinkNeedsStartupGate(Uri.parse(site), hasSession: true), isFalse);
    expect(
      recoverySessionSwitchCanContinue(
        hadPersistedSession: true,
        localSignOutSucceeded: false,
      ),
      isFalse,
      reason: 'if the old local session cannot be cleared, the protected-route startup gate must remain closed',
    );
    expect(
      recoverySessionSwitchCanContinue(
        hadPersistedSession: true,
        localSignOutSucceeded: true,
      ),
      isTrue,
    );
    // A same-browser-only link opened elsewhere leaves no session.
    expect(recoveryLinkKind(Uri.parse('$site?code=xyz'), hasSession: false), RecoveryLinkKind.failed);
    expect(recoveryLinkKind(Uri.parse('$site?code=xyz'), hasSession: true), RecoveryLinkKind.none);
    expect(
      recoveryLinkKind(Uri.parse('$site#error=access_denied&error_code=otp_expired'), hasSession: false),
      RecoveryLinkKind.failed,
    );
    expect(recoveryLinkKind(Uri.parse(site), hasSession: false), RecoveryLinkKind.none);
    expect(
      recoveryLinkKind(Uri.parse('$site?token_hash=&type=recovery'), hasSession: false),
      RecoveryLinkKind.none,
    );
  });
}
