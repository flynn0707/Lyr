import 'dart:io';

import 'package:just_audio/just_audio.dart';

import 'equalizer_types.dart';

/// Android implementation backed by just_audio's [AndroidEqualizer], which
/// uses the device's built-in system equalizer (the number of bands and their
/// centre frequencies depend on the phone's audio HAL).
class EqualizerSupport {
  EqualizerSupport() : _equalizer = Platform.isAndroid ? AndroidEqualizer() : null;

  final AndroidEqualizer? _equalizer;

  bool get isSupported => _equalizer != null;

  AudioPipeline? createPipeline() {
    final equalizer = _equalizer;
    if (equalizer == null) return null;
    return AudioPipeline(androidAudioEffects: [equalizer]);
  }

  Future<EqualizerState?> load() async {
    final equalizer = _equalizer;
    if (equalizer == null) return null;
    // Completes when the player first activates its audio effects.
    final parameters = await equalizer.parameters;
    return EqualizerState(
      enabled: equalizer.enabled,
      minDecibels: parameters.minDecibels,
      maxDecibels: parameters.maxDecibels,
      bands: [
        for (final band in parameters.bands)
          EqualizerBandData(
            index: band.index,
            centerFrequency: band.centerFrequency,
            gain: band.gain,
          ),
      ],
    );
  }

  Future<void> setEnabled(bool enabled) async {
    await _equalizer?.setEnabled(enabled);
  }

  Future<void> setBandGain(int index, double gain) async {
    final equalizer = _equalizer;
    if (equalizer == null) return;
    final parameters = await equalizer.parameters;
    if (index < 0 || index >= parameters.bands.length) return;
    await parameters.bands[index].setGain(gain);
  }
}
