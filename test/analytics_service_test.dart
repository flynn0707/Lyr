import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/data/analytics/analytics_service.dart';
import 'package:lyr/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend implements AnalyticsBackend {
  final List<bool> collectionCalls = [];
  final List<String> screens = [];
  final List<({String name, Map<String, Object> parameters})> events = [];
  bool fail = false;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    collectionCalls.add(enabled);
  }

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    if (fail) throw StateError('boom');
    events.add((name: name, parameters: parameters));
  }

  @override
  Future<void> logScreenView(String screenName) async {
    if (fail) throw StateError('boom');
    screens.add(screenName);
  }
}

void main() {
  group('AnalyticsService', () {
    test('forwards events and screens when enabled', () async {
      final backend = _FakeBackend();
      final service = AnalyticsService(backend: backend);

      expect(service.isAvailable, isTrue);
      expect(service.enabled, isTrue);

      service.logScreen('home');
      service.logEvent('play_track', {'source': 'saavn', 'kind': 'song'});
      await Future<void>.delayed(Duration.zero);

      expect(backend.screens, ['home']);
      expect(backend.events, hasLength(1));
      expect(backend.events.single.name, 'play_track');
      expect(backend.events.single.parameters, {'source': 'saavn', 'kind': 'song'});
    });

    test('setEnabled forwards the collection flag and stops logging when off', () async {
      final backend = _FakeBackend();
      final service = AnalyticsService(backend: backend);

      await service.setEnabled(false);
      expect(service.enabled, isFalse);
      expect(backend.collectionCalls, [false]);

      service.logScreen('settings');
      service.logEvent('search', {'results': 3});
      await Future<void>.delayed(Duration.zero);
      expect(backend.screens, isEmpty);
      expect(backend.events, isEmpty);

      await service.setEnabled(true);
      expect(backend.collectionCalls, [false, true]);
      service.logEvent('search', {'results': 3});
      await Future<void>.delayed(Duration.zero);
      expect(backend.events, hasLength(1));
    });

    test('no-op without a backend and never throws on backend failures', () async {
      final offline = AnalyticsService();
      expect(offline.isAvailable, isFalse);
      await offline.setEnabled(true);
      offline.logScreen('home');
      offline.logEvent('app_start', {'build': 1});

      final failing = _FakeBackend()..fail = true;
      final service = AnalyticsService(backend: failing);
      service.logScreen('home');
      service.logEvent('app_start', {'build': 1});
      await Future<void>.delayed(Duration.zero);
      // Reaching here means the asynchronous failures were swallowed.
      expect(failing.events, isEmpty);
    });
  });

  group('SettingsController analytics preference', () {
    test('defaults to on and persists opt-out', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsController(prefs);
      expect(settings.analyticsEnabled, isTrue);

      await settings.setAnalyticsEnabled(false);
      expect(settings.analyticsEnabled, isFalse);
      expect(prefs.getBool('analytics_enabled'), isFalse);

      final reloaded = SettingsController(prefs);
      expect(reloaded.analyticsEnabled, isFalse);
    });
  });
}
