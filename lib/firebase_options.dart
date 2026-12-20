import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Firebase project options used by Google Analytics for Firebase.
///
/// Fill these in from the Firebase console (Project settings → Your apps):
/// - Android: values from `android/app/google-services.json` for the app with
///   package name `app.lyr.player`.
/// - Web: values from the Web app config snippet (Project settings → Your
///   apps → Web app → SDK setup and configuration → Config).
///
/// These are public client identifiers, not secrets. The apps only initialize
/// Firebase when the values no longer contain the `REPLACE_` placeholder.
class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static const String _placeholder = 'REPLACE_';

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCaG-n5MwPbuTFTin-jLLwEXcFy5ARFqEU',
    appId: '1:1088232560005:android:69b66291adc816bf4860ec',
    messagingSenderId: '1088232560005',
    projectId: 'linkus-164606',
    storageBucket: 'linkus-164606.firebasestorage.app',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'REPLACE_WEB_API_KEY',
    appId: 'REPLACE_WEB_APP_ID',
    messagingSenderId: 'REPLACE_MESSAGING_SENDER_ID',
    projectId: 'REPLACE_PROJECT_ID',
    authDomain: 'REPLACE_AUTH_DOMAIN',
    storageBucket: 'REPLACE_STORAGE_BUCKET',
    measurementId: 'REPLACE_MEASUREMENT_ID',
  );

  static bool _isConfigured(FirebaseOptions options) =>
      !options.apiKey.contains(_placeholder) &&
      !options.appId.contains(_placeholder) &&
      !options.projectId.contains(_placeholder) &&
      !options.messagingSenderId.contains(_placeholder);

  static bool get isConfigured {
    if (kIsWeb) return _isConfigured(web);
    return defaultTargetPlatform == TargetPlatform.android && _isConfigured(android);
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      if (!_isConfigured(web)) {
        throw UnsupportedError('Firebase web options are not configured.');
      }
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        if (!_isConfigured(android)) {
          throw UnsupportedError('Firebase Android options are not configured.');
        }
        return android;
      default:
        throw UnsupportedError('Firebase is only configured for Android and Web in Lyr.');
    }
  }
}
