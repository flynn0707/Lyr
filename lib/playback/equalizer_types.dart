/// Plain data describing a device equalizer, shared by the Android
/// implementation and the no-op web stub.
class EqualizerBandData {
  const EqualizerBandData({required this.index, required this.centerFrequency, required this.gain});

  final int index;
  final double centerFrequency;
  final double gain;
}

class EqualizerState {
  const EqualizerState({
    required this.enabled,
    required this.minDecibels,
    required this.maxDecibels,
    required this.bands,
  });

  final bool enabled;
  final double minDecibels;
  final double maxDecibels;
  final List<EqualizerBandData> bands;
}
