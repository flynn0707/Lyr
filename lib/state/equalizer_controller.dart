import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../playback/equalizer_presets.dart';
import '../playback/equalizer_support.dart';

/// Owns the Android system equalizer: reads the device's bands once the player
/// is active, applies presets or manual gains, and remembers the user's
/// settings between launches.
class EqualizerController extends ChangeNotifier {
  EqualizerController({required EqualizerSupport support, required SharedPreferences prefs})
      : _support = support,
        _prefs = prefs;

  static const _kEnabled = 'equalizer_enabled';
  static const _kGains = 'equalizer_gains';
  static const _kPreset = 'equalizer_preset';

  final EqualizerSupport _support;
  final SharedPreferences _prefs;

  bool _initialized = false;
  bool _loading = false;
  bool _failed = false;
  bool _enabled = false;
  double _minDecibels = -12;
  double _maxDecibels = 12;
  List<double> _frequencies = const [];
  List<double> _gains = const [];
  EqualizerPreset _preset = EqualizerPreset.flat;

  bool get isSupported => _support.isSupported;

  /// True once the device bands are known and can be adjusted.
  bool get isReady => _frequencies.isNotEmpty;
  bool get isLoading => _loading;
  bool get failed => _failed;
  bool get enabled => _enabled;
  double get minDecibels => _minDecibels;
  double get maxDecibels => _maxDecibels;
  List<double> get frequencies => List.unmodifiable(_frequencies);
  List<double> get gains => List.unmodifiable(_gains);
  EqualizerPreset get preset => _preset;

  /// The pipeline to give the player. Must be obtained before the player is
  /// constructed.
  AudioPipeline? createPipeline() => _support.createPipeline();

  /// Loads the device bands and applies saved settings. On Android the
  /// underlying parameters future completes after the player activates its
  /// audio effects (the first time a track is loaded), so this may stay
  /// pending for a while; listeners are notified when it finishes.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    if (!_support.isSupported) return;
    _loading = true;
    notifyListeners();
    try {
      final state = await _support.load();
      if (state == null || state.bands.isEmpty) {
        _loading = false;
        _failed = true;
        notifyListeners();
        return;
      }
      _minDecibels = state.minDecibels;
      _maxDecibels = state.maxDecibels;
      _frequencies = [for (final band in state.bands) band.centerFrequency];
      _enabled = _prefs.getBool(_kEnabled) ?? false;

      final savedPreset = _prefs.getString(_kPreset);
      _preset = EqualizerPreset.values.firstWhere(
        (preset) => preset.name == savedPreset,
        orElse: () => EqualizerPreset.flat,
      );
      final savedGains = _prefs
          .getStringList(_kGains)
          ?.map(double.tryParse)
          .whereType<double>()
          .toList();
      if (_preset == EqualizerPreset.custom &&
          savedGains != null &&
          savedGains.length == _frequencies.length) {
        _gains = [
          for (final gain in savedGains) gain.clamp(_minDecibels, _maxDecibels).toDouble(),
        ];
      } else {
        if (!_preset.isSelectable) _preset = EqualizerPreset.flat;
        _gains = gainsForPreset(
          _preset,
          _frequencies,
          minDecibels: _minDecibels,
          maxDecibels: _maxDecibels,
        );
      }
      _loading = false;
      notifyListeners();

      await _support.setEnabled(_enabled);
      for (var i = 0; i < _gains.length; i++) {
        await _support.setBandGain(i, _gains[i]);
      }
    } catch (_) {
      _loading = false;
      _failed = true;
      notifyListeners();
    }
  }

  Future<void> setEnabled(bool value) async {
    if (!isSupported) return;
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    await _support.setEnabled(value);
    await _prefs.setBool(_kEnabled, value);
  }

  /// Sets one band's gain in dB. Selecting a manual gain switches the preset
  /// to [EqualizerPreset.custom].
  Future<void> setBandGain(int index, double value) async {
    if (!isReady || index < 0 || index >= _gains.length) return;
    final clamped = value.clamp(_minDecibels, _maxDecibels).toDouble();
    if ((_gains[index] - clamped).abs() < 0.01) return;
    _gains = [..._gains]..[index] = clamped;
    _preset = EqualizerPreset.custom;
    notifyListeners();
    await _support.setBandGain(index, clamped);
    await _persist();
  }

  Future<void> applyPreset(EqualizerPreset preset) async {
    if (!isReady || !preset.isSelectable) return;
    _preset = preset;
    _gains = gainsForPreset(
      preset,
      _frequencies,
      minDecibels: _minDecibels,
      maxDecibels: _maxDecibels,
    );
    notifyListeners();
    for (var i = 0; i < _gains.length; i++) {
      await _support.setBandGain(i, _gains[i]);
    }
    await _persist();
  }

  Future<void> _persist() async {
    await _prefs.setBool(_kEnabled, _enabled);
    await _prefs.setString(_kPreset, _preset.name);
    await _prefs.setStringList(_kGains, [for (final gain in _gains) gain.toStringAsFixed(2)]);
  }
}
