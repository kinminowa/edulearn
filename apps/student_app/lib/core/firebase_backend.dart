import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'registered_firebase_options.dart';

class FirebaseBackend {
  FirebaseBackend._();
  static const emulator = bool.fromEnvironment('FIREBASE_EMULATOR');
  static const host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  static FirebaseAuth get auth => FirebaseAuth.instance;
  static String? get userId => EdulearnBackend.enabled
      ? EdulearnBackend.account?.uid
      : auth.currentUser?.uid;
  static Future<void> signOut() => EdulearnBackend.enabled
      ? EdulearnBackend.client.auth.signOut()
      : auth.signOut();
  static FirebaseFirestore get db => FirebaseFirestore.instance;
  static FirebaseStorage get storage => FirebaseStorage.instance;
  static FirebaseFunctions get functions =>
      FirebaseFunctions.instanceFor(region: 'asia-southeast1');

  static Future<void> initialize() async {
    if (EdulearnBackend.enabled) {
      await EdulearnBackend.initialize();
      return;
    }
    if (!emulator && !const bool.hasEnvironment('FIREBASE_PROJECT_ID')) {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: RegisteredFirebaseOptions.currentPlatform,
        );
      }
      await _activateAppCheck();
      return;
    }
    const project = String.fromEnvironment(
      'FIREBASE_PROJECT_ID',
      defaultValue: emulator ? 'demo-edulearn' : '',
    );
    const apiKey = String.fromEnvironment(
      'FIREBASE_API_KEY',
      defaultValue: emulator ? 'AIzaSyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' : '',
    );
    const appId = String.fromEnvironment(
      'FIREBASE_APP_ID',
      defaultValue: emulator ? '1:1234567890:web:edulearn' : '',
    );
    const sender = String.fromEnvironment(
      'FIREBASE_MESSAGING_SENDER_ID',
      defaultValue: emulator ? '1234567890' : '',
    );
    const bucket = String.fromEnvironment(
      'FIREBASE_STORAGE_BUCKET',
      defaultValue: emulator ? 'demo-edulearn.appspot.com' : '',
    );
    const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
    if ([project, apiKey, appId, sender, bucket].any((v) => v.isEmpty)) {
      throw StateError(
        'Firebase is not configured. Supply the app’s Firebase configuration before building.',
      );
    }
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: sender,
          projectId: project,
          storageBucket: bucket,
          authDomain: authDomain == '' ? null : authDomain,
        ),
      );
    }
    if (emulator) {
      if (kReleaseMode) {
        throw StateError(
          'Emulator connections are disabled in release builds.',
        );
      }
      // Honor the explicit host for physical phones using adb reverse, too.
      await auth.useAuthEmulator(host, 9099, automaticHostMapping: false);
      db.useFirestoreEmulator(host, 8080, automaticHostMapping: false);
      if (kIsWeb) {
        // Embedded browsers/proxies may buffer WebChannel streams indefinitely.
        db.settings = db.settings.copyWith(
          webExperimentalForceLongPolling: true,
        );
      }
      functions.useFunctionsEmulator(host, 5001, automaticHostMapping: false);
      await storage.useStorageEmulator(host, 9199, automaticHostMapping: false);
    } else {
      await _activateAppCheck();
    }
  }

  static Future<void> _activateAppCheck() async {
    const siteKey = String.fromEnvironment('FIREBASE_RECAPTCHA_SITE_KEY');
    if (kIsWeb && siteKey.isEmpty) {
      throw StateError(
        'Register this web app with Firebase App Check and supply its reCAPTCHA site key.',
      );
    }
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
      providerWeb: kIsWeb ? ReCaptchaV3Provider(siteKey) : null,
    );
  }

  static Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> data,
  ) async {
    if (EdulearnBackend.enabled) {
      final classroom = switch (name) {
        'getStudentClassroom' || 'listStudentActivities' => (
          'get_student_classroom',
          <String, dynamic>{},
        ),
        'beginStudentActivity' => (
          'begin_student_activity',
          <String, dynamic>{
            'work_id': data['workId'],
            'retake': data['retake'] == true,
          },
        ),
        'submitStudentActivity' => (
          'submit_student_activity',
          <String, dynamic>{
            'work_id': data['workId'],
            'answers': data['answers'] ?? [],
            'text_response': data['textResponse'] ?? '',
          },
        ),
        // Explanations for missed items, once no retake remains (server decides).
        'getActivityFeedback' => (
          'get_activity_feedback',
          <String, dynamic>{'work_id': data['workId']},
        ),
        'recordLessonRead' => (
          'record_lesson_read',
          <String, dynamic>{'lesson_id': data['lessonId']},
        ),
        // Students post to their own class; the server resolves which one.
        'postClassComment' => (
          'post_class_comment',
          <String, dynamic>{
            'target_class': null,
            'body': data['body'] ?? '',
            'client_id': data['clientId'],
          },
        ),
        'getMyNotifications' => ('get_my_notifications', <String, dynamic>{}),
        'markNotificationRead' => (
          'mark_notification_read',
          <String, dynamic>{'notification_id': data['notificationId']},
        ),
        _ => null,
      };
      if (classroom != null) {
        try {
          return await EdulearnBackend.rpc(classroom.$1, classroom.$2);
        } on PostgrestException catch (e) {
          throw BackendFailure(
            e.code ?? 'unavailable',
            // 22023: the student's own input (e.g. a blank comment);
            // 53400: posting too fast. Both carry a child-friendly message.
            e.code == '22023' || e.code == '53400'
                ? e.message
                : e.code == '42501'
                ? 'This class or activity is no longer available. Please check with your teacher.'
                : 'Could not connect to your classroom. Please try again.',
          );
        }
      }
      if (name == 'getLessonFile') {
        try {
          final response = await EdulearnBackend.client.functions.invoke(
            'lesson-api',
            body: {'action': 'read', 'lessonId': data['lessonId']},
          );
          return Map<String, dynamic>.from(response.data as Map);
        } catch (_) {
          throw const BackendFailure(
            'unavailable',
            'This manuscript could not be loaded. Please check your class access and try again.',
          );
        }
      }
      if (!['getStudentQuestTrack', 'studentAction'].contains(name)) {
        throw const BackendFailure(
          'migration_pending',
          'This classroom feature is not available in the connected pilot yet.',
        );
      }
      try {
        final response = await EdulearnBackend.client.functions.invoke(
          'student-api',
          body: {'action': name, 'data': data},
        );
        return Map<String, dynamic>.from(response.data as Map);
      } on FunctionException catch (error) {
        final details = error.details is Map ? error.details as Map : const {};
        final code = details['error']?.toString();
        throw BackendFailure(code ?? 'unavailable', switch (code) {
          'unauthenticated' =>
            'Your sign-in has expired. Use your join code again.',
          'permission_denied' =>
            'Class access has changed. Please contact your teacher.',
          'track_changed' =>
            'Your learning track changed. Reopen EduLearn to load your class grade.',
          'chapter_locked' =>
            'Your teacher has locked this chapter. Please check with your teacher.',
          'rate_limited' =>
            'Too many actions. Please wait a minute and try again.',
          'action_unavailable' =>
            details['message'] as String? ??
                'This action is not available yet.',
          'revision_conflict' =>
            'Your progress changed on another request. Please try again.',
          _ =>
            'Could not update your progress. Please check your connection and try again.',
        });
      } catch (error) {
        if (error is BackendFailure) rethrow;
        throw const BackendFailure(
          'unavailable',
          'Could not update your progress. Please check your connection and try again.',
        );
      }
    }
    final result = await functions.httpsCallable(name).call<dynamic>(data);
    return Map<String, dynamic>.from(result.data as Map);
  }
}

class StudentEnrollment {
  const StudentEnrollment(
    this.classId,
    this.studentId,
    this.studentNumber,
    this.className,
  );
  final String classId, studentId, studentNumber, className;
  factory StudentEnrollment.fromMap(Map<String, dynamic> data) =>
      StudentEnrollment(
        data['classId'] as String,
        data['studentId'] as String,
        data['studentNumber'] as String,
        data['className'] as String,
      );
  String get studentPath => 'classes/$classId/students/$studentId';
}

/// Whether an auth error means the saved sign-in itself is unusable (deleted
/// or expired account), as opposed to a network problem that a retry can fix.
bool isStaleSignIn(FirebaseAuthException e) =>
    e.code != 'network-request-failed' && e.code != 'too-many-requests';

class EnrollmentService {
  /// The saved sign-in, or null when it is missing or no longer valid on the
  /// server. A stale sign-in is discarded so the student sees the join screen
  /// instead of an endless "connect to the internet" retry.
  Future<User?> _validUser() async {
    final user = FirebaseBackend.auth.currentUser;
    if (user == null) return null;
    try {
      await user.getIdToken(true);
      return user;
    } on FirebaseAuthException catch (e) {
      if (!isStaleSignIn(e)) rethrow;
      await FirebaseBackend.auth.signOut();
      return null;
    }
  }

  Future<StudentEnrollment?> restore() async {
    if (EdulearnBackend.enabled) {
      final current = EdulearnBackend.account;
      if (current == null) return null;
      if (!await restoreBackendSession(EdulearnBackend.client)) return null;
      final e = await EdulearnBackend.client
          .from('enrollments')
          .select()
          .eq('user_id', current.uid)
          .maybeSingle();
      if (e == null || e['active'] != true) return null;
      final roster = await EdulearnBackend.client
          .from('roster')
          .select('id')
          .eq('id', e['student_id'])
          .maybeSingle();
      if (roster == null) return null;
      final cls = await EdulearnBackend.client
          .from('classes')
          .select()
          .eq('id', e['class_id'])
          .maybeSingle();
      if (cls == null) return null;
      return StudentEnrollment(
        e['class_id'] as String,
        e['student_id'] as String,
        (await EdulearnBackend.client
                .from('roster')
                .select('student_number')
                .eq('id', e['student_id'])
                .single())['student_number']
            as String,
        'Grade ${cls['grade_level']} - ${cls['section']}',
      );
    }
    final user = await _validUser();
    if (user == null) return null;
    final snapshot = await FirebaseBackend.db
        .doc('enrollments/${user.uid}')
        .get(const GetOptions(source: Source.server));
    final data = snapshot.data();
    if (data == null || data['active'] != true) return null;
    final enrollment = StudentEnrollment.fromMap(data);
    // Reading protected student data validates that the class and teacher are still active.
    await FirebaseBackend.db
        .doc(enrollment.studentPath)
        .get(const GetOptions(source: Source.server));
    return enrollment;
  }

  Future<StudentEnrollment> join({
    required String name,
    required String studentNumber,
    required String code,
  }) async {
    if (EdulearnBackend.enabled) {
      if (EdulearnBackend.account == null) {
        await EdulearnBackend.client.auth.signInAnonymously();
      }
      return StudentEnrollment.fromMap(
        await EdulearnBackend.rpc('join_student', {
          'student_number': studentNumber.trim(),
          'code': code.trim(),
        }),
      );
    }
    if (await _validUser() == null) {
      await FirebaseBackend.auth.signInAnonymously();
    }
    final data = await FirebaseBackend.call('joinStudent', {
      'name': name.trim(),
      'studentNumber': studentNumber.trim(),
      'code': code.trim(),
    });
    return StudentEnrollment.fromMap(data);
  }
}

String backendMessage(Object error) {
  if (error is BackendFailure) return error.message;
  if (error is AuthException) {
    return 'Your sign-in could not be completed. Please check your connection and try again.';
  }
  if (error is FirebaseFunctionsException) {
    // Server checks send child-friendly messages; internal failures carry
    // platform exception text (e.g. "java.util.concurrent.ExecutionException")
    // that must never reach a student.
    switch (error.code) {
      case 'unauthenticated':
        return 'Your sign-in on this device has expired. Tap “Use another student account”, then enter your join code again.';
      case 'unavailable':
        return 'Connect to the internet and try again. Your saved progress has not changed.';
      case 'internal':
      case 'unknown':
        return 'Something went wrong connecting to your class. Please try again.';
    }
    return error.message ?? 'The request failed. Please try again.';
  }
  if (error is FirebaseException) {
    if (error.code == 'permission-denied') {
      return 'Your class access is inactive. Please ask your teacher.';
    }
    if (error.code == 'unavailable' || error.code == 'network-request-failed') {
      return 'Connect to the internet and try again. Your saved progress has not changed.';
    }
    return 'Could not connect to your class. Please try again.';
  }
  return 'Something went wrong. Please try again.';
}
