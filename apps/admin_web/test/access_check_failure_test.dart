import 'package:admin_web/data/admin_session.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final offline = Exception('network unreachable');
  const denied = PostgrestException(message: 'denied', code: '42501');

  test('a transient failure keeps an established admin signed in', () {
    expect(
      accessAfterCheckFailure(AdminAccess.admin, offline, sameUser: true),
      AdminAccess.admin,
    );
  });

  test('a permission error revokes access even for the same admin', () {
    expect(
      accessAfterCheckFailure(AdminAccess.admin, denied, sameUser: true),
      AdminAccess.notAdmin,
    );
  });

  test('a failed first check does not grant access', () {
    expect(
      accessAfterCheckFailure(AdminAccess.unknown, offline, sameUser: true),
      AdminAccess.notAdmin,
    );
    expect(
      accessAfterCheckFailure(AdminAccess.signedOut, offline, sameUser: false),
      AdminAccess.notAdmin,
    );
  });

  test('a different account never inherits the previous decision', () {
    expect(
      accessAfterCheckFailure(AdminAccess.admin, offline, sameUser: false),
      AdminAccess.notAdmin,
    );
  });
}
