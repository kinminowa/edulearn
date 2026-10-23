// DEMO SETTINGS — the app runs on your computer with the Firebase emulators
// (project "demo-edulearn"). No Firebase account or internet project needed.
//
// When you're ready to go live with a real Firebase project, run this in
// this app's folder and it will replace this whole file with your keys:
//
//   dart pub global activate flutterfire_cli
//   flutterfire configure
//
// (Pick the same Firebase project for the teacher and admin websites.)

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
    apiKey: String.fromEnvironment(
      'FIREBASE_API_KEY',
      defaultValue: 'demo-api-key',
    ),
    appId: String.fromEnvironment(
      'FIREBASE_APP_ID',
      defaultValue: '1:000000000000:web:0000000000000000000000',
    ),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_MESSAGING_SENDER_ID',
      defaultValue: '000000000000',
    ),
    projectId: String.fromEnvironment(
      'FIREBASE_PROJECT_ID',
      defaultValue: 'demo-edulearn',
    ),
    authDomain: String.fromEnvironment(
      'FIREBASE_AUTH_DOMAIN',
      defaultValue: 'demo-edulearn.firebaseapp.com',
    ),
    storageBucket: String.fromEnvironment(
      'FIREBASE_STORAGE_BUCKET',
      defaultValue: 'demo-edulearn.appspot.com',
    ),
  );
}
