import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// The analytics transport. Abstracted so tests never touch the Firebase SDK,
/// and so builds without Firebase configuration can run in no-op mode.
abstract class AnalyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> logEvent(String name, Map<String, Object> parameters);
  Future<void> logScreenView(String screenName);
}

/// Google Analytics for Firebase transport.
class FirebaseAnalyticsBackend implements AnalyticsBackend {
  FirebaseAnalyticsBackend(this._analytics);

  final FirebaseAnalytics _analytics;

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      _analytics.setAnalyticsCollectionEnabled(enabled);

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) =>
      _analytics.logEvent(name: name, parameters: parameters);

  @override
  Future<void> logScreenView(String screenName) =>
      _analytics.logScreenView(screenName: screenName);
}

/// Thin, failure-proof wrapper around Google Analytics for Firebase.
///
/// - Analytics is on by default and can be turned off from Settings → Data &
///   privacy (`analyticsEnabled` preference). Turning it off calls
///   `setAnalyticsCollectionEnabled(false)`, so the SDK stops collecting.
/// - Only anonymous events are logged: never search queries, track titles,
///   server addresses or any other personal data.
/// - Every call is a no-op when the user opted out, when Firebase is not
///   configured, or on unsupported platforms. Errors are swallowed so
///   analytics can never break playback or the UI.
class AnalyticsService {
  AnalyticsService({AnalyticsBackend? backend}) : _backend = backend;

  final AnalyticsBackend? _backend;
  bool _enabled = true;

  /// Whether a working Firebase backend is attached.
  bool get isAvailable => _backend != null;

  /// Whether the user allows analytics collection.
  bool get enabled => _enabled;

  /// Creates the service and initializes Firebase when it is configured.
  /// Never throws: initialization failures leave the service in no-op mode.
  static Future<AnalyticsService> create({required bool enabled}) async {
    AnalyticsBackend? backend;
    try {
      if (DefaultFirebaseOptions.isConfigured) {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
        }
        backend = FirebaseAnalyticsBackend(FirebaseAnalytics.instance);
      } else {
        debugPrint('Lyr analytics: Firebase is not configured; analytics disabled.');
      }
    } catch (error) {
      debugPrint('Lyr analytics: Firebase initialization failed ($error).');
    }
    final service = AnalyticsService(backend: backend);
    await service.setEnabled(enabled);
    return service;
  }

  /// Applies the user's choice to the service and the Firebase SDK.
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    final backend = _backend;
    if (backend == null) return;
    try {
      await backend.setCollectionEnabled(enabled);
    } catch (_) {
      // Never let analytics failures surface to the user.
    }
  }

  /// Logs a screen view, for example `home`, `search`, `library`, `settings`.
  void logScreen(String screenName) {
    if (!_enabled) return;
    final backend = _backend;
    if (backend == null || screenName.isEmpty) return;
    _fire(() => backend.logScreenView(screenName));
  }

  /// Logs an anonymous event. Values must be [String] or [num] (Firebase
  /// Analytics parameter types).
  void logEvent(String name, [Map<String, Object> parameters = const {}]) {
    if (!_enabled) return;
    final backend = _backend;
    if (backend == null) return;
    _fire(() => backend.logEvent(name, Map<String, Object>.unmodifiable(parameters)));
  }

  void _fire(Future<void> Function() action) {
    unawaited(() async {
      try {
        await action();
      } catch (_) {
        // Analytics is best-effort only.
      }
    }());
  }
}
