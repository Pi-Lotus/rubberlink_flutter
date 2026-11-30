// Firebase settings for the RubberLink project (rubberlink-app).
// Made from android/app/google-services.json, in the shape FlutterFire
// writes. These are app identifiers, not secrets: who can read or write
// what is set by the Firestore and Storage rules.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  /// Settings for this device, or null where Firebase isn't set up yet
  /// (only Android is, for now).
  static FirebaseOptions? get currentPlatform {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      _ => null,
    };
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDh8Vmf4X75g1Va084_kHg5WYDj8ecD-qw',
    appId: '1:584870781180:android:b5e3e7840c254de3607779',
    messagingSenderId: '584870781180',
    projectId: 'rubberlink-app',
    storageBucket: 'rubberlink-app.firebasestorage.app',
  );
}
