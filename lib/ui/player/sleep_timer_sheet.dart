import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../state/app_scope.dart';

/// Bottom sheet for choosing when playback should stop.
Future<void> showSleepTimerSheet(BuildContext context) {
  final services = AppScope.read(context);
  return showAppSheet<void>(context, (sheetContext) {
    final playback = services.playback;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: playback,
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final remaining = playback.sleepRemaining;

          Widget option({
            required IconData icon,
            required String label,
            required bool selected,
            required VoidCallback onTap,
          }) {
            return ListTile(
              leading: Icon(icon, color: selected ? scheme.primary : null),
              title: Text(label),
              trailing: selected ? Icon(Icons.check_circle_rounded, color: scheme.primary) : null,
              onTap: () {
                onTap();
                Navigator.of(sheetContext).pop();
              },
            );
          }

          final status = remaining != null
              ? 'Playback stops in ${formatClock(remaining)}.'
              : (playback.sleepAtEndOfTrack
                  ? 'Playback stops when the current track ends.'
                  : 'Choose when playback should stop.');

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text(
                    'Sleep timer',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    status,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                option(
                  icon: Icons.timer_off_outlined,
                  label: 'Off',
                  selected: !playback.hasSleepTimer,
                  onTap: () => playback.setSleepTimer(null),
                ),
                for (final minutes in const [15, 30, 45, 60, 90])
                  option(
                    icon: Icons.timer_outlined,
                    label: '$minutes minutes',
                    selected: remaining != null &&
                        remaining > Duration.zero &&
                        remaining <= Duration(minutes: minutes) &&
                        remaining > Duration(minutes: minutes - 15),
                    onTap: () => playback.setSleepTimer(Duration(minutes: minutes)),
                  ),
                option(
                  icon: Icons.music_note_rounded,
                  label: 'End of current track',
                  selected: playback.sleepAtEndOfTrack,
                  onTap: () => playback.setSleepAtEndOfTrack(enabled: true),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  });
}
