import 'package:cloud_functions/cloud_functions.dart';
import 'package:edulearn/core/firebase_backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

FirebaseFunctionsException fn(String code, String message) =>
    FirebaseFunctionsException(code: code, message: message);

void main() {
  test('platform exception text never reaches the student', () {
    final shown = backendMessage(
      fn(
        'internal',
        'java.util.concurrent.ExecutionException: 1 out of 2 underlying tasks failed',
      ),
    );
    expect(shown, isNot(contains('java')));
    expect(
      shown,
      'Something went wrong connecting to your class. Please try again.',
    );
  });

  test('an expired sign-in tells the student how to rejoin', () {
    expect(
      backendMessage(fn('unauthenticated', 'Sign in first.')),
      contains('Use another student account'),
    );
  });

  test('server messages written for students pass through', () {
    expect(
      backendMessage(
        fn(
          'deadline-exceeded',
          'The activity time limit has ended. Contact your teacher.',
        ),
      ),
      'The activity time limit has ended. Contact your teacher.',
    );
    expect(
      backendMessage(fn('permission-denied', 'Class access is inactive.')),
      'Class access is inactive.',
    );
  });

  test('only non-network auth failures discard the saved sign-in', () {
    expect(
      isStaleSignIn(FirebaseAuthException(code: 'user-token-expired')),
      isTrue,
    );
    expect(
      isStaleSignIn(FirebaseAuthException(code: 'internal-error')),
      isTrue,
    );
    expect(
      isStaleSignIn(FirebaseAuthException(code: 'network-request-failed')),
      isFalse,
    );
    expect(
      isStaleSignIn(FirebaseAuthException(code: 'too-many-requests')),
      isFalse,
    );
  });
}
