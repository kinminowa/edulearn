import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'features/connected/teacher_portal.dart';
import 'package:edulearn_core/edulearn_core.dart' show prepareLocalAuthEmulator;
import 'package:edulearn_ui/edulearn_ui.dart' show ScreenReaderSupport, TextSize;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/app.dart';
import 'firebase_options.dart';
import 'providers/core_providers.dart' show functionsRegion;

/// The app talks to the local Firebase emulators when the project is the
/// demo project ("demo-…", see firebase_options.dart) or when started with
///   flutter run -d chrome --dart-define=USE_EMULATORS=true
const _forceEmulators = bool.fromEnvironment('USE_EMULATORS');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Clean URLs on the web (/classes/abc instead of /#/classes/abc).
  usePathUrlStrategy();
  if (EdulearnBackend.enabled) {
    // Read the opening address (which may carry a reset link's result)
    // before start-up rewrites it.
    final launchUri = Uri.base;
    ScreenReaderSupport.enable();
    await EdulearnBackend.initialize();
    await TextSize.restore();
    runApp(ConnectedTeacherPortal(launchUri: launchUri));
    return;
  }
  if (_forceEmulators ||
      DefaultFirebaseOptions.currentPlatform.projectId.startsWith('demo-')) {
    prepareLocalAuthEmulator();
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final useEmulators =
      _forceEmulators ||
      DefaultFirebaseOptions.currentPlatform.projectId.startsWith('demo-');
  if (useEmulators) {
    // Android emulators reach the host machine through 10.0.2.2.
    // 127.0.0.1 (not "localhost"): the emulators listen on IPv4, and on
    // Windows "localhost" can resolve to IPv6 first. Android emulators reach
    // the computer through 10.0.2.2.
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    if (kIsWeb) {
      FirebaseFirestore.instance.settings = FirebaseFirestore.instance.settings
          .copyWith(webExperimentalForceLongPolling: true);
    }
    await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    FirebaseFunctions.instanceFor(
      region: functionsRegion,
    ).useFunctionsEmulator(host, 5001);
  } else {
    const siteKey = String.fromEnvironment('FIREBASE_RECAPTCHA_SITE_KEY');
    if (DefaultFirebaseOptions.currentPlatform.apiKey.startsWith('demo-') ||
        (kIsWeb && siteKey.isEmpty)) {
      throw StateError(
        'Supply the real Firebase client configuration and App Check site key before a live teacher build.',
      );
    }
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
      providerWeb: kIsWeb ? ReCaptchaV3Provider(siteKey) : null,
    );
  }

  // Wait for Firebase to restore a saved session so deep links like
  // /classes/rizal-4a don't bounce through the login page on refresh.
  await FirebaseAuth.instance.authStateChanges().first;

  runApp(const ProviderScope(child: EduLearnApp()));
}
