import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'registered_firebase_options.dart';

class FirebaseBackend {
  FirebaseBackend._();
  static const emulator = bool.fromEnvironment('FIREBASE_EMULATOR');
  static const host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  static FirebaseAuth get auth => FirebaseAuth.instance;
  static FirebaseFirestore get db => FirebaseFirestore.instance;
  static FirebaseStorage get storage => FirebaseStorage.instance;
  static FirebaseFunctions get functions =>
      FirebaseFunctions.instanceFor(region: 'asia-southeast1');

  static Future<void> initialize() async {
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
        db.settings = db.settings.copyWith(webExperimentalForceLongPolling: true);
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

class EnrollmentService {
  Future<StudentEnrollment?> restore() async {
    final user = FirebaseBackend.auth.currentUser;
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
    if (FirebaseBackend.auth.currentUser == null) {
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
  if (error is FirebaseFunctionsException) {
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
