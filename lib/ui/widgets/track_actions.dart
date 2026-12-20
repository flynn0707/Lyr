import 'package:flutter/material.dart';

import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/artwork.dart';
import '../../models/track.dart';
import '../../state/app_scope.dart';
import 'add_to_playlist_sheet.dart';

/// The one context menu used for tracks everywhere in the app.
Future<void> showTrackActions(
  BuildContext context,
  Track track, {
  List<Track>? contextTracks,
  VoidCallback? onRemoveFromPlaylist,
  VoidCallback? onRemoveDownload,
}) {
  final services = AppScope.read(context);
  final playback = services.playback;
  final library = services.library;
  final downloads = services.downloads;
  final messenger = ScaffoldMessenger.of(context);
  final pageContext = context;

  return showAppSheet<void>(context, (sheetContext) {
    final theme = Theme.of(sheetContext);
    final scheme = theme.colorScheme;

    void close() => Navigator.of(sheetContext).pop();

    Widget action(IconData icon, String label, VoidCallback onTap, {Color? color}) {
      return ListTile(
        dense: true,
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
        onTap: onTap,
      );
    }

    final extra = track.extra;
    final infoParts = <String>[
      if ((extra['country'] ?? '').toString().isNotEmpty) (extra['country']).toString(),
      if ((extra['bitrate'] as num?) != null && (extra['bitrate'] as num) > 0)
        '${extra['bitrate']} kbps',
      if ((extra['codec'] ?? '').toString().isNotEmpty) (extra['codec']).toString(),
    ];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(
              children: [
                Artwork(
                  url: track.artworkUrl,
                  size: 56,
                  radius: 14,
                  icon: track.isRadio
                      ? Icons.radio_rounded
                      : (track.isEpisode ? Icons.podcasts_rounded : Icons.music_note_rounded),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      if (infoParts.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            infoParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(indent: 16, endIndent: 16),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  action(Icons.play_arrow_rounded, 'Play now', () {
                    close();
                    playback.playTrack(track, context: contextTracks);
                  }),
                  action(Icons.queue_play_next_rounded, 'Play next', () async {
                    close();
                    await playback.playNext(track);
                    messenger.showSnackBar(
                      SnackBar(content: Text('"${track.title}" plays next')),
                    );
                  }),
                  action(Icons.add_to_queue_rounded, 'Add to queue', () async {
                    close();
                    await playback.addToQueue(track);
                    messenger.showSnackBar(
                      SnackBar(content: Text('Added "${track.title}" to the queue')),
                    );
                  }),
                  action(Icons.playlist_add_rounded, 'Add to playlist', () {
                    close();
                    if (!pageContext.mounted) return;
                    showAddToPlaylistSheet(pageContext, track);
                  }),
                  ListenableBuilder(
                    listenable: library,
                    builder: (context, _) {
                      final selected = track.isRadio
                          ? library.isRadioFavorite(track.id)
                          : library.isLiked(track.id);
                      final label = track.isRadio
                          ? (selected ? 'Remove from favourite stations' : 'Add to favourite stations')
                          : (selected ? 'Remove from liked songs' : 'Add to liked songs');
                      return action(
                        selected ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        label,
                        () async {
                          final nowSelected = track.isRadio
                              ? await library.toggleRadioFavorite(track)
                              : await library.toggleLike(track);
                          close();
                          messenger.showSnackBar(SnackBar(
                            content: Text(nowSelected
                                ? (track.isRadio ? 'Station saved to favourites' : 'Added to liked songs')
                                : (track.isRadio ? 'Removed from favourite stations' : 'Removed from liked songs')),
                          ));
                        },
                        color: selected ? scheme.primary : null,
                      );
                    },
                  ),
                  if (!track.isLive &&
                      track.isPlayable &&
                      track.sourceId != 'local' &&
                      !track.uri.startsWith('blob:'))
                    ListenableBuilder(
                      listenable: downloads,
                      builder: (context, _) {
                        if (!downloads.isSupported) {
                          return const ListTile(
                            dense: true,
                            enabled: false,
                            leading: Icon(Icons.download_for_offline_outlined),
                            title: Text('Download for offline listening'),
                            subtitle: Text('Available in the Android app'),
                          );
                        }
                        final downloaded = downloads.isDownloaded(track.id);
                        if (downloaded && onRemoveDownload != null) {
                          // The page that opened this sheet offers its own
                          // "Remove download" action.
                          return const SizedBox.shrink();
                        }
                        if (downloaded) {
                          return action(Icons.download_done_rounded, 'Remove download', () async {
                            close();
                            await downloads.removeDownload(track.id);
                            messenger.showSnackBar(SnackBar(
                              content: Text('Removed download for "${track.title}"'),
                            ));
                          }, color: scheme.primary);
                        }
                        if (downloads.isDownloading(track.id)) {
                          final progress = downloads.progressFor(track.id);
                          return ListTile(
                            dense: true,
                            leading: const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                            title: Text(
                              'Downloading… ${(progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                            ),
                            subtitle: const Text('You can keep browsing while it finishes'),
                            onTap: close,
                          );
                        }
                        final error = downloads.errorFor(track.id);
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            action(
                              Icons.download_for_offline_outlined,
                              error == null ? 'Download for offline listening' : 'Retry download',
                              () async {
                                close();
                                final ok = await downloads.download(track);
                                messenger.showSnackBar(SnackBar(
                                  content: Text(ok
                                      ? 'Saved "${track.title}" for offline listening'
                                      : (downloads.errorFor(track.id) ?? 'Download failed')),
                                ));
                              },
                            ),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(56, 0, 16, 6),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    error,
                                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  if (onRemoveFromPlaylist != null)
                    action(Icons.playlist_remove_rounded, 'Remove from this playlist', () {
                      close();
                      onRemoveFromPlaylist();
                    }),
                  if (onRemoveDownload != null)
                    action(Icons.download_done_rounded, 'Remove download', () {
                      close();
                      onRemoveDownload();
                    }),
                  if (track.sourceId == 'local')
                    action(Icons.delete_outline_rounded, 'Remove from this device', () async {
                      close();
                      await library.removeLocalTrack(track.id);
                      messenger.showSnackBar(
                        SnackBar(content: Text('Removed "${track.title}" from this device')),
                      );
                    }, color: scheme.error),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  });
}
