// Generated from this project's registered Firebase apps. Contains public client configuration only.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class RegisteredFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError(
      'Register this platform in Firebase before running it.',
    );
  }

  static const android = FirebaseOptions(
    apiKey: "AIzaSyCh4k5C8QFIOniMXO9UJDnJ41dI7qdPJBY",
    appId: "1:732525390121:android:e29aab2f1a66eb14322f38",
    messagingSenderId: "732525390121",
    projectId: "edulearn-students-6f82",
    storageBucket: "edulearn-students-6f82.firebasestorage.app",
    authDomain: "edulearn-students-6f82.firebaseapp.com",
  );
  static const web = FirebaseOptions(
    apiKey: "AIzaSyCvXKSbMHwNusKdGfn6k1weL_KNaNstS0A",
    appId: "1:732525390121:web:f418733247304593322f38",
    messagingSenderId: "732525390121",
    projectId: "edulearn-students-6f82",
    storageBucket: "edulearn-students-6f82.firebasestorage.app",
    authDomain: "edulearn-students-6f82.firebaseapp.com",
  );
}
