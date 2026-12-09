import 'dart:async';
import 'dart:convert';
import 'live_query.dart';
export 'live_query.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:supabase_flutter/supabase_flutter.dart';

export 'package:supabase_flutter/supabase_flutter.dart'
    show
        AuthException,
        PostgrestException,
        AuthChangeEvent,
        SignOutScope,
        FunctionException,
        FileOptions;

class BackendAccount {
  const BackendAccount({required this.uid, this.email, this.displayName});
  final String uid;
  final String? email, displayName;
}

class BackendFailure implements Exception {
  const BackendFailure(this.code, this.message);
  final String code, message;
  @override
  String toString() => message;
}

/// How long startup waits for a token refresh before offering Retry. Offline,
/// the SDK keeps retrying for about ten seconds; the student should not wait
/// on a blank spinner for that. The refresh continues in the background.
const restoreRefreshBudget = Duration(seconds: 6);

/// Validate a saved session without discarding a refreshable expired token.
/// Transport/service failures keep the session so Retry can recover it.
Future<bool> restoreBackendSession(
  SupabaseClient client, {
  Duration refreshBudget = restoreRefreshBudget,
}) async {
  Future<void> refresh() async {
    try {
      await client.auth.refreshSession().timeout(refreshBudget);
    } on TimeoutException {
      throw AuthRetryableFetchException(
        message: 'Sign-in refresh is still waiting for the network.',
      );
    }
  }

  final session = client.auth.currentSession;
  if (session == null) return false;
  try {
    var refreshed = false;
    if (session.isExpired) {
      await refresh();
      refreshed = true;
    }
    try {
      await client.auth.getUser();
    } on AuthException catch (error) {
      // The server's clock can reject a token that appears valid locally.
      // Try the refresh credential once before treating the session as stale.
      if (refreshed ||
          error is AuthRetryableFetchException ||
          !['401', '403'].contains(error.statusCode)) {
        rethrow;
      }
      await refresh();
      await client.auth.getUser();
    }
    return true;
  } on AuthException catch (error) {
    if (error is! AuthRetryableFetchException &&
        ['400', '401', '403'].contains(error.statusCode)) {
      await client.auth.signOut(scope: SignOutScope.local);
      return false;
    }
    rethrow;
  }
}

void validateClientConfiguration(String url, String key) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      !(uri.scheme == 'https' ||
          (uri.scheme == 'http' &&
              ['127.0.0.1', 'localhost', '10.0.2.2'].contains(uri.host)))) {
    throw const BackendFailure(
      'configuration',
      'A valid Supabase HTTPS URL is required.',
    );
  }
  if (key.startsWith('sb_publishable_') && key.length > 20) return;
  if (key.split('.').length == 3) {
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(key.split('.')[1]))),
      );
      if (claims is Map && claims['role'] == 'anon') return;
    } catch (_) {
      /* Reject malformed client keys without logging their contents. */
    }
  }
  throw const BackendFailure(
    'configuration',
    'Use a Supabase publishable or anon key. Server keys are not allowed in apps.',
  );
}

class EdulearnBackend {
  /// True while the app is in the foreground (browser tab visible). Safety-net polls pause
  /// when it is hidden, so background tabs do not keep querying the database.
  static bool get appVisible {
    try {
      final state = WidgetsBinding.instance.lifecycleState;
      // An unfocused web window may still be visible while the student plays.
      // Keep the missed-event refresh active until the tab is truly hidden.
      return state == null ||
          state == AppLifecycleState.resumed ||
          (kIsWeb && state == AppLifecycleState.inactive);
    } catch (_) {
      return true; // no binding (pure Dart tests)
    }
  }

  static final StreamController<void> _resumed = StreamController<void>.broadcast();
  static AppLifecycleListener? _lifecycle;

  /// Fires when the app becomes visible again, so live views catch up at once.
  static Stream<void> get resumed {
    try {
      _lifecycle ??= AppLifecycleListener(onResume: () => _resumed.add(null));
    } catch (_) {}
    return _resumed.stream;
  }

  EdulearnBackend._();
  static const enabled = String.fromEnvironment('BACKEND') == 'supabase';
  static Future<void>? _initialization;
  static SupabaseClient get client => Supabase.instance.client;
  static BackendAccount? get account {
    final u = client.auth.currentUser;
    return u == null
        ? null
        : BackendAccount(
            uid: u.id,
            email: u.email,
            displayName: u.userMetadata?['display_name'] as String?,
          );
  }

  static Future<void> initialize() {
    return _initialization ??= _initialize().catchError((
      Object error,
      StackTrace stack,
    ) {
      _initialization = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  static Future<void> _initialize() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    validateClientConfiguration(url, key);
    useProject(url, key);
    await Supabase.initialize(url: url, publishableKey: key);
  }

  static String? _projectUrl, _publishableKey;

  /// Records the project URL and publishable key for requests made outside
  /// the main client (the database client's headers do not carry the key on
  /// the web). Tests that initialise Supabase directly call this too.
  static void useProject(String url, String publishableKey) {
    _projectUrl = url;
    _publishableKey = publishableKey;
  }

  static Stream<BackendAccount?> get authChanges =>
      client.auth.onAuthStateChange.map((_) => account);

  static Future<Map<String, dynamic>?> profile() async {
    final id = account?.uid;
    if (id == null) return null;
    return client.from('profiles').select().eq('user_id', id).maybeSingle();
  }

  static Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  /// Completes a password-reset link opened in this page, if there is one.
  /// Returns null when the page was not opened from a reset link, true when
  /// the link signed the user in for a new password, and false when it could
  /// not be used (expired, already used, or a same-browser-only link opened
  /// on another device).
  static Future<bool?> completeRecoveryLink(Uri page) async {
    switch (recoveryLinkKind(
      page,
      hasSession: client.auth.currentSession != null,
    )) {
      case RecoveryLinkKind.none:
        return null;
      case RecoveryLinkKind.failed:
        return false;
      case RecoveryLinkKind.tokenHash:
        try {
          await client.auth.verifyOTP(
            tokenHash: page.queryParameters['token_hash']!,
            type: OtpType.recovery,
          );
          return true;
        } on AuthException {
          return false;
        }
    }
  }

  /// Emails a reset link that returns to [portalPath] (for example
  /// `/admin/`) on the current site. Supabase answers the same way whether or
  /// not the address has an account, so callers must not reveal which.
  ///
  /// The request deliberately skips PKCE. A PKCE link only works in the
  /// browser that asked for it, but staff often open email on their phone.
  /// Without PKCE, Supabase returns the session in the link's fragment,
  /// which the portal completes on any device.
  static Future<void> requestPasswordReset(
    String email,
    String portalPath,
  ) async {
    // A one-off client: no session, so no refresh timer to leave running.
    final url = _projectUrl, key = _publishableKey;
    if (url == null || key == null || key.isEmpty) {
      throw StateError('EdulearnBackend.useProject was not called');
    }
    final auth = GoTrueClient(
      url: '$url/auth/v1',
      headers: {'apikey': key, 'Authorization': 'Bearer $key'},
      flowType: AuthFlowType.implicit,
      autoRefreshToken: false,
    );
    try {
      await auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: passwordResetRedirect(Uri.base, portalPath),
      );
    } finally {
      auth.dispose();
    }
  }

  static int _channelCount = 0;

  /// Only invalidation signals leave this boundary; every refresh rechecks RLS.
  static Stream<void> changes(List<String> tables) {
    RealtimeChannel? channel;
    Timer? retry;
    var stopped = false;
    var failures = 0;
    late StreamController<void> controller;
    Future<void> connect() async {
      if (stopped) return;
      final previous = channel;
      channel = null;
      if (previous != null) await client.removeChannel(previous);
      if (stopped) return;
      final next = client.channel(
        'edulearn.${++_channelCount}.${DateTime.now().microsecondsSinceEpoch}',
        opts: const RealtimeChannelConfig(replicationReady: true),
      );
      channel = next;
      void retryConnection() {
        if (stopped || channel != next || retry != null) return;
        // A channel can report SUBSCRIBED before replication is ready. When
        // replication later fails, replace that channel and read again on join.
        final seconds = 1 << (failures > 4 ? 4 : failures);
        failures++;
        retry = Timer(Duration(seconds: seconds), () {
          retry = null;
          unawaited(connect());
        });
      }
      for (final table in tables.toSet()) {
        next.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (_) {
            if (!stopped && !controller.isClosed) controller.add(null);
          },
        );
      }
      next.onSystemEvents((payload) {
        if (payload is! Map || stopped || channel != next) return;
        if (payload['status'] == 'error') {
          retryConnection();
        } else if ((payload['extension'] == 'system' ||
                payload['extension'] == 'postgres_changes') &&
            payload['status'] == 'ok' &&
            !controller.isClosed) {
          controller.add(null);
        }
      });
      next.subscribe((status, error) {
        if (stopped || channel != next) return;
        if (status == RealtimeSubscribeStatus.subscribed) {
          failures = 0;
          if (!controller.isClosed) controller.add(null);
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut ||
            status == RealtimeSubscribeStatus.closed) {
          retryConnection();
        }
      });
    }
    controller = StreamController<void>(
      onListen: () {
        unawaited(connect());
      },
      onCancel: () async {
        stopped = true;
        retry?.cancel();
        if (channel != null) await client.removeChannel(channel!);
      },
    );
    return controller.stream;
  }

  static Future<bool> hasAccess(String role) async {
    final p = await profile();
    final claim = client.auth.currentUser?.appMetadata['role'];
    if (p?['active'] != true) return false;
    return role == 'admin'
        ? claim == 'admin' && (p?['role'] == 'admin' || p?['admin'] == true)
        : p?['role'] == role &&
              (claim == role || (role == 'teacher' && claim == 'admin'));
  }

  static Future<void> signIn(
    String email,
    String password, {
    required String role,
  }) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    try {
      if (!await hasAccess(role)) {
        throw const BackendFailure(
          'approval',
          'This account is not approved for this portal.',
        );
      }
    } catch (_) {
      await client.auth.signOut();
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> rpc(
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    final raw = await client.rpc(name, params: params);
    final data = Map<String, dynamic>.from(raw as Map);
    final error = data['error'];
    if (error != null) {
      throw BackendFailure('$error', switch (error) {
        'invalid_code' =>
          'The student number or code is incorrect, expired, or already used.',
        'rate_limited' =>
          'Too many attempts. Please wait a minute and try again.',
        'student_number_exists' =>
          'That student number is already on a roster. Issue a replacement code instead.',
        'class_unavailable' =>
          'This class is inactive. Please contact your teacher.',
        'different_student' =>
          'Sign out before joining as a different student.',
        'account_unavailable' =>
          'This account is inactive. Please contact your teacher.',
        _ => 'The operation could not be completed. Please try again.',
      });
    }
    return data;
  }

  /// Realtime invalidates authorized reads; polling recovers missed events.
  static Stream<List<Map<String, dynamic>>> watch(
    String table, {
    String? column,
    Object? equals,
    String order = 'created_at',
    String select = '*',
    List<String> dependencies = const [],
  }) => liveQuery(
    changes: changes([table, ...dependencies]),
    shouldPoll: () => appVisible,
    resumed: resumed,
    fetch: () async {
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0; ; offset += 1000) {
        var request = client.from(table).select(select);
        if (column != null && equals != null) {
          request = request.eq(column, equals);
        }
        final page = await request.order(order).range(offset, offset + 999);
        rows.addAll(page);
        if (page.length < 1000) break;
      }
      return rows;
    },
  );
}

/// The absolute portal URL a reset link should open, on the same origin.
String passwordResetRedirect(Uri current, String portalPath) {
  assert(portalPath.startsWith('/') && portalPath.endsWith('/'));
  return Uri(
    scheme: current.scheme,
    host: current.host,
    port: current.hasPort ? current.port : null,
    path: portalPath,
  ).toString();
}

/// Whether a reset link's session is still waiting for a new password.
/// Auth events replay in order to late listeners, so folding them with this
/// gives the right answer even when the link was handled during startup.
bool passwordRecoveryAfter(bool recovering, AuthChangeEvent event) =>
    switch (event) {
      AuthChangeEvent.passwordRecovery => true,
      AuthChangeEvent.userUpdated || AuthChangeEvent.signedOut => false,
      _ => recovering,
    };

/// What kind of password-reset link a portal page was opened from.
enum RecoveryLinkKind { none, tokenHash, failed }

/// Reset emails carry `?token_hash=…&type=recovery`, which any device can
/// redeem. Older `?code=` links only work in the browser that requested them;
/// if the SDK could not exchange one, no session exists and the link failed.
/// Supabase reports expired or used links with `error_code` in the fragment.
RecoveryLinkKind recoveryLinkKind(Uri page, {required bool hasSession}) {
  final query = page.queryParameters;
  if (page.fragment.contains('error_code=') ||
      query.containsKey('error_code')) {
    return RecoveryLinkKind.failed;
  }
  if (query['type'] == 'recovery' && (query['token_hash'] ?? '').isNotEmpty) {
    return RecoveryLinkKind.tokenHash;
  }
  if (query.containsKey('code') && !hasSession) return RecoveryLinkKind.failed;
  return RecoveryLinkKind.none;
}

/// Recovery URLs must be handled before restoring a protected portal route.
/// This remains true when the browser already has a different signed-in user.
bool recoveryLinkNeedsStartupGate(Uri page, {required bool hasSession}) =>
    recoveryLinkKind(page, hasSession: hasSession) != RecoveryLinkKind.none;

/// A recovery link may release the startup gate only after any prior local
/// session has been cleared successfully.
bool recoverySessionSwitchCanContinue({
  required bool hadPersistedSession,
  required bool localSignOutSucceeded,
}) => !hadPersistedSession || localSignOutSucceeded;

/// Shown when a reset link cannot be used, instead of a silent sign-in page.
const recoveryLinkFailedMessage =
    "This reset link can't be used. It may have expired or already been "
    'used. Request a new link with "Forgot password?" and open the newest email.';

const recoverySessionSwitchFailedMessage =
    'Could not safely switch accounts for this link. Close this tab and open the email link in a private window.';

/// Image kinds the media-api accepts, by file extension.
const mediaContentTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};
const mediaMaxBytes = 2 * 1024 * 1024;

/// What the media-api says about a rejected image, in plain words.
String mediaProblem(Object? reason) => switch (reason) {
  'size' => 'Choose an image up to 2 MB.',
  'dimensions' =>
    'Choose an image between 32 and 4096 pixels wide and tall.',
  'mismatch' => 'The file type does not match its name. Save it again as JPG, PNG or WebP.',
  _ => 'Choose a JPG, PNG or WebP image.',
};

/// #2 staff photos and bios, #3 class covers.
abstract final class EdulearnMedia {
  static Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await EdulearnBackend.client.functions.invoke('media-api', body: body);
      return Map<String, dynamic>.from(response.data as Map);
    } on FunctionException catch (e) {
      final details = e.details is Map ? Map<String, dynamic>.from(e.details as Map) : const <String, dynamic>{};
      if (details['error'] == 'invalid_image') {
        throw BackendFailure('invalid_image', mediaProblem(details['reason']));
      }
      if (e.status == 403 || details['error'] == 'permission_denied') {
        throw const BackendFailure('permission_denied', 'You can only change your own photo, or covers of classes you manage.');
      }
      throw const BackendFailure('unavailable', 'Could not save the image. Check your connection and try again.');
    }
  }

  /// Checks the file before upload so obvious mistakes get an instant answer.
  /// The server checks the bytes again.
  static String? localProblem(String fileName, int size) {
    final ext = fileName.split('.').last.toLowerCase();
    if (!mediaContentTypes.containsKey(ext)) return mediaProblem('type');
    if (size <= 0 || size > mediaMaxBytes) return mediaProblem('size');
    return null;
  }

  static String contentTypeFor(String fileName) =>
      mediaContentTypes[fileName.split('.').last.toLowerCase()] ?? 'application/octet-stream';

  static Future<String?> setStaffPhoto(List<int> bytes, String fileName) async =>
      (await _invoke({'action': 'setStaffPhoto', 'base64': base64Encode(bytes), 'contentType': contentTypeFor(fileName)}))['photoPath']
          as String?;

  static Future<void> removeStaffPhoto() => _invoke({'action': 'removeStaffPhoto'});

  static Future<String?> setClassCover(String classId, List<int> bytes, String fileName) async =>
      (await _invoke({
        'action': 'setClassCover',
        'classId': classId,
        'base64': base64Encode(bytes),
        'contentType': contentTypeFor(fileName),
      }))['coverPath'] as String?;

  static Future<void> removeClassCover(String classId) =>
      _invoke({'action': 'removeClassCover', 'classId': classId});

  /// A short-lived link to view an image the signed-in user may see, or null.
  static Future<String?> viewUrl(String bucket, String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await EdulearnBackend.client.storage.from(bucket).createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  /// The signed-in staff member's own bio and photo path.
  static Future<({String bio, String? photoPath})> myProfile() async {
    final uid = EdulearnBackend.account?.uid;
    if (uid == null) return (bio: '', photoPath: null);
    final row = await EdulearnBackend.client
        .from('profiles')
        .select('bio,photo_path')
        .eq('user_id', uid)
        .maybeSingle();
    return (bio: '${row?['bio'] ?? ''}', photoPath: row?['photo_path'] as String?);
  }

  static Future<String> saveMyBio(String bio) async {
    try {
      final result = await EdulearnBackend.client.rpc('save_my_bio', params: {'bio': bio});
      return '${(result as Map)['bio']}';
    } on PostgrestException catch (e) {
      throw BackendFailure(e.code ?? 'unavailable',
          e.code == '22023' || e.code == '42501' ? e.message : 'Could not save your bio. Please try again.');
    }
  }
}
