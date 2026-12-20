import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lyr/playback/equalizer_presets.dart';
import 'package:lyr/playback/equalizer_support.dart';
import 'package:lyr/playback/equalizer_types.dart';
import 'package:lyr/state/equalizer_controller.dart';
import 'package:lyr/ui/player/equalizer_sheet.dart';

class _FakeEqualizerSupport extends EqualizerSupport {
  _FakeEqualizerSupport(this.state);

  final EqualizerState? state;
  bool enabled = false;
  int enabledCalls = 0;
  final Map<int, double> bandGains = {};

  @override
  bool get isSupported => true;

  @override
  Future<EqualizerState?> load() async => state;

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
    enabledCalls++;
  }

  @override
  Future<void> setBandGain(int index, double gain) async {
    bandGains[index] = gain;
  }
}

EqualizerState _state() => const EqualizerState(
      enabled: false,
      minDecibels: -12,
      maxDecibels: 12,
      bands: [
        EqualizerBandData(index: 0, centerFrequency: 100, gain: 0),
        EqualizerBandData(index: 1, centerFrequency: 1000, gain: 0),
        EqualizerBandData(index: 2, centerFrequency: 10000, gain: 0),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('gainsForPreset', () {
    const frequencies = [60.0, 230.0, 910.0, 3600.0, 14000.0];

    test('flat is silent on every band', () {
      expect(gainsForPreset(EqualizerPreset.flat, frequencies), everyElement(0));
      expect(gainsForPreset(EqualizerPreset.flat, const [100.0, 1000.0]), [0.0, 0.0]);
    });

    test('bass boost lifts lows more than highs; treble boost does the opposite', () {
      final bass = gainsForPreset(EqualizerPreset.bassBoost, frequencies);
      final treble = gainsForPreset(EqualizerPreset.trebleBoost, frequencies);
      expect(bass.first, 6.0);
      expect(bass.last, -1.0);
      expect(bass.first, greaterThan(bass.last));
      expect(treble.last, 6.0);
      expect(treble.first, -1.0);
      expect(treble.last, greaterThan(treble.first));
    });

    test('interpolates between anchor frequencies on a log axis', () {
      final gains = gainsForPreset(EqualizerPreset.bassBoost, const [910.0, 1800.0, 3600.0]);
      expect(gains[0], 0.0);
      expect(gains[1], inExclusiveRange(-1.0, 0.0));
      expect(gains[2], -1.0);
    });

    test('clamps to the device decibel range', () {
      for (final preset in EqualizerPreset.values.where((p) => p.isSelectable)) {
        final gains = gainsForPreset(
          preset,
          const [20.0, 60.0, 230.0, 910.0, 3600.0, 14000.0, 20000.0],
          minDecibels: -3,
          maxDecibels: 3,
        );
        expect(gains.every((gain) => gain >= -3 && gain <= 3), isTrue, reason: preset.name);
      }
    });

    test('handles empty or non-positive frequencies', () {
      expect(gainsForPreset(EqualizerPreset.rock, const []), isEmpty);
      // Non-positive frequencies are treated as 1 kHz for interpolation.
      final gains = gainsForPreset(EqualizerPreset.vocal, const [0.0]);
      expect(gains.single, inExclusiveRange(3.9, 4.0));
    });

    test('every selectable preset produces a distinct curve', () {
      final signatures = <String>{};
      for (final preset in EqualizerPreset.values.where((p) => p.isSelectable)) {
        final gains = gainsForPreset(preset, frequencies);
        expect(gains.length, frequencies.length);
        signatures.add(gains.map((gain) => gain.toStringAsFixed(2)).join(','));
      }
      expect(signatures.length, EqualizerPreset.values.where((p) => p.isSelectable).length);
    });
  });

  group('formatters', () {
    test('formatGainDb rounds to half decibels with a sign', () {
      expect(formatGainDb(0), '0 dB');
      expect(formatGainDb(0.2), '0 dB');
      expect(formatGainDb(3.0), '+3 dB');
      expect(formatGainDb(2.5), '+2.5 dB');
      expect(formatGainDb(-2.0), '-2 dB');
      expect(formatGainDb(1.24), '+1 dB');
      expect(formatGainDb(-1.4), '-1.5 dB');
    });

    test('formatBandFrequency switches to kHz from 1000 Hz', () {
      expect(formatBandFrequency(60), '60Hz');
      expect(formatBandFrequency(910), '910Hz');
      expect(formatBandFrequency(1000), '1kHz');
      expect(formatBandFrequency(3600), '3.6kHz');
      expect(formatBandFrequency(14000), '14kHz');
      expect(formatBandFrequency(12500), '12.5kHz');
    });
  });

  group('EqualizerController', () {
    late _FakeEqualizerSupport support;
    late EqualizerController controller;

    Future<EqualizerController> build({
      Map<String, Object> initialPrefs = const {},
      EqualizerState? state,
    }) async {
      SharedPreferences.setMockInitialValues(initialPrefs);
      final prefs = await SharedPreferences.getInstance();
      support = _FakeEqualizerSupport(state ?? _state());
      final result = EqualizerController(support: support, prefs: prefs);
      await result.init();
      return result;
    }

    test('defaults to flat and disabled, and pushes gains to the device', () async {
      controller = await build();
      expect(controller.isSupported, isTrue);
      expect(controller.isReady, isTrue);
      expect(controller.enabled, isFalse);
      expect(controller.preset, EqualizerPreset.flat);
      expect(controller.frequencies, [100.0, 1000.0, 10000.0]);
      expect(controller.gains, [0.0, 0.0, 0.0]);
      expect(controller.minDecibels, -12);
      expect(controller.maxDecibels, 12);
      expect(support.enabledCalls, 1);
      expect(support.enabled, isFalse);
      expect(support.bandGains, {0: 0.0, 1: 0.0, 2: 0.0});
    });

    test('restores the saved preset and enabled state', () async {
      controller = await build(initialPrefs: {
        'equalizer_enabled': true,
        'equalizer_preset': 'rock',
        'equalizer_gains': ['1.00', '2.00', '3.00'],
      });
      expect(controller.enabled, isTrue);
      expect(controller.preset, EqualizerPreset.rock);
      final expected = gainsForPreset(EqualizerPreset.rock, const [100.0, 1000.0, 10000.0]);
      expect(controller.gains, expected);
      expect(support.enabled, isTrue);
      for (var i = 0; i < expected.length; i++) {
        expect(support.bandGains[i], expected[i]);
      }
    });

    test('restores custom gains when their count matches the device bands', () async {
      controller = await build(initialPrefs: {
        'equalizer_preset': 'custom',
        'equalizer_gains': ['1.50', '-2.00', '99.00'],
      });
      expect(controller.preset, EqualizerPreset.custom);
      expect(controller.gains, [1.5, -2.0, 12.0]);
      expect(support.bandGains, {0: 1.5, 1: -2.0, 2: 12.0});
    });

    test('falls back to flat when saved custom gains do not fit this device', () async {
      controller = await build(initialPrefs: {
        'equalizer_preset': 'custom',
        'equalizer_gains': ['1.50'],
      });
      expect(controller.preset, EqualizerPreset.flat);
      expect(controller.gains, [0.0, 0.0, 0.0]);
    });

    test('setEnabled applies and persists', () async {
      controller = await build();
      await controller.setEnabled(true);
      expect(controller.enabled, isTrue);
      expect(support.enabled, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('equalizer_enabled'), isTrue);
      await controller.setEnabled(false);
      expect(support.enabled, isFalse);
      expect(prefs.getBool('equalizer_enabled'), isFalse);
    });

    test('moving a band switches to custom, clamps and persists', () async {
      controller = await build(initialPrefs: {'equalizer_enabled': true});
      await controller.setBandGain(1, 6.0);
      expect(controller.preset, EqualizerPreset.custom);
      expect(controller.gains[1], 6.0);
      expect(support.bandGains[1], 6.0);

      await controller.setBandGain(0, 100.0);
      expect(controller.gains[0], 12.0);
      expect(support.bandGains[0], 12.0);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('equalizer_preset'), 'custom');
      expect(prefs.getStringList('equalizer_gains'), ['12.00', '6.00', '0.00']);
      expect(prefs.getBool('equalizer_enabled'), isTrue);
    });

    test('applyPreset recalculates every band and persists the preset', () async {
      controller = await build();
      await controller.applyPreset(EqualizerPreset.bassBoost);
      final expected =
          gainsForPreset(EqualizerPreset.bassBoost, const [100.0, 1000.0, 10000.0]);
      expect(controller.preset, EqualizerPreset.bassBoost);
      expect(controller.gains, expected);
      for (var i = 0; i < expected.length; i++) {
        expect(support.bandGains[i], expected[i]);
      }
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('equalizer_preset'), 'bassBoost');
      // Custom is not a preset the user can apply directly.
      await controller.applyPreset(EqualizerPreset.custom);
      expect(controller.preset, EqualizerPreset.bassBoost);
    });

    test('reports an empty device response as failed', () async {
      controller = await build(state: const EqualizerState(
        enabled: false,
        minDecibels: -12,
        maxDecibels: 12,
        bands: [],
      ));
      expect(controller.isReady, isFalse);
      expect(controller.failed, isTrue);
    });

    test('does nothing on an unsupported platform', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      controller = EqualizerController(support: EqualizerSupport(), prefs: prefs);
      await controller.init();
      expect(controller.isSupported, isFalse);
      expect(controller.isReady, isFalse);
      expect(controller.failed, isFalse);
      await controller.setEnabled(true);
      await controller.applyPreset(EqualizerPreset.rock);
      expect(controller.enabled, isFalse);
    });

    testWidgets('sheet explains that the equalizer is Android-only when unsupported', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final unsupported = EqualizerController(support: EqualizerSupport(), prefs: prefs);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: EqualizerSheet(controller: unsupported)),
      ));
      expect(find.text('Equalizer is an Android feature'), findsOneWidget);
    });

    testWidgets('sheet shows presets and one slider per band, and toggles enable', (tester) async {
      controller = await build();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: EqualizerSheet(controller: controller)),
      ));
      expect(find.text('Equalizer'), findsOneWidget);
      expect(find.text('Flat'), findsOneWidget);
      expect(find.text('Bass boost'), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(3));
      expect(find.text('100Hz'), findsOneWidget);
      expect(find.text('10kHz'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(controller.enabled, isTrue);
      expect(find.text('On · Flat'), findsOneWidget);

      await tester.tap(find.text('Bass boost'));
      await tester.pumpAndSettle();
      expect(controller.preset, EqualizerPreset.bassBoost);
      expect(find.text('On · Bass boost'), findsOneWidget);
    });
  });
}
