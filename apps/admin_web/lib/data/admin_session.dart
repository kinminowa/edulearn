import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:edulearn_backend/edulearn_backend.dart';

enum AdminAccess { unknown, signedOut, admin, notAdmin }

/// Access to show after the periodic access check itself failed.
///
/// A permission error (`42501`) is a real answer and revokes access. Any
/// other failure (offline, timeout, 5xx) says nothing about the account, so
/// an established decision for the same user is kept instead of bouncing an
/// administrator to "not authorized" on a network blip. The server still
/// enforces access on every request.
AdminAccess accessAfterCheckFailure(
  AdminAccess current,
  Object error, {
  required bool sameUser,
}) {
  if (error is PostgrestException && error.code == '42501') {
    return AdminAccess.notAdmin;
  }
  final established =
      current == AdminAccess.admin || current == AdminAccess.notAdmin;
  return sameUser && established ? current : AdminAccess.notAdmin;
}

/// Who is signed in, and whether their ID token carries the `admin` role
/// (set by the setAdminRole Cloud Function or tools/seed). The router
/// listens to this to guard every page.
class AdminSession extends ChangeNotifier {
  AdminSession(this._auth) {
    _sub = _auth!.idTokenChanges().listen(_onUser);
  }

  AdminSession.supabase() : _auth = null {
    final recoveryPage = Uri.base;
    recoveryLinkPending = recoveryLinkNeedsStartupGate(
      recoveryPage,
      hasSession: EdulearnBackend.client.auth.currentSession != null,
    );
    _sub = EdulearnBackend.client.auth.onAuthStateChange.listen((change) {
      final next = passwordRecoveryAfter(recovering, change.event);
      if (next != recovering) {
        recovering = next;
        notifyListeners();
      }
      _onSupabaseUser();
    });
    _onSupabaseUser();
    _openRecoveryLink(recoveryPage);
    _approvalPoll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _onSupabaseUser(),
    );
  }

  final FirebaseAuth? _auth;
  late final StreamSubscription<dynamic> _sub;
  Timer? _approvalPoll;
  int _generation = 0;
  final _ready = Completer<void>();

  AdminAccess access = AdminAccess.unknown;
  BackendAccount? user;

  /// A password-reset link signed this admin in; they must choose a new
  /// password before using the portal.
  bool recovering = false;

  /// Keep existing protected pages hidden until an email recovery token has
  /// been handled, including when another user was already signed in.
  bool recoveryLinkPending = false;

  /// Set when the page was opened from a reset link that could not be used.
  String? recoveryLinkError;

  Future<void> _openRecoveryLink(Uri page) async {
    final hadPersistedSession = EdulearnBackend.client.auth.currentSession != null;
    var localSignOutSucceeded = !hadPersistedSession;
    try {
      if (recoveryLinkPending && hadPersistedSession) {
        // The URL token proves the intended account. Clear a possibly
        // different persisted session before exchanging the token.
        await EdulearnBackend.client.auth.signOut(scope: SignOutScope.local);
        localSignOutSucceeded = true;
      }
      final result = await EdulearnBackend.completeRecoveryLink(page);
      if (result == false) recoveryLinkError = recoveryLinkFailedMessage;
    } catch (_) {
      recoveryLinkError = recoveryLinkPending && hadPersistedSession && !localSignOutSucceeded
          ? recoverySessionSwitchFailedMessage
          : recoveryLinkFailedMessage;
      notifyListeners();
    } finally {
      if (recoveryLinkPending && recoverySessionSwitchCanContinue(
        hadPersistedSession: hadPersistedSession,
        localSignOutSucceeded: localSignOutSucceeded,
      )) {
        recoveryLinkPending = false;
        notifyListeners();
      }
    }
  }

  Future<void> get ready => _ready.future;
  bool get isAdmin => access == AdminAccess.admin;

  Future<void> _onUser(User? u) async {
    user = u == null
        ? null
        : BackendAccount(
            uid: u.uid,
            email: u.email,
            displayName: u.displayName,
          );
    if (u == null) {
      access = AdminAccess.signedOut;
    } else {
      try {
        final token = await u.getIdTokenResult();
        if (_auth!.currentUser?.uid != u.uid) return; // signed out meanwhile
        access = token.claims?['role'] == 'admin'
            ? AdminAccess.admin
            : AdminAccess.notAdmin;
      } catch (_) {
        access = AdminAccess.notAdmin;
      }
    }
    if (!_ready.isCompleted) _ready.complete();
    notifyListeners();
  }

  Future<void> _onSupabaseUser() async {
    final generation = ++_generation;
    final nextUser = EdulearnBackend.account;
    AdminAccess next;
    try {
      next = nextUser == null
          ? AdminAccess.signedOut
          : await EdulearnBackend.hasAccess('admin')
          ? AdminAccess.admin
          : AdminAccess.notAdmin;
    } catch (error) {
      next = accessAfterCheckFailure(
        access,
        error,
        sameUser: nextUser != null && nextUser.uid == user?.uid,
      );
    }
    if (generation != _generation) return;
    user = nextUser;
    final changed = access != next;
    access = next;
    if (!_ready.isCompleted) _ready.complete();
    if (changed) notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    if (_auth == null) {
      await EdulearnBackend.signIn(email, password, role: 'admin');
      await _onSupabaseUser();
    } else {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    }
  }

  Future<void> sendPasswordReset(String email) => _auth == null
      ? EdulearnBackend.requestPasswordReset(email, '/admin/')
      : _auth.sendPasswordResetEmail(email: email.trim());

  /// Saves the new password chosen after opening a reset link.
  Future<void> completePasswordReset(String password) async {
    await EdulearnBackend.updatePassword(password);
    recovering = false;
    notifyListeners();
  }

  /// Picks up a role that was just granted (forces a fresh ID token).
  Future<void> refreshRole() async {
    if (_auth == null) {
      await EdulearnBackend.client.auth.refreshSession();
      await _onSupabaseUser();
      return;
    }
    final u = _auth.currentUser;
    if (u == null) return;
    await u.getIdToken(true);
    await _onUser(u);
  }

  Future<void> signOut() =>
      _auth == null ? EdulearnBackend.client.auth.signOut() : _auth.signOut();

  @override
  void dispose() {
    _sub.cancel();
    _approvalPoll?.cancel();
    _generation++;
    super.dispose();
  }
}
