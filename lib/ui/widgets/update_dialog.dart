import 'package:flutter/material.dart';

import '../../core/utils/release_notes.dart';
import '../../state/app_services.dart';
import '../../state/update_controller.dart';

/// Runs a forced update check (when possible) and shows the result in a dialog.
Future<void> checkForUpdatesAndShow(BuildContext context, AppServices services) async {
  final updates = services.updates;
  final messenger = ScaffoldMessenger.of(context);
  if (!updates.canCheck) {
    await updates.checkForUpdates(force: true);
    messenger.showSnackBar(
      SnackBar(content: Text(updates.errorMessage ?? 'Updates are not available in this build.')),
    );
    return;
  }
  await updates.checkForUpdates(force: true);
  if (!context.mounted) return;
  if (updates.status == UpdateStatus.error || updates.hasUpdate) {
    await showUpdateDialog(context, services);
  } else {
    messenger.showSnackBar(const SnackBar(content: Text('You are on the latest version.')));
  }
}

/// Dialog that shows update details, download progress and install action.
Future<void> showUpdateDialog(BuildContext context, AppServices services) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => ListenableBuilder(
      listenable: services.updates,
      builder: (context, _) {
        final updates = services.updates;
        final info = updates.update;
        final notes = info == null ? '' : formatReleaseNotes(info.releaseNotes);
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final busy = updates.isBusy;

        return AlertDialog(
          title: Text(info != null ? 'Update to ${info.versionName}' : 'Updates'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Installed: ${updates.currentVersionName} (build ${updates.currentVersionCode})',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (info != null) ...[
                  const SizedBox(height: 16),
                  Text("What's new", style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                    notes.isEmpty ? 'Bug fixes and improvements.' : notes,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
                if (updates.status == UpdateStatus.downloading) ...[
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: updates.progress > 0 ? updates.progress : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Downloading… ${(updates.progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (updates.status == UpdateStatus.readyToInstall) ...[
                  const SizedBox(height: 14),
                  Text(
                    'The Android installer is open. Confirm there to finish updating.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
                  ),
                ],
                if (updates.errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    updates.errorMessage!,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (info != null && !busy)
              TextButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  await updates.skipAvailableUpdate();
                },
                child: const Text('Skip this version'),
              ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            if (info != null)
              FilledButton(
                onPressed: busy ? null : () => updates.downloadAndInstall(),
                child: Text(
                  updates.status == UpdateStatus.downloading
                      ? 'Downloading…'
                      : (updates.status == UpdateStatus.readyToInstall
                          ? 'Install again'
                          : 'Download & install'),
                ),
              ),
          ],
        );
      },
    ),
  );
}
