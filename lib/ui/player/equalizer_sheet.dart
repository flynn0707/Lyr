import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';
import '../../playback/equalizer_presets.dart';
import '../../state/app_scope.dart';
import '../../state/equalizer_controller.dart';

/// Opens the equalizer bottom sheet for the app's [EqualizerController].
Future<void> showEqualizerSheet(BuildContext context) {
  final controller = AppScope.read(context).equalizer;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => EqualizerSheet(controller: controller),
  );
}

class EqualizerSheet extends StatelessWidget {
  const EqualizerSheet({super.key, required this.controller});

  final EqualizerController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (!controller.isSupported) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 24),
              child: EmptyState(
                compact: true,
                icon: Icons.equalizer_rounded,
                title: 'Equalizer is an Android feature',
                message: 'In the browser, audio goes straight to the browser\'s own player. '
                    'Open Lyr on Android to shape the sound with presets and per-band sliders.',
              ),
            );
          }
          if (!controller.isReady) return _buildPending(context);
          return _buildControls(context);
        },
      ),
    );
  }

  Widget _buildPending(BuildContext context) {
    final theme = Theme.of(context);
    if (controller.failed) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(8, 0, 8, 24),
        child: EmptyState(
          compact: true,
          icon: Icons.equalizer_rounded,
          title: 'Equalizer unavailable',
          message: 'This device did not report any system equalizer bands.',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 16),
          Text(
            'Setting up the equalizer…',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Android creates the audio effect when the player starts. Play any track once, '
            'then open this sheet again.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final frequencies = controller.frequencies;
    final gains = controller.gains;
    final enabled = controller.enabled;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Equalizer',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        enabled ? 'On · ${controller.preset.label}' : 'Off',
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Switch(value: enabled, onChanged: controller.setEnabled),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                for (final preset in EqualizerPreset.values.where((p) => p.isSelectable))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(preset.label),
                      selected: controller.preset == preset,
                      onSelected: enabled ? (_) => controller.applyPreset(preset) : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Opacity(
            opacity: enabled ? 1 : 0.45,
            child: IgnorePointer(
              ignoring: !enabled,
              child: SizedBox(
                height: 252,
                child: Row(
                  children: [
                    for (var i = 0; i < frequencies.length; i++)
                      Expanded(
                        child: _BandSlider(
                          frequency: frequencies[i],
                          gain: gains[i],
                          minDb: controller.minDecibels,
                          maxDb: controller.maxDecibels,
                          onChanged: (value) => controller.setBandGain(i, value),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              enabled
                  ? 'Uses Android\'s built-in audio equalizer. Changes apply live and are saved on this device.'
                  : 'Turn the equalizer on to choose a preset or move the bands.',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _BandSlider extends StatelessWidget {
  const _BandSlider({
    required this.frequency,
    required this.gain,
    required this.minDb,
    required this.maxDb,
    required this.onChanged,
  });

  final double frequency;
  final double gain;
  final double minDb;
  final double maxDb;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = gain.clamp(minDb, maxDb).toDouble();
    final divisions = ((maxDb - minDb) * 2).round();
    return Column(
      children: [
        Text(
          formatGainDb(clamped),
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: Slider(
              value: clamped,
              min: minDb,
              max: maxDb,
              divisions: divisions > 0 ? divisions : null,
              onChanged: onChanged,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          formatBandFrequency(frequency),
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
