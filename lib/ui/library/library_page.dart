import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/show_card.dart';
import '../../core/widgets/track_tile.dart';
import '../../models/playlist.dart';
import '../../state/app_scope.dart';
import '../podcasts/podcast_show_page.dart';
import '../widgets/playlist_name_dialog.dart';
import '../widgets/track_actions.dart';
import 'downloaded_page.dart';
import 'history_page.dart';
import 'liked_page.dart';
import 'local_tracks_page.dart';
import 'playlist_detail_page.dart';
import 'radio_favorites_page.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    final downloads = services.downloads;
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([library, playback, downloads]),
        builder: (context, _) {
          final liked = library.likedTracks;
          final local = library.localTracks;
          final radioFavorites = library.radioFavorites;
          final history = library.history;
          final playlists = library.playlists;
          final podcasts = library.podcastSubscriptions;
          final downloaded = downloads.downloads;
          final recentTracks = history.map((entry) => entry.track).toList();

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'Library',
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.15,
                    children: [
                      _LibraryTile(
                        icon: Icons.favorite_rounded,
                        label: 'Liked songs',
                        count: liked.length,
                        onTap: () => _open(context, const LikedPage()),
                      ),
                      _LibraryTile(
                        icon: Icons.folder_rounded,
                        label: 'On this device',
                        count: local.length,
                        onTap: () => _open(context, const LocalTracksPage()),
                      ),
                      _LibraryTile(
                        icon: Icons.radio_rounded,
                        label: 'Radio favourites',
                        count: radioFavorites.length,
                        onTap: () => _open(context, const RadioFavoritesPage()),
                      ),
                      _LibraryTile(
                        icon: Icons.history_rounded,
                        label: 'Recently played',
                        count: history.length,
                        onTap: () => _open(context, const HistoryPage()),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: _LibraryTile(
                    icon: Icons.download_rounded,
                    label: 'Downloads',
                    subtitle: downloads.isSupported
                        ? '${downloaded.length} ${downloaded.length == 1 ? 'episode' : 'episodes'} ready offline'
                        : 'Available in the Android app',
                    onTap: () => _open(context, const DownloadedPage()),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Playlists',
                  actionLabel: 'New playlist',
                  onAction: () async {
                    final name = await showPlaylistNameDialog(context);
                    if (name == null || !context.mounted) return;
                    await library.createPlaylist(name);
                  },
                ),
              ),
              if (playlists.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'No playlists yet. Create one, or add songs to a playlist from any song\'s menu.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 190,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: playlists.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 2),
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        return _PlaylistCard(
                          playlist: playlist,
                          onTap: () => _open(context, PlaylistDetailPage(playlistId: playlist.id)),
                        );
                      },
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Podcasts',
                  subtitle: podcasts.isEmpty
                      ? 'Subscribe to shows you find in Search and they appear here'
                      : null,
                ),
              ),
              if (podcasts.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 236,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: podcasts.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 2),
                      itemBuilder: (context, index) {
                        final show = podcasts[index];
                        return ShowCard(
                          show: show,
                          onTap: () => Navigator.of(context).push(PodcastShowPage.route(show)),
                        );
                      },
                    ),
                  ),
                ),
              if (history.isNotEmpty)
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: 'Recently played',
                    actionLabel: history.length > 8 ? 'Show all' : null,
                    onAction: history.length > 8 ? () => _open(context, const HistoryPage()) : null,
                  ),
                ),
              if (history.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  sliver: SliverList.builder(
                    itemCount: math.min(8, history.length),
                    itemBuilder: (context, index) {
                      final track = history[index].track;
                      return TrackTile(
                        track: track,
                        isCurrent: playback.currentTrack?.id == track.id,
                        isPlaying: playback.isPlaying,
                        onTap: () => playback.playTrack(track, context: recentTracks),
                        onMore: () => showTrackActions(
                          context,
                          track,
                          contextTracks: recentTracks,
                        ),
                      );
                    },
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          );
        },
      ),
    );
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.icon,
    required this.label,
    this.count,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int? count;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      subtitle ?? '$count',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist, required this.onTap});

  final Playlist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = playlist.tracks.isNotEmpty ? playlist.tracks.first.artworkUrl : null;
    return SizedBox(
      width: 136,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Artwork(url: cover, size: 128, radius: 18, icon: Icons.queue_music_rounded),
              const SizedBox(height: 8),
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                '${playlist.tracks.length} ${playlist.tracks.length == 1 ? 'song' : 'songs'}',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
