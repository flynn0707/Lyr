import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/show_card.dart';
import '../../state/app_scope.dart';
import '../../state/app_services.dart';
import '../library/collection_page.dart';
import '../podcasts/podcast_show_page.dart';
import '../widgets/collection_card.dart';
import '../widgets/track_actions.dart';
import '../widgets/track_card.dart';
import '../widgets/update_dialog.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpenSearch, required this.onOpenLibrary});

  final VoidCallback onOpenSearch;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final catalog = services.catalog;
    final updates = services.updates;
    final library = services.library;

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([catalog, updates, library]),
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final sections = catalog.sections;
          final showSkeleton = catalog.isLoading && sections.isEmpty;

          return RefreshIndicator(
            onRefresh: catalog.refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                greetingForHour(DateTime.now().hour),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                AppConfig.appName,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: onOpenSearch,
                          icon: const Icon(Icons.search_rounded),
                          tooltip: 'Search',
                        ),
                      ],
                    ),
                  ),
                ),
                if (updates.hasUnskippedUpdate)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    sliver: SliverToBoxAdapter(child: _UpdateBanner(services: services)),
                  ),
                if (showSkeleton)
                  const SliverToBoxAdapter(child: _HomeSkeleton())
                else if (sections.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.explore_off_rounded,
                      title: catalog.isLoading ? 'Loading…' : 'Nothing to show yet',
                      message: catalog.errors.isNotEmpty
                          ? catalog.errors.values.first
                          : 'Pull down to refresh, or add music files from your device.',
                      action: Wrap(
                        spacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: catalog.refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Try again'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onOpenLibrary,
                            icon: const Icon(Icons.library_music_rounded),
                            label: const Text('Open library'),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  for (final section in sections) ...[
                    SliverToBoxAdapter(child: SectionHeader(title: section.title)),
                    if (section.tracks.isNotEmpty)
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 204,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: section.tracks.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 2),
                            itemBuilder: (context, index) {
                              final track = section.tracks[index];
                              return TrackCard(
                                track: track,
                                onTap: () => services.playback.playTrack(
                                  track,
                                  context: section.tracks,
                                ),
                                onMore: () => showTrackActions(
                                  context,
                                  track,
                                  contextTracks: section.tracks,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    if (section.shows.isNotEmpty)
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 236,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: section.shows.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 2),
                            itemBuilder: (context, index) {
                              final show = section.shows[index];
                              return ShowCard(
                                show: show,
                                onTap: () => Navigator.of(context).push(
                                  PodcastShowPage.route(show),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    if (section.collections.isNotEmpty)
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 236,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: section.collections.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 2),
                            itemBuilder: (context, index) {
                              final collection = section.collections[index];
                              return CollectionCard(
                                collection: collection,
                                onTap: () => Navigator.of(context).push(
                                  CollectionPage.route(collection),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                  if (catalog.errors.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Some sources could not be loaded right now. Pull down to try again.',
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final updates = services.updates;
    final info = updates.update;
    if (info == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showUpdateDialog(context, services),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.system_update_rounded, color: scheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Update available · v${info.versionName}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      'Tap to see what\'s new and install',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                          ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHigh;
    Widget box(double width, double height, {double radius = 16}) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var section = 0; section < 3; section++) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            child: box(section == 1 ? 190 : 150, 20, radius: 8),
          ),
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: 4,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  box(136, 136, radius: 18),
                  const SizedBox(height: 10),
                  box(100, 12, radius: 6),
                  const SizedBox(height: 6),
                  box(70, 10, radius: 6),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
