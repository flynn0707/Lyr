import 'dart:math' as math;

/// The equalizer presets offered in the UI. [custom] is selected
/// automatically once the user moves a band by hand.
enum EqualizerPreset { flat, bassBoost, trebleBoost, vocal, rock, electronic, classical, custom }

extension EqualizerPresetInfo on EqualizerPreset {
  String get label => switch (this) {
        EqualizerPreset.flat => 'Flat',
        EqualizerPreset.bassBoost => 'Bass boost',
        EqualizerPreset.trebleBoost => 'Treble boost',
        EqualizerPreset.vocal => 'Vocal',
        EqualizerPreset.rock => 'Rock',
        EqualizerPreset.electronic => 'Electronic',
        EqualizerPreset.classical => 'Classical',
        EqualizerPreset.custom => 'Custom',
      };

  /// Whether this is a selectable preset (everything except [custom]).
  bool get isSelectable => this != EqualizerPreset.custom;
}

/// Anchor frequencies (Hz) the preset curves are defined at.
const List<double> _anchorFrequencies = [60, 230, 910, 3600, 14000];

/// Gain (dB) at each anchor frequency. Curves are interpolated on a
/// logarithmic frequency axis so they work with any number of device bands.
const Map<EqualizerPreset, List<double>> _presetCurves = {
  EqualizerPreset.flat: [0, 0, 0, 0, 0],
  EqualizerPreset.bassBoost: [6, 3, 0, -1, -1],
  EqualizerPreset.trebleBoost: [-1, 0, 1, 4, 6],
  EqualizerPreset.vocal: [-2, 0, 4, 3, 0],
  EqualizerPreset.rock: [4, 2, -1, 2, 4],
  EqualizerPreset.electronic: [5, 2, 0, 2, 5],
  EqualizerPreset.classical: [3, 1, -1, 1, 3],
};

double _curveValue(List<double> values, double frequency) {
  if (frequency <= _anchorFrequencies.first) return values.first;
  if (frequency >= _anchorFrequencies.last) return values.last;
  for (var i = 0; i < _anchorFrequencies.length - 1; i++) {
    final low = _anchorFrequencies[i];
    final high = _anchorFrequencies[i + 1];
    if (frequency >= low && frequency <= high) {
      final t = (math.log(frequency / low) / math.log(high / low)).clamp(0.0, 1.0);
      return values[i] + (values[i + 1] - values[i]) * t;
    }
  }
  return values.last;
}

/// Computes the gain for every band frequency of [preset], clamped to the
/// device's decibel range.
List<double> gainsForPreset(
  EqualizerPreset preset,
  List<double> frequencies, {
  double minDecibels = -12,
  double maxDecibels = 12,
}) {
  final curve = _presetCurves[preset] ?? _presetCurves[EqualizerPreset.flat]!;
  final low = math.min(minDecibels, maxDecibels);
  final high = math.max(minDecibels, maxDecibels);
  return [
    for (final frequency in frequencies)
      _curveValue(curve, frequency <= 0 ? 1000 : frequency).clamp(low, high).toDouble(),
  ];
}

/// Formats a band centre frequency, e.g. `60Hz`, `910Hz`, `3.6kHz`, `14kHz`.
String formatBandFrequency(double hertz) {
  if (hertz >= 1000) {
    final kilo = hertz / 1000;
    final rounded = kilo.roundToDouble();
    return '${(kilo - rounded).abs() < 0.05 ? rounded.toStringAsFixed(0) : kilo.toStringAsFixed(1)}kHz';
  }
  return '${hertz.round()}Hz';
}

/// Formats a gain rounded to the slider's half-decibel steps, e.g. `+3 dB`.
String formatGainDb(double decibels) {
  final rounded = (decibels * 2).round() / 2;
  if (rounded == 0) return '0 dB';
  final sign = rounded > 0 ? '+' : '';
  final text = (rounded - rounded.roundToDouble()).abs() < 0.01
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(1);
  return '$sign$text dB';
}
