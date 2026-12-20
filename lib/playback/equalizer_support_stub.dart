import 'package:just_audio/just_audio.dart';

import 'equalizer_types.dart';

/// No-op equalizer used on the web (and any platform without system effects).
class EqualizerSupport {
  bool get isSupported => false;

  /// The audio pipeline handed to the player, or null when unsupported.
  AudioPipeline? createPipeline() => null;

  /// Completes with the device equalizer's parameters once the player is
  /// active, or null when unsupported.
  Future<EqualizerState?> load() async => null;

  Future<void> setEnabled(bool enabled) async {}

  Future<void> setBandGain(int index, double gain) async {}
}
